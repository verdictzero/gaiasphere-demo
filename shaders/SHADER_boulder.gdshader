// A BOULDER: lit rock, textured in world space on three planes so any instance
// scale or rotation keeps the same texel density, with moss on what faces the sky
// (SHADERINC_top_moss). The meshes are assets/boulder/*.
shader_type spatial;
render_mode cull_back;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// R ambient occlusion, G roughness, B metallic (Poly Haven's "arm").
uniform sampler2D rock_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// (The options panel's "Colour and normal only": the third texture, of
// roughness, metal and crevice shade, is not read at all.)
global uniform float plain_shading;
// Tiles per metre.
uniform float rock_scale = 0.3;
uniform vec3 rock_tint : source_color = vec3(1.0);
uniform float rock_normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float triplanar_sharpness : hint_range(1.0, 16.0) = 5.0;
// Breaks up the tiling on big rock: light and dark patches several tiles across.
uniform float macro_variation : hint_range(0.0, 1.0) = 0.5;
// Darkens the foot of the boulder where it sits in the ground: metres above the origin.
// 0 turns it off (cliff chunks, whose origin is at their top).
uniform float ground_occlusion_height = 0.35;
// A ROCK THAT CAN BE MINED GLISTENS (the user: "make minable rocks glisten in
// the sun and different from cliff rocks"): it is shot through with pale
// VEINS, and veins and stone alike are full of bright FLECKS, each a little
// mirror facing its own way, which catch the sun one after another as the
// rock is walked past. 0: plain rock (the cliffs' chunks).
uniform float glisten : hint_range(0.0, 1.0) = 0.0;
uniform vec3 vein_colour : source_color = vec3(0.86, 0.84, 0.78);
// Flecks to a metre, and the share of them that are bright.
uniform float fleck_size = 140.0;
uniform float fleck_share : hint_range(0.0, 0.5) = 0.08;

vec3 fleck_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

#include "res://shaders/SHADERINC_top_moss.gdshaderinc"
#include "res://shaders/SHADERINC_lod_fade.gdshaderinc"
#include "res://shaders/SHADERINC_snow.gdshaderinc"

varying vec3 w_pos;
varying vec3 w_nrm;
varying float foot;

void vertex() {
	lod_keep = lod_fade_window(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	foot = w_pos.y - MODEL_MATRIX[3].y;
	if (lod_fade_gone(lod_keep)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (lod_fade_discard(FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(w_nrm);
	vec3 w = pow(abs(n), vec3(triplanar_sharpness));
	w /= w.x + w.y + w.z;
	vec3 p = w_pos * rock_scale;

	vec3 albedo = texture(rock_albedo, p.zy).rgb * w.x + texture(rock_albedo, p.xz).rgb * w.y
			+ texture(rock_albedo, p.xy).rgb * w.z;
	vec3 orm = vec3(1.0, 0.85, 0.0);
	if (plain_shading < 0.5) {
		orm = texture(rock_orm, p.zy).rgb * w.x + texture(rock_orm, p.xz).rgb * w.y
				+ texture(rock_orm, p.xy).rgb * w.z;
	}
	// Each plane's normal map, swung into world space and blended ("whiteout").
	vec3 tx = texture(rock_normal, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(rock_normal, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(rock_normal, p.xy).xyz * 2.0 - 1.0;
	tx.xy *= rock_normal_strength;
	ty.xy *= rock_normal_strength;
	tz.xy *= rock_normal_strength;
	vec3 nx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	vec3 ny = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	vec3 nz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	vec3 world_n = normalize(nx.zyx * w.x + ny.xzy * w.y + nz.xyz * w.z);

	float macro = texture(rock_albedo, (w_pos.xy + w_pos.zy * 0.83) * rock_scale * 0.11).g
			+ texture(rock_albedo, (w_pos.zx + w_pos.yx * 0.71) * rock_scale * 0.037).g;
	albedo *= rock_tint * mix(1.0, 0.45 + macro * 1.1, macro_variation);
	float roughness = orm.g;
	float ao = orm.r;
	float height = dot(albedo, vec3(0.333)) * 1.6;      // pale rock stands proud, dark is crevice
	float metal = 0.0;
	float sparkle = 0.0;
	vec3 bare = albedo;
	if (glisten > 0.0) {
		// THE VEINS: thin bands where a slow, warped field crosses its middle.
		float field = texture(rock_albedo, (w_pos.xy * 0.9 + w_pos.zy * 0.6) * 0.05).g
				+ 0.5 * texture(rock_albedo, (w_pos.zx * 0.8 - w_pos.yx * 0.7) * 0.11).r;
		float band = abs(fract(field * 3.0) - 0.5);
		float vein = (1.0 - smoothstep(0.03, 0.1, band)) * glisten;
		albedo = mix(albedo, vein_colour * (0.8 + 0.4 * orm.r), vein * 0.85);
		roughness = mix(roughness, 0.35, vein * 0.7);
		// THE FLECKS: one small round mirror in some of the cells of a fine
		// grid, each tilted its own way, edges softened, and faded out once a
		// cell is smaller than about a pixel (no shimmer far off).
		float px = length(fwidth(w_pos)) * fleck_size;
		float near = 1.0 - smoothstep(0.6, 1.6, px);
		if (near > 0.0) {
			vec3 grid = w_pos * fleck_size;
			vec3 cell = floor(grid);
			vec3 r = fleck_hash(cell);
			vec3 r2 = fleck_hash(cell + 17.0);
			float picked = step(1.0 - fleck_share * (1.0 + 2.0 * vein), r.x);
			float disc = 1.0 - smoothstep(0.12, 0.3, length(fract(grid) - 0.5 - (r2 - 0.5) * 0.3));
			float bright = picked * disc * near * glisten;
			// (Its own facet: the face's normal swung a little off.)
			vec3 facet = normalize(world_n + (r - 0.5) * 1.1);
			world_n = normalize(mix(world_n, facet, bright));
			roughness = mix(roughness, 0.04, bright);
			metal = bright;
			albedo = mix(albedo, vec3(0.98, 0.96, 0.9), bright * 0.55);
			// A glint when the facet looks back at the eye: twinkles as you pass.
			vec3 v_facet = normalize(mat3(VIEW_MATRIX) * facet);
			sparkle = bright * pow(clamp(dot(v_facet, VIEW), 0.0, 1.0), 24.0) * 1.6;
		}
		bare = albedo;
	}
	top_moss(albedo, world_n, roughness, ao, w_pos, n, clamp(height, 0.0, 1.0));
	snow_lay(albedo, world_n, roughness, w_pos, n, clamp(height, 0.0, 1.0), 1.0);
	// (Nothing glints through moss.)
	float mossed = max(smoothstep(0.02, 0.12, distance(albedo, bare)), smoothstep(0.3, 0.6, n.y));
	metal *= 1.0 - mossed;
	sparkle *= 1.0 - mossed;

	if (ground_occlusion_height > 0.0) {
		ao *= mix(0.45, 1.0, smoothstep(0.0, ground_occlusion_height, foot));
	}
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	METALLIC = metal;
	EMISSION = vec3(1.0, 0.97, 0.9) * sparkle;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	NORMAL = normalize(mat3(VIEW_MATRIX) * world_n);
}
