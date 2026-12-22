// PINE, FAR OFF (assets/pine, the last level of detail): one card, two triangles, with
// the author's own pictures of the tree from eight sides on it. THE PICTURE IS THE ONE
// TAKEN FROM NEAREST WHERE THE EYE IS: a tree is not the same from every side, and here it
// is not the same from every side far off either. Round the line between two pictures one
// dithers out as the other dithers in, on the same card. The card turns about the vertical
// to the camera's plane, as the wood's billboards do. The picture's own normals light it, so its
// sunny side is the sunny side of the tree the meshes draw.
//
// ALL SIXTEEN KINDS ARE ON ONE SHEET AND IN ONE MATERIAL, so a wood of them is one draw.
// Which kind it is comes on the mesh (UV2.x), and on top of that with the instance
// (INSTANCE_CUSTOM.x): one kind's card stands for any other's.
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

// For each kind, its eight pictures (0 taken from +Z, then every 45 degrees round toward
// +X). `views_across`: the picture's left and right edge in metres from the trunk, then on
// the sheet. `views_up`: its foot and top, likewise. tools/build_pines.gd fills them in.
uniform vec4 views_across[128];
uniform vec4 views_up[128];

const float EIGHTH = 0.78540;    // the angle between two pictures
const float BLEND = 0.012;       // half the angle they change over in: a few steps' walk, so few stand half and half

varying flat float other_share;  // how much of the picture next to the nearest shows, 0 to a half
varying flat vec4 edges;         // the left and right edges of the two, on the sheet
varying vec2 other_uv;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	lod_keep = lod_fade_window(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	// Which picture: by where the eye is (not by which way it looks: turning the head
	// changes nothing), in the tree's own space.
	vec3 eye = CAMERA_POSITION_WORLD - root;
	vec2 at = vec2(dot(eye, MODEL_MATRIX[0].xyz), dot(eye, MODEL_MATRIX[2].xyz));
	float round_it = length(at) > 1e-3 ? atan(at.x, at.y) / EIGHTH : 0.0;
	float nearest = floor(round_it + 0.5);
	float off = round_it - nearest;                    // -0.5 to 0.5: toward the picture before it, or after
	int kind = int(UV2.x + INSTANCE_CUSTOM.x + 0.5) * 8;
	int one = kind + (int(nearest) + 8) % 8;
	int two = kind + (int(nearest) + (off > 0.0 ? 9 : 7)) % 8;
	other_share = 0.5 * smoothstep(0.5 - BLEND / EIGHTH, 0.5, abs(off));
	vec4 across = views_across[one];
	vec4 up = views_up[one];
	vec4 across_two = views_across[two];
	// While both show, the card is as wide as the two of them.
	vec2 wide = other_share > 0.0 ? vec2(min(across.x, across_two.x), max(across.y, across_two.y)) : across.xy;
	float x = mix(wide.x, wide.y, UV.x);
	float y = mix(up.x, up.y, UV.y);
	UV = vec2(mix(across.z, across.w, (x - across.x) / (across.y - across.x)), mix(up.z, up.w, UV.y));
	other_uv = vec2(mix(across_two.z, across_two.w, (x - across_two.x) / (across_two.y - across_two.x)), mix(views_up[two].z, views_up[two].w, (y - up.x) / (up.y - up.x)));
	edges = vec4(across.zw, across_two.zw);
	vec3 to_eye = INV_VIEW_MATRIX[2].xyz;              // the camera's back, out of the screen
	to_eye.y = 0.0;
	to_eye = length(to_eye) > 1e-3 ? normalize(to_eye) : vec3(0.0, 0.0, 1.0);
	vec3 right = vec3(to_eye.z, 0.0, -to_eye.x);
	vec3 world = root + right * (x * length(MODEL_MATRIX[1].xyz)) + MODEL_MATRIX[1].xyz * y;
	if (lod_fade_gone(lod_keep)) {
		world = root;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * to_eye);
	TANGENT = normalize(mat3(VIEW_MATRIX) * right);
	BINORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	vec3 n = texture(normal_tex, UV).xyz;
	if (other_share > 0.0) {
		// (The same card for all of one tree, so all four pixels of a square come this way.)
		vec4 c_two = texture(albedo_tex, other_uv);
		vec3 n_two = texture(normal_tex, other_uv).xyz;
		c.a *= step(edges.x, UV.x) * step(UV.x, edges.y);
		c_two.a *= step(edges.z, other_uv.x) * step(other_uv.x, edges.w);
		if (fract(52.9829189 * fract(dot(FRAGCOORD.xy + 31.0, vec2(0.06711056, 0.00583715)))) < other_share) {
			c = c_two;
			n = n_two;
		}
	}
	// (Greener than it is red: needles. The trunk lets no light through.)
	float leaf = smoothstep(-0.02, 0.05, c.g - c.r);
	if (c.a < mix(bark_cut, alpha_cut, leaf) || lod_fade_discard(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = c.rgb * tint * mix(1.0, 0.8, enviro_wetness);
	NORMAL_MAP = n;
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
