// A HEADLAMP'S LENS (SCRIPT_uni_truck.gd: the model's `lightLens`): clear glass
// that BENDS what is behind it (the lamp's reflector and LEDs, read off the
// screen at a place pushed by the glass's slope, most at its edge), a little
// ribbed so the bending ripples across it, edged with a bright rim and a hard
// shine; and while the lights are on (`lit`) warm light in it.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float refraction = 0.035;
// Ribs across the glass, so what is seen through it ripples (in the glass's own measure).
uniform float ribs = 38.0;
uniform float rib_depth = 0.35;
uniform vec3 tint : source_color = vec3(0.92, 0.95, 1.0);
uniform vec3 lit_colour : source_color = vec3(1.0, 0.95, 0.85);
instance uniform float lit = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);
	// The ribs: a ripple added to the slope the light is bent by.
	float rib = sin(local_pos.x * ribs) * rib_depth;
	vec2 bend = (n.xy + vec2(rib, rib * 0.4)) * refraction * (0.4 + 0.6 * (1.0 - facing));
	vec3 behind = textureLod(screen_tex, SCREEN_UV - bend, 0.0).rgb;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.02;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	EMISSION = behind * tint * (1.0 - fresnel * 0.5) + tint * fresnel * 0.15 + lit_colour * lit * (0.25 + 0.2 * facing);
	ALPHA = 1.0;
}
