# Fir trees

24 firs made by `tools/build_fir.py` from photographed sprigs: saplings and
young firs (no trunk to cut, nothing to walk into) and four sizes of tree, four of
each, each its own structure (spire, broad open-grown, wind-flagged leaner, forked,
bare-trunked with dead limbs, broken-topped snag). glTF 2.0, Y-up, metres, origin at
the trunk base.

Triangle counts per level:

| Fir | Class | Height | Width | LOD0 | LOD1 | LOD2 | LOD3 | Far card |
|---|---|---|---|---|---|---|---|---|
| `fir_sapling_a` | sapling | 1.2 m | 0.9 m | 54 | 18 | – | – | 8 |
| `fir_sapling_b` | sapling | 1.8 m | 1.4 m | 72 | 28 | – | – | 8 |
| `fir_sapling_c` | sapling | 2.5 m | 1.4 m | 58 | 20 | – | – | 8 |
| `fir_sapling_d` | sapling | 3.2 m | 2.3 m | 126 | 44 | – | – | 8 |
| `fir_young_a` | young | 4.5 m | 4.0 m | 656 | 318 | 98 | – | 8 |
| `fir_young_b` | young | 5.6 m | 3.3 m | 630 | 328 | 100 | – | 8 |
| `fir_young_c` | young | 6.6 m | 4.7 m | 594 | 244 | 66 | – | 8 |
| `fir_young_d` | young | 8.0 m | 6.3 m | 1,482 | 538 | 124 | – | 8 |
| `fir_small_a` | small | 11.0 m | 7.0 m | 2,440 | 891 | 553 | 188 | 8 |
| `fir_small_b` | small | 14.0 m | 7.9 m | 2,888 | 1,043 | 636 | 212 | 8 |
| `fir_small_c` | small | 12.5 m | 5.7 m | 2,004 | 737 | 567 | 200 | 8 |
| `fir_small_d` | small | 15.0 m | 10.9 m | 4,598 | 1,301 | 750 | 242 | 8 |
| `fir_medium_a` | medium | 20.0 m | 9.3 m | 4,330 | 1,967 | 1,140 | 354 | 8 |
| `fir_medium_b` | medium | 23.0 m | 9.5 m | 2,892 | 1,887 | 1,087 | 340 | 8 |
| `fir_medium_c` | medium | 19.0 m | 12.3 m | 2,748 | 1,318 | 848 | 308 | 8 |
| `fir_medium_d` | medium | 24.5 m | 10.1 m | 3,560 | 2,287 | 1,319 | 414 | 8 |
| `fir_tall_a` | tall | 30.0 m | 11.8 m | 3,036 | 2,470 | 1,343 | 396 | 8 |
| `fir_tall_b` | tall | 33.0 m | 11.5 m | 2,858 | 2,324 | 1,272 | 382 | 8 |
| `fir_tall_c` | tall | 28.5 m | 14.4 m | 4,472 | 2,527 | 1,385 | 414 | 8 |
| `fir_tall_d` | tall | 35.0 m | 9.6 m | 2,004 | 1,701 | 808 | 250 | 8 |
| `fir_giant_a` | giant | 40.0 m | 12.9 m | 3,416 | 2,668 | 1,412 | 416 | 8 |
| `fir_giant_b` | giant | 44.0 m | 12.4 m | 3,098 | 2,464 | 1,304 | 386 | 8 |
| `fir_giant_c` | giant | 38.0 m | 14.8 m | 1,942 | 1,534 | 676 | 210 | 8 |
| `fir_giant_d` | giant | 47.0 m | 11.1 m | 3,368 | 2,807 | 1,470 | 426 | 8 |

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
- `impostors/fir_cards_basecolor.png` (4096 × 3520) and `fir_cards_normal.png`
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
