#!/usr/bin/env python3
"""THE FIR'S ONE PICTURE: every card of every level of every fir reads this atlas.

    python3 tools/build_fir_atlas.py assets/fir

Reads assets/fir/source/sprigs/sheet_*.webp (three sheets of nine fir sprigs
each, cut out on nothing, stem down) and textures/pine_bark_basecolor.jpg, and
writes textures/fir_atlas_basecolor.png (2048 x 2048, RGBA) and
textures/fir_atlas.json. Three things are in it:

  SPRIGS   the twenty-seven photographs at the size they were taken, packed.
           The near levels hang these on the limbs, a card a spray. Each has a
           HULL: the smallest six-cornered shape that holds it, so a card is
           cut to its sprig and not a rectangle of mostly nothing (the cost of
           a leaf card is the pixels it covers, far more than its corners).
  BOUGHS   whole limbs seen from above, composed here out of those same sprigs
           by the rule the near level lays them out with (`bough_layout`): one
           card a limb for the middle and far levels, the needles their true
           size and number. Six lengths; a limb takes the nearest and is
           scaled the little way to its own.
  BARK     a strip of the trunk's bark, so that a far tree's trunk is drawn
           with its leaves, in the one draw.

tools/build_fir.py reads the JSON: where each picture is, its size in metres,
its hull, and every bough's sprays (so the near level's limb and the far
level's picture of it are the same limb).
"""
import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

SIZE = 2048
PAD = 6                    # clear pixels round every picture
SOURCE_PPM = 430.0         # the photographs' pixels to the metre on the tree: the big fans come out 0.9 m
SPRIG_PPM = 380.0          # ...and as they are kept (a little smaller: the room goes to the boughs)
BOUGH_LENGTHS = [0.9, 1.3, 1.9, 2.8, 4.1, 6.0]      # limb lengths the boughs are made for, metres
# How they stand in the room under the sprigs: side by side, the short ones stacked.
BOUGH_COLUMNS = [[5], [4], [3], [2, 1, 0]]
BARK_W = 128
# What the wood in a bough's picture is to come out as (the bark's own colour
# times the tint the bark's shader gives it), and the tint the leaves' shader
# will multiply it by: the picture holds the one over the other.
WOOD_SEEN = np.array([52.0, 38.0, 27.0])
LEAF_TINT = np.array([0.84, 0.82, 0.66])
BARK_TINT = np.array([0.5, 0.45, 0.4])              # SHADER_bark's
LEAF_CUT = 0.38                                     # SHADER_foliage's alpha_cut
EDGE_SURE = 180                                     # a photograph's pixel this much there (of 255) is the needle's own colour


# ------------------------------------------------------------------ sprigs ---
def fit_side(ys, at, limit, lo, hi, step=1.0):
    """The furthest-right line through the rows `ys` that stays left of every
    point (`at`[k] down, `limit`[k] across): straight from each row to the
    next, each row's end between `lo` and `hi`, the area to its left greatest.

    The ends are tried at every `step`; each stretch between two rows says how
    far the lower end may go for where the upper one is, and the best chain of
    ends is found row by row."""
    ys = np.asarray(ys, np.float64)
    n = len(ys)
    vals = np.arange(lo, hi + step * 0.5, step)
    span = np.zeros(n)
    span[:-1] += np.diff(ys) * 0.5
    span[1:] += np.diff(ys) * 0.5
    seg = np.clip(np.searchsorted(ys, at, side="right") - 1, 0, n - 2)
    best = span[0] * vals
    back = []
    for i in range(n - 1):
        k = seg == i
        f = (at[k] - ys[i]) / (ys[i + 1] - ys[i])
        b = limit[k]
        # For the upper end at vals[v], the lower end may be at most this.
        cap = np.full(len(vals), hi, np.float64)
        if k.any():
            inner = f > 1e-6
            if inner.any():
                cap = np.minimum(cap, ((b[inner][None, :] - (1.0 - f[inner])[None, :] * vals[:, None]) / f[inner][None, :]).min(axis=1))
            if (~inner).any():
                best = np.where(vals <= b[~inner].min() + 1e-9, best, -np.inf)
        # (The lower end at vals[u]: the best upper end that allows it.)
        ok = cap[:, None] >= vals[None, :] - 1e-9
        score = np.where(ok, best[:, None], -np.inf)
        pick = score.argmax(axis=0)
        back.append(pick)
        best = score[pick, np.arange(len(vals))] + span[i + 1] * vals
    u = int(best.argmax())
    assert np.isfinite(best[u])
    out = [vals[u]]
    for pick in reversed(back):
        u = int(pick[u])
        out.append(vals[u])
    return np.array(out[::-1])


