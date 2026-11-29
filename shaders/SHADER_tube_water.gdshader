// THE WATER IN THE GLASS TUBE (SCRIPT_power.gd's test article): the tube's own
// shape drawn again a little smaller and CUT OFF LEVEL AT THE WATER'S HEIGHT, a
// height in the WORLD (`level`, metres up), so the surface is flat to gravity
// whatever way the tube is stood, and rises and falls as the tube fills and
// empties. Looking down into the cut you see the inside of the far wall, and
// that is drawn as the surface (pale, facing up), which is what makes a cut
// shell read as a body of water with a top to it. The surface laps a little
// while it is moving (`stir`).
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;

// The water's height, metres up in the world; and how much it is moving (0 still, 1 pouring).
instance uniform float level = -1000.0;
instance uniform float stir = 0.0;
uniform vec3 deep : source_color = vec3(0.05, 0.3, 0.55);
uniform vec3 shallow : source_color = vec3(0.25, 0.62, 0.85);
uniform vec3 surface_color : source_color = vec3(0.62, 0.86, 0.98);

varying vec3 world_at;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float top = level + stir * 0.012 * (sin(TIME * 5.0 + world_at.x * 23.0) + sin(TIME * 3.7 + world_at.z * 19.0));
	if (world_at.y > top) {
		discard;
	}
	float under = top - world_at.y;
	if (FRONT_FACING) {
		// The body of it, through the glass: deeper blue further down, and a bright
		// line just under the surface, as water shows against glass.
		vec3 c = mix(shallow, deep, clamp(under * 1.2, 0.0, 1.0));
		c = mix(c, surface_color, (1.0 - smoothstep(0.0, 0.035, under)) * 0.8);
		ALBEDO = c;
		ALPHA = 0.78;
		ROUGHNESS = 0.08;
		SPECULAR = 0.7;
	} else {
		// The cut: the surface, level, facing up.
		ALBEDO = surface_color;
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		ALPHA = 0.9;
		ROUGHNESS = 0.05;
		SPECULAR = 0.8;
	}
}
