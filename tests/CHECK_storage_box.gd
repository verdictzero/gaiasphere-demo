extends SceneTree

# THE STORAGE BOX (the user: "add this, player can make it, can use it to store
# stuff"). It can be made from what the recipe says; set down, it has its slots
# and no ports; used, its lid goes back and the loot screen comes up with its
# slots over the bag's; what is put in it is in it, is kept over a save, and
# the box is taken down only once it has been emptied.
#
#   godot --headless --path . --script res://tests/CHECK_storage_box.gd

var _power: Power
var _bag: Inventory
var _fails := 0
var _step := 0
var _box: Power.Dev
var _wait := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("storage box: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_power = Power.new()
	root.add_child(_power)
	_bag = Inventory.new()
	root.add_child(_bag)


func _process(_d: float) -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	match _step:
		0:
			_power.set(&"_bag", _bag)
			var recipe := -1
			for i in Inventory.RECIPES.size():
				if String(Inventory.RECIPES[i]["makes"]) == "univ_box":
					recipe = i
			_check("there is a recipe for it", recipe >= 0)
			_check("it cannot be made from nothing", not _bag.can_craft(recipe))
			for id: String in Inventory.RECIPES[recipe]["needs"]:
				_bag.add(id, int(Inventory.RECIPES[recipe]["needs"][id]))
			_bag.craft(recipe)
			_check("made: one is in the bag, and what it took is gone", _bag.count_of("univ_box") == 1 and _bag.count_of("log") == 0)
			_check("its picture is there", ResourceLoader.exists(String(Inventory.ITEMS["univ_box"]["icon"])))
			_bag.take("univ_box", 1)
			_box = _power.set_down("univ_box", Transform3D(Basis(), Vector3.ZERO))
			_check("set down: %d slots, nothing to plug into, a lid, shut" % Power.BOX_HOLDS, _box.slots.size() == Power.BOX_HOLDS and _box.sockets.is_empty()
					and _box.lid != null and absf(_box.lid.rotation.z - deg_to_rad(-90.0)) < 0.01)
			var from := Vector3(0, 1.2, 2.6)
			var plan: Dictionary = _power.call(&"_aim", from, Vector3(0, -0.25, -1).normalized())
			_check("looked at: it is to be opened", String(plan.get("do", "")) == "store" and plan.get("dev") == _box, "(%s)" % plan.get("do", "nothing"))
			_check("used", _power.try_use(from, Vector3(0, -0.25, -1).normalized()))
			_wait = 60
		1:
			_check("its lid is back and the loot screen is up, its slots over the bag's", _box.open and Inventory.looting and Inventory.menu_open
					and _box.lid.rotation.z > 0.0, "(lid at %.0f degrees)" % rad_to_deg(_box.lid.rotation.z))
			# Things put in it (the screen's own slots are the box's own).
			_box.slots[0] = ["stone", 40]
			_box.slots[5] = ["berry", 7]
			_bag.set_open(false)
			_wait = 50
		2:
			_check("the screen shut: its lid is coming down again", not _box.open and _box.lid.rotation.z < deg_to_rad(10.0),
					"(lid at %.0f degrees)" % rad_to_deg(_box.lid.rotation.z))
			var kept: Dictionary = _power.saved()
			_power.restore(kept)
			_box = _power.devices[0]
			_check("what is in it is kept over a save", _box.kind == "univ_box" and _box.slots.size() == Power.BOX_HOLDS and _box.slots[0] != null
					and String(_box.slots[0][0]) == "stone" and int(_box.slots[0][1]) == 40 and _box.slots[5] != null and int(_box.slots[5][1]) == 7)
			_wait = 3
		3:
			var from := Vector3(0, 1.2, 2.6)
			var dir := Vector3(0, -0.25, -1).normalized()
			_check("struck with things in it: it stays, with them (a chest is only moved empty)", _power.strike(from, dir) and _power.devices.size() == 1
					and _box.slots[0] != null and _bag.count_of("berry") == 0)
			for i in _box.slots.size():
				_box.slots[i] = null
			_check("emptied and struck: taken down, the box in the bag", _power.strike(from, dir) and _bag.count_of("univ_box") == 1 and _power.devices.is_empty())
			print("storage box: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	_step += 1
	return false
