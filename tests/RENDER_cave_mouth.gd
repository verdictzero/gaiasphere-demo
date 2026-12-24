extends SceneTree

# THE CAVE'S MOUTH, LOOKED AT CLOSELY FROM MANY ANGLES (the user: "there's still
# a whole bunch of gaps around the cave entrance between the cave mesh and the
# terrain mesh. Look at it from many angles closely"). Each view is taken twice:
# as it is, and with THE SKY MAGENTA, so anywhere the eye gets through a gap
# between the ground and the cave (to the back of a culled face, and so to the
# sky) shows as magenta where there should be rock. The share of the picture's
# LOWER HALF that is magenta is printed for each (above the horizon it is sky).
#
# (--ways=2,5: the further ways in, one after another; the first alone if not
# said. --quick: the magenta pictures only, and less of a wait at each view.)
#
#   godot --path . --script res://tests/RENDER_cave_mouth.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _path: Dictionary
var _ways: Array = [0]
var _quick := false
var _off := Vector3.ZERO
var _views: Array = []       # [name, from, to]
var _pink := false
var _env: Environment
var _sky_mode := 0
var _what := ""
var _ask: Array = []
var _just := PackedStringArray()      # (--only=00,07: just the views whose names begin so)
var _px := Vector2i(640, 360)
var _only := false
var _what_done := false
var _probe_i := -1
var _probe_list: Array = []
var _probe_was: Image


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--ways="):
			_ways = Array(a.trim_prefix("--ways=").split(",")).map(func(w: String) -> int: return int(w) - 1)
		elif a == "--quick":
			_quick = true
		elif a.begins_with("--what="):
			_what = a.trim_prefix("--what=")
		elif a.begins_with("--only="):
			_just = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--at="):
			# (--at=07_jamb_foot_l:240:473/01_front:813:413 -- what is solid at that
			# point of that view, and where it is by the mouth.)
			for one in a.trim_prefix("--at=").split("/"):
				var bits := one.split(":")
				_ask.append([bits[0], Vector2(float(bits[1]), float(bits[2]))])
		elif a.begins_with("--px="):
			var xy := a.trim_prefix("--px=").split(",")
			_px = Vector2i(int(xy[0]), int(xy[1]))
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


## A point by the mouth: `d` metres past where the tunnel goes under (negative:
## out in the hollow), `aside` to the right, `up` over the floor THERE (out in
## the hollow the ground's own, hollow and all; inside, the cave's).
func _spot(d: float, aside: float, up: float) -> Vector3:
	var at: PackedVector3Array = _path["at"]
	var way: PackedVector2Array = _path["ahead"]
	var along: PackedFloat32Array = _path["along"]
	var want := float(_path["under"]) + d
	var i := 0
	while i < along.size() - 1 and along[i] < want:
		i += 1
	var f := Vector3(way[i].x, 0.0, way[i].y)
	var r := Vector3(-f.z, 0.0, f.x)
	var q := at[i] + f * (want - along[i]) + r * aside
	if d < 0.0 or absf(aside) > (_path["wide"] as PackedFloat32Array)[i]:
		var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
		q.y = field.height_at(q.x, q.z, q.y)
	return q + _off + Vector3.UP * up


## What is solid at this point of the picture, and where: metres past where
## the tunnel goes under, aside to the right, and up from the cave's floor there.
func _what_at(view: String, px: Vector2) -> void:
	var cam := root.get_camera_3d()
	var from := cam.project_ray_origin(px)
	var dir := cam.project_ray_normal(px)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 80.0)
	q.hit_back_faces = true
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		print("cave mouth: %s at %s: nothing solid" % [view, px])
		return
	var at: PackedVector3Array = _path["at"]
	var way: PackedVector2Array = _path["ahead"]
	var along: PackedFloat32Array = _path["along"]
	var p: Vector3 = (hit["position"] as Vector3) - _off
	var best := 0
	for i in at.size():
		if Vector2(p.x - at[i].x, p.z - at[i].z).length() < Vector2(p.x - at[best].x, p.z - at[best].z).length():
			best = i
	var f := Vector3(way[best].x, 0.0, way[best].y)
	var r := Vector3(-f.z, 0.0, f.x)
	var rel := p - at[best]
	print("cave mouth: %s at %s: %s, %.1f m off; %.2f m past under, %.2f aside, %.2f up" % [view, px,
			(hit["collider"] as Node).name, from.distance_to(hit["position"]),
			along[best] + rel.dot(f) - float(_path["under"]), rel.dot(r), rel.y])


