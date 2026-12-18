extends SceneTree

# A BELT'S OPEN END (SCRIPT_conveyor.gd): it ends round a roller with no
# machine there; what reaches it falls onto a pile; stood by the pile it is
# drawn up into the bag; it is kept in a save; it can be taken up again and
# carried on. AND a belt in hand is shown even with nowhere to pin it.
#
#   godot --headless --path . --script res://tests/CHECK_belt_end.gd

var _c: Conveyor
var _bag: Inventory
var _drops: Drops
var _f := 0
var _fails := 0


func _initialize() -> void:
	_bag = Inventory.new()
	_bag.name = "Inventory"
	root.add_child(_bag)
	_drops = Drops.new()
	_drops.name = "Drops"
	_drops.inventory_path = ^"../Inventory"
	root.add_child(_drops)
	_c = Conveyor.new()
	_c.name = "Conveyor"
	_c.inventory_path = ^"../Inventory"
	root.add_child(_c)
	_c.set_process(false)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()


func _check(what: String, ok: bool, detail := "") -> void:
	print("belt end: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _run(seconds: float) -> void:
	for i in int(seconds * 60.0):
		_c.advance(1.0 / 60.0)


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	var c := _c
	var k := Conveyor.SCALE
	var about := Basis(Vector3.UP, PI)
	for i in Inventory.BAG:
		_bag.slots[i] = null
	var maker := c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3.ZERO))
	var out := maker.outs[0]
	var top: float = out.place().y
	var end := out.place() + out.heading() * 6.0
	var b := c.add_open_belt(out, PackedVector3Array([end]))
	_check("a belt laid to an open end", b != null and b.to == null and out.belt == b and absf(b.length - 6.0) < 0.1 and c.belts.size() == 1, "(%.2f m)" % (b.length if b != null else 0.0))
	var drum := b.node.get_node_or_null(^"Roller") as MeshInstance3D
	var size := c.roller()
	_check("round a roller at its end, its top level with the belt", drum != null and absf(drum.position.y + size.x - top) < 0.01
			and drum.position.distance_to(end - Vector3.UP * size.x) < 0.05 and size.y > 0.2, "(radius %.2f, %.2f wide)" % [size.x, size.y])
	_check("a light over it", b.node.get_node_or_null(^"Handle") != null)
	_run(30.0)
	var fell := b.pile.x
	_check("what reaches the end falls onto the pile", fell > 20 and b.pile.y == 0 and c.made == fell + b.ids.size(), "(%d fell, %d riding, %d made)" % [fell, b.ids.size(), c.made])
	var heap := c.pile_at(b)
	_check("the pile on the ground just past the roller", absf(heap.y) < 0.01 and Vector2(heap.x - end.x, heap.z - end.z).length() < 0.6
			and (heap - end).dot(out.heading()) > 0.0)
	c._show_items()
	_check("drawn: the pile and what rides", c._fragments.multimesh.visible_instance_count == fell + b.ids.size())
	b.pile = Vector2i(5000, 300)
	c._show_items()
	_check("a great pile is drawn only so far, and is wider", c._fragments.multimesh.visible_instance_count + c._items.multimesh.visible_instance_count == c.pile_drawn + b.ids.size()
			and c._items.multimesh.visible_instance_count > 0 and c.pile_radius(5300) > c.pile_radius(40) * 4.0, "(%.2f m)" % c.pile_radius(5300))
	b.pile = Vector2i(fell, 3)

	# DRAWN UP: not from afar, then stood by it.
	var far := c._vacuum(c.to_global(heap) + Vector3(30, 0, 0), 1.0)
	var got := 0
	for i in 120:
		got += c._vacuum(c.to_global(heap) + Vector3(0.8, 0.9, 0), 1.0 / 60.0)
	_check("stood by the pile, it is drawn up into the bag", far == 0 and got == fell + 3 and b.pile == Vector2i.ZERO
			and _bag.count_of(Conveyor.FRAGMENT_ITEM) == fell and _bag.count_of(Conveyor.CAN_ITEM) == 3, "(%d)" % got)
	for i in Inventory.BAG:
		_bag.slots[i] = ["stone", Inventory.STACK]
	b.pile = Vector2i(10, 0)
	_check("not into a full bag", c._vacuum(c.to_global(heap), 1.0) == 0 and b.pile == Vector2i(10, 0))
	for i in Inventory.BAG:
		_bag.slots[i] = null

	# KEPT.
	var kept := c.saved()
	c.restore(kept)
	var again: Conveyor.Belt = c.belts[0] if c.belts.size() == 1 else null
	_check("kept in a save, pile and all", again != null and again.to == null and again.pile == Vector2i(10, 0) and absf(again.length - 6.0) < 0.1
			and again.node.get_node_or_null(^"Roller") != null)
	b = again
	out = c.parts[0].outs[0]

	# TAKEN UP AGAIN, with a belt in hand.
	_bag.slots[0] = [Conveyor.BELT_ITEM, 1]
	_bag.selected = 0
	var eye := c.to_global(end) + Vector3(1.5, 1.2, 0.5)
	var seen := c.open_end_at(eye, c.to_global(end) - eye)
	_check("its end is found by looking at it, and not by looking away", seen == b and c.open_end_at(eye, Vector3.UP) == null)
	c._build_belt(eye, c.to_global(end) - eye, true)
	_check("used, the belt is in hand again from where it ended", c.belts.is_empty() and c._from == out and c._pins.size() == 1 and c._pins[0].distance_to(end) < 0.01
			and out.belt == null)
	_check("and its pile lies there to be picked up", _drops.piles.size() == 1 and int(_drops.piles[0]["count"]) == 10)

	# SHOWN WITH NOWHERE TO PIN IT (the eye on the sky: no ground, no mouth).
	c._from = out
	c._pins.clear()
	c._preview_key = ""
	c._build_belt(eye, Vector3.UP, false)
	var stub: AABB = c._preview.mesh.get_aabb() if c._preview.mesh != null else AABB()
	_check("a belt just begun is shown, a short way out of its mouth", c._preview.visible and stub.get_longest_axis_size() > 1.0 and stub.get_longest_axis_size() < 3.0,
			"(%.2f m)" % stub.get_longest_axis_size())
	c._pins.append(out.place() + out.heading() * 4.0)
	c._build_belt(eye, Vector3.UP, false)
	stub = c._preview.mesh.get_aabb()
	_check("and one pinned, as far as its pin", c._preview.visible and stub.get_longest_axis_size() > 3.8, "(%.2f m)" % stub.get_longest_axis_size())

	# ENDED OPEN BY HAND.
	c._end_ok = true
	c._end_at = out.place() + out.heading() * 8.0
	c._preview_ok = true
	var made := c.end_open()
	_check("ended open where it is looked at, by way of its pin", made != null and made.to == null and made.via.size() == 2 and absf(made.length - 8.0) < 0.1 and c._from == null)
	var taker := c.add_part(Conveyor.CONSUMER, Transform3D(about, Vector3(0, 0, 30)))
	c._from = taker.ins[0]
	c._end_ok = true
	_check("not from a mouth that takes", c.end_open() == null and c.belts.size() == 1)
	c._from = null
	c.remove_belt(made)
	_check("taken away, its mouth is free", out.belt == null and c.belts.is_empty())

	print("belt end: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(_fails)
	return true
