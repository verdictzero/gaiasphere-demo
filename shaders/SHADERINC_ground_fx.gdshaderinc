// WHAT THE GROUND DOES BESIDES LIE THERE, after the modules of Jason Booth's
// MicroSplat (the user: "look up the microsplat terrain system for unity ... and
// take a shot at implementing all the features that represents"). What it has
// that the ground already had under other names: texture arrays and per-surface
// scale and tint, height-based blending (`by_relief`), stochastic sampling
// (`lay`), triplanar rock, rule-based ("procedural") texturing by slope, height
// and wood, the strata ("geo texture"), wetness, stream beds and caustics, holes
// (the cave's mouths), and objects that take the ground's surface at their feet
// (the cliff's rocks). What is added here:
//
//   ANTI-TILING   distance resampling: far off a surface is laid again at a
//                 third of its scale and the two mixed, so its repeat does not
//                 show as a grid on a far hillside (`resampled`).
//                 detail noise: close to, a fine grain over colour (`grain`).
//   PUDDLES       rain stands in the low places of level ground, filling as
//                 the wet builds, a surface's own hollows first, and while it
//                 rains each is ringed with the drops (`puddle_at`, `ripples`).
//   SNOW          SHADERINC_snow.gdshaderinc.
//   GLITTER       sand and snow sparkle as the eye moves over them (`glitter`).
//   WIND          dust, or snow, streaming low over open sand and snow
//                 (`wind_streaks`).
//   TRAX          what walks on sand, snow or mud leaves its prints
//                 (`trax_at`; SCRIPT_trax.gd keeps the picture of them).
//
// (Not taken: tessellation and parallax, which the phone's renderer has not
// got or cannot afford over stochastic laying; lava, of which there is none.)
//
// `ground_fx` is the options panel's "Ground effects": 0 none of it but snow,
// 1 the anti-tiling and the puddles, 2 all of it.
global uniform vec4 enviro_wind;
global uniform float enviro_rain;
global uniform sampler2D trax_map : filter_linear, repeat_enable;
// The window the prints are kept in: its middle (xz), its side in metres.
global uniform vec4 trax_window;

// Fine grain, close to: 1 +- a little.
float grain(vec2 p, vec2 pdx, vec2 pdy, float dist) {
	if (ground_fx < 0.5 || dist > 16.0) {
		return 1.0;
	}
	float g = textureGrad(macro_noise, p * 0.83, pdx * 0.83, pdy * 0.83).r;
	return mix(1.0, 0.82 + g * 0.36, 1.0 - smoothstep(8.0, 16.0, dist));
}

// How much of a pixel of level ground is standing water. `relief`: the
// surface's own height at this texel; `wet`: enviro_wetness.
float puddle_at(vec2 p, float level, float relief, float wet) {
	if (ground_fx < 0.5 || wet < 0.12 || level < 0.955) {
		return 0.0;
	}
	float low = noise32(p / 6.5, 91) * 0.65 + noise32(p / 1.7, 92) * 0.35;
	float fill = (wet - 0.12) * 0.37;
	return smoothstep(0.012, -0.012, low + (relief - 0.5) * 0.07 - fill) * smoothstep(0.955, 0.985, level);
}

// The rings rain makes on standing water: a tilt for its normal (xz).
vec2 ripples(vec2 p, float time) {
	vec2 q = p / 0.42;
	ivec2 c = ivec2(floor(q));
	vec2 f = fract(q) - 0.5;
	float h = hash32(c.x, c.y, 95);
	vec2 mid = (vec2(hash32(c.x, c.y, 96), hash32(c.x, c.y, 97)) - 0.5) * 0.4;
	vec2 d = f - mid;
	float r = length(d);
	float t = fract(time * 1.3 + h);
	// One ring, widening and dying, cut off before its cell's edge.
	float ring = sin((r - t * 0.32) * 55.0) * exp(-abs(r - t * 0.32) * 26.0) * (1.0 - t) * smoothstep(0.3, 0.2, r);
	return r > 0.0001 ? d / r * ring : vec2(0.0);
}

// Sparkle: a few grains in a thousand catch the light, and which ones changes
// as the eye moves. 0 or more.
float glitter(vec3 world_pos, vec3 view_dir, float dist) {
	if (ground_fx < 1.5 || dist > 26.0) {
		return 0.0;
	}
	ivec2 c = ivec2(floor(world_pos.xz * 55.0));
	float h = hash32(c.x, c.y, 98);
	float facing = fract(h * 13.0 + dot(view_dir, vec3(3.1, 1.7, 2.3)) * 3.0);
	return step(0.992, h) * smoothstep(0.75, 1.0, facing) * (1.0 - smoothstep(14.0, 26.0, dist));
}

// Dust or snow running low over the ground down the wind: 0..1.
float wind_streaks(vec2 p, vec4 wind) {
	if (ground_fx < 1.5 || wind.z < 0.3) {
		return 0.0;
	}
	vec2 along = normalize(wind.xy + vec2(0.0001));
	vec2 q = vec2(dot(p, along), dot(p, vec2(-along.y, along.x)));
	q.x -= wind.w * 9.0;
	// (Long down the wind, thin across it.)
	float s = noise32(vec2(q.x / 5.5, q.y / 0.55), 99) * noise32(vec2(q.x / 17.0 + 3.0, q.y / 2.4), 100);
	return smoothstep(0.34, 0.7, s) * smoothstep(0.3, 1.4, wind.z);
}

// How pressed the ground is here by what has walked on it: 0..1.
float trax_at(vec2 p) {
	if (ground_fx < 1.5 || trax_window.z <= 0.0) {
		return 0.0;
	}
	vec2 off = abs(p - trax_window.xy);
	float half_side = trax_window.z * 0.5 - 1.0;
	if (off.x > half_side || off.y > half_side) {
		return 0.0;
	}
	return textureLod(trax_map, p / trax_window.z, 0.0).r;
}
