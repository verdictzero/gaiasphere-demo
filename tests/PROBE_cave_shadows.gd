extends SceneTree

# WHAT CASTS A SHADOW IN THE CAVE, AND IS IT SEEN. The player is put in the cave
# (through a gate, as the game does it) at several places along its passages
# with the flashlight on; then one thing at a time is hidden, or stopped from
# casting, and the picture compared with the one before. (The renderer's own
# count of shadow draws leaves a spot light's out, so the picture is the
# measure.) What changes the picture a great deal when only its SHADOW is
# taken away, and little when the torch's shadows are all off, is the caster.
#
#   godot --path . --script res://tests/PROBE_cave_shadows.gd -- --out=/some/folder

var _scene: Node
var _out := ""
var _wait := 0
var _phase := -1
var _spots: Array = []       # [name, eye, look at]
var _spot := 0
var _things: Array = []      # [name, [nodes]]
var _thing := -1
var _base: Image
var _tests: Array = []      # [name, do: Callable, undo: Callable]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _changed(a: Image, b: Image) -> float:
	var n := 0
	var all := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var d := a.get_pixel(x, y) - b.get_pixel(x, y)
			all += 1
			if absf(d.r) + absf(d.g) + absf(d.b) > 0.06:
				n += 1
	return 100.0 * n / all


func _hide(nodes: Array) -> Array:
	var done: Array = []
	for n: Node3D in nodes:
		if is_instance_valid(n) and n.visible:
			n.visible = false
			done.append(n)
	return done


func _uncast(under: Node, named: String, done: Array) -> void:
	for c in under.get_children():
		if c is GeometryInstance3D and (named == "" or String(c.name).begins_with(named)) \
				and c.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			done.append([c, c.cast_shadow])
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_uncast(c, named, done)


func _group(node: Node, prefix: String) -> void:
	var by := {}
	for c in node.get_children():
		if not (c is Node3D) or c is Camera3D:
			continue
		var key := prefix + String(c.name).rstrip("0123456789_@")
		if not by.has(key):
			by[key] = []
		(by[key] as Array).append(c)
	for key: String in by:
		_things.append([key, by[key]])


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	var cave := _scene.get_node_or_null("Cave")
	if _phase < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover") and cave != null and bool(cave.get("built")):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.auto_weather = false
			enviro.hour = 11.0
			explorer.flying = true
			cave.set("_going", 0)
			cave.call(&"_cross")
			var off: Vector3 = cave.global_position
			var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			var sys: Array = field.cave_system()
			for k: int in [8, 16, 26, 12]:
				if k >= sys.size():
					continue
				var at: PackedVector3Array = sys[k]["at"]
				var i := at.size() / 2
				_spots.append([String(sys[k]["name"]), off + at[i] + Vector3.UP * 1.6, off + at[mini(i + 6, at.size() - 1)] + Vector3.UP * 1.2])
			var torch := root.get_camera_3d().get_node_or_null(^"Flashlight") as Light3D
			torch.visible = true
			_tests.append(["the torch casting none", func() -> Variant:
				torch.shadow_enabled = false
				return null, func(_k: Variant) -> void: torch.shadow_enabled = true])
			_tests.append(["the cave's walls casting none", func() -> Variant:
				var done: Array = []
				_uncast(cave, "Walls", done)
				return done, _recast])
			for named: String in ["Rocks", "RocksFar", "RocksShade"]:
				_tests.append(["Cave/%s casting none" % named, func() -> Variant:
					var done: Array = []
					for c in cave.get_children():
						if String(c.name) == named and c.cast_shadow != 0:
							done.append([c, c.cast_shadow])
							c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					return done, _recast])
			_tests.append(["everything else in the cave casting none", func() -> Variant:
				var done: Array = []
				for c in cave.get_children():
					if not String(c.name).begins_with("Walls") and not String(c.name).begins_with("Rocks"):
						if c is GeometryInstance3D and c.cast_shadow != 0:
							done.append([c, c.cast_shadow])
							c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						_uncast(c, "", done)
				return done, _recast])
			_tests.append(["the player casting none", func() -> Variant:
				var done: Array = []
				_uncast(explorer, "", done)
				return done, _recast])
			for c in _scene.get_children():
				if c is Node3D and c != cave and c != explorer:
					_tests.append(["%s casting none" % c.name, func() -> Variant:
						var done: Array = []
						if c is GeometryInstance3D and c.cast_shadow != 0:
							done.append([c, c.cast_shadow])
							c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						_uncast(c, "", done)
						return done, _recast])
			_phase = 0
			_wait = 120
			_go(explorer)
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var now := root.get_texture().get_image()
	if _thing < 0:
		_base = now
		print("probe: ==== %s" % _spots[_spot][0])
		if _out != "":
			now.save_png(_out.path_join("probe_%d.png" % _spot))
	else:
		var pc := _changed(_base, now)
		var kept: Variant = _tests[_thing][3]
		var many := (kept as Array).size() if kept is Array else 1
		if pc > 0.05:
			print("probe:   %-44s changes %5.1f%% of the picture (%d things)" % [_tests[_thing][0], pc, many])
			if _out != "" and pc > 1.0:
				now.save_png(_out.path_join("probe_%d_%s.png" % [_spot, String(_tests[_thing][0]).replace(" ", "_").replace("/", "_")]))
		(_tests[_thing][2] as Callable).call(kept)
	_thing += 1
	while _thing < _tests.size():
		var kept: Variant = (_tests[_thing][1] as Callable).call()
		if _tests[_thing].size() < 4:
			_tests[_thing].append(kept)
		else:
			_tests[_thing][3] = kept
		if kept == null or not (kept as Array).is_empty():
			_wait = 4
			return false
		_thing += 1
	_thing = -1
	_spot += 1
	if _spot >= _spots.size():
		quit(0)
		return true
	_go(explorer)
	_wait = 90
	return false


func _recast(done: Variant) -> void:
	for pair: Array in done:
		if is_instance_valid(pair[0]):
			pair[0].cast_shadow = pair[1]


func _go(explorer: Node3D) -> void:
	var cam := root.get_camera_3d()
	var from: Vector3 = _spots[_spot][1]
	explorer.global_position = from - Vector3.UP * cam.position.y
	var to: Vector3 = _spots[_spot][2]
	if to != Vector3.ZERO:
		var d := to - from
		explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
		cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
