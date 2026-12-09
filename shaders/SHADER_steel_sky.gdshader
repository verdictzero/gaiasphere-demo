shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, fog_disabled;

// THE WORLD IN THE STEEL, WITHOUT A PROBE (SCRIPT_world_reflection.gd). Laid
// over the multitool (after its charge glow): what its metal would mirror,
// reckoned, not photographed: the sky's gradient overhead, its horizon, the
// ground below, and the sun or the moon as a hot spot, all from the colours the
// sky itself is drawn with (Enviro's globals). Where the metal is (the model's
// metalness, blue) and the smoother it is (roughness, green, the less), the more.
// Dark under rock (`lit`, from Enviro.gloom and buried).

global uniform vec3 enviro_light_dir;
global uniform vec4 enviro_light_color;
global uniform vec4 enviro_fog_color;
global uniform vec4 enviro_sky_zenith;
global uniform vec4 enviro_sky_horizon;

uniform sampler2D metal_rough : hint_default_black, filter_linear_mipmap;
uniform float strength = 0.45;
uniform float lit = 1.0;

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 r = reflect(-v, n);
	vec3 mr = texture(metal_rough, UV).rgb;
	float metal = mr.b;
	float rough = mr.g;
	vec3 sky = mix(enviro_sky_horizon.rgb, enviro_sky_zenith.rgb, smoothstep(0.0, 0.6, r.y));
	vec3 ground = enviro_fog_color.rgb * 0.35;
	vec3 seen = mix(ground, sky, smoothstep(-0.12, 0.04, r.y));
	float sharp = mix(600.0, 18.0, rough);
	seen += enviro_light_color.rgb * pow(max(dot(r, normalize(enviro_light_dir)), 0.0), sharp) * mix(5.0, 0.6, rough);
	float fresnel = 0.55 + 0.45 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	ALBEDO = seen * metal * (1.0 - rough * 0.75) * fresnel * strength * lit;
}
