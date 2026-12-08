extends SceneTree

# A MENU'S CLICK IS THE MENU'S (the user: "the first chest you encounter wont
# close long enough to let you take it, keeps reopening"). A click outside the
# loot screen shuts it; the same click, the box still in view, opened it again.
# With the eye on the cargo box:
#   - used, its screen comes up;
#   - shut with the use button down (the click that shut it): the box stays
#     shut, and nothing in the world is to be used while the button is held;
#   - the button let go: the next click is the world's again, and opens it.
#
#   godot --headless --path . --script res://tests/CHECK_menu_click.gd

var _scene: Node
var _fails := 0
var _step := 0
var _t := 0.0
var _crate: CargoBox
var _hand: Node
var _bag: Inventory


func _check(what: String, ok: bool, detail := "") -> void:
	print("menu click: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _aim() -> void:
	var cam := root.get_camera_3d()
	var mid := _crate.global_position + Vector3(0, 0.6, 0)
	var from := mid + Vector3(0, 0.9, 2.2)
	cam.global_transform = Transform3D(Basis.looking_at(mid - from, Vector3.UP), from)


func _process(dt: float) -> bool:
	_t += dt
	match _step:
		0:
			if Time.get_ticks_msec() < 40000:
				return false
			_crate = _scene.get_node("CargoBox") as CargoBox
			_hand = _scene.get_node("SwordPlay")
			_bag = _scene.get_node("Inventory") as Inventory
			_scene.get_node("Explorer").process_mode = Node.PROCESS_MODE_DISABLED
			for n in ["LoadingCover"]:
				if _scene.has_node(n):
					_scene.get_node(n).queue_free()
			TitleMenu.menu_open = false
			_aim()
			_check("the box is looked at", _crate.can_use(root.get_camera_3d().global_position, -root.get_camera_3d().global_basis.z))
			_crate.try_use(root.get_camera_3d().global_position, -root.get_camera_3d().global_basis.z)
			_step = 1
			_t = 0.0
		1:
			_aim()
			if _t < 1.0:
				return false
			_check("used, its screen comes up", Inventory.looting and _crate.open)
			# Shut by a click: the use button is down as it shuts.
			Input.action_press(&"wv_attack")
			_bag.set_open(false)
			_step = 2
			_t = 0.0
		2:
			_aim()
			if _t < 1.2:
				return false
			_check("shut by a click, it stays shut while the button is held", not _crate.open and not Inventory.looting, "(open %s, screen %s)" % [_crate.open, Inventory.looting])
			_check("nothing in the world is used meanwhile", not bool(_hand.call(&"_mouse_ready")))
			Input.action_release(&"wv_attack")
			_step = 3
			_t = 0.0
		3:
			_aim()
			if _t < 0.3:
				return false
			_check("let go, the world's clicks are its own again", bool(_hand.call(&"_mouse_ready")) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
			Input.action_press(&"wv_attack")
			_step = 4
			_t = 0.0
		4:
			_aim()
			if _t < 1.0:
				return false
			Input.action_release(&"wv_attack")
			_check("and the next click opens it", _crate.open and Inventory.looting)
			print("menu click: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
