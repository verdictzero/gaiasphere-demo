// THE WATCHER'S BODY (SCRIPT_watcher.gd): VOXEL STATIC. The body is a cloud of
// cubes on a grid, each there for a blink and then somewhere else in the
// obelisk's shape (the script throws them about); this is what each cube is made
// of, which is not anything. By a throw of its own (INSTANCE_CUSTOM) a cube is
// one of: a flat tone that flips between black and white with the tick (the
// static); the world behind it, chunked to a coarse grid, shoved sideways in
// bands and split into its colours (a window, after the glitch enemies of the
// golf game); or fine snow. Unlit: it shows the same by night as by day.
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
// 0 searching, 1 it has seen you: the static goes faster and redder.
uniform float fury = 0.0;
uniform float pixel_grid = 56.0;

varying vec4 throw_of;

float h1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	throw_of = INSTANCE_CUSTOM;
}

void fragment() {
	float tick = floor(TIME * mix(14.0, 24.0, fury));
	float kind = throw_of.r;
	vec3 shown;
	if (kind < 0.5) {
		// The static: this cube all one tone, black or white, and the other next tick.
		shown = vec3(step(0.42, h1(throw_of.g * 91.0 + tick * 0.73)));
	} else if (kind < 0.8) {
		// A window: the world behind, chunked, shoved in bands, its colours apart.
		vec2 q = floor(SCREEN_UV * pixel_grid) / pixel_grid;
		float band = floor(q.y * 12.0 + TIME * 3.0);
		float shove = (h2(vec2(band, floor(TIME * 12.0) + throw_of.b * 17.0)) - 0.5) * 0.05;
		vec2 uv = clamp(q + vec2(0.04 + shove, 0.0), vec2(0.001), vec2(0.999));
		vec3 c;
		c.r = textureLod(screen_tex, clamp(uv + vec2(0.012, 0.0), vec2(0.001), vec2(0.999)), 0.0).r;
		c.g = textureLod(screen_tex, uv, 0.0).g;
		c.b = textureLod(screen_tex, clamp(uv - vec2(0.012, 0.0), vec2(0.001), vec2(0.999)), 0.0).b;
		shown = c * 2.4 + vec3(0.06);
		// (And now and then its negative.)
		if (h1(throw_of.b * 53.0 + tick * 0.31) > 0.82) {
			shown = vec3(1.0) - c;
		}
	} else {
		// Snow: every few pixels its own throw.
		shown = vec3(step(0.5, h2(floor(FRAGCOORD.xy / 3.0) + tick + throw_of.g * 40.0)));
	}
	// Seen: the whites go to red.
	shown = mix(shown, shown * vec3(1.0, 0.07, 0.05), fury * 0.9);
	ALBEDO = shown;
}
