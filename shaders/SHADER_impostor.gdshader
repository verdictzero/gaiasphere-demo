// IMPOSTORS: the far levels of detail of a tree or fern, drawn from baked views
// (assets/*/textures/impostors). With `billboard` off this is the crossed pair of
// planes; with it on, a single quad that turns about the vertical to face the
// camera. The crossed planes (the ferns) are lit by their up-leaning vertex
// normals alone: a normal map on two crossed planes lights one of them and
// blacks out the other.
//
// A TREE'S BILLBOARD IS LIT AS THE ROUND THING IT STANDS FOR (`volume_light`;
// the user: "we need final tier billboard LODs to look and be lit more like
// real trees, maybe with a PBR impostor system or different lighting
// technique"). A flat card lit by one normal is one flat tone: a wood of them
// reads as cut-outs. So, per pixel:
//   round     the normal is that of a cone-shaped crown: out to the side at
//             the crown's edge, at the eye in the middle, leaning up as boughs
//             do; the crown's width at each height is the fir's own outline.
//             The sun's side of every tree is bright and the far side in shade,
//             as it is on the meshes nearer by.
//   detail    the baked normals (the impostor's own normal atlas) break that
//             up, bough by bough.
//   depth     the crown is darker low down and deep in, where a real one
//             shades itself.
//   leaves    the light is SHADER_foliage's: wrapped past the terminator, and
//             glowing through from behind (the bright rim of a backlit tree).
shader_type spatial;
// They neither cast shadows (SCRIPT_flora.gd) nor take them: a shadow falling
// across flat planes draws the planes.
render_mode cull_back, skip_vertex_transform, shadows_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.33;
uniform bool billboard = false;
// With `billboard`: turned to the CAMERA'S PLANE, about the vertical (every one
// square to the screen, parallel to each other: the user's "camera plane Y axis
// billboards"), and not each to the camera's own position.
uniform bool face_plane = false;
// The round lighting above (billboards only), and what it is made with.
uniform bool volume_light = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
// The card's own U runs over the first of four views side by side, as the
// atlases were first made (0 to a quarter). A FIR'S IS ONE VIEW, THE WHOLE
// PICTURE (tools/bake_tree_impostors.gd: 1024 x 2048, drawn from the fir's own
// mesh with no light on it): its U is stretched to all of it by this.
uniform float uv_scale_x = 1.0;
// MANY KINDS OF TREE, ONE DRAW (`sheet_cards`; the firs). There are two dozen
// firs, and a card and a picture apiece was a draw apiece for every square of
// the island in view. So their pictures are all on one sheet, they all share
// one mesh, and each tree says which it is: its instance's custom data is
// (kind, 1 or -1: its picture turned over or not). The mesh is five rows of
// two corners, a corner's x being its side (-1, 1) and its y its row, and the
// kind's own outline is put on it here: `card_y`, `card_w` and `card_tip` are
// the heights of the five rows and half the card's width at each, metres
// (tools/build_fir.py fits them to the tree, so a card is the crown and its
// stem and not the rectangle round them), and `card_rect` is where on the
// sheet the kind's picture is (corner and size, as texture coordinates).
uniform bool sheet_cards = false;
uniform vec4 card_rect[24];
uniform vec4 card_y[24];
uniform vec4 card_w[24];
uniform vec4 card_tip[24];
// With `sheet_cards`: a tree is not drawn further off than this many times
// its own height (0: however far). A sapling a long way off is nothing but a
// few vertices; this folds them away, and dithers it out as it goes.
uniform float vanish_heights = 0.0;
uniform float round_amount : hint_range(0.0, 1.0) = 0.9;
uniform float detail_amount : hint_range(0.0, 1.5) = 0.55;
uniform float up_lean : hint_range(0.0, 1.5) = 0.45;
uniform float depth_shade : hint_range(0.0, 1.0) = 0.3;
uniform float self_shade : hint_range(0.0, 1.0) = 0.75;
// How much of the sun gets to a leaf of the crown at all: a mesh's boughs
// shade the boughs under them, a card's do not. (1: all of it.)
uniform float sun_reach : hint_range(0.0, 1.0) = 1.0;
uniform vec3 backlight : source_color = vec3(0.1, 0.14, 0.05);
uniform float sss_strength : hint_range(0.0, 8.0) = 4.5;
uniform float wrap : hint_range(0.0, 1.0) = 0.45;

varying vec3 card_right;       // in view space: across the card, and out of it at the eye
varying vec3 card_out;
varying vec3 card_up;
varying vec3 card_at;          // across the picture (-1 to 1), up it (0 to 1), and 1 or -1: turned over
varying float card_girth;      // half the card's width here, as a share of its widest (0: not known)
varying float card_thin;       // (set in fragment, for light) how little crown the sun has to come through here

global uniform float enviro_wetness;
#include "res://shaders/SHADERINC_lod_fade.gdshaderinc"

