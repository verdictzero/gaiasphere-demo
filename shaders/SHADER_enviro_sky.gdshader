// THE SKY: atmosphere gradient, sun, moon with a phase, stars, and a raymarched
// volumetric cloud layer lit by whichever of the sun and moon is up. Everything it
// needs is written each frame by scripts/world/SCRIPT_enviro.gd.
//
// The clouds are marched in the half-resolution pass and composited in the full
// one; the radiance cubemap (ambient light, reflections) gets a cheap stand-in.
shader_type sky;
render_mode use_half_res_pass;

uniform vec3 zenith_color : source_color = vec3(0.1, 0.25, 0.6);
uniform vec3 horizon_color : source_color = vec3(0.5, 0.65, 0.8);
uniform vec3 ground_color : source_color = vec3(0.2, 0.22, 0.25);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0);
uniform float sun_energy = 1.0;
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.6, 0.3);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 moon_color : source_color = vec3(0.6, 0.7, 1.0);
uniform float moon_energy = 0.0;
uniform float moon_phase = 0.5;          // 0 new, 0.5 full, 1 new
uniform float stars = 0.0;

uniform sampler3D cloud_shape : repeat_enable, filter_linear;
uniform sampler2D cloud_weather : repeat_enable, filter_linear;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.45;
// WEATHER COMES IN AS A FRONT. The sky is not all one weather: there is a line
// across it, moving with the wind. Behind the line the cloud is what the weather
// now is (`cloud_coverage`); ahead of it, what the weather was
// (`cloud_coverage_was`). `front_at` is how far the line has come along
// `front_dir` (metres, from far upwind of the island, across it, to far down);
// `front_wide` is how gradual the line is. So new cloud is first seen low on the
// upwind horizon and comes over; it does not thicken out of clear air overhead.
uniform float cloud_coverage_was : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_coverage_here : hint_range(0.0, 1.0) = 0.45;      // the cloud overhead now
uniform vec2 front_dir = vec2(1.0, 0.0);
uniform float front_at = 1e6;
uniform float front_wide = 9000.0;
uniform float cloud_density = 0.035;
uniform float cloud_base = 850.0;
uniform float cloud_top = 3000.0;
uniform vec3 cloud_wind = vec3(0.0);      // metres the field has drifted
uniform vec3 cloud_light_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 cloud_light_color : source_color = vec3(1.0);
uniform vec3 cloud_ambient : source_color = vec3(0.4, 0.45, 0.55);
uniform int cloud_steps = 80;
uniform int cloud_light_steps = 3;
uniform float flash = 0.0;
// THE FOG WALL'S COLOUR, laid over the sky's low band (and all of it under the
// horizon) by `veil`, 0 none to 1: the ground fades into the fog at the limit of
// sight (SCRIPT_enviro.gd) and is not drawn beyond it, so the sky behind it has
// to be the fog's colour too, or the land's far edge is a line.
uniform vec3 veil_color : source_color = vec3(0.4, 0.45, 0.5);
uniform float veil = 0.0;
// How much the cloud opens toward the sun (0 none): set when the sun is low.
uniform float sun_gap = 0.0;                // lightning

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float cloud_at(vec3 p, bool cheap) {
	float h = (p.y - cloud_base) / (cloud_top - cloud_base);
	if (h <= 0.0 || h >= 1.0) {
		return 0.0;
	}
	vec3 q = p + cloud_wind;
	float weather = texture(cloud_weather, q.xz / 14000.0).r * 0.65
			+ texture(cloud_weather, q.xz / 4300.0 + 0.37).r * 0.35;
	float shape = texture(cloud_shape, q / 3100.0).r;
	float billow = texture(cloud_shape, q / 1250.0 + 0.19).r;
	// Flat bases, rounded tops; and a cloud is as tall as it is dense, so the
	// big ones tower and the small ones stay low.
	// (The top is not a level lid: each cloud's height is its own, heaped where
	// the billows are, so from the side they are heaps and not a stack of slabs.)
	float tall = mix(0.38, 1.0, smoothstep(0.35, 0.8, weather)) * (0.62 + 0.62 * billow);
	float profile = smoothstep(0.0, 0.05 + 0.07 * shape, h) * smoothstep(tall, tall * 0.25, h);
	float cover = mix(cloud_coverage, cloud_coverage_was, smoothstep(-front_wide, front_wide, dot(p.xz, front_dir) - front_at));
	// The deck breaks toward the low sun, far out, so it shines in under the cloud.
	float toward = dot(normalize(p.xz), normalize(sun_dir.xz + vec2(1e-4)));
	float gap = smoothstep(0.55, 0.97, toward) * smoothstep(2500.0, 9000.0, length(p.xz)) * sun_gap;
	// (Less of it the higher up: a cloud narrows to its top.)
	float d = (weather * 0.52 + shape * 0.3 + billow * 0.18) - (1.0 - (cover - gap * 0.5) * 1.08) - h * 0.1;
	// A short ramp at the edge into a dense body: solid cloud with a clear outline,
	// not a haze that thickens.
	d = clamp(d * 3.2, 0.0, 1.0);
	d = d * profile;
	if (!cheap && d > 0.0) {
		float detail = texture(cloud_shape, q / 620.0 + cloud_wind / 2600.0).r;
		// Eaten away at the edges, more toward the base, left solid in the middle.
		float fray = texture(cloud_shape, q / 240.0 - cloud_wind / 900.0).r;
		d = clamp(d - (detail * 0.2 + fray * 0.05) * (1.0 - d) * (1.15 - 0.5 * h), 0.0, 1.0);
	}
	return d * cloud_density;
}

