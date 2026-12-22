#!/usr/bin/env python3
"""Regenerate assets/fir/README.md from manifest.json:  python3 tools/write_readme.py assets/fir"""
import json
import sys
from pathlib import Path

out = Path(sys.argv[1])
man = json.loads((out / "manifest.json").read_text())
sheet = man["card_sheet"]
rows = []
for t in man["firs"]:
    tris = [f'{l["triangles"]:,}' for l in t["lods"]]
    tris += ["–"] * (4 - len(tris))
    rows.append(f'| `{t["name"]}` | {t["cls"]} | {t["height"]:.1f} m | {2 * t["radius"]:.1f} m | {" | ".join(tris)} | 8 |')

(out / "README.md").write_text(f"""# Fir trees

{len(man["firs"])} firs made by `tools/build_fir.py` from photographed sprigs: saplings and
young firs (no trunk to cut, nothing to walk into) and four sizes of tree, four of
each, each its own structure (spire, broad open-grown, wind-flagged leaner, forked,
bare-trunked with dead limbs, broken-topped snag). glTF 2.0, Y-up, metres, origin at
the trunk base.

Triangle counts per level:

| Fir | Class | Height | Width | LOD0 | LOD1 | LOD2 | LOD3 | Far card |
|---|---|---|---|---|---|---|---|---|
{chr(10).join(rows)}

## Levels

- `<fir>/<fir>_lod0.gltf` – at hand. Bark trunk and limbs; every spray of every limb a
  card cut to its sprig's outline (six corners, not a rectangle of mostly nothing).
- `_lod1.gltf` – the same limbs, each one card: a picture of the whole bough, composed
  from the same sprigs by the same layout, folded along its spine.
- `_lod2.gltf` – one surface (the trunk is drawn from the leaf atlas's bark strip):
  one draw a tree.
- `_lod3.gltf` – the same, limbs as two-triangle diamonds, four in five kept and widened.
- Young firs have three levels and saplings two, ending in the same way.
- The far card is not a file: every far fir of every kind is one five-row mesh
  (`Flora._fir_card_mesh`), told which fir it is per instance, cut to that fir's outline
  and reading its picture from one sheet. One draw for all the far firs of a map square.

`manifest.json` lists every file with its counts, and each fir's far card: its outline
(`rows`), its rectangle in the sheet and how much of that rectangle is tree.
`scripts/world/DATA_firs.gd` is the same table for the game, written by the same run.

## Textures (`textures/`)

- `fir_atlas_basecolor.png` – 2048², alpha-cut (0.38). The 27 sprigs, six composed
  boughs and a strip of bark. `fir_atlas.json` says where each is, its size in metres,
  its outline and every bough's sprays.
- `fir_sprig_basecolor.png` – one sprig alone, for the fronds a felled tree throws up.
- `pine_bark_*` – the trunk, tiling. Base colour / normal (OpenGL) / ORM.
  Source: [Poly Haven "Pine Bark"](https://polyhaven.com/a/pine_bark), CC0.
- `impostors/fir_cards_basecolor.png` ({sheet[0]} × {sheet[1]}) and `fir_cards_normal.png`
  (half that) – every fir's far card, packed. Rendered in the engine from the nearest
  mesh with the game's own leaf and bark shaders, unlit; lit in the game by
  `SHADER_impostor.gdshader` as the round crown it stands for.
- `source/sprigs/sheet_*.webp` – the photographs: three sheets of nine sprigs.

Vertex data: `TEXCOORD_1` = wind (x: sway weight, 0 at the trunk base rising toward
branch tips; y: per-limb phase 0..1). `COLOR_0` on leaves = baked shade (darker
inside the crown and under it). Leaf cards are single-sided on purpose with an
outward "volume" normal; the material draws both faces.

## Rebuild

    pip install numpy pillow opencv-python
    python3 tools/build_fir_atlas.py assets/fir          # only if the sprigs change
    python3 tools/build_fir.py assets/fir
    godot --headless --path . --import
    godot --path . --script res://tools/bake_tree_impostors.gd -- --out=/tmp/fir_cards
    python3 tools/pack_tree_impostors.py /tmp/fir_cards assets/fir
    python3 tools/set_texture_imports.py
    godot --headless --path . --import
    python3 tools/write_readme.py assets/fir

New `.gltf.import` files must have `meshes/generate_lods=false` and
`meshes/create_shadow_meshes=false` (copy the parameters of an existing fir's).

Sizes and structures are the `FIRS` table at the top of `tools/build_fir.py`; add a
row to get another fir. `tests/RENDER_fir.gd` draws them all, every level side by
side, and the last mesh beside its far card under the sun from four sides.
""")
