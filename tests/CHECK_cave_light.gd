extends SceneTree

# THE CAVE IS LIT, DARKER AND DARKER DOWN (the user: "can we make the caves have
# lighting again, but make them darker and darker as you descend?"). With the
# eye put at points along the passages, from just inside to the bottom:
#   - just inside, much of the sky's light is still there;
#   - the deeper the point, the darker (never lighter by more than a little);
#   - at the bottom it is all but gone;
#   - there are lamps along the passages, each fainter the deeper it hangs.
#
#   godot --headless --path . --script res://tests/CHECK_cave_light.gd

var _scene: Node
var _fails := 0
var _frames := 0
var _spots: Array = []       # [depth, point (field frame)]
var _k := -1
var _read: Array = []        # [depth, gloom]


func _check(what: String, ok: bool, detail := "") -> void:
	print("cave light: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _process(_d: float) -> bool:
	_frames += 1
	var cave := _scene.get_node("Cave") as Cave
	var explorer := _scene.get_node("Explorer") as Node3D
	if _k < 0:
		if Time.get_ticks_msec() > 400000:
			_check("the cave was built", false)
			quit(1)
			return true
		if not cave.built:
			return false
		# (Headless, the world's loading never ends: the eye is put by hand.)
		explorer.process_mode = Node.PROCESS_MODE_DISABLED
		var field: IslandField = cave.get(&"_field")
		var mouth: float = cave.get(&"_mouth_y")
		# Points down the passages at every 15 m of depth, from 4 m down.
		var want := 4.0
		var pts := []
		for pas: Dictionary in field.cave_system():
			var at: PackedVector3Array = pas["at"]
			var tall: PackedFloat32Array = pas["tall"]
			for i in at.size():
				var q := at[i] + Vector3.UP * minf(tall[i] * 0.5, 1.6)
				var cover := field.height_at(q.x, q.z, q.y) - q.y
				if cover > 14.0 and field.cave_inside(q.x, q.y, q.z, 0.0):
					pts.append([mouth - q.y, q])
		pts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		for p: Array in pts:
			if float(p[0]) >= want:
				_spots.append(p)
				want = float(p[0]) + 15.0
		# (An eye put about, not a body: who is stood between a way in's gates is
		# put back at one of them.)
		explorer.flying = true
		_k = 0
		_frames = 0
		var lamps := []
		for c in cave.get_children():
			if c is OmniLight3D and String(c.name).begins_with("CaveLamp"):
				# (Its own energy: the light culler fades a lamp out of sight to nothing.)
				var st: Dictionary = (_scene.get_node("LightCuller").get(&"_state") as Dictionary).get(c, {})
				lamps.append([float(c.get_meta(&"depth")), float(st.get("base", (c as Light3D).light_energy))])
		lamps.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		var worse := 0
		for i in range(1, lamps.size()):
			if float(lamps[i][1]) > float(lamps[i - 1][1]) + 0.001:
				worse += 1
		_check("there are lamps along the passages, fainter the deeper", lamps.size() >= 20 and worse == 0,
				"(%d lamps; top %.2f at %.0f m, bottom %.2f at %.0f m)" % [lamps.size(), lamps[0][1], lamps[0][0], lamps[-1][1], lamps[-1][0]] if lamps.size() > 0 else "(none)")
		return false
	if _k < _spots.size():
		var cam := root.get_camera_3d()
		if _frames == 1:
			explorer.global_position = (_spots[_k][1] as Vector3) + cave.position - Vector3.UP * cam.position.y
		if _frames == 12:
			_read.append([float(_spots[_k][0]), float(cave.get(&"_gloom_to")), float(cave.get(&"_buried_to"))])
			_k += 1
			_frames = 0
		return false
	var line := ""
	var lighter := 0
	for i in _read.size():
		line += " %.0fm:%.2f" % [_read[i][0], _read[i][1]]
		if i > 0 and float(_read[i][1]) < float(_read[i - 1][1]) - 0.03:
			lighter += 1
	print("cave light: depth:gloom%s" % line)
	_check("just inside, much of the sky's light is still there", float(_read[0][1]) < 0.45, "(%.2f at %.0f m)" % [_read[0][1], _read[0][0]])
	_check("the deeper, the darker", lighter == 0 and float(_read[-1][1]) > float(_read[0][1]) + 0.4)
	var sun := 0
	for r: Array in _read:
		sun += 1 if float(r[2]) < 0.99 else 0
	_check("under the roof, no sun anywhere, however shallow (it would stand hard shadows on the walls)", sun == 0, "(%d of %d points)" % [sun, _read.size()])
	_check("at the bottom it is all but gone", float(_read[-1][1]) > 0.9, "(%.2f at %.0f m)" % [_read[-1][1], _read[-1][0]])
	print("cave light: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
