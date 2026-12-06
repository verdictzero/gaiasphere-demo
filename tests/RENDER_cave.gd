extends SceneTree

# THE CAVE in the whole world: from out in front, at its mouth, down in it at the
# bend, in the chamber looking back, and from above. Then WALKED: stood on the
# ramp of the hollow before the mouth and on the tunnel's floor deep in, the
# player lands on the floor and stays on it; and walked from the ramp in
# through the mouth, the player gets under the ground (nothing bars the way).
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
var _drawn := {}             # shot -> faces drawn in its frame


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


const TOUR := [
	["8_hall_branches", [46, 14, 10.6, 2.2], [60, 20, 11.0, 1.5]],
	["9_gallery", [70, 25.5, 12.2, 1.7], [90, 26, 16.5, 1.5]],
	["10_great_cavern", [109, 14, 22.0, 3.0], [126, -1, 24.3, 4.0]],
	["11_great_cavern_back", [132, -5, 24.5, 2.0], [116, 8, 24.0, 6.0]],
	["12_crawl", [58, -8, 13.4, 1.3], [80, -13, 18.0, 1.0]],
	["13_deep", [140, 8, 27.0, 1.7], [156, 6, 32.5, 1.5]],
	["14_sump", [160, -1, 34.0, 2.5], [168, -12, 36.0, 2.5]],
	["15_nook", [84, 34, 13.5, 1.6], [92, 44, 12.4, 1.8]],
	["16_upper_room", [96, -29, 17.2, 1.7], [79, -34, 16.0, 2.5]],
]


## A point of the cave's own frame ([along, aside, drop, up]) in render space.
func _sys(p: Array) -> Vector3:
	var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
	return field.cave_point(p[0], p[1], p[2]) + _off + Vector3.UP * float(p[3])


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
	# (What the frame cost: the things and the faces drawn. Down in the cave the
	# surface is behind the terrain's occluder and is not drawn.)
	# (Of the view itself: the sun's shadow passes are not behind any occluder.)
	var things := int(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME))
	var prims := int(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	_drawn[name] = prims
	print("cave: %s   (%d things, %d thousand faces drawn)" % [name, things, prims / 1000])


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover") and (_scene.get_node("Cave") as Cave).built:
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
			_view(_at(0, 1.7) - _way(0) * 9.0, _at(12, 1.5))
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
			_view(_at(0, 4.0) - _way(0) * 6.0 + side * 12.0 + Vector3.UP * 2.0, _at(9, 0.5))
			_wait = 60
		1:
			_shot("1_quarter")
			_view(_at(5, 1.7), _at(16, 1.2))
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
			_view(_at(8, 15.0) - _way(8) * 9.0, _at(11, 3.0))
			_wait = 60
		6:
			_shot("6_above")
			# WALKED: dropped onto the ramp of the hollow (the ground's own).
			explorer.flying = false
			_from = _at(4, 0.0)
			explorer.global_position = _from + Vector3.UP * 1.0
			explorer.velocity = Vector3.ZERO
			_wait = 150
		7:
			var y: float = explorer.global_position.y
			_check("dropped on the ramp, the player stands on the ground at the cave floor's height",
					absf(y - _from.y) < 0.8, "(%.2f over the floor)" % (y - _from.y))
			_from = _at(int(n * 0.6), 0.0)
			explorer.global_position = _from + Vector3.UP * 1.0
			explorer.velocity = Vector3.ZERO
			_wait = 150
		8:
			var y: float = explorer.global_position.y
			_check("deep in, the player stands on the tunnel's floor", absf(y - _from.y) < 0.8, "(%.2f over the floor)" % (y - _from.y))
			# WALKED IN: from the ramp, facing along the way, forward held.
			var cam := root.get_camera_3d()
			_from = _at(3, 0.0)
			explorer.global_position = _from + Vector3.UP * 0.5
			explorer.velocity = Vector3.ZERO
			var d := _at(14, 0.0) - _from
			explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
			cam.rotation.x = 0.0
			Input.action_press(&"wv_forward")
			_wait = 420
		9:
			Input.action_release(&"wv_forward")
			var p: Vector3 = explorer.global_position
			var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			var w := field.cave_where(p.x - _off.x, p.z - _off.z)
			var al: PackedFloat32Array = _path["along"]
			var got := al[clampi(int(w.y), 0, al.size() - 1)]
			var over := field.height_at(p.x - _off.x, p.z - _off.z) - (p.y - _off.y)
			_check("walked in from the ramp, the player is through the mouth and under the ground",
					got > float(_path["under"]) + 3.0 and over > 2.0, "(%.0f m in, %.1f m of ground overhead)" % [got, over])
			_shot("7_walked_in")
			explorer.flying = true
			_view(_sys(TOUR[0][1]), _sys(TOUR[0][2]))      # (the tour's first look, stood before its shot)
			_wait = 50
		_:
			# THE SYSTEM: a look at each of its rooms and ways (from, to: along,
			# aside, drop, up), and stood in two of them.
			var k := _step - 10
			if k >= 0 and k < TOUR.size():
				_shot(TOUR[k][0])
			k += 1
			if k < TOUR.size():
				_view(_sys(TOUR[k][1]), _sys(TOUR[k][2]))
				_wait = 50
			elif k == TOUR.size():
				explorer.flying = false
				_from = _sys([124, 3, 24.3, 0.0])
				explorer.global_position = _from + Vector3.UP * 1.0
				explorer.velocity = Vector3.ZERO
				_wait = 150
			elif k == TOUR.size() + 1:
				var y: float = explorer.global_position.y
				_check("in the Great Cavern, the player stands on its floor", absf(y - _from.y) < 0.8, "(%.2f over the floor)" % (y - _from.y))
				_from = _sys([164, -5, 35.4, 0.0])
				explorer.global_position = _from + Vector3.UP * 1.0
				explorer.velocity = Vector3.ZERO
				_wait = 150
			else:
				var y: float = explorer.global_position.y
				_check("in the Sump, the player stands on its floor", absf(y - _from.y) < 0.8, "(%.2f over the floor)" % (y - _from.y))
				_check("deep in the cave far less is drawn than out at its mouth (the surface is culled)",
						int(_drawn.get("10_great_cavern", 1 << 40)) < int(_drawn.get("1_quarter", 0)) / 4 and int(_drawn.get("14_sump", 1 << 40)) < int(_drawn.get("1_quarter", 0)) / 4,
						"(%d thousand faces at the mouth, %d in the Great Cavern, %d in the Sump)" % [int(_drawn.get("1_quarter", 0)) / 1000,
						int(_drawn.get("10_great_cavern", 0)) / 1000, int(_drawn.get("14_sump", 0)) / 1000])
				print("cave: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
				return true
	_step += 1
	return false
