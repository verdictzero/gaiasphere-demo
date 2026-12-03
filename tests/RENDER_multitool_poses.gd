extends SceneTree

# THE MULTITOOL IN THE HAND, in each of its modes (SwordPlay.POSES): blade,
# hammer, driver; at rest, as the eye sees it. Pictures to
# user://multitool_<mode>.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_multitool_poses.gd

var _n := 0
var _cam: Camera3D
var _multi: Node3D
var _modes := ["blade", "hammer", "driver"]


func _initialize() -> void:
	_cam = Camera3D.new()
	_cam.fov = 75.0
	root.add_child(_cam)
	_cam.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.55, 0.42)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root.add_child(env)
	var pivot := Node3D.new()
	pivot.position = SwordPlay.HAND
	pivot.rotation_degrees = SwordPlay.REST
	_cam.add_child(pivot)
	_multi = Node3D.new()
	var model: Node3D = (load("res://assets/multitool/multitool.glb") as PackedScene).instantiate()
	model.transform = Transform3D(Basis().scaled(Vector3.ONE * SwordPlay.MULTI_SCALE), Vector3(0, -SwordPlay.MULTI_GRIP * SwordPlay.MULTI_SCALE, 0))
	_multi.add_child(model)
	pivot.add_child(_multi)
	# (A marker where the hand closes.)
	var fist := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.03
	ball.height = 0.06
	fist.mesh = ball
	pivot.add_child(fist)


func _process(_d: float) -> bool:
	_n += 1
	var k := (_n - 1) / 4
	if k >= _modes.size():
		return true
	if (_n - 1) % 4 == 0:
		var pose: Array = SwordPlay.POSES[_modes[k]]
		_multi.rotation_degrees = pose[0]
		_multi.position = pose[1]
	if (_n - 1) % 4 == 3:
		root.get_texture().get_image().save_png("user://multitool_%s.png" % _modes[k])
	return false
