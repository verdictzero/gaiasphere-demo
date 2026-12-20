extends SceneTree

# WHAT CASTS A SHADOW IN THE CAVE, AND IS IT SEEN. The player is put in the cave
# (through a gate, as the game does it) at several places along its passages
# with the flashlight on; then everything is hidden a thing at a time, and what
# the shadow passes and the seen pass each lose is printed. A thing that takes
# draws out of the shadows and none out of what is seen is an unseen caster.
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
var _base := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _count() -> Dictionary:
	return {
		"seen_draws": root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"seen_tris": root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_draws": root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_tris": root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
	}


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
			var gate: Dictionary = cave.get("_gates")[0]
			_spots.append(["where the first gate puts the player", off + (gate["arrive"] as Vector3) + Vector3.UP * 1.6, Vector3.ZERO])
			var sys: Array = field.cave_system()
			for k: int in [1, 3, 8, 16, 26]:
				if k >= sys.size():
					continue
				var at: PackedVector3Array = sys[k]["at"]
				var i := at.size() / 2
				_spots.append([String(sys[k]["name"]), off + at[i] + Vector3.UP * 1.6, off + at[mini(i + 6, at.size() - 1)] + Vector3.UP * 1.2])
			var torch := root.get_camera_3d().get_node_or_null(^"Flashlight") as Light3D
			torch.visible = true
			print("probe: torch shadows %s" % torch.shadow_enabled)
			_group(_scene, "")
			_group(cave, "Cave/")
			_group(explorer, "Explorer/")
			_phase = 0
			_wait = 120
			_go(explorer)
		return false
	_wait -= 1
	if _wait > 0:
		return false
	if _thing < 0:
		_base = _count()
		print("probe: ==== %s: seen %d draws %d tris | shadow %d draws %d tris | in_cave %s" % [_spots[_spot][0],
				_base["seen_draws"], _base["seen_tris"], _base["shadow_draws"], _base["shadow_tris"], cave.get("in_cave")])
		if _out != "":
			root.get_texture().get_image().save_png(_out.path_join("probe_%d.png" % _spot))
	else:
		var c := _count()
		var ds := int(_base["shadow_draws"]) - int(c["shadow_draws"])
		var dv := int(_base["seen_draws"]) - int(c["seen_draws"])
		if ds != 0 or dv != 0:
			print("probe:   %-34s seen -%d draws -%d tris | shadow -%d draws -%d tris%s" % [_things[_thing][0], dv,
					int(_base["seen_tris"]) - int(c["seen_tris"]), ds, int(_base["shadow_tris"]) - int(c["shadow_tris"]),
					"   <-- UNSEEN CASTER" if ds > 0 and dv <= 0 else ""])
		for n: Node3D in _things[_thing][2]:
			n.visible = true
	_thing += 1
	while _thing < _things.size():
		var shown: Array = []
		for n: Node3D in _things[_thing][1]:
			if is_instance_valid(n) and n.visible:
				n.visible = false
				shown.append(n)
		if _things[_thing].size() < 3:
			_things[_thing].append(shown)
		else:
			_things[_thing][2] = shown
		if not shown.is_empty():
			_wait = 3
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


func _go(explorer: Node3D) -> void:
	var cam := root.get_camera_3d()
	var from: Vector3 = _spots[_spot][1]
	explorer.global_position = from - Vector3.UP * cam.position.y
	var to: Vector3 = _spots[_spot][2]
	if to != Vector3.ZERO:
		var d := to - from
		explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
		cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
