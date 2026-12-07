extends SceneTree

# CHESTS OPEN AND SHUT, AND ARE TAKEN UP WITHOUT BEING OPENED (the user: "animate
# chests open and closed, figure out a way for the player to 'farm harvest mine'
# the chests, turn them into items, without accessing their inventories, cuz
# right now clicking on them just goes to their inventories"). The use button
# opens one (its lid back, its screen up) and shutting the screen shuts its
# lid; THE OTHER BUTTON (right click) on one takes it up, what is in it and
# then itself, one thing in one slot, and its screen never comes up. Without
# room in the bag it stays. Both kinds: the crate the shuttle dropped, and a
# storage box set down.
#
#   godot --headless --path . --script res://tests/CHECK_chest_take.gd

var _power: Power
var _bag: Inventory
var _crate: CargoBox
var _cam: Camera3D
var _box: Power.Dev
var _fails := 0
var _step := 0
var _wait := 3
const DIR := Vector3(0, -0.25, -1)


func _check(what: String, ok: bool, detail := "") -> void:
	print("chest: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	# (The game's own buttons are made when it starts; here, the ones asked about.)
	for action: StringName in [&"wv_charge", &"wv_move", &"wv_delete", &"wv_turn", &"wv_turn_back", &"wv_attack", &"wv_switch"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_power = Power.new()
	_power.name = "Power"
	root.add_child(_power)
	_bag = Inventory.new()
	_bag.name = "Inventory"
	root.add_child(_bag)
	_crate = CargoBox.new()
	_crate.name = "CargoBox"
	root.add_child(_crate)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_look(Vector3(0, 1.2, 2.6))


func _look(from: Vector3) -> void:
	_cam.look_at_from_position(from, from + DIR)
	_cam.make_current()


func _other_button() -> void:
	var ev := InputEventAction.new()
	ev.action = &"wv_charge"
	ev.pressed = true
	_power.call(&"_input", ev)


func _lid_of_crate() -> float:
	return rad_to_deg((_crate.get(&"_lid") as Node3D).rotation.z)


func _process(_d: float) -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	var from := _cam.global_position
	var dir := -_cam.global_basis.z
	match _step:
		0:
			_power.set(&"_bag", _bag)
			_check("the crate lies shut", absf(_lid_of_crate() + 90.0) < 0.5, "(lid at %.0f)" % _lid_of_crate())
			_check("used: it opens", _crate.try_use(from, dir) and _crate.open)
			_wait = 240
		1:
			_check("its lid is back and its screen is up", Inventory.looting and _lid_of_crate() > 0.0, "(lid at %.0f)" % _lid_of_crate())
			_bag.set_open(false)
			_wait = 240
		2:
			_check("the screen shut: its lid is down again, and it is still found", not _crate.open and _crate.found and _lid_of_crate() < -80.0, "(lid at %.0f)" % _lid_of_crate())
			# The other button on it with the tool still in it: it stays.
			_other_button()
			_check("the other button on it with something in it: it stays, with what it holds, and that is said", not _crate.taken and _crate.has_loot()
					and Time.get_ticks_msec() < _power.not_empty_until and not Inventory.menu_open and _bag.count_of("multitool") == 0)
			_crate.slots[0] = null
			for i in Inventory.BAG:
				_bag.slots[i] = ["stone", Inventory.STACK]
			_other_button()
			_check("empty, with a full bag: it stays, and that is said", not _crate.taken and Time.get_ticks_msec() < _power.no_room_until)
			for i in Inventory.BAG:
				_bag.slots[i] = null
			_other_button()
			_check("empty, with room: taken up, its screen never up", _crate.taken and not Inventory.menu_open and not Inventory.looting
					and _bag.count_of("univ_cargo") == 1)
			_check("that button was the chest's (the hand's blade stands aside)", Engine.get_process_frames() - Power.alt_frame <= 1)
			# A storage box set down, with things in it.
			_box = _power.set_down("univ_box", Transform3D(Basis(), Vector3(30, 0, 0)))
			_box.slots[0] = ["berry", 7]
			# (The crate just taken is in the hand's slot, a thing to be set down:
			# the other button is the chest's with nothing of that kind in hand.)
			_bag.selected = 5
			_look(Vector3(30, 1.2, 2.6))
			_wait = 4
		3:
			_check("a storage box is a chest looked at; the ground beside it is not", _power.chest_at(from, dir) and not _power.chest_at(from + Vector3(8, 0, 0), dir))
			_check("used: it is opened", _power.try_use(from, dir))
			_wait = 240
		4:
			_check("its lid is back and its screen is up", _box.open and Inventory.looting and _box.lid.rotation.z > 0.0)
			_bag.set_open(false)
			_wait = 240
		5:
			_check("the screen shut: its lid is down", not _box.open and _box.lid.rotation.z < deg_to_rad(-80.0), "(lid at %.0f)" % rad_to_deg(_box.lid.rotation.z))
			_other_button()
			_check("the other button on it with something in it: it stays, with what it holds", _power.devices.size() == 1 and _box.slots[0] != null
					and _bag.count_of("berry") == 0 and Time.get_ticks_msec() < _power.not_empty_until)
			_check("nor is it moved", _power.move_at(from, dir) and _power.get(&"_moving") == null)
			_box.slots[0] = null
			for i in Inventory.BAG:
				if _bag.slots[i] == null:
					_bag.slots[i] = ["stone", Inventory.STACK]
			_other_button()
			_check("empty, with a full bag: it stays", _power.devices.size() == 1)
			for i in Inventory.BAG:
				if _bag.slots[i] != null and String(_bag.slots[i][0]) == "stone":
					_bag.slots[i] = null
			_other_button()
			_check("empty, with room: taken up, its screen never up", _power.devices.is_empty() and not Inventory.menu_open and _bag.count_of("univ_box") == 1)
			_other_button()
			_check("the other button on nothing: nothing", _power.devices.is_empty() and _bag.count_of("univ_box") == 1)
			print("chest: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	_step += 1
	return false
