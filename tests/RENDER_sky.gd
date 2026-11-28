extends SceneTree

# THE SKY BY ITSELF (no island): the cloud from the ground, looking along the
# horizon and half up, in settled weather and with a front part of the way over.
# To renders/sky_<n>.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_sky.gd

var _enviro: Enviro
var _cam: Camera3D
var _n := 0
var _shot := 0
const SHOTS := [
	["cloudy", "", 1.0, 8.0], ["cloudy", "", 1.0, 28.0],
	["clear", "overcast", 0.3, 8.0], ["clear", "overcast", 0.5, 8.0], ["clear", "overcast", 0.5, 30.0], ["clear", "overcast", 0.7, 8.0],
]


func _initialize() -> void:
	_enviro = Enviro.new()
	_enviro.advance = false
	_enviro.auto_weather = false
	_enviro.hour = 15.0
	root.add_child(_enviro)
	_cam = Camera3D.new()
	_cam.far = 8000.0
	root.add_child(_cam)
	_cam.make_current()
	_aim()


func _aim() -> void:
	var shot: Array = SHOTS[_shot]
	_enviro.set_weather(String(shot[0]), 0.01)
	_enviro.set("_front", 1.0)
	if String(shot[1]) != "":
		_enviro.set_weather(String(shot[1]), 100000.0)
		_enviro.set("_front", float(shot[2]))
		# (Looking the way the front comes from.)
		var from: Vector2 = -(_enviro.get("_front_dir") as Vector2)
		_cam.look_at_from_position(Vector3(0, 30, 0), Vector3(from.x, tan(deg_to_rad(float(shot[3]))), from.y) * 100.0 + Vector3(0, 30, 0))
	else:
		_cam.look_at_from_position(Vector3(0, 30, 0), Vector3(0.6, tan(deg_to_rad(float(shot[3]))), -0.8) * 100.0 + Vector3(0, 30, 0))


func _process(_d: float) -> bool:
	_n += 1
	if _n < 40:
		return false
	_n = 0
	root.get_viewport().get_texture().get_image().save_png("res://renders/sky_%d.png" % _shot)
	_shot += 1
	if _shot >= SHOTS.size():
		return true
	_aim()
	return false
