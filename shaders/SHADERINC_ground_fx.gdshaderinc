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
//                 detail and distance noise: close to, a fine relief and
//                 grain under every surface; far off, the same laid broad,
//                 so the light still has something to catch (`detail_at`).
//   PUDDLES       rain stands in the low places of level ground, filling as
//                 the wet builds, a surface's own hollows first, and while it
//                 rains each is ringed with the drops (`puddle_at`, `ripples`).
//   SNOW          SHADERINC_snow.gdshaderinc.
//   GLITTER       sand and snow sparkle as the eye moves over them (`glitter`).
//   WIND          particulate streaming low over open ground down the wind,
//                 thick on sand and snow, thin elsewhere (`wind_streaks`).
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

// THE GROUND'S NOISE, BAKED (tools/bake_ground_noise.py): R, G a normal map of
// fine lumpy relief, B the height it is the slope of, A thin streaks long
// along +x. One fetch does what several rounds of worked-out noise did.
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;

// DETAIL NOISE, close to: the ground's own fine relief, under whatever surface
// is laid on it, and a grain in its colour. And DISTANCE NOISE, further off,
// the same picture laid broad: where a surface's own normal has faded out (it
// is too small to see) the ground still has lumps the light can catch, so a
// far hillside is not one flat sheet.
// Gives a tilt for the normal (xz) and, in z, what to multiply colour by.
vec3 detail_at(vec2 p, vec2 pdx, vec2 pdy, float dist) {
	vec3 d = vec3(0.0, 0.0, 1.0);
	if (ground_fx < 0.5) {
		return d;
	}
	if (dist < 20.0) {
		vec4 n = textureGrad(ground_noise, p / 2.3, pdx / 2.3, pdy / 2.3);
		float near = 1.0 - smoothstep(9.0, 20.0, dist);
		d.xy += (n.rg - 0.5) * 1.1 * near;
		d.z *= mix(1.0, 0.8 + n.b * 0.4, near);
	}
	if (dist > 14.0) {
		vec4 n = textureGrad(ground_noise, p / 43.0 + 0.31, pdx / 43.0, pdy / 43.0);
		float far = smoothstep(14.0, 60.0, dist);
		d.xy += (n.rg - 0.5) * 0.9 * far;
		d.z *= mix(1.0, 0.86 + n.b * 0.28, far);
	}
	return d;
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

// WIND PARTICULATE: dust, sand, snow or whatever is light enough, running low
// over the ground down the wind in thin streaks: 0..1. Two sheets of the baked
// streaks, of different sizes and speeds, so they pass through one another and
// never repeat in step; a slow broad gust lets them through in patches. A
// slope that faces down the wind is in its own lee and gets little.
float wind_streaks(vec2 p, vec2 pdx, vec2 pdy, vec4 wind, vec3 geo_n) {
	if (ground_fx < 1.5 || wind.z < 0.2) {
		return 0.0;
	}
	vec2 along = normalize(wind.xy + vec2(0.0001));
	vec2 across = vec2(-along.y, along.x);
	vec2 q = vec2(dot(p, along), dot(p, across));
	vec2 qdx = vec2(dot(pdx, along), dot(pdx, across));
	vec2 qdy = vec2(dot(pdy, along), dot(pdy, across));
	float run = wind.w;
	float a = textureGrad(ground_noise, vec2(q.x - run * 7.0, q.y) / 13.0, qdx / 13.0, qdy / 13.0).a;
	float b = textureGrad(ground_noise, vec2(q.x - run * 11.5, q.y + 4.1) / 21.0 + 0.43, qdx / 21.0, qdy / 21.0).a;
	float gust = textureGrad(ground_noise, vec2(q.x - run * 4.0, q.y) / 67.0, qdx / 67.0, qdy / 67.0).b;
	float lee = 1.0 - smoothstep(0.12, 0.45, dot(geo_n.xz, along));
	return clamp((a + b * 0.8) * 2.2, 0.0, 1.0) * smoothstep(0.34, 0.58, gust) * lee * smoothstep(0.2, 1.2, wind.z);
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
