#!/usr/bin/env python3
"""The pine pack ("Realistic pine tree pack for games", Ilya Kurilo: 16 Scots pines)
made into something Godot can use. Step one of two:

    pip install numpy pillow scipy          # and bsdtar or unrar, for the .rar inside
    python3 tools/build_pines.py <the pack's .zip> [--work=.bake/pines]
    godot --headless --path . --import
    python3 tools/set_texture_imports.py assets/pine
    godot --headless --path . --import
    godot --headless --path . --script res://tools/build_pines.gd

This one reads the pack and writes assets/pine/textures/ and assets/pine/manifest.json,
and into the work folder the meshes as plain arrays. tools/build_pines.gd turns those
into Godot's own meshes, materials and scenes.

WHAT IS IN THE PACK, AND WHICH OF IT IS USED. The same trees come four ways, all
exported from SpeedTree 8:

  FBX, OBJ         four materials a tree (three barks and the needles), every one
                   pointing at pictures on the author's own disk, the needles' at a
                   name that is not in the pack at all. The OBJ's unit is two feet.
  Unity (.st)      one material, one 4096 atlas for all sixteen trees; and with each
                   vertex SpeedTree's own shade, bone and level-of-detail numbers.
                   THIS IS THE ONE USED: one atlas is one set of textures for the wood.
  UE4 (.uasset)    the same again behind Unreal's own file format, on another atlas.

WHAT HAD TO BE PUT RIGHT, each measured, not guessed:

  mirrored         the .st is in a left-handed space: beside the FBX every tree is its
                   own mirror image. X is turned round, and the triangles with it.
  feet             .st is in feet.
  V upside down    needles meet needles only with V taken as 1 - v.
  green            the loose TGAs' normal maps are DirectX's (green down), the atlas's
                   are OpenGL's (green up), which is what Godot reads. (A normal map of
                   a real surface has no curl; each has, with the other sign.)
  noise in alpha   every opaque texel's alpha is a random 0.5 to 1: SpeedTree's, for its
                   own dissolve. Needles' edges sparkle with it. The loose needle picture
                   has it clean, so the atlas's cut-outs are drawn over again from that.
  no bark AO       the atlas's own is blank on the barks and on one of the two needle
                   cards (so one card was drawn darker than the other). The barks' is
                   laid in from the loose TGAs, found to a pixel by matching colours.
  no cheap mesh    after LOD2 (2,000 to 4,400 triangles) come the billboards. `thinned`
                   makes one between, of about 900, for the forest's middle distance.
  collision        a ball as big as the crown, to a tree, and a straight post that a
                   crooked trunk leaves by up to 0.8 m. Neither is used: `fit_capsules`
                   follows the trunk as modelled.
"""
import io
import json
import shutil
import struct
import subprocess
import sys
import tarfile
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, maximum_filter, minimum_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

Image.MAX_IMAGE_PIXELS = None
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/pine"
FOOT = 0.3048

# ours -> the pack's own names
TREES = {**{"pine_tall_" + "abcde"[i]: "Pine_Sylvestris_Hight_%d" % (i + 1) for i in range(5)},
         **{"pine_wide_" + "abcdefgh"[i]: "Pine_Sylvestris_Wide_%d" % (i + 1) for i in range(8)},
         **{"pine_crooked_" + "abc"[i]: "Pine_Sylvestris_crooked_%d" % (i + 1) for i in range(3)}}

# THE ATLAS, in its own pixels (4096 square): left to right the furrowed bark of the
# trunk's foot, the orange bark above it, the grey wood of dead boughs, then cut-outs.
ATLAS = 4096
BARK_END = 2246
BOTTOM = (0, 803)
TOP = (803, 1600)
OLD = (1600, BARK_END)
# Where the loose TGAs lie in it: the pixel their left edge is at, and how wide they
# were drawn (they run on round past both edges). Found by matching colours: 0.99, 1.00.
BOTTOM_AT = (14.5, 776)
TOP_AT = (820, 764)
NEEDLES_A = (slice(600, 2190), slice(BARK_END, 3285))     # rows, columns
# The cut-outs, likewise: the cell each has in the atlas (rows, columns), then in the loose
# needle picture the row, and the column, that a row or column of the cell comes from: a
# scale and a start. Found by laying one alpha on the other: 0.996 to 0.999.
CUT_OUTS = [((600, 2190, BARK_END, 3286), (1.31669, 39.39), (1.28399, 1.45)),            # needles, upright
            ((600, 2190, 3286, 4096), (1.31669, 2072.39), (1.37710, 1904.11)),           # needles, hanging
            ((2190, 4096, BARK_END, 4096), (1.03776, 2118.03), (1.03284, 1.06)),         # a bare bough
            ((0, 600, BARK_END, 2860), (3.43184, 28.61), (3.41874, 1891.68))]            # a flake of bark
