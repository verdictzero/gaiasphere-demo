# Mothman: model notes

A tall, gaunt, furred figure with almost no neck, glowing red eyes, feathered antennae and moth wings that wrap around him like a cloak. An original design built from the 1966 Point Pleasant witness reports.

## At a glance

| | |
|---|---|
| File | `mothman.glb` (glTF 2.0 binary, textures embedded) |
| Size | about 1 MB |
| Geometry | 2,580 triangles, 2,037 vertices, one mesh, one material |
| Rig | 60 bones, up to 4 weights per vertex |
| Textures | `mothman_atlas.png` (512 x 512, with transparency) and `mothman_glow.png` (what lights up) |
| Scale | 1 unit = 1 metre; 2.37 m to the top of the head, about 4.8 m wingspan |
| Axes | Y up, faces +Z, origin on the ground between the feet |

It passes the Khronos glTF validator with no errors or warnings. I checked it in three.js. I have not opened it in Unity, Unreal, Godot or Blender.

## Material settings to check on import

- **Alpha cutout, not blending.** The wing outlines, holes and antenna combs are cut by the texture's transparency. Use a cutoff of 0.5.
- **Both sides visible.** Each wing is a single sheet.
- **Glow.** The second texture is the emissive map. Add bloom if you have it, and let the eyes fade less in fog than the body does.

## Animation clips

Baked at 15 frames per second. Nothing moves the root bone. The flying clips stay near ground level too, so your code sets both position and height.

| Clip | Length | Loop | Notes |
|---|---|---|---|
| `Idle` | 6.0 s | yes | Wings folded; head snaps at 3.3 s |
| `Walk` | 1.7 s | yes | Awkward shuffle; move at 0.62 m/s |
| `Unfurl` | 4.0 s | no | Wings snap open by 0.95 s, folds from 3.2 s |
| `Takeoff` | 1.1 s | no | Crouch, then straight up; start lifting him at 0.5 s |
| `Hover` | 0.8 s | yes | Upright, one wingbeat per loop |
| `Fly` | 0.8 s | yes | Body level, one wingbeat per loop; the demo uses 4.8 m/s |
| `Glide` | 4.0 s | yes | Wings rigid; the demo uses 4.0 m/s |
| `Land` | 1.2 s | no | Feet should touch down at 0.6 s |
| `Dive` | 1.6 s | no | Claws forward; contact at 0.85 s, then climbs away |
| `Feed` | 2.6 s | no | Uncoils a long proboscis; stab lands at 0.80 s, drinks until 1.9 s |
| `Hurt` | 0.8 s | no | |
| `Death` | 4.8 s | no | Falls on his back, wings flutter, legs curl up |

- If he dies in the air, drop him with gravity while `Death` plays.
- Bank him into turns by rolling the root up to about 40 degrees.
- `Feed` reaches about 1.5 m past his face, aimed down and forward.
- glTF has no standard loop setting. Turn looping on in your engine; each clip also has a custom `extras.loop` value.

## Useful bones

Left-side names end in `_L`, right-side in `_R`.

| Bone | What it does |
|---|---|
| `forewing1` to `forewing3` | Shoulder, middle and tip. Y sweeps the wing back or forward, Z raises or lowers it. Delay each bone slightly behind the last for a natural flap |
| `hindwing1`, `hindwing2` | Same, for the lower wings |
| `antenna1` to `antenna3` | Antennae, base to tip |
| `smallarm1`, `smallarm2` | The small folded extra arms |
| `abdomen1` to `abdomen3` | The striped moth abdomen (no left or right) |
| `proboscis1` to `proboscis12` | Tongue; coiled at rest, modelled straight along +Z |

He has two eyes, both in the head. The four spots on his wings are painted markings that glow; they have no bones.

| Bone | Movement relative to its rest pose |
|---|---|
| `eyeN_ball` | Aims along local +Z |
| `eyeN_lid_up` | X: +70 is closed |
| `eyeN_lid_low` | X: -62 is closed |

The proboscis uses scale animation on its first bone, so keep scale tracks on when you import.

## Behaviour

A GLB cannot contain AI. This is the logic the web demo uses:

| State | Goes to |
|---|---|
| Idle | Walk 35%, Unfurl 30%, Fly 35% |
| Walk up to the player | Feed on arrival |
| Unfurl | Fly or Walk, evenly |
| Any flying state | Glide, Fly, Dive, Hover, or land and go back to Idle |
| Dive | Fly 60%, Hover 40% |
| Lantern placed | Circles it at about 1.3 to 2.5 m, wobbling, with the odd hover, dive or landing to feed. He does not leave while it is lit |

Play `Takeoff` before any flying clip and `Land` before any ground clip. Crossfade over 0.25 s, or 0.1 s into `Hurt` and `Death`.

The demo also sheds pale dust from `forewing2` and `forewing3` with each wingbeat. That is a particle effect in the page, not part of the model.

## Getting the PS1 look

1. **Textures:** nearest-neighbour filtering, no mipmaps, no compression.
2. **Material:** multiply the main texture by vertex colour, then add the glow texture.
3. **Resolution:** render at about 320 x 240 and scale up without smoothing.
4. **Frame rate:** step animation and movement at 15 updates per second.
5. **Vertex wobble and texture warp:** the shader in the Grafton model's `NOTES.md` works; also discard pixels with alpha below 0.5.
6. **Colour:** 5 bits per channel with a 4 x 4 dither, plus short fog.
