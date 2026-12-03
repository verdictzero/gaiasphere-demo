extends SceneTree

# A PICTURE OF MOVE (from CHECK_move.gd): the tank unit carried off, a ghost,
# its water line paying out behind it; then set down. Pictures to
# user://move_*.png.
#
# MOVE: a magic reactor and a tank unit with a water line between them, on
# flat ground. The tank is looked at and moved (Power.move_at), carried off
# eight metres by where the eye looks, and set down: it is there, its line
# still plugged in at both ends and long enough to reach, and it is solid and
# no longer a ghost. Moved again and put back: where it was. Moved onto the
# reactor: it cannot go there.
#
#   godot --headless --path . --script res://tests/CHECK_move.gd

var _power: Power
var _cam: Camera3D
var _box: Power.Dev
var _tank: Power.Dev
var _line: Power.Line
var _n := 0
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("move: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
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
	body.position = Vector3(0, -0.5, 0)
	_cam = Camera3D.new()
	_cam.position = Vector3(0, 3, -4)
	root.add_child(_cam)
	_cam.make_current()
	_power = Power.new()
	root.add_child(_power)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.68, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.66)
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.32, 0.4, 0.24)
	ground.material_override = look
	root.add_child(ground)


func _look(from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at)


func _dir() -> Vector3:
	return -_cam.global_basis.z


func _process(_d: float) -> bool:
	_n += 1
	match _n:
		3:
			_box = _power.set_down("univ_magic", Transform3D(Basis(), Vector3.ZERO))
			_tank = _power.set_down("univ_tank", Transform3D(Basis(), Vector3(4, 0, 0)))
			_line = _power.call(&"_new_cable", "u_water")
			var out := -1
			var into := -1
			for i in _box.sockets.size():
				if out < 0 and String(_box.sockets[i]["medium"]) == "u_water" and String(_box.sockets[i]["role"]) == "out":
					out = i
			for i in _tank.sockets.size():
				if into < 0 and String(_tank.sockets[i]["medium"]) == "u_water" and String(_tank.sockets[i]["role"]) == "in":
					into = i
			_power.call(&"_plug", _line, 0, _box, out)
			_power.call(&"_plug", _line, 1, _tank, into)
			var p0: Vector3 = _power.call(&"_end_point", _line, 0)
			var p1: Vector3 = _power.call(&"_end_point", _line, 1)
			var pts := PackedVector3Array()
			for k in 15:
				pts.append(p0.lerp(p1, k / 14.0))
			_line.pts = pts
			_line.old = pts.duplicate()
		10:
			_look(Vector3(4, 3, -4), Vector3(4, 0.6, 0))
			_check("the tank looked at can be moved", _power.move_at(_cam.global_position, _dir()) and _power.moving())
			_check("... and while it moves it is not solid", _tank.node.collision_layer == 0)
			_look(Vector3(12, 3, -4), Vector3(12, 0, 0))
		128:
			_look(Vector3(6, 5, -7), Vector3(12, 0, 0))
		129:
			pass
		130:
			root.get_texture().get_image().save_png("user://move_moving.png")
			_look(Vector3(12, 3, -4), Vector3(12, 0, 0))
			var at := _tank.node.global_position
			_check("it follows where the eye looks", at.distance_to(Vector3(12, 0, 0)) < 0.3, "(%s)" % at)
			var ghost := false
			for mi: MeshInstance3D in _tank.node.find_children("*", "MeshInstance3D", true, false):
				ghost = ghost or mi.material_overlay != null
			_check("... drawn as a ghost", ghost)
			_check("its line is still plugged in at both ends", _line.ends[0].get("dev") == _box and _line.ends[1].get("dev") == _tank)
			var long := float(_line.pts.size() - 1) * Power.SEG
			var gap: float = (_power.call(&"_end_point", _line, 0) as Vector3).distance_to(_power.call(&"_end_point", _line, 1))
			_check("... and has paid out enough to reach", long >= gap * 0.97, "(%.1f m of line, %.1f m apart)" % [long, gap])
			_check("using sets it down", _power.try_use(_cam.global_position, _dir()) and not _power.moving())
			_check("... solid again", _tank.node.collision_layer != 0)
			var plain := true
			for mi: MeshInstance3D in _tank.node.find_children("*", "MeshInstance3D", true, false):
				plain = plain and mi.material_overlay == null
			_check("... and no longer a ghost", plain)
		136:
			_look(Vector3(6, 5, -7), Vector3(12, 0, 0))
		139:
			root.get_texture().get_image().save_png("user://move_set_down.png")
		140:
			_look(Vector3(12, 3, -4), Vector3(12, 0.6, 0))
			_check("moved again", _power.move_at(_cam.global_position, _dir()))
			_look(Vector3(20, 3, -4), Vector3(20, 0, 0))
		170:
			_power.call(&"_end_move", false)
			_check("put back, it is where it was", _tank.node.global_position.distance_to(Vector3(12, 0, 0)) < 0.3 and not _power.moving(),
					"(%s)" % _tank.node.global_position)
		172:
			_look(Vector3(12, 3, -4), Vector3(12, 0.6, 0))
			_check("moved a third time", _power.move_at(_cam.global_position, _dir()))
			_look(Vector3(1, 3, -4), Vector3(1, 0, 0))
		182:
			_check("next to the reactor it can't go", not bool(_power.get("_moving_ok")), "%s %s" % [String(_power.get("_moving_why")), _tank.node.global_position])
			_power.try_use(_cam.global_position, _dir())
			_check("... and using there leaves it moving", _power.moving())
			_power.call(&"_end_move", false)
			print("move: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			return true
	return false
