// WHAT FIRE DOES TO WHAT GROWS (SCRIPT_wildfire.gd): burning, and burnt.
//
// The fire keeps a small picture of the ground round the player
// (`wildfire_map`: a texel to each four-metre square; red is how hot that square
// is burning now, green how far it is charred), and says where on the island the
// picture lies (`wildfire_frame`: x and z of its corner, one over its width, and
// 1 if there is any fire at all to show, so that with none nothing here costs
// anything). Every plant reads the texel it stands on, ONCE, in its vertex
// shader (`burn_read`, by where the whole plant stands, so a plant burns as one
// thing), and from that:
//
//   burn_albedo     its colour gone to charcoal as it chars
//   burn_emission   its own light while it burns: orange, climbing the plant as
//                   the square gets hotter, flickering, and COMING AND GOING in
//                   slow gusts, each plant in its own time, so a burning wood is
//                   never evenly alight
//   burn_gone       its leaves thinned away (a dither) as it chars: a burnt tree
//                   is mostly bare
global uniform sampler2D wildfire_map : filter_linear, repeat_disable;
global uniform vec4 wildfire_frame;

// What a plant read of the picture where it stands: x burning now (0..1), y
// charred (0..1), z its own number (for flickering in its own time). Set in the
// vertex shader (`burn_state = burn_read(...)`), read in the fragment shader.
varying vec3 burn_state;

vec3 burn_read(vec2 xz) {
	vec3 got = vec3(0.0, 0.0, fract(xz.x * 0.173 + xz.y * 0.291));
	if (wildfire_frame.w > 0.5) {
		vec2 uv = (xz - wildfire_frame.xy) * wildfire_frame.z;
		if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
			got.xy = textureLod(wildfire_map, uv, 0.0).rg;
		}
	}
	return got;
}

vec3 burn_albedo(vec3 albedo, vec3 b) {
	return mix(albedo, vec3(0.03, 0.027, 0.025), clamp(b.y, 0.0, 1.0) * 0.93);
}

// `up`: how far up the plant this is, 0 its foot to 1 its top.
vec3 burn_emission(vec3 b, float up) {
	if (b.x <= 0.01) {
		return vec3(0.0);
	}
	// (Slow gusts, two of them out of step, so most of the time most plants are
	// only smouldering and now and then one flares.)
	float gust = smoothstep(0.45, 0.85, 0.5 + 0.35 * sin(TIME * 0.85 + b.z * 31.0) + 0.15 * sin(TIME * 2.3 + b.z * 71.0));
	float lick = 0.55 + 0.45 * sin(TIME * 9.0 + b.z * 57.0 + up * 6.0);
	// It climbs as the square gets hotter, and at its hottest has two thirds of the plant.
	float reach = smoothstep(b.x * 0.75 + 0.05, b.x * 0.75 - 0.3, up);
	return vec3(1.0, 0.3, 0.035) * b.x * mix(0.06, 1.0, gust) * lick * reach * 1.25;
}

// `most`: the share of it that goes when it is burnt right through.
bool burn_gone(vec3 b, vec2 frag, float most) {
	float lost = clamp((b.y - 0.45) * 1.8, 0.0, 1.0) * most;
	return lost > 0.0 && fract(52.9829189 * fract(dot(frag + 5.0, vec2(0.06711056, 0.00583715)))) < lost;
}
