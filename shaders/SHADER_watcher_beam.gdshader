// THE WATCHER'S BEAM (SCRIPT_watcher.gd): light seen in the air, not a painted
// cone. Three cones one inside another are drawn with this, each adding a
// little, so the middle of the beam is brighter than its edge; each is
//   soft at its rim    (it thins to nothing where the cone is seen edge on, so
//                       there is no line round the beam),
//   smoky              (two layers of noise drift along it and across it, and
//                       where they are thin the beam is thin: shafts and
//                       hollows that move, as dust and mist show a light),
//   strongest by the eye, fading out along its length,
//   and soft where it meets the ground or anything else (no hard edge where
//   the cone goes into the earth).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D smoke : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 color : source_color = vec3(0.86, 0.93, 1.0);
uniform float strength = 0.5;

varying float along;        // 0 at the eye, 1 where the beam ends
varying vec3 world_at;

void vertex() {
	along = 0.5 - VERTEX.y;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Soft at the rim.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(facing, 1.6);
	// Smoke: two layers, at two sizes, drifting two ways.
	float t = TIME;
	float a = texture(smoke, world_at.xz * 0.045 + vec2(t * 0.021, -t * 0.013) + world_at.y * 0.03).r;
	float b = texture(smoke, world_at.zy * 0.11 + vec2(-t * 0.034, t * 0.05) + world_at.x * 0.07).r;
	float haze = smoothstep(0.18, 0.85, a * 0.65 + b * 0.55);
	// Strongest by the eye; gone at the far end.
	float run = mix(1.0, 0.25, smoothstep(0.0, 0.7, along)) * (1.0 - smoothstep(0.86, 1.0, along)) * smoothstep(0.0, 0.03, along);
	// Soft where it goes into anything.
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = -behind.z / behind.w + VERTEX.z;          // metres from here to what is behind
	float meet = smoothstep(0.0, 1.6, gap);
	ALBEDO = color;
	ALPHA = strength * rim * mix(0.35, 1.0, haze) * run * meet;
}
