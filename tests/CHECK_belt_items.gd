extends SceneTree

# WHAT RIDES THE BELTS, AND WHAT THE PLAYER DOES WITH IT (SCRIPT_conveyor.gd,
# SCRIPT_drops.gd, SCRIPT_vitals.gd): a producer makes FRAGMENTS, a refiner
# turns them into CANS, a storage keeps each as what it is, either is picked
# off the line by looking at it, what is in the hand can be dropped and picked
# up again, and a can of Wolf Cola puts everything right.
#
#   godot --headless --path . --script res://tests/CHECK_belt_items.gd

var _c: Conveyor
var _bag: Inventory
var _drops: Drops
var _vitals: Node
var _f := 0
var _fails := 0


func _initialize() -> void:
	_bag = Inventory.new()
	_bag.name = "Inventory"
	root.add_child(_bag)
	_c = Conveyor.new()
	_c.name = "Conveyor"
	_c.inventory_path = ^"../Inventory"
	root.add_child(_c)
	_c.set_process(false)
	_drops = Drops.new()
	_drops.name = "Drops"
	_drops.inventory_path = ^"../Inventory"
	root.add_child(_drops)
	_vitals = (load("res://scripts/SCRIPT_vitals.gd") as GDScript).new()
	_vitals.name = "Vitals"
	root.add_child(_vitals)
	_vitals.set_process(false)