void vertex() {
	lod_keep = lod_fade_window(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	vec3 world;
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (billboard) {
		vec3 root = MODEL_MATRIX[3].xyz;
		vec3 to_cam = CAMERA_POSITION_WORLD - root;
		if (face_plane) {
			to_cam = INV_VIEW_MATRIX[2].xyz;       // the camera's back, out of the screen
		}
		to_cam.y = 0.0;
		to_cam = length(to_cam) > 1e-4 ? normalize(to_cam) : vec3(0.0, 0.0, 1.0);
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		vec2 corner = VERTEX.xy;
		if (sheet_cards) {
			int kind = int(INSTANCE_CUSTOM.x + 0.5);
			int row = int(VERTEX.y + 0.5);
			vec4 ys = card_y[kind];
			vec4 ws = card_w[kind];
			vec2 tip = card_tip[kind].xy;
			float widest = max(max(max(ws.x, ws.y), max(ws.z, ws.w)), tip.y);
			corner = vec2(VERTEX.x * (row < 4 ? ws[row] : tip.y), row < 4 ? ys[row] : tip.x);
			card_at = vec3(corner.x / widest, (corner.y - ys.x) / (tip.x - ys.x), INSTANCE_CUSTOM.y < 0.0 ? -1.0 : 1.0);
			card_girth = abs(corner.x) / widest;
			vec4 rect = card_rect[kind];
			UV = rect.xy + vec2(card_at.x * card_at.z * 0.5 + 0.5, 1.0 - card_at.y) * rect.zw;
			if (vanish_heights > 0.0) {
				float gone_at = vanish_heights * tip.x * sy;
				float away = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
				lod_keep.y = min(lod_keep.y, 1.0 - smoothstep(gone_at * 0.8, gone_at, away));
			}
		} else {
			card_at = vec3(UV.x * uv_scale_x * 2.0 - 1.0, 1.0 - UV.y, 1.0);
			card_girth = 0.0;
			UV.x *= uv_scale_x;
		}
		world = root + right * corner.x * sx + vec3(0.0, corner.y * sy, 0.0);
		n = normalize(to_cam * 0.5 + vec3(0.0, 0.85, 0.0));
		card_right = mat3(VIEW_MATRIX) * right;
		card_out = mat3(VIEW_MATRIX) * to_cam;
		card_up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	} else {
		world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		UV.x *= uv_scale_x;
	}
	if (lod_fade_gone(lod_keep)) {
		world = MODEL_MATRIX[3].xyz;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	if (c.a * 1.6 < alpha_cut || lod_fade_discard(FRAGCOORD.xy)) {
		discard;       // see SHADER_foliage: not the ALPHA scissor route
	}
	vec3 albedo = c.rgb * tint * mix(1.0, 0.8, enviro_wetness);
	if (volume_light && billboard) {
		// Where on the tree: across (-1 to 1 over the card) and up (0 foot, 1 tip).
		float across = card_at.x;
		float up = card_at.y;
		// The crown's half-width there, as a share of the card's: a cone on a stem.
		// (A fir's card is cut to its own outline, and says how wide that is here.)
		float girth = card_girth > 0.0 ? max(card_girth, 0.08) : clamp(1.35 * (1.0 - up), 0.1, 0.68);
		float side = clamp(across / girth, -1.0, 1.0) * round_amount;
		vec3 round_n = card_right * side + card_out * sqrt(max(1.0 - side * side, 0.0)) + card_up * up_lean;
		// (The baked normals: x across the card, y up it.)
		vec2 fine = (texture(normal_tex, UV).rg * 2.0 - 1.0) * detail_amount;
		NORMAL = normalize(round_n + card_right * fine.x * card_at.z + card_up * fine.y);
		// Darker low down and toward the stem, lighter at the tip and the edge.
		float deep = (1.0 - abs(side)) * (1.0 - smoothstep(0.25, 0.95, up));
		albedo *= 1.0 - depth_shade * deep;
		// A CARD TAKES NO SHADOW, AND A CROWN SHADES ITSELF. Light from behind
		// comes through a real crown only where it is thin, at its edge and its
		// tip; through the middle of it there is the whole tree in the way.
		// (Without this a card against the sun glowed all over, where the mesh
		// it stands for is dark with a bright rim.)
		card_thin = clamp(1.0 - self_shade * deep * 1.6, 0.0, 1.0);
	} else {
		card_thin = 1.0;
	}
	ALBEDO = albedo;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}


// The leaves' own light (SHADER_foliage's), for a tree's billboard.
void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (volume_light && billboard) {
		// (The side turned from the sun is in the crown's own shade as well as
		// turned away: the wrapped light there is what the leaves let through.)
		float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0) * mix(card_thin, 1.0, smoothstep(-0.1, 0.5, ndl)) * sun_reach;
		float through = clamp(-ndl, 0.0, 1.0) * 0.5;
		float toward = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0);
		vec3 passed = backlight * sss_strength * (through + toward * 1.4) * card_thin;
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (vec3(lit) + passed) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(ndl, 0.0, 1.0) / PI;
	}
}
