extends SceneTree

# THE CIWS TURRET (assets/univ/univ_ciws.glb), LOOKED AT: on a floor in
# daylight, from the front quarter and from the back quarter, with what its
# nodes are and how big it stands.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_univ_ciws.gd -- --out=/some/folder

var _out := "user://"
var _cam: Camera3D
var _n := 0
var _mid := Vector3.ZERO
var _far := 8.0
var _model: Node3D


func _box(node: Node, box: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		print("ciws: %s  %.2f x %.2f x %.2f m, %d faces" % [mi.name, b.size.x, b.size.y, b.size.z, mi.mesh.get_faces().size() / 3])
		box[0] = b if box[0] == null else (box[0] as AABB).merge(b)
	for c in node.get_children():
		_box(c, box)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.55, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(60, 1, 60)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.36, 0.26)
	bm.material = mat
	floor_mesh.mesh = bm
	floor_mesh.position = Vector3(0, -0.5, 0)
	root.add_child(floor_mesh)
	var model := (load("res://assets/univ/univ_ciws.glb") as PackedScene).instantiate() as Node3D
	root.add_child(model)
	_model = model
	_cam = Camera3D.new()
	_cam.fov = 50.0
	root.add_child(_cam)


func _process(_dt: float) -> bool:
	_n += 1
	if _n == 1:
		var box := [null]
		_box(_model, box)
		var all: AABB = box[0]
		print("ciws: all of it %.2f x %.2f x %.2f m, from %s" % [all.size.x, all.size.y, all.size.z, all.position])
		_mid = all.get_center()
		_far = all.size.length() * 1.1
	var views := [Vector3(0.7, 0.45, 1.0), Vector3(-0.8, 0.5, -1.0), Vector3(0.05, 0.15, 1.0)]
	var k := _n / 12
	if _n % 12 == 1 and k < views.size():
		_cam.look_at_from_position(_mid + (views[k] as Vector3).normalized() * _far, _mid)
	if _n % 12 == 11 and k < views.size():
		root.get_texture().get_image().save_png(_out.path_join("ciws_%d.png" % k))
	return k >= views.size()
