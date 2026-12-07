extends SceneTree

# THE CAVE GOES WAY DOWN, AND HAS MORE WAYS IN (the user: "lets make caves MUCH
# more complex, multiple enterances, going WAY deep"). Of the whole system
# (IslandField.cave_system):
#   - there are several ways in, each under the ground within a few metres of
#     its mouth and covered from there on, none on a river or a trail;
#   - it goes at least 150 m below the first mouth;
#   - every passage past the ways in has ground over its roof all along it;
#   - none of it is too steep to walk;
#   - it is all one cave: every passage is reached from the first way in.
#
#   godot --headless --path . --script res://tests/CHECK_cave_deep.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("cave deep: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	var field: IslandField = (load("res://data/ISLANDFIELD_forest_003_r2.tres") as IslandField).duplicate(true)
	field.prepare()
	var ways := field.cave_ways()
	var sys := field.cave_system()
	var mouth := float(field.cave_path()["mouth"])
	_check("there are several ways in", ways.size() >= 4, "(%d)" % ways.size())
	for k in ways.size():
		var w: Dictionary = ways[k]
		var at: PackedVector3Array = w["at"]
		var tall: PackedFloat32Array = w["tall"]
		var along: PackedFloat32Array = w["along"]
		var under := float(w["under"])
		var least := 1e9
		var wet := false
		for i in at.size():
			var s := field.sample(at[i].x, at[i].z)
			wet = wet or bool(s.get("flow", false)) or String(s.get("zone", "")) == "path" or not bool(s.get("on_land", false))
			if along[i] > under + 0.5 and i < at.size() - 3:
				least = minf(least, float(s["height"]) - at[i].y - tall[i])
		_check("way in %d goes under within a few metres, stays under, and is on no river or trail" % (k + 1),
				under > 4.0 and under < 16.0 and least > 1.0 and not wet, "(under from %.1f m in, least cover %.1f m, mouth %+.1f m against the first)" % [under, least, float(w["mouth"]) - mouth])
	var lowest := 1e9
	var length := 0.0
	var thin := ""
	var steep := ""
	var steepest := 0.0
	for pas: Dictionary in sys:
		var at: PackedVector3Array = pas["at"]
		var tall: PackedFloat32Array = pas["tall"]
		var cover := 1e9
		for i in at.size():
			lowest = minf(lowest, at[i].y)
			if i > 0:
				length += at[i].distance_to(at[i - 1])
			if not pas.has("under"):
				var s := field.sample(at[i].x, at[i].z)
				cover = minf(cover, (float(s["height"]) if bool(s.get("on_land", false)) else -1e9) - at[i].y - tall[i])
			# (Its slope over six metres or so of it.)
			var j := mini(i + 6, at.size() - 1)
			var run := Vector2(at[j].x - at[i].x, at[j].z - at[i].z).length()
			if run > 4.0:
				var slope := absf(at[j].y - at[i].y) / run
				if slope > steepest:
					steepest = slope
				# (A way in is as steep as the first has always been: a ramp down its hollow.)
				if slope > (0.6 if pas.has("under") else 0.42) and not steep.contains(String(pas["name"])):
					steep += " %s (%.2f)" % [pas["name"], slope]
		if cover < 3.0:
			thin += " %s (%.1f)" % [pas["name"], cover]
	_check("it goes at least 150 m below the first mouth", mouth - lowest >= 150.0, "(%.0f m; %d passages, %.0f m of them)" % [mouth - lowest, sys.size(), length])
	_check("every passage past the ways in has 3 m and more of ground over its roof", thin == "", thin)
	_check("none of it is too steep to walk", steep == "", "(the steepest %.2f)%s" % [steepest, steep])
	# ALL ONE CAVE: passages that touch are joined; all are reached from the first.
	var reached := {0: true}
	var front := [0]
	while not front.is_empty():
		var n: int = front.pop_back()
		var a_at: PackedVector3Array = sys[n]["at"]
		var a_w: PackedFloat32Array = sys[n]["wide"]
		for m in sys.size():
			if reached.has(m):
				continue
			var b_at: PackedVector3Array = sys[m]["at"]
			var b_w: PackedFloat32Array = sys[m]["wide"]
			var joined := false
			for i in range(0, a_at.size(), 2):
				for j in range(0, b_at.size(), 2):
					if absf(a_at[i].y - b_at[j].y) < 2.5 and Vector2(a_at[i].x - b_at[j].x, a_at[i].z - b_at[j].z).length() < a_w[i] + b_w[j] - 1.0:
						joined = true
						break
				if joined:
					break
			if joined:
				reached[m] = true
				front.append(m)
	var lost := ""
	for m in sys.size():
		if not reached.has(m):
			lost += " " + String(sys[m]["name"])
	_check("it is all one cave", lost == "", "(not reached:%s)" % lost if lost != "" else "")
	_check("a point in a room is in the cave, a point out in the rock is not", field.cave_inside(field.cave_point(310, -30, 78).x, field.cave_point(310, -30, 78).y, field.cave_point(310, -30, 78).z)
			and not field.cave_inside(field.cave_point(310, 60, 78).x, field.cave_point(310, 60, 78).y, field.cave_point(310, 60, 78).z))
	print("cave deep: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