ALPHA_CUT = 0.33                                          # the author's, from the Unity files
# The billboards' own sheet: so many trees across and down, so many pixels each.
SHEET = 4
CELL = 1024
# LOD3 is ours (the author's next one down from LOD2 is the billboards): about how many
# triangles of LOD2's needles it keeps, and at the least what share of them. Each spray
# is drawn bigger, to cover for the rest, by this much of the full amount.
THIN_TO = 640
THIN_LEAST = 0.3
THIN_GROW = 0.92


# ---------------------------------------------------------------- the pack

def unpack(pack: Path) -> tuple[dict[str, bytes], dict[str, bytes]]:
    """The Unity package's files by name, and the loose TGAs wanted from the .rar."""
    z = zipfile.ZipFile(pack)
    unity: dict[str, bytes] = {}
    with tarfile.open(fileobj=io.BytesIO(z.read("Pine_Trees.unitypackage")), mode="r:gz") as t:
        blobs, names = {}, {}
        for m in t:
            guid, _, what = m.name.removeprefix("./").partition("/")
            if what == "asset":
                blobs[guid] = t.extractfile(m).read()
            elif what == "pathname":
                names[guid] = t.extractfile(m).read().split(b"\n")[0].decode().rsplit("/", 1)[-1]
        unity = {names[g]: b for g, b in blobs.items()}
    want = ["Bark_Bottom_AO.tga", "BarkTop_AO.tga", "Pine_Needles_Atlas_BC.tga"]
    tool = next((x for x in ("bsdtar", "unrar") if shutil.which(x)), None)
    if tool is None:
        sys.exit("needs bsdtar (libarchive-tools) or unrar, for the pack's Textures.rar")
    work = WORK / "rar"
    work.mkdir(parents=True, exist_ok=True)
    rar = work / "Textures.rar"
    rar.write_bytes(z.read("Textures.rar"))
    loose = {}
    for n in want:
        cmd = ["bsdtar", "-xOf", str(rar), "Textures/" + n] if tool == "bsdtar" else ["unrar", "p", "-inul", str(rar), "Textures/" + n]
        loose[n] = subprocess.run(cmd, check=True, stdout=subprocess.PIPE).stdout
    rar.unlink()
    return unity, loose


class Table:
    """SpeedTree 8's .st: tables of tables. Each is a count, then that many offsets."""

    def __init__(self, b: bytes, at: int, end: int):
        self.b, self.at, self.end = b, at, end

    def __len__(self) -> int:
        return struct.unpack_from("<I", self.b, self.at)[0]

    def __getitem__(self, k: int) -> "Table":
        n = len(self)
        if k >= n:
            raise IndexError(k)
        offs = struct.unpack_from("<%dI" % n, self.b, self.at + 4)
        return Table(self.b, self.at + offs[k], self.at + offs[k + 1] if k + 1 < n else self.end)

    def array(self, kind: str, wide: int) -> np.ndarray:
        return np.frombuffer(self.b, kind, len(self) * wide, self.at + 4).reshape(-1, wide)

    def floats(self, n: int) -> np.ndarray:
        return np.frombuffer(self.b, "<f4", n, self.at)


def read_tree(b: bytes) -> dict:
    """A tree out of a .st, in metres, Y up, right-handed, V down (as Godot has it)."""
    if b[:11] != b"SpeedTree__":
        raise ValueError("not a SpeedTree 8 .st")
    r = Table(b, 12, len(b))
    mirror = np.array([-1.0, 1.0, 1.0], np.float32)
    lods = []
    for lod in r[3]:
        # 35 numbers a vertex: anchor 3, offset 3, offset at the next level 3, normal 3,
        # tangent 3, binormal 3, uv 2, lightmap uv 2, colour 3, wind 6, shade 1, blend 1,
        # bone 1, faces the camera 1.
        v = lod[0].array("<f4", 35)
        lods.append({
            "pos": (v[:, 0:3] + v[:, 3:6]) * FOOT * mirror,
            "nrm": v[:, 9:12] * mirror,
            "tan": v[:, 12:15] * mirror,
            "uv": np.c_[v[:, 18], 1.0 - v[:, 19]].astype(np.float32),
            "shade": v[:, 31].copy(),
            "bone": lod[0].array("<u4", 35)[:, 33].copy(),
            # (Mirrored, they wind the other way; and Godot's front is the clockwise
            # side, where SpeedTree's is the other: the two cancel out.)
            "tri": lod[1].array("<u4", 1).reshape(-1, 3).copy()})
    raw = r[8].array("<u4", 9)
    bones = {"id": raw[:, 0].copy(), "parent": raw[:, 1].copy(),
             "a": raw[:, 2:5].copy().view("<f4") * FOOT * mirror, "b": raw[:, 5:8].copy().view("<f4") * FOOT * mirror}
    caps = [(c[0].floats(3) * FOOT * mirror, c[1].floats(3) * FOOT * mirror, float(c[2].floats(1)[0]) * FOOT) for c in r[4]]
    return {"lods": lods, "bones": bones, "pack_capsules": caps}


