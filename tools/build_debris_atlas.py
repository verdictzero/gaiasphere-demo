#!/usr/bin/env python3
"""The mechanical debris, cut out: four photographs of broken machine parts laid
out on magenta (assets/debris/source) made one sheet of pieces, each in its own
square cell, for particles to pick from at random (scripts/fx/SCRIPT_debris.gd).

    python3 tools/build_debris_atlas.py
    python3 tools/set_texture_imports.py && godot --headless --path . --import

Writes assets/debris/mech_bits.png: COLUMNS x COLUMNS cells of CELL pixels. The
magenta is keyed out and taken off the pieces' edges; each piece is whatever
holds together in a photograph once the magenta is gone; the biggest
COLUMNS * COLUMNS of them are kept, each fitted to its cell.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "debris" / "source"
COLUMNS = 8
CELL = 128


def pieces(path):
    im = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    pink = np.minimum(r, b) - g
    alpha = 1.0 - np.clip((pink - 55.0) / 75.0, 0.0, 1.0)
    # (Spill: nothing here is pinker than it is anything else.)
    edge = alpha < 0.999
    cap = np.maximum(g * 1.15, (r + b) * 0.25)
    r = np.where(edge, np.minimum(r, np.maximum(cap, g)), r)
    b = np.where(edge, np.minimum(b, np.maximum(cap, g)), b)
    solid = alpha > 0.5
    lab, n = ndi.label(ndi.binary_dilation(solid, iterations=6))
    rgb = np.dstack([r, g, b])
    idx = ndi.distance_transform_edt(~(alpha > 0.7), return_distances=False, return_indices=True)
    rgb = np.where((alpha > 0.7)[..., None], rgb, rgb[idx[0], idx[1]])
    out = []
    for k, box in enumerate(ndi.find_objects(lab)):
        mine = (lab[box] == k + 1) & solid[box]
        if mine.sum() < 3500:
            continue
        cut = np.dstack([rgb[box], np.where(lab[box] == k + 1, alpha[box], 0.0) * 255.0]).clip(0, 255).astype(np.uint8)
        out.append((int(mine.sum()), Image.fromarray(cut, "RGBA")))
    return out


def main():
    found = []
    for path in sorted(SRC.glob("*.jpg")):
        got = pieces(path)
        print("%s: %d pieces" % (path.name, len(got)))
        found += got
    found.sort(key=lambda p: -p[0])
    keep = [p[1] for p in found[:COLUMNS * COLUMNS]]
    rng = np.random.default_rng(7)
    rng.shuffle(keep)
    sheet = Image.new("RGBA", (COLUMNS * CELL, COLUMNS * CELL), (90, 85, 80, 0))
    for i in range(COLUMNS * COLUMNS):
        piece = keep[i % len(keep)]
        k = (CELL - 8) / max(piece.size)
        small = piece.resize((max(int(piece.width * k), 1), max(int(piece.height * k), 1)), Image.LANCZOS)
        x = (i % COLUMNS) * CELL + (CELL - small.width) // 2
        y = (i // COLUMNS) * CELL + (CELL - small.height) // 2
        sheet.paste(small, (x, y))
    sheet.save(ROOT / "assets" / "debris" / "mech_bits.png", optimize=True)
    print("sheet: %d pieces kept of %d, %d x %d" % (len(keep), len(found), sheet.width, sheet.height))


if __name__ == "__main__":
    main()
