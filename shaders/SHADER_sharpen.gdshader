shader_type canvas_item;

// SHARPENING WHAT WAS DRAWN SMALL: the 3D view drawn at a share of the screen's
// size is stretched to fit and comes out soft. This pass, at the screen's own
// size and under everything flat (the panels and the text are not touched),
// puts the edges back: contrast adaptive sharpening, as FSR 1's second half
// does (the engine's own FSR is the Forward+ renderer's only, and this is the
// Mobile one). Five readings a pixel. Where a neighbourhood is already near
// black or white it does little, so it does not ring or clip.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
/// 0 nothing, 1 the most.
uniform float amount : hint_range(0.0, 1.0) = 0.5;
/// How far apart the readings are, in the screen's pixels: one of the pixels
/// the view was DRAWN in (1 at full size, 2 at half).
uniform float spread = 1.0;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * spread;
	vec3 e = texture(screen_tex, SCREEN_UV).rgb;
	vec3 b = texture(screen_tex, SCREEN_UV + vec2(0.0, -px.y)).rgb;
	vec3 d = texture(screen_tex, SCREEN_UV + vec2(-px.x, 0.0)).rgb;
	vec3 f = texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb;
	vec3 h = texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb;
	vec3 mn = clamp(min(e, min(min(b, d), min(f, h))), 0.0, 1.0);
	vec3 mx = clamp(max(e, max(max(b, d), max(f, h))), 0.0, 1.0);
	// How much room there is to push without clipping, by channel.
	vec3 room = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, vec3(0.001)), 0.0, 1.0));
	vec3 w = -room * mix(0.08, 0.2, amount);
	vec3 sharp = (e + (b + d + f + h) * w) / (1.0 + 4.0 * w);
	COLOR = vec4(mix(e, sharp, step(0.001, amount)), 1.0);
}
