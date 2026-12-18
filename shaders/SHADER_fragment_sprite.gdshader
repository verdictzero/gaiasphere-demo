shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// A GAZEBONIUM FRAGMENT ON A BELT (SCRIPT_conveyor.gd): one piece off the sheet
// of crystal bits (eight across, four down), always turned to the eye. Which
// piece is the instance's custom data (x, y: the cell). Cut out, not blended:
// under water the view is redrawn from a copy taken before anything see-through.

uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform vec2 cells = vec2(8.0, 4.0);
uniform float glow = 0.35;

void vertex() {
	UV = (UV + INSTANCE_CUSTOM.xy) / cells;
	// (Turned to the eye, upright; its size is the instance's.)
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 world = at + (side * VERTEX.x + vec3(0.0, 1.0, 0.0) * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec4 c = texture(sheet, UV);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
	EMISSION = c.rgb * glow;
	ROUGHNESS = 0.35;
}
