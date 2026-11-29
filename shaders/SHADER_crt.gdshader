shader_type canvas_item;

// THE CRT: the whole picture as a tube television shows it, under the HUD
// (SCRIPT_crt_menu.gd draws this over the world on a layer below every other;
// F8 is its panel, each uniform here a slider on it). Off, the pass is not
// drawn at all.
//
// THE TUBE:
//   the glass      the picture itself bowed a little (`curve`): the middle of each
//                  edge pushed out to the screen's edge and the corners left
//                  where they are, so none of the screen is lost to a border;
//   the scanlines  a dark line between rows of the picture;
//   the mask       RGB sub-pixels: red, green and blue stripes down the panel;
//   the falloff    a touch darker toward the corners.
// THE SIGNAL, as a console sends it down the aerial lead on channel 3:
//   chroma bleed   colour smears sideways while the edges stay where they are;
//   dot crawl      a faint moving rainbow along vertical edges;
//   the ghost      a faint echo of the picture a little to the right;
//   the snow       a little noise, new every frame;
//   the hum        a slow, faint bar of brightness rolling up the picture;
//   the jitter     each line a fraction of a pixel off, never the same twice.
// And the phosphor and the bloom (bright things spill light), and the lens of
// the glass (red and blue pulled apart, more toward the sides).

uniform float curve = 0.048;
uniform float scan = 0.2;
uniform float scan_size = 3.0;
uniform float mask = 0.0;
uniform float mask_size = 1.0;
uniform float vignette = 0.18;
uniform float gain = 1.2;
uniform float bleed = 0.8;
uniform float bleed_width = 1.0;
uniform float crawl = 0.1;
uniform float crawl_speed = 9.0;
uniform float ghost = 0.1;
uniform float ghost_offset = 6.0;
uniform float noise = 0.0705;
uniform float hum = 0.02;
uniform float hum_speed = 1.3;
uniform float jitter = 0.0;
uniform float phosphor = 0.0;
uniform float glow_threshold = 0.7;
uniform float aberration = 1.0;
uniform float bloom = 0.2;
uniform float saturation = 1.0;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_lin : hint_screen_texture, repeat_disable, filter_linear;

float crt_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// The tube's face: where on the picture the glass at `frag` (panel pixels) shows.
vec2 crt_warp(vec2 frag, vec2 res) {
	vec2 uv = frag / res * 2.0 - 1.0;
	vec2 w = uv * (1.0 + curve * (uv.yx * uv.yx - 1.0));
	return (w * 0.5 + 0.5) * res;
}

// The aerial lead: `rgb` (the picture at `frag`) with the signal's faults laid
// on it. The taps are the plain screen either side, read linearly.
vec3 crt_signal(vec3 rgb, vec2 frag, vec2 res) {
	const vec3 W = vec3(0.299, 0.587, 0.114);
	float u = max(res.y / 1080.0, 1.0);
	vec2 px = 1.0 / res;
	vec2 uv = frag * px * 2.0 - 1.0;
	float w = u * bleed_width;
	vec3 l1 = textureLod(screen_lin, (frag + vec2(-2.0 * w, 0.0)) * px, 0.0).rgb;
	vec3 r1 = textureLod(screen_lin, (frag + vec2(2.0 * w, 0.0)) * px, 0.0).rgb;
	vec3 l2 = textureLod(screen_lin, (frag + vec2(-5.5 * w, 0.0)) * px, 0.0).rgb;
	vec3 r2 = textureLod(screen_lin, (frag + vec2(5.0 * w, 0.0)) * px, 0.0).rgb;
	vec3 blur = (l1 + r1 + l2 + r2) * 0.25;
	// Chroma bleed: the brightness is the picture's, the colour partly its neighbours'.
	float y = dot(rgb, W);
	vec3 chroma = mix(rgb - y, blur - dot(blur, W), bleed);
	// Dot crawl: the carrier on a sharp edge, its phase turning with the line and the frame.
	float edge = abs(dot(r1, W) - dot(l1, W));
	float ph = frag.x / u * 2.0944 + floor(frag.y / u) * 3.14159 + TIME * crawl_speed;
	chroma += vec3(cos(ph), cos(ph + 2.0944), cos(ph + 4.1888)) * edge * crawl;
	vec3 o = vec3(y) + chroma;
	// The glass's lens: red read from the outer side, blue from the inner.
	float side = clamp(uv.x, -1.0, 1.0);
	float k = aberration * abs(side);
	o.r = mix(o.r, side > 0.0 ? r1.r : l1.r, k);
	o.b = mix(o.b, side > 0.0 ? l1.b : r1.b, k);
	// The ghost: what is `ghost_offset` pixels to the left, faintly, again.
	if (ghost > 0.0005) {
		vec3 echo = textureLod(screen_lin, (frag + vec2(-ghost_offset * u, 0.0)) * px, 0.0).rgb;
		o = mix(o, echo, ghost);
	}
	// The phosphor: bright neighbours spill sideways.
	o += max(blur - glow_threshold, vec3(0.0)) * phosphor;
	// The bloom: and round about, from above and below as well.
	if (bloom > 0.0005) {
		vec3 up = textureLod(screen_lin, (frag + vec2(0.0, -4.0 * w)) * px, 0.0).rgb;
		vec3 dn = textureLod(screen_lin, (frag + vec2(0.0, 4.0 * w)) * px, 0.0).rgb;
		vec3 round_about = (l2 + r2 + up + dn) * 0.25;
		o += max(round_about - glow_threshold, vec3(0.0)) * bloom;
	}
	// The colour knob of the set.
	o = mix(vec3(dot(o, W)), o, saturation);
	// The snow, and the hum bar.
	o += (crt_hash(frag + fract(TIME) * vec2(91.7, 37.3)) - 0.5) * noise;
	o *= 1.0 + hum * sin(uv.y * 2.6 + TIME * hum_speed);
	return o;
}

// The tube's lines, mask and falloff over `rgb`, the picture at `frag` (bowed).
vec3 crt_face(vec3 rgb, vec2 frag, vec2 res, float row) {
	float period = row * ceil(max(scan_size, 1.0) / max(row, 1.0));
	float y = fract(frag.y / period);
	float beam = 0.5 - 0.5 * cos(y * 6.2831853);
	rgb *= mix(1.0 - scan, 1.0, beam);
	float sub = max(floor(res.y / 1080.0 * mask_size + 0.5), 1.0);
	float k = mod(floor(frag.x / sub), 3.0);
	vec3 stripes = vec3(k == 0.0 ? 1.0 : 0.0, k == 1.0 ? 1.0 : 0.0, k == 2.0 ? 1.0 : 0.0);
	rgb *= mix(vec3(1.0 - mask), vec3(1.0 + mask * 0.5), stripes);
	vec2 uv = frag / res * 2.0 - 1.0;
	float fall = 1.0 - vignette * pow(dot(uv, uv) * 0.5, 1.6);
	return clamp(rgb * gain * fall, vec3(0.0), vec3(1.0));
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 frag = crt_warp(FRAGCOORD.xy, res);
	// The jitter: each line a fraction of a pixel off, new every frame.
	float u = max(res.y / 1080.0, 1.0);
	frag.x += (crt_hash(vec2(floor(frag.y / (2.0 * u)), floor(TIME * 30.0))) - 0.5) * jitter * u;
	vec3 rgb = texture(screen_tex, frag * SCREEN_PIXEL_SIZE).rgb;
	float row = max(round(res.y / 1080.0), 1.0);
	COLOR = vec4(crt_face(crt_signal(rgb, frag, res), frag, res, row), 1.0);
}
