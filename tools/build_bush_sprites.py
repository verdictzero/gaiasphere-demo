#!/usr/bin/env python3
"""THE SPRITE PLANTS: the photographs in textures/source/bush_sprites,
grass_sprites, fireweed_sprites, cottongrass_sprites, sorrel_sprites and bunchberry_sprites (1.webp .., each a plant cut out on nothing) made, a set at a
time, into one picture the engine reads as a texture array, a plant a layer (SCRIPT_understory.gd draws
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
SRC = ROOT / "textures" / "source"
OUT = ROOT / "textures" / "flora"
# name, how many photographs, the canvas (wide, tall), whether only the largest
# piece is kept (a bush; a grass's seeds are pieces of their own, and all stay),
# and what the photographs are scaled by (a small weed needs no two thousand pixels)
SETS = [
    ("bush_sprites", 8, 1856, 1312, True, 1.0),
    ("grass_sprites", 4, 1024, 960, False, 1.0),
    ("fireweed_sprites", 4, 1088, 1856, False, 1.0),
    ("cottongrass_sprites", 4, 1408, 1216, False, 1.0),
    ("sorrel_sprites", 4, 736, 944, False, 0.5),
    ("bunchberry_sprites", 4, 912, 496, False, 0.5),
]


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


def build(name: str, count: int, wide: int, tall: int, one_piece: bool, scale: float) -> None:
    sheet = np.zeros((tall * count, wide, 4), np.uint8)
    for i in range(count):
        photo = Image.open(SRC / name / f"{i + 1}.webp").convert("RGBA")
        if scale != 1.0:
            photo = photo.resize((round(photo.width * scale), round(photo.height * scale)), Image.LANCZOS)
        a = np.asarray(photo).copy()
        solid = (a[..., 3] > 40).astype(np.uint8)
        if one_piece:
            n, lab, st, _ = cv2.connectedComponentsWithStats(solid, 8)
            big = 1 + int(np.argmax(st[1:, 4]))
            a[..., 3][lab != big] = 0
            x, y, w, h = (int(v) for v in st[big][:4])
        else:
            ys, xs = np.nonzero(solid)
            x, y, w, h = int(xs.min()), int(ys.min()), int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1)
        assert w <= wide and h <= tall, (name, i, w, h)
        cut = a[y:y + h, x:x + w]
        layer = np.zeros((tall, wide, 4), np.uint8)
        # (Its foot, the middle of its bottom rows, on the canvas's middle.)
        foot = np.nonzero(cut[h - 3:, :, 3].max(axis=0) > 127)[0]
        mid = int((foot.min() + foot.max()) / 2) if foot.size else w // 2
        left = int(np.clip(wide // 2 - mid, 0, wide - w))
        layer[tall - h:, left:left + w] = cut
        layer[..., :3] = bleed(layer[..., :3], layer[..., 3])
        sheet[i * tall:(i + 1) * tall] = layer
        print(f"{name} {i + 1}: {w} x {h} px, foot at {left + mid}")
    OUT.mkdir(parents=True, exist_ok=True)
    out = OUT / f"{name}.webp"
    Image.fromarray(sheet, "RGBA").save(out, "WEBP", quality=92, method=4, exact=True)
    print(out.name, out.stat().st_size // 1024, "KB,", wide, "x", tall, "a layer")


def main() -> None:
    import sys
    for each in SETS:
        if len(sys.argv) < 2 or each[0] in sys.argv[1:]:
            build(*each)


if __name__ == "__main__":
    main()
