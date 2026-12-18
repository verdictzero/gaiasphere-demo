extends SceneTree

# THE BAG AND CRAFTING ON A CONTROLLER, with a pretend pad (PadNav.fake_*): the
# bag opened, the d-pad onto a slot, A picks a stack up, right, A puts it down
# there; RB over to crafting, down a row, right a tab; B shuts it.
#
#   godot --headless --path . --script res://tests/CHECK_pad_menus.gd

var _bag: Inventory
var _n := 0
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("pad: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_bag = Inventory.new()
	root.add_child(_bag)
	PadNav.fake_buttons = {JOY_BUTTON_A: false}       # (a pad is there, nothing held)


## Hold `b` for one frame, then let go.
func _tap(b: JoyButton) -> void:
	PadNav.fake_buttons[b] = true


func _process(_d: float) -> bool:
	_n += 1
	for b in PadNav.fake_buttons.keys():
		PadNav.fake_buttons[b] = false
	match _n:
		3:
			_bag.slots[0] = ["log", 5]
			_bag.selected = 0
			_bag.set_open(true)
		5:
			_tap(JOY_BUTTON_DPAD_RIGHT)         # (the first move lights the slot in hand)
		7:
			_check("the first move lights the slot in hand", int(_bag.get("_hover")) == 0, "(%d)" % int(_bag.get("_hover")))
			_tap(JOY_BUTTON_A)
		9:
			_check("A opens its stack's little menu, MOVE lit", _bag.slots[0] != null and _bag.get("_held") == null and int(_bag.get("_menu_slot")) == 0 and int(_bag.get("_menu_row")) == 0)
			_tap(JOY_BUTTON_A)
		11:
			_check("A picks its stack up", _bag.slots[0] == null and _bag.get("_held") != null)
			_tap(JOY_BUTTON_DPAD_RIGHT)
		13:
			_check("right goes to the next slot", int(_bag.get("_hover")) == 1)
			_tap(JOY_BUTTON_A)
		15:
			_check("A puts it down there", _bag.slots[1] != null and String(_bag.slots[1][0]) == "log" and int(_bag.slots[1][1]) == 5 and _bag.get("_held") == null)
			_tap(JOY_BUTTON_DPAD_UP)
		17:
			_check("up goes from the hotbar into the bag's bottom row", int(_bag.get("_hover")) == Inventory.HOTBAR + 18 + 1, "(%d)" % int(_bag.get("_hover")))
			_tap(JOY_BUTTON_RIGHT_SHOULDER)
		19:
			var list: Array = _bag.call(&"_tab_recipes")
			_check("RB goes over to crafting, the first recipe lit", _bag.crafting and Inventory.menu_open and int(_bag.get("_craft_hover")) == int(list[0]))
			_tap(JOY_BUTTON_DPAD_DOWN)
		21:
			var list: Array = _bag.call(&"_tab_recipes")
			_check("down goes to the next recipe", int(_bag.get("_craft_hover")) == int(list[1]), "(%d)" % int(_bag.get("_craft_hover")))
			_tap(JOY_BUTTON_DPAD_RIGHT)
		23:
			_check("right goes to the next tab", int(_bag.get("_tab")) == 1)
			_tap(JOY_BUTTON_B)
		25:
			_check("B shuts it", not Inventory.menu_open)
			print("pad: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			return true
	return false
