extends SceneTree

# THE CAVE in the whole world: from out in front, at its mouth, down in it at the
# bend, in the chamber looking back, and from above. Then WALKED: stood on the
# ground in the trench (where the ground is cut away) and on the tunnel's floor
# deep in, the player lands on the cave's floor and stays on it.
#
#   godot --path . --script res://tests/RENDER_cave.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _fails := 0
var _path: Dictionary
var _off := Vector3.ZERO
var _from := Vector3.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("cave: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


## Where step `i` of the course is, in render space, `up` over its floor.
func _at(i: int, up := 0.0) -> Vector3:
	var at: PackedVector3Array = _path["at"]
	return at[clampi(i, 0, at.size() - 1)] + _off + Vector3.UP * up


func _way(i: int) -> Vector3:
	var way: PackedVector2Array = _path["ahead"]
	var w := way[clampi(i, 0, way.size() - 1)]
	return Vector3(w.x, 0.0, w.y)


## Stand the camera (flying) at `from`, looking at `to`.
func _view(from: Vector3, to: Vector3) -> void:
	var explorer := _scene.get_node("Explorer")
	var cam := root.get_camera_3d()
	explorer.flying = true
	explorer.velocity = Vector3.ZERO
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := to - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(_out.path_join("cave_" + name + ".png"))
	print("cave: ", name)


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover"):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 10.5
			enviro.set_weather("clear", 0.0)
			var cave: Cave = _scene.get_node("Cave")
			var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			_path = field.cave_path()
			_off = cave.position
			_check("there is a cave", not _path.is_empty() and cave.get_child_count() > 2)
			# Out in front of its mouth, looking in.
			_view(_at(0, 3.0) - _way(0) * 16.0 + Vector3.UP * 2.5, _at(6, 1.0))
			_step = 0
			_wait = 260
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var n := (_path["at"] as PackedVector3Array).size()
	match _step:
		0:
			_shot("0_front")
			var side := _way(0).cross(Vector3.UP)
			_view(_at(0, 4.0) - _way(0) * 12.0 + side * 10.0 + Vector3.UP * 3.0, _at(8, 0.5))
			_wait = 60
		1:
			_shot("1_quarter")
			_view(_at(3, 1.7), _at(16, 1.2))
			_wait = 60
		2:
			_shot("2_mouth")
			_view(_at(int(n * 0.42), 1.7), _at(int(n * 0.7), 1.5))
			_wait = 60
		3:
			_shot("3_bend")
			_view(_at(n - 5, 2.5), _at(int(n * 0.6), 2.0))
			_wait = 60
		4:
			_shot("4_chamber")
			_view(_at(int(n * 0.45), 1.7), _at(2, 2.5))
			_wait = 60
		5:
			_shot("5_looking_out")
			_view(_at(8, 30.0) - _way(8) * 14.0, _at(10, 0.0))
			_wait = 60
		6:
			_shot("6_above")
			# WALKED: dropped onto the trench, where the ground is cut away.
			explorer.flying = false
			_from = _at(4, 0.0)
			explorer.global_position = _from + Vector3.UP * 1.0
			explorer.velocity = Vector3.ZERO
			_wait = 150
		7:
			var y: float = explorer.global_position.y
			_check("dropped in the trench, the player stands on the cave's floor (not the cut ground)",
					absf(y - _from.y) < 0.8, "(%.2f over the floor)" % (y - _from.y))
			_from = _at(int(n * 0.6), 0.0)
			explorer.global_position = _from + Vector3.UP * 1.0
			explorer.velocity = Vector3.ZERO
			_wait = 150
		8:
			var y: float = explorer.global_position.y
			_check("deep in, the player stands on the tunnel's floor", absf(y - _from.y) < 0.8, "(%.2f over the floor)" % (y - _from.y))
			print("cave: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			return true
	_step += 1
	return false
