extends SceneTree

# THE CONVEYOR BUILT BY HAND, as the game does it but on a bare floor (no
# island: a slab, a bag, an eye): the things are made for nothing; a producer
# and a consumer in hand are set down where the eye looks, with the use button;
# the belt in hand is run from the one's mouth, pinned to the ground, and
# finished at the other's; cans cross it; it is kept and brought back; and the
# remove button's work takes belt and machine away (the machine into the bag).
#
#   godot --headless --path . --script res://tests/CHECK_conveyor_build.gd

var _c: Conveyor
var _bag: Inventory
var _cam: Camera3D
var _fails := 0
var _step := 0
var _wait := 0


func _check(what: String, ok: bool) -> void:
	print("conveyor build: %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _initialize() -> void:
	if not InputMap.has_action(&"wv_attack"):
		InputMap.add_action(&"wv_attack")
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(200, 2, 200)
	shape.shape = slab
	shape.position = Vector3(0, -1, 0)
	floor_body.add_child(shape)
	root.add_child(floor_body)
	_bag = Inventory.new()
	_bag.name = "Inventory"
	root.add_child(_bag)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.make_current()
	_c = Conveyor.new()
	_c.name = "Conveyor"
	_c.inventory_path = ^"../Inventory"
	root.add_child(_c)


func _hold(id: String) -> void:
	for i in _bag.slots.size():
		if _bag.slots[i] != null and String(_bag.slots[i][0]) == id:
			_bag.selected = i


# The eye put somewhere and looking somewhere, and the use button pressed for a frame.
func _use(from: Vector3, at: Vector3) -> void:
	_cam.look_at_from_position(from, at)
	Input.action_press(&"wv_attack")
	_wait = 3


func _hint() -> String:
	return (_c.get(&"_hint") as Label).text


func _process(_d: float) -> bool:
	if Input.is_action_pressed(&"wv_attack") and _wait < 3:
		Input.action_release(&"wv_attack")
	_wait -= 1
	if _wait > 0:
		return false
	_step += 1
	match _step:
		1:
			_wait = 4
		2:
			Vitals.debug = false
			var made := 0
			for i in Inventory.RECIPES.size():
				if String(Inventory.RECIPES[i]["makes"]).begins_with("conv_") and (Inventory.RECIPES[i]["needs"] as Dictionary).is_empty() and _bag.craft(i):
					made += 1
			var pictures := true
			for id: String in ["conv_producer", "conv_consumer", "conv_splitter", "conv_storage", "conv_refiner", "conv_belt"]:
				pictures = pictures and ResourceLoader.exists(String(Inventory.ITEMS[id]["icon"]))
			_check("the six things made for nothing, each with its picture", made == 6 and pictures and Inventory.TABS.has("BELTS"))
			_hold("conv_producer")
			_use(Vector3(0, 6, 0), Vector3(12, 0, 0))
		3:
			var ok := _c.parts.size() == 1 and _c.parts[0].kind == Conveyor.PRODUCER and _bag.count_of("conv_producer") == 0
			# Its mouth toward where it was set down from.
			ok = ok and (_c.parts[0].outs[0].heading().dot(Vector3.LEFT) > 0.99) and _c.parts[0].node.position.distance_to(Vector3(12, 0, 0)) < 0.1
			_check("a producer in hand, set down with the use button, its mouth toward the eye", ok)
			_hold("conv_consumer")
			_use(Vector3(0, 6, 0), Vector3(13, 0, 0.5))
		4:
			_check("not on top of another: \"%s\"" % _hint(), _c.parts.size() == 1 and _bag.count_of("conv_consumer") == 1)
			_use(Vector3(-2, 6, 0), Vector3(-12, 0, 0))
		5:
			_check("a consumer set down facing it", _c.parts.size() == 2 and _c.parts[1].ins[0].heading().dot(Vector3.RIGHT) > 0.99)
			_hold("conv_belt")
			_cam.look_at_from_position(Vector3(0, 3, 6), Vector3(0, 0, 3))
			_wait = 3
		6:
			_check("the belt in hand, no mouth looked at: \"%s\"" % _hint(), _hint().begins_with("LOOK AT"))
			_use(Vector3(0, 3, 6), Vector3(12.0 - 4.0 * Conveyor.SCALE, 1.75 * Conveyor.SCALE, 0))
		7:
			_check("the producer's mouth used: a belt begun", _c.get(&"_from") == _c.parts[0].outs[0])
			_use(Vector3(0, 3, 6), Vector3(0, 0, 3))
		8:
			var pins: PackedVector3Array = _c.get(&"_pins")
			_check("the ground used: pinned there, at the belt's height (\"%s\")" % _hint(), pins.size() == 1 and absf(pins[0].y - 1.75 * Conveyor.SCALE) < 0.01
					and (_c.get(&"_preview") as MeshInstance3D).visible and _c.belts.is_empty())
			_use(Vector3(0, 3, 6), Vector3(-12.0 + 2.333 * Conveyor.SCALE, 1.75 * Conveyor.SCALE, 0))
		9:
			var ok := _c.belts.size() == 1 and _c.get(&"_from") == null and _bag.count_of("conv_belt") == 1
			_check("the consumer's mouth used: the belt is there (%.1f m), and still in the bag" % (_c.belts[0].length if ok else 0.0),
					ok and _c.belts[0].from.part == _c.parts[0] and _c.belts[0].to.part == _c.parts[1] and _c.belts[0].length > 18.0)
			_wait = 3
		10:
			_c.set_process(false)
			for i in 60 * 40:
				_c.advance(1.0 / 60.0)
			_check("cans cross it: made %d, taken %d, riding %d" % [_c.made, _c.parts[1].count, _c.riding()],
					_c.parts[1].count > 30 and _c.made == _c.parts[1].count + _c.riding())
			_check("legs under it (%d)" % _c.supports().x, _c.supports().x >= 3)
			var kept := _c.saved()
			_c.clear()
			_check("cleared", _c.parts.is_empty() and _c.belts.is_empty())
			_c.restore(kept)
			_check("kept and brought back: %d machines, %d belt, its pin" % [_c.parts.size(), _c.belts.size()],
					_c.parts.size() == 2 and _c.belts.size() == 1 and _c.belts[0].via.size() == 1 and _c.belts[0].length > 18.0)
			_c.set_process(true)
			_wait = 4
		11:
			var eye := Vector3(0, 3, 8)
			_check("remove: the belt", _c.remove_at(eye, Vector3(0, 1.75 * Conveyor.SCALE, 3) - eye) and _c.belts.is_empty() and _c.parts.size() == 2)
			_check("remove: the producer, back in the bag", _c.remove_at(eye, Vector3(11.5, 0.9, 0) - eye) and _c.parts.size() == 1
					and _c.parts[0].kind == Conveyor.CONSUMER and _bag.count_of("conv_producer") == 1)
			_check("nothing more there to remove", not _c.remove_at(eye, Vector3(11.5, 0.9, 0) - eye))
			_wait = 4
		12:
			# A STORAGE, OPENED: nothing of the conveyor's in hand, looked at, used.
			var store := _c.add_part(Conveyor.STORAGE, Transform3D(Basis(), Vector3(0, 0, -20)))
			_c.store(store, Conveyor.CAN_ITEM, 70)
			var eye := Vector3(0, 2, -15)
			var to := Vector3(0, 1.2, -20) - eye
			_hold("conv_belt")
			_check("a storage: not opened with the belt in hand", not _c.can_use(eye, to))
			for i in _bag.slots.size():
				if _bag.slots[i] == null:
					_bag.selected = i
					break
			_check("  looked at with an empty hand, it can be", _c.can_use(eye, to) and _c.use_label() == "OPEN THE STORAGE" and not _c.can_use(eye, -to))
			_check("  it is not taken up with things in it", not _c.remove_at(eye, to) and _c.parts.has(store))
			_check("  used", _c.try_use(eye, to))
			_wait = 12
		13:
			var store: Conveyor.Part = _c.parts[_c.parts.size() - 1]
			_check("  its slots are up over the bag's: 70 cans in two stacks", Inventory.looting and is_same(_bag.get(&"_loot"), store.slots)
					and store.slots[0] == [Conveyor.CAN_ITEM, 64] and store.slots[1] == [Conveyor.CAN_ITEM, 6])
			_bag.call(&"set_open", false)
			store.slots[0] = null
			store.slots[1] = null
			var eye := Vector3(0, 2, -15)
			_check("  emptied, it is taken up, back into the bag", _c.remove_at(eye, Vector3(0, 1.2, -20) - eye) and not _c.parts.has(store) and _bag.count_of("conv_storage") == 2)
			_wait = 3
		14:
			print("conveyor build: %s" % ("all fine" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails > 0 else 0)
			return true
	return false