func _check(what: String, ok: bool, detail := "") -> void:
	print("belt items: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _run(seconds: float) -> void:
	for i in int(seconds * 60.0):
		_c.advance(1.0 / 60.0)


func _kinds(b: Conveyor.Belt) -> Array:
	var n := [0, 0]
	for id in b.ids:
		n[Conveyor.kind_of(id)] += 1
	return n


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	var c := _c
	var k := Conveyor.SCALE
	var about := Basis(Vector3.UP, PI)
	for i in Inventory.BAG:
		_bag.slots[i] = null
	# maker -> refiner -> storage -> taker
	var maker := c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3(0, 0, 0) * k))
	var refiner := c.add_part(Conveyor.REFINER, Transform3D(about, Vector3(34, 0, 0) * k))
	var store := c.add_part(Conveyor.STORAGE, Transform3D(about, Vector3(68, 0, 0) * k))
	var raw := c.add_belt(maker.outs[0], refiner.ins[0])
	var done := c.add_belt(refiner.outs[0], store.ins[0])
	_run(20.0)
	var a := _kinds(raw)
	var b := _kinds(done)
	_check("fragments before the refiner, cans after it", a[0] > 0 and a[1] == 0 and b[1] > 0 and b[0] == 0, "(%s then %s)" % [a, b])
	c._show_items()
	_check("fragments drawn as sprites, cans as cans", c._fragments.multimesh.visible_instance_count == a[0] and c._items.multimesh.visible_instance_count == b[1],
			"(%d sprites, %d cans)" % [c._fragments.multimesh.visible_instance_count, c._items.multimesh.visible_instance_count])
	var kept := 0
	for slot: Variant in store.slots:
		if slot != null and String(slot[0]) == Conveyor.CAN_ITEM:
			kept += int(slot[1])
	_check("the storage keeps cans as cans", kept > 0 and c.stored(store) == kept, "(%d)" % kept)
	# A second storage fed straight from a producer keeps fragments.
	var maker2 := c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3(0, 0, 30) * k))
	var store2 := c.add_part(Conveyor.STORAGE, Transform3D(about, Vector3(34, 0, 30) * k))
	c.add_belt(maker2.outs[0], store2.ins[0])
	_run(15.0)
	var bits := 0
	for slot: Variant in store2.slots:
		if slot != null and String(slot[0]) == Conveyor.FRAGMENT_ITEM:
			bits += int(slot[1])
	_check("and fragments as fragments", bits > 0 and c.stored(store2) == bits, "(%d)" % bits)

	# PICKED OFF THE LINE: looked at from a metre and a half off.
	for which in 2:
		var belt: Conveyor.Belt = [raw, done][which]
		var i := belt.ids.size() / 2
		var at := c.to_global(c.along(belt, belt.at[i]).origin + Vector3.UP * c.item_height * 0.5)
		var from := at + Vector3(0.3, 0.9, 1.2)
		var item := [Conveyor.FRAGMENT_ITEM, Conveyor.CAN_ITEM][which] as String
		var before := belt.ids.size()
		var had := _bag.count_of(item)
		var found := c.thing_at(from, at - from)
		var same: bool = not found.is_empty() and found["belt"] == belt and int(found["index"]) == i
		var label := c.use_label() if c.can_use(from, at - from) else ""
		var took := c.try_use(from, at - from)
		_check("a %s is picked off the line" % item, same and took and belt.ids.size() == before - 1 and _bag.count_of(item) == had + 1, "(\"%s\")" % label)
	_check("not from across the yard", c.thing_at(Vector3(0, 30, 0), Vector3.DOWN).is_empty())
	_check("nor looking away", not c.try_use(c.to_global(c.along(raw, raw.at[0]).origin) + Vector3(0, 1, 1), Vector3.UP))
	_run(5.0)
	_check("the line runs on after", raw.ids.size() > 0 and done.ids.size() > 0)

	# DROPPED, AND PICKED UP AGAIN.
	for i in Inventory.BAG:
		_bag.slots[i] = null
	_bag.add(Conveyor.CAN_ITEM, 5)
	_bag.selected = 0
	var spot := Vector3(3, 0, 50)
	var one := _drops.drop_selected(spot)
	_check("one dropped", one == 1 and _bag.count_of(Conveyor.CAN_ITEM) == 4 and _drops.piles.size() == 1)
	_drops.drop_selected(spot + Vector3(0.2, 0, 0))
	_check("another on it joins the pile", _drops.piles.size() == 1 and int(_drops.piles[0]["count"]) == 2)
	var rest := _drops.drop_selected(spot + Vector3(4, 0, 0), true)
	_check("the whole stack, with run held", rest == 3 and _bag.count_of(Conveyor.CAN_ITEM) == 0 and _drops.piles.size() == 2 and _bag.slots[0] == null)
	_check("nothing in the hand, nothing dropped", _drops.drop_selected(spot) == 0)
	var kept_rows := _drops.saved()
	var eye := spot + Vector3(0, 1.6, 1.5)
	var see := spot + Vector3.UP * 0.2 - eye
	var says := _drops.use_label() if _drops.can_use(eye, see) else ""
	_check("picked up by looking at it", _drops.try_use(eye, see) and _bag.count_of(Conveyor.CAN_ITEM) == 2 and _drops.piles.size() == 1, "(\"%s\")" % says)
	_check("not by looking at the sky", not _drops.try_use(eye, Vector3.UP))
	_drops.restore(kept_rows)
	_check("what lay about comes back from a save", _drops.piles.size() == 2 and int(_drops.piles[0]["count"]) == 2 and int(_drops.piles[1]["count"]) == 3)
	# (A full bag takes what it can.)
	for i in Inventory.BAG:
		_bag.slots[i] = ["stone", Inventory.STACK]
	_check("a full bag picks nothing up", not _drops.try_use(eye, see) and _drops.piles.size() == 2)
	var p := c.thing_at(c.to_global(c.along(raw, raw.at[0]).origin) + Vector3(0, 1, 0), Vector3.DOWN)
	var n := raw.ids.size()
	_check("nor off the line", not p.is_empty() and not c.pick(p) and raw.ids.size() == n)

	# DROPPED OUT OF THE OPEN BAG.
	_drops.restore([])
	for i in Inventory.BAG:
		_bag.slots[i] = null
	_bag.slots[9] = [Conveyor.CAN_ITEM, 6]
	_bag.slots[10] = [Conveyor.FRAGMENT_ITEM, 4]
	_bag.slots[11] = ["stone", 8]
	_bag.set_open(true)
	_bag._open_menu(9)
	_bag._menu_do(9, "DROP ONE")
	_check("the little menu's DROP ONE", _bag.slots[9] == [Conveyor.CAN_ITEM, 5] and _drops.piles.size() == 1 and int(_drops.piles[0]["count"]) == 1)
	_bag._menu_do(9, "DROP ALL")
	_check("and DROP ALL", _bag.slots[9] == null and int(_drops.piles[0]["count"]) == 6)
	_bag._hover = 10
	var z := InputEventAction.new()
	z.action = &"wv_drop"
	z.pressed = true
	_bag._input(z)
	_check("Z on the slot pointed at", _bag.slots[10] == [Conveyor.FRAGMENT_ITEM, 3] and _drops.piles.size() == 2)
	PadNav.fake_buttons = {JOY_BUTTON_Y: true}
	_bag._pad_on = true
	_bag._pad()
	PadNav.fake_buttons = {}
	_check("Y on a controller", _bag.slots[10] == [Conveyor.FRAGMENT_ITEM, 2] and int(_drops.piles[1]["count"]) == 2)
	_bag._slot_take_or_put(11)
	var out := InputEventMouseButton.new()
	out.button_index = MOUSE_BUTTON_RIGHT
	out.pressed = true
	out.position = Vector2(3, 3)
	_bag._on_gui_input(out)
	var one_out: bool = _bag._held != null and int(_bag._held[1]) == 7
	out.button_index = MOUSE_BUTTON_LEFT
	_bag._on_gui_input(out)
	_check("a stack on the cursor clicked out of the bag: one (right), then all", one_out and _bag._held == null and _drops.piles.size() == 3
			and int(_drops.piles[2]["count"]) == 8 and Inventory.menu_open)
	_bag.set_open(false)

	# WOLF COLA.
	for what: String in ["health", "hunger", "stamina", "oxygen", "hydration"]:
		_vitals.set(what, 7.0)
	_vitals.set("fatigue", 80.0)
	_vitals.set("psychosis", 66.0)
	_vitals.call(&"heal_all")
	var well := float(_vitals.get("fatigue")) == 0.0 and float(_vitals.get("psychosis")) == 0.0
	for what: String in ["health", "hunger", "stamina", "oxygen", "hydration"]:
		well = well and float(_vitals.get(what)) == 100.0
	_check("a wolf cola puts everything right", well)
	var hand: GDScript = load("res://scripts/world/SCRIPT_sword_play.gd")
	var food: Dictionary = hand.get_script_constant_map()["FOOD"]
	_check("and is drunk out of the hand", food.has(Conveyor.CAN_ITEM) and not food.has(Conveyor.FRAGMENT_ITEM))

	print("belt items: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(_fails)
	return true
