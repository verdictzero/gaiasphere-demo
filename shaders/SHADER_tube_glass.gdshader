// GLASS, for the test article's tube (SCRIPT_power.gd): all but clear seen
// square on, and showing more of itself the more edge on it is seen (the rim of
// a glass tube is what you see of it), with a hard bright shine.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.78, 0.9, 0.95);
uniform float body = 0.06;        // how much of it shows square on
uniform float rim = 0.55;         // and edge on

void fragment() {
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.5);
	ALBEDO = tint;
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ALPHA = mix(body, rim, edge);
}
