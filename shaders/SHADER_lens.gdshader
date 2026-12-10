// THE LENS: what a camera does to a picture after the world is drawn. A colour
// grade that cools the shadows and warms the highlights, a vignette, the faint
// colour fringing of glass toward the corners, and film grain. Drawn over the
// finished frame by SCRIPT_enviro.gd; every part can be turned to nothing.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
// (The film grade proper is the Environment's lookup table; this is a light touch.)
uniform float grade : hint_range(0.0, 1.0) = 0.15;
uniform vec3 shadow_tint : source_color = vec3(0.86, 0.98, 1.1);
uniform vec3 highlight_tint : source_color = vec3(1.1, 1.0, 0.86);
uniform float vignette : hint_range(0.0, 1.0) = 0.42;
uniform float fringe : hint_range(0.0, 0.01) = 0.0011;
// FILM GRAIN (the user: "give me film grain (behind crt layer)": this pass is
// drawn under the CRT's, so the set shows the grain as it shows the rest).
// Clumps of silver some `grain_size` pixels across at 1080 lines (as big on
// any screen), a new frame of them `grain_fps` times a second (film's 24, not
// the screen's own rate), most in the shadows and the mid-tones.
uniform float grain : hint_range(0.0, 0.3) = 0.09;
uniform float grain_size : hint_range(0.5, 4.0) = 1.6;
uniform float grain_fps = 24.0;
// Black bars for a wide cinema frame: the picture's width over its height (0 = none).
uniform float letterbox_aspect = 0.0;

float grain_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float grain_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain_hash(i), grain_hash(i + vec2(1.0, 0.0)), f.x),
			mix(grain_hash(i + vec2(0.0, 1.0)), grain_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	// Fringing grows toward the corners and is nothing in the middle.
	vec2 off = c * r2 * fringe * 4.0;
	vec3 col = vec3(texture(screen_tex, uv + off).r, texture(screen_tex, uv).g, texture(screen_tex, uv - off).b);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	// Split toning, and a gentle S-curve for contrast.
	vec3 toned = col * mix(shadow_tint, highlight_tint, smoothstep(0.05, 0.75, lum));
	toned = mix(toned, toned * toned * (3.0 - 2.0 * toned), 0.35);
	col = mix(col, toned, grade);
	col *= 1.0 - vignette * smoothstep(0.1, 0.62, r2);
	// Grain: soft clumps (value noise over a grid `grain_size` pixels wide, two
	// sizes of it), a new frame of it at film's rate; most in the shadows and the
	// mid-tones, least in the highlights, as film shows it.
	if (grain > 0.0005) {
		vec2 px = uv / SCREEN_PIXEL_SIZE;
		float scale = max(grain_size * (1.0 / SCREEN_PIXEL_SIZE.y) / 1080.0, 0.5);
		float frame = floor(TIME * grain_fps);
		vec2 seed = vec2(fract(frame * 0.6180339) * 917.0, fract(frame * 0.4142136) * 613.0);
		float n = grain_noise(px / scale + seed) * 0.65 + grain_noise(px / (scale * 2.3) + seed.yx) * 0.35 - 0.5;
		float weight = mix(1.0, 0.35, smoothstep(0.35, 0.95, lum)) * mix(0.6, 1.0, smoothstep(0.0, 0.12, lum));
		col += n * grain * 2.0 * weight;
	}
	if (letterbox_aspect > 0.0) {
		float picture = (SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x) / letterbox_aspect;   // share of the height kept
		col *= step(abs(c.y), picture * 0.5);
	}
	COLOR = vec4(col, 1.0);
}
