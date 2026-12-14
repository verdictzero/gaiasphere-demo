extends SceneTree

# THE WATCHER'S ROUND (SCRIPT_watchers.gd): there is one Watcher; its round
# over every lane of the island is done within the night; and night by night
# it begins at different extremes of the island.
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
	# Many nights: where each begins, and how long the round takes.
	var starts := {}
	var longest := 0.0
	for n in 40:
		line.begin()
		starts[Vector2i(line.band, int(line.heading))] = true
		var seen := {}
		var t := 0.0
		while seen.size() < lanes and t < night * 3.0:
			seen[line.band] = true
			line.advance(0.25)
			t += 0.25
		# (The last lane too, to its end.)
		var last := line.band
		while line.band == last and t < night * 3.0:
			line.advance(0.25)
			t += 0.25
		longest = maxf(longest, t)
	_check("every lane is gone down within the night", longest <= night,
			"(%d lanes in %.1f minutes of %.1f, at %.1f m/s)" % [lanes, longest / 60.0, night / 60.0, line.pace])
	_check("it begins at all four extremes", starts.size() == 4, "(%s)" % [starts.keys()])
	for k: Vector2i in starts:
		_check("  a beginning is at an end of the first lane or the last", k.x == 0 or k.x == lanes - 1, "(%s)" % k)
	print("watcher round: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
