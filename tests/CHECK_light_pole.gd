extends SceneTree

# THE LIGHT POLE (the user: "set up linked omni light no shadow coordinated with
# the emission channel"). Set down with no power: dark, its lamps' glow (the
# pole's emission) and its light both out, drawing nothing. Power reaching it:
# both come up together (one level: the light's energy and the glow's strength
# in step all the way), the light an omni with no shadows under its head, and
# it draws `pole_kw`; power passes on from its output to a second pole. The
# power gone: both go down together, to out. And it comes back from a save.
#
#   godot --headless --path . --script res://tests/CHECK_light_pole.gd

var _power: Power
var _bag: Inventory
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("light pole: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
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


## The two read off the one level: [light energy, glow strength], each 0..1 of full.
func _read(p: Power.Dev) -> Vector2:
	var lamp: OmniLight3D = p.gun["light"]
	var glow: BaseMaterial3D = p.gun["glow"]
	return Vector2(lamp.light_energy / _power.pole_energy if lamp.visible else 0.0, glow.emission_energy_multiplier / _power.pole_glow)


## A run of `seconds`, a quarter at a time; the most the two were ever apart.
func _run(p: Power.Dev, seconds: float) -> float:
	var apart := 0.0
	for i in int(seconds * 8.0):
		_power.call(&"_univ", 0.125)
		_power.call(&"_univ_show", 0.125)
		var r := _read(p)
		apart = maxf(apart, absf(r.x - r.y))
	return apart


func _initialize() -> void:
	_power = Power.new()
	root.add_child(_power)
	_bag = Inventory.new()
	root.add_child(_bag)


func _process(_d: float) -> bool:
	_power.set_process(false)
	_power.set(&"_bag", _bag)
	var src := _power.set_down("univ_magic", Transform3D(Basis(), Vector3(0, 0, -10)))
	var p := _power.set_down("univ_pole", Transform3D(Basis(), Vector3.ZERO))
	var q := _power.set_down("univ_pole", Transform3D(Basis(), Vector3(0, 0, 12)))
	_power.set_process(false)
	_check("a plate in and a plate out, for power", _port(p, "u_power", "in") >= 0 and _port(p, "u_power", "out") >= 0)
	var lamp: OmniLight3D = p.gun.get("light")
	_check("its light: an omni light with no shadows, under its head", lamp != null and not lamp.shadow_enabled
			and lamp.global_position.y > 4.0 and lamp.global_position.y < 5.5, "(%.2f m up)" % (lamp.global_position.y if lamp != null else -1.0))
	_check("its glow: the pole's own emission, its own to turn", p.gun.get("glow") is BaseMaterial3D and (p.gun["glow"] as BaseMaterial3D).emission_enabled
			and p.gun["glow"] != q.gun["glow"])
	_run(p, 2.0)
	var r := _read(p)
	_check("no power: dark, the light and the glow both out, drawing nothing", p.state == "no power" and r == Vector2.ZERO and not lamp.visible
			and _power.budget("u_power", [p]).y == 0.0)
	_line("u_power", src, p)
	_line("u_power", p, q)
	var apart := _run(p, 2.0)
	r = _read(p)
	_check("power reaching it: both up, to full", p.state == "lit" and r.x > 0.99 and r.y > 0.99 and lamp.visible, "(light %.2f, glow %.2f)" % [r.x, r.y])
	_check("in step all the way (one level for both)", apart < 0.001, "(at most %.4f apart)" % apart)
	_check("drawing its kW", is_equal_approx(_power.budget("u_power", [p]).y, _power.pole_kw))
	_check("power passes on from its output: a second pole lit", q.state == "lit")
	_power.remove(src)
	apart = _run(p, 2.0)
	r = _read(p)
	_check("the power gone: both down together, to out", p.state == "no power" and r == Vector2.ZERO and not lamp.visible and apart < 0.001,
			"(light %.2f, glow %.2f)" % [r.x, r.y])
	var kept: Dictionary = _power.saved()
	var poles := 0
	for part: Dictionary in kept["parts"]:
		poles += 1 if String(part["kind"]) == "univ_pole" else 0
	_check("kept in a save", poles == 2)
	print("light pole: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
