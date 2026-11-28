extends SceneTree

# THE REACTOR, by itself (no island: quick): switched on with water reaching it
# from a tank it stays cool and uses the water up; with none it heats, and at
# its limit it goes up and takes what is near it with it.
#
#   godot --headless --path . --script res://tests/CHECK_reactor.gd

var _power: Power
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("reactor: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _line(a: Power.Dev, sa: int, b: Power.Dev, sb: int, water: bool) -> Power.Line:
	var line: Power.Line = _power.call(&"_new_cable", water)
	_power.call(&"_plug", line, 0, a, sa)
	var p0: Vector3 = _power.call(&"_end_point", line, 0)
	var q: Transform3D = _power.call(&"_socket_world", b, sb)
	var pts := PackedVector3Array()
	for i in 8:
		pts.append(p0.lerp(q.origin + q.basis.x, float(i) / 7.0))
	line.pts = pts
	line.old = pts.duplicate()
	_power.call(&"_plug", line, 1, b, sb)
	return line


func _run(seconds: float) -> void:
	for k in int(seconds * 2.0):
		_power.call(&"_circuits", 0.5)
		_power.call(&"_water", 0.5)


func _initialize() -> void:
	_power = Power.new()
	root.add_child(_power)
	_power.set_process(false)


var _frames := 0


func _process(_d: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	var reactor := _power.set_down("fusion_reactor", Transform3D(Basis(), Vector3.ZERO))
	var tank := _power.set_down("water_tank", Transform3D(Basis(), Vector3(5, 0, 0)))
	var lamp := _power.set_down("light_pole", Transform3D(Basis(), Vector3(0, 0, 6)))
	var far := _power.set_down("junction", Transform3D(Basis(), Vector3(30, 0, 0)))
	var water := 0
	var sockets := 0
	for s: Dictionary in reactor.sockets:
		water += 1 if String(s["medium"]) == "water" else 0
		sockets += 1 if String(s["medium"]) == "power" else 0
	_check("it has four water ports and four sockets", water == 4 and sockets == 4)
	tank.water = 30.0
	var hose := _line(reactor, 0, tank, 1, true)
	_line(reactor, 4, lamp, 3, false)
	_run(5.0)
	_check("switched off: nothing made, cold", reactor.flow == 0.0 and reactor.temp < 25.0, "(%s)" % reactor.state)
	reactor.on = true
	_run(20.0)
	_check("on, with a tank's water reaching it: it makes its power and settles at its running heat",
			reactor.flow == _power.reactor_power and absf(reactor.temp - _power.reactor_runs_at) < 5.0 and tank.water < 12.0,
			"(%s; the tank has %.0f left of 30)" % [reactor.state, tank.water])
	_run(15.0)
	_check("the tank run dry: it heats", tank.water <= 0.01 and reactor.temp > _power.reactor_runs_at + 100.0, "(%s)" % reactor.state)
	reactor.on = false
	_run(40.0)
	_check("switched off: it cools down", reactor.temp < 80.0, "(%s)" % reactor.state)
	reactor.on = true
	var took := 0.0
	while _power.devices.has(reactor) and took < 120.0:
		_run(1.0)
		took += 1.0
	_check("on with no water: it goes up, in under a minute", not _power.devices.has(reactor) and took < 60.0, "(after %.0f s)" % took)
	_check("... taking what was near it, and not what was far", not _power.devices.has(tank) and not _power.devices.has(lamp) and _power.devices.has(far),
			"(%d parts left)" % _power.devices.size())
	_check("... and the hose that was on it lies loose", hose.ends[0].get("dev") == null and hose.ends[1].get("dev") == null)
	print("reactor: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	return true
