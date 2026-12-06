// THE CAVE'S ROCK AND FLOOR (the user: "what textures will we use from polyhaven
// for cave floor wall ceiling? all triplanar and blended ideally"; of the six
// proposed, "ship it"). Six surfaces in two arrays (tools/build_cave_arrays.py),
// all laid on in WORLD space, from three sides on the rock and from above on
// the floor, so nothing is stretched and nothing has a seam, and blended by:
//
//   WHICH WAY A FACE LOOKS  up: floor. down: ceiling. Else wall. A soft band
//                           between, broken by the surfaces' own relief.
//   LARGE SOFT NOISE        patches of lichened rock in the walls, of stones in
//                           the mud, of gravel.
//   WHERE IT IS             (the mesh's vertex colour, SCRIPT_cave.gd)
//                           COLOR.b how far in from the mouth: moss only as far
//                           as daylight goes, and the rock drawn darker deep in.
//                           COLOR.g how low: the low rooms are gravel, and wet.
//   BY RELIEF               where two surfaces meet, the one standing prouder
//                           there wins (its brightness stands for its height):
//                           stones through the mud, not a fade.
shader_type spatial;
render_mode cull_back;

uniform sampler2DArray cave_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray cave_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
const float L_ROCK = 0.0;
const float L_LICHEN = 1.0;
const float L_MOSS = 2.0;
const float L_MUD = 3.0;
const float L_STONES = 4.0;
const float L_GRAVEL = 5.0;
// Metres a tile of each.
uniform float rock_size = 5.0;
uniform float lichen_size = 4.0;
uniform float moss_size = 3.5;
uniform float mud_size = 2.6;
uniform float stones_size = 3.0;
uniform float gravel_size = 2.2;
uniform vec3 rock_tint : source_color = vec3(0.85, 0.88, 0.86);
uniform vec3 lichen_tint : source_color = vec3(0.8, 0.82, 0.8);
uniform vec3 moss_tint : source_color = vec3(0.3, 0.4, 0.25);
uniform vec3 mud_tint : source_color = vec3(0.5, 0.45, 0.38);
uniform vec3 stones_tint : source_color = vec3(0.6, 0.57, 0.52);
uniform vec3 gravel_tint : source_color = vec3(0.58, 0.58, 0.56);
uniform float brightness = 1.7;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float triplanar_sharpness : hint_range(1.0, 16.0) = 6.0;
uniform float detail_distance = 90.0;
// How dark the rock deep in is drawn (0: as outside).
uniform float cave_dark : hint_range(0.0, 1.0) = 0.6;
// How sharp one surface gives way to another by relief (smaller: sharper).
uniform float blend_depth : hint_range(0.02, 1.0) = 0.22;
// How much lichened rock in the walls, stones in the mud.
uniform float lichen_amount : hint_range(0.0, 1.0) = 0.5;
uniform float stones_amount : hint_range(0.0, 1.0) = 0.45;

// A ROCK STOOD IN THE CAVE (a cliff model, SCRIPT_cave.gd's `_furnish`), not the
// cave's own wall: where it is comes with it (INSTANCE_CUSTOM: r how far in,
// g how low) and not in its vertices' colour, and it is rock on every side (its
// top is not a floor of mud).
uniform bool placed = false;
// HOW MUCH LIGHT IT THROWS BACK AT ALL (dry rock: little), and how much of a
// sheen the low rooms' floors have (0: none).
uniform float shine : hint_range(0.0, 1.0) = 0.16;
uniform float wetness : hint_range(0.0, 1.0) = 0.5;

varying vec3 w_pos;
varying vec3 w_nrm;
varying vec2 where_is;

