extends SceneTree

# THE CAVE'S MOUTH, LOOKED AT CLOSELY FROM MANY ANGLES (the user: "there's still
# a whole bunch of gaps around the cave entrance between the cave mesh and the
# terrain mesh. Look at it from many angles closely"). Each view is taken twice:
# as it is, and with THE SKY MAGENTA, so anywhere the eye gets through a gap
# between the ground and the cave (to the back of a culled face, and so to the
# sky) shows as magenta where there should be rock. The share of the picture's
# LOWER HALF that is magenta is printed for each (above the horizon it is sky).
#
#   godot --path . --script res://tests/RENDER_cave_mouth.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _path: Dictionary
var _off := Vector3.ZERO
var _views: Array = []       # [name, from, to]
var _pink := false
var _env: Environment
var _sky_mode := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _view(from: Vector3, to: Vector3) -> void:
	var explorer := _scene.get_node("Explorer")
	var cam := root.get_camera_3d()
	explorer.flying = true
	explorer.velocity = Vector3.ZERO
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := to - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _lay_views() -> void:
	var at: PackedVector3Array = _path["at"]
	var way: PackedVector2Array = _path["ahead"]
	var wide: PackedFloat32Array = _path["wide"]
	var tall: PackedFloat32Array = _path["tall"]
	var along: PackedFloat32Array = _path["along"]
	var u := 0
	while u < along.size() - 1 and along[u] < float(_path["under"]):
		u += 1
	var p := at[u] + _off
	var f := Vector3(way[u].x, 0.0, way[u].y)
	var r := Vector3(-f.z, 0.0, f.x)
	var up := Vector3.UP
	var w := wide[u]
	var h := tall[u]
	var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
	var ground := func(q: Vector3) -> float:
		return field.height_at(q.x - _off.x, q.z - _off.z, q.y - _off.y) + _off.y
	print("cave mouth: under at %.1f m in (step %d), there %s, %.1f m half wide, %.1f m tall" % [float(_path["under"]), u, p, w, h])
	var mid := p + up * (h * 0.5)
	# Out in front: far, near, at the sill; and from each quarter.
	_views.append(["00_front_far", p - f * 13.0 + up * 3.2, mid])
	_views.append(["01_front_near", p - f * 7.0 + up * 2.0, mid])
	_views.append(["02_front_sill", p - f * 3.5 + up * 1.6, mid + up * 0.6])
	_views.append(["03_front_low_up", p - f * 3.0 + up * 0.6, p + up * (h + 0.8)])
	for side: float in [-1.0, 1.0]:
		var s := "l" if side < 0.0 else "r"
		_views.append(["04_quarter_" + s, p - f * 7.0 + r * side * 7.0 + up * 3.0, mid])
		_views.append(["05_jamb_" + s, p - f * 3.2 - r * side * 0.6 + up * 1.4, p + r * side * w + up * 1.2])
		_views.append(["06_jamb_top_" + s, p - f * 2.6 - r * side * 0.8 + up * 1.0, p + r * side * w * 0.9 + up * (h + 0.3)])
		_views.append(["07_jamb_foot_" + s, p - f * 2.4 + up * 1.5, p + r * side * w + f * 0.5])
		# From the bank beside, across the headwall.
		var bank: Vector3 = p + r * side * (w + 6.0) - f * 1.0
		bank.y = float(ground.call(bank)) + 1.7
		_views.append(["08_bank_" + s, bank, mid + up * 0.8])
		var near_bank: Vector3 = p + r * side * (w + 2.6) - f * 2.2
		near_bank.y = float(ground.call(near_bank)) + 1.5
		_views.append(["09_bank_near_" + s, near_bank, p + r * side * w * 0.5 + up * h])
		# From over the headwall's shoulder, down on the join.
		var shoulder: Vector3 = p + r * side * (w + 1.5) + f * 3.5
		shoulder.y = float(ground.call(shoulder)) + 2.2
		_views.append(["10_shoulder_" + s, shoulder, p + r * side * w * 0.6 + up * (h * 0.8)])
		# Inside, at each wall where the ground's hole meets the cave's.
		_views.append(["13_in_wall_" + s, p + f * 2.5 - r * side * w * 0.3 + up * 1.5, p - f * 1.0 + r * side * w + up * 1.4])
		_views.append(["14_in_corner_" + s, p + f * 3.0 - r * side * w * 0.2 + up * 1.2, p - f * 1.5 + r * side * w * 0.9 + up * (h + 0.2)])
	# From over the headwall: standing on top looking down into the hollow, and from high up.
	var top: Vector3 = p + f * 5.0
	top.y = float(ground.call(top)) + 1.8
	_views.append(["11_top_down", top, p - f * 3.0 + up * 0.5])
	_views.append(["12_above", p - f * 1.0 + up * (h + 9.0), p + f * 0.2])
	# Inside looking out, and up at the roof where it comes in under the ground.
	_views.append(["15_in_out_near", p + f * 3.0 + up * 1.6, p - f * 6.0 + up * 2.0])
	_views.append(["16_in_out_far", p + f * 8.0 + up * 1.6, p - f * 2.0 + up * 2.2])
	_views.append(["17_in_roof", p + f * 3.5 + up * 1.2, p - f * 1.5 + up * (h + 0.6)])
	_views.append(["18_under_lintel_up", p - f * 0.3 + up * 1.0, p + f * 0.6 + up * (h + 2.0)])
	_views.append(["19_sill_floor", p - f * 2.5 + up * 1.7, p + f * 0.5])
	_views.append(["20_in_floor_out", p + f * 2.5 + up * 1.7, p - f * 1.5])


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover") and (_scene.get_node("Cave") as Cave).built:
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 11.0
			enviro.set_weather("clear", 0.0)
			var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			_path = field.cave_path()
			_off = (_scene.get_node("Cave") as Cave).position
			_env = root.get_camera_3d().get_world_3d().environment
			_sky_mode = _env.background_mode if _env != null else 0
			_lay_views()
			_step = 0
			_view(_views[0][1], _views[0][2])
			_wait = 220
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var name: String = _views[_step][0]
	if not _pink:
		root.get_texture().get_image().save_png(_out.path_join("mouth_%s.png" % name))
		_pink = true
		if _env != null:
			_env.background_mode = Environment.BG_COLOR
			_env.background_color = Color(1, 0, 1)
		_wait = 8
		return false
	var img := root.get_texture().get_image()
	img.save_png(_out.path_join("mouth_%s_pink.png" % name))
	var hits := 0
	var all := 0
	for y in range(img.get_height() / 2, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			all += 1
			if c.r > 0.6 and c.b > 0.6 and c.g < 0.35:
				hits += 1
	print("cave mouth: %s   %.2f%% of its lower half is sky" % [name, 100.0 * float(hits) / float(all)])
	_pink = false
	if _env != null:
		_env.background_mode = _sky_mode
	_step += 1
	if _step >= _views.size():
		return true
	_view(_views[_step][1], _views[_step][2])
	_wait = 45
	return false
