extends SceneTree

# THE SUN'S LENS (SHADER_god_rays): the streak, the glow ball and the rainbow
# halo, looking at the sun in a clear sky, mid-afternoon and near sunset.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_sun_flare.gd -- --out=/some/folder

var _enviro: Enviro
var _cam: Camera3D
var _n := 0
var _out := "."
const HOURS := [15.0, 17.2, 9.0]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_enviro = Enviro.new()
	_enviro.advance = false
	_enviro.auto_weather = false
	_enviro.hour = HOURS[0]
	root.add_child(_enviro)
	_enviro.set_weather("clear", 0.01)
	_cam = Camera3D.new()
	_cam.far = 8000.0
	root.add_child(_cam)
	_cam.make_current()


func _process(_d: float) -> bool:
	_n += 1
	var shot := _n / 30
	if shot >= HOURS.size():
		quit(0)
		return true
	var sun := _enviro.get("light_dir") as Vector3
	if sun != null and sun.length() > 0.1:
		# (The sun a little off the middle, as it is usually seen.)
		_cam.look_at(_cam.global_position + sun + Vector3(0.12, -0.1, 0.0))
	if _n % 30 == 29:
		root.get_texture().get_image().save_png(_out.path_join("sun_flare_%d.png" % shot))
		if shot + 1 < HOURS.size():
			_enviro.hour = HOURS[shot + 1]
	return false
