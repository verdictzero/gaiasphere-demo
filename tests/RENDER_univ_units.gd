extends SceneTree

# THE UNIVERSAL KIT'S NEW EQUIPMENT, LOOKED AT (no island: a floor, daylight):
# a source box, power to a battery unit, on to a pump unit, its water to a
# junction unit and from that to a test article and a tank unit. To renders/univ_units_0.png
# (all of it), _1 (the battery and the pump), _2 (the junction unit and the tank unit).
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_univ_units.gd

var _power: Power
var _n := 0
var _pump: Power.Dev
var _cam: Camera3D


func _initialize() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.55, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(80, 1, 80)
	shape.shape = bs
	body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.36, 0.26)
	bm.material = mat
	floor_mesh.mesh = bm
	body.add_child(floor_mesh)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	_power = Power.new()
	root.add_child(_power)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	root.add_child(_cam)


func _port(dev: Power.Dev, key: String, role: String) -> int:
	for i in dev.sockets.size():
		if String(dev.sockets[i]["medium"]) == key and String(dev.sockets[i]["role"]) == role and dev.sockets[i]["cable"] == null:
			return i
	return -1


func _line(key: String, a: Power.Dev, b: Power.Dev) -> void:
	var line: Power.Line = _power.call(&"_new_cable", key)
	_power.call(&"_plug", line, 0, a, _port(a, key, "out"))
	_power.call(&"_plug", line, 1, b, _port(b, key, "in"))
	var p0: Vector3 = _power.call(&"_end_point", line, 0)
	var p1: Vector3 = _power.call(&"_end_point", line, 1)
	var pts := PackedVector3Array()
	var n := int(p0.distance_to(p1) / Power.SEG) + 6
	for i in n:
		pts.append(p0.lerp(p1, float(i) / float(n - 1)))
	line.pts = pts
	line.old = pts.duplicate()
	_power.call(&"_wake", line)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		var box := _power.set_down("univ_magic", Transform3D(Basis(), Vector3(-9.5, 0, 0)))
		var batt := _power.set_down("univ_battery", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-3.2, 0, 0.3)))
		_pump = _power.set_down("univ_pump", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.6, 0, 0)))
		var junc := _power.set_down("univ_junction", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(3.6, 0, 0)))
		var one := _power.set_down("univ_tank", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(3.6, 0, -3.0)))
		var two := _power.set_down("univ_tank", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(6.6, 0, 0)))
		two.fill = 0.6
		_line("u_power", box, batt)
		_line("u_power", batt, _pump)
		_line("u_water", _pump, junc)
		_line("u_water", junc, one)
		_line("u_water", junc, two)
		# THE FUSION REACTOR, off to one side: its power out to the battery unit,
		# its coolant in from the junction unit, its steam to a tank.
		var reactor := _power.set_down("univ_reactor", Transform3D(Basis(), Vector3(-6.0, 0, -8.0)))
		reactor.on = true
		var steam := _power.set_down("univ_tank", Transform3D(Basis(), Vector3(-1.5, 0, -9.5)))
		_line("u_power", reactor, batt)
		_line("u_water", junc, reactor)
		_line("u_steam", reactor, steam)
		_cam.look_at_from_position(Vector3(0.5, 4.2, 11.5), Vector3(0, 1.3, 0))
	if _n > 3:
		_pump.wet = true
	if _n == 420:
		root.get_texture().get_image().save_png("res://renders/univ_units_0.png")
		_cam.look_at_from_position(Vector3(-1.2, 2.6, 6.0), Vector3(-1.4, 1.5, 0))
	if _n == 430:
		root.get_texture().get_image().save_png("res://renders/univ_units_1.png")
		_cam.fov = 40.0
		_cam.look_at_from_position(Vector3(5.2, 2.6, 5.5), Vector3(5.6, 1.9, 0))
	if _n == 440:
		root.get_texture().get_image().save_png("res://renders/univ_units_2.png")
		_cam.fov = 60.0
		_cam.look_at_from_position(Vector3(-0.5, 5.0, -1.0), Vector3(-6.0, 2.0, -8.0))
	if _n == 450:
		root.get_texture().get_image().save_png("res://renders/univ_units_3.png")
		_cam.fov = 45.0
		_cam.look_at_from_position(Vector3(-9.5, 2.4, -3.0), Vector3(-7.6, 1.3, -6.8))
	if _n == 460:
		root.get_texture().get_image().save_png("res://renders/univ_units_4.png")
		# THE MAGIC REACTOR'S LIGHTNING GLOBE, near, and the whole of it.
		_cam.fov = 50.0
		_cam.look_at_from_position(Vector3(-6.6, 4.1, 0.3), Vector3(-9.5, 3.98, 0))
	if _n == 470:
		root.get_texture().get_image().save_png("res://renders/univ_units_5.png")
		_cam.look_at_from_position(Vector3(-4.0, 3.5, 7.5), Vector3(-9.5, 3.0, 0))
	if _n == 478:
		root.get_texture().get_image().save_png("res://renders/univ_units_6.png")
		# Its core's flare and light, from a dozen metres off, square to the ring.
		_cam.fov = 70.0
		_cam.look_at_from_position(Vector3(-22.0, 2.6, 2.0), Vector3(-9.5, 3.2, 0))
	if _n == 496:
		root.get_texture().get_image().save_png("res://renders/univ_units_7.png")
		return true
	return false
