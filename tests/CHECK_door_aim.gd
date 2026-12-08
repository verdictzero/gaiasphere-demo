extends SceneTree

# A DOOR IS WORKED ONLY BY LOOKING AT IT (the user: "its hard to place walls
# next to a door because the door will open"). A door at the origin, 2 m wide,
# facing +Z; the eye 1.6 m up:
#   - looking at the shut leaf, from in front or behind, within reach: it is;
#   - looking at the wall slot beside it (where the next wall would go), or at
#     the doorway's own frame beside the leaf: it is not;
#   - past reach: it is not;
#   - swung open, looking at the leaf where it now is: it is; looking through
#     the empty doorway: it is not.
#
#   godot --headless --path . --script res://tests/CHECK_door_aim.gd

var _fails := 0
var _door: Door


func _check(what: String, ok: bool) -> void:
	print("door aim: %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_door = (load("res://scripts/world/SCRIPT_door.gd") as GDScript).new()
	root.add_child(_door)


func _at(from: Vector3, look: Vector3) -> bool:
	return _door.can_use(from, (look - from).normalized())


func _process(_d: float) -> bool:
	var eye := Vector3(0, 1.6, 2.2)
	_check("the shut leaf, from in front", _at(eye, Vector3(0, 1.0, 0)))
	_check("the shut leaf, from behind", _at(Vector3(0, 1.6, -2.2), Vector3(0, 1.0, 0)))
	_check("the shut leaf, low, near its edge", _at(eye, Vector3(0.45, 0.3, 0)))
	_check("not the wall slot to the right of it", not _at(eye, Vector3(2.0, 1.0, 0)))
	_check("not the wall slot to the left of it", not _at(eye, Vector3(-2.0, 1.0, 0)))
	_check("not the frame beside the leaf", not _at(eye, Vector3(0.85, 1.0, 0)))
	_check("not the ground before it", not _at(eye, Vector3(0, 0, 1.2)))
	_check("not from past reach", not _at(Vector3(0, 1.6, 4.0), Vector3(0, 1.0, 0)))
	# Open: the leaf swung away from the eye.
	var hinge := _door.get_node("Hinge") as Node3D
	hinge.rotation.y = deg_to_rad(104.0)
	var leaf_mid := hinge.global_transform * Vector3(Door.LEAF * 0.5, 1.0, 0.02)
	_check("open: the leaf, where it has swung", _at(Vector3(0.3, 1.6, 1.6), leaf_mid))
	_check("open: not through the empty doorway", not _at(eye, Vector3(0.1, 1.0, -2.0)))
	print("door aim: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
