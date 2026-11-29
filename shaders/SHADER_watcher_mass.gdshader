// THE WATCHER'S BODY (SCRIPT_watcher.gd): a slab of cubes that WRITHES, and
// BENDS THE LIGHT. Each cube is a block of something clear and wrong: through
// it the world behind is seen coarse (a few dozen blocks across the screen),
// thrown a long way off true by the face it is seen through and by the cube's
// own throw, its colours pulled apart. Each cube has A GLOWING LINE ALONG EVERY
// EDGE, drawn flat as in a cartoon, which is all that says where one cube ends
// and the next begins. And the whole stack sways: every cube is carried
// sideways by slow waves that run up the slab, so that its outline is never the
// same and never quite a slab. (No static, and nothing loose in the air round
// it: the user, "no external static, just a massive writhing vague obelisk made
// out of cubes with low resolution but high refractivity ... a glowing outline
// on each cube. Kind of like a toon shader.")
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
// 0 searching, 1 it has seen you: it writhes harder and its lines go red.
uniform float fury = 0.0;
// How coarse the world is through it (blocks across the screen's height), and
// how far it is thrown off true (a share of the screen).
uniform float pixel_grid = 44.0;
uniform float bend = 0.13;
// How far the slab sways, metres, and the line's width as a share of a cube.
uniform float sway = 0.32;
uniform float line_width = 0.07;
uniform vec3 line_color : source_color = vec3(0.75, 0.95, 1.0);
uniform vec3 seen_color : source_color = vec3(1.0, 0.1, 0.06);

varying vec4 throw_of;
varying vec3 in_cube;
varying vec3 face;

void vertex() {
	throw_of = INSTANCE_CUSTOM;
	in_cube = VERTEX;
	face = NORMAL;
	// The writhing: waves up the slab, slow ones and a quicker one, carrying
	// each cube bodily (by where its middle is, so a cube is never sheared).
	vec3 mid = MODEL_MATRIX[3].xyz;
	float pace = mix(1.0, 2.6, fury);
	float reach = sway * mix(1.0, 1.8, fury);
	vec3 push = vec3(
		sin(TIME * 1.3 * pace + mid.y * 1.1) + 0.5 * sin(TIME * 2.9 * pace + mid.y * 2.7 + throw_of.g * 6.28),
		0.25 * sin(TIME * 1.7 * pace + mid.x * 2.3 + throw_of.b * 6.28),
		cos(TIME * 1.1 * pace + mid.y * 0.9 + 1.7) + 0.5 * sin(TIME * 3.3 * pace + mid.y * 3.1 + throw_of.r * 6.28));
	// (In the world's own space: the instance's scale is not to stretch the sway.)
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * (push * reach));
}

void fragment() {
	// THROUGH IT: the world, coarse, and a long way from where it is.
	vec2 aspect = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	vec2 q = (floor(SCREEN_UV * aspect * pixel_grid) + 0.5) / (aspect * pixel_grid);
	vec3 n = normalize(NORMAL);
	vec2 off = n.xy * bend + (throw_of.rg - 0.5) * bend * 0.9
			+ vec2(sin(TIME * 2.1 + throw_of.b * 6.28), cos(TIME * 1.6 + throw_of.r * 6.28)) * bend * 0.25;
	vec2 uv = clamp(q + off, vec2(0.002), vec2(0.998));
	vec2 split = vec2(0.014, 0.004) * (1.0 + fury);
	vec3 c;
	c.r = textureLod(screen_tex, clamp(uv + split, vec2(0.002), vec2(0.998)), 0.0).r;
	c.g = textureLod(screen_tex, uv, 0.0).g;
	c.b = textureLod(screen_tex, clamp(uv - split, vec2(0.002), vec2(0.998)), 0.0).b;
	// (Brighter than what it bends, and never quite black: glass has a body.)
	vec3 glass = c * 1.9 + vec3(0.012, 0.02, 0.03);
	// THE LINE ALONG EVERY EDGE: where two of the cube's three coordinates are at
	// its faces at once. Flat, hard, bright.
	vec3 a = abs(in_cube);
	float second = a.x + a.y + a.z - max(a.x, max(a.y, a.z)) - min(a.x, min(a.y, a.z));
	float edge = step(0.5 - line_width, second);
	vec3 line = mix(line_color, seen_color, fury) * (2.4 + 0.6 * sin(TIME * 6.0 + throw_of.g * 40.0));
	ALBEDO = mix(glass, line, edge);
}