# ---------------------------------------------------------------- textures

def png(b: bytes, mode: str) -> np.ndarray:
    return np.asarray(Image.open(io.BytesIO(b)).convert(mode))


def clean_alpha(a: np.ndarray) -> np.ndarray:
    """SpeedTree's random 0.5 to 1 taken out of the opaque texels."""
    f = np.minimum(a.astype(np.float32) / 126.0, 1.0)
    return gaussian_filter(f, 0.6)


def redraw_cut_outs(alpha: np.ndarray, tga: bytes) -> None:
    """The needles' and boughs' alpha, from the loose picture that has it without noise."""
    src = np.asarray(Image.open(io.BytesIO(tga)))[..., 3].astype(np.float32) / 255.0
    for (r0, r1, c0, c1), row, col in CUT_OUTS:
        soft = gaussian_filter(src, (0.3 * row[0], 0.3 * col[0]))
        y = np.arange(r1 - r0) * row[0] + row[1]
        x = np.arange(c1 - c0) * col[0] + col[1]
        yy, xx = np.meshgrid(y, x, indexing="ij")
        drawn = map_coordinates(soft, [yy, xx], order=1, mode="constant")
        # (The loose picture's cells lie closer than the atlas's: where the cell has
        # nothing at all, that is a neighbour's.)
        there = maximum_filter(alpha[r0:r1, c0:c1], 25) > 0.05
        alpha[r0:r1, c0:c1] = drawn * there


def lay_in(tga: bytes, at: tuple[float, int], span: tuple[int, int]) -> np.ndarray:
    """A loose TGA's first channel, drawn into columns `span` where the atlas has it."""
    src = np.asarray(Image.open(io.BytesIO(tga)).convert("L")).astype(np.float32)
    src = np.asarray(Image.fromarray(src).resize((at[1], ATLAS), Image.BILINEAR))
    x = np.arange(span[0], span[1]) - at[0]
    lo = np.floor(x).astype(int)
    t = (x - lo).astype(np.float32)
    return (src[:, lo % at[1]] * (1 - t) + src[:, (lo + 1) % at[1]] * t) / 255.0


def save(path: Path, a: np.ndarray, **kw) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.suffix == ".png":
        kw.setdefault("compress_level", 7)
    Image.fromarray(np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8) if a.dtype != np.uint8 else a).save(path, **kw)


