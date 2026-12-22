// HOW A PINE MOVES (assets/pine). Three motions on top of each other, and each is
// nothing where it joins the one before, so no limb comes away from its trunk:
//   the trunk     leans and swings as everything else that grows does (SHADERINC_wind)
//   a limb        heaves about where it leaves the trunk, to its own beat
//   the needles   shiver
// The meshes (tools/build_pines.py) carry, from SpeedTree's own skeleton:
//   UV2.x    0 at the foot to 1 at the top
//   COLOR.r  the shade SpeedTree worked out for this vertex
//   COLOR.g  0 where the limb leaves the trunk to 1 at six metres out along it
//   COLOR.b  the limb's beat, 0 to 1
#include "res://shaders/SHADERINC_wind.gdshaderinc"

// Metres the top swings, and a limb's end, in a full wind; how hard needles shiver.
uniform float wind_bend = 0.5;
uniform float limb_bend = 0.22;
uniform float wind_flutter = 0.025;

vec3 pine_wind(vec3 world_pos, float up, vec4 carried, float needles) {
	vec3 push = wind_offset(world_pos, vec2(up, 0.0), wind_bend, 0.0);
	float t = enviro_wind.w;
	float blow = min(enviro_wind.z, 1.3);
	float beat = carried.b * 6.2832;
	float heave = sin(t * 1.45 + beat + world_pos.x * 0.03) * 0.6 + sin(t * 2.6 + beat * 2.7) * 0.4;
	push += vec3(enviro_wind.x * 0.5, 0.75 * blow, enviro_wind.y * 0.5) * (heave * limb_bend * carried.g);
	float shiver = sin(t * 8.5 + world_pos.x * 2.3 + world_pos.y * 1.7 + world_pos.z * 1.9);
	push.y += shiver * wind_flutter * blow * needles * carried.g;
	return push;
}
