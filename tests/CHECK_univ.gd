extends SceneTree

# THE UNIVERSAL CONNECTOR KIT, by itself (no island: quick). A magic reactor
# (the source of all four), and two tank units in a row after it. What is
# checked: each plate's four ports; a connector goes only in its own port;
# water from it fills the first tank and, passed on, the second; steam passes
# through too; with the water line taken off the first feeds the second.
# Then the new equipment, the fusion reactor, and the remove button.
#
#   godot --headless --path . --script res://tests/CHECK_univ.gd

var _power: Power
var _box: Power.Dev
var _one: Power.Dev
var _two: Power.Dev
var _water: Power.Line
var _step := 0
var _fails := 0
var _last: Power.Dev


func _check(what: String, ok: bool, detail := "") -> void:
	print("univ: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	Engine.max_fps = 60
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(80, 1, 80)
	shape.shape = bs
	body.add_child(shape)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	_power = Power.new()
	root.add_child(_power)


## The port of `dev` for `key` on its first plate of that `role`.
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


## THE NEW EQUIPMENT: box -> battery unit -> pump unit -> junction unit -> an
## article off each of two of its outputs.
func _new_parts() -> void:
	_power.restore({"devices": [], "cables": []})
	var box := _power.set_down("univ_magic", Transform3D(Basis(), Vector3.ZERO))
	var batt := _power.set_down("univ_battery", Transform3D(Basis(), Vector3(5, 0, 0)))
	var pump := _power.set_down("univ_pump", Transform3D(Basis(), Vector3(10, 0, 0)))
	var junc := _power.set_down("univ_junction", Transform3D(Basis(), Vector3(15, 0, 0)))
	var one := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(20, 0, 0)))
	var two := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(20, 0, 5)))
	_power.set_process(false)
	var outs := 0
	for s: Dictionary in junc.sockets:
		outs += 1 if String(s["role"]) == "out" else 0
	_check("a pump unit and a battery unit have one plate in and one out, a junction unit one in and three out",
			pump.sockets.size() == 8 and batt.sockets.size() == 8 and junc.sockets.size() == 16 and outs == 12)
	# Every port is outside its part's body and over the ground.
	var clear := true
	for dev: Power.Dev in [pump, batt, junc]:
		for i in dev.sockets.size():
			var at: Transform3D = _power.call(&"_socket_world", dev, i)
			var off := at.origin - dev.node.global_position
			clear = clear and off.y > 1.2 and off.y < 1.8 and Vector2(off.x, off.z).length() > 0.55
	_check("their ports are on their plates, a metre and a half up", clear)
	var feed := _line("u_power", box, batt)
	_line("u_power", batt, pump)
	_line("u_water", pump, junc)
	_line("u_water", junc, one)
	_line("u_water", junc, two)
	_run(4.0)
	_check("the pump unit has power (through the battery unit) but stands dry: no water", pump.state == "dry" and not junc.has.has("u_water") and one.fill == 0.0, "(%s)" % pump.state)
	pump.wet = true
	_run(4.0)
	_check("standing in water it pumps: water through the junction unit to both tanks", pump.state == "pumping" and junc.has.has("u_water")
			and one.fill > 0.08 and two.fill > 0.08, "(%.2f and %.2f)" % [one.fill, two.fill])
	_check("and the battery unit is charging", batt.state == "charging" and batt.fill > 0.05, "(%s)" % batt.note)
	var held := batt.fill
	_power.coil(feed)
	_run(4.0)
	_check("the power off the battery unit: it runs the pump from what it holds", pump.state == "pumping" and batt.state == "giving" and batt.fill < held, "(%s)" % batt.note)
	batt.on = false
	_run(1.0)
	_check("switched off it gives nothing: the pump stops", pump.state == "no power" and batt.state == "off")
	batt.on = true
	pump.on = false
	_run(1.0)
	_check("the pump switched off does not pump", pump.state == "off" and not junc.has.has("u_water"))
	pump.on = true
	_run(400.0)
	_check("and the battery unit runs out in the end", batt.fill == 0.0 and pump.state == "no power" and batt.state == "empty", "(%s)" % batt.note)
	# THE TANK UNIT: filled from the box, then left to feed an article by itself.
	var tank := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(0, 0, 8)))
	var last := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(5, 0, 8)))
	_power.set_process(false)
	var supply := _line("u_water", box, tank)
	_line("u_water", tank, last)
	_run(10.0)
	_check("a tank unit with water reaching it fills, and passes it on", tank.state == "filling" and tank.fill > 0.25 and last.fill > 0.25, "(%s)" % tank.note)
	_power.coil(supply)
	_run(6.0)
	_check("its supply taken off, it feeds the next tank from what it holds", tank.state == "draining" and last.has.has("u_water"), "(%s)" % tank.note)
	_run(60.0)
	_check("until it is empty", tank.fill == 0.0 and not last.has.has("u_water") and tank.state == "empty")
	_last = last
	_reactor()


