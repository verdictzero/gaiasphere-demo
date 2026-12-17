extends SceneTree

# THE NEW BELT KIT'S PIECES, each by itself from four sides and above.
#   ... --script res://tests/RENDER_belt_kit_parts.gd -- --out=<folder>

var _out := "user://"
var _shots: Array = []
var _n := 0
var _cam: Camera3D
var _holder: Node3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.38, 0.42)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	root.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(_cam)
	_holder = Node3D.new()
	root.add_child(_holder)
	var kit: Node = (load("res://assets/conveyor/belt_kit.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		for view in ["px", "nx", "pz", "nz", "top", "iso"]:
			_shots.append([mi, view])
	_holder.add_child(kit)


func _process(_d: float) -> bool:
	_n += 1
	if _n < 4:
		return false
	var i := (_n - 4) / 3
	var phase := (_n - 4) % 3
	if i >= _shots.size():
		quit()
		return true
	var mi: MeshInstance3D = _shots[i][0]
	var view: String = _shots[i][1]
	if phase == 0:
		for other: MeshInstance3D in _holder.find_children("*", "MeshInstance3D", true, false):
			other.visible = other == mi
		var box := mi.global_transform * mi.mesh.get_aabb()
		var mid := box.get_center()
		var far := box.size.length() + 5.0
		var dir := {"px": Vector3(1, 0, 0), "nx": Vector3(-1, 0, 0), "pz": Vector3(0, 0, 1), "nz": Vector3(0, 0, -1),
				"top": Vector3(0.001, 1, 0), "iso": Vector3(-1, 0.7, 1).normalized()}[view] as Vector3
		_cam.size = box.size.length() * 1.05
		_cam.far = far * 3.0
		_cam.look_at_from_position(mid + dir * far, mid, Vector3.UP)
	elif phase == 2:
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [_out, String(mi.name).substr(0, 22), view])
	return false