def build_atlas(unity: dict, loose: dict) -> np.ndarray:
    """The three atlas textures. Returns the cleaned alpha."""
    colour = png(unity["TEX_Pine_Trees_Color.png"], "RGBA")
    alpha = clean_alpha(colour[..., 3])
    redraw_cut_outs(alpha, loose["Pine_Needles_Atlas_BC.tga"])
    extra = png(unity["TEX_Pine_Trees_Extra.png"], "RGB").astype(np.float32) / 255.0      # smoothness, metal, AO
    glow = png(unity["TEX_Pine_Trees_Subsurface.png"], "RGB").astype(np.float32).mean(2) / 255.0

    ao = np.ones((ATLAS, ATLAS), np.float32)
    ao[:, BOTTOM[0]:BOTTOM[1]] = lay_in(loose["Bark_Bottom_AO.tga"], BOTTOM_AT, BOTTOM)
    ao[:, TOP[0]:TOP[1]] = lay_in(loose["BarkTop_AO.tga"], TOP_AT, TOP)
    # The dead wood is drawn into the atlas in pieces that do not map back cleanly. Its
    # AO follows its colour (0.89 on the loose pair), by this line.
    lum = colour[:, OLD[0]:OLD[1], :3].astype(np.float32).mean(2)
    ao[:, OLD[0]:OLD[1]] = np.clip(1.934 * lum + 64.2, 0, 255) / 255.0
    # The needles: what variation there is, about 1, so the two cards match.
    solid = alpha[NEEDLES_A] > ALPHA_CUT
    ao[NEEDLES_A] = np.clip(extra[..., 2][NEEDLES_A] / extra[..., 2][NEEDLES_A][solid].mean(), 0, 1)

    orm = np.stack([ao, 1.0 - extra[..., 0], np.clip(glow / 0.31, 0, 1)], -1)             # (0.31: its 99th part in a hundred)
    colour = colour.copy()
    colour[..., 3] = np.clip(alpha * 255 + 0.5, 0, 255).astype(np.uint8)
    normal = png(unity["TEX_Pine_Trees_Normal.png"], "RGB")
    jobs = [(OUT / "textures/pine_atlas_basecolor.png", colour, {}),
            (OUT / "textures/pine_atlas_normal.png", normal, {}),
            (OUT / "textures/pine_atlas_orm.jpg", np.asarray(Image.fromarray(np.clip(orm * 255 + 0.5, 0, 255).astype(np.uint8)).resize((2048, 2048), Image.BOX)),
             {"quality": 93, "subsampling": 0})]
    # The sixteen sets of billboards on one sheet, four by four, in the order of TREES: one
    # picture is one material, and one draw for however many kinds of tree are far off.
    sheet = np.zeros((SHEET * CELL, SHEET * CELL, 4), np.uint8)
    bumps = np.zeros((SHEET * CELL, SHEET * CELL, 3), np.uint8)
    for k, src in enumerate(TREES.values()):
        at = (slice(k // SHEET * CELL, (k // SHEET + 1) * CELL), slice(k % SHEET * CELL, (k % SHEET + 1) * CELL))
        c = png(unity[src + "_Billboard_Color.png"], "RGBA").copy()
        c[..., 3] = np.clip(clean_alpha(c[..., 3]) * 255 + 0.5, 0, 255).astype(np.uint8)
        sheet[at] = c
        bumps[at] = png(unity[src + "_Billboard_Normal.png"], "RGB")
    jobs.append((OUT / "textures/pine_impostors_basecolor.png", sheet, {}))
    jobs.append((OUT / "textures/pine_impostors_normal.png", bumps, {}))
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(lambda j: save(j[0], j[1], **j[2]), jobs))
    return alpha


# ---------------------------------------------------------------- meshes

def limb_of(bones: dict) -> tuple[int, dict[int, int]]:
    """The trunk's bone, and for every other bone the limb (a child of the trunk) it hangs on."""
    parent = dict(zip(bones["id"].tolist(), bones["parent"].tolist()))
    trunk = next(i for i, p in parent.items() if p not in parent)
    out = {}
    for i in parent:
        k = i
        while k != trunk and parent[k] != trunk:
            k = parent[k]
        out[i] = k
    return trunk, out


def wind(lod: dict, tree: dict, height: float) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """How each vertex moves: with the trunk (0 at the foot to 1 at the top), with its
    limb (0 where it leaves the trunk, 1 six metres out) and the limb's own beat."""
    bones = tree["bones"]
    trunk, limb = limb_of(bones)
    row = {int(i): k for k, i in enumerate(bones["id"])}
    sway = np.clip(lod["pos"][:, 1] / height, 0, 1) ** 1.5
    on = np.array([limb.get(int(b), trunk) for b in range(int(max(lod["bone"].max(), bones["id"].max())) + 1)])[lod["bone"]]
    start = np.stack([bones["a"][row[int(i)]] for i in on])
    out = np.clip(np.linalg.norm(lod["pos"] - start, axis=1) / 6.0, 0, 1) ** 1.2
    out[on == trunk] = 0.0
    beat = np.modf(on * 0.6180339887)[0]
    return sway, out, beat


def whole(lod: dict, alpha: np.ndarray) -> np.ndarray:
    """Which of its triangles have no hole in them. (`alpha` is worn back 24 px, so the
    mipmaps' holes count.)"""
    tri = lod["tri"]
    uv = lod["uv"][tri]
    n = 18
    a, b = np.meshgrid((np.arange(n) + 0.0) / (n - 1), (np.arange(n) + 0.0) / (n - 1))
    keep = a + b <= 1.0 + 1e-6
    a, b = a[keep], b[keep]
    w = np.stack([1 - a - b, a, b], -1)
    p = np.einsum("kc,tcd->tkd", w, uv)
    k = alpha.shape[0]
    y = np.floor((p[..., 1] % 1.0) * k).astype(int) % k
    x = np.clip((p[..., 0] * k).astype(int), 0, k - 1)
    return (alpha[y, x] > 0.9).all(1) & (uv[..., 0].max(1) < BARK_END / ATLAS)


def split(lod: dict, alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Its triangles, those with no hole in them and those with: only the second lot pay
    for an alpha test."""
    solid = whole(lod, alpha)
    return lod["tri"][solid], lod["tri"][~solid]


def surface(lod: dict, tri: np.ndarray, sway, out, beat) -> dict:
    """One surface's own vertices, only those its triangles use."""
    used, idx = np.unique(tri, return_inverse=True)
    g = lambda a: a[used]
    return {"pos": g(lod["pos"]).astype("<f4"), "nrm": g(lod["nrm"]).astype("<f4"),
            "tan": np.c_[g(lod["tan"]), np.ones(len(used))].astype("<f4"), "uv": g(lod["uv"]).astype("<f4"),
            "uv2": np.c_[g(sway), g(beat)].astype("<f4"),
            "col": np.c_[g(lod["shade"]), g(out), g(beat), np.ones(len(used))].astype("<f4"),
            "idx": idx.reshape(-1).astype("<i4")}


def pieces(lod: dict) -> np.ndarray:
    """Which separate piece of the mesh each triangle belongs to (a spray, a limb, a flake)."""
    e = np.r_[lod["tri"][:, :2], lod["tri"][:, 1:]].astype(np.int64)
    n = len(lod["pos"])
    return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)), False)[1][lod["tri"][:, 0]]