## THE FUSION REACTOR: a plate in and a plate out on each side; set down off;
## on, power from its outputs; with water reaching it, steam and waste too.
func _reactor() -> void:
	# (Far from the rest: it is made to go up below, and takes what is near with it.)
	var r := _power.set_down("univ_reactor", Transform3D(Basis(), Vector3(-112, 0, 0)))
	var cell := _power.set_down("univ_battery", Transform3D(Basis(), Vector3(-112, 0, 8)))
	var store := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(-112, 0, -8)))
	var vent := _power.set_down("univ_cooler", Transform3D(Basis(), Vector3(-118, 0, 0)))
	_power.set_process(false)
	var outs := 0
	for sock: Dictionary in r.sockets:
		outs += 1 if String(sock["role"]) == "out" else 0
	_check("a fusion reactor has eight plates, four of them outputs", r.sockets.size() == 32 and outs == 16, "(%d, %d out)" % [r.sockets.size(), outs])
	var clear := true
	for i in r.sockets.size():
		var at: Transform3D = _power.call(&"_socket_world", r, i)
		var off := at.origin - r.node.global_position
		clear = clear and off.y > 1.0 and off.y < 1.5 and Vector2(off.x, off.z).length() > 1.5
	_check("its ports are on its plates, at its sides, a metre and a quarter up", clear)
	_line("u_power", r, cell)
	_line("u_steam", r, vent)
	_run(2.0)
	_check("set down off: it gives nothing", r.state == "off" and not cell.has.has("u_power"))
	r.on = true
	_run(2.0)
	_check("switched on, power from it charges a battery unit", r.state == "overheating" and cell.has.has("u_power") and cell.state == "charging", "(%s)" % r.note)
	_check("with no water reaching it, no steam", not vent.has.has("u_steam"))
	var box := _power.set_down("univ_magic", Transform3D(Basis(), Vector3(-112, 0, -16)))
	_power.set_process(false)
	_line("u_water", box, store)
	_line("u_water", store, r)
	_run(2.0)
	_check("with water reaching it (through a tank), steam as well, into a cooling unit: it runs", r.state == "running" and vent.has.has("u_steam")
			and vent.state == "condensing" and r.cooling == 1, "(%s)" % r.note)
	# OVERHEATING: with its coolant cut off it heats, and goes up.
	_run(30.0)
	_check("cooled by one unit, it runs hot", r.state == "running" and is_equal_approx(r.temp, _power.reactor_one_cooler), "(%d°)" % int(r.temp))
	for sock: Dictionary in r.sockets:
		if sock["cable"] != null and (sock["cable"] as Power.Line).kind == "u_water":
			_power.coil(sock["cable"])
			break
	_run(10.0)
	_check("its coolant cut off, it overheats", r.state == "overheating" and r.temp > 800.0, "(%s)" % r.note)
	_run(30.0)
	_check("and it explodes: gone", not _power.devices.has(r) and r.node.has_meta(&"gone_up"), "(%d°)" % int(r.temp))


