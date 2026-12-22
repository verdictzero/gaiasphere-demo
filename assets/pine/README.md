# Scots pines

Sixteen of them, made from the "Realistic pine tree pack for games" by Ilya Kurilo.
Y-up, metres, origin at the foot of the trunk, all on one set of textures.

**The pack is a bought one, with a licence.** What is in this folder was made from it and
can be taken out of it again. Read the terms it was bought under before it goes anywhere
public. (Only this README and the code in `tools/`, `shaders/`, `scripts/` and `tests/`
are ours.)

## Using one

These are the trees of the island's wood (`scripts/world/SCRIPT_flora.gd` plants them, and
says which grows where; `SCRIPT_woodcutting.gd` fells them). To use one anywhere else, drop
`<tree>/<tree>.tscn` into a scene. It is a `StaticBody3D` with its five levels of detail,
handing over by distance, and its collision. Nothing else to set.

To look at them all, walk among them and into them:

    godot --path . res://scenes/SCENE_pine_test.tscn

(C shows the collision, L holds a level of detail, T and G move the hour, M the weather.)

For many of one tree, put `<tree>_lod0..4.res` on `MultiMeshInstance3D`s: the materials
are on the meshes already. Set the instance uniforms `lod_in` and `lod_out` on each (see
`shaders/SHADERINC_lod_fade.gdshaderinc`; the scenes hand over at 0.8, 1.6, 2.6 and 4 times
the tree's height, the island's wood at 8, 16, 27 and 50 m). Far off, any kind's LOD4 will do
for all sixteen at once: give the instances custom data, x the kind's number (0 to 15, as in
the table), with the mesh of kind 0.

| Tree | In the pack | Height | Crown | LOD0 | LOD1 | LOD2 | LOD3 | Capsules | Trunk at 1.3 m |
|---|---|---|---|---|---|---|---|---|---|
| `pine_tall_a` | Hight_1 | 27 m | 10.2 m | 12,931 | 6,483 | 2,688 | 1,173 | 5 | 45 cm |
| `pine_tall_b` | Hight_2 | 29 m | 9.3 m | 11,738 | 6,390 | 2,439 | 1,158 | 4 | 50 cm |
| `pine_tall_c` | Hight_3 | 27 m | 11.2 m | 11,488 | 6,742 | 2,617 | 1,076 | 4 | 39 cm |
| `pine_tall_d` | Hight_4 | 23 m | 8.8 m | 10,209 | 6,172 | 2,410 | 915 | 2 | 37 cm |
| `pine_tall_e` | Hight_5 | 23 m | 9.7 m | 8,732 | 4,967 | 2,243 | 1,077 | 2 | 32 cm |
| `pine_wide_a` | Wide_1 | 26 m | 12.5 m | 14,474 | 8,336 | 4,269 | 1,719 | 3 | 47 cm |
| `pine_wide_b` | Wide_2 | 25 m | 13.8 m | 17,185 | 10,419 | 4,008 | 2,502 | 8 | 77 cm |
| `pine_wide_c` | Wide_3 | 25 m | 15.0 m | 14,525 | 9,040 | 3,788 | 2,256 | 6 | 71 cm |
| `pine_wide_d` | Wide_4 | 27 m | 16.4 m | 14,324 | 8,312 | 3,853 | 1,980 | 8 | 65 cm |
| `pine_wide_e` | Wide_5 | 26 m | 16.7 m | 18,582 | 10,272 | 4,389 | 2,562 | 17 | 75 cm |
| `pine_wide_f` | Wide_6 | 26 m | 15.2 m | 18,755 | 9,964 | 4,107 | 2,106 | 19 | 70 cm |
| `pine_wide_g` | Wide_7 | 23 m | 16.1 m | 13,932 | 7,341 | 3,252 | 2,068 | 9 | 60 cm |
| `pine_wide_h` | Wide_8 | 23 m | 15.0 m | 14,910 | 7,972 | 3,275 | 2,158 | 8 | 48 cm |
| `pine_crooked_a` | crooked_1 | 15 m | 9.1 m | 8,838 | 4,651 | 1,961 | 888 | 16 | 28 cm |
| `pine_crooked_b` | crooked_2 | 16 m | 7.4 m | 12,324 | 6,676 | 3,005 | 1,239 | 16 | 28 cm |
| `pine_crooked_c` | crooked_3 | 19 m | 9.1 m | 16,869 | 9,904 | 4,020 | 1,192 | 15 | 37 cm |

LOD3 is ours, not the author's: LOD2 with fewer sprays of needles, each bigger, and thinner
limbs simplified. LOD4 is one card of two triangles, showing whichever of the author's
eight pictures of the tree was taken from nearest where the eye is.

## What is here

- `<tree>/<tree>_lod0..3.res`: two surfaces, `bark` (solid) and `needles` (all that has
  holes in it: needles, bare twigs, flakes of bark). Two draw calls a tree.
- `<tree>/<tree>_lod4.res`: the card. No shadow.
- `MAT_pine_billboard.tres`: shared by all sixteen; where each picture is on the sheet, and
  how big it is in metres, are in it.
- `MAT_pine_bark.tres`, `MAT_pine_needles.tres`: shared by all sixteen. `tint`,
  `bark_tint`, `normal_strength`, `crevice` (how dark the bark's cracks are) and the wind
  are there to be changed, and a rebuild keeps what was set.
- `textures/pine_atlas_*`: colour with alpha, normal (OpenGL), and ORM: red is occlusion,
  green roughness, blue how much light needles let through. 4096, the ORM 2048.
- `textures/pine_impostors_*`: colour and normal of all the trees' pictures, 4096: four by
  four trees, 1024 to a tree.
- `manifest.json`: sizes, triangle counts, and every capsule in numbers.

All told about 90 MB of video memory, compressed: 45 for the atlas, 43 for the pictures.

Vertex data: `UV2.x` is the height up the tree, 0 to 1. `COLOR` is the crown's own shade
(red), the way out along a limb (green) and that limb's beat (blue), which is how the
wind moves the limbs apart from the trunk without tearing them off it.

## Collision

Capsules, end to end along the trunk as it is modelled, bends and all, up to where it is
14 cm thick; along a second stem where a tree forks; and along limbs low and thick enough
to walk into. On layer 1, as the ground is. The needles have none.

`tests/CHECK_pines.gd` measures it from sixteen sides at four heights: bark and shape
agree to 10 cm on every tree, and to 20 cm among the roots.

The body has as metadata `girth`, the trunk's radius at 1.3 m, and `crown`, what of the tree
gives shade: its middle, how far it goes up and down from there, and how far to the side.

## Known, and left as it is

- **The furrowed bark's normal map is of another piece of bark** than its colour. It is so
  in every version of the pack. It reads as bark, but the cracks do not line up.
- **LOD4 has no picture from above.** Seen from high in the air the far trees are cards
  standing up. (The pack has such a picture, and it is not used: a second card for it
  would be a second lot of every far tree.)

## Rebuild

`tools/build_pines.py` says what is in the pack, which of it is used, and what had to be
put right. It needs the pack's `.zip`, which is not in the repository.

    pip install numpy pillow scipy
    python3 tools/build_pines.py /path/to/realistic-pine-tree-pack-for-games.zip
    godot --headless --path . --import
    python3 tools/set_texture_imports.py assets/pine
    godot --headless --path . --import
    godot --headless --path . --script res://tools/build_pines.gd
    godot --headless --path . --script res://tests/CHECK_pines.gd
    godot --path . --script res://tests/RENDER_pines.gd -- --out=/some/folder
