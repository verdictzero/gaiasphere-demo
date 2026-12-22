// PINE, FAR OFF (assets/pine, the last level of detail): the author's own pictures of
// the tree from eight sides, and one from above, on nine cards that all pass through
// the trunk. ONE CARD AT A TIME IS DRAWN: the one whose picture was taken from nearest
// where the camera is, turned about the trunk the rest of the way to face it. Round the
// line between two, one dithers out as the other dithers in. From high up the card from
// above joins them. The picture's own normals light it, so its sunny side is the sunny
// side of the tree the meshes draw.
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, shadows_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.04, 1.0, 1.0);
// The author's pictures draw the crowns fuller than the meshes are. At this cut the two
// cover the same, within a twelfth (the bark's is its own, or bare boughs go).
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.75;
uniform float bark_cut : hint_range(0.0, 1.0) = 0.3;
uniform vec3 backlight : source_color = vec3(0.16, 0.2, 0.06);
uniform float sss_strength : hint_range(0.0, 8.0) = 8.0;
uniform float wrap : hint_range(0.0, 1.0) = 0.45;
// How much of a crown's shade the picture stands for: of the sky's light, and of the
// sun's (a mesh's crown casts shadow on itself, and a card has nothing to cast it).
// Set by measuring this against lod2 from three sides at two hours: the needles come out
// within a twentieth as bright on average (tests/RENDER_pines.gd's `far` sets them side by side).
uniform float shade : hint_range(0.0, 1.0) = 1.0;
uniform float sun : hint_range(0.0, 1.0) = 0.5;

global uniform float enviro_wetness;
#include "res://shaders/SHADERINC_lod_fade.gdshaderinc"

const float HALF = 0.39270;      // half the angle between two pictures (22.5 degrees)
const float BLEND = 0.012;       // half the angle they change over in: a few steps' walk, so few stand half and half

varying flat vec2 card_keep;     // a pixel is kept when .x <= dither < .y

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	lod_keep = lod_fade_window(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	vec3 eye = CAMERA_POSITION_WORLD - root;
	mat3 turn = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 to_eye = eye * turn;                                       // in the tree's own space
	float high = to_eye.y / max(length(to_eye), 1e-4);
	vec2 flat_eye = length(to_eye.xz) > 1e-3 ? normalize(to_eye.xz) : vec2(0.0, 1.0);
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	vec3 right;
	vec3 up;
	card_keep = vec2(0.0, 1.0);
	if (n.y > 0.5) {
		// From above: only from well above.
		card_keep.y = smoothstep(0.5, 0.7, high);
		right = TANGENT;
		up = cross(n, right);
	} else {
		float side = n.x * flat_eye.y - n.z * flat_eye.x;           // sine and cosine of the way to it
		float off = abs(atan(side, dot(n.xz, flat_eye)));
		float share = 1.0 - smoothstep(HALF - BLEND, HALF + BLEND, off);
		card_keep = side > 0.0 ? vec2(0.0, share) : vec2(1.0 - share, 1.0);
		vec3 was = vec3(n.z, 0.0, -n.x);                            // across the card, as it stands
		n = vec3(flat_eye.x, 0.0, flat_eye.y);
		right = vec3(n.z, 0.0, -n.x);                               // and as it is turned to face the eye
		up = vec3(0.0, 1.0, 0.0);
		v = right * dot(v, was) + up * v.y;
	}
	vec3 world = root + turn * v * size;
	if (lod_fade_gone(lod_keep) || card_keep.y <= card_keep.x) {
		world = root;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (turn * n));
	TANGENT = normalize(mat3(VIEW_MATRIX) * (turn * right));
	BINORMAL = normalize(mat3(VIEW_MATRIX) * (turn * up));
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 31.0, vec2(0.06711056, 0.00583715))));
	// (Greener than it is red: needles. The trunk lets no light through.)
	float leaf = smoothstep(-0.02, 0.05, c.g - c.r);
	if (c.a < mix(bark_cut, alpha_cut, leaf) || dither < card_keep.x || dither >= card_keep.y || lod_fade_discard(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = c.rgb * tint * mix(1.0, 0.8, enviro_wetness);
	NORMAL_MAP = texture(normal_tex, UV).xyz;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	AO = shade;
	AO_LIGHT_AFFECT = 0.35;
	BACKLIGHT = backlight * (sss_strength * leaf);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float through = clamp(-ndl, 0.0, 1.0) * 0.5;
	float toward = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (vec3(lit * sun) + BACKLIGHT * (through + toward * 1.4)) / PI;
}
