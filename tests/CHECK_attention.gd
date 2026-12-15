extends SceneTree

# THE WATCHER'S ATTENTION (SCRIPT_watchers.gd): what is done to the island
# leaves heat where it was done, building more than felling; the Watcher goes
# slower past it and its light is drawn to it; and it cools.
#
#   godot --headless --path . --script res://tests/CHECK_attention.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("attention: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_d: float) -> bool:
	var body := Node3D.new()
	body.name = "Explorer"
	root.add_child(body)
	var line := Watchers.new()
	line.count = 0
	root.add_child(line)
	# (No island here: its round set up by hand. A lane down the middle.)
	line.set("_reach", 1000.0)
	line.set("_bands", 11)
	line.band = 5
	line.front = 0.0
	line.pace = 20.0
	var lane_x := float(line.call(&"_lane", 5, 0))
	_check("nothing done, it goes at its pace and looks nowhere special", line.lingering() == 1.0 and line.hot_spot(Vector3(lane_x, 0, 0)) == null)
	# Three trees felled, against three pieces built.
	body.global_position = Vector3(lane_x + 30.0, 0, 20.0)
	for i in 3:
		Watchers.disturb(Watchers.FELLED)
	var felled := line.heat_near(Vector2(lane_x, 0), 110.0)
	var felled_pace := line.lingering()
	line.heat.clear()
	for i in 3:
		Watchers.disturb(Watchers.BUILT)
	var built := line.heat_near(Vector2(lane_x, 0), 110.0)
	var built_pace := line.lingering()
	_check("building is hotter than felling", built > felled * 2.5 and felled > 0.0, "(%.1f against %.1f)" % [built, felled])
	_check("  and it lingers longer past it", built_pace < felled_pace and felled_pace < 1.0, "(pace %.2f against %.2f)" % [built_pace, felled_pace])
	# A cabin: its light is drawn there most of the time, from near; not from far.
	for i in 12:
		Watchers.disturb(Watchers.BUILT)
	var drawn := 0
	var close := 0
	for i in 400:
		var hot: Variant = line.hot_spot(Vector3(lane_x, 0, 0))
		if hot is Vector3:
			drawn += 1
			if Vector2(hot.x - body.global_position.x, hot.z - body.global_position.z).length() < 45.0:
				close += 1
	_check("a cabin near its lane draws its light", drawn > 250 and close == drawn, "(%d of 400 looks, %d of them on it)" % [drawn, close])
	_check("  and slows it to near its slowest", line.lingering() < 0.4 and line.lingering() >= line.slowest, "(%.2f)" % line.lingering())
	_check("  but not from the far side of the island", line.hot_spot(Vector3(lane_x + 600.0, 0, 0)) == null)
	line.front = 700.0
	_check("  nor does it linger there", line.lingering() == 1.0)
	line.front = 0.0
	# It cools: half in `cools_days`.
	var before := line.heat_near(Vector2(lane_x, 0), 110.0)
	var day := 2160.0
	var t := 0.0
	while t < line.cools_days * day:
		line.call(&"_cool", 60.0)
		t += 60.0
	var after := line.heat_near(Vector2(lane_x, 0), 110.0)
	_check("half the heat is gone in %d days" % int(line.cools_days), absf(after / before - 0.5) < 0.03, "(%.1f -> %.1f)" % [before, after])
	# Kept in a save.
	var kept := line.saved()
	line.heat.clear()
	line.restore(kept)
	_check("it is kept in a save", absf(line.heat_near(Vector2(lane_x, 0), 110.0) - after) < 0.01)
	print("attention: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
