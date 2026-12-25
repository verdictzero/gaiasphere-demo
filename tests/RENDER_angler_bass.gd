extends SceneTree

# BEING HUNTED, as it is seen: afloat out on the mere (or --river; --under: held
# a little under the surface; --night) from when the angler bass shows itself to
# the jaws. The eye follows it round until it goes under, and then looks ahead,
# as someone swimming for the shore would. A picture every few seconds, and every
# few hundredths from the rush on.
#
#   godot --path . --fixed-fps 60 --script res://tests/RENDER_angler_bass.gd -- --out=/some/folder [--river] [--under] [--night]

var _scene: Node
var _bass: AnglerBass
var _who: CharacterBody3D
var _args: PackedStringArray
var _out := "user://"
var _f := -1
var _n := 0
var _next := 0
var _after := 0


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	for a in _args:
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	# (Small but for the pictures, or it is an hour of software rendering.)
	root.scaling_3d_scale = 0.25


func _process(_dt: float) -> bool:
	if _f < 0:
		_bass = _scene.get_node("AnglerBass")
		_who = _scene.get_node("Explorer")
		if not bool(_who.get("arrived")) or _scene.has_node("LoadingCover") or PadNav.menu_up():
			return false
		var enviro := _scene.get_node("Enviro")
		enviro.advance = false
		enviro.auto_weather = false
		enviro.hour = 23.0 if "--night" in _args else 11.0
		enviro.set_weather("clear", 0.0)
		var water: RiverWater = _scene.get_node("RiverWater")
		var flows: FlowTerrain = water._flows
		var p: Vector2 = flows.rivers[0].points[200]
		if not "--river" in _args:
			p = flows.lagoon_center() + Vector2.from_angle(2.0) * (flows.lagoon_shores(2.0).y - 45.0)
		_who.global_position = Vector3(p.x, 0.0, p.y) + water.global_position
		_who.global_position.y = water.world_level_at(_who.global_position) - (4.0 if "--under" in _args else 1.35)
		if "--under" in _args:
			_who.set("buoyancy", 0.0)
		_who.rotation.y = 2.4
		_f = 0
		return false
	_f += 1
	if _f == 10:
		_bass.warns = 9.0          # (half as long going round, for the same reason)
		_bass.hunt()
	root.scaling_3d_scale = 1.0 if _bass.state in [AnglerBass.RUSH, AnglerBass.BITE] or _after > 0 or _next - _f < 3 else 0.25
	if _bass.state == AnglerBass.STALK:
		_who.call(&"look_toward", _bass.global_position + Vector3.UP * 0.8, 0.08)
	var close: bool = _bass.state in [AnglerBass.RUSH, AnglerBass.BITE]
	if _bass.eaten > 0:
		_after += 1
	if (_f >= _next and _bass.state != AnglerBass.AWAY) or _after in [2, 30]:
		_next = _f + (4 if close else 110)
		root.get_texture().get_image().save_png(_out.path_join("bass_%02d_%s.png" % [_n, ["away", "stalk", "sink", "rush", "bite", "leave"][_bass.state]]))
		print("bass picture %d: %s, %.1f m off, frame %d" % [_n, _bass.state, _bass.global_position.distance_to(_who.global_position), _f])
		_n += 1
	if _after > 32 or _f > 2400:
		quit()
		return true
	return false
