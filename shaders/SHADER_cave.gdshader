// THE CAVE'S ROCK AND FLOOR (the user: "use the new texture set im giving you to
// texture the cave interiors"): the user's three surfaces, a wall, a ceiling and
// a floor, and a mossy rock by the mouth, in two arrays (tools/build_cave_arrays.py),
// all laid on in WORLD space, from three sides on the rock and from above on the
// floor, so nothing is stretched and nothing has a seam, and blended by:
//
//   WHICH WAY A FACE LOOKS  up: floor. down: ceiling. Else wall. A soft band
//                           between, broken by the surfaces' own relief.
//   WHERE IT IS             (the mesh's vertex colour, SCRIPT_cave.gd)
//                           COLOR.b how far in from the mouth: moss only as far
//                           as daylight goes, and the rock drawn darker deep in.
//                           COLOR.g how low: the low rooms are damp, and darker.
//   BY RELIEF               where two surfaces meet, the one standing prouder
//                           there wins (its brightness stands for its height).
//
// Each of the user's surfaces brings its own ROUGHNESS, in its normal map's blue
// (the normal's z is rebuilt from its x and y).
shader_type spatial;
render_mode cull_back;

uniform sampler2DArray cave_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray cave_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
const float L_WALL = 0.0;
const float L_CEIL = 1.0;
const float L_MOSS = 2.0;
const float L_FLOOR = 3.0;
// Metres a tile of each.
uniform float wall_size = 4.0;
uniform float ceil_size = 4.0;
uniform float moss_size = 3.5;
uniform float floor_size = 3.0;
uniform vec3 wall_tint : source_color = vec3(1.0);
uniform vec3 ceil_tint : source_color = vec3(1.0);
uniform vec3 moss_tint : source_color = vec3(0.3, 0.4, 0.25);
uniform vec3 floor_tint : source_color = vec3(1.0);
uniform float brightness = 1.4;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float triplanar_sharpness : hint_range(1.0, 16.0) = 6.0;
uniform float detail_distance = 90.0;
// How dark the rock deep in is drawn (0: as outside).
uniform float cave_dark : hint_range(0.0, 1.0) = 0.6;
// How sharp one surface gives way to another by relief (smaller: sharper).
uniform float blend_depth : hint_range(0.02, 1.0) = 0.22;
// The user's roughness maps, as far as they are taken at their word (0: none,
// all `rough_floor`).
uniform float rough_from_map : hint_range(0.0, 1.0) = 1.0;
uniform float rough_floor : hint_range(0.0, 1.0) = 0.85;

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

// A normal (and the roughness in its blue, when `rough_in_b`) from the array.
vec3 unpack(vec4 t, bool rough_in_b, out float rough) {
	vec2 xy = t.xy * 2.0 - 1.0;
	if (rough_in_b) {
		rough = t.z;
		return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
	}
	rough = rough_floor;
	return t.xyz * 2.0 - 1.0;
}

// A surface laid on from three sides: its colour, its relief turned to the world,
// and its roughness.
void three_sides(float layer, bool rough_in_b, vec3 at, vec3 ddx, vec3 ddy, vec3 bw, vec3 n, float detail,
		out vec3 colour, out vec3 nrm, out float rough) {
	colour = vec3(0.0);
	rough = 0.0;
	vec3 tx = vec3(0.0, 0.0, 1.0);
	vec3 ty = vec3(0.0, 0.0, 1.0);
	vec3 tz = vec3(0.0, 0.0, 1.0);
	float r;
	if (bw.x > 0.0) {
		colour += textureGrad(cave_albedo, vec3(at.zy, layer), ddx.zy, ddy.zy).rgb * bw.x;
		tx = unpack(textureGrad(cave_normal, vec3(at.zy, layer), ddx.zy, ddy.zy), rough_in_b, r);
		rough += r * bw.x;
	}
	if (bw.y > 0.0) {
		colour += textureGrad(cave_albedo, vec3(at.xz, layer), ddx.xz, ddy.xz).rgb * bw.y;
		ty = unpack(textureGrad(cave_normal, vec3(at.xz, layer), ddx.xz, ddy.xz), rough_in_b, r);
		rough += r * bw.y;
	}
	if (bw.z > 0.0) {
		colour += textureGrad(cave_albedo, vec3(at.xy, layer), ddx.xy, ddy.xy).rgb * bw.z;
		tz = unpack(textureGrad(cave_normal, vec3(at.xy, layer), ddx.xy, ddy.xy), rough_in_b, r);
		rough += r * bw.z;
	}
	vec3 nx = vec3(tx.xy * detail + n.zy, abs(tx.z) * n.x);
	vec3 ny = vec3(ty.xy * detail + n.xz, abs(ty.z) * n.y);
	vec3 nz = vec3(tz.xy * detail + n.xy, abs(tz.z) * n.z);
	nrm = normalize(nx.zyx * bw.x + ny.xzy * bw.y + nz.xyz * bw.z);
	rough = mix(rough_floor, rough, rough_from_map);
}