void vertex() {
	where_is = placed ? INSTANCE_CUSTOM.rg : vec2(COLOR.b, COLOR.g);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// A surface laid on from three sides: its colour, and its relief turned to the world.
void three_sides(float layer, vec3 at, vec3 ddx, vec3 ddy, vec3 bw, vec3 n, float detail, out vec3 colour, out vec3 nrm) {
	colour = vec3(0.0);
	vec3 tx = vec3(0.0, 0.0, 1.0);
	vec3 ty = vec3(0.0, 0.0, 1.0);
	vec3 tz = vec3(0.0, 0.0, 1.0);
	if (bw.x > 0.0) {
		colour += textureGrad(cave_albedo, vec3(at.zy, layer), ddx.zy, ddy.zy).rgb * bw.x;
		tx = textureGrad(cave_normal, vec3(at.zy, layer), ddx.zy, ddy.zy).xyz * 2.0 - 1.0;
	}
	if (bw.y > 0.0) {
		colour += textureGrad(cave_albedo, vec3(at.xz, layer), ddx.xz, ddy.xz).rgb * bw.y;
		ty = textureGrad(cave_normal, vec3(at.xz, layer), ddx.xz, ddy.xz).xyz * 2.0 - 1.0;
	}
	if (bw.z > 0.0) {
		colour += textureGrad(cave_albedo, vec3(at.xy, layer), ddx.xy, ddy.xy).rgb * bw.z;
		tz = textureGrad(cave_normal, vec3(at.xy, layer), ddx.xy, ddy.xy).xyz * 2.0 - 1.0;
	}
	vec3 nx = vec3(tx.xy * detail + n.zy, abs(tx.z) * n.x);
	vec3 ny = vec3(ty.xy * detail + n.xz, abs(ty.z) * n.y);
	vec3 nz = vec3(tz.xy * detail + n.xy, abs(tz.z) * n.z);
	nrm = normalize(nx.zyx * bw.x + ny.xzy * bw.y + nz.xyz * bw.z);
}

// A surface laid on from above (a floor).
void from_above(float layer, vec2 at, vec2 ddx, vec2 ddy, vec3 n, float detail, out vec3 colour, out vec3 nrm) {
	colour = textureGrad(cave_albedo, vec3(at, layer), ddx, ddy).rgb;
	vec3 t = textureGrad(cave_normal, vec3(at, layer), ddx, ddy).xyz * 2.0 - 1.0;
	nrm = normalize(n + vec3(t.x, 0.0, t.y) * detail);
}

float height_of(vec3 colour) {
	return dot(colour, vec3(0.9, 1.2, 0.9));
}

// How much of `b` over `a` where `b`'s share is `t`: the prouder of the two wins.
float by_relief(vec3 a, vec3 b, float t) {
	float ha = height_of(a) + (1.0 - t);
	float hb = height_of(b) + t;
	float top = max(ha, hb) - blend_depth;
	float wa = max(ha - top, 0.0);
	float wb = max(hb - top, 0.0);
	return (t <= 0.0) ? 0.0 : ((t >= 1.0) ? 1.0 : wb / (wa + wb));
}

void fragment() {
	vec3 n = normalize(w_nrm);
	float dist = length(VERTEX);
	float detail = (1.0 - smoothstep(detail_distance * 0.5, detail_distance, dist)) * normal_strength;
	vec3 pdx = dFdx(w_pos);
	vec3 pdy = dFdy(w_pos);
	// Large soft noise, of the place (not of one side of it).
	float n1 = (texture(macro_noise, w_pos.xz / 37.0 + w_pos.y / 23.0).r + texture(macro_noise, w_pos.zy / 29.0 + 0.37).r) * 0.5;
	float n2 = (texture(macro_noise, w_pos.xz / 11.0 + 0.61).r + texture(macro_noise, w_pos.xy / 13.0 + 0.13).r) * 0.5;
	float far_in = where_is.x;
	float low = where_is.y;

	vec3 bw = pow(abs(n), vec3(triplanar_sharpness));
	bw /= bw.x + bw.y + bw.z;
	// (A side that hardly shows is not sampled.)
	bw *= step(vec3(0.08), bw);
	bw /= bw.x + bw.y + bw.z;

	float floor_w = placed ? 0.0 : smoothstep(0.5, 0.82, n.y);
	float ceil_w = smoothstep(0.3, 0.7, -n.y);

	// THE ROCK: the cliffs' own, lichened on the ceilings and in patches of the
	// walls, mossed by the mouth.
	vec3 albedo = vec3(0.0);
	vec3 world_n = n;
	float roughness = 0.97;
	if (floor_w < 0.995) {
		three_sides(L_ROCK, w_pos / rock_size, pdx / rock_size, pdy / rock_size, bw, n, detail, albedo, world_n);
		albedo *= rock_tint;
		float lichen = clamp(ceil_w * 0.85 + smoothstep(0.62 - lichen_amount * 0.3, 0.74 - lichen_amount * 0.3, n1), 0.0, 1.0);
		if (lichen > 0.01) {
			vec3 a; vec3 nn;
			three_sides(L_LICHEN, w_pos / lichen_size, pdx / lichen_size, pdy / lichen_size, bw, n, detail, a, nn);
			a *= lichen_tint;
			float k = by_relief(albedo, a, lichen);
			albedo = mix(albedo, a, k);
			world_n = normalize(mix(world_n, nn, k));
		}
		float moss = (1.0 - far_in) * (1.0 - far_in) * smoothstep(0.32, 0.6, n2 + n.y * 0.25) * 0.9;
		if (moss > 0.01) {
			vec3 a; vec3 nn;
			three_sides(L_MOSS, w_pos / moss_size, pdx / moss_size, pdy / moss_size, bw, n, detail, a, nn);
			a *= moss_tint;
			float k = by_relief(albedo, a, moss);
			albedo = mix(albedo, a, k);
			world_n = normalize(mix(world_n, nn, k));
			roughness = mix(roughness, 0.92, k);
		}
	}

	// THE FLOOR: mud, with stones where it turns up into the wall and in
	// patches, and gravel in the low rooms.
	if (floor_w > 0.005) {
		vec2 p = w_pos.xz;
		vec3 fa; vec3 fn;
		from_above(L_MUD, p / mud_size, pdx.xz / mud_size, pdy.xz / mud_size, n, detail, fa, fn);
		fa *= mud_tint;
		float f_rough = 0.92;
		float stones = clamp((1.0 - smoothstep(0.82, 0.97, n.y)) * 0.9 + smoothstep(0.66 - stones_amount * 0.3, 0.8 - stones_amount * 0.3, n2), 0.0, 1.0);
		if (stones > 0.01) {
			vec3 a; vec3 nn;
			from_above(L_STONES, p / stones_size, pdx.xz / stones_size, pdy.xz / stones_size, n, detail, a, nn);
			a *= stones_tint;
			float k = by_relief(fa, a, stones);
			fa = mix(fa, a, k);
			fn = normalize(mix(fn, nn, k));
			f_rough = mix(f_rough, 0.85, k);
		}
		float gravel = clamp(low * 1.2 + smoothstep(0.6, 0.72, n1) * 0.6, 0.0, 1.0);
		if (gravel > 0.01) {
			vec3 a; vec3 nn;
			from_above(L_GRAVEL, p / gravel_size, pdx.xz / gravel_size, pdy.xz / gravel_size, n, detail, a, nn);
			a *= gravel_tint;
			float k = by_relief(fa, a, gravel);
			fa = mix(fa, a, k);
			fn = normalize(mix(fn, nn, k));
			f_rough = mix(f_rough, 0.8, k);
		}
		// DAMP, the low rooms: darker, and a little less dull. (Not a shine: the
		// user, "drop the glossiness and or reflectivity of the cave textures down
		// so it doesn't always look wet".)
		fa *= mix(1.0, 0.72, low);
		f_rough = mix(f_rough, 0.66, low * wetness);
		// (The floor takes the rock's hollows first where they meet.)
		float k = (floor_w >= 0.995) ? 1.0 : by_relief(albedo, fa, floor_w);
		albedo = mix(albedo, fa, k);
		world_n = normalize(mix(world_n, fn, k));
		roughness = mix(roughness, f_rough, k);
	}

	// Patches of light and dark over all of it, and the dark deep in.
	albedo *= 0.72 + n1 * 0.4 + n2 * 0.16;
	ALBEDO = albedo * brightness * (1.0 - cave_dark * far_in);
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = shine;
	NORMAL = normalize(mat3(VIEW_MATRIX) * world_n);
}
