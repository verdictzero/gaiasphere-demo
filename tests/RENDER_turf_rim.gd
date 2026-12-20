extends SceneTree

# THE RIM OF THE TURF: a hundred metres of flat ground under the terrain's
# shader, open on the left half and wooded on the right, from straight above
# and then from a walker's height: the band of mud and leaves round each patch.
#
#   godot --path . --script res://tests/RENDER_turf_rim.gd -- --out=/some/folder

var _n := 0
var _cam: Camera3D
var _out := "res://renders"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var r := Node3D.new()
	root.add_child(r)
	var terrain: ShaderMaterial = load("res://materials/MAT_terrain.tres")
	for i in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [Vector3(-30, 0, -50), Vector3(30, 0, -50), Vector3(30, 0, 50), Vector3(-30, 0, -50), Vector3(30, 0, 50), Vector3(-30, 0, 50)]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(1, 0, 0, 0))
			st.set_uv(Vector2(0, 0))
			st.set_uv2(Vector2(float(i), 0))
			st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = terrain
		mi.position = Vector3(-30.0 + 60.0 * i, 0, 0)
		r.add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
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
	_cam.look_at_from_position(Vector3(0, 75, 0.1), Vector3(0, 0, 0), Vector3(0, 0, -1))
	_cam.make_current()


func _process(_d: float) -> bool:
	_n += 1
	if _n == 8:
		root.get_viewport().get_texture().get_image().save_png(_out.path_join("turf_rim_above.png"))
		_cam.look_at_from_position(Vector3(-30, 1.7, 40), Vector3(-25, 0.0, 10), Vector3.UP)
	if _n == 16:
		root.get_viewport().get_texture().get_image().save_png(_out.path_join("turf_rim_walker.png"))
		return true
	return false
