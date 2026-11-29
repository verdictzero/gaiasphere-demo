extends SceneTree

# THE WATER, by itself (no island: quick): a pump, a filter, a junction and two
# tanks on a floor, given power from a charged battery, the pump told it stands
# in water. One tank is fed through the filter, the other round it.
#
#   godot --headless --path . --script res://tests/CHECK_water.gd

var _power: Power
var _fails := 0
var _step := 0
var _pump: Power.Dev
var _filter: Power.Dev
var _clean: Power.Dev
var _raw: Power.Dev
var _join: Power.Dev
var _battery: Power.Dev
var _hose: Power.Line
var _drank := 0.0


class FakeVitals extends Node:
	var got := 0.0
	func drink(water: float) -> void:
		got += water


func _check(what: String, ok: bool, detail := "") -> void:
	print("water: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	Engine.max_fps = 60
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 1, 60)
	shape.shape = bs
	body.add_child(shape)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	var vitals := FakeVitals.new()
	vitals.name = "Vitals"
	root.add_child(vitals)
	_power = Power.new()
	root.add_child(_power)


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


func _process(_d: float) -> bool:
	_step += 1
	if _step == 3:
		_pump = _power.set_down("water_pump", Transform3D(Basis(), Vector3(0, 0, 0)))
		_filter = _power.set_down("water_filter", Transform3D(Basis(), Vector3(8, 0, 0)))
		_join = _power.set_down("water_junction", Transform3D(Basis(), Vector3(4, 0, 0)))
		_clean = _power.set_down("water_tank", Transform3D(Basis(), Vector3(12, 0, 0)))
		_raw = _power.set_down("water_tank", Transform3D(Basis(), Vector3(4, 0, 5)))
		_battery = _power.set_down("battery", Transform3D(Basis(), Vector3(4, 0, -5)), _power.capacity())
		_check("a pump has one water port and two sockets; a junction four ports", _pump.sockets.size() == 3 and String(_pump.sockets[0]["medium"]) == "water"
				and String(_pump.sockets[1]["medium"]) == "power" and _join.sockets.size() == 4)
		_pump.wet = true
		# Power: battery -> pump -> filter (through the pump's other socket).
		_line(_battery, 0, _pump, 1, false)
		_line(_pump, 2, _filter, 2, false)
	if _step == 80:
		_check("powered and in the water with no hose: it shoots water out", _pump.spray != null and _pump.spray.emitting, "(%s)" % _pump.state)
		# Water: pump -> junction; junction -> filter -> the clean tank; junction -> the raw tank.
		_line(_pump, 0, _join, 1, true)
		_line(_join, 0, _filter, 1, true)
		_line(_filter, 0, _clean, 1, true)
		_hose = _line(_join, 2, _raw, 0, true)
	if _step == 400:
		_check("with hoses on: no longer shooting out", not _pump.spray.emitting, "(%s)" % _pump.state)
		_check("both tanks fill", _clean.water > 1.0 and _raw.water > 1.0, "(%.1f and %.1f)" % [_clean.water, _raw.water])
		_check("through the powered filter: filtered; round it: not", _clean.clean > _clean.water * 0.99 and _raw.clean < 0.01,
				"(%s / %s)" % [_clean.state, _raw.state])
		var vitals := root.get_node("Vitals")
		_power.drink(_clean)
		var good := float(vitals.get("got"))
		_power.drink(_raw)
		var poor := float(vitals.get("got")) - good
		_check("a drink of filtered water does more than one of unfiltered", good > poor * 2.0 and poor > 0.0, "(%.0f against %.0f)" % [good, poor])
		# A plug's kind: a hose's will not go in a socket.
		var cam := Camera3D.new()
		root.add_child(cam)
		cam.make_current()
		# The raw tank's hose pulled out of the tank: the pump pours out of it.
		_power.call(&"_take_up", _hose, 1)
		_power.drop()
		_drank = _clean.water
	if _step == 520:
		_check("a hose with a loose end: the water is lost out of it (no jet is shown) and no tank fills",
				(_hose.spray == null or not _hose.spray.emitting) and absf(_clean.water - _drank) < 0.01, "(%s)" % _pump.state)
		_power.coil(_hose)
		_pump.on = false
		_drank = _clean.water
	if _step == 580:
		_check("switched off: the pump pumps nothing and draws nothing", absf(_clean.water - _drank) < 0.01 and _pump.flow == 0.0, "(%s)" % _pump.state)
		_pump.on = true
		_pump.wet = false
		_drank = _clean.water
	if _step == 640:
		_check("out of the water: nothing pumped, no power drawn", absf(_clean.water - _drank) < 0.01 and _pump.flow == 0.0, "(%s)" % _pump.state)
		var saved := _power.saved()
		_power.restore(saved)
		var tanks := 0
		var hoses := 0
		for dev: Power.Dev in _power.devices:
			if dev.kind == "water_tank" and dev.water > 0.1:
				tanks += 1
		for line: Power.Line in _power.cables:
			if line.water:
				hoses += 1
		_check("saved and loaded: the tanks' water and the hoses", tanks == 2 and hoses == 3, "(%d tanks with water, %d hoses)" % [tanks, hoses])
		print("water: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
		return true
	return false
