extends SceneTree

# THE NEW BELT KIT (assets/conveyor/belt_kit.glb; SCRIPT_conveyor.gd): every
# machine's mouths are where the model's are; LEGS ARE STACKED, NOT STRETCHED
# (a leg at its own size, extensions under it to the ground); a storage keeps
# and gives back in order; a refiner holds each a while.
#
#   godot --headless --path . --script res://tests/CHECK_belt_kit.gd

var _c: Conveyor
var _f := 0
var _fails := 0


func _initialize() -> void:
	_c = Conveyor.new()
	root.add_child(_c)
	_c.set_process(false)


func _check(what: String, ok: bool, detail := "") -> void:
	print("belt kit: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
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
	for kind: StringName in Conveyor.PIECE_OF:
		var model := c.part_model(kind)
		# (Measured as the kit was made: the model is `Conveyor.SCALE` of that.)
		var k := Conveyor.SCALE
		var shown: AABB = model.transform * model.mesh.get_aabb()
		var box := AABB(shown.position / k, shown.size / k)
		var fine := absf(box.position.y + 1.0) < 0.01
		var says := ""
		for mouth: Array in Conveyor.MOUTHS[kind]:
			var open_at := (mouth[0] as Vector2).x + (mouth[1] as Vector3).x * Conveyor.MOUTH_DEEP
			var edge := box.end.x if (mouth[1] as Vector3).x > 0.0 else box.position.x
			fine = fine and absf(open_at - edge) < 0.05 and ((mouth[1] as Vector3).x > 0.0) != bool(mouth[2])
			says += " %.2f/%.2f" % [open_at, edge]
		var solid := AABB()
		for body: Array in Conveyor.BODIES[kind]:
			var one := AABB((body[1] as Vector3) - (body[0] as Vector3) * 0.5, body[0])
			solid = one if solid.size == Vector3.ZERO else solid.merge(one)
		fine = fine and absf(solid.position.x - box.position.x) < 0.1 and absf(solid.end.x - box.end.x) < 0.1 \
				and absf(solid.position.z - box.position.z) < 0.1 and absf(solid.end.z - box.end.z) < 0.1 and absf(solid.position.y) < 0.01
		_check("%s: legs a metre under its floor, mouths at its ends, its body the model's size" % kind, fine, "(%s )" % says)
		model.free()
	var about := Basis(Vector3.UP, PI)
	var s := Conveyor.SCALE
	# THE SIZE OF IT: a leg and the belt on it, half as tall as the player.
	var slice := c.belt_model(1.0)
	var belt_box := slice.mesh.get_aabb()
	_check("a leg with its belt on it stands half the player's height", absf(belt_box.end.y - 0.9) < 0.01 and absf(float(c.get(&"_support_tall")) + belt_box.size.y - 0.9) < 0.01,
			"(the frame's top %.3f m up, the leg %.3f m and the frame %.3f; the player %.1f)" % [belt_box.end.y, float(c.get(&"_support_tall")), belt_box.size.y, Conveyor.PLAYER_TALL])
	slice.free()
	var maker := c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3.ZERO))
	var taker := c.add_part(Conveyor.CONSUMER, Transform3D(about, Vector3(40, 0, 0) * s))
	c.add_belt(maker.outs[0], taker.ins[0])
	var stand := c.supports()
	_check("a low belt: legs, and no extensions (the leg reaches)", stand.x >= 6 and stand.y == 0, "(%d legs, %d extensions)" % [stand.x, stand.y])
	# (Asked of the script, not of the MultiMesh: with no screen it keeps nothing.)
	var legs: Array = c.stood()[0]
	var whole := true
	for xf: Transform3D in legs:
		whole = whole and xf.basis.get_scale().is_equal_approx(Vector3.ONE * s)
	_check("  at their own size", whole)
	c.clear()
	maker = c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3.ZERO))
	taker = c.add_part(Conveyor.CONSUMER, Transform3D(about, Vector3(90, 0, 0) * s))
	var top := 1.75 * s
	c.add_belt(maker.outs[0], taker.ins[0], PackedVector3Array([Vector3(25 * s, top + 6.4 * s, 0), Vector3(65 * s, top + 6.4 * s, 0)]))
	stand = c.supports()
	legs = c.stood()[0]
	var more: Array = c.stood()[1]
	whole = true
	var highest := 0
	var by_leg := {}
	for xf: Transform3D in more:
		whole = whole and xf.basis.get_scale().is_equal_approx(Vector3.ONE * s)
		var key := "%.2f %.2f" % [xf.origin.x, xf.origin.z]
		by_leg[key] = int(by_leg.get(key, 0)) + 1
		highest = maxi(highest, by_leg[key])
	var joined := true
	for xf: Transform3D in legs:
		whole = whole and xf.basis.get_scale().is_equal_approx(Vector3.ONE * s)
		var foot := (xf * (c.get(&"_support_xf") as Transform3D).affine_inverse()).origin.y
		if foot > 3.0 * s:
			var met := false
			for under: Transform3D in more:
				var e := under * (c.get(&"_ext_xf") as Transform3D).affine_inverse()
				if Vector2(e.origin.x - xf.origin.x, e.origin.z - xf.origin.z).length() < 0.05 and absf(e.origin.y - foot) < 0.01:
					met = true
			joined = joined and met
	_check("a belt two extensions higher: two extensions under each leg of the raised run, none stretched", highest == 2 and whole and stand.y > 10,
			"(%d legs, %d extensions, at most %d to a leg)" % [stand.x, stand.y, highest])
	_check("  each extension's top at the foot of what stands on it", joined)
	# A STORAGE: puts away what comes until it is full, and then passes it on.
	c.clear()
	c.storage_slots = 2
	maker = c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3.ZERO))
	var store := c.add_part(Conveyor.STORAGE, Transform3D(about, Vector3(24, 0, 0) * s))
	taker = c.add_part(Conveyor.CONSUMER, Transform3D(about, Vector3(48, 0, 0) * s))
	c.add_belt(maker.outs[0], store.ins[0])
	c.add_belt(store.outs[0], taker.ins[0])
	var room := 2 * Inventory.STACK
	_run(40.0)
	_check("a storage filling: everything that reaches it is put away, nothing comes out", c.stored(store) > 30 and c.stored(store) < room
			and taker.count == 0 and c.belts[1].at.is_empty() and c.made == c.riding() + c.stored(store), "(%d put away of %d, %d made)" % [c.stored(store), room, c.made])
	_run(120.0)
	_check("full, it spills over into its way out", c.stored(store) == room and store.spilled > 20 and taker.count > 10
			and c.made == c.riding() + room + taker.count, "(%d kept, %d passed on, %d taken)" % [c.stored(store), store.spilled, taker.count])
	# (Straight from a producer: fragments. See CHECK_belt_items.gd for cans.)
	_check("  what it kept is fragments, stacked as the bag stacks", store.slots.size() == 2 and store.slots[0] == [Conveyor.FRAGMENT_ITEM, Inventory.STACK] and store.slots[1] == [Conveyor.FRAGMENT_ITEM, Inventory.STACK]
			and Inventory.ITEMS.has(Conveyor.FRAGMENT_ITEM) and ResourceLoader.exists(String(Inventory.ITEMS[Conveyor.FRAGMENT_ITEM]["icon"])))
	taker.jammed = true
	_run(120.0)
	var made := c.made
	_run(10.0)
	_check("  full and its way out shut: the belt backs up and the producer stops", c.made == made)
	# (A stack taken out by hand: there is room again, and it is put away again.)
	taker.jammed = false
	store.slots[1] = null
	var spilled := store.spilled
	_run(30.0)
	_check("  a stack taken out: it fills that again before it passes any more on", c.stored(store) > Inventory.STACK and c.stored(store) <= room,
			"(%d kept, %d more passed on while filling)" % [c.stored(store), store.spilled - spilled])
	var held := c.saved()
	var had := c.stored(store)
	c.restore(held)
	_check("  saved and put back with what it holds", c.parts[1].kind == Conveyor.STORAGE and c.stored(c.parts[1]) == had, "(%d)" % had)
	c.storage_slots = 9
	c.clear()
	maker = c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3.ZERO))
	var refiner := c.add_part(Conveyor.REFINER, Transform3D(about, Vector3(24, 0, 0) * s))
	taker = c.add_part(Conveyor.CONSUMER, Transform3D(about, Vector3(48, 0, 0) * s))
	c.add_belt(maker.outs[0], refiner.ins[0])
	c.add_belt(refiner.outs[0], taker.ins[0])
	_run(60.0)
	var before := taker.count
	_run(60.0)
	var rate := float(taker.count - before) / 60.0
	_check("a refiner passes one every %.1f s" % c.refine_seconds, absf(rate - 1.0 / c.refine_seconds) < 0.05 and c.made == c.riding() + refiner.held.size() + taker.count,
			"(%.2f a second out, %.2f made)" % [rate, maker.rate])
	var kept := c.saved()
	var n := refiner.held.size()
	c.restore(kept)
	_check("saved and put back: three machines, two belts, the refiner's %d" % n, c.parts.size() == 3 and c.belts.size() == 2 and c.parts[1].kind == Conveyor.REFINER and c.parts[1].held.size() == n)
	print("belt kit: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