func _removing() -> void:
	# THE REMOVE BUTTON: looked at from a few metres, a line goes, then a part.
	var lines := _power.cables.size()
	var parts := _power.devices.size()
	var hose: Power.Line = _power.cables[_power.cables.size() - 1]
	var on_it := hose.pts[1]
	hose.box = AABB(on_it, Vector3.ZERO).grow(3.0)
	_check("the remove button on a line takes the line up", _power.remove_at(on_it + Vector3(0, 2, 2), Vector3(0, -2, -2)) and _power.cables.size() == lines - 1)
	var body := _last.node.global_position + Vector3(0, 0.6, 0)
	_check("and on a part takes the part", _power.remove_at(body + Vector3(0, 1, 4), Vector3(0, -1, -4)) and _power.devices.size() == parts - 1 and not _power.devices.has(_last))
	_check("and on nothing does nothing", not _power.remove_at(Vector3(40, 3, 40), Vector3(0, 1, 0)))


func _process(_d: float) -> bool:
	_step += 1
	# (The remove button's ray wants the parts' bodies in the physics: some frames on.)
	if _step == 12:
		_removing()
		print("univ: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
		return true
	if _step != 3:
		return false
	_box = _power.set_down("univ_magic", Transform3D(Basis(), Vector3.ZERO))
	_one = _power.set_down("univ_tank", Transform3D(Basis(), Vector3(4, 0, 0)))
	_two = _power.set_down("univ_tank", Transform3D(Basis(), Vector3(8, 0, 0)))
	_power.set_process(false)
	var outs := 0
	for s: Dictionary in _box.sockets:
		outs += 1 if String(s["role"]) == "out" else 0
	_check("the magic reactor has eight plates of four ports, four of them outputs; a tank one in and one out",
			_box.sockets.size() == 32 and outs == 16 and _one.sockets.size() == 8, "(%d ports, %d out)" % [_box.sockets.size(), outs])
	# A connector in a port that is not its own: it does not go.
	var steam: Power.Line = _power.call(&"_new_cable", "u_steam")
	_power.call(&"_plug", steam, 0, _box, _port(_box, "u_water", "out"))
	_check("a steam connector does not go in the water port",
			steam.ends[0].get("dev") == null and int(_power.call(&"_in_use", _box)) == 0)
	_power.coil(steam)
	_run(2.0)
	_check("nothing plugged in: the tanks are empty, nothing reaches them", _one.fill == 0.0 and _one.has.is_empty(), "(%s)" % _one.note)
	_water = _line("u_water", _box, _one)
	_line("u_water", _one, _two)
	_line("u_steam", _box, _one)
	_run(4.0)
	_check("water from the magic reactor: the first tank is filling, and so (passed on) is the second",
			_one.fill > 0.08 and _two.fill > 0.08 and _one.state == "filling", "(%.2f and %.2f; %s)" % [_one.fill, _two.fill, _one.note])
	_check("steam reaches the first and is not passed where there is no line for it", _one.has.has("u_steam") and not _two.has.has("u_steam"))
	_run(40.0)
	_check("and they fill to the top and stop", _one.fill == 1.0 and _two.fill == 1.0 and _one.state == "full", "(%s)" % _one.state)
	_power.coil(_water)
	_run(4.0)
	_check("the water line off the magic reactor: the first tank drains into the second, which holds", _one.fill < 0.99 and _one.state == "draining"
			and not _one.has.has("u_water") and _two.has.has("u_water") and _two.fill == 1.0, "(%.2f and %.2f)" % [_one.fill, _two.fill])
	_run(100.0)
	_check("until the first is empty", _one.fill == 0.0 and _one.state == "empty" and not _two.has.has("u_water"))
	# Saved and put back: the parts, the lines and what they are.
	_one.fill = 0.4
	var kept := _power.saved()
	_power.restore(kept)
	var kinds := {}
	for line: Power.Line in _power.cables:
		kinds[line.kind] = int(kinds.get(line.kind, 0)) + 1
	_check("saved and put back: three parts, a water line and a steam line as they were, the tank as full as it was",
			_power.devices.size() == 3 and int(kinds.get("u_water", 0)) == 1 and int(kinds.get("u_steam", 0)) == 1
			and is_equal_approx((_power.devices[1] as Power.Dev).fill, 0.4), "(%s)" % kinds)
	_new_parts()
	return false
