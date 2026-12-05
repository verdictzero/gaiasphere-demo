extends SceneTree

# WHAT IS DRAWN DOWN IN THE CAVE: stood in the Great Cavern, each of the scene's
# children hidden in turn and the view's faces counted without it; then, in the
# way in, what else has a place within a few metres of the camera.
#
#   godot --path . --script res://tests/PROBE_cave_drawn.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _kids: Array = []
var _k := -1
var _all := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _faces() -> int:
	return int(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))


func _view(from: Vector3, to: Vector3) -> void:
	var explorer := _scene.get_node("Explorer")
	var cam := root.get_camera_3d()
	explorer.flying = true
	explorer.velocity = Vector3.ZERO
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := to - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _near(node: Node, at: Vector3, out: Array) -> void:
	if node is VisualInstance3D and (node as VisualInstance3D).is_visible_in_tree():
		var vi := node as VisualInstance3D
		var box := vi.global_transform * vi.get_aabb()
		if box.grow(8.0).has_point(at) and box.size.length() < 60.0:
			out.append("%s  (%s, %.1f m across)" % [vi.get_path(), vi.get_class(), box.size.length()])
	for c in node.get_children():
		_near(c, at, out)


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	var cave: Cave = _scene.get_node("Cave")
	var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover") and cave.built:
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 10.5
			enviro.set_weather("clear", 0.0)
			_view(field.cave_point(109, 14, 22.0) + cave.position + Vector3.UP * 3.0, field.cave_point(126, -1, 24.3) + cave.position + Vector3.UP * 4.0)
			_step = 0
			_wait = 200
		return false
	_wait -= 1
	if _wait > 0:
		return false
	match _step:
		0:
			_all = _faces()
			print("drawn: all of it %d thousand faces" % (_all / 1000))
			for c in _scene.get_children():
				if c is Node3D or c is CanvasItem:
					_kids.append(c)
			_k = 0
			_kids[0].visible = false
			_wait = 6
			_step = 1
		1:
			var c: Node = _kids[_k]
			var less := _all - _faces()
			if absi(less) > 20000:
				print("drawn: %s is %d thousand of them" % [c.name, less / 1000])
			c.visible = true
			_k += 1
			if _k < _kids.size():
				_kids[_k].visible = false
				_wait = 6
			else:
				var path := field.cave_path()
				var at: PackedVector3Array = path["at"]
				var n := at.size()
				_view(at[n - 5] + cave.position + Vector3.UP * 2.5, at[int(n * 0.6)] + cave.position + Vector3.UP * 2.0)
				_wait = 60
				_step = 2
		2:
			var found: Array = []
			var cam := root.get_camera_3d()
			_near(_scene, cam.global_position, found)
			for f in found:
				if not String(f).contains("/Cave/Walls"):
					print("near: ", f)
			cave.visible = false
			_wait = 10
			_step = 3
		3:
			root.get_texture().get_image().save_png(_out.path_join("probe_no_cave.png"))
			return true
	return false
