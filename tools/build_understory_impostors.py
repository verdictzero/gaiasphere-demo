#!/usr/bin/env python3
"""The understory bushes' impostors, packed: the eight pictures of each bush that
tests/BAKE_understory_impostors.gd took (renders/understory_bake), brought down
and laid side by side in one atlas a bush (assets/understory/bush_<x>_impostor.png:
RGBA, eight views in a row, the first from +Z, each next an eighth of a turn on
toward +X), and each bush's entry in bushes.json given what its last level, a
single upright quad turned to the eye (SHADER_part_impostor.gdshader), needs.

    godot --path . --script res://tests/BAKE_understory_impostors.gd
    python3 tools/build_understory_impostors.py
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_power_impostors import view

ROOT = Path(__file__).resolve().parent.parent
BAKE = ROOT / "renders" / "understory_bake"
OUT = ROOT / "assets" / "understory"


def main():
    sizes = json.loads((BAKE / "sizes.json").read_text())
    listed = json.loads((OUT / "bushes.json").read_text())
    for bush in listed:
        s = sizes[bush["name"]]
        w, h = s["cell"]
        cells = [view(BAKE / ("%s_%d.png" % (bush["name"], v)), w, h) for v in range(s["views"])]
        atlas = np.hstack(cells)
        Image.fromarray((np.clip(atlas, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / ("bush_%s_impostor.png" % bush["name"]), optimize=True)
        bush["impostor"] = {"views": s["views"], "half_wide": round(s["half_wide"], 4), "tall": round(s["tall"], 4),
                            "mid": round(s["mid"], 4), "cell": [w, h]}
        print("bush %s: %d views of %d x %d" % (bush["name"], s["views"], w, h))
    (OUT / "bushes.json").write_text(json.dumps(listed, indent=1) + "\n")


if __name__ == "__main__":
    main()
