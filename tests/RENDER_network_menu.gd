extends SceneTree

# THE SYSTEMS INTERCONNECTIVITY SCREEN AND A PUMP'S METERS, by themselves (no
# island): a small plant of the universal kit (a magic reactor feeding a battery
# unit, a pump unit stood in "water", a junction unit, two tanks, a fusion
# reactor with its coolant and its steam, one loose line), the screen with every
# layer and with power alone, and the pump's meters.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_network_menu.gd

var _power: Power
var _cam: Camera3D
var _n := 0
var _pump: Power.Dev


func _initialize() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.55, 0.7)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0, -0.5, 0)
	world.add_child(ground)
	var me := Node3D.new()
	me.name = "Explorer"
	world.add_child(me)
	me.position = Vector3(2.0, 0, 6.0)
	_power = Power.new()
	_power.name = "Power"
	world.add_child(_power)
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.current = true


func _port(dev: Power.Dev, key: String, role: String) -> int:
	for i in dev.sockets.size():
		if String(dev.sockets[i]["medium"]) == key and String(dev.sockets[i]["role"]) == role and dev.sockets[i]["cable"] == null:
			return i
	return -1


func _line(key: String, a: Power.Dev, b: Power.Dev) -> Power.Line:
	var line: Power.Line = _power.call(&"_new_cable", key)
	if _port(a, key, "out") < 0 or (b != null and _port(b, key, "in") < 0):
		push_warning("no free %s port for this line" % key)
	_power.call(&"_plug", line, 0, a, _port(a, key, "out"))
	if b != null:
		_power.call(&"_plug", line, 1, b, _port(b, key, "in"))
	var p0: Vector3 = _power.call(&"_end_point", line, 0)
	var p1: Vector3 = _power.call(&"_end_point", line, 1) if b != null else p0 + Vector3(4, 0, 3)
	if b == null:
		line.ends[1] = {"at": Transform3D(Basis(), p1)}
	line.pts = PackedVector3Array([p0, p0.lerp(p1, 0.5), p1])
	line.old = line.pts.duplicate()
	return line


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		var magic := _power.set_down("univ_magic", Transform3D(Basis(), Vector3(-14, 0, 0)))
		var batt := _power.set_down("univ_battery", Transform3D(Basis(), Vector3(-6, 0, 0)))
		_pump = _power.set_down("univ_pump", Transform3D(Basis(), Vector3(0, 0, 0)))
		_pump.wet = true
		_pump.depth = 1.6
		var junc := _power.set_down("univ_junction", Transform3D(Basis(), Vector3(6, 0, 0)))
		var t1 := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(12, 0, -5)))
		var t2 := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(12, 0, 5)))
		var fusion := _power.set_down("univ_reactor", Transform3D(Basis(), Vector3(6, 0, 14)))
		fusion.on = true
		var vent := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(16, 0, 18)))
		_power.set_process(false)
		_line("u_power", magic, batt)
		_line("u_power", batt, _pump)
		_line("u_water", _pump, junc)
		_line("u_water", junc, t1)
		_line("u_water", junc, t2)
		_line("u_water", junc, fusion)
		_line("u_steam", fusion, vent)
		_line("u_waste", fusion, null)
		# SEVERAL BETWEEN THE SAME TWO: the magic reactor to a junction unit by
		# all four kinds (a junction unit has one plate in, so one of each); and
		# to the fusion reactor (four plates in) by two power lines and two water.
		var hub := _power.set_down("univ_junction", Transform3D(Basis(), Vector3(-14, 0, 14)))
		for kind: String in ["u_power", "u_water", "u_steam", "u_waste"]:
			_line(kind, magic, hub)
		for kind: String in ["u_power", "u_power", "u_water", "u_water"]:
			_line(kind, magic, fusion)
		# A part plugged into itself: the steam tank's water out to its own water in.
		_line("u_water", vent, vent)
		for i in 30:
			_power.call(&"_univ", 0.5)
		_power.set_process(true)
		var menu := _power.get_node("NetworkMenu") as NetworkMenu
		menu.set_open(true)
	if _n == 12:
		root.get_texture().get_image().save_png("res://renders/network_all.png")
		(_power.get_node("NetworkMenu") as NetworkMenu).set("_layer", 1)
	if _n == 20:
		root.get_texture().get_image().save_png("res://renders/network_power.png")
		# Zoomed in at the fusion reactor, two and a half times, by the wheel's own
		# way (about a point), and panned a little.
		var menu := _power.get_node("NetworkMenu") as NetworkMenu
		menu.set("_layer", 0)
		var view := menu.get("_map_view") as Control
		menu.call(&"_zoom_at", view.size * Vector2(0.62, 0.8), 2.5)
		menu.set("_pan", menu.get("_pan") + Vector2(-40, 0))
	if _n == 26:
		root.get_texture().get_image().save_png("res://renders/network_zoom.png")
	if _n == 27:
		(_power.get_node("NetworkMenu") as NetworkMenu).set_open(false)
		_cam.look_at_from_position(Vector3(1.5, 2.6, 4.8), Vector3(0, 1.2, 0))
		(_power.get_node("../Explorer") as Node3D).position = Vector3(1.0, 0, 2.0)
	if _n == 36:
		root.get_texture().get_image().save_png("res://renders/network_pump_meters.png")
		return true
	return false