vec3 atmosphere(vec3 dir) {
	float up = max(dir.y, 0.0);
	vec3 col = mix(horizon_color, zenith_color, pow(up, 0.42));
	col = mix(col, ground_color, smoothstep(0.0, -0.18, dir.y));
	float sd = max(dot(dir, sun_dir), 0.0);
	// Haze round the sun: wide and warm near the horizon.
	float low = 1.0 - smoothstep(0.0, 0.45, abs(dir.y));
	col += sun_glow_color * sun_energy * (pow(sd, 6.0) * 0.22 * low + pow(sd, 64.0) * 0.35);
	return col;
}

vec3 bodies(vec3 dir) {
	vec3 col = vec3(0.0);
	float sd = dot(dir, sun_dir);
	col += sun_color * sun_energy * 60.0 * smoothstep(0.99982, 0.99993, sd);
	// The glare round the disc: a tight hot ring and a wider soft one, bright
	// enough for the glow pass to bloom.
	float off = max(sd, 0.0);
	col += sun_color * sun_energy * (pow(off, 4000.0) * 9.0 + pow(off, 600.0) * 1.6 + pow(off, 90.0) * 0.25);
	float md = dot(dir, moon_dir);
	if (md > 0.9993 && moon_energy > 0.0) {
		// The disc as a little lit sphere: the phase moves its terminator.
		vec3 right = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
		vec3 upv = cross(right, moon_dir);
		vec2 disc = vec2(dot(dir, right), dot(dir, upv)) / 0.0374;
		float r2 = dot(disc, disc);
		if (r2 < 1.0) {
			vec3 n = vec3(disc, sqrt(1.0 - r2));
			float a = moon_phase * 6.28318;
			float lit = smoothstep(-0.05, 0.15, dot(n, vec3(sin(a), 0.0, -cos(a))));
			float maria = 0.75 + 0.25 * hash13(floor(n * 9.0));
			col += moon_color * (0.02 + lit) * maria * 3.5 * moon_energy * smoothstep(1.0, 0.9, r2);
		}
	}
	if (stars > 0.01 && dir.y > 0.02) {
		vec3 cell = floor(dir * 260.0);
		float h = hash13(cell);
		if (h > 0.9965) {
			vec3 centre = (cell + 0.5) / 260.0;
			float glint = smoothstep(0.0012, 0.0, length(dir - normalize(centre)) - 0.0004);
			float twinkle = 0.7 + 0.3 * sin(TIME * (2.0 + h * 40.0) + h * 100.0);
			col += vec3(0.8, 0.9, 1.0) * glint * twinkle * stars * (h - 0.9965) * 900.0;
		}
	}
	return col;
}

// What the half-resolution pass can carry of the cloud. On the Mobile renderer
// that buffer is 10 bits a colour channel and TWO bits of alpha, so a cover
// written to alpha comes back as four flat levels: the cloud's soft edge drawn
// as a hard-edged band round a solid middle. So nothing goes in alpha. The
// cloud is three numbers, each in a colour channel: how much sunlight it sends,
// how much sky light, and how much of the sky it covers. The full pass puts the
// colours back on. (Square-rooted on the way in, for the dark end at night.)
const float SUN_MOST = 4.0;
const float AMB_MOST = 1.5;

