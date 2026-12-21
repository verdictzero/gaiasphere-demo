extends SceneTree

# THE SPRITE PLANTS (Understory.SPRITE_SETS) stood in rows on a flat green, a
# set a row, every photograph of each, with a modelled bush at the end of the
# rows to judge their colour against.
#
#   godot --path . --script res://tests/RENDER_sprites.gd -- --out=/some/folder

var _n := 0
var _out := "res://renders"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var r := Node3D.new()
	root.add_child(r)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(200, 200)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.2, 0.26, 0.1)
	ground.material_override = gm
	r.add_child(ground)
	var row := 0
	for each: Dictionary in Understory.SPRITE_SETS:
		var quad := QuadMesh.new()
		quad.size = Vector2(float(each["aspect"]), 1.0)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/SHADER_bush_sprite.gdshader")
		mat.set_shader_parameter("sprites", load(String(each["path"])))
		mat.set_shader_parameter("aspect", float(each["aspect"]))
		mat.set_shader_parameter("tint", each["tint"])
		mat.set_shader_parameter("cut", float(each["cut"]))
		mat.set_shader_parameter("near_gone", 1.0)
		mat.set_shader_parameter("near_full", 2.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = quad
		var photos := int(each["photos"])
		mm.instance_count = photos
		var tall: Vector2 = each["tall"]
		for i in photos:
			var h := lerpf(tall.x, tall.y, 0.5)
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(h, h, h)), Vector3(-9.0 + 18.0 * float(i) / float(maxi(photos - 1, 1)), 0, -2.0 - 5.5 * row)))
			mm.set_instance_custom_data(i, Color(1, float(i), 0, 0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = 1000.0
		r.add_child(mmi)
		row += 1
	var bush := MeshInstance3D.new()
	bush.mesh = BerryBushes._model("res://assets/understory/bush_%s_lod0.glb" % String(JSON.parse_string(FileAccess.get_file_as_string("res://assets/understory/bushes.json"))[1]["name"]))
	bush.material_override = Understory.material()
	bush.position = Vector3(11.5, 0, -2)
	r.add_child(bush)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	r.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.6, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.4, 0.4, 0.4)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	r.add_child(env)
	var cam := Camera3D.new()
	r.add_child(cam)
	cam.make_current()
	cam.position = Vector3(0, 7.0, 8)
	cam.look_at(Vector3(0, 0.5, -9))
	cam.fov = 62
	RenderingServer.global_shader_parameter_set(&"enviro_wind", Vector4(0.8, 0.6, 0.4, 3.0))


func _process(_d: float) -> bool:
	_n += 1
	if _n == 12:
		root.get_viewport().get_texture().get_image().save_png(_out.path_join("sprites.png"))
		quit(0)
		return true
	return false
