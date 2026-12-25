# The angler bass: model notes

A bloated largemouth bass crossed with an anglerfish: needle teeth, a throat full of tentacles, and a glowing lure with a living eye in it. Old hooks and snapped line are still stuck in its lip.

## At a glance

| | |
|---|---|
| File | `anglerbass.glb` (glTF 2.0 binary, textures embedded) |
| Size | about 1.4 MB |
| Geometry | 3,371 triangles, 2,582 vertices, one mesh, one material |
| Rig | 96 bones, up to 4 weights per vertex; 66 of the bones are tentacles |
| Textures | `anglerbass_atlas.png` (512 x 512, with transparency) and `anglerbass_glow.png` (what lights up) |
| Scale | 1 unit = 1 metre; about 3.5 m from jaw to tail |
| Axes | Y up, faces +Z |
| Origin | On the lake bed; the fish floats with its middle 1.35 m above it |

It passes the Khronos glTF validator with no errors or warnings. I checked it in three.js. I have not opened it in Unity, Unreal, Godot or Blender.

## Settings to check on import

- **Keep scale animation on.** The tentacles hide by shrinking `tentN_1` to 0.02. Without scale tracks, all eleven stick straight out.
- **Alpha cutout, not blending,** with a cutoff of 0.5. The torn fin edges and holes come from the texture's transparency.
- **Both sides visible.** The fins are single sheets, and the inside of the mouth is modelled.
- **Glow.** The second texture is the emissive map: the lure, its eye, and dots along the tentacles.
- **Put a light on the lure.** Attach a yellow-green point light to the `bulb` bone. Most of the mood comes from this.

## Animation clips

Baked at 15 frames per second. Nothing moves the root bone, so your code moves the fish.

| Clip | Length | Loop | Move speed | Notes |
|---|---|---|---|---|
| `Idle` | 5.0 s | yes | | Hangs in place, tentacle tips spilling over its teeth |
| `Swim` | 1.2 s | yes | about 1.3 m/s | |
| `Dart` | 0.53 s | yes | about 4.6 m/s | Mouth open, fins flat |
| `Bait` | 6.0 s | yes | | Goes still and dangles the lure while the mouth slowly opens |
| `Gulp` | 1.5 s | no | | Suction strike: fully open at 0.42 s, snaps shut by 0.78 s |
| `Bloom` | 4.0 s | no | | Mouth opens to its limit at 0.85 to 1.0 s, tentacles out until about 3 s |
| `Crawl` | 2.4 s | yes | 0.70 m/s | Walks the lake bed on eight tentacles; keep the origin on the ground |
| `Thrash` | 1.6 s | no | | Head-shaking like a hooked bass |
| `Hurt` | 0.8 s | no | | |
| `Death` | 5.0 s | no | | Rolls belly-up and drifts up about 0.6 m |

- Only `Crawl` needs an exact speed match, because its feet touch the ground. The swimming speeds can be anything that looks right.
- For `Gulp`, pull prey towards the `jaw` bone from 0.34 s and remove it at about 0.62 s.
- glTF has no standard loop setting. Turn looping on in your engine; each clip also has a custom `extras.loop` value.

## Useful bones

| Bone | What it does | Movement relative to its rest pose |
|---|---|---|
| `jaw` | Lower jaw | X: up to about +70 |
| `head` | Lifts with the jaw for the full gape | X: down to about -25 |
| `gill_L`, `gill_R` | Gill covers, with red gills underneath | Y: + left, - right, up to about 40 |
| `spine1` to `spine3`, `tail` | Swimming bend | Y: delay each slightly behind the last |
| `lure1` to `lure5`, `bulb` | The stalk and the light | X swings it forward and back |
| `tent1_1` to `tent11_6` | Tentacles, throat to tip | Modelled straight along +Z |
| `pec1`, `pec2`, `pelvic` (`_L`, `_R`), `dorsal1`, `dorsal2`, `anal` | Fins | |
| `eye1_ball`, `eye2_ball` | Its own eyes, no lids | Aim along local +Z |
| `eye3_ball`, `eye3_lid_up`, `eye3_lid_low` | The eye in the lure | Lids on X: +54 and -46 is closed |

## Behaviour

A GLB cannot contain AI. This is the logic the web demo uses:

| State | Goes to |
|---|---|
| Idle | Swim 50%, Bait 22%, Crawl 16%, Thrash 12% |
| Swim to a random point | Idle, Bait or Dart, roughly evenly; sometimes keeps swimming |
| Bait | Bloom 55%, Dart 25%, Swim 20% |
| Dart at the player | Gulp on arrival |
| Crawl towards the player | Bloom on arrival |
| Minnow nearby (within 2.6 m) | Gulp |
| Minnow further off | Swim or Dart at it, or Bait |

During `Bait`, minnows swim towards the light by themselves. When one touches the lure, the fish strikes.

It turns at up to 0.95 radians per second, or 2.8 while darting. Bank it slightly into turns. Crossfade over 0.3 s, or 0.1 s into `Gulp` and `Hurt`.

## Getting the look

The PS1 steps are the same as for the other models: nearest-neighbour textures, a 320 x 240 render, 15 updates per second, 5-bit colour with dither, and the vertex shader from the Grafton model's `NOTES.md`. For the water, the demo adds short green fog, a slow ripple of about 0.3% across the finished image, drifting silt, bubbles from the gills, and a moving light pattern on the ground. Those are effects in the page, not part of the model.
