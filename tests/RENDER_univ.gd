extends SceneTree

# THE UNIVERSAL KIT, LOOKED AT (no island: a floor, daylight): a source box with
# all four lines run to a test article and on to a second; the first tube most
# of the way full, the second a quarter. To renders/univ_0.png (the row),
# univ_1.png (a plate, its connectors in), univ_2.png (the glass tubes).
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_univ.gd

var _power: Power
var _n := 0
var _box: Power.Dev
var _one: Power.Dev
var _two: Power.Dev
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
	var line: Power.Line = _power.call(&"_new_cable", false, key)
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
		_box = _power.set_down("univ_box", Transform3D(Basis(), Vector3(-3.2, 0, 0)))
		_one = _power.set_down("univ_tube", Transform3D(Basis(), Vector3(0, 0, 0)))
		_two = _power.set_down("univ_tube", Transform3D(Basis(), Vector3(3.2, 0, 0)))
		for key: String in Power.UNIV:
			_line(key, _box, _one)
			_line(key, _one, _two)
		_cam.look_at_from_position(Vector3(0.5, 2.6, 7.5), Vector3(0, 1.6, 0))
	if _n > 3:
		# (Held as full as the picture wants them, whatever the flow says.)
		_one.fill = 0.7
		_two.fill = 0.25
	if _n == 420:
		root.get_texture().get_image().save_png("res://renders/univ_0.png")
		_cam.fov = 30.0
		_cam.look_at_from_position(Vector3(-0.9, 1.0, 1.1), Vector3(-2.55, 0.95, 0.07))
	if _n == 430:
		root.get_texture().get_image().save_png("res://renders/univ_1.png")
		_cam.fov = 34.0
		_cam.look_at_from_position(Vector3(1.6, 4.3, 5.0), Vector3(1.6, 3.7, 0))
	if _n == 440:
		root.get_texture().get_image().save_png("res://renders/univ_2.png")
		return true
	return false
