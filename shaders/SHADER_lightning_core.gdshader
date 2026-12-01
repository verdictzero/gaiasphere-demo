// THE LITTLE ORB IN THE MIDDLE OF THE MAGIC REACTOR'S LIGHTNING GLOBE, where
// the lightning comes from (SHADER_lightning_globe): white hot at its middle,
// violet at its edge, throbbing a little.
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 hot_colour : source_color = vec3(1.0, 0.9, 1.0);
uniform vec3 edge_colour : source_color = vec3(0.72, 0.3, 1.0);
uniform float strength = 3.0;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float throb = 0.85 + 0.15 * sin(TIME * 9.0) * sin(TIME * 2.3 + 1.0);
	ALBEDO = mix(edge_colour, hot_colour, pow(facing, 1.5)) * strength * throb;
}
