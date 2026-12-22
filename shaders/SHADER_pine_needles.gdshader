// PINE, THE PART WITH HOLES IN IT (assets/pine): needles, bare twigs, the ragged top of
// the furrowed bark where it gives way to the orange, and flakes of bark coming loose.
// The same atlas as SHADER_pine_bark. Drawn from both sides, each card lit by its one
// outward normal whichever side is seen (SHADER_foliage says why), and lit as leaves
// are where the atlas says it is needles (blue of `orm_tex`): bark lets no light through.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);          // the needles'
uniform vec3 bark_tint : source_color = vec3(1.0);     // the same as SHADER_pine_bark's `tint`
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.45;
// How much the cut gives way, for each mipmap past the second.
uniform float far_fill : hint_range(0.0, 1.0) = 0.28;
// Finer mipmaps than the distance asks for: at the usual ones a spray of needles is a
// blot with the outline of a maple leaf by the time it is overhead. (It costs a little
// more shimmer, so it is let go again where a spray is a few pixels across.)
uniform float mip_bias : hint_range(-3.0, 0.0) = -1.5;
uniform float normal_strength : hint_range(0.0, 4.0) = 1.0;
uniform float crevice : hint_range(0.0, 1.0) = 0.5;
uniform float crown_shade : hint_range(0.0, 1.0) = 0.7;
uniform vec3 backlight : source_color = vec3(0.16, 0.2, 0.06);
uniform float sss_strength : hint_range(0.0, 8.0) = 4.5;
uniform float wrap : hint_range(0.0, 1.0) = 0.45;
// Where the atlas's barks end and its cut-outs begin, across.
const float BARK_END = 0.5483;

#include "res://shaders/SHADERINC_pine_wind.gdshaderinc"
#include "res://shaders/SHADERINC_lod_fade.gdshaderinc"
global uniform float enviro_wetness;
global uniform float plain_shading;

varying float leaf;

void vertex() {
	leaf = UV.x > BARK_END ? 1.0 : 0.0;
	lod_keep = lod_fade_window(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	VERTEX += pine_wind(VERTEX, UV2.x, COLOR, leaf);
	if (lod_fade_gone(lod_keep)) {
		VERTEX = MODEL_MATRIX[3].xyz;
	}
}

void fragment() {
	float mip = textureQueryLod(albedo_tex, UV).x;
	float bias = mip_bias * leaf * clamp((7.0 - mip) * 0.5, 0.0, 1.0);
	vec4 t = texture(albedo_tex, UV, bias);
	float cut = alpha_cut / (1.0 + leaf * far_fill * max(mip + bias - 2.0, 0.0));
	// (A plain discard, not the ALPHA scissor route: see SHADER_foliage.)
	if (t.a < cut || lod_fade_discard(FRAGCOORD.xy)) {
		discard;
	}
	vec3 orm = vec3(1.0, 0.85, leaf * 0.3);
	if (plain_shading < 0.5) {
		orm = texture(orm_tex, UV).rgb;
	}
	ALBEDO = t.rgb * mix(bark_tint, tint, leaf) * mix(1.0, mix(0.7, 0.8, leaf), enviro_wetness);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	NORMAL_MAP = texture(normal_tex, UV).xyz;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = mix(orm.g, 0.35, enviro_wetness * 0.6);
	SPECULAR = 0.35;
	AO = mix(1.0, orm.r, crevice) * mix(1.0, min(COLOR.r * 1.5, 1.0), crown_shade);
	AO_LIGHT_AFFECT = 0.35;
	// (light() has no way to read the texture: what it lets through goes by here.)
	BACKLIGHT = backlight * (sss_strength * leaf * (0.35 + orm.b));
}

// As SHADER_foliage: light wraps past the edge of the lit side, glows through from
// behind, and rims a crown with the sun behind it. All of it in shadow's keeping.
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float w = wrap * step(0.001, BACKLIGHT.g);
	float lit = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	float through = clamp(-ndl, 0.0, 1.0) * 0.5;
	float toward = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (vec3(lit) + BACKLIGHT * (through + toward * 1.4)) / PI;
}
