shader_type spatial;
render_mode cull_disabled;

// THE CONVEYOR'S BELT: dark, with raised-looking chevrons that run the way the
// belt runs. UV is metres: x across the belt from its middle, y along it from
// where it starts. `travel` is how far the belt has run (SCRIPT_conveyor.gd
// moves it on), so the chevrons keep pace with what the belt carries and stop
// when it is stopped.

uniform vec3 belt : source_color = vec3(0.0126, 0.0008, 0.032);
uniform float travel = 0.0;
/// Metres from one chevron to the next, how much of that one is, and how far
/// its point leads its ends for each metre out from the middle.
uniform float pitch = 0.6;
uniform float width = 0.22;
uniform float sweep = 0.45;

void fragment() {
	float v = (UV.y - travel + abs(UV.x) * sweep) / pitch;
	float f = fract(v);
	float soft = clamp(fwidth(v) * 1.5, 0.002, 0.5);
	float rib = smoothstep(0.0, soft, f) * (1.0 - smoothstep(width, width + soft, f));
	// (Far off, where a chevron is less than a pixel, the even grey of them all.)
	rib = mix(rib, width, smoothstep(0.25, 0.5, soft));
	ALBEDO = mix(belt, belt * 2.2 + vec3(0.03), rib);
	ROUGHNESS = mix(0.9, 0.6, rib);
	METALLIC = 0.1;
}
