extends SceneTree

# THE WATER PARTS, LOOKED AT (no island: a floor, a light): a pump, a junction, a
# filter and two tanks hosed together and powered, the meters up for a tank; then
# the pump with its hose off, shooting water. To renders/water_0.png, water_1.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_water.gd

var _power: Power
var _cam: Camera3D
var _n := 0
var _pump: Power.Dev
var _first: Power.Line


func _initialize() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 1, 60)
	shape.shape = bs
	body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.42, 0.3)
	bm.material = mat
	floor_mesh.mesh = bm
	body.add_child(floor_mesh)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	var me := Node3D.new()
	me.name = "Explorer"
	root.add_child(me)
	me.global_position = Vector3(3, 0, 6.5)
	_power = Power.new()
	_power.explorer_path = NodePath("../Explorer")
	root.add_child(_power)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.global_position = Vector3(2.5, 2.3, 7.5)
	_cam.look_at(Vector3(3.2, 1.0, 0.0))
	_cam.make_current()


func _line(a: Power.Dev, sa: int, b: Power.Dev, sb: int, water: bool) -> Power.Line:
	var line: Power.Line = _power.call(&"_new_cable", water)
	_power.call(&"_plug", line, 0, a, sa)
	var p0: Vector3 = _power.call(&"_end_point", line, 0)
	var q: Transform3D = _power.call(&"_socket_world", b, sb)
	var p1 := q.origin + q.basis.x * 0.8
	var n := int(ceil(p0.distance_to(p1) * 1.25 / Power.SEG)) + 3
	var pts := PackedVector3Array()
	for i in n:
		pts.append(p0.lerp(p1, float(i) / float(n - 1)) + Vector3(0, 0.3 * sin(PI * float(i) / float(n - 1)), 0))
	line.pts = pts
	line.old = pts.duplicate()
	_power.call(&"_plug", line, 1, b, sb)
	return line


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		_pump = _power.set_down("water_pump", Transform3D(Basis(), Vector3(0, 0, 0)))
		var join := _power.set_down("water_junction", Transform3D(Basis(), Vector3(2.6, 0, 0)))
		var filter := _power.set_down("water_filter", Transform3D(Basis(), Vector3(5.2, 0, 0)))
		var clean := _power.set_down("water_tank", Transform3D(Basis(), Vector3(7.8, 0, 0)))
		var raw := _power.set_down("water_tank", Transform3D(Basis(), Vector3(2.6, 0, -3.0)))
		var battery := _power.set_down("battery", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.5, 0, 3.0)), _power.capacity())
		_pump.wet = true
		clean.water = 62.0
		clean.clean = 62.0
		raw.water = 30.0
		_line(battery, 0, _pump, 1, false)
		_line(battery, 1, filter, 2, false)
		_first = _line(_pump, 0, join, 1, true)
		_line(join, 0, filter, 1, true)
		_line(filter, 0, clean, 1, true)
		_line(join, 3, raw, 0, true)
	if _n == 420:
		root.get_viewport().get_texture().get_image().save_png("res://renders/water_0.png")
		return true
	if _n == 99999:
		root.get_viewport().get_texture().get_image().save_png("res://renders/water_0.png")
		_power.coil(_first)
		_cam.global_position = Vector3(1.2, 1.6, 4.0)
		_cam.look_at(Vector3(1.2, 0.7, 0.0))
	if _n == 560:
		root.get_viewport().get_texture().get_image().save_png("res://renders/water_1.png")
		return true
	return false
