extends SceneTree

# THE CLOUD FROM STRAIGHT BELOW (SHADER_enviro_sky), at the phone's quality and
# at the highest, late in the afternoon and at noon.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_clouds_below.gd -- --out=/some/folder

var _enviro: Enviro
var _cam: Camera3D
var _n := 0
var _out := "."
var _raw := false
const SHOTS := [[17.0, 0, 80.0], [17.0, 2, 80.0], [12.0, 0, 80.0], [17.0, 0, 35.0]]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		if a == "--raw":
			_raw = true
	_enviro = Enviro.new()
	_enviro.advance = false
	_enviro.auto_weather = false
	_enviro.quality = 0
	_enviro.hour = 17.0
	root.add_child(_enviro)
	_enviro.set_weather("cloudy", 0.01)
	_enviro.set("_front", 1.0)
	_cam = Camera3D.new()
	_cam.far = 8000.0
	root.add_child(_cam)
	_cam.make_current()
	_stage()


func _stage() -> void:
	var shot: Array = SHOTS[_n / 40]
	_enviro.hour = float(shot[0])
	var sky := _enviro.get("_sky_mat") as ShaderMaterial
	if sky != null:
		sky.set_shader_parameter("cloud_steps", [32, 80, 112][int(shot[1])])
		sky.set_shader_parameter("cloud_light_steps", [3, 5, 6][int(shot[1])])
	_cam.rotation_degrees = Vector3(float(shot[2]), 200.0, 0.0)
	# (--raw: no tone curve, glow or grade, to read numbers off a debug picture.)
	var env := _enviro.get("_env") as Environment
	if _raw and env != null:
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 1.0
		env.glow_enabled = false
		env.adjustment_enabled = false


func _process(_d: float) -> bool:
	_stage()
	_n += 1
	if _n % 40 == 39:
		var shot := _n / 40
		root.get_texture().get_image().save_png(_out.path_join("clouds_below_%d.png" % shot))
		if shot + 1 >= SHOTS.size():
			quit(0)
			return true
	return false