def fit_rows(mask, ys, slack=2.0):
    """THE OUTLINE A CARD IS CUT TO: for a picture's `mask` (True where there is
    anything to see) and the pixel rows `ys` (top to bottom, the first above and
    the last below everything), the left and right ends of each row, such that
    the shape those rows make (straight from each to the next) holds the whole
    picture and is as small as can be. It never leaves the picture's rectangle
    by more than `slack` pixels, so a card cut to it never shows its neighbour."""
    h, w = mask.shape
    rows = np.nonzero(mask.any(axis=1))[0]
    lefts = np.array([np.argmax(mask[r]) for r in rows], np.float64) - 1.0
    rights = np.array([w - np.argmax(mask[r, ::-1]) for r in rows], np.float64) + 1.0
    assert rows.min() >= ys[0] - 1e-6 and rows.max() <= ys[-1] + 1e-6, (rows.min(), rows.max(), ys)
    at = rows.astype(np.float64)
    left = fit_side(ys, at, lefts, -slack, w + slack)
    right = -fit_side(ys, at, -rights, -(w + slack), slack)
    return left, right


def best_rows(mask, count, slack=2.0):
    """`fit_rows` with `count` rows, the ones between the top and the bottom put
    where the shape comes out smallest. Returns (ys, lefts, rights, area)."""
    import itertools
    rows = np.nonzero(mask.any(axis=1))[0]
    top, bottom = float(rows.min()) - 1.0, float(rows.max()) + 2.0
    best = None
    steps = [top + (bottom - top) * k / 16.0 for k in range(1, 16)]
    for mids in itertools.combinations(steps, count - 2):
        ys = [top, *mids, bottom]
        l, r = fit_rows(mask, ys, slack)
        area = float(sum((r[i] - l[i] + r[i + 1] - l[i + 1]) * 0.5 * (ys[i + 1] - ys[i]) for i in range(count - 1)))
        if best is None or area < best[3]:
            best = (ys, l, r, area)
    return best


def clean_edges(rgba):
    """THE BACKDROP OUT OF THE EDGES. A sprig's half-there pixels, round every
    needle, still have the pale sheet it was photographed on in their colour
    (the sheets' pixels under a fifth there are twice as light as the needles),
    and far off, where the shader leans on the alpha and draws them, every
    spray had a white rim. So their colour is taken from the needle beside
    them: only what is well there (EDGE_SURE) is believed."""
    sure = (rgba[..., 3] >= EDGE_SURE).astype(np.float32)
    rgb = rgba[..., :3].astype(np.float32)
    out = rgb * sure[..., None]
    have = sure.copy()
    for size in (3, 5, 9, 17, 33):
        c = cv2.blur(out, (size, size))
        w = cv2.blur(have, (size, size))
        fill = (have < 1e-3) & (w > 1e-3)
        out[fill] = c[fill] / w[fill][:, None]
        have[fill] = 1.0
    out[have < 1e-3] = rgb[sure > 0].mean(axis=0)
    rgba[..., :3] = np.clip(out + 0.5, 0, 255).astype(np.uint8)


