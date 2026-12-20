extends SceneTree

# EVERY LEVEL OF A FIR IN A ROW, nearest mesh on the left to the far billboard on
# the right, under the same sun: to see that they are the same tree. Two firs
# (--kinds=4,6), a row each; the sun from the left, behind the eye, behind the trees.
#
#   godot --path . --script res://tests/RENDER_tree_lods.gd -- --out=/some/folder

var _out := "."
var _n := 0
var _sun: DirectionalLight3D
var _which := [4, 6]
const SUNS := [Vector3(-35, 80, 0), Vector3(-35, 0, 0), Vector3(-25, 180, 0)]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		if a.begins_with("--kinds="):
			_which = []
			for k in a.trim_prefix("--kinds=").split(","):
				_which.append(int(k))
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
	var row := 0
	for which: int in _which:
		var kind: Dictionary = kinds[which]
		var meshes: Array = (kind["lods"] as Array).duplicate()
		meshes.append(kind["cross"])
		meshes.append(kind["board"])
		var x := -float(meshes.size() - 1) * 6.5
		for mesh: ArrayMesh in meshes:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.position = Vector3(x, float(row) * 34.0, 0)
			root.add_child(mi)
			x += 13.0
		row += 1
	flora.free()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 70.0
	cam.far = 500.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 32, 200), Vector3(0, 32, 0))
	cam.make_current()


func _process(_d: float) -> bool:
	_n += 1
	if _n % 12 == 11:
		var shot := _n / 12
		root.get_texture().get_image().save_png(_out.path_join("tree_lods_%d.png" % shot))
		if shot + 1 >= SUNS.size():
			quit(0)
			return true
		_sun.rotation_degrees = SUNS[shot + 1]
	return false
