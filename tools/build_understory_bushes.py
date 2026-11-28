#!/usr/bin/env python3
"""THE UNDERSTORY BUSHES: five big evergreen bushes of different sizes, for the
floor of the wood, built the way the berry bush is built (tools/
build_berry_bush_domes.py: twig cards through the middle, leafy cards round the
outside, each leafy card made four small domes; six levels of detail), but
wearing two photographs of leaf rosettes instead of the viburnum's sprays.

    python3 tools/build_understory_bushes.py
    python3 tools/set_texture_imports.py && godot --headless --path . --import
    godot --path . --script res://tests/BAKE_understory_impostors.gd
    python3 tools/build_understory_impostors.py

Writes, into assets/understory:

    understory_basecolor.png, understory_normal.png
        the sheet, laid out as the viburnum's is (four cells by two): five cells
        of rosettes cut out of the two photographs (taken on blue; the blue keyed
        out and taken off the leaves' edges), three of twigs (the viburnum's own)
    bush_<a..e>_lod<0..5>.glb
        each bush at six finenesses, shape only (the sheet is put on by
        SCRIPT_understory.gd)
    bushes.json
        each bush's name, height and width

EACH BUSH IS THE BERRY BUSH'S OWN ARRANGEMENT OF CARDS, reshaped: stretched to
its own height and width, some of its leafy cards left out, each of the rest
pushed a little in or out, turned about its own middle (a rosette has no way
up) and given one of the five rosette cells.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_berry_bush_domes as domes

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "understory"
CELL = 1024
# name, height (m), how much wider than tall it is made, share of leafy cards left out, seed
BUSHES = [("a", 1.5, 1.0, 0.25, 11), ("b", 2.0, 1.15, 0.12, 23), ("c", 2.5, 1.0, 0.05, 37),
          ("d", 2.3, 1.45, 0.0, 41), ("e", 3.3, 1.2, 0.0, 59)]


def keyed(path):
    """A photograph on blue as RGBA: the blue out, and off the edges of the leaves."""
    im = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    over = b - np.maximum(r, g)
    alpha = 1.0 - np.clip((over - 18.0) / 70.0, 0.0, 1.0)
    # (Spill: no leaf is bluer than it is green.)
    b = np.where(alpha < 0.999, np.minimum(b, np.maximum(r, g) * 0.75), np.minimum(b, np.maximum(r, g)))
    rgb = np.dstack([r, g, b])
    solid = alpha > 0.6
    idx = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    rgb = np.where(solid[..., None], rgb, rgb[idx[0], idx[1]])          # the leaves' own colour under the clear
    out = Image.fromarray(np.dstack([rgb, alpha * 255.0]).clip(0, 255).astype(np.uint8), "RGBA")
    box = Image.fromarray((alpha > 0.3).astype(np.uint8) * 255).getbbox()
    side = max(box[2] - box[0], box[3] - box[1]) + 24
    mid = ((box[0] + box[2]) // 2, (box[1] + box[3]) // 2)
    crop = out.crop((mid[0] - side // 2, mid[1] - side // 2, mid[0] - side // 2 + side, mid[1] - side // 2 + side))
    return crop.resize((CELL, CELL), Image.LANCZOS)


def sheet():
    a = keyed(OUT / "source" / "leaf_rosettes_a.jpg")
    b = keyed(OUT / "source" / "leaf_rosettes_b.jpg")
    base = Image.new("RGBA", (CELL * 4, CELL * 2), (70, 90, 50, 0))
    nrm = Image.new("RGB", (CELL * 4, CELL * 2), (128, 128, 255))
    cells = [a, b, a.transpose(Image.ROTATE_90).transpose(Image.FLIP_LEFT_RIGHT), b.transpose(Image.ROTATE_270),
             b.transpose(Image.FLIP_TOP_BOTTOM)]
    for (cx, cy), picture in zip([(0, 0), (1, 0), (2, 0), (3, 0), (0, 1)], cells):
        base.paste(picture, (cx * CELL, cy * CELL))
    # The twigs: the viburnum's own three cells, colour and normal.
    was = Image.open(ROOT / "assets/berry_bush/viburnum_bush_T_viburnum_bush_basecolor.png").convert("RGBA")
    was_n = Image.open(ROOT / "assets/berry_bush/viburnum_bush_T_viburnum_bush_normal.png").convert("RGB")
    w = was.width // 4
    for cx in (1, 2, 3):
        box = (cx * w, w, (cx + 1) * w, 2 * w)
        base.paste(was.crop(box).resize((CELL, CELL), Image.LANCZOS), (cx * CELL, CELL))
        nrm.paste(was_n.crop(box).resize((CELL, CELL), Image.LANCZOS), (cx * CELL, CELL))
    base.save(OUT / "understory_basecolor.png", optimize=True)
    nrm.save(OUT / "understory_normal.png", optimize=True)
    print("sheet: %d x %d" % base.size)


def reshaped(cards, tall, wide, leave, seed):
    P, N, T, UV, I = (np.asarray(cards[k], np.float64 if k != "I" else np.int64) for k in ("P", "N", "T", "UV", "I"))
    P = P.copy(); UV = UV.copy()
    owner = list(range(len(P)))
    def find(x):
        while owner[x] != x:
            owner[x] = owner[owner[x]]; x = owner[x]
        return x
    for t in I:
        a, b, c = (find(int(v)) for v in t)
        owner[b] = a; owner[c] = a
    groups = {}
    for v in range(len(P)):
        groups.setdefault(find(v), []).append(v)
    height = P[:, 1].max()
    heart = np.array([0.0, height * 0.5, 0.0])
    keep = np.ones(len(P), bool)
    spray_cells = [(0, 0), (1, 0), (2, 0), (3, 0), (0, 1)]
    for verts in groups.values():
        verts = np.array(verts)
        mid = UV[verts].mean(axis=0)
        cell = (int(mid[0] * 4), int(mid[1] * 2))
        if cell not in domes.LEAF_CELLS or len(verts) != 4:
            continue
        centre = P[verts].mean(axis=0)
        # (A card and its twin, back to back, are dealt with alike: by where they are.)
        rng = np.random.default_rng([seed, *(np.round(centre * 50).astype(int) + 1000)])
        if rng.random() < leave:
            keep[verts] = False
            continue
        out = centre - heart
        out /= max(np.linalg.norm(out), 1e-6)
        turn = rng.uniform(0, 2 * np.pi)
        e0 = P[verts[1]] - P[verts[0]]
        nrm = np.cross(e0, P[verts[2]] - P[verts[0]])
        if np.linalg.norm(nrm) < 1e-9:
            nrm = np.cross(e0, P[verts[3]] - P[verts[0]])
        nrm /= np.linalg.norm(nrm)
        if np.dot(nrm, out) < 0:
            nrm = -nrm                              # (the twin's normal is the other way: the same turn for both)
        c, s = np.cos(turn), np.sin(turn)
        push = out * rng.uniform(-0.1, 0.16)
        grow = rng.uniform(0.95, 1.3)
        new_cell = spray_cells[rng.integers(len(spray_cells))]
        for v in verts:
            d = (P[v] - centre) * grow
            P[v] = centre + push + d * c + np.cross(nrm, d) * s + nrm * np.dot(nrm, d) * (1 - c)
            local = UV[v] * [4, 2] - cell
            UV[v] = (np.array(new_cell) + local) / [4, 2]
    # Its own height and width.
    k = tall / height
    P = P * [k * wide, k, k * wide]
    faces = np.array([t for t in I if keep[t].all()])
    used = np.unique(faces)
    at = -np.ones(len(P), int); at[used] = np.arange(len(used))
    return dict(P=P[used].tolist(), N=N[used].tolist(), T=T[used].tolist(), UV=UV[used].tolist(), I=at[faces].tolist())


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sheet()
    cards = json.loads((ROOT / "assets/berry_bush/source/viburnum_cards.json").read_text())
    listed = []
    for name, tall, wide, leave, seed in BUSHES:
        mine = reshaped(cards, tall, wide, leave, seed)
        counts = []
        for level, (split, grid, share) in enumerate(domes.LODS):
            shape = domes.build(mine, split, grid, share)
            domes.write(OUT / ("bush_%s_lod%d.glb" % (name, level)), shape)
            counts.append(len(shape[4]) // 3)
        p = np.asarray(mine["P"])
        listed.append(dict(name=name, height=round(float(p[:, 1].max()), 2),
                           width=round(float(max(np.ptp(p[:, 0]), np.ptp(p[:, 2]))), 2), triangles=counts))
        print("bush %s: %.1f m tall, %.1f m across, %s" % (name, listed[-1]["height"], listed[-1]["width"], counts))
    (OUT / "bushes.json").write_text(json.dumps(listed, indent=1) + "\n")


if __name__ == "__main__":
    main()
