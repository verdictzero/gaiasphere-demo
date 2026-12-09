# The conveyor kit, and what it carries

Used by `scripts/world/SCRIPT_conveyor.gd`; laid out in
`scenes/SCENE_conveyor_test.tscn`.

## conveyor_kit.glb

Six pieces, found by the start of their names. As handed over
(`conveyorBeltSimplePiecesExtrusionLogicRoutingTest.glb`), unchanged.

| piece | what is done with it |
|---|---|
| `conveyorBeltFrameExtrudeThis` | a slice of the belt's frame: its outline is swept along the belt's path |
| `conveyorBeltSurfaceExtrudeThis` | a slice of the belt itself: the same, drawn with `shaders/SHADER_conveyor_belt.gdshader` |
| `conveyorBeltSupportFrameSpaceTheseIntermittently` | a leg: one every `support_every` metres, stretched to the ground |
| `magicalObjectProducer` | makes cans; its mouth opens toward its -X |
| `magicalObjectConsumer` | takes cans; its mouth opens toward its -X |
| `magicalBeltSplitter` | in at its -X mouth, out turn about at its two +X mouths |

The belt runs along the kit's X, 2 m wide, its top 1.75 m off the floor. A
slice may be any length: only its cross-section is read, so a new frame or
belt profile is a new slice under the same name.

## wolf_cola.glb

"Wolf Cola" by Vaportrash (https://sketchfab.com/vaportrash),
https://sketchfab.com/3d-models/wolf-cola-e2fe9fbc1222408599b7781a16099eab,
licensed CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/). Its three
pictures cut down from the original to 512 pixels:

    python3 tools/import_glb_small.py wolf_cola.glb assets/conveyor/wolf_cola.glb 512
