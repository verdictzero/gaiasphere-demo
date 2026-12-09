extends SceneTree

# THE STEEL'S MIRROR WITHOUT A PROBE (SHADER_steel_sky.gdshader): the multitool,
# blade up, as it was with nothing to mirror (left) and with the sky reckoned
# into it (right), by day; and the same at dusk. Pictures to --out=DIR.
#
#   xvfb-run ... godot --path . --rendering-method mobile --script res://tests/RENDER_steel_sky.gd -- --out=DIR

var _out := "user://"
var _f := 0
var _models: Array[MeshInstance3D] = []
var _steel: ShaderMaterial


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6) + "/"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.7)
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	root.add_child(sun)
	for i in 2:
		var model: Node3D = (load("res://assets/multitool/multitool.glb") as PackedScene).instantiate()
		root.add_child(model)
		model.position = Vector3(-0.45 + 0.9 * i, -0.75, 0)
		model.rotation_degrees = Vector3(0, 70, 20)
		model.scale = Vector3.ONE * 1.0
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if i == 1:
				var base := mi.mesh.surface_get_material(0) as BaseMaterial3D
				_steel = WorldReflection.steel_material(base.metallic_texture)
				mi.material_overlay = _steel
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 40.0
	cam.look_at_from_position(Vector3(0, 0.3, 5.5), Vector3(0, 0.3, 0))
	_sky(Color(0.25, 0.45, 0.85), Color(0.7, 0.8, 0.9), Color(0.6, 0.65, 0.6), Vector3(0.4, 0.6, 0.6), Color(1, 0.95, 0.85) * 2.0)


func _sky(zenith: Color, horizon: Color, fog: Color, sun_dir: Vector3, sun_col: Color) -> void:
	RenderingServer.global_shader_parameter_set(&"enviro_sky_zenith", zenith)
	RenderingServer.global_shader_parameter_set(&"enviro_sky_horizon", horizon)
	RenderingServer.global_shader_parameter_set(&"enviro_fog_color", fog)
	RenderingServer.global_shader_parameter_set(&"enviro_light_dir", sun_dir.normalized())
	RenderingServer.global_shader_parameter_set(&"enviro_light_color", sun_col)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 15:
		root.get_texture().get_image().save_png(_out + "steel_day.png")
		_sky(Color(0.12, 0.15, 0.35), Color(0.95, 0.55, 0.3), Color(0.4, 0.3, 0.3), Vector3(-0.7, 0.08, 0.3), Color(1.0, 0.6, 0.3) * 1.6)
	if _f == 30:
		root.get_texture().get_image().save_png(_out + "steel_dusk.png")
		quit()
		return true
	return false
