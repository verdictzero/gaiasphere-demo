// PINE, THE SOLID PART (assets/pine): trunk, limbs and dead boughs, every triangle of
// them that has no hole in it. All sixteen trees share one atlas and this one material.
// The atlas runs on for ever up and down but not across: the meshes are cut to it.
shader_type spatial;
render_mode cull_back, world_vertex_coords;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// red the bark's own crevice shade, green roughness, blue how much light needles let through
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_strength : hint_range(0.0, 4.0) = 1.0;
// How much of the crevices' shade and of the tree's own is taken.
uniform float crevice : hint_range(0.0, 1.0) = 0.5;
uniform float crown_shade : hint_range(0.0, 1.0) = 0.7;

#include "res://shaders/SHADERINC_pine_wind.gdshaderinc"
#include "res://shaders/SHADERINC_lod_fade.gdshaderinc"
global uniform float enviro_wetness;
global uniform float plain_shading;

void vertex() {
	lod_keep = lod_fade_window(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	VERTEX += pine_wind(VERTEX, UV2.x, COLOR, 0.0);
	if (lod_fade_gone(lod_keep)) {
		VERTEX = MODEL_MATRIX[3].xyz;
	}
}

void fragment() {
	if (lod_fade_discard(FRAGCOORD.xy)) {
		discard;
	}
	vec3 orm = vec3(1.0, 0.9, 0.0);
	if (plain_shading < 0.5) {
		orm = texture(orm_tex, UV).rgb;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * tint * mix(1.0, 0.7, enviro_wetness);
	NORMAL_MAP = texture(normal_tex, UV).xyz;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = mix(orm.g, 0.4, enviro_wetness * 0.6);
	SPECULAR = 0.35;
	AO = mix(1.0, orm.r, crevice) * mix(1.0, min(COLOR.r * 1.5, 1.0), crown_shade);
	AO_LIGHT_AFFECT = 0.35;
	METALLIC = 0.0;
}
