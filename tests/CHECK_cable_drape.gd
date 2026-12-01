extends SceneTree

# A CABLE AND WHAT IS SOLID, by themselves (no island: quick): a floor, a wall
# standing on it, and a cable let fall across the wall from above. It must end
# lying over the wall's top, down both its faces and along the floor, none of it
# inside anything.
#
#   godot --headless --path . --script res://tests/CHECK_cable_drape.gd

var _power: Power
var _line: Power.Line
var _step := 0
var _cross: Power.Line
var _wall := AABB(Vector3(-0.2, 0, -3), Vector3(0.4, 1.6, 6))


func _box(box: AABB) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = box.size
	shape.shape = bs
	body.add_child(shape)
	root.add_child(body)
	body.global_position = box.get_center()


func _initialize() -> void:
	Engine.max_fps = 60
	_box(AABB(Vector3(-20, -1, -20), Vector3(40, 1, 40)))
	_box(_wall)
	_power = Power.new()
	root.add_child(_power)


func _process(_d: float) -> bool:
	_step += 1
	if _step == 3:
		_line = _power.call(&"_new_cable", "u_power")
		_line.ends[0] = {"at": Transform3D(Basis(), Vector3(-4, 0.1, 0))}
		_line.ends[1] = {"at": Transform3D(Basis(Vector3.UP, PI), Vector3(4, 0.1, 0))}
		var p0: Vector3 = _power.call(&"_end_point", _line, 0)
		var p1: Vector3 = _power.call(&"_end_point", _line, 1)
		var n := int(ceil((p0.distance_to(p1) + 4.0) / Power.SEG))
		var pts := PackedVector3Array()
		for i in n:
			var t := float(i) / float(n - 1)
			pts.append(p0.lerp(p1, t) + Vector3(0, 3.0 * sin(PI * t), 0))
		_line.pts = pts
		_line.old = pts.duplicate()
		_power.call(&"_wake", _line)
	if _line != null and _step < 1100 and _step % 60 == 0:
		var total := 0.0
		for i in _line.pts.size() - 1:
			total += _line.pts[i].distance_to(_line.pts[i + 1])
		print("reel: step %d: %d points, %.3f m over its own length, reel %.1f, tight %d" % [_step, _line.pts.size(), total - float(_line.pts.size() - 1) * Power.SEG, _line.reel, _line.tight])
	if _step == 1100:
		var inside := 0
		var on_top := 0
		var under := 0
		for p: Vector3 in _line.pts:
			if _wall.grow(-0.01).has_point(p):
				inside += 1
			if p.y < -0.001:
				under += 1
			if absf(p.y - (_wall.end.y + Power.THICK)) < 0.1 and absf(p.x) < 0.4:
				on_top += 1
			if absf(p.x) < 0.7:
				print("drape:   %.2f across, %.2f up" % [p.x, p.y])
		print("drape: the cable is %.1f m long now (%.1f m let fall, 8.4 m the shortest way over the wall)" % [float(_line.pts.size() - 1) * Power.SEG, 12.0])
		print("drape: %s  %d inside the wall, %d under the floor, %d on the wall's top, set %s (age %.1f)" % [
				"ok" if inside == 0 and under == 0 and on_top > 0 else "FAIL", inside, under, on_top, not _line.live, _line.age])
		# A SECOND CABLE let fall across the first where that lies on the floor.
		_cross = _power.call(&"_new_cable", "u_power")
		_cross.ends[0] = {"at": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(2.5, 0.1, -3))}
		_cross.ends[1] = {"at": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(2.5, 0.1, 3))}
		var p0: Vector3 = _power.call(&"_end_point", _cross, 0)
		var p1: Vector3 = _power.call(&"_end_point", _cross, 1)
		var n := int(ceil((p0.distance_to(p1) + 1.0) / Power.SEG))
		var pts := PackedVector3Array()
		for i in n:
			var t := float(i) / float(n - 1)
			pts.append(p0.lerp(p1, t) + Vector3(0, 1.0 * sin(PI * t), 0))
		_cross.pts = pts
		_cross.old = pts.duplicate()
	if _step == 1700:
		var nearest := 1e9
		var top := 0.0
		for p: Vector3 in _cross.pts:
			for i in _line.pts.size() - 1:
				var ab := _line.pts[i + 1] - _line.pts[i]
				var t := clampf((p - _line.pts[i]).dot(ab) / ab.length_squared(), 0.0, 1.0)
				nearest = minf(nearest, p.distance_to(_line.pts[i] + ab * t))
			if absf(p.z) < 0.5:
				top = maxf(top, p.y)
				print("cross:   %.2f along, %.3f up" % [p.z, p.y])
		print("cross: %s  nearest %.3f m to the cable under it (cables %.3f thick), highest %.3f over it, set %s (age %.1f)" % [
				"ok" if nearest > Power.THICK * 1.8 and top > Power.THICK * 2.5 else "FAIL", nearest, Power.THICK * 2.0, top, not _cross.live, _cross.age])
		return true
	return false
