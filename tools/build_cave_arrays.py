#!/usr/bin/env python3
"""THE CAVE'S TEXTURE ARRAYS (the user: "what textures will we use from polyhaven
for cave floor wall ceiling? all triplanar and blended ideally", and of the six
proposed: "ship it"): the six surfaces SHADER_cave.gdshader lays on the cave's
walls, as two Texture2DArrays (colour, normals), the way the ground's are
(tools/build_ground_arrays.py, whose layers' size and import these share).

    python3 tools/fetch_polyhaven.py rocks_ground_08 rock_ground   (then moved to textures/source)
    python3 tools/build_cave_arrays.py
    godot --headless --path . --import

The layer ORDER is the shader's (its L_* constants): change one, change the other.
"""
from pathlib import Path

import cv2
import numpy as np

import build_ground_arrays as ground

ROOT = Path(__file__).resolve().parent.parent
LAYERS = [
    "dark_rock_02",       # 0  the walls: the cliffs' own rock
    "lichen_rock",        # 1  the ceilings, and patches of the walls
    "mossy_rock",         # 2  by the mouth, as far as daylight goes
    "brown_mud_03",       # 3  the floors: wet trodden mud
    "rocks_ground_08",    # 4  the floors' edges and slopes: damp earth and stones
    "rock_ground",        # 5  gravel: the low rooms, and patches
]


def build(kind, out):
    rows = []
    for name in LAYERS:
        img = cv2.imread(str(ground.source(name, kind)), cv2.IMREAD_COLOR)
        rows.append(cv2.resize(img, (ground.SIDE, ground.SIDE), interpolation=cv2.INTER_AREA))
    dst = ROOT / "textures" / "cave" / out
    dst.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(dst), np.vstack(rows), [cv2.IMWRITE_JPEG_QUALITY, 92])
    imp = dst.with_name(dst.name + ".import")
    imp.write_text(ground.IMPORT.format(name=out, n=len(LAYERS)).replace("textures/terrain/", "textures/cave/"))
    print(out, len(LAYERS), "layers,", dst.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    build("basecolor", "cave_albedo.jpg")
    build("normal", "cave_normal.jpg")
