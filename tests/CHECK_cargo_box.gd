extends SceneTree

# THE FOUND CARGO BOX, TAKEN UP AND USED AGAIN (the user: "make the found cargo
# containers 'mine-able' / re-usable by the player, takeing up one inventory
# slot"). Struck with a full bag it stays, with what would not fit; struck with
# room, what is in it and the box itself are in the bag, the box as one thing
# in one slot, and nothing lies where it lay; that is kept over a save. Set
# down again it is a box with its own nine slots, kept over a save, and comes
# back to the bag with what is in it when taken down.
#
#   godot --headless --path . --script res://tests/CHECK_cargo_box.gd

var _power: Power
var _bag: Inventory
var _crate: CargoBox
var _fails := 0
var _step := 0
var _from := Vector3(0, 0.6, 3.0)
var _dir := Vector3(0, 0, -1)


func _check(what: String, ok: bool, detail := "") -> void:
	print("cargo box: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_power = Power.new()
	_power.name = "Power"
	root.add_child(_power)
	_bag = Inventory.new()
	_bag.name = "Inventory"
	root.add_child(_bag)
	_crate = CargoBox.new()
	_crate.name = "CargoBox"
	root.add_child(_crate)


func _slots_with(id: String) -> int:
	var n := 0
	for stack: Variant in _bag.slots:
		if stack != null and String(stack[0]) == id:
			n += 1
	return n


func _process(_d: float) -> bool:
	match _step:
		2:
			_power.set(&"_bag", _bag)
			_check("it has the tool in it, and is in the bag's list of things with a picture", _crate.has_loot()
					and Inventory.ITEMS.has("univ_cargo") and ResourceLoader.exists(String(Inventory.ITEMS["univ_cargo"]["icon"])))
			_check("struck with the tool still in it: the blow is on it, and it stays with what it holds",
					_crate.strike(_from, _dir) and not _crate.taken and _crate.has_loot() and _crate.visible and _bag.count_of("multitool") == 0)
			_crate.slots[0] = null
			# A full bag: no slot for it.
			for i in Inventory.BAG:
				_bag.slots[i] = ["stone", Inventory.STACK]
			_check("empty, struck with a full bag: it stays", _crate.strike(_from, _dir) and not _crate.taken and _crate.visible)
			for i in Inventory.BAG:
				_bag.slots[i] = null
			_check("struck from where it cannot be reached: nothing", not _crate.strike(_from + Vector3(0, 0, 40), _dir))
			_check("empty, struck with room: taken", _crate.strike(_from, _dir) and _crate.taken and not _crate.visible)
			_check("the box is in the bag, one thing in one slot", _bag.count_of("univ_cargo") == 1 and _slots_with("univ_cargo") == 1)
			_check("it cannot be used or struck again where it lay", not _crate.can_use(_from, _dir) and not _crate.strike(_from, _dir)
					and not _crate.is_in_group(&"usable"))
		3:
			var kept: Dictionary = _crate.saved()
			_crate.free()
			_crate = CargoBox.new()
			_crate.name = "CargoBox"
			root.add_child(_crate)
			_crate.restore(kept)
			_check("gone is kept over a save", _crate.taken and not _crate.visible and not _crate.can_use(_from, _dir))
			# Set down again.
			_bag.take("univ_cargo", 1)
			var dev := _power.set_down("univ_cargo", Transform3D(Basis(), Vector3(30, 0, 0)))
			_check("set down: a box of nine slots, no ports, with a lid", dev.slots.size() == 9 and dev.sockets.is_empty() and dev.lid != null)
			dev.slots[0] = ["berry", 7]
			var data: Dictionary = _power.saved()
			_power.restore(data)
			dev = _power.devices[0]
			_check("what is in it is kept over a save", dev.kind == "univ_cargo" and dev.slots.size() == 9 and dev.slots[0] != null
					and String(dev.slots[0][0]) == "berry" and int(dev.slots[0][1]) == 7)
		6:
			_check("struck with something in it: it stays", _power.strike(Vector3(30, 0.6, 3.0), _dir) and _power.devices.size() == 1 and _bag.count_of("berry") == 0)
			(_power.devices[0] as Power.Dev).slots[0] = null
			_check("emptied and struck: taken down, and in the bag", _power.strike(Vector3(30, 0.6, 3.0), _dir)
					and _bag.count_of("univ_cargo") == 1 and _power.devices.is_empty())
			print("cargo box: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	_step += 1
	return false
