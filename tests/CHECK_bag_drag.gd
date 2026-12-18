extends SceneTree

# DRAGGING IN THE BAG: press on a stack, drag, let go over another slot. Onto a
# different item they swap; onto a like stack they merge (the rest goes home);
# into the gap beside a slot it lands in that slot; off the slots it goes home.
# A click with no drag still picks it up, and a click onto another item swaps.
#
#   godot --headless --path . --script res://tests/CHECK_bag_drag.gd

var _bag: Inventory
var _frames := 0
var _fails := 0


func _initialize() -> void:
	_bag = Inventory.new()
	root.add_child(_bag)


func _ev_button(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	_bag._on_gui_input(ev)


func _ev_move(at: Vector2, held: bool) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	_bag._on_gui_input(ev)


func _drag(from: int, to_at: Vector2) -> void:
	var a := _bag._slot_rect(from).get_center()
	_ev_button(a, true)
	_ev_move(a.lerp(to_at, 0.5), true)
	_ev_move(to_at, true)
	_ev_button(to_at, false)


func _mid(i: int) -> Vector2:
	return _bag._slot_rect(i).get_center()


func _is(i: int, id: String, n: int) -> bool:
	var s: Variant = _bag.slots[i]
	return s != null and s[0] == id and int(s[1]) == n


func _check(what: String, ok: bool) -> void:
	print("[bag-drag] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _reset() -> void:
	for i in _bag.slots.size():
		_bag.slots[i] = null
	_bag._held = null
	_bag._from = -1


func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	_bag.set_open(true)

	_reset()
	_bag.slots[9] = ["log", 10]
	_bag.slots[12] = ["stone", 5]
	_drag(9, _mid(12))
	_check("drag onto another item swaps them", _is(12, "log", 10) and _is(9, "stone", 5) and _bag._held == null)

	_reset()
	_bag.slots[9] = ["log", 10]
	_drag(9, _mid(20))
	_check("drag onto an empty slot moves it", _is(20, "log", 10) and _bag.slots[9] == null and _bag._held == null)

	_reset()
	_bag.slots[9] = ["log", 60]
	_bag.slots[10] = ["log", 30]
	_drag(9, _mid(10))
	_check("drag onto a like stack merges, the rest goes home", _is(10, "log", 64) and _is(9, "log", 26) and _bag._held == null)

	_reset()
	_bag.slots[9] = ["log", 10]
	_bag.slots[12] = ["stone", 5]
	var r := _bag._slot_rect(12)
	_drag(9, Vector2(r.end.x + 3.0, r.get_center().y))     # (in the gap just right of slot 12)
	_check("a drop in the gap lands in the nearest slot", _is(12, "log", 10) and _is(9, "stone", 5))

	_reset()
	_bag.slots[9] = ["log", 10]
	_drag(9, Vector2(4, 4))
	_check("let go off the slots, it goes home", _is(9, "log", 10) and _bag._held == null)

	_reset()
	_bag.slots[9] = ["log", 10]
	_bag.slots[2] = ["berry", 3]
	_drag(9, _mid(2))
	_check("drag into the hotbar swaps and selects it", _is(2, "log", 10) and _is(9, "berry", 3) and _bag.selected == 2)

	_reset()
	_bag.slots[9] = ["log", 10]
	_bag.slots[12] = ["stone", 5]
	_ev_button(_mid(9), true)
	_ev_button(_mid(9), false)
	_check("a click with no drag opens its little menu", _bag._held == null and _is(9, "log", 10) and _bag._menu_slot == 9
			and _bag._menu_rows == ["MOVE", "HALF", "DROP ONE", "DROP ALL"])
	_ev_button(_bag._menu_row_rect(0).get_center(), true)
	_ev_button(_bag._menu_row_rect(0).get_center(), false)
	_check("MOVE picks it up", _bag._held != null and _bag.slots[9] == null and _bag._menu_slot < 0)
	_ev_button(_mid(12), true)
	_ev_button(_mid(12), false)
	_check("then a click onto another item swaps them", _is(12, "log", 10) and _is(9, "stone", 5) and _bag._held == null)

	_reset()
	_bag.slots[9] = ["log", 10]
	_ev_button(_mid(9), true)
	_ev_button(_mid(9), false)
	_ev_button(_bag._menu_row_rect(0).get_center(), true)
	_ev_button(_bag._menu_row_rect(0).get_center(), false)
	var up: bool = _bag._held != null
	_bag.set_open(false)
	_check("shutting the bag with a stack held puts it back", up and _is(9, "log", 10) and _bag._held == null)

	_reset()
	_bag.set_open(true)
	_bag.slots[9] = ["log", 10]
	_ev_button(_mid(9), true)
	_ev_button(_mid(9), false)
	_ev_button(Vector2(4, 4), true)
	_ev_button(Vector2(4, 4), false)
	_check("a click off its menu puts the menu away, and nothing else", _bag._menu_slot < 0 and _is(9, "log", 10) and Inventory.menu_open)

	print("[bag-drag] %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