def tri_col(lod: dict) -> np.ndarray:
    """Which column of the atlas each triangle is drawn from: 0 furrowed bark, 1 orange,
    2 dead wood, 3 the cut-outs."""
    return np.digitize(lod["uv"][lod["tri"]][..., 0].mean(1) * ATLAS, [BOTTOM[1], TOP[1], BARK_END])


def thinned(lod: dict, alpha: np.ndarray) -> dict:
    """LOD3, from LOD2: fewer sprays of needles, each bigger, so the crown covers as much
    sky; no flakes and no small twigs. The trunk and limbs are left as they are here:
    build_pines.gd brings those down with Godot's own simplifier."""
    tri, pos, uv = lod["tri"], lod["pos"].copy(), lod["uv"]
    solid = whole(lod, alpha)
    piece = pieces(lod)
    _, first, piece = np.unique(piece, return_index=True, return_inverse=True)
    piece = piece.reshape(-1)
    n = len(first)
    area = np.bincount(piece, 0.5 * np.linalg.norm(np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]), axis=1), n)
    corner = tri[first, 0]
    u, v = uv[corner, 0] * ATLAS, uv[corner, 1] * ATLAS
    spray = (u > BARK_END) & (v >= NEEDLES_A[0].start)
    flake = (u > BARK_END) & (v < NEEDLES_A[0].start)
    keep = ~flake & (spray | (area > 0.3) | (u < BOTTOM[1]))
    share = min(max(THIN_TO / spray[piece].sum(), THIN_LEAST), 1.0)
    # The sprays in the order of a walk that never goes far, and one kept out of every so
    # many: the crown thins evenly, not in patches.
    ids = np.flatnonzero(spray)
    mid = np.stack([np.bincount(piece, pos[tri].mean(1)[:, k], n) for k in range(3)], 1) / np.bincount(piece, None, n)[:, None]
    q = ((mid[ids] - mid[ids].min(0)) / np.ptp(mid[ids], axis=0).max() * 63).astype(np.int64)
    walk = sum(((q[:, k] >> b) & 1) << (3 * b + k) for b in range(6) for k in range(3))
    at = np.arange(len(ids)) * share
    kept = np.zeros(len(ids), bool)
    kept[np.argsort(walk, kind="stable")] = np.floor(at + share) > np.floor(at)
    keep[ids] = kept
    for i in ids[kept]:
        own = np.unique(tri[piece == i])
        pos[own] = mid[i] + (pos[own] - mid[i]) * max(THIN_GROW / share ** 0.5, 1.0)
    left = keep[piece]
    # The furrowed bark of the foot is a skin, a finger's width over the orange trunk. As
    # soon as either has fewer sides than the other the trunk comes through it, so where
    # the skin goes all the way round, what is under it goes.
    col = tri_col(lod)
    skin, middle = (col == 0) & solid, lod["pos"][tri].mean(1)
    side = lambda p: (np.arctan2(p[:, 2], p[:, 0]) / np.pi * 4 + 4).astype(int) % 8
    tops = np.zeros(8)
    np.maximum.at(tops, side(middle[skin]), middle[skin][:, 1])
    wide = np.percentile(np.linalg.norm(middle[skin][:, [0, 2]], axis=1), 90) * 1.3
    under = (col == 1) & (lod["pos"][tri][..., 1].max(1) < tops.min()) & (np.linalg.norm(middle[:, [0, 2]], axis=1) < wide)
    return {**lod, "pos": pos, "tri": tri[left & ~under]}


