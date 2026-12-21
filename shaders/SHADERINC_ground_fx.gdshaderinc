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

// DETAIL NOISE: broad lumps in the turf, and a mottling of its colour, so a
// meadow is not one flat sheet. (The user: "make the scale of the normal noise
// ... much larger, its too tight right now, also only have it on grass, and
// resample it at distance so it looks good at a distance": it was 1.7 and 6 m
// a repeat, under every surface.) DISTANCE RESAMPLING: the same picture laid
// three times (48, 170 and 600 m a repeat), each
// handing over to the next as it grows too small to see, so there is relief
// at every range and never one size repeating to the horizon.
// `much`: how much of the pixel is grass. Gives a tilt for the normal (xz)
// and, in z, what to multiply colour by.
vec3 detail_at(vec2 p, vec2 pdx, vec2 pdy, float dist, float much) {
	vec3 d = vec3(0.0, 0.0, 1.0);
	if (much < 0.01) {
		return d;
	}
	// (Not one of the "Ground effects": the ground has this at every setting.)
	// DISTORTED A LITTLE (the user: "more distorted, but not too much"): where
	// it is read is pushed about by slow waves, a few metres over some tens,
	// so the lumps are drawn out and swirled, not all one round stamp.
	p += vec2(sin(p.y / 21.0 + 1.7 * sin(p.x / 34.0)), sin(p.x / 17.0 + 1.7 * sin(p.y / 29.0))) * 2.6
			+ vec2(sin(p.y / 5.3 + p.x / 9.1), sin(p.x / 4.7 - p.y / 8.3)) * 0.45;
	if (dist < 70.0) {
		vec4 n = textureGrad(ground_noise, p / 48.0, pdx / 48.0, pdy / 48.0);
		float near = (1.0 - smoothstep(28.0, 70.0, dist)) * much;
		d.xy += (n.rg - 0.5) * 2.6 * near;
		d.z *= mix(1.0, 0.74 + n.b * 0.54, near);
	}
	if (dist > 28.0 && dist < 240.0) {
		vec4 m = textureGrad(ground_noise, p.yx / 170.0 + 0.57, pdx.yx / 170.0, pdy.yx / 170.0);
		float mid = smoothstep(28.0, 70.0, dist) * (1.0 - smoothstep(110.0, 240.0, dist)) * much;
		d.xy += (m.gr - 0.5) * 3.0 * mid;
		d.z *= mix(1.0, 0.76 + m.b * 0.5, mid);
	}
	if (dist > 110.0) {
		vec4 n = textureGrad(ground_noise, p / 600.0 + 0.31, pdx / 600.0, pdy / 600.0);
		float far = smoothstep(110.0, 240.0, dist) * much;
		d.xy += (n.rg - 0.5) * 3.0 * far;
		d.z *= mix(1.0, 0.78 + n.b * 0.46, far);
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
	// (The user: "terrain wind stripes larger and less opaque and a bit slower":
	// they were 13 and 21 m a repeat, running at 7 and 11.5.)
	float a = textureGrad(ground_noise, vec2(q.x - run * 5.0, q.y) / 34.0, qdx / 34.0, qdy / 34.0).a;
	float b = textureGrad(ground_noise, vec2(q.x - run * 8.0, q.y + 4.1) / 55.0 + 0.43, qdx / 55.0, qdy / 55.0).a;
	float gust = textureGrad(ground_noise, vec2(q.x - run * 3.0, q.y) / 150.0, qdx / 150.0, qdy / 150.0).b;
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
