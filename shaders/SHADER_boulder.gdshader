// A BOULDER: lit rock, textured in world space on three planes so any instance
// scale or rotation keeps the same texel density, with moss on what faces the sky
// (SHADERINC_top_moss). The meshes are assets/boulder/*.
shader_type spatial;
render_mode cull_back;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// R ambient occlusion, G roughness, B metallic (Poly Haven's "arm").
uniform sampler2D rock_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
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
uniform float fleck_size = 55.0;
uniform float fleck_share : hint_range(0.0, 0.5) = 0.045;

vec3 fleck_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

#include "res://shaders/SHADERINC_top_moss.gdshaderinc"
#include "res://shaders/SHADERINC_lod_fade.gdshaderinc"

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
	vec3 orm = texture(rock_orm, p.zy).rgb * w.x + texture(rock_orm, p.xz).rgb * w.y
			+ texture(rock_orm, p.xy).rgb * w.z;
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
	vec3 bare = albedo;
	if (glisten > 0.0) {
		// THE VEINS: thin bands where a slow, warped field crosses its middle.
		float field = texture(rock_albedo, (w_pos.xy * 0.9 + w_pos.zy * 0.6) * 0.05).g
				+ 0.5 * texture(rock_albedo, (w_pos.zx * 0.8 - w_pos.yx * 0.7) * 0.11).r;
		float band = abs(fract(field * 3.0) - 0.5);
		float vein = (1.0 - smoothstep(0.03, 0.1, band)) * glisten;
		albedo = mix(albedo, vein_colour * (0.8 + 0.4 * orm.r), vein * 0.85);
		roughness = mix(roughness, 0.35, vein * 0.7);
		// THE FLECKS (near only: past a few tens of metres they are finer than a pixel).
		float near = 1.0 - smoothstep(18.0, 42.0, length(VERTEX));
		if (near > 0.0) {
			vec3 cell = floor(w_pos * fleck_size);
			vec3 r = fleck_hash(cell);
			float bright = step(1.0 - fleck_share * (1.0 + 2.0 * vein), r.x) * near * glisten;
			// (Its own facet: the face's normal swung a good way off.)
			world_n = normalize(mix(world_n, normalize(world_n + (r - 0.5) * 2.4), bright));
			roughness = mix(roughness, 0.12, bright);
			metal = bright * 0.75;
			albedo = mix(albedo, vec3(0.95, 0.93, 0.88), bright * 0.3);
		}
		bare = albedo;
	}
	top_moss(albedo, world_n, roughness, ao, w_pos, n, clamp(height, 0.0, 1.0));
	// (Nothing glints through moss.)
	float mossed = max(smoothstep(0.02, 0.12, distance(albedo, bare)), smoothstep(0.3, 0.6, n.y));
	metal *= 1.0 - mossed;

	if (ground_occlusion_height > 0.0) {
		ao *= mix(0.45, 1.0, smoothstep(0.0, ground_occlusion_height, foot));
	}
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	METALLIC = metal;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	NORMAL = normalize(mat3(VIEW_MATRIX) * world_n);
}
