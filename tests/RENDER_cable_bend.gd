extends SceneTree

# A LINE THAT HAS TO GO BACK THE WAY ITS PORT FACES: a junction unit, a power
# line plugged into its port facing -X, and the line's other end laid on the
# ground round behind the unit on its +X side, so the line must turn right round
# at the plug. Let settle, then seen close. With `--off`, Power.bend_limit off
# (as it was). To renders/cable_bend_on.png or cable_bend_off.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_cable_bend.gd [-- --off]

var _power: Power
var _cam: Camera3D
var _n := 0
var _off := false
var _line: Power.Line


func _initialize() -> void:
	_off = "--off" in OS.get_cmdline_user_args()
	Power.bend_limit = not _off
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.55, 0.7)
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.environment.ambient_light_energy = 0.5
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 40, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	ground.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0, 0.5, 0)
	ground.add_child(floor_mesh)
	ground.position = Vector3(0, -0.5, 0)
	world.add_child(ground)
	var flat := Node3D.new()
	flat.name = "GaiaSphere"
	flat.set_script(load("res://tests/support/flat_world.gd"))
	world.add_child(flat)
	_power = Power.new()
	world.add_child(_power)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	world.add_child(_cam)
	_cam.current = true


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		var junc := _power.set_down("univ_junction", Transform3D(Basis(), Vector3.ZERO))
		var port := -1
		for i in junc.sockets.size():
			var sock: Dictionary = junc.sockets[i]
			if String(sock["medium"]) == "u_power" and (sock["way"] as Vector3).x < -0.5:
				port = i
		_line = _power.call(&"_new_cable", "u_power")
		# The far end on the ground behind the unit, on its +X side.
		var far := Transform3D(Basis(), Vector3(3.2, 0.06, 0.6))
		_line.ends[1] = {"at": far}
		var p0: Vector3 = _power.call(&"_socket_world", junc, port).origin
		var pts := PackedVector3Array()
		# (Laid round the unit's -Z side, as a line pulled there would be.)
		for q: Vector3 in [p0 + Vector3(-0.6, -0.3, 0), Vector3(-1.4, 0.1, -1.4), Vector3(1.4, 0.1, -1.6), far.origin]:
			var from := p0 if pts.is_empty() else pts[pts.size() - 1]
			var steps := int(ceil(from.distance_to(q) / Power.SEG))
			for s in steps:
				pts.append(from.lerp(q, float(s + 1) / float(steps)))
		pts.insert(0, p0)
		_line.pts = pts
		_line.old = pts.duplicate()
		_power.call(&"_plug", _line, 0, junc, port)
		_cam.look_at_from_position(Vector3(-2.6, 2.4, 1.9), Vector3(-0.9, 0.9, 0.0))
	if _n == 300:
		root.get_texture().get_image().save_png("res://renders/cable_bend_%s.png" % ("off" if _off else "on"))
		return true
	return false
