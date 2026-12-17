# The conveyor kit, and what it carries

Used by `scripts/world/SCRIPT_conveyor.gd`; laid out in
`scenes/SCENE_conveyor_test.tscn`.

## belt_kit.glb

Nine pieces, found by their names. As handed over
(`better_belt_factory_stuff_2.glb`, 73 MB), with its pictures cut down to
1024 pixels:

    python3 tools/import_glb_small.py better_belt_factory_stuff_2.glb assets/conveyor/belt_kit.glb 1024 opaque

| piece | what is done with it |
|---|---|
| `conveyorBeltFrameExtrudeThis` | a slice of the belt's frame: its outline is swept along the belt's path |
| `conveyorBeltSurfaceExtrudeThis` | a slice of the belt itself: the same, drawn with `shaders/SHADER_conveyor_belt.gdshader` |
| `conveyorBeltSupportFrameSpaceTheseIntermittently` | a leg, 1.6 m: one every `support_every` metres, at its own size, its top under the frame |
| `conveyorBeltSupportFrameSpaceExtension(StackTheseUpAsNecessary)` | 3.2 m more of leg: as many under each leg as reach the ground, never stretched (the lowest goes into the ground) |
| `magicalObjectProducer` | makes cans; its mouth opens toward its -X |
| `magicalObjectConsumer` | takes cans; its mouth opens toward its +X |
| `splitter` | in at its +X mouth, out turn about at its two -X mouths |
| `storage_device` | a chest on the line: in at +X, put away in its `storage_slots` slots until full, then passed on out at -X; opened by hand like a chest |
| `gazebonium_refiner` | in at +X, each kept `refine_seconds`, out at -X |

Everything of the kit is used at `Conveyor.SCALE` (about 0.47) of its made size, so that a leg with the belt on it stands 0.9 m: half the player. The measures here are as made.

Green mouths take and open toward +X; red mouths give and open toward -X. The
belt runs along the kit's X, 2 m wide, its top 1.75 m off the floor (y = 0).
Each machine's legs go a metre below that floor, into the ground. A slice may
be any length: only its cross-section is read.

## wolf_cola.glb

"Wolf Cola" by Vaportrash (https://sketchfab.com/vaportrash),
https://sketchfab.com/3d-models/wolf-cola-e2fe9fbc1222408599b7781a16099eab,
licensed CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/). Its three
pictures cut down from the original to 512 pixels:

    python3 tools/import_glb_small.py wolf_cola.glb assets/conveyor/wolf_cola.glb 512
