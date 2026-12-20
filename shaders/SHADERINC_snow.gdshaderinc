// SNOW ON ANYTHING THAT STANDS OUT OF DOORS (after MicroSplat's snow module):
// how deep it lies is the weather's (`enviro_snow`, 0..1, SCRIPT_enviro.gd); it
// lies on what is level and slides off what is steep, gathers in the hollows of
// a surface first (so stones and tufts stand out of a thin fall and are buried
// by a deep one), and is patchy while it is thin. Used by the ground, the
// cliff's rocks and the boulders, so one fall covers them all alike.
//
//   snow_lay(albedo, world_n, roughness, world_pos, geo_n, relief, gain)
//     relief: the surface's own height at this texel, 0 (hollow) .. 1 (proud).
//     gain: what the shader multiplies its colour by afterwards (its brightness).
// Returns how much of the pixel is snow.
global uniform float enviro_snow;

float snow_hash(ivec2 c) {
	uint h = (uint(c.x) * 73856093u) ^ (uint(c.y) * 19349663u) ^ 2654435761u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 0xFFFFFFu) / 16777216.0;
}

float snow_noise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = q - i;
	f = f * f * (3.0 - 2.0 * f);
	ivec2 c = ivec2(i);
	return mix(mix(snow_hash(c), snow_hash(c + ivec2(1, 0)), f.x),
			mix(snow_hash(c + ivec2(0, 1)), snow_hash(c + ivec2(1, 1)), f.x), f.y);
}

float snow_lay(inout vec3 albedo, inout vec3 world_n, inout float roughness, vec3 world_pos, vec3 geo_n, float relief, float gain) {
	if (enviro_snow <= 0.002) {
		return 0.0;
	}
	// (By the surface's own lean and its bumps together: a boulder's shoulders
	// shed it, the cracks across a level slab hold it.)
	float lean = smoothstep(0.35, 0.8, mix(geo_n.y, world_n.y, 0.5));
	float drift = snow_noise(world_pos.xz / 7.0) * 0.6 + snow_noise(world_pos.xz / 1.9) * 0.4;
	float need = (1.0 - lean) * 1.1 + drift * 0.42 + relief * 0.3;
	float cover = smoothstep(need - 0.06, need + 0.06, enviro_snow * 0.92);
	if (cover <= 0.0) {
		return 0.0;
	}
	// Blue in its hollows, and a little of what is under it shows through a dusting.
	vec3 snow = mix(vec3(0.72, 0.8, 0.92), vec3(0.93, 0.95, 0.97), clamp(relief + drift * 0.5, 0.0, 1.0));
	albedo = mix(albedo, snow / max(gain, 0.01), cover * mix(0.86, 1.0, smoothstep(0.3, 0.9, enviro_snow)));
	// (Snow smooths what it lies on: the surface's small relief goes under it.)
	world_n = normalize(mix(world_n, geo_n, cover * 0.75));
	roughness = mix(roughness, 0.62, cover);
	return cover;
}
