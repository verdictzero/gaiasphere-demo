extends SceneTree

# THE WATCHERS COME TO THE PLAYER EACH NIGHT: at nightfall the line takes the
# band the player stands in, and comes up some way off along it, heading their
# way; in a few minutes of night one of them passes close by. Tried from
# several places on the island.
#
#   godot --headless --path . --script res://tests/CHECK_watchers_come.gd

var _scene: Node
var _t0 := 0
var _fails := 0
var _done := false


func _initialize() -> void:
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	_t0 = Time.get_ticks_msec()


func _check(what: String, ok: bool, detail := "") -> void:
	print("watchers come: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_d: float) -> bool:
	if _done or Time.get_ticks_msec() - _t0 < 4000:
		return false
	_done = true
	var line := _scene.get_node("Watchers") as Watchers
	var explorer := _scene.get_node("Explorer") as Node3D
	explorer.process_mode = Node.PROCESS_MODE_DISABLED
	line.set_process(false)
	var world := _scene.get_node("GaiaSphere")
	var off: Vector3 = world.call(&"origin_offset")
	var mid: Vector2 = line.get("_middle")
	var reach := float(line.get("_reach"))
	for w in line.watchers:
		w.always = true
		w.set_process(false)
	var spots := [Vector2(0, 0), Vector2(300, -500), Vector2(-700, 200), Vector2(500, 800), Vector2(-200, -900)]
	for s: Vector2 in spots:
		var rel := s.limit_length(reach * 0.9)
		var at := Vector3(mid.x + rel.x - off.x, 0.0, mid.y + rel.y - off.z)
		at.y = float(world.call(&"height_at", at, 0.0))
		explorer.global_position = at
		# (Day, then night falls.)
		line.set("_was_night", false)
		line.band = (line.band + 3) % maxi(int(line.get("_bands")), 1)
		line._process(0.0)
		var start := line.front
		print("watchers come: (trying %s)" % rel)
		var nearest := INF
		var when := -1.0
		var secs := 0.0
		while secs < 16.0 * 60.0:
			line._process(3.0)
			secs += 3.0
			for w in line.watchers:
				var d := Vector2(w.post.x - at.x, w.post.z - at.z).length()
				if d < nearest:
					nearest = d
					when = secs
		_check("from (%d, %d)" % [int(rel.x), int(rel.y)], nearest < 45.0,
				"(came up %d m off; nearest %.0f m, %.1f min into the night)" % [int(absf(start - rel.y)), nearest, when / 60.0])
	print("watchers come: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(_fails)
	return true
