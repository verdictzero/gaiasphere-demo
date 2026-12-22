// THE SPRITE BUSHES AND GRASSES (SCRIPT_understory.gd; the user: "in between bushes,
// i want proximity faded ... high high res billboard sprites"): one upright
// card a bush, turned about its foot to face the eye, wearing one of a set of
// photographs (textures/flora/bush_sprites.webp or grass_sprites.webp, a layer each).
//
// A card turned to the eye gives itself away close to: walk round it and it
// swivels. So NEAR THE EYE THEY ARE NOT THERE. Each thins out through a dither
// as the eye comes within `near_full` metres and is gone at `near_gone`; what
// stands close to the player is the modelled bushes. They thin out again at
// the far end of their reach, so none appears at a line.
//
// INSTANCE_CUSTOM: y which photograph, z over 0.5 to mirror it.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, world_vertex_coords;

uniform sampler2DArray sprites : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 backlight : source_color = vec3(0.1, 0.16, 0.04);
// The card's width over its height.
uniform float aspect = 1.4146;
uniform float near_gone = 4.5;
uniform float near_full = 8.5;
uniform float far_full = 120.0;
uniform float far_gone = 150.0;
uniform float wind_bend = 0.1;
// Alpha under this is not drawn (lower for a grass: its blades are thin, and
// thinner still in the picture's smaller copies).
uniform float cut = 0.42;

#include "res://shaders/SHADERINC_wind.gdshaderinc"

varying flat float layer;
varying flat float keep;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float away = distance(root, eye);
	keep = smoothstep(near_gone, near_full, away) * (1.0 - smoothstep(far_full, far_gone, away));
	layer = INSTANCE_CUSTOM.y;
	vec2 to = normalize(eye.xz - root.xz + vec2(0.0001));
	vec3 right = vec3(to.y, 0.0, -to.x);
	float up = 1.0 - UV.y;
	if (INSTANCE_CUSTOM.z > 0.5) {
		UV.x = 1.0 - UV.x;
	}
	float across = (INSTANCE_CUSTOM.z > 0.5 ? 0.5 - UV.x : UV.x - 0.5) * aspect;
	VERTEX = root + right * (across * size) + vec3(0.0, up * size, 0.0);
	float phase = fract(root.x * 0.137 + root.z * 0.291);
	// THE WIND (the user: "make sure it has vertex wind effects"): the card
	// bends over from its foot, the taller the further, and since a card that
	// leans straight toward or away from the eye shows nothing of it, it sways
	// a little across the view as well.
	vec3 blown = wind_offset(VERTEX, vec2(up * up, phase), wind_bend, 0.0) * (0.4 + 0.4 * size);
	VERTEX += blown + right * (length(blown.xz) * 0.6 * sin(enviro_wind.w * 0.9 + phase * 6.2832));
	// (Lit as the ground it stands on is, leaning a little toward the eye: a
	// flat card lit by its own face goes black the moment the sun is behind it.)
	NORMAL = normalize(vec3(to.x * 0.45, 1.0, to.y * 0.45));
	if (keep <= 0.0) {
		VERTEX = root;
	}
}

void fragment() {
	vec4 c = texture(sprites, vec3(UV, layer));
	if (c.a < cut) {
		discard;
	}
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (dither >= keep) {
		discard;
	}
	ALBEDO = c.rgb * tint;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	BACKLIGHT = backlight;
}
