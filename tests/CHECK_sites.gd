extends SceneTree

# WHAT IS BUILT, AND THE WATCHER AT IT (SCRIPT_watchers.gd): pieces enough
# together are a site; its round brings it near one and it leaves its lane and
# goes over to it; each time it is more concerned, stays longer, comes nearer
# and pries; and left alone it gets used to it.
#
#   godot --headless --path . --script res://tests/CHECK_sites.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("sites: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


## A whole visit: from the moment it comes on the site to when it goes on.
## [seconds it took, the nearest it came to the site].
func _visit(line: Watchers, at: Vector2) -> Array:
	var took := 0.0
	var nearest := INF
	while line.tend(0.1, true) and took < 600.0:
		took += 0.1
		nearest = minf(nearest, (line.call(&"_where") as Vector2).distance_to(at))
	return [took, nearest]


func _process(_d: float) -> bool:
	var body := Node3D.new()
	body.name = "Explorer"
	root.add_child(body)
	var line := Watchers.new()
	line.count = 0
	root.add_child(line)
	line.set("_reach", 1000.0)
	line.set("_bands", 11)
	line.set("_ready_to_go", true)
	line.band = 5
	line.front = -600.0
	line.pace = 20.0
	var lane_x := float(line.call(&"_lane", 5, 0))
	var cabin := Vector3(lane_x + 70.0, 0, 20.0)
	body.global_position = Vector3(lane_x + 800.0, 0, 800.0)
	# Three pieces are not a site; six are.
	for i in 3:
		Watchers.raise(cabin + Vector3(float(i), 0, 0))
	_check("a few pieces are nothing to it", line.sites().is_empty())
	for i in 3:
		Watchers.raise(cabin + Vector3(float(i), 0, 3.0))
	_check("pieces enough together are a site", line.sites().size() == 1 and int(line.sites()[0]["pieces"]) == 6)
	var at: Vector2 = line.sites()[0]["at"]
	# Far down its lane it goes on; come level with the cabin, it goes over.
	_check("far from it, its round goes on", not line.tend(0.1, true))
	line.front = 0.0
	_check("come near it, it leaves its lane for it", line.tend(0.1, true) and line.poking is Vector2i)
	var sq: Vector2i = line.poking
	_check("  and is concerned", is_equal_approx(line.concern_of(sq), line.concern_met))
	var first := _visit(line, at)
	_check("  goes over to it, stands by it, and then goes on", float(first[1]) < 70.0 and float(first[0]) > line.pokes_seconds and line.poking == null, "(%.0f s, to %.0f m)" % first)
	_check("  and not twice in a night", not line.tend(0.1, true))
	# The next night, and the next: more concerned, longer, nearer.
	line.call(&"begin")
	line.band = 5
	line.front = 0.0
	line.tend(0.1, true)
	var second := _visit(line, at)
	for n in 3:
		line.call(&"begin")
		line.band = 5
		line.front = 0.0
		line.tend(0.1, true)
		_visit(line, at)
	line.call(&"begin")
	line.band = 5
	line.front = 0.0
	line.tend(0.1, true)
	var pry := line.prying()
	var sixth := _visit(line, at)
	_check("each night it stays longer", float(second[0]) > float(first[0]) + 3.0 and float(sixth[0]) > float(second[0]) + 12.0, "(%.0f, %.0f, ... %.0f s)" % [first[0], second[0], sixth[0]])
	_check("  and comes nearer", float(sixth[1]) < float(first[1]) - 10.0, "(%.0f m, then %.0f m)" % [first[1], sixth[1]])
	_check("  and pries", pry > 0.4 and pry < 0.7, "(%.2f)" % pry)
	_check("  but no longer than its longest", float(sixth[0]) < line.pokes_longest + 25.0)
	# More built, a light burning, the player seen there: each is more concern.
	var plain := line.concern_of(sq)
	line.call(&"begin")
	line.band = 5
	line.front = 0.0
	Watchers.raise(cabin)
	line.set_lure(&"torch", cabin, Watchers.TORCH)
	line.tend(0.1, true)
	_check("grown and lit, it is the more concerned", is_equal_approx(line.concern_of(sq) - plain, line.concern_met + line.concern_grown + line.concern_lit), "(+%.0f)" % (line.concern_of(sq) - plain))
	var before := line.concern_of(sq)
	line.call(&"_on_saw")
	_check("  and the player seen while it is at it, more again", is_equal_approx(line.concern_of(sq) - before, line.concern_caught))
	line.set_lure(&"torch", null)
	# Its light is on the site while it is there.
	var on := 0
	for i in 200:
		var look: Variant = line.hot_spot(Vector3(lane_x, 0, 0))
		if look is Vector3 and Vector2(look.x, look.z).distance_to(Vector2(cabin.x, cabin.z)) < 40.0:
			on += 1
	_check("its light is on the site", on > 170, "(%d of 200 looks)" % on)
	# Kept in a save; and it gets used to a place left alone.
	var kept := line.saved()
	line.works.clear()
	line.concern.clear()
	line.restore(kept)
	_check("what stands and its concern are kept in a save", line.sites().size() == 1 and is_equal_approx(line.concern_of(sq), float(before) + line.concern_caught))
	var was := line.concern_of(sq)
	var t := 0.0
	while t < line.concern_days * 2160.0:
		line.call(&"_cool", 60.0)
		t += 60.0
	_check("left alone, half its concern is gone in %d days" % int(line.concern_days), absf(line.concern_of(sq) / was - 0.5) < 0.03, "(%.1f -> %.1f)" % [was, line.concern_of(sq)])
	# Taken down, it is no site.
	for i in 7:
		Watchers.raze(cabin)
	_check("taken down again, there is nothing to go to", line.sites().size() == 0 or int(line.sites()[0]["pieces"]) < 6)
	print("sites: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
