// METAL THAT GETS HOT: a machine part in its own pictures (colour; and the packed
// one: green roughness, blue metal), which GLOWS FROM THE BOTTOM UP as `heat`
// goes from 0 to 1. The glow is the colour hot metal is: nothing, then a dull
// red, cherry, orange, yellow, and white. At a little heat only the foot of the
// part is dull red; as it rises the red climbs and what is below it goes on to
// orange and yellow; near 1 the whole part is yellow-white and its foot is
// white hot. It shimmers a little, as heat does. `heat` is the instance's own
// (set_instance_shader_parameter), so every part has its own temperature.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : filter_linear_mipmap;
// The part's height, metres as it stands, and how far its foot is under its origin.
uniform float height = 2.4;
uniform float foot = 0.0;
instance uniform float heat : hint_range(0.0, 1.0) = 0.0;

varying float up;

void vertex() {
	up = clamp((VERTEX.y * length(MODEL_MATRIX[1].xyz) + foot) / height, 0.0, 1.0);
}

// What colour metal glows at a temperature t (0 not at all .. 1 white hot).
vec3 glow_of(float t) {
	vec3 c = mix(vec3(0.0), vec3(0.45, 0.02, 0.0), smoothstep(0.05, 0.3, t));
	c = mix(c, vec3(1.0, 0.16, 0.01), smoothstep(0.25, 0.5, t));
	c = mix(c, vec3(1.0, 0.55, 0.06), smoothstep(0.45, 0.7, t));
	c = mix(c, vec3(1.0, 0.9, 0.45), smoothstep(0.65, 0.88, t));
	return mix(c, vec3(1.0, 0.98, 0.9), smoothstep(0.85, 1.0, t));
}

void fragment() {
	vec4 base = texture(albedo_tex, UV);
	vec3 orm = texture(orm_tex, UV).rgb;
	// How hot this height of it is: the foot is always the hottest, and the heat
	// reaches higher the hotter the whole thing is.
	float here = clamp(heat * 1.9 - up * 1.05, 0.0, 1.0);
	here *= 0.92 + 0.08 * sin(TIME * 3.1 + up * 23.0 + UV.x * 40.0);
	ALBEDO = mix(base.rgb, base.rgb * 0.25, smoothstep(0.3, 0.9, here));
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	EMISSION = glow_of(here) * (0.4 + 5.6 * here);
}
