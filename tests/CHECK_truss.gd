extends SceneTree

# THE TRUSS FRAME (Building's "frame"): set down on bare ground it starts a
# grid; pointed at the side of one, another goes on beside it; at its top, one
# on top; and walls, a floor and a roof go on its edges and faces at any storey,
# with nothing under them but frames. It is walked through. It is saved and
# put back. And it is an item that can be made.
#
#   godot --headless --path . --script res://tests/CHECK_truss.gd

var _n := 0
var _fails := 0
var _b: Building


func _check(what: String, ok: bool, detail := "") -> void:
	print("truss: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	ground.add_child(cs)
	root.add_child(ground)
	var body := CharacterBody3D.new()
	body.set_script(load("res://tests/STUB_body.gd"))
	root.add_child(body)
	body.global_position = Vector3(0, 0, 30)
	_b = Building.new()
	root.add_child(_b)
	_b._explorer = body


func _count(item: String) -> int:
	var n := 0
	for b: Dictionary in _b._buildings:
		for piece: Variant in (b["slots"] as Dictionary).values():
			n += 1 if is_instance_valid(piece) and String((piece as Node).get_meta(&"build_item")) == item else 0
	return n


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		_check("it is an item, and can be made", Inventory.ITEMS.has("frame") and Inventory.RECIPES.any(func(r: Dictionary) -> bool: return r["makes"] == "frame")
				and ResourceLoader.exists(String(Inventory.ITEMS["frame"]["icon"])))
		# On bare ground, looking down at it.
		var plan := _b.aim("frame", Vector3(0, 1.7, 4), Vector3(0, -1.7, -4))
		_check("on bare ground it may stand, a new grid", not plan.is_empty() and bool(plan["free"]) and int(plan["building"]) == -1)
		var first := _b.build(plan)
		_check("  with its foot on the ground where pointed", absf(first.global_position.y) < 0.01 and Vector2(first.global_position.x, first.global_position.z).length() < 0.1, str(first.global_position))
		var mesh := (first.get_child(0) as MeshInstance3D).mesh
		_check("  beams two metres square and a storey high", mesh.get_aabb().size.is_equal_approx(Vector3(2, 2, 2)), str(mesh.get_aabb().size))
		return false
	if _n == 6:
		var space := root.get_world_3d().direct_space_state
		# Through the middle of it: nothing. Its post: something.
		var through := PhysicsRayQueryParameters3D.create(Vector3(0, 1, 5), Vector3(0, 1, -5))
		_check("it is walked through (a ray through its middle meets nothing)", space.intersect_ray(through).is_empty())
		var post := PhysicsRayQueryParameters3D.create(Vector3(0.93, 1, 5), Vector3(0.93, 1, -5))
		_check("  and its posts are solid", not space.intersect_ray(post).is_empty())
		# Pointed at a post from the east side: another beside it.
		var beside := _b.aim("frame", Vector3(4, 1.0, 0.93), Vector3(-1, 0, 0))
		_check("pointed at its side, another goes beside it on the same grid", not beside.is_empty() and bool(beside["free"]) and int(beside["building"]) == 0
				and (beside["at"] as Transform3D).origin.distance_to(Vector3(2, 0, 0)) < 0.05, str((beside.get("at", Transform3D()) as Transform3D).origin))
		_b.build(beside)
		# Pointed down at its top beam: one on top.
		var above := _b.aim("frame", Vector3(0.93, 4.0, 2.5), Vector3(0, -2.0, -2.5 + 0.93 - 0.93).normalized())
		_check("pointed at its top, one goes on top", not above.is_empty() and bool(above["free"]) and (above["at"] as Transform3D).origin.distance_to(Vector3(0, 2, 0)) < 0.05,
				str((above.get("at", Transform3D()) as Transform3D).origin))
		_b.build(above)
		_check("the same place twice is refused", not bool(_b.aim("frame", Vector3(4, 1.0, 0.93), Vector3(-1, 0, 0)).get("free", true)) or _b.put(0, "frame", Vector3(1, 0.5, 1), Vector3(0, 0, -1)) == null)
		return false
	if _n == 9:
		# A WALL UP IN THE AIR, on the upper frame's edge; a floor on its top; a roof over.
		var wall := _b.put(0, "wall", Vector3(1.0, 2.6, 0.1), Vector3(0, 0, -1))
		_check("a wall goes on the upper frame's edge, a storey up", wall != null and absf(wall.global_position.y - 2.0) < 0.05, str(wall.global_position if wall != null else Vector3.ZERO))
		var far_wall := _b.put(0, "wall", Vector3(1.0, 2.6, 1.9), Vector3(0, 0, -1))
		_check("  and on its other edges", far_wall != null and far_wall.global_position.distance_to(wall.global_position) > 1.9)
		var floor_piece := _b.put(0, "floor", Vector3(1.0, 4.0, 1.0), Vector3(0, -1, -0.01))
		_check("a floor goes on its top", floor_piece != null and absf(floor_piece.global_position.y - 4.0) < 0.1)
		_check("three frames, two walls, a floor", _count("frame") == 3 and _count("wall") == 2 and _count("floor") == 1)
		# Kept and put back.
		var kept := _b.saved()
		_b.restore(kept)
		return false
	if _n == 12:
		_check("saved and put back: the same again", _count("frame") == 3 and _count("wall") == 2 and _count("floor") == 1)
		# Out sideways from the upper one, into the air.
		var out := _b.aim("frame", Vector3(-4, 3.0, 0.93), Vector3(1, 0, 0))
		_check("out sideways from the upper one, into the air", not out.is_empty() and bool(out["free"]) and (out["at"] as Transform3D).origin.distance_to(Vector3(-2, 2, 0)) < 0.05,
				str((out.get("at", Transform3D()) as Transform3D).origin))
		print("truss: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
		quit(1 if _fails > 0 else 0)
		return true
	return false
