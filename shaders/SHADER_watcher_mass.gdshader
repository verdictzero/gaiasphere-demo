// THE WATCHER'S BODY (SCRIPT_watcher.gd): a slab built of cubes that BENDS THE
// LIGHT. Each cube is a block of something clear and wrong: through it the
// world behind is seen coarse (a few dozen blocks across the screen), thrown a
// long way off true by the face it is seen through and by the cube's own throw,
// its colours pulled apart, and what is seen swims. Where each cube is, and how
// big, is SHADER_watcher_cubes.gdshaderinc's: never the same for long. There is no line on any one cube: ONE OUTLINE GOES ROUND THE WHOLE
// MASS (SHADER_watcher_outline, drawn behind these; these write their depth so
// that it shows only where it stands out past all of them).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
#include "res://shaders/SHADER_watcher_cubes.gdshaderinc"
// How coarse the world is through it (blocks across the screen's height), and
// how far it is thrown off true (a share of the screen).
uniform float pixel_grid = 44.0;
uniform float bend = 0.13;
// The snow's colour searching and seen: the outline's own (SHADER_watcher_outline).
uniform vec3 line_color : source_color = vec3(0.75, 0.95, 1.0);
uniform vec3 seen_color : source_color = vec3(1.0, 0.1, 0.06);

varying vec4 throw_of;

float h2(vec2 p) {
	return fract(sin(dot(mod(p, 4096.0), vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec4 look;
	VERTEX = watcher_cube(VERTEX, INSTANCE_CUSTOM, 0.0, look);
	throw_of = look;
}

void fragment() {
	// THROUGH IT: the world, coarse, and a long way from where it is.
	vec2 aspect = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	vec2 q = (floor(SCREEN_UV * aspect * pixel_grid) + 0.5) / (aspect * pixel_grid);
	vec3 n = normalize(NORMAL);
	// (Each block bends by its own amount, and is its own shade of clear.)
	float own = mix(0.45, 1.7, throw_of.a);
	vec2 off = n.xy * bend * own + (throw_of.rg - 0.5) * bend * 1.4
			+ vec2(sin(TIME * 2.1 + throw_of.b * 6.28), cos(TIME * 1.6 + throw_of.r * 6.28)) * bend * 0.25;
	vec2 uv = clamp(q + off, vec2(0.002), vec2(0.998));
	vec2 split = vec2(0.014, 0.004) * (1.0 + fury);
	vec3 c;
	c.r = textureLod(screen_tex, clamp(uv + split, vec2(0.002), vec2(0.998)), 0.0).r;
	c.g = textureLod(screen_tex, uv, 0.0).g;
	c.b = textureLod(screen_tex, clamp(uv - split, vec2(0.002), vec2(0.998)), 0.0).b;
	// (Brighter than what it bends, and never quite black: glass has a body.)
	vec3 glass = c * mix(1.1, 2.8, throw_of.b) + vec3(0.012, 0.02, 0.03) * mix(0.3, 2.2, throw_of.g);
	// TV STATIC, PROJECTED FROM THE CAMERA (the user: "projected tv static
	// glitchyness within cubes, camera projection"): the snow is laid on the
	// SCREEN, not on the cubes, so it does not turn or move with them: each cube
	// is a window on one sheet of static that hangs in the eye. Snow in blocks
	// of a few pixels, new every tick; rows of it torn sideways now and then; a
	// dark bar rolling up it; and each cube shows its own share of it over the
	// glass (some nearly all glass, some nearly all snow), flaring for a tick.
	float tick = floor(TIME * mix(24.0, 34.0, fury));
	vec2 dot_at = floor(FRAGCOORD.xy / 3.0);
	float row = floor(FRAGCOORD.y / 6.0);
	float torn = step(0.86 - fury * 0.2, h2(vec2(row * 1.3, tick)));
	dot_at.x += floor((h2(vec2(row, tick * 0.7)) - 0.5) * 46.0) * torn;
	float snow = h2(dot_at + tick * 17.0);
	snow = mix(snow, step(0.5, snow), 0.55);                              // (harder than grey: salt and pepper)
	float bar = 0.55 + 0.45 * smoothstep(0.0, 0.12, fract(SCREEN_UV.y * 1.4 - TIME * 0.35));
	float lines = 0.82 + 0.18 * step(0.5, fract(FRAGCOORD.y / 4.0));
	vec3 tv = vec3(snow) * bar * lines;
	// (A tear shows a strip of the bent world's colour, hard, as a set does.)
	tv = mix(tv, c * 3.0 + vec3(0.25), torn * 0.6);
	float share = mix(0.12, 0.9, throw_of.r * throw_of.r);
	share = max(share, step(0.93, h2(vec2(throw_of.g * 71.0, tick * 0.37))));
	// (ADDED to what the glass bends, not laid over it: the world is still seen
	// through every cube, with the snow alight on top of it.)
	// (The snow is the colour of the line round the mass: pale while it
	// searches, RED when it has seen you, as the line is.)
	vec3 shown = glass + tv * share * 0.85 * mix(line_color, seen_color * 1.6, fury);
	ALBEDO = mix(shown, shown * vec3(1.4, 0.3, 0.25), fury * 0.7);
}
