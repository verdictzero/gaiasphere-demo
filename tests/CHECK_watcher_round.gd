extends SceneTree

# THE WATCHER'S ROUND (SCRIPT_watchers.gd): there is one Watcher; its round
# over every lane of the island takes more than a night and goes on the next
# from where dawn left it; a round begins at different extremes of the island,
# or by the heat when there is enough of it.
#
#   godot --headless --path . --script res://tests/CHECK_watcher_round.gd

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
	print("watcher round: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_d: float) -> bool:
	if _done or Time.get_ticks_msec() - _t0 < 4000:
		return false
	_done = true
	var line := _scene.get_node("Watchers") as Watchers
	line.set_process(false)
	_check("there is one watcher", line.watchers.size() == 1 and get_nodes_in_group(Watcher.GROUP).size() == 1,
			"(%d, %d in the group)" % [line.watchers.size(), get_nodes_in_group(Watcher.GROUP).size()])
	var night := line.night_seconds()
	_check("the night has a length", night > 120.0, "(%.1f minutes)" % (night / 60.0))
	var lanes := int(line.get("_bands"))
	# Many rounds: where each begins, and how long one takes.
	var starts := {}
	var longest := 0.0
	var shortest := INF
	for n in 40:
		line.begin()
		starts[Vector2i(line.band, int(line.heading))] = true
		var t := 0.0
		while not bool(line.get("_round_over")) and t < night * 8.0:
			line.advance(0.25)
			t += 0.25
		longest = maxf(longest, t)
		shortest = minf(shortest, t)
	_check("a round is more than a night's work, and no more than %.1f nights'" % line.nights,
			shortest > night and longest <= night * line.nights,
			"(%d lanes in %.1f to %.1f minutes; a night is %.1f; %.1f m/s)" % [lanes, shortest / 60.0, longest / 60.0, night / 60.0, line.pace])
	_check("it begins at all four extremes", starts.size() == 4, "(%s)" % [starts.keys()])
	for k: Vector2i in starts:
		_check("  a beginning is at an end of the first lane or the last", k.x == 0 or k.x == lanes - 1, "(%s)" % k)
	# DAWN, AND THE NEXT NIGHT: it goes on from where it was.
	line.begin()
	var t2 := 0.0
	while t2 < night * 0.9:
		line.advance(0.25)
		t2 += 0.25
	var was := [line.band, line.front, line.heading, (line.get("_swept") as Dictionary).size()]
	line.call(&"_nightfall")
	_check("the next night it is where dawn left it", line.band == was[0] and is_equal_approx(line.front, was[1]) and line.heading == was[2]
			and (line.get("_swept") as Dictionary).size() == was[3] and was[3] > 0, "(lane %d, %.0f m along, %d lanes done)" % [line.band, line.front, was[3]])
	# (And through the save.)
	var kept: Dictionary = line.saved()
	line.begin()
	line.restore(kept)
	_check("  and through a save", line.band == was[0] and absf(line.front - float(was[1])) < 0.01 and (line.get("_swept") as Dictionary).size() == was[3])
	while not bool(line.get("_round_over")) and t2 < night * 8.0:
		line.advance(0.25)
		t2 += 0.25
	line.call(&"_nightfall")
	_check("a round that is over: a new one the night after", not bool(line.get("_round_over")) and (line.get("_swept") as Dictionary).is_empty())
	# HEAT: it begins by it.
	var mid: Vector2 = line.get("_middle")
	var hot_at := mid + Vector2(120.0, 260.0)
	line.mark(hot_at, 60.0)
	var hot_lane: int = line.lane_of(hot_at.x)
	var by := 0
	var toward := 0
	for n in 300:
		line.begin()
		var off := absi(line.band - hot_lane)
		if off >= 1 and off <= 2:
			by += 1
			if signi(hot_lane - line.band) == line.across and line.front > 0.0 and line.heading < 0.0:
				toward += 1
	_check("on a hot island it mostly begins a lane or two off the heat", by > 220, "(%d of 300; the heat is on lane %d of %d)" % [by, hot_lane, lanes])
	_check("  at the end nearer it, and working toward it", toward >= by - 80 and toward > 200, "(%d of %d)" % [toward, by])
	line.heat.clear()
	line.mark(hot_at, 1.0)
	by = 0
	for n in 300:
		line.begin()
		if line.band != 0 and line.band != lanes - 1:
			by += 1
	_check("with a little heat, seldom", by < 60, "(%d of 300)" % by)
	print("watcher round: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