vec3 clouds(vec3 origin, vec3 dir, float jitter) {
	if (dir.y < 0.015 || max(cloud_coverage, cloud_coverage_was) < 0.01) {
		return vec3(0.0);
	}
	float t0 = max((cloud_base - origin.y) / dir.y, 0.0);
	float t1 = min((cloud_top - origin.y) / dir.y, 30000.0);
	if (t1 <= t0) {
		return vec3(0.0);
	}
	float n = float(cloud_steps);
	// THE STEPS ARE SHORT NEAR AND LONG FAR (each a share of the way that grows
	// with distance), and every ray starts somewhere different within its first
	// step. Even steps down a long low ray are hundreds of metres each, and every
	// ray taking them at the same depths is what drew the cloud as level bands,
	// one to a step, seen from the side.
	float span = t1 - t0;
	float t = t0;
	float dt = 0.0;
	float trans = 1.0;
	float sunlit = 0.0;
	float skylit = 0.0;
	float cosang = dot(dir, cloud_light_dir);
	// Two lobes: a bright forward one (the silver lining) and a soft back one.
	float g1 = 0.72;
	float g2 = -0.25;
	float phase = mix((1.0 - g2 * g2) / pow(1.0 + g2 * g2 - 2.0 * g2 * cosang, 1.5),
			(1.0 - g1 * g1) / pow(1.0 + g1 * g1 - 2.0 * g1 * cosang, 1.5), 0.55) * 0.25;
	float lstep = (cloud_top - cloud_base) * 0.5 / float(cloud_light_steps);
	for (int i = 0; i < cloud_steps; i++) {
		float f0 = float(i) / n;
		float f1 = (float(i) + 1.0) / n;
		float a0 = t0 + span * f0 * sqrt(f0);
		float a1 = t0 + span * f1 * sqrt(f1);
		dt = a1 - a0;
		t = a0 + dt * jitter;
		vec3 p = origin + dir * t;
		float d = cloud_at(p, false);
		if (d > 0.0) {
			float shade = 0.0;
			for (int j = 1; j <= cloud_light_steps; j++) {
				shade += cloud_at(p + cloud_light_dir * lstep * float(j), true);
			}
			// Light gets deeper into cloud than one bounce allows: a second, slower falloff
			// stands in for the many scatterings that keep the lit side from going grey.
			float od = shade * lstep * 0.45;
			float sun_t = exp(-od) * 0.72 + exp(-od * 0.22) * 0.28;
			float powder = 1.0 - exp(-d * dt * 2.0);
			float h = (p.y - cloud_base) / (cloud_top - cloud_base);
			float a = 1.0 - exp(-d * dt);
			sunlit += sun_t * min(phase, 1.4) * (0.6 + 1.2 * powder) * 1.5 * a * trans;
			skylit += (0.28 + 0.95 * h * h) * a * trans;
			trans *= 1.0 - a;
			if (trans < 0.03) {
				break;
			}
		}
	}
	// Far cloud sinks into the haze.
	float far = exp(-t0 * 0.00006);
	float fade = far * smoothstep(0.015, 0.09, dir.y);
	return vec3(sqrt(clamp(sunlit * fade / SUN_MOST, 0.0, 1.0)), sqrt(clamp(skylit * fade / AMB_MOST, 0.0, 1.0)),
			(1.0 - trans) * fade);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	if (AT_HALF_RES_PASS) {
		// White noise, not a pattern: the half-resolution pass is filtered on the way
		// up, which turns a regular dither into stripes.
		vec3 j3 = fract(vec3(SCREEN_UV.xyx) * vec3(443.897, 441.423, 437.195));
		j3 += dot(j3, j3.yzx + 19.19);
		float jitter = fract((j3.x + j3.y) * j3.z);
		COLOR = clouds(POSITION, dir, jitter);
		ALPHA = 1.0;
	} else if (AT_CUBEMAP_PASS) {
		// What lights the world: the sky, greyed by however much cloud covers it.
		vec3 col = atmosphere(dir);
		float cover = smoothstep(0.25, 0.9, cloud_coverage_here) * smoothstep(0.0, 0.3, dir.y);
		col = mix(col, cloud_ambient * 1.3, cover * 0.8);
		COLOR = col;
	} else {
		vec3 col = atmosphere(dir) + bodies(dir);
		vec3 c = clamp(HALF_RES_COLOR.rgb, 0.0, 1.0);
		float cover = c.b;
		vec3 lit = cloud_light_color * c.r * c.r * SUN_MOST
				+ cloud_ambient * c.g * c.g * AMB_MOST
				+ vec3(0.7, 0.75, 1.0) * flash * 2.5 * cover;
		col = col * (1.0 - cover) + lit;
		col = mix(col, veil_color, veil * (1.0 - smoothstep(0.01, 0.36, dir.y)));
		COLOR = col;
	}
}