// A surface laid on from above (a floor).
void from_above(float layer, vec2 at, vec2 ddx, vec2 ddy, vec3 n, float detail, out vec3 colour, out vec3 nrm, out float rough) {
	colour = textureGrad(cave_albedo, vec3(at, layer), ddx, ddy).rgb;
	vec3 t = unpack(textureGrad(cave_normal, vec3(at, layer), ddx, ddy), true, rough);
	nrm = normalize(n + vec3(t.x, 0.0, t.y) * detail);
	rough = mix(rough_floor, rough, rough_from_map);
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
	float ceil_w = smoothstep(0.25, 0.6, -n.y + (n1 - 0.5) * 0.2);

	// THE ROCK: the wall's, giving way overhead to the ceiling's, mossed by the mouth.
	vec3 albedo = vec3(0.0);
	vec3 world_n = n;
	float roughness = rough_floor;
	if (floor_w < 0.995) {
		if (ceil_w < 0.995) {
			three_sides(L_WALL, true, w_pos / wall_size, pdx / wall_size, pdy / wall_size, bw, n, detail, albedo, world_n, roughness);
			albedo *= wall_tint;
		}
		if (ceil_w > 0.005) {
			vec3 a; vec3 nn; float r;
			three_sides(L_CEIL, true, w_pos / ceil_size, pdx / ceil_size, pdy / ceil_size, bw, n, detail, a, nn, r);
			a *= ceil_tint;
			float k = (ceil_w >= 0.995) ? 1.0 : by_relief(albedo, a, ceil_w);
			albedo = mix(albedo, a, k);
			world_n = normalize(mix(world_n, nn, k));
			roughness = mix(roughness, r, k);
		}
		float moss = (1.0 - far_in) * (1.0 - far_in) * smoothstep(0.32, 0.6, n2 + n.y * 0.25) * 0.9;
		if (moss > 0.01) {
			vec3 a; vec3 nn; float r;
			three_sides(L_MOSS, false, w_pos / moss_size, pdx / moss_size, pdy / moss_size, bw, n, detail, a, nn, r);
			a *= moss_tint;
			float k = by_relief(albedo, a, moss);
			albedo = mix(albedo, a, k);
			world_n = normalize(mix(world_n, nn, k));
			roughness = mix(roughness, 0.92, k);
		}
	}

	// THE FLOOR: the floor's own, darker and damper in the low rooms.
	if (floor_w > 0.005) {
		vec2 p = w_pos.xz;
		vec3 fa; vec3 fn; float f_rough;
		from_above(L_FLOOR, p / floor_size, pdx.xz / floor_size, pdy.xz / floor_size, n, detail, fa, fn, f_rough);
		fa *= floor_tint;
		// DAMP, the low rooms: darker, and a little less dull. (Not a shine: the
		// user, "drop the glossiness and or reflectivity of the cave textures down
		// so it doesn't always look wet".)
		fa *= mix(1.0, 0.72, low);
		f_rough = mix(f_rough, min(f_rough, 0.66), low * wetness);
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
