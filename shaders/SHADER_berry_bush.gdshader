// A berry bush, in leaf or bare: the model's cards, cut out by their alpha, lit
// from both sides, with a little light coming through the leaves, moving in the
// wind like everything else that grows (the higher on the bush, the further).
//
// Drawn as a MultiMesh (SCRIPT_berry_bushes.gd): INSTANCE_CUSTOM.x is how much of
// this bush is there, 0 none to 1 all, faded through a screen-door dither, which
// is how a stripped bush's leaves come back.
//
// Its levels of detail hand over to each other through the same kind of dither
// (SHADERINC_lod_fade): through a band round each hand-over distance a bush is
// in both levels, the nearer thinning out exactly as the farther fills in.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, world_vertex_coords;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 backlight : source_color = vec3(0.14, 0.2, 0.05);
uniform float roughness = 1.0;
uniform float wind_bend = 0.3;
uniform float wind_flutter = 0.035;
// The model's height, metres: the top of the bush swings its full share.
uniform float height = 2.5;
// A BUSH THE EYE IS IN IS NOT DRAWN. A big bush right in front of the camera is
// a screen full of leaves; so (for the bushes that ask for it: 0 is "never")
// one whose middle is within `near_full` metres of the eye thins out through the
// same dither, and within `near_gone` it is not there. Both by the bush's own
// size (its instance's scale), so a bigger one gives way from further off.
uniform float near_gone = 0.0;
uniform float near_full = 0.0;

#include "res://shaders/SHADERINC_wind.gdshaderinc"
#include "res://shaders/SHADERINC_lod_fade.gdshaderinc"
#include "res://shaders/SHADERINC_burn.gdshaderinc"

varying float grown;
varying float burn_up;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	grown = INSTANCE_CUSTOM.x;
	if (near_full > 0.0) {
		float size = length(MODEL_MATRIX[0].xyz);
		vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
		grown *= smoothstep(near_gone * size, near_full * size, distance(root.xz, eye.xz) + abs(eye.y - root.y - height * 0.5) * 0.5);
	}
	lod_keep = lod_fade_window(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float up = clamp((VERTEX.y - root.y) / (height * length(MODEL_MATRIX[1].xyz)), 0.0, 1.0);
	burn_state = burn_read(root.xz);
	burn_up = up;
	// Each bush in its own time, and its outer twigs a little out of step with its middle.
	float phase = fract(root.x * 0.137 + root.z * 0.291) + 0.15 * fract(dot(VERTEX.xz - root.xz, vec2(0.71, 0.53)));
	VERTEX += wind_offset(VERTEX, vec2(up * up, phase), wind_bend, wind_flutter);
	if (grown <= 0.0 || lod_fade_gone(lod_keep)) {
		VERTEX = root;          // none of it showing: no triangle at all
	}
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	// (A plain discard, not ALPHA with a scissor: that came out black on the Mobile renderer.)
	if (c.a < 0.5) {
		discard;
	}
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (dither >= grown || lod_fade_discard(FRAGCOORD.xy)) {
		discard;
	}
	if (burn_gone(burn_state, FRAGCOORD.xy, 0.75)) {
		discard;
	}
	ALBEDO = burn_albedo(c.rgb * tint, burn_state);
	EMISSION = burn_emission(burn_state, burn_up);
	NORMAL_MAP = texture(normal_tex, UV).xyz;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.0;          // leaves and berries: no shine
	BACKLIGHT = backlight;
}
