// THE FUSION REACTOR GETTING HOT, laid over every part of it (SCRIPT_power.gd,
// a material overlay, added to what is under it): the metal glows FROM ITS FOOT
// UP. As `heat` (0..1, from its own temperature) rises the glow climbs the
// reactor, and where it has been longest it is hottest: dull red at the top
// edge of the glow, then orange, yellow, and white-hot at the foot as it comes
// near its end. It wavers a little, as hot metal does.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;

// How hot, 0 cold to 1 about to go up; where the reactor's foot is and how
// tall it is, in the world.
instance uniform float heat = 0.0;
instance uniform float foot = 0.0;
instance uniform float tall = 5.0;
uniform float strength = 1.0;

varying float up;
varying vec3 w_pos;

float wobble(vec3 p) {
	return sin(p.x * 3.1 + TIME * 2.3) * sin(p.z * 2.7 - TIME * 1.7) * sin(p.y * 4.3 + TIME * 3.1);
}

vec3 hot_colour(float t) {
	// dull red, orange, yellow, white
	vec3 c = mix(vec3(0.45, 0.03, 0.0), vec3(1.0, 0.22, 0.02), smoothstep(0.0, 0.35, t));
	c = mix(c, vec3(1.0, 0.62, 0.12), smoothstep(0.35, 0.65, t));
	return mix(c, vec3(1.0, 0.95, 0.8), smoothstep(0.65, 1.0, t));
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = clamp((w_pos.y - foot) / max(tall, 0.01), 0.0, 1.0);
}

void fragment() {
	if (heat <= 0.001) {
		discard;
	}
	// The glow's top edge climbs with the heat (past the top by the end), ragged.
	float front = heat * 1.25 + wobble(w_pos) * 0.04;
	float glow = smoothstep(front, front - 0.22, up);
	// Hotter the longer it has been glowing there: the foot most.
	float t = clamp(heat * (1.0 - up * 0.55) * 0.95 + wobble(w_pos * 1.7) * 0.05, 0.0, 1.0);
	// (Stronger on what faces the eye, so the reactor's shape still shows in it.)
	float facing = mix(0.35, 1.0, clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0));
	ALBEDO = hot_colour(t) * glow * facing * strength * (0.3 + heat * 0.8);
}