# ---------------------------------------------------------------- collision

def cross(pos: np.ndarray, tri: np.ndarray, at: np.ndarray, axis: np.ndarray) -> np.ndarray | None:
    """Where the plane through `at` square to `axis` cuts these triangles: its points."""
    d = (pos - at) @ axis
    e = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    s = d[e[:, 0]] * d[e[:, 1]] < 0
    e = e[s]
    if len(e) < 6:
        return None
    t = d[e[:, 0]] / (d[e[:, 0]] - d[e[:, 1]])
    return pos[e[:, 0]] + (pos[e[:, 1]] - pos[e[:, 0]]) * t[:, None]


def centreline(pos: np.ndarray, tri: np.ndarray, start: np.ndarray, axis: np.ndarray, length: float, step: float) -> np.ndarray:
    """Down the middle of a trunk or limb: rows of x, y, z, radius, cut square to it as it bends."""
    rows = []
    at, d = start.astype(float).copy(), axis / np.linalg.norm(axis)
    for _ in range(int(length / step) + 1):
        ring = None
        for _turn in range(2):
            pts = cross(pos, tri, at, d)
            if pts is None:
                break
            near = pts[np.linalg.norm(pts - at, axis=1) < (4.0 * rows[-1][3] if rows else 1.2)]
            if len(near) < 6:
                break
            ring = near
            at = (ring.min(0) + ring.max(0)) * 0.5 if len(ring) < 12 else ring.mean(0)
        if ring is None:
            if rows:
                break
            at = at + d * step
            continue
        r = float(np.median(np.linalg.norm(ring - at, axis=1)))
        rows.append([*at, r])
        if len(rows) > 1:
            t = np.array(rows[-1][:3]) - np.array(rows[max(0, len(rows) - 4)][:3])
            if np.linalg.norm(t) > 1e-6:
                d = t / np.linalg.norm(t)
        at = at + d * step
    return np.array(rows)


def fit_capsules(line: np.ndarray, slack: float) -> list[dict]:
    """The fewest capsules end to end whose sides stay within `slack` metres (twice that
    above head height) of the line's own."""
    n = len(line)
    out, i = [], 0
    while i < n - 1:
        best = i + 1
        for j in range(i + 1, n):
            a, b = line[i, :3], line[j, :3]
            seg = line[i:j + 1]
            ab = b - a
            t = np.clip((seg[:, :3] - a) @ ab / max(ab @ ab, 1e-9), 0, 1)
            off = np.linalg.norm(seg[:, :3] - (a + t[:, None] * ab), axis=1)
            r = (seg[:, 3].min() + seg[:, 3].max()) * 0.5
            allow = np.where(seg[:, 1] < 3.0, slack, slack * 2.0)
            if (off + np.abs(seg[:, 3] - r) > allow).any():
                break
            best = j
        seg = line[i:best + 1]
        out.append({"a": seg[0, :3], "b": seg[-1, :3], "r": float((seg[:, 3].min() + seg[:, 3].max()) * 0.5)})
        i = best
    return out


