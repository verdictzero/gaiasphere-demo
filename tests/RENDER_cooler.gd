extends SceneTree

# TWO COOLING UNITS chained on a running fusion reactor's steam, vapour off
# their tops; from two sides. Pictures to
# user://cooler_<n>.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_cooler.gd

var _n := 0
var _cam: Camera3D
var _power: Power


func _initialize() -> void:
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.65, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.62)
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	root.add_child(ground)
	_power = Power.new()
	root.add_child(_power)


func _line(key: String, a: Power.Dev, b: Power.Dev) -> void:
	var line: Power.Line = _power.call(&"_new_cable", key)
	for e in 2:
		var dev: Power.Dev = [a, b][e]
		for i in dev.sockets.size():
			if String(dev.sockets[i]["medium"]) == key and String(dev.sockets[i]["role"]) == ["out", "in"][e] and dev.sockets[i]["cable"] == null:
				_power.call(&"_plug", line, e, dev, i)
				break
	var p0: Vector3 = _power.call(&"_end_point", line, 0)
	var p1: Vector3 = _power.call(&"_end_point", line, 1)
	var pts := PackedVector3Array()
	for k in 12:
		pts.append(p0.lerp(p1, k / 11.0))
	line.pts = pts
	line.old = pts.duplicate()


func _process(_d: float) -> bool:
	_n += 1
	match _n:
		2:
			# (A fusion reactor, water to it from a magic reactor, its steam to two
			# cooling units chained.)
			var box := _power.set_down("univ_magic", Transform3D(Basis(), Vector3(-7, 0, 0)))
			var r := _power.set_down("univ_reactor", Transform3D.IDENTITY)
			var one := _power.set_down("univ_cooler", Transform3D(Basis(), Vector3(6, 0, 2)))
			var two := _power.set_down("univ_cooler", Transform3D(Basis(), Vector3(11, 0, 2)))
			_line("u_water", box, r)
			_line("u_steam", r, one)
			_line("u_steam", one, two)
			r.on = true
			_cam.position = Vector3(2, 6, 15)
			_cam.look_at(Vector3(4, 1.6, 0))
		200:
			root.get_texture().get_image().save_png("user://cooler_0.png")
			_cam.position = Vector3(16, 3.5, 7)
			_cam.look_at(Vector3(8, 2.2, 1))
		206:
			root.get_texture().get_image().save_png("user://cooler_1.png")
			return true
	return false
