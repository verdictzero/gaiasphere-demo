extends SceneTree

# A BELT'S OPEN END AND ITS PILE (SCRIPT_conveyor.gd), for a look.
#
#   godot --path . --script res://tests/RENDER_belt_end.gd -- --out=/some/folder

var _c: Conveyor
var _cam: Camera3D
var _out := "."
var _n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.7, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.45, 0.5, 0.45)
	plane.material = grey
	floor.mesh = plane
	root.add_child(floor)
	_c = Conveyor.new()
	root.add_child(_c)
	_c.set_process(false)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.make_current()


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		var maker := _c.add_part(Conveyor.PRODUCER, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
		var out := maker.outs[0]
		var b := _c.add_open_belt(out, PackedVector3Array([out.place() + out.heading() * 3.0 + Vector3(0, 0, 1.5), out.place() + out.heading() * 5.0 + Vector3(0, 0, 1.5)]))
		for i in 60 * 40:
			_c.advance(1.0 / 60.0)
		b.pile += Vector2i(120, 60)
		var end := b.pts[b.pts.size() - 1]
		_cam.position = end + Vector3(-1.2, 1.3, 2.6)
		_cam.look_at(end + Vector3(0.3, -0.3, 0))
	if _n >= 3:
		_c._stand_supports()
		_c._show_items()
	if _n == 20:
		root.get_texture().get_image().save_png(_out.path_join("belt_end.png"))
		quit(0)
		return true
	return false