def collision(tree: dict) -> dict:
    lod = tree["lods"][0]
    bones = tree["bones"]
    trunk, _ = limb_of(bones)
    row = {int(i): k for k, i in enumerate(bones["id"])}
    # (Welded by place: SpeedTree cuts the bark's seam open.)
    tri = lod["tri"]
    bark = (lod["uv"][tri][..., 0].max(1) < BARK_END / ATLAS)
    of = lambda b: tri[bark & (lod["bone"][tri] == b).all(1)]
    a = bones["a"][row[trunk]].copy()
    line = centreline(lod["pos"], of(trunk), np.array([a[0], 0.1, a[2]]), np.array([0.0, 1.0, 0.0]), 40.0, 0.2)
    keep = np.argmax(line[:, 3] < 0.07) if (line[:, 3] < 0.07).any() else len(line)
    line = line[:keep]
    # The foot spreads into roots, which are limbs of their own: below knee height the
    # trunk is as wide as it and they are together (but not out along a root). Less and
    # less from there to 0.7 m: a capsule's round end stands its own radius above the row
    # it stops at.
    thick = float(np.interp(1.0, line[:, 1], line[:, 3]))
    for q in (line[k] for k in np.flatnonzero(line[:, 1] < 0.7)):        # (views: written back)
        ring = cross(lod["pos"], tri[bark], q[:3], np.array([0.0, 1.0, 0.0])) - q[:3]
        far = np.minimum(np.hypot(ring[:, 0], ring[:, 2]), thick * 1.6)
        turn = np.arctan2(ring[:, 2], ring[:, 0])
        side = np.floor((turn / (2 * np.pi) + 0.5) * 16).astype(int) % 16
        edge = np.array([far[side == k].max() if (side == k).any() else q[3] for k in range(16)])
        ang = ((np.arange(16) + 0.5) / 16 - 0.5) * 2 * np.pi
        # The circle nearest that outline, its middle toward the bigger roots.
        much = min((0.7 - q[1]) / 0.35, 1.0)
        q[0] += much * 2.0 * float((edge * np.cos(ang)).mean())
        q[2] += much * 2.0 * float((edge * np.sin(ang)).mean())
        q[3] += much * max(float(edge.mean()) - q[3], 0.0)
    girth = float(np.interp(1.3, line[:, 1], line[:, 3]))            # at breast height, as foresters measure
    caps = fit_capsules(line, 0.04)
    caps[0]["a"] = caps[0]["a"] + (caps[0]["a"] - caps[0]["b"]) / np.linalg.norm(caps[0]["a"] - caps[0]["b"]) * 0.6   # its foot well into the ground
    limbs, stems = [], []
    for i, p in zip(bones["id"].tolist(), bones["parent"].tolist()):
        if p != trunk:
            continue
        s, e = bones["a"][row[i]], bones["b"][row[i]]
        # A SECOND STEM: some of them fork. As long as a tree, and near as thick as the
        # trunk where it leaves it. Followed to where it thins out, as the trunk is.
        if np.linalg.norm(e - s) > 6.0:
            g = centreline(lod["pos"], of(i), s + (e - s) * 0.05, e - s, 40.0, 0.2)
            if len(g) > 5 and np.median(g[:4, 3]) > 0.55 * np.interp(s[1], line[:, 1], line[:, 3]):
                thin = np.flatnonzero(g[:, 3] < 0.07)
                stems.append(fit_capsules(g[:thin[0]] if len(thin) else g, 0.04))
                continue
        # A limb to bump into: thick, long, and near enough the ground.
        if min(s[1], e[1]) > 3.0 or s[1] < 0.6 or np.linalg.norm(e - s) < 0.8 or len(of(i)) < 6:
            continue
        g = centreline(lod["pos"], of(i), s + (e - s) * 0.12, e - s, float(np.linalg.norm(e - s)), 0.1)
        if len(g) < 5:
            continue
        g = g[(g[:, 3] > 0.03) & (g[:, 1] < 3.6)]
        if len(g) >= 5 and np.median(g[:, 3]) > 0.035:
            limbs += fit_capsules(g, 0.05)
    # How far the shapes' sides are from the trunk's own: checked, and kept in the manifest.
    miss = []
    for q in line[line[:, 1] < 3.0]:
        d = min((np.linalg.norm(q[:3] - (c["a"] + np.clip((q[:3] - c["a"]) @ (c["b"] - c["a"]) / ((c["b"] - c["a"]) @ (c["b"] - c["a"])), 0, 1) * (c["b"] - c["a"]))) + abs(q[3] - c["r"])) for c in caps)
        miss.append(d)
    f = lambda c: {"a": [round(float(x), 4) for x in c["a"]], "b": [round(float(x), 4) for x in c["b"]], "radius": round(c["r"], 4)}
    return {"trunk": [f(c) for c in caps], "stems": [[f(c) for c in t] for t in stems], "limbs": [f(c) for c in limbs], "girth": round(girth, 3), "worst_miss": round(max(miss), 3)}


# ---------------------------------------------------------------- all of it

def crown(lod: dict) -> dict:
    """What of the tree gives shade: the middle of its needles, and how far they go from it
    up and down and to the side (all but a tenth of them)."""
    tri = lod["tri"][lod["uv"][lod["tri"]][..., 0].min(1) > BARK_END / ATLAS]
    p = lod["pos"][tri].mean(1)
    low, high = np.percentile(p[:, 1], [5, 95])
    mid = np.array([np.median(p[:, 0]), (low + high) / 2, np.median(p[:, 2])])
    wide = np.percentile(np.linalg.norm((p - mid)[:, [0, 2]], axis=1), 90)
    return {"middle": [round(float(x), 2) for x in mid], "half": round(float(high - low) / 2, 2), "radius": round(float(wide), 2)}


