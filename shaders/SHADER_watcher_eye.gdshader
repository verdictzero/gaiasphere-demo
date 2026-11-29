// THE WATCHER'S EYE (SCRIPT_watcher.gd): drawn, not modelled. A flat thing in a
// body that is not flat: an almond in a red line (two arcs meeting in a point at
// each corner), a ring in it and a dot in the ring, all in a pale line on black. The ring and the
// dot go where it is looking (`look`); it blinks (`open`); rows of it slip
// sideways now and then, as the body does. Red and brighter when it has seen you.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled;

uniform vec2 look = vec2(0.0);
uniform float open = 1.0;
uniform float seen = 0.0;
uniform float presence = 1.0;

float h1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	// The quad is twice as wide as tall: x from -1 to 1, y from -0.5 to 0.5.
	vec2 p = (UV - 0.5) * vec2(2.0, -1.0);
	float tick = floor(TIME * 8.0);
	float row = floor(UV.y * 14.0);
	p.x += (h1(row + tick) - 0.5) * 0.3 * step(0.9 - seen * 0.25, h1(row * 3.0 + tick));
	// The almond: what two circles, one above and one below, have in common.
	const float K = 0.62;
	float big = sqrt(K * K + 0.85 * 0.85);
	vec2 q = vec2(p.x, p.y / mix(0.06, 1.0, open));
	float lens = max(length(q - vec2(0.0, -K)) - big, length(q - vec2(0.0, K)) - big);
	const float LINE = 0.024;
	float inside = step(lens, 0.0);
	float outline = 1.0 - smoothstep(LINE * 0.6, LINE, abs(lens));
	float d = length(q - look);
	float ring = (1.0 - smoothstep(LINE * 0.5, LINE * 0.9, abs(d - 0.15))) * inside;
	float dot_in = (1.0 - smoothstep(0.045, 0.06, d)) * inside;
	float ink = max(outline, max(ring, dot_in));
	// BLACK, IN A PALE LINE (the user: "eye should be black with outlines being a
	// light color"); the line goes red when it has seen you.
	vec3 line_color = mix(vec3(0.93, 0.95, 0.88), vec3(1.0, 0.1, 0.07), seen);
	ALBEDO = mix(vec3(0.0), line_color, ink);
	ALPHA = max(ink, inside) * presence;
}
