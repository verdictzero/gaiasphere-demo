extends SceneTree

# THE WATER'S SCREEN SPACE REFLECTION in a bare scene (quick to run): a sheet of
# the water over a floor, bright posts standing on its far side, seen low across
# it with the reflection off, on, and on at half and quarter resolution.
# Shots to --out: water_ssr_bare_off, _on, _half, _quarter.
#
#   godot --path . --script res://tests/RENDER_water_ssr_bare.gd -- --out=/some/folder

var _out := "user://"
var _n := 0
var _mat: ShaderMaterial


func _box(size: Vector3, at: Vector3, colour: Color, glow := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = colour
		m.emission_energy_multiplier = glow
	mi.material_override = m
	mi.position = at
	root.add_child(mi)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	# (A breeze, as the world has: the swell and the ripples are up.)
	RenderingServer.global_shader_parameter_set(&"enviro_wind", Vector4(0.7, 0.7, 1.0, 0.0))
	RenderingServer.global_shader_parameter_set(&"enviro_sky_horizon", Color(0.6, 0.7, 0.85))
	RenderingServer.global_shader_parameter_set(&"enviro_sky_zenith", Color(0.2, 0.35, 0.7))
	RenderingServer.global_shader_parameter_set(&"enviro_light_dir", Vector3(0.3, 0.8, 0.5))
	RenderingServer.global_shader_parameter_set(&"enviro_light_color", Color(1, 0.95, 0.85))
	RenderingServer.global_shader_parameter_set(&"enviro_ambient", Color(0.3, 0.35, 0.45))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.5, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	_box(Vector3(400, 1, 400), Vector3(0, -4.0, 0), Color(0.3, 0.28, 0.2))
	_box(Vector3(400, 6, 40), Vector3(0, -1.0, -80), Color(0.35, 0.3, 0.2))
	for i in 7:
		_box(Vector3(2.5, 14.0 + 3.0 * float(i % 3), 2.5), Vector3(-36.0 + 12.0 * float(i), 8.0, -66.0),
				Color.from_hsv(float(i) / 7.0, 0.9, 1.0), 1.0)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	plane.subdivide_width = 60
	plane.subdivide_depth = 60
	water.mesh = plane
	_mat = (load("res://materials/MAT_water.tres") as ShaderMaterial).duplicate()
	_mat.set_shader_parameter(&"ssr_steps", 0)
	water.material_override = _mat
	root.add_child(water)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.7, 30)
	cam.rotation_degrees = Vector3(-2, 0, 0)
	cam.far = 2000.0
	root.add_child(cam)
	cam.make_current()


func _process(_dt: float) -> bool:
	_n += 1
	# (Off; then on at each resolution: full, half, quarter.)
	var shots := ["off", "on", "half", "quarter"]
	if _n % 30 == 0:
		var k := _n / 30 - 1
		root.get_texture().get_image().save_png(_out.path_join("water_ssr_bare_%s.png" % shots[k]))
		if k == 3:
			return true
		_mat.set_shader_parameter(&"ssr_steps", 28)
		_mat.set_shader_parameter(&"ssr_res", k)
	return false
