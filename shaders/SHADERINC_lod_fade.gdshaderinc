// SMOOTH HAND-OVER BETWEEN LEVELS OF DETAIL. Two levels of a plant are both drawn
// through a band round the distance where one gives way to the other, and each
// keeps a complementary share of the screen's pixels: the nearer one thins out
// through a dither exactly as the farther one fills in, plant by plant, by that
// plant's own distance. No pixel is drawn twice and none is left empty, so there
// is no pop and no ghosting, and it costs no blending.
//
// SCRIPT_flora.gd sets the two distances on each MultiMeshInstance3D:
//   lod_in   where this level starts taking over from the nearer one (0: it is the nearest)
//   lod_out  where it hands over to the next, or fades out for good (0: never)
//
//   vertex():    lod_keep = lod_fade_window(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
//   fragment():  if (lod_fade_discard(FRAGCOORD.xy)) { discard; }
instance uniform float lod_in = 0.0;
instance uniform float lod_out = 0.0;

// Half the band's width, as a share of the distance.
uniform float lod_band = 0.12;

// THE TREES HAND OVER BY THE CLOCK, NOT BY THE DISTANCE (`lod_timed`, which
// SCRIPT_flora.gd sets on their materials). The user: "all i really wanted ...
// is for the changes to go from A to B smoothly after a distance threshold is
// achieved instead of fading between based on player distance exactly, which
// left us with half of each lod". Through a band, a tree standing in it is
// half one level and half the next for as long as the player stands there.
// So a timed plant has no band: it is wholly the level its distance calls for,
// measured from where the eye WAS when Flora last looked (`lod_eye_was`), and
// when the eye has moved on Flora takes a new place (`lod_eye_now`) and runs
// `lod_eye_now.w` from 0 to 1 over half a second or so. A plant whose level is
// the same from both places is not touched. One that the move took across a
// hand-over distance dithers from the old level to the new over that time,
// wherever the player goes meanwhile, and is then wholly the new one.
// (`lod_eye_now.w` under 0: nobody is driving it, a test's scene; the eye
// itself is used, and the hand-over is a hard line.)
uniform bool lod_timed = false;
global uniform vec4 lod_eye_was;
global uniform vec4 lod_eye_now;

varying flat vec2 lod_keep;        // a pixel is kept when lod_keep.x <= dither < lod_keep.y

// (A varying can only be assigned in vertex() itself, so this returns the window.)
vec2 lod_fade_window(vec3 root, vec3 camera) {
	if (lod_timed) {
		float t = clamp(lod_eye_now.w, 0.0, 1.0);
		float da = lod_eye_now.w < 0.0 ? distance(root, camera) : distance(root, lod_eye_was.xyz);
		float db = lod_eye_now.w < 0.0 ? da : distance(root, lod_eye_now.xyz);
		return vec2(
				lod_in > 0.0 ? 1.0 - mix(step(lod_in, da), step(lod_in, db), t) : 0.0,
				lod_out > 0.0 ? 1.0 - mix(step(lod_out, da), step(lod_out, db), t) : 1.0);
	}
	float d = distance(root, camera);
	return vec2(
			lod_in > 0.0 ? 1.0 - smoothstep(lod_in * (1.0 - lod_band), lod_in * (1.0 + lod_band), d) : 0.0,
			lod_out > 0.0 ? 1.0 - smoothstep(lod_out * (1.0 - lod_band), lod_out * (1.0 + lod_band), d) : 1.0);
}

// True when nothing of this instance is drawn at this level: nearer than where
// the level takes over, or beyond where it hands on. A tile draws every level
// any of its plants need, so most instances at most levels are in this state,
// and the vertex shader folds them to a point (no triangle, nothing to shade)
// instead of drawing them and throwing every pixel away:
//   vertex():    if (lod_fade_gone(lod_keep)) { VERTEX = <the instance's root>; }
bool lod_fade_gone(vec2 keep) {
	return keep.x >= 1.0 || keep.y <= 0.0;
}

bool lod_fade_discard(vec2 pixel) {
	float dither = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	return dither < lod_keep.x || dither >= lod_keep.y;
}
