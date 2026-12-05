extends SceneTree

# THE MULTI COOKER (the user: "make this a thing, takes power as an input, cooks
# food"). Used with raw beef in the bag, the beef goes into it (no more than it
# holds); without power it cooks nothing; with power reaching it, it cooks a cut
# every `cooker_seconds` and draws `cooker_kw` while it does; used again, the
# cooked beef is in the bag. What is in it is kept over a save.
#
#   godot --headless --path . --script res://tests/CHECK_cooker.gd

var _power: Power
var _bag: Inventory
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("cooker: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _port(dev: Power.Dev, key: String, role: String) -> int:
	for i in dev.sockets.size():
		if String(dev.sockets[i]["medium"]) == key and String(dev.sockets[i]["role"]) == role and dev.sockets[i]["cable"] == null:
			return i
	return -1


func _line(key: String, a: Power.Dev, b: Power.Dev) -> Power.Line:
	var line: Power.Line = _power.call(&"_new_cable", key)
	_power.call(&"_plug", line, 0, a, _port(a, key, "out"))
	_power.call(&"_plug", line, 1, b, _port(b, key, "in"))
	var p0: Vector3 = _power.call(&"_end_point", line, 0)
	var p1: Vector3 = _power.call(&"_end_point", line, 1)
	line.pts = PackedVector3Array([p0, p0.lerp(p1, 0.5), p1])
	line.old = line.pts.duplicate()
	return line


func _run(seconds: float) -> void:
	for i in int(seconds * 4.0):
		_power.call(&"_univ", 0.25)


func _initialize() -> void:
	_power = Power.new()
	root.add_child(_power)
	_bag = Inventory.new()
	root.add_child(_bag)


func _process(_d: float) -> bool:
	_power.set_process(false)
	_power.set(&"_bag", _bag)
	var box := _power.set_down("univ_magic", Transform3D(Basis(), Vector3(0, 0, -10)))
	var c := _power.set_down("univ_cooker", Transform3D(Basis(), Vector3.ZERO))
	_power.set_process(false)
	_check("it has one input, for power", _port(c, "u_power", "in") >= 0 and _port(c, "u_power", "out") < 0)
	_check("nothing to do with an empty bag", int(_power.call(&"_cooker_takes", c)) == 0)
	_bag.add("beef", 9)
	_power.cooker_use(c)
	_check("used: the raw beef goes in, no more than it holds", c.raw == _power.cooker_holds and _bag.count_of("beef") == 9 - _power.cooker_holds,
			"(%d in it, %d left in the bag)" % [c.raw, _bag.count_of("beef")])
	_run(_power.cooker_seconds * 3.0)
	_check("no power: it cooks nothing, and draws none", c.state == "no power" and c.ready == 0 and c.raw == _power.cooker_holds
			and _power.budget("u_power", [c]).y == 0.0, "(%s)" % c.note)
	_line("u_power", box, c)
	_run(_power.cooker_seconds * 2.0 + 1.0)
	_check("power reaching it: a cut cooked every %.0f s, drawing %.0f kW" % [_power.cooker_seconds, _power.cooker_kw],
			c.state == "cooking" and c.ready == 2 and c.raw == _power.cooker_holds - 2 and is_equal_approx(_power.budget("u_power", [c]).y, _power.cooker_kw),
			"(%d cooked, %d raw)" % [c.ready, c.raw])
	var kept: Dictionary = _power.saved()
	var part: Dictionary = {}
	for p: Dictionary in kept["parts"]:
		if String(p["kind"]) == "univ_cooker":
			part = p
	_check("what is in it is in the save", int(part.get("raw", -1)) == c.raw and int(part.get("ready", -1)) == c.ready)
	_power.cooker_use(c)
	_check("used again: the cooked beef is in the bag, more raw goes in", _bag.count_of("steak") == 2 and c.ready == 0 and c.raw == _power.cooker_holds
			and _bag.count_of("beef") == 1, "(%d cooked in the bag, %d raw in it)" % [_bag.count_of("steak"), c.raw])
	_run(_power.cooker_seconds * float(_power.cooker_holds) + 2.0)
	_check("all of it cooked: ready, drawing nothing", c.state == "ready" and c.raw == 0 and c.ready == _power.cooker_holds
			and _power.budget("u_power", [c]).y == 0.0, "(%s)" % c.note)
	print("cooker: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	return true
