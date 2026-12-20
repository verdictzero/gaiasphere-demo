extends SceneTree

# THE GROUND'S EFFECTS (SHADERINC_ground_fx, SHADERINC_snow): three strips of
# flat ground under the terrain's shader, open grass, wood and sand, with a line
# of footprints across them; seen dry, after rain (puddles, rings), under a
# dusting of snow and under a deep fall, from a walker's height and from above.
#
#   godot --path . --script res://tests/RENDER_ground_fx.gd -- --out=/some/folder

var _n := 0
var _cam: Camera3D
var _out := "res://renders"
var _shot := 0
var _trax: Trax
const STATES := [["dry", 0.0, 0.0, 0.0], ["rain", 1.0, 1.0, 0.0], ["dusting", 0.0, 0.0, 0.45], ["deep", 0.0, 0.0, 1.0]]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var r := Node3D.new()
	root.add_child(r)
	var terrain: ShaderMaterial = load("res://materials/MAT_terrain.tres")
	for i in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [Vector3(-10, 0, -40), Vector3(10, 0, -40), Vector3(10, 0, 40), Vector3(-10, 0, -40), Vector3(10, 0, 40), Vector3(-10, 0, 40)]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(0, 0, 0, 1) if i == 2 else Color(1, 0, 0, 0))
			st.set_uv(Vector2(0, 0))
			st.set_uv2(Vector2(1.0 if i == 1 else 0.0, 0))
			st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = terrain
		mi.position = Vector3(-20.0 + 20.0 * i, 0, 0)
		r.add_child(mi)
	var rock := MeshInstance3D.new()
	rock.mesh = SphereMesh.new()
	(rock.mesh as SphereMesh).radius = 1.2
	(rock.mesh as SphereMesh).height = 1.8
	rock.material_override = load("res://materials/MAT_boulder.tres")
	rock.position = Vector3(3, 0.3, -6)
	r.add_child(rock)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 150, 0)
	r.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.6, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.4, 0.4, 0.4)
	r.add_child(env)
	_cam = Camera3D.new()
	r.add_child(_cam)
	_cam.make_current()
	var trax := Trax.new()
	trax.explorer_path = ^""
	r.add_child(trax)
	_trax = trax
	RenderingServer.global_shader_parameter_set(&"ground_fx", 2.0)
	RenderingServer.global_shader_parameter_set(&"enviro_wind", Vector4(0.8, 0.6, 1.0, 3.0))
	RenderingServer.global_shader_parameter_set(&"enviro_light_color", Color(1, 0.95, 0.85))
	_state()


func _state() -> void:
	var s: Array = STATES[_shot / 2]
	RenderingServer.global_shader_parameter_set(&"enviro_wetness", float(s[1]))
	RenderingServer.global_shader_parameter_set(&"enviro_rain", float(s[2]))
	RenderingServer.global_shader_parameter_set(&"enviro_snow", float(s[3]))
	if _shot % 2 == 0:
		_cam.look_at_from_position(Vector3(0, 1.7, 2), Vector3(7, 0.0, -6), Vector3.UP)
	else:
		_cam.look_at_from_position(Vector3(5, 26, -3.9), Vector3(5, 0, -4), Vector3(0, 0, -1))


func _process(_d: float) -> bool:
	_n += 1
	if _n == 2:
		_trax._follow(Vector3(8, 0, 0))
		for k in 40:
				var x := -4.0 + float(k) * 0.72
				_trax.press(Vector2(x, -4.0 + sin(x * 0.4) + (0.17 if k % 2 == 0 else -0.17)), Vector2(1, 0), Vector2(0.15, 0.3))
		_trax._texture.update(_trax._image)
	if _n % 8 == 0:
		root.get_viewport().get_texture().get_image().save_png(_out.path_join("ground_fx_%s_%s.png" % [STATES[_shot / 2][0], "walker" if _shot % 2 == 0 else "above"]))
		_shot += 1
		if _shot >= STATES.size() * 2:
			RenderingServer.global_shader_parameter_set(&"enviro_snow", 0.0)
			RenderingServer.global_shader_parameter_set(&"enviro_wetness", 0.0)
			return true
		_state()
	return false
