extends SceneTree

# THE PINES ON A TABLE, under the project's own sky: how a change to their meshes,
# textures or shaders is looked at.
#
#   godot --path . --script res://tests/RENDER_pines.gd -- --out=/some/folder [--shots=lods,foot] [--hour=15.5] [--tree=pine_wide_e] [--set=far_fill:0.2,mip_bias:-1]
#
#   rows    all sixteen        lods    one tree at its four levels, side by side
#   foot    its trunk close by crown   up into its needles
#   shapes  what can be walked into, drawn over the crooked and the wide
#   far     the same tree as mesh and as billboard, from eight sides in turn
#   wood    a few hundred, handing over by distance

var _out := "user://pines"
var _shots: PackedStringArray = ["rows", "lods", "foot", "crown", "shapes", "far", "wood"]
var _hour := 15.5
var _tree := "pine_wide_e"
var _yard: Node3D
var _cam: Camera3D
var _frame := 0
var _at := -1
var _extra: Array[Node] = []
var _needles: ShaderMaterial


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--shots="):
			_shots = a.substr(8).split(",")
		elif a.begins_with("--hour="):
			_hour = float(a.substr(7))
		elif a.begins_with("--tree="):
			_tree = a.substr(7)
	DirAccess.make_dir_recursive_absolute(_out)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="):          # (tries values on the needles, without saving them)
			_needles = load("res://assets/pine/MAT_pine_needles.tres")
			for kv in a.substr(6).split(","):
				_needles.set_shader_parameter(kv.get_slice(":", 0), float(kv.get_slice(":", 1)))
	_yard = (load("res://scenes/SCENE_pine_test.tscn") as PackedScene).instantiate()
	root.add_child(_yard)


func _look(from: Vector3, to: Vector3, fov := 40.0) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(from, to)


func _one(at: Vector3, lod: int, turn := 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/pine/%s/%s_lod%d.res" % [_tree, _tree, lod])
	mi.position = at
	mi.rotation.y = turn
	if lod == 3:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	_extra.append(mi)


func _set_up(shot: String) -> void:
	for n in _extra:
		n.queue_free()
	_extra.clear()
	var it := (_yard.get("trees") as Array)[(_yard.get("TREES") as Array).find(_tree)] as Node3D
	var p := it.position
	_yard.call("show_shapes", false)
	_yard.call("hold", 0)
	match shot:
		"rows":
			_look(Vector3(0, 15, 118), Vector3(0, 12, 0), 48.0)
		"lods":
			for i in 4:
				_one(Vector3((i - 1.5) * 17.0, 0, 400), i, 0.6)
			_look(Vector3(0, 12, 480), Vector3(0, 13, 400), 40.0)
		"foot":
			_look(p + Vector3(1.6, 1.7, 2.4), p + Vector3(0, 1.3, 0), 55.0)
		"crown":
			_look(p + Vector3(4, 1.7, 9), p + Vector3(0, 14, 0), 50.0)
		"shapes":
			_yard.call("show_shapes", true)
			_look(Vector3(25, 3, 16), Vector3(34, 3.4, 0), 60.0)
		"far":
			for i in 8:
				_one(Vector3((i - 3.5) * 16.0, 0, 800), 2, i * TAU / 8.0 + 0.2)
				_one(Vector3((i - 3.5) * 16.0, 30, 800), 3, i * TAU / 8.0 + 0.2)
			_look(Vector3(0, 28, 980), Vector3(0, 28, 800), 38.0)
		"wood":
			_yard.call("hold", -1)
			var rng := RandomNumberGenerator.new()
			rng.seed = 4
			var names: Array = _yard.get("TREES")
			for i in 420:
				var t := names[rng.randi() % names.size()] as String
				var n := (load("res://assets/pine/%s/%s.tscn" % [t, t]) as PackedScene).instantiate() as Node3D
				n.position = Vector3(rng.randf_range(-170, 170), 0, -200.0 - 8.0 - pow(rng.randf(), 0.75) * 420.0)
				n.rotation.y = rng.randf() * TAU
				n.scale = Vector3.ONE * rng.randf_range(0.8, 1.15)
				root.add_child(n)
				_extra.append(n)
			_look(Vector3(0, 2.2, -194), Vector3(0, 9, -300), 62.0)


func _process(_delta: float) -> bool:
	if _cam == null:
		_yard.set_physics_process(false)
		_yard.set_process(false)          # (no walking eye: each tree wholly the level its distance calls for)
		(_yard.get("_enviro") as Node).set("hour", _hour)
		(_yard.get("_label") as Label).visible = false
		_cam = Camera3D.new()
		_cam.far = 3000.0
		root.add_child(_cam)
		_cam.make_current()
		return false
	if _frame == 0:
		_at += 1
		if _at >= _shots.size():
			print("pines: ", _out)
			return true
		_set_up(_shots[_at])
	_frame += 1
	if _frame >= 9:
		root.get_texture().get_image().save_png(_out.path_join("pines_%s.png" % _shots[_at]))
		_frame = 0
	return false
