extends SceneTree

# DYING AND COMING BACK (SCRIPT_afterlife.gd): the hotbar is kept, the rest of
# the bag lies where the player fell, the site the Watcher is most concerned
# about is blown up, its grudge is the greater, and psychosis comes back at a
# floor that rises with each death.
#
#   godot --headless --path . --script res://tests/CHECK_afterlife.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("afterlife: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _stub(source: String, called: String) -> Node:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	var node := Node.new()
	node.set_script(script)
	node.name = called
	root.add_child(node)
	return node


func _process(_d: float) -> bool:
	var body := Node3D.new()
	body.name = "Explorer"
	root.add_child(body)
	var bag := _stub("extends Node\nvar slots: Array = []\nvar opened: Array = []\nfunc open_loot(_t: String, theirs: Array) -> void:\n\topened = theirs\n", "Inventory")
	var vitals := _stub("extends Node\nvar psychosis := 70.0\nvar fatigue := 80.0\n", "Vitals")
	var building := _stub("extends Node\nvar asked := []\nvar stands: Array = []\nfunc wreck(at: Vector3, radius: float, _keep := 0.3) -> Array:\n\tasked = [at, radius]\n\tvar gone := []\n\tfor p: Vector3 in stands.duplicate():\n\t\tif p.distance_to(at) < radius and gone.size() < 4:\n\t\t\tgone.append(p)\n\t\t\tstands.erase(p)\n\treturn gone\n", "Building")
	var line := Watchers.new()
	line.count = 0
	root.add_child(line)
	var after := Afterlife.new()
	after.name = "Afterlife"
	root.add_child(after)
	# A bag: tools in the hotbar, stuff in the rows under it.
	var slots := []
	slots.resize(Inventory.BAG)
	slots[0] = ["axe", 1]
	slots[3] = ["log", 5]
	slots[9] = ["log", 40]
	slots[20] = ["stone", 12]
	bag.set("slots", slots)
	# Two sites: a cabin the Watcher is concerned about, far off; a shed near, of no concern.
	var cabin := Vector3(900, 0, 100)
	var shed := Vector3(60, 0, 20)
	for i in 6:
		Watchers.raise(cabin + Vector3(float(i), 0, 0))
		Watchers.raise(shed + Vector3(float(i), 0, 0))
		(building.get("stands") as Array).append(cabin + Vector3(float(i), 0, 0))
		(building.get("stands") as Array).append(shed + Vector3(float(i), 0, 0))
	var cabin_sq: Vector2i = line.call(&"_square", line.field_of(cabin))
	line.concern[cabin_sq] = 4.0
	line.grudge = 0.5
	body.global_position = Vector3(50, 0, 0)
	after.died(body.global_position)
	_check("the hotbar is kept", slots[0] != null and slots[3] != null)
	_check("the rest of the bag is gone from it", slots[9] == null and slots[20] == null)
	_check("  and lies in a heap where they fell", after.remains.size() == 1 and ((after.remains[0]["node"] as Node3D).global_position - body.global_position).length() < 1.0)
	var heap: Array = after.remains[0]["slots"]
	_check("  all of it, in whole rows", heap.size() % 9 == 0 and heap.has(["log", 40]) and heap.has(["stone", 12]), "(%d slots)" % heap.size())
	var asked: Array = building.get("asked")
	_check("the site it was most concerned about is blown up, not the nearest", asked.size() == 2 and (asked[0] as Vector3).distance_to(cabin) < 40.0 and after.last_wreck.x == 4, "(%s)" % [after.last_wreck])
	_check("  what went is no longer counted as standing", line.sites().size() == 1 and int(line.sites()[0]["pieces"]) == 6)
	_check("  and half its concern for the place is spent", is_equal_approx(line.concern_of(cabin_sq), 2.0))
	_check("its grudge is the greater", is_equal_approx(line.grudge, 0.5 + after.death_grudge))
	_check("psychosis comes back at the first death's floor, and they are rested", is_equal_approx(float(vitals.get("psychosis")), after.haunt_per_death) and float(vitals.get("fatigue")) <= 20.0)
	# The heap can be opened, and is gone when emptied.
	var eye := body.global_position + Vector3(0, 1.6, 2.0)
	var to := ((after.remains[0]["node"] as Node3D).global_position - eye).normalized()
	_check("the heap can be looked at and opened", after.can_use(eye, to) and after.try_use(eye, to) and bag.get("opened") == heap)
	_check("  not from across the field", not after.can_use(eye + Vector3(0, 0, 30), to))
	for i in heap.size():
		heap[i] = null
	after._process(2.0)
	_check("emptied, it is gone", after.remains.is_empty())
	# With no concern anywhere, the nearest site goes. And the floor rises.
	line.concern.clear()
	slots[12] = ["log", 3]
	after.died(body.global_position)
	asked = building.get("asked")
	_check("with no concern anywhere, the nearest site goes", (asked[0] as Vector3).distance_to(shed) < 40.0)
	_check("the second death's floor is higher", is_equal_approx(float(vitals.get("psychosis")), after.haunt_per_death * 2.0) and after.deaths == 2)
	for n in 20:
		after.died(body.global_position)
	_check("  but no higher than its most", is_equal_approx(float(vitals.get("psychosis")), after.haunt_most))
	# Kept in a save.
	var kept := after.saved()
	after.restore({})
	_check("a new game has no deaths and no heaps", after.deaths == 0 and after.remains.is_empty())
	after.restore(kept)
	_check("deaths and heaps are kept in a save", after.deaths == 22 and after.remains.size() == 1 and (after.remains[0]["slots"] as Array).has(["log", 3]))
	print("afterlife: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