func _lay_views() -> void:
	var wide: PackedFloat32Array = _path["wide"]
	var tall: PackedFloat32Array = _path["tall"]
	var along: PackedFloat32Array = _path["along"]
	var u := 0
	while u < along.size() - 1 and along[u] < float(_path["under"]):
		u += 1
	var w := wide[u]
	var h := tall[u]
	print("cave mouth: under at %.1f m in (step %d), %.1f m half wide, %.1f m tall" % [float(_path["under"]), u, w, h])
	var mid := _spot(0.0, 0.0, h * 0.5)
	# Out in front, down the hollow: far, near, at the sill; low, looking up.
	_views.append(["00_front_far", _spot(-12.0, 0.0, 1.7), mid])
	_views.append(["01_front_near", _spot(-7.0, 0.0, 1.7), mid])
	_views.append(["02_front_sill", _spot(-3.5, 0.0, 1.6), _spot(0.0, 0.0, h * 0.6)])
	_views.append(["03_front_low_up", _spot(-3.0, 0.0, 0.6), _spot(0.0, 0.0, h + 0.8)])
	for side: float in [-1.0, 1.0]:
		var s := "l" if side < 0.0 else "r"
		_views.append(["04_quarter_" + s, _spot(-7.0, side * 7.0, 1.8), mid])
		_views.append(["05_jamb_" + s, _spot(-3.2, -side * 0.6, 1.4), _spot(0.0, side * w * 0.95, 1.2)])
		_views.append(["06_jamb_top_" + s, _spot(-2.6, -side * 0.8, 1.0), _spot(0.0, side * w * 0.85, h + 0.3)])
		_views.append(["07_jamb_foot_" + s, _spot(-2.4, 0.0, 1.5), _spot(0.5, side * w * 0.95, 0.0)])
		# From the bank beside, across the headwall; and close by it.
		_views.append(["08_bank_" + s, _spot(-1.0, side * (w + 6.0), 1.7), mid + Vector3.UP * 0.8])
		_views.append(["09_bank_near_" + s, _spot(-2.2, side * (w + 2.6), 1.5), _spot(0.0, side * w * 0.5, h)])
		# From over the headwall's shoulder, down on the join.
		_views.append(["10_shoulder_" + s, _spot(3.5, side * (w + 1.5), 2.0), _spot(0.0, side * w * 0.6, h * 0.8)])
		# Inside, at each wall where the ground's hole meets the cave's.
		_views.append(["13_in_wall_" + s, _spot(2.5, -side * w * 0.3, 1.5), _spot(-1.0, side * w * 0.95, 1.4)])
		_views.append(["14_in_corner_" + s, _spot(3.0, -side * w * 0.2, 1.2), _spot(-1.5, side * w * 0.85, h + 0.2)])
	# From on top of the headwall looking down into the hollow, and from high up.
	_views.append(["11_top_down", _spot(5.0, w + 4.0, 0.0) + Vector3.UP * 5.0, _spot(-3.0, 0.0, 0.5)])
	_views.append(["12_above", _spot(-1.0, 0.0, 0.0) + Vector3.UP * (h + 10.0), _spot(0.2, 0.0, 0.0)])
	# Inside looking out, and up at the roof where it comes in under the ground.
	_views.append(["15_in_out_near", _spot(3.0, 0.0, 1.6), _spot(-6.0, 0.0, 2.0)])
	_views.append(["16_in_out_far", _spot(8.0, 0.0, 1.6), _spot(-2.0, 0.0, 2.2)])
	_views.append(["17_in_roof", _spot(3.5, 0.0, 1.2), _spot(-1.5, 0.0, h + 0.6)])
	_views.append(["18_under_lintel_up", _spot(-0.3, 0.0, 1.0), _spot(0.6, 0.0, h + 2.0)])
	_views.append(["19_sill_floor", _spot(-2.5, 0.0, 1.7), _spot(0.5, 0.0, 0.0)])
	_views.append(["20_in_floor_out", _spot(2.5, 0.0, 1.7), _spot(-1.5, 0.0, 0.0)])


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover") and (_scene.get_node("Cave") as Cave).built:
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 11.0
			enviro.set_weather("clear", 0.0)
			var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			_off = (_scene.get_node("Cave") as Cave).position
			_env = root.get_camera_3d().get_world_3d().environment
			_sky_mode = _env.background_mode if _env != null else 0
			for k: int in _ways:
				_path = field.cave_ways()[k]
				var from := _views.size()
				_lay_views()
				for i in range(from, _views.size()):
					if k > 0:
						_views[i][0] = "way%d_%s" % [k + 1, _views[i][0]]
			if _what != "":
				_views = _views.filter(func(v: Array) -> bool: return String(v[0]).begins_with(_what))
			if not _just.is_empty():
				_views = _views.filter(func(v: Array) -> bool:
					for o in _just:
						if String(v[0]).begins_with(o):
							return true
					return false)
			_step = 0
			_view(_views[0][1], _views[0][2])
			_wait = 220
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var name: String = _views[_step][0]
	# WHAT IS THAT? (--what): at this view, each part of the scene hidden in turn,
	# and how much of the picture changed by it.
	if _what != "" and name.begins_with(_what) and not _pink and not _what_done:
		if _probe_i < 0:
			_probe_was = root.get_texture().get_image()
			_probe_list = []
			for c in _scene.get_children():
				if (c is Node3D or c is CanvasLayer) and c.name != "Explorer" and c.name != "Cave":
					_probe_list.append([c])
			var groups := {}
			for c in _scene.get_node("Cave").get_children():
				if c is Node3D:
					var g := String(c.name).split("_")[0].rstrip("0123456789@")
					if not groups.has(g):
						groups[g] = []
					(groups[g] as Array).append(c)
			for g: String in groups:
				_probe_list.append(groups[g])
		else:
			var now := root.get_texture().get_image()
			var changed := 0
			for y in range(0, now.get_height(), 4):
				for x in range(0, now.get_width(), 4):
					var a := now.get_pixel(x, y)
					var b := _probe_was.get_pixel(x, y)
					if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.12:
						changed += 1
			var nodes: Array = _probe_list[_probe_i]
			print("cave mouth: %s without %s (%d): %d points changed; at %s it is %s, was %s" % [name, nodes[0].name, nodes.size(), changed, _px,
					now.get_pixelv(_px).to_html(false), _probe_was.get_pixelv(_px).to_html(false)])
			if (changed > 40 and changed < 4000) or String(nodes[0].name) in ["TerrainOccluders", "CloudSea", "Walls_167_0", "Rocks", "GaiaSphere", "FogPatches"] or String(nodes[0].name).begins_with("Walls"):
				now.save_png(_out.path_join("what_%s_no_%s.png" % [name, String(nodes[0].name).validate_filename()]))
			for c: Node in nodes:
				c.visible = true
		_probe_i += 1
		if _probe_i < _probe_list.size():
			for c: Node in _probe_list[_probe_i]:
				c.visible = false
			_wait = 6
			return false
		_probe_i = -1
		_what_done = true
	if not _pink:
		if not _quick:
			root.get_texture().get_image().save_png(_out.path_join("mouth_%s.png" % name))
		_pink = true
		if _env != null:
			_env.background_mode = Environment.BG_COLOR
			_env.background_color = Color(1, 0, 1)
		_wait = 4 if _quick else 8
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
	for ask: Array in _ask:
		if name.begins_with(String(ask[0])):
			_what_at(name, ask[1])
	_pink = false
	_what_done = false
	if _env != null:
		_env.background_mode = _sky_mode
	_step += 1
	if _step >= _views.size():
		return true
	_view(_views[_step][1], _views[_step][2])
	_wait = 45
	if _quick:
		# (A new mouth: a while for its ground to come in as the fine one.)
		_wait = 12 if String(_views[_step][0]).get_slice("_", 0) == name.get_slice("_", 0) or not name.begins_with("way") else 120
	return false
