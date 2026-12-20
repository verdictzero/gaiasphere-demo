// AN OBELISK'S STONE, WITH MOSS LAID ON IT FROM ABOVE (SCRIPT_obelisks.gd). The
// stone is the model's own (its colour, its carving in the normal map, its
// roughness and hollows). The moss is the wood floor's own moss (the ground's
// texture array, layer 2), PROJECTED STRAIGHT DOWN: it lies on whatever of the
// stone faces the sky, in the world, however the stone has come to lean or lie,
// thickest on the flat tops and ledges, ragged at its edge, and creeping a
// little further in the carving's hollows, where the damp stays.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
// (The options panel's "Colour and normal only": the third texture, of
// roughness, metal and crevice shade, is not read at all.)
global uniform float plain_shading;
uniform sampler2DArray ground_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 moss_tint : source_color = vec3(0.5, 0.66, 0.3);
uniform float moss_size = 2.4;             // metres to one repeat of the moss
uniform float moss_amount : hint_range(0.0, 1.0) = 1.0;
uniform float moss_from = 0.28;            // how far a face must look up before any lies on it
uniform float moss_full = 0.72;            // and for it to be all moss
uniform float stone_dark = 0.82;           // old stone, out in the weather

varying vec3 world_at;
varying vec3 world_up_of;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up_of = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 stone = texture(albedo_tex, UV).rgb * stone_dark;
	vec3 orm = vec3(1.0, 0.85, 0.0);
	if (plain_shading < 0.5) {
		orm = texture(orm_tex, UV).rgb;
	}
	vec3 moss = texture(ground_albedo, vec3(world_at.xz / moss_size, 2.0)).rgb * moss_tint;
	// A second, bigger look at the same moss: the patches' own shapes.
	float patches = texture(ground_albedo, vec3(world_at.xz / (moss_size * 3.7) + 0.37, 2.0)).g;
	float lies = normalize(world_up_of).y + (patches - 0.35) * 0.55 + (1.0 - orm.r) * 0.45;
	float m = smoothstep(moss_from, moss_full, lies) * moss_amount;
	// (And a green stain below it, down the faces: where the wet runs.)
	float stain = smoothstep(moss_from - 0.5, moss_from, lies) * 0.22 * moss_amount;
	ALBEDO = mix(mix(stone, stone * vec3(0.72, 0.86, 0.6), stain), moss, m);
	ROUGHNESS = mix(orm.g, 0.96, m);
	METALLIC = orm.b * (1.0 - m);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.5;
	NORMAL_MAP = mix(texture(normal_tex, UV).xyz, vec3(0.5, 0.5, 1.0), m * 0.75);
}