def views(lod: dict, cell: int) -> list:
    """The author's eight pictures of the tree, by the side each is taken from (0 is +Z,
    then every 45 degrees round toward +X): [left and right edge in metres, left and right
    edge on the sheet], [foot and top in metres, foot and top on the sheet]."""
    out = [None] * 8
    for i in range(0, len(lod["tri"]), len(lod["tri"]) // 9):
        own = np.unique(lod["tri"][i:i + len(lod["tri"]) // 9])
        n = lod["nrm"][own[0]]
        if abs(n[1]) > 0.5:
            continue                                 # (from above: not used)
        across = lod["pos"][own] @ np.array([n[2], 0.0, -n[0]])
        up, uv = lod["pos"][own][:, 1], (lod["uv"][own] + [cell % SHEET, cell // SHEET]) / SHEET
        fit = np.linalg.lstsq(np.c_[across, up, np.ones(len(own))], uv, rcond=None)
        assert fit[1].max() < 1e-6 and abs(fit[0][1, 0]) < 1e-4 and abs(fit[0][0, 1]) < 1e-4
        on = lambda x, y: np.array([x, y, 1.0]) @ fit[0]
        a, b = on(across.min(), up.min()), on(across.max(), up.max())
        side = round(np.degrees(np.arctan2(n[0], n[2])) / 45.0) % 8
        out[side] = [[round(float(x), 5) for x in (across.min(), across.max(), a[0], b[0])], [round(float(x), 5) for x in (up.min(), up.max(), a[1], b[1])]]
    assert all(out)
    return out


def build(name: str, src: bytes, alpha: np.ndarray) -> dict:
    tree = read_tree(src)
    pos = tree["lods"][0]["pos"]
    height = float(pos[:, 1].max())
    info = {"name": name, "source": TREES[name], "height": round(height, 2),
            "radius": round(float(np.linalg.norm(pos[:, [0, 2]], axis=1).max()), 2), "sunk": round(float(-pos[:, 1].min()), 2),
            "lods": [], "collision": collision(tree)}
    info["crown"] = crown(tree["lods"][0])
    blob = bytearray()
    layout = []
    cell = list(TREES).index(name)
    for k, lod in enumerate(tree["lods"][:3] + [thinned(tree["lods"][2], alpha)]):
        sway, out, beat = wind(lod, tree, height)
        rows = []
        for s in [surface(lod, t, sway, out, beat) for t in split(lod, alpha)]:
            row = {}
            for key, arr in s.items():
                row[key] = [len(blob), len(arr)]
                blob += arr.tobytes()
            rows.append(row)
        layout.append(rows)
        info["lods"].append({"triangles": sum(r["idx"][1] for r in rows) // 3, "vertices": sum(r["pos"][1] for r in rows),
                             "cut_out_triangles": rows[-1]["idx"][1] // 3})
    info["lods"][3] = {}                             # (not yet what it is: build_pines.gd has still to simplify it)
    info["views"] = views(tree["lods"][3], cell)
    (WORK / (name + ".bin")).write_bytes(blob)
    (WORK / (name + ".json")).write_text(json.dumps(layout))
    return info


def main() -> None:
    global WORK
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    if len(args) != 1:
        sys.exit(__doc__)
    WORK = Path(opts.get("work", ROOT / ".bake/pines"))
    WORK.mkdir(parents=True, exist_ok=True)
    unity, loose = unpack(Path(args[0]))
    alpha = build_atlas(unity, loose)
    small = np.asarray(Image.fromarray(alpha).resize((ATLAS // 4, ATLAS // 4), Image.BOX))
    worn = minimum_filter(small, 13, mode=("wrap", "nearest"))
    with ThreadPoolExecutor(4) as pool:
        infos = list(pool.map(lambda n: build(n, unity[TREES[n] + ".st"], worn), TREES))
    (OUT / "manifest.json").write_text(json.dumps(infos, indent=1) + "\n")
    for i in infos:
        c = i["collision"]
        print("%-15s %5.1f m  tris %s  trunk %d capsules, other stems %d, limbs %d, girth %.2f m, worst miss %.3f m" % (
            i["name"], i["height"], "/".join(str(x["triangles"]) for x in i["lods"][:3]), len(c["trunk"]), sum(map(len, c["stems"])), len(c["limbs"]), c["girth"], c["worst_miss"]))


WORK = ROOT / ".bake/pines"
if __name__ == "__main__":
    main()
