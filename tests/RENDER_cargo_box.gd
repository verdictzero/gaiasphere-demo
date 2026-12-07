extends SceneTree

# THE SHUTTLE'S CARGO BOX in the whole world (the user: "drop one of these boxes
# in the trail the shuttle crash left, make it openable and lootable, have the
# multitool in it instead of the player already having it"): the game starts
# with no multitool; the box lies on dry ground in the gouge; looked at and
# used it opens and the loot transfer screen comes up (the user: "the multi tool
# / loot should be in a n inventory loot transfer screen, it should never be
# shown in the box"); the multitool is moved to the bag through it.
# Shots to --out: cargo_box_0_shut, _1_loot, _2_taken, _3_trail.
#
#   godot --path . --script res://tests/RENDER_cargo_box.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _fails := 0
var _box: CargoBox


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("cargo box: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _view(from: Vector3, to: Vector3) -> void:
	var explorer := _scene.get_node("Explorer")
	var cam := root.get_camera_3d()
	explorer.flying = true
	explorer.velocity = Vector3.ZERO
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := to - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _click(at: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	(_scene.get_node("Inventory") as Inventory)._on_gui_input(press)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(_out.path_join("cargo_box_" + name + ".png"))


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	var bag: Inventory = _scene.get_node("Inventory")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover"):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 10.5
			enviro.set_weather("clear", 0.0)
			_box = _scene.get_node_or_null("CargoBox") as CargoBox
			_check("there is a cargo box", _box != null)
			if _box == null:
				return true
			_check("the game starts with no multitool", bag.count_of("multitool") == 0)
			var water := _scene.get_node("RiverWater")
			var level := float(water.call(&"world_level_at", _box.global_position))
			var ground := float(_scene.get_node("GaiaSphere").call(&"height_at", _box.global_position, -1e9))
			_check("it lies on dry ground", (is_nan(level) or _box.global_position.y > level + 0.5) and absf(ground - _box.global_position.y) < 0.6,
					"(at %s; the ground %.2f, the water %s)" % [_box.global_position, ground, level])
			var at := _box.global_position
			_view(at + Vector3(3.2, 1.9, 3.0), at + Vector3(0, 0.7, 0))
			_step = 0
			_wait = 200
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var cam := root.get_camera_3d()
	var from := cam.global_position
	var dir := -cam.global_basis.z
	match _step:
		0:
			_check("looked at: it can be opened", _box.can_use(from, dir) and _box.use_label() == "OPEN THE CARGO BOX")
			_check("nothing of what it holds is shown in it", _box.find_child("Tool", true, false) == null and _box.has_loot())
			_shot("0_shut")
			_check("used: it opens", _box.try_use(from, dir) and _box.open and bag.count_of("multitool") == 0)
			_wait = 70
		1:
			_check("the loot screen is up, the multitool in the box's first slot",
					Inventory.menu_open and Inventory.looting and _box.slots[0] != null and _box.slots[0][0] == "multitool")
			_shot("1_loot")
			# A click on the box's first slot picks the multitool up; a click on the hotbar's first puts it down.
			_click(bag._slot_rect(Inventory.BAG).get_center())
			_check("clicked: it is on the cursor", bag._held != null and _box.slots[0] == null)
			_click(bag._slot_rect(0).get_center())
			_check("clicked into the bag: the multitool is in the bag", bag._held == null and bag.count_of("multitool") == 1 and not _box.has_loot())
			# Back the quick way, and out again with TAKE ALL.
			bag._slot_send(0)
			_check("sent back: it is in the box", bag.count_of("multitool") == 0 and _box.has_loot())
			_click(bag._all_rect().get_center())
			_check("TAKE ALL: it is in the bag", bag.count_of("multitool") == 1 and not _box.has_loot())
			_wait = 10
		2:
			_shot("2_taken")
			bag.set_open(false)
			_check("shut: no longer looting", not Inventory.menu_open and not Inventory.looting)
			var kept: Dictionary = _box.saved()
			_box.restore({})
			_check("a save from before the box, with the tool: the box is empty and found", not _box.has_loot() and _box.found)
			_box.restore(kept)
			var at := _box.global_position
			_view(at + Vector3(0, 14.0, 0) + (at - (_scene.get_node("CrashedShuttle") as Node3D).global_position).normalized() * 30.0, at)
			_wait = 60
		3:
			_shot("3_trail")
			print("cargo box: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			return true
	_step += 1
	return false
