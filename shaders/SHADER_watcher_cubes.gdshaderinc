// THE WATCHER'S CUBES, WHERE EACH ONE IS (SCRIPT_watcher.gd): worked out HERE,
// on the card, not by the script: there are thousands of them and each is
// somewhere else, another size, many times a second (the user: "smaller
// blocks ... block change frequency increased like 7x, a wall of noise"). Both
// of the body's shaders use this (the mass and the outline), so that the line
// goes round the same cubes.
//
// A cube carries only four numbers of its own (INSTANCE_CUSTOM, set once). Its
// clock ticks `rate` times a second, more or less (each its own pace); at every
// tick it is thrown again: gone (`gone` of the time), or set on one of the
// slab's faces, most of it sunk in and a little standing out. The slab inside
// (the one whose first number is over 1) fills the whole of it so that nothing
// shows between them.
//
// IT DOES NOT COME UP OUT OF THE GROUND (the user: "don't make them sink into
// the ground"): it stands its full height from the first, and COMES OUT OF THE
// NOISE: `presence` is the share of its cubes that are there, and the slab
// flickers in behind them.

// Wide, tall, deep: metres.
uniform vec3 slab = vec3(4.8, 17.0, 1.2);
uniform float presence = 1.0;
// 0 searching, 1 it has seen you: twice as fast, and red.
uniform float fury = 0.0;
// Times a second a cube is thrown again, the share of throws it is not there,
// and the size of a block (least, most; metres).
uniform float rate = 28.0;
uniform float gone = 0.3;
uniform vec2 block = vec2(0.05, 0.3);

float wh(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// A corner `v` of the unit box, put where this cube's corner is (in the body's
// frame), `grow` metres out on every side (the outline's width). `look` is the
// cube's four numbers for this throw, for what is seen through it.
vec3 watcher_cube(vec3 v, vec4 seed, float grow, out vec4 look) {
	if (seed.r > 1.5) {
		float beat = mod(floor(TIME * 30.0), 8192.0);
		float there = step(wh(vec3(3.7, 9.1, beat)), smoothstep(0.35, 1.0, presence));
		look = vec4(0.5, 0.5, seed.b, 1.0);
		vec3 whole = max(slab - vec3(0.12, 0.0, 0.12), vec3(0.05));
		return vec3(0.0, slab.y * 0.5, 0.0) + (v * whole + sign(v) * grow) * there;
	}
	float tick = floor(TIME * rate * mix(0.4, 1.6, seed.a) * (1.0 + fury) + seed.b * 64.0);
	vec3 key = vec3(seed.r * 917.0 + 1.0, seed.g * 613.0 + 1.0, mod(tick, 8192.0));
	float shown = step(gone, wh(key)) * step(seed.b, presence);
	float base = block.x * pow(block.y / block.x, wh(key + vec3(7.1, 0.0, 0.0)));
	vec3 size = base * exp((vec3(wh(key + vec3(0.0, 5.3, 0.0)), wh(key + vec3(11.7, 5.3, 0.0)), wh(key + vec3(3.1, 17.9, 0.0))) - 0.5) * 0.8);
	vec2 half = slab.xz * 0.5;
	vec3 at = vec3(mix(-half.x, half.x, wh(key + vec3(23.3, 1.9, 0.0))),
			slab.y * wh(key + vec3(1.3, 29.7, 0.0)),
			mix(-half.y, half.y, wh(key + vec3(31.1, 13.3, 0.0))));
	float proud = mix(0.1, 0.75, wh(key + vec3(41.9, 3.7, 0.0)));
	float side = sign(wh(key + vec3(5.9, 43.1, 0.0)) - 0.5);
	float pick = wh(key + vec3(47.3, 37.1, 0.0));
	if (pick < 0.76) {
		at.z = (half.y - size.z * 0.5 + size.z * proud) * side;        // a broad face
	} else if (pick < 0.96) {
		at.x = (half.x - size.x * 0.5 + size.x * proud) * side;        // an edge
	} else {
		at.y = slab.y - size.y * 0.5 + size.y * proud * 0.6;           // the top
	}
	at.y = clamp(at.y, size.y * 0.5, slab.y + size.y * 0.3);
	look = vec4(wh(key + vec3(53.9, 0.0, 0.0)), wh(key + vec3(0.0, 59.3, 0.0)), wh(key + vec3(61.7, 67.1, 0.0)), wh(key + vec3(71.3, 2.3, 0.0)));
	return at + (v * size + sign(v) * grow) * shown;
}
