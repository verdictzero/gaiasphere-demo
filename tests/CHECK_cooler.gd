extends SceneTree

# THE COOLING UNIT (the user: "steam goes to this, and water is returned from
# this, you have to hook one of these up to a reactor to actually have it cool,
# it uses water up, only returns a small amount, you can chain them together").
# A fusion reactor with water from a magic reactor and no cooling unit
# overheats; with one on its steam it runs hot; with a second chained after the
# first it runs cooler; the units give water back, a little. Then the reactor
# fed only by its own units' water: it does not start itself, it overheats.
#
#   godot --headless --path . --script res://tests/CHECK_cooler.gd

var _power: Power
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("cooler: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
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
	for i in int(seconds * 2.0):
		_power.call(&"_univ", 0.5)


func _initialize() -> void:
	_power = Power.new()
	root.add_child(_power)


func _process(_d: float) -> bool:
	_power.set_process(false)
	var box := _power.set_down("univ_magic", Transform3D(Basis(), Vector3(0, 0, -10)))
	var r := _power.set_down("univ_reactor", Transform3D(Basis(), Vector3.ZERO))
	var one := _power.set_down("univ_cooler", Transform3D(Basis(), Vector3(8, 0, 0)))
	var two := _power.set_down("univ_cooler", Transform3D(Basis(), Vector3(14, 0, 0)))
	_power.set_process(false)
	var water := _line("u_water", box, r)
	r.on = true
	_run(4.0)
	_check("water alone: no cooling unit, it overheats", r.state == "overheating" and r.cooling == 0 and r.note.contains("cooling unit"), "(%s)" % r.note)
	r.temp = 20.0
	_line("u_steam", r, one)
	_run(40.0)
	_check("one unit on its steam: it runs, hot", r.state == "running" and r.cooling == 1 and is_equal_approx(r.temp, _power.reactor_one_cooler), "(%d°)" % int(r.temp))
	_check("... the unit condensing, giving a little water back", one.state == "condensing" and is_equal_approx(_power.budget("u_water", [one]).x, _power.cooler_returns)
			and _power.cooler_returns < _power.fusion_coolant)
	_check("the second, unchained, is idle", two.state == "idle")
	_line("u_steam", one, two)
	_run(20.0)
	var two_at := _power.reactor_runs_at + (_power.reactor_one_cooler - _power.reactor_runs_at) * _power.cooler_keeps
	_check("a second chained after the first: both condensing, and it runs cooler", two.state == "condensing" and r.cooling == 2
			and is_equal_approx(r.temp, two_at) and two_at < _power.reactor_one_cooler, "(%d°)" % int(r.temp))
	# Only its own units' water back into it: a loop with nothing coming in.
	_line("u_water", two, r)
	_power.coil(water)
	_run(4.0)
	_check("its outside water cut, the units' own water does not keep it going", r.state == "overheating" and one.state == "idle", "(%s)" % r.note)
	print("cooler: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	return true
