extends SceneTree

# THE CONVEYOR BUILT BY HAND, in the game itself: the things are made for
# nothing, a producer and a consumer are set down facing each other where the
# eye's ray lands, the belt in hand finds their mouths and runs between them by
# way of a pin, cans cross it, the whole is saved and brought back, and the
# remove button takes it away again (the machines back into the bag).
# With --out=DIR, a picture of it standing on the island.
#
#   godot --headless --path . --script res://tests/CHECK_conveyor_build.gd

var _scene: Node
var _step := 0
var _fails := 0
var _a := Vector3.ZERO
var _b := Vector3.ZERO
var _out := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6) + "/"
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool) -> void:
	print("conveyor build: %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _facing(from: Vector3, to: Vector3) -> Basis:
	var d := (from - to).normalized()      # the machine's own +x: away from what it faces
	return Basis(Vector3.UP, atan2(-d.z, d.x))


func _process(_d: float) -> bool:
	var ex: CharacterBody3D = _scene.get_node("Explorer")
	if not ex.arrived or _scene.has_node("LoadingCover"):
		return false
	var c: Conveyor = _scene.get_node("Conveyor")
	var bag: Inventory = _scene.get_node("Inventory")
	var title: TitleMenu = _scene.get_node("TitleMenu")
	_step += 1
	if _step == 5:
		Vitals.debug = false
		var made := 0
		for i in Inventory.RECIPES.size():
			if String(Inventory.RECIPES[i]["makes"]).begins_with("conv_") and (Inventory.RECIPES[i]["needs"] as Dictionary).is_empty() and bag.craft(i):
				made += 1
		_check("the four things made for nothing (%d)" % made, made == 4 and bag.count_of("conv_belt") == 1 and bag.count_of("conv_splitter") == 1)
		# Held, each for a few frames: its ghost, or the belt's hint, with the game's own eye.
		for i in bag.slots.size():
			if bag.slots[i] != null and String(bag.slots[i][0]) == "conv_splitter":
				bag.selected = i
	if _step == 9:
		_check("a machine in hand: %s" % c.holding(), c.holding() == "conv_splitter" and c.get(&"_ghost") != null)
		for i in bag.slots.size():
			if bag.slots[i] != null and String(bag.slots[i][0]) == "conv_belt":
				bag.selected = i
	if _step == 13:
		_check("the belt in hand: \"%s\"" % (c.get(&"_hint") as Label).text, c.holding() == "conv_belt" and (c.get(&"_hint") as Label).visible)
		# Two spots on the ground near the start, found as the eye would find them.
		var here := ex.global_position
		var plan_a := c.aim_part(Conveyor.PRODUCER, here + Vector3(4, 12, 0), Vector3.DOWN)
		var plan_b := c.aim_part(Conveyor.CONSUMER, here + Vector3(4, 12, 16), Vector3.DOWN)
		_check("the eye's ray finds ground for both", not plan_a.is_empty() and not plan_b.is_empty())
		_a = (plan_a["at"] as Transform3D).origin
		_b = (plan_b["at"] as Transform3D).origin
		var maker := c.set_down(Conveyor.PRODUCER, Transform3D(_facing(_a, _b), _a))
		var taker := c.set_down(Conveyor.CONSUMER, Transform3D(_facing(_b, _a), _b))
		var crowded := c.aim_part(Conveyor.CONSUMER, _a + Vector3(1, 12, 0), Vector3.DOWN)
		_check("no machine on top of another", not crowded.is_empty() and not bool(crowded["free"]))
		# The belt: each mouth found by looking at it from between the two.
		var mid := (_a + _b) * 0.5 + Vector3(3, 2.2, 0)
		var from_port := c.port_at(mid, (_a + Vector3.UP * 2.2 - mid), -1)
		var to_port := c.port_at(mid, (_b + Vector3.UP * 2.2 - mid), 0, maker)
		_check("both mouths found by looking", from_port == maker.outs[0] and to_port == taker.ins[0])
		var pin := (_a + _b) * 0.5 + Vector3(2.5, 1.75, 0)
		var belt := c.add_belt(from_port, to_port, PackedVector3Array([pin]))
		_check("a belt by way of a pin (%.1f m)" % belt.length, belt != null and belt.length > 15.0 and c.port_at(mid, (_a + Vector3.UP * 2.2 - mid)) == null)
	if _step == 14 and _out != "":
		var cam := Camera3D.new()
		_scene.add_child(cam)
		cam.look_at_from_position((_a + _b) * 0.5 + Vector3(15, 7, -3), (_a + _b) * 0.5 + Vector3(0, 1.5, 0))
		cam.make_current()
		for i in 60 * 12:
			c.advance(1.0 / 60.0)
	if _step == 30:
		if _out != "":
			root.get_texture().get_image().save_png(_out + "conveyor_in_game.png")
		for i in 60 * 30:
			c.advance(1.0 / 60.0)
		_check("cans cross it: made %d, taken %d, riding %d" % [c.made, c.parts[1].count, c.riding()], c.parts[1].count > 20 and c.made == c.parts[1].count + c.riding())
		var legs: MultiMesh = (c.get(&"_supports") as MultiMeshInstance3D).multimesh
		_check("legs under it (%d)" % legs.instance_count, legs.instance_count >= 2)
		_check("saved", title.save_game())
		c.clear()
	if _step == 34:
		_check("cleared", c.parts.is_empty() and c.belts.is_empty())
		_check("loaded", title.load_game())
	if _step == 38:
		_check("back: %d machines, %d belt" % [c.parts.size(), c.belts.size()], c.parts.size() == 2 and c.belts.size() == 1 and c.belts[0].via.size() == 1)
		var had := bag.count_of("conv_producer")
		var eye := (_a + _b) * 0.5 + Vector3(6, 2.5, 0)
		_check("remove: the belt", c.remove_at(eye, (_a + _b) * 0.5 + Vector3(2.5, 1.75, 0) - eye) and c.belts.is_empty() and c.parts.size() == 2)
		_check("remove: the producer, back in the bag", c.remove_at(eye, _a + Vector3.UP * 1.5 - eye) and c.parts.size() == 1 and bag.count_of("conv_producer") == had + 1)
		_check("nothing more there to remove", not c.remove_at(eye, _a + Vector3.UP * 1.5 - eye))
	if _step == 42:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TitleMenu.SAVE))
		print("conveyor build: %s" % ("all fine" if _fails == 0 else "%d FAILED" % _fails))
		quit(1 if _fails > 0 else 0)
		return true
	return false