def cut_sprigs(src):
    out = []
    for sheet in sorted((src / "sprigs").glob("sheet_*.webp")):
        a = np.asarray(Image.open(sheet).convert("RGBA")).copy()
        solid = (a[..., 3] > 40).astype(np.uint8)
        n, lab, st, _ = cv2.connectedComponentsWithStats(cv2.dilate(solid, np.ones((9, 9), np.uint8)), 8)
        found = []
        for i in range(1, n):
            if st[i][4] < 500:
                continue
            ys, xs = np.nonzero((lab == i) & (solid > 0))
            x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
            cut = a[y0:y1, x0:x1].copy()
            cut[..., 3][(lab[y0:y1, x0:x1] != i)] = 0
            clean_edges(cut)
            # (Brought down to the size it is kept at, colour weighted by how much is there.)
            pre = cut.astype(np.float32) / 255.0
            pre[..., :3] *= pre[..., 3:4]
            k = SPRIG_PPM / SOURCE_PPM
            pre = cv2.resize(pre, (int(round(pre.shape[1] * k)), int(round(pre.shape[0] * k))), interpolation=cv2.INTER_AREA)
            pre[..., :3] /= np.maximum(pre[..., 3:4], 1e-4)
            cut = (np.clip(pre, 0, 1) * 255 + 0.5).astype(np.uint8)
            found.append(((y0 + y1) / 2, (x0 + x1) / 2, cut))
        # (Three rows of three: small sprigs, middling, and the big fans.)
        found.sort(key=lambda f: f[0])
        for row in range(3):
            for _, _, cut in sorted(found[row * 3:row * 3 + 3], key=lambda f: f[1]):
                out.append(dict(img=cut, cls=row, sheet=sheet.stem))
    for i, s in enumerate(out):
        img = s["img"]
        h, w = img.shape[:2]
        m = img[..., 3] > 110
        foot_x = np.nonzero(m[h - 5:].any(axis=0))[0]
        s["foot"] = (float(foot_x.mean()), float(h))
        tip_x = np.nonzero(m[:6].any(axis=0))[0]
        s["tip"] = (float(tip_x.mean()), 0.0)
        # (Anything that could pass the leaves' cut, far off where the shader
        # leans on the alpha, and two pixels round it.)
        seen = cv2.dilate((img[..., 3] > 26).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        ys, l, r, area = best_rows(seen, 2)
        s["quad"] = [(l[0], ys[0]), (r[0], ys[0]), (r[1], ys[1]), (l[1], ys[1])]
        s["fill"] = (float(m.mean()), area / (w * h))
    return out


def pack(sprigs):
    """Shelves, the tallest first. Gives each its (x, y) and returns the height used."""
    order = sorted(range(len(sprigs)), key=lambda i: -sprigs[i]["img"].shape[0])
    x = y = PAD
    shelf = 0
    for i in order:
        h, w = sprigs[i]["img"].shape[:2]
        if x + w + PAD > SIZE:
            x = PAD
            y += shelf + PAD
            shelf = 0
        sprigs[i]["at"] = (x, y)
        x += w + PAD
        shelf = max(shelf, h)
    return y + shelf + PAD


# ------------------------------------------------------------------ boughs ---
def bough_layout(L, rng, sprigs):
    """THE SPRAYS OF A LIMB of length L, as the near level hangs them and as its
    picture is composed. Each: s (metres out along the limb to its foot), side
    (-1, +1; 0 the tip), yaw (radians off the limb, toward the tip), sprig
    (which photograph), size (its scale), flip (mirrored), roll and droop (how
    it is turned about its own stem and let hang: the near level only), kind
    ("side", "outer" the second card of a long branchlet, "tip", "hang").

    A fir's bough is a flat spray. Branchlets leave the limb in pairs, one to
    either side, long near the trunk and short at the tip, so the whole is a
    long triangle; a long branchlet is two sprays, the second growing on from
    the first; and the oldest wood, next the trunk, is bare."""
    by_cls = [[i for i, s in enumerate(sprigs) if s["cls"] == c] for c in range(3)]

    def length_of(i, size=1.0):
        return sprigs[i]["img"].shape[0] / SPRIG_PPM * size

    def fitted(want):
        """A photograph for a spray `want` metres long, and the scale that makes it so."""
        cls = 2 if want >= 0.74 else (1 if want >= 0.5 else 0)
        pick = int(rng.choice(by_cls[cls]))
        return pick, float(np.clip(want / length_of(pick), 0.72, 1.16))

    out = []
    tip_pick, tip_size = fitted(float(np.clip(0.42 * L + 0.1, 0.45, 0.95)))
    tip_len = length_of(tip_pick, tip_size)
    start = max(0.16, 0.2 * L)
    end = L - tip_len * 0.8
    reach = min(1.85, 0.36 * L)                       # the longest branchlet, next the trunk
    step = 0.22 + 0.03 * L
    s = start + rng.uniform(0.0, step * 0.3)
    while s < end:
        f = (s - start) / max(end - start, 1e-3)      # 0 next the trunk, 1 at the tip
        first = 1 if rng.random() < 0.5 else -1
        for side in (first, -first):
            at = s + (0.0 if side == first else step * rng.uniform(0.25, 0.5))
            if at >= end:
                continue
            yaw = math.radians(rng.uniform(52, 63) - 12.0 * f)
            want = reach * (1.0 - 0.7 * f) * rng.uniform(0.88, 1.1)
            if want >= 1.12:
                # Two sprays: the inner one old and in the other's shade.
                pick, size = fitted(want * 0.56)
                ln = length_of(pick, size)
                out.append(dict(s=at, side=side, yaw=yaw, sprig=pick, size=size, flip=bool(rng.random() < 0.5),
                                roll=float(rng.uniform(0.05, 0.4)), droop=float(rng.uniform(0.04, 0.22)), kind="side"))
                pick2, size2 = fitted(want - ln * 0.62)
                out.append(dict(s=at, side=side, yaw=yaw + math.radians(rng.uniform(-8, 8)), sprig=pick2, size=size2,
                                flip=bool(rng.random() < 0.5), roll=float(rng.uniform(0.1, 0.5)),
                                droop=float(rng.uniform(0.12, 0.36)), kind="outer", along=ln * 0.62))
            else:
                pick, size = fitted(max(want, 0.3))
                out.append(dict(s=at, side=side, yaw=yaw, sprig=pick, size=size, flip=bool(rng.random() < 0.5),
                                roll=float(rng.uniform(0.06, 0.45)), droop=float(rng.uniform(0.05, 0.3)), kind="side"))
        s += step * rng.uniform(0.85, 1.15)
    # HANGING SPRAYS, under the limb: what a bough seen edge-on is made of.
    for k in range(int(L > 1.7) + int(L > 2.6) + int(L > 3.8) + int(L > 5.2)):
        pick, size = fitted(min(0.8, 0.28 * L) * rng.uniform(0.85, 1.05))
        out.append(dict(s=float(rng.uniform(0.4, 0.84)) * L, side=1 if k % 2 else -1,
                        yaw=math.radians(rng.uniform(8, 30)), sprig=pick, size=size, flip=bool(rng.random() < 0.5),
                        roll=float(rng.uniform(1.0, 1.45)), droop=float(rng.uniform(0.7, 1.15)), kind="hang"))
    out.append(dict(s=L - tip_len, side=0, yaw=0.0, sprig=tip_pick, size=tip_size, flip=bool(rng.random() < 0.5),
                    roll=0.0, droop=0.0, kind="tip"))
    return out


def spray_shade(sp, L):
    """How dark a spray is for where it is on its limb: the inner ones sit under
    the outer ones, in their shade. (Painted into the bough's picture, and given
    to the near level's cards as their colour: the same limb either way.)"""
    depth = min(1.0, max(0.0, (sp["s"] - 0.2 * L) / (0.8 * L)))
    shade = (0.8 + 0.2 * depth) * (0.92 if sp["kind"] == "side" and sp["s"] < 0.45 * L else 1.0)
    if sp["kind"] == "outer":
        shade = min(1.0, shade + 0.1)
    return shade


def limb_radius(L, s):
    """How thick a limb of length L is, s metres out."""
    return (0.007 + 0.0075 * L) * (1.0 - 0.86 * min(s / L, 1.0))


def spray_frame(spray):
    """In the bough's own plane (x across, y out along the limb): the foot of a
    spray and the direction its stem runs."""
    if spray["kind"] == "tip":
        return (0.0, spray["s"]), (0.0, 1.0)
    d = (spray["side"] * math.sin(spray["yaw"]), math.cos(spray["yaw"]))
    foot = (0.0, spray["s"])
    if spray["kind"] == "outer":
        # (It grows from part way up the inner spray, whose own line was its yaw
        # before the little turn this one was given: near enough the same.)
        foot = (d[0] * spray["along"], spray["s"] + d[1] * spray["along"])
    return foot, d


def paint_bough(L, sprays, sprigs, ppm, bark):
    """The picture: (RGBA float premultiplied, where the limb's root is in it)."""
    ss = 2                                        # drawn at twice the size, then brought down
    p = ppm * ss
    half = 0.0
    top = L
    for sp in sprays:
        if sp["kind"] == "hang":
            continue
        foot, d = spray_frame(sp)
        img = sprigs[sp["sprig"]]["img"]
        ln = img.shape[0] / SPRIG_PPM * sp["size"]
        wd = img.shape[1] / SPRIG_PPM * sp["size"]
        half = max(half, abs(foot[0] + d[0] * ln) + wd * 0.5 * abs(d[1]) + 0.02, abs(foot[0]) + wd * 0.5)
        top = max(top, foot[1] + d[1] * ln + wd * 0.5 * abs(d[0]))
    root_s = 0.03 * L                             # the card starts here, inside the trunk's bark
    W = int(math.ceil(2 * half * p)) + 8
    H = int(math.ceil((top - root_s) * p)) + 8
    canvas = np.zeros((H, W, 4), np.float32)
    ox, oy = W * 0.5, H - 4.0                     # the pixel of (0, root_s)

    def over(layer):
        a = layer[..., 3:4]
        canvas[...] = layer + canvas * (1.0 - a)

    # The limb's wood, under everything.
    wood = np.zeros((H, W, 4), np.float32)
    tip_foot = max(sp["s"] for sp in sprays if sp["kind"] == "tip")
    for y in range(H):
        s_here = root_s + (oy - y) / p
        if s_here > tip_foot + 0.05 or s_here < root_s:
            continue
        r = limb_radius(L, s_here) * p
        x0, x1 = int(round(ox - r)), int(round(ox + r)) + 1
        grain = bark[(y * 3) % bark.shape[0], (np.arange(x0, x1) * 5) % bark.shape[1]].astype(np.float32).mean(axis=-1) / 90.0
        wood[y, x0:x1, :3] = (WOOD_SEEN / LEAF_TINT / 255.0)[None, :] * np.clip(grain, 0.6, 1.5)[:, None]
        wood[y, x0:x1, 3] = 1.0
    over(wood)

    order = sorted((sp for sp in sprays if sp["kind"] != "hang"),
                   key=lambda sp: (sp["kind"] == "tip", sp["kind"] == "outer", sp["s"]))
    for sp in order:
        sprig = sprigs[sp["sprig"]]
        img = sprig["img"].astype(np.float32) / 255.0
        img[..., :3] *= img[..., 3:4]
        foot, d = spray_frame(sp)
        fx, fy = sprig["foot"]
        tx, ty = sprig["tip"]
        # (The photograph's own stem is turned to lie along the spray's line.)
        lean = math.atan2(tx - fx, fy - ty)
        ang = math.atan2(d[0], d[1]) - (lean if not sp["flip"] else -lean)
        k = p / SPRIG_PPM * sp["size"]
        mx = -1.0 if sp["flip"] else 1.0
        c, s_ = math.cos(ang), math.sin(ang)
        # sprig pixel (u, v) -> across = (u - fx) mx, up = fy - v -> turned by ang -> canvas pixel
        a11, a12 = k * c * mx, -k * s_
        a21, a22 = k * s_ * mx, k * c
        bx = ox + foot[0] * p - a11 * fx - a12 * fy
        by = oy - (foot[1] - root_s) * p - a21 * fx - a22 * fy
        M = np.array([[a11, a12, bx], [a21, a22, by]], np.float64)
        layer = cv2.warpAffine(img, M, (W, H), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
        # (The picture holds colours as the screen has them; the shade is of the
        # light itself, as the near level's cards are given it.)
        layer[..., :3] *= spray_shade(sp, L) ** (1.0 / 2.2)
        over(layer)
    small = cv2.resize(canvas, (W // ss, H // ss), interpolation=cv2.INTER_AREA)
    # AS MUCH LEAF AS THE SPRIGS THEMSELVES: brought down, needles a pixel wide
    # go soft, and the leaves' cut (0.38) would take more or less of them than
    # it takes of the photographs. The alpha is scaled so that the cut keeps
    # the same share of the picture.
    share = float((canvas[..., 3] > LEAF_CUT).mean())
    at = float(np.quantile(small[..., 3], 1.0 - share))
    old = small[..., 3].copy()
    new = np.clip(old * (LEAF_CUT / max(at, 0.05)), 0.0, 1.0)
    small[..., :3] *= (new / np.maximum(old, 1e-4))[..., None]
    small[..., 3] = new
    return small, (W * 0.5 / ss, (H - 4.0) / ss), root_s


def bleed(rgb, alpha):
    """Colour spread out from the leaves into what is cut away, so the smaller
    copies of the picture the engine makes do not take a dark rim."""
    solid = (alpha > 0.5).astype(np.float32)
    out = rgb * solid[..., None]
    have = solid.copy()
    for size in (3, 5, 9, 17, 33, 65, 129):
        c = cv2.blur(out, (size, size))
        w = cv2.blur(have, (size, size))
        fill = (have < 1e-3) & (w > 1e-3)
        out[fill] = c[fill] / w[fill][:, None]
        have[fill] = 1.0
    out[have < 1e-3] = rgb[alpha > 0.5].mean(axis=0)
    return out


def main():
    root = Path(sys.argv[1])
    sprigs = cut_sprigs(root / "source")
    assert len(sprigs) == 27, len(sprigs)
    used = pack(sprigs)
    atlas = np.zeros((SIZE, SIZE, 4), np.float32)          # premultiplied while it is built
    meta = dict(size=SIZE, sprig_ppm=SPRIG_PPM, leaf_tint=[float(v) for v in LEAF_TINT],
                bark_tint=[float(v) for v in BARK_TINT], sprigs=[], boughs=[])
    for s in sprigs:
        img = s["img"].astype(np.float32) / 255.0
        h, w = img.shape[:2]
        x, y = s["at"]
        img[..., :3] *= img[..., 3:4]
        atlas[y:y + h, x:x + w] = img
        meta["sprigs"].append(dict(
            cls=s["cls"], rect=[x, y, w, h], foot=[round(v, 2) for v in s["foot"]], tip=[round(v, 2) for v in s["tip"]],
            quad=[[round(float(px), 2), round(float(py), 2)] for px, py in s["quad"]]))
    fills = np.array([s["fill"] for s in sprigs])
    print("sprigs: 27 in %d rows of %d; of a sprig's rectangle the needles are %.0f%%, the card cut to it %.0f%%"
          % (used, SIZE, 100 * fills[:, 0].mean(), 100 * fills[:, 1].mean()))

    bark = np.asarray(Image.open(root / "textures" / "pine_bark_basecolor.jpg").convert("RGB"))
    y0 = used + PAD
    room_h = SIZE - y0 - PAD
    rng = np.random.default_rng(11)
    layouts = [bough_layout(L, rng, sprigs) for L in BOUGH_LENGTHS]
    # ONE SCALE FOR ALL SIX, the biggest that fits them in the room left: the
    # four long ones side by side, the two short ones stacked in a column.
    ppm = 240.0
    while True:
        pics = [paint_bough(L, lay, sprigs, ppm, bark) for L, lay in zip(BOUGH_LENGTHS, layouts)]
        wide = sum(max(pics[i][0].shape[1] for i in col) + PAD for col in BOUGH_COLUMNS)
        tall = max(sum(pics[i][0].shape[0] + PAD for i in col) - PAD for col in BOUGH_COLUMNS)
        if wide + BARK_W + 6 * PAD <= SIZE and tall <= room_h:
            break
        ppm -= 4.0
    x = PAD
    spots = [None] * len(pics)
    for col in BOUGH_COLUMNS:
        y = y0 + room_h
        for i in col:
            y -= pics[i][0].shape[0]
            spots[i] = (x, y)
            y -= PAD
        x += max(pics[i][0].shape[1] for i in col) + PAD
    fill = {3: [], 4: []}
    for i, ((pic, root_px, root_s), (px, py)) in enumerate(zip(pics, spots)):
        h, w = pic.shape[:2]
        atlas[py:py + h, px:px + w] = pic
        # THE CARD'S OUTLINE, a kite: three rows (root, widest, tip), and four for
        # a long limb seen near (which bends), from the root out: metres
        # along the limb from the card's root, and how far it reaches to the
        # left and the right of the limb there.
        seen = cv2.dilate((pic[..., 3] > 0.1).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        strips = {}
        for count in (3, 4):
            ys, l, r, area = best_rows(seen, count)
            strips[str(count)] = [[round(float(root_px[1] - ys[k]) / ppm, 4),
                                   round(max(0.01, float(root_px[0] - l[k]) / ppm), 4),
                                   round(max(0.01, float(r[k] - root_px[0]) / ppm), 4)] for k in range(count - 1, -1, -1)]
            fill[count].append(float((pic[..., 3] > LEAF_CUT).sum()) / area)
        meta["boughs"].append(dict(
            limb_length=BOUGH_LENGTHS[i], rect=[px, py, w, h], root=[round(px + root_px[0], 2), round(py + root_px[1], 2)],
            ppm=ppm, root_s=round(root_s, 4), strips=strips,
            sprays=[{k: (round(v, 4) if isinstance(v, float) else v) for k, v in sp.items()} for sp in layouts[i]]))
    print("boughs: %s m, %.0f px to the metre; sprays %s; leaf in a card of three rows %.0f%%, of four %.0f%%"
          % (BOUGH_LENGTHS, ppm, [len(l) for l in layouts], 100 * np.mean(fill[3]), 100 * np.mean(fill[4])))

    # THE BARK: the trunk's own tile, small, one above another down a strip.
    strip_h = (room_h // BARK_W) * BARK_W
    tile = np.asarray(Image.fromarray(bark).resize((BARK_W, BARK_W), Image.LANCZOS)).astype(np.float32) / 255.0
    bx, by = SIZE - PAD - BARK_W, SIZE - PAD - strip_h
    for k in range(strip_h // BARK_W):
        # (Every other tile upside down, so the joins are the same bark either side.)
        atlas[by + k * BARK_W:by + (k + 1) * BARK_W, bx:bx + BARK_W, :3] = tile if k % 2 == 0 else tile[::-1]
        atlas[by + k * BARK_W:by + (k + 1) * BARK_W, bx:bx + BARK_W, 3] = 1.0
    meta["bark"] = dict(rect=[bx, by, BARK_W, strip_h], tiles=strip_h // BARK_W)

    alpha = atlas[..., 3]
    rgb = atlas[..., :3] / np.maximum(alpha[..., None], 1e-4)
    rgb = bleed(np.clip(rgb, 0, 1), alpha)
    out = np.dstack([rgb, alpha])
    tex = root / "textures"
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(tex / "fir_atlas_basecolor.png", optimize=True)
    (tex / "fir_atlas.json").write_text(json.dumps(meta, indent=1))
    # ONE SPRIG ON ITS OWN, for the needles thrown up when a tree comes down
    # (SCRIPT_woodcutting.gd's particles, which take a whole picture each).
    x, y, w, h = meta["sprigs"][12]["rect"]
    one = np.zeros((256, 256, 4), np.float32)
    cut = cv2.resize(out[y:y + h, x:x + w], (int(round(w * 248.0 / max(w, h))), int(round(h * 248.0 / max(w, h)))), interpolation=cv2.INTER_AREA)
    one[..., :3] = cut[..., :3][cut[..., 3] > 0.5].mean(axis=0)
    oy_, ox_ = (256 - cut.shape[0]) // 2, (256 - cut.shape[1]) // 2
    one[oy_:oy_ + cut.shape[0], ox_:ox_ + cut.shape[1]] = cut
    Image.fromarray((np.clip(one, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(tex / "fir_sprig_basecolor.png", optimize=True)
    leaf = out[..., :3][(alpha > 0.5) & (np.arange(SIZE)[:, None] < used)]
    print("atlas: %d KB; the needles' mean colour %s" % ((tex / "fir_atlas_basecolor.png").stat().st_size // 1024,
                                                       (leaf.mean(axis=0) * 255).round(1)))


if __name__ == "__main__":
    main()
