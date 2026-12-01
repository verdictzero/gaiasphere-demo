// THE MAGIC REACTOR'S LIGHTNING GLOBE (SCRIPT_power.gd's "univ_magic"): the
// user, "a spencer's gifts style lightning globe special glass effect shader
// with refraction, where lightning courses from the orb center mesh to the
// glass outer". A plasma ball: a clear glass sphere, what is behind it bent as
// it shows through (the screen behind, read off at a place pushed by the
// glass's slope), and inside it filaments of violet lightning, each from the
// little orb in the middle out to the inside of the glass, crackling (their
// kinks jump about many times a second) and wandering round slowly, brightest
// where they touch the glass.
//
// The lightning is worked out along the eye's own line through the sphere
// (the glass is a sphere of radius 1 about its own origin, as modelled): for
// each filament, a chain of short straight lengths, how near the line through
// the glass comes to each one; near is bright. So it is really inside the
// glass, and turns about it as you walk round, not painted on its face.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// How far what is behind is pushed, at the glass's edge.
uniform float refraction = 0.06;
uniform vec3 glass_tint : source_color = vec3(0.88, 0.86, 1.0);
uniform vec3 bolt_colour : source_color = vec3(0.78, 0.32, 1.0);
uniform vec3 hot_colour : source_color = vec3(1.0, 0.86, 1.0);
uniform vec3 haze_colour : source_color = vec3(0.35, 0.12, 0.6);
// The little orb's radius, in the glass's own measure (its 0.2 to the glass's 1.64).
uniform float core_radius = 0.124;
// How many times a second the filaments' kinks jump.
uniform float crackle = 14.0;
uniform float strength = 1.0;

#define BOLTS 7
#define LINKS 9

varying vec3 obj_pos;
varying vec3 cam_obj;

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453) - 0.5;
}

// The nearest the segments a-b and c-d come to each other.
float seg_seg(vec3 a, vec3 b, vec3 c, vec3 d) {
	vec3 u = b - a;
	vec3 v = d - c;
	vec3 w = a - c;
	float uu = dot(u, u);
	float uv = dot(u, v);
	float vv = dot(v, v);
	float uw = dot(u, w);
	float vw = dot(v, w);
	float den = uu * vv - uv * uv;
	float s = den > 1e-6 ? clamp((uv * vw - vv * uw) / den, 0.0, 1.0) : 0.0;
	float t = clamp((uv * s + vw) / max(vv, 1e-6), 0.0, 1.0);
	s = clamp((uv * t - uw) / max(uu, 1e-6), 0.0, 1.0);
	return length(w + u * s - v * t);
}

// Where filament `i` goes out to, on the glass: wandering slowly round.
vec3 reach_of(int i, float time) {
	float fi = float(i);
	float spin = time * (0.18 + 0.12 * hash1(fi + 3.1)) * (hash1(fi + 7.7) > 0.5 ? 1.0 : -1.0);
	float theta = 6.2831853 * hash1(fi + 1.3) + spin + 0.5 * sin(time * 0.37 + fi * 1.9);
	float y = clamp((hash1(fi + 5.9) * 2.0 - 1.0) * 0.85 + 0.25 * sin(time * 0.29 + fi * 2.3), -0.95, 0.95);
	float r = sqrt(1.0 - y * y);
	return vec3(r * cos(theta), y, r * sin(theta));
}

void vertex() {
	obj_pos = VERTEX;
	cam_obj = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 3.0);

	// WHAT IS BEHIND, BENT: read off the screen at a place pushed by the
	// glass's slope, most at its edge.
	vec2 bend = n.xy * refraction * (0.35 + 0.65 * (1.0 - facing));
	vec3 behind = textureLod(screen_tex, SCREEN_UV - bend, 0.0).rgb * glass_tint;

	// THE EYE'S LINE THROUGH THE GLASS, in its own frame: in where this is, out
	// where the line leaves the sphere again.
	vec3 dir = normalize(obj_pos - cam_obj);
	float b = dot(cam_obj, dir);
	float c = dot(cam_obj, cam_obj) - 1.0;
	float far_t = -b + sqrt(max(b * b - c, 0.0));
	vec3 in_at = obj_pos;
	vec3 out_at = cam_obj + dir * far_t;
	float through = length(out_at - in_at);

	float time = TIME;
	float tick = floor(time * crackle);
	float blend = smoothstep(0.0, 1.0, fract(time * crackle));
	float lit = 0.0;          // the filaments' cores
	float glow = 0.0;         // and the light about them
	for (int i = 0; i < BOLTS; i++) {
		float fi = float(i);
		vec3 to = reach_of(i, time);
		// Two ways square to the filament's line, to kink it along.
		vec3 side = normalize(cross(to, abs(to.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 other = cross(to, side);
		// (Each flickers a little brighter and dimmer on its own.)
		float flick = 0.65 + 0.35 * hash1(fi * 17.0 + tick);
		vec3 last = to * core_radius;
		for (int k = 1; k <= LINKS; k++) {
			float s = float(k) / float(LINKS);
			vec3 along = to * mix(core_radius, 0.985, s);
			if (k < LINKS) {
				vec2 kink = mix(hash2(vec2(fi * 31.0 + float(k), tick)), hash2(vec2(fi * 31.0 + float(k), tick + 1.0)), blend);
				// (Kinked most in the middle of its run, fixed at its two ends.)
				along += (side * kink.x + other * kink.y) * 0.16 * sin(3.14159 * s);
			}
			float d = seg_seg(in_at, out_at, last, along);
			// Thinner toward the glass, where it spreads out over it.
			float thick = mix(0.010, 0.006, s);
			lit += flick * exp(-(d * d) / (thick * thick));
			glow += flick * exp(-d * 18.0) * 0.07;
			last = along;
		}
		// Where it touches the glass: a bright spot on it.
		float spot = length(in_at - to);
		lit += flick * exp(-spot * spot / 0.0016) * 0.8;
	}
	// The little orb's own light, and the violet haze filling the globe.
	float to_core = length(cross(-cam_obj, dir));
	float core_glow = exp(-max(to_core - core_radius, 0.0) * 9.0) * 0.6;
	vec3 light = hot_colour * clamp(lit, 0.0, 3.0) + bolt_colour * (glow + core_glow) + haze_colour * through * 0.12;

	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.03;
	METALLIC = 0.0;
	SPECULAR = 0.8;
	EMISSION = behind * (1.0 - fresnel * 0.6) + light * strength + glass_tint * fresnel * 0.08;
	ALPHA = 1.0;
}
