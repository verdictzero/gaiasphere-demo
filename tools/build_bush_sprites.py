#!/usr/bin/env python3
"""THE WOOD'S SPRITE BUSHES: the eight photographs in textures/source/bush_sprites
(1.webp .. 8.webp, each a bush cut out on nothing) made into one picture the
engine reads as a texture array, a bush a layer (SCRIPT_understory.gd draws
them, SHADER_bush_sprite.gdshader).

Each is cut down to the bush itself (the largest piece of it: specks left by
the cutting-out go), stood on the bottom middle of a canvas all eight share, at
the size it was photographed, so one pixel is the same length in every layer.
The colour under the cut-away part is filled from the leaves beside it, so the
smaller copies of the picture the engine makes do not take a dark rim.

    python3 tools/build_bush_sprites.py
    godot --headless --path . --import
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "textures" / "source" / "bush_sprites"
OUT = ROOT / "textures" / "flora" / "bush_sprites.webp"
COUNT = 8
WIDE, TALL = 1856, 1312


def bleed(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """Colour spread out from the bush into what is cut away."""
    solid = (alpha > 127).astype(np.float32)
    out = rgb.astype(np.float32) * solid[..., None]
    have = solid.copy()
    for size in (3, 7, 15, 31, 63, 127, 255):
        c = cv2.blur(out, (size, size))
        w = cv2.blur(have, (size, size))
        fill = (have < 1e-3) & (w > 1e-3)
        out[fill] = c[fill] / w[fill][:, None]
        have[fill] = 1.0
    mean = rgb[alpha > 127].mean(axis=0)
    out[have < 1e-3] = mean
    return np.clip(out, 0, 255).astype(np.uint8)


def main() -> None:
    sheet = np.zeros((TALL * COUNT, WIDE, 4), np.uint8)
    for i in range(COUNT):
        a = np.asarray(Image.open(SRC / f"{i + 1}.webp").convert("RGBA")).copy()
        n, lab, st, _ = cv2.connectedComponentsWithStats((a[..., 3] > 40).astype(np.uint8), 8)
        big = 1 + int(np.argmax(st[1:, 4]))
        a[..., 3][lab != big] = 0
        x, y, w, h = (int(v) for v in st[big][:4])
        assert w <= WIDE and h <= TALL, (i, w, h)
        cut = a[y:y + h, x:x + w]
        layer = np.zeros((TALL, WIDE, 4), np.uint8)
        # (Its foot, the middle of its bottom row of stems, on the canvas's middle.)
        foot = np.nonzero(cut[h - 3:, :, 3].max(axis=0) > 127)[0]
        mid = int((foot.min() + foot.max()) / 2) if foot.size else w // 2
        left = int(np.clip(WIDE // 2 - mid, 0, WIDE - w))
        layer[TALL - h:, left:left + w] = cut
        layer[..., :3] = bleed(layer[..., :3], layer[..., 3])
        sheet[i * TALL:(i + 1) * TALL] = layer
        print(f"{i + 1}: {w} x {h} px, foot at {left + mid}")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(sheet, "RGBA").save(OUT, "WEBP", quality=92, method=4, exact=True)
    print(OUT.name, OUT.stat().st_size // 1024, "KB,", WIDE, "x", TALL, "a layer")


if __name__ == "__main__":
    main()
