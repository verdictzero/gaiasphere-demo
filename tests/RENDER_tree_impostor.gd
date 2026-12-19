extends SceneTree

# A FIR'S FAR BILLBOARD BESIDE ITS MESH, under the same sun (SHADER_impostor's
# volume_light): left to right the
# nearest mesh, its farthest mesh, its billboard. Three shots: the sun from the left,
# from behind the eye, and from behind the trees.
#
#   godot --path . --script res://tests/RENDER_tree_impostor.gd -- --out=/some/folder

var _out := "."
var _n := 0
var _sun: DirectionalLight3D
const SUNS := [Vector3(-35, 80, 0), Vector3(-35, 0, 0), Vector3(-25, 180, 0), Vector3(-35, -70, 0)]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = SUNS[0]
	_sun.light_energy = 1.3
	root.add_child(_sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.74, 0.88)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.7, 0.85)
	env.environment.ambient_light_energy = 0.55
	root.add_child(env)
	var flora := Flora.new()
	flora._build_layers()
	var kinds: Array = []
	for layer in flora._layers:
		if String(layer["name"]) == "trees":
			kinds = layer["kinds"]
	var x := -30.0
	for which in [4, 6]:
		var kind: Dictionary = kinds[which]
		var flat_mesh := (kind["board"] as ArrayMesh).duplicate() as ArrayMesh
		var flat_mat := (flat_mesh.surface_get_material(0) as ShaderMaterial).duplicate() as ShaderMaterial
		flat_mat.set_shader_parameter("volume_light", false)
		flat_mesh.surface_set_material(0, flat_mat)
		for mesh: ArrayMesh in [kind["lods"][0], kind["lods"][5], kind["board"]]:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.position = Vector3(x, 0, 0)
			root.add_child(mi)
			x += 12.0
	flora.free()
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 14, 62), Vector3(0, 14, 0))
	cam.make_current()


func _process(_d: float) -> bool:
	_n += 1
	if _n % 12 == 11:
		var shot := _n / 12
		root.get_texture().get_image().save_png(_out.path_join("tree_impostor_%d.png" % shot))
		if shot + 1 >= SUNS.size():
			quit(0)
			return true
		_sun.rotation_degrees = SUNS[shot + 1]
	return false
