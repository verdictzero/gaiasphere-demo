class_name Inventory
extends CanvasLayer

# THE HOTBAR AND THE BAG.
#
# Nine slots along the bottom of the screen, always shown; 1-9 (or a tap) picks
# one. TAB or I (pad Start, the BAG touch button) opens the bag: twenty-seven
# more slots.
#
#   left click     on a stack: ITS LITTLE MENU (below); with one on the cursor,
#                  put it down, swap, or add to a like stack
#   press and drag carry a stack to another slot (or out of the bag: dropped)
#   right click    take half a stack, or put one down
#
# A STACK'S LITTLE MENU (the user: "a submenu you hit the item it says move
# drop etc"): a click, a tap, or A on a controller on a stack opens a short
# list by it: MOVE (onto the cursor, as a click used to), HALF, TAKE / STORE
# (when looting), DROP ONE, DROP ALL. So everything can be done with one
# button, on a touch screen too.
#
# DROPPING WITH THE BAG OPEN, four ways: the little menu; Z (Y on a controller)
# on the slot pointed at, or on what is on the cursor (all of it with run
# held); a click outside the bag with a stack on the cursor (right click:
# one); a stack dragged out of the bag and let go. (SCRIPT_drops.gd.)
#
# CRAFTING IS ITS OWN MENU (B, the CRAFT touch button), not part of the bag: a
# panel of TABS, one to each kind of thing (TABS: building, camp, power,
# water), and under the tab chosen a row for each thing of that kind that can
# be made, with what it takes. A row you have the makings of is lit; click it and
# the makings leave the bag and the thing arrives in it. (1-5, or the wheel, go
# from tab to tab; B or TAB again, Escape, or a click outside shuts it.)

const STACK := 64
const HOTBAR := 9
const BAG := 36          # the hotbar's nine and twenty-seven more

const ITEMS := {
	"log": {"name": "Pine Log", "icon": "res://assets/ui/item_log.png"},
	"multitool": {"name": "Multitool", "icon": "res://assets/ui/item_multitool.png"},
	"stone": {"name": "Stone", "icon": "res://assets/ui/item_stone.png"},
	"gazebotanium": {"name": "Gazebotanium", "icon": "res://assets/ui/item_gazebotanium.png"},
	"berry": {"name": "Berries", "icon": "res://assets/ui/item_berry.png"},
	"beef": {"name": "Raw Beef", "icon": "res://assets/ui/item_beef.png"},
	"steak": {"name": "Cooked Beef", "icon": "res://assets/ui/item_steak.png"},
	"frame": {"name": "Truss Frame", "icon": "res://assets/ui/item_frame.png"},
	"wall": {"name": "Plank Wall", "icon": "res://assets/ui/item_wall.png"},
	"doorway": {"name": "Doorway and Door", "icon": "res://assets/ui/item_doorway.png"},
	"floor": {"name": "Plank Floor", "icon": "res://assets/ui/item_floor.png"},
	"roof": {"name": "Plank Roof", "icon": "res://assets/ui/item_roof.png"},
	"gable": {"name": "Gable", "icon": "res://assets/ui/item_gable.png"},
	"stairs": {"name": "Plank Stairs", "icon": "res://assets/ui/item_stairs.png"},
	"foundation": {"name": "Stone Foundation", "icon": "res://assets/ui/item_foundation.png"},
	"steps": {"name": "Stone Steps", "icon": "res://assets/ui/item_steps.png"},
	# Lain down on to sleep (SCRIPT_sleep.gd).
	"bedroll": {"name": "Bedroll", "icon": "res://assets/ui/item_bedroll.png"},
	# The stealth game's (SCRIPT_stealth.gd).
	"decoy": {"name": "Decoy", "icon": "res://assets/ui/item_decoy.png"},
	"screen": {"name": "Bough Screen", "icon": "res://assets/ui/item_screen.png"},
	"needle": {"name": "Dowsing Needle", "icon": "res://assets/ui/item_needle.png"},
	"univ_box": {"name": "Storage Box", "icon": "res://assets/ui/item_univ_box.png"},
	# (Found, not made: the shuttle's crate, knocked loose. SCRIPT_cargo_box.gd.)
	"univ_cargo": {"name": "Cargo Box", "icon": "res://assets/ui/item_univ_cargo.png"},
	# Power and water: the universal kit (SCRIPT_power.gd).
	"univ_magic": {"name": "Magic Reactor", "icon": "res://assets/ui/item_univ_magic.png"},
	"univ_reactor": {"name": "Fusion Reactor", "icon": "res://assets/ui/item_univ_reactor.png"},
	"univ_pump": {"name": "Pump Unit", "icon": "res://assets/ui/item_univ_pump.png"},
	"univ_battery": {"name": "Battery Unit", "icon": "res://assets/ui/item_univ_battery.png"},
	"univ_tank": {"name": "Tank Unit", "icon": "res://assets/ui/item_univ_tank.png"},
	"univ_cooler": {"name": "Cooling Unit", "icon": "res://assets/ui/item_univ_cooler.png"},
	"univ_cooker": {"name": "Multi Cooker", "icon": "res://assets/ui/item_univ_cooker.png"},
	"univ_pole": {"name": "Light Pole", "icon": "res://assets/ui/item_univ_pole.png"},
	"univ_ciws": {"name": "CIWS Turret", "icon": "res://assets/ui/item_univ_ciws.png"},
	"univ_junction": {"name": "Junction Unit", "icon": "res://assets/ui/item_univ_junction.png"},
	"uc_power": {"name": "Power Line", "icon": "res://assets/ui/item_uc_power.png"},
	"uc_steam": {"name": "Steam Line", "icon": "res://assets/ui/item_uc_steam.png"},
	"uc_waste": {"name": "Waste Line", "icon": "res://assets/ui/item_uc_waste.png"},
	"uc_water": {"name": "Water Line", "icon": "res://assets/ui/item_uc_water.png"},
	# The conveyor's (SCRIPT_conveyor.gd).
	"conv_producer": {"name": "Magical Producer", "icon": "res://assets/ui/item_conv_producer.png"},
	"conv_consumer": {"name": "Magical Consumer", "icon": "res://assets/ui/item_conv_consumer.png"},
	"conv_splitter": {"name": "Belt Splitter", "icon": "res://assets/ui/item_conv_splitter.png"},
	"conv_storage": {"name": "Belt Storage", "icon": "res://assets/ui/item_conv_storage.png"},
	"conv_refiner": {"name": "Gazebonium Refiner", "icon": "res://assets/ui/item_conv_refiner.png"},
	# (What rides the belts, out of a storage: SCRIPT_conveyor.gd.)
	"conv_can": {"name": "Wolf Cola", "icon": "res://assets/ui/item_conv_can.png"},
	"gaz_fragment": {"name": "Gazebonium Fragment", "icon": "res://assets/ui/item_gaz_fragment.png"},
	"conv_belt": {"name": "Conveyor Belt", "icon": "res://assets/ui/item_conv_belt.png"},
}

## What can be made, in the order the list shows it, and what each takes.
## The crafting menu's tabs, in order; each recipe says which it is under ("tab").
const TABS := ["BUILDING", "POWER", "WATER", "BELTS"]
const RECIPES := [
	{"makes": "frame", "tab": 0, "needs": {"log": 2}},
	{"makes": "wall", "tab": 0, "needs": {"log": 4}},
	{"makes": "doorway", "tab": 0, "needs": {"log": 6}},
	{"makes": "floor", "tab": 0, "needs": {"log": 3}},
	{"makes": "roof", "tab": 0, "needs": {"log": 4}},
	{"makes": "gable", "tab": 0, "needs": {"log": 2}},
	{"makes": "stairs", "tab": 0, "needs": {"log": 5}},
	{"makes": "foundation", "tab": 0, "needs": {"log": 2, "stone": 8}},
	{"makes": "steps", "tab": 0, "needs": {"log": 2, "stone": 5}},
	# Something to sleep on (SCRIPT_sleep.gd): pine boughs, rolled.
	{"makes": "bedroll", "tab": 0, "needs": {"log": 4}},
	# The stealth game's (SCRIPT_stealth.gd): something for the Watcher to
	# look at instead, something to hide work behind, something to find it by.
	{"makes": "decoy", "tab": 0, "needs": {"log": 6, "stone": 4}},
	{"makes": "screen", "tab": 0, "needs": {"log": 3}},
	{"makes": "needle", "tab": 0, "needs": {"stone": 3, "gazebotanium": 1}},
	# A box to keep things in (SCRIPT_power.gd's "univ_box").
	{"makes": "univ_box", "tab": 0, "needs": {"log": 8, "stone": 2}},
	# Power (SCRIPT_power.gd).
	# POWER and WATER are the universal kit's (the user: "we can deprecate the
	# old system of pumps wires etc now" and "re-populate the powerwater etc
	# with the new pieces"). The first kit and the laser turret are gone.
	{"makes": "univ_reactor", "tab": 1, "needs": {"log": 10, "stone": 30}},
	{"makes": "univ_cooler", "tab": 1, "needs": {"log": 6, "stone": 18}},
	{"makes": "univ_cooker", "tab": 1, "needs": {"log": 4, "stone": 10}},
	{"makes": "univ_pole", "tab": 1, "needs": {"log": 3, "stone": 6}},
	{"makes": "univ_ciws", "tab": 1, "needs": {"log": 8, "stone": 24}},
	{"makes": "univ_battery", "tab": 1, "needs": {"log": 6, "stone": 16}},
	{"makes": "univ_junction", "tab": 1, "needs": {"log": 2, "stone": 6}},
	{"makes": "uc_power", "tab": 1, "needs": {"log": 1, "stone": 1}},
	{"makes": "uc_steam", "tab": 1, "needs": {"log": 1, "stone": 1}},
	{"makes": "uc_waste", "tab": 1, "needs": {"log": 1, "stone": 1}},
	{"makes": "univ_magic", "tab": 1, "needs": {"log": 12, "stone": 40}},
	{"makes": "univ_pump", "tab": 2, "needs": {"log": 4, "stone": 10}},
	{"makes": "univ_tank", "tab": 2, "needs": {"log": 6, "stone": 14}},
	{"makes": "uc_water", "tab": 2, "needs": {"log": 1, "stone": 1}},
	# The conveyor (SCRIPT_conveyor.gd): made for nothing (the user: "make it costless").
	{"makes": "conv_belt", "tab": 3, "needs": {}},
	{"makes": "conv_producer", "tab": 3, "needs": {}},
	{"makes": "conv_splitter", "tab": 3, "needs": {}},
	{"makes": "conv_consumer", "tab": 3, "needs": {}},
	{"makes": "conv_storage", "tab": 3, "needs": {}},
	{"makes": "conv_refiner", "tab": 3, "needs": {}},
]

const PANEL := Color(0.075, 0.085, 0.1, 0.9)
const SLOT := Color(1, 1, 1, 0.065)
const EDGE := Color(1, 1, 1, 0.14)
const ACCENT := Color(0.56, 0.86, 1.0)
const INK := Color(0.93, 0.95, 0.97)

## True while the bag is open: the sword and the look stand down.
static var menu_open := false

var slots: Array = []        # BAG entries, each null or [id, count]
var selected := 0
var _held: Variant = null    # the stack on the cursor
var _from := -1              # the slot it was picked up from (`_slot_take_or_put`), while that is empty
var _press_at := Vector2.ZERO
var _dragging := false       # the button is down and the pointer has gone off with the stack
var _fresh := false          # picked up by the press that is still down
## THE LITTLE MENU: the slot it is for (-1: not up), its rows (what each says),
## and the row pointed at.
var _menu_slot := -1
var _menu_rows: Array[String] = []
var _menu_row := 0
## How far (pixels, scaled) the pointer has to go with the button down before a
## press is a drag (let go: dropped where it is) and not a click (it stays on the cursor).
const DRAG_FROM := 10.0
var _view: Control
var _icons := {}
var _font: Font
var _hover := -1
var _craft_hover := -1
var _tab := 0                # the crafting menu's tab
var _tab_hover := -1
var _reticle: Control
## True while the menu that is up is the crafting one (and `menu_open` with it).
static var crafting := false
## LOOTING (the user: "the multi tool / loot should be in a n inventory loot
## transfer screen"): something else's slots (a cargo box's) are shown over the
## bag's, and stacks go between the two as they do within the bag. Those slots
## are numbered on from the bag's: BAG, BAG + 1, ..
static var looting := false
var _loot: Array = []        # the other's slots (its own array, not a copy)
var _loot_name := ""
var _all_hover := false      # the pointer is on TAKE ALL
var _made := -1              # the recipe just made, and how long ago: its row flashes
var _made_for := 0.0
var _was_captured := false
var _shown := 0.0            # 0 shut .. 1 open, eased


func _ready() -> void:
	layer = 30
	menu_open = false
	slots.resize(BAG)
	for id in ITEMS:
		_icons[id] = load(ITEMS[id]["icon"])
	_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	if not InputMap.has_action(&"wv_bag"):
		InputMap.add_action(&"wv_bag")
		for code in [KEY_TAB, KEY_I]:
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(&"wv_bag", key)
		# (Back on a controller: Start is the menu's, SCRIPT_title_menu.gd. In
		# the bag, LB and RB go over to crafting and back.)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_BACK
		InputMap.action_add_event(&"wv_bag", pad)
	if not InputMap.has_action(&"wv_craft"):
		InputMap.add_action(&"wv_craft")
		var craft_key := InputEventKey.new()
		craft_key.physical_keycode = KEY_B
		InputMap.action_add_event(&"wv_craft", craft_key)

	# THE HOTBAR ON A CONTROLLER: the d-pad's left and right step along it (there
	# was no way to change what is in hand without the number keys or a tap);
	# with the crafting menu open, they go from tab to tab instead.
	for pair: Array in [[&"wv_slot_prev", JOY_BUTTON_DPAD_LEFT], [&"wv_slot_next", JOY_BUTTON_DPAD_RIGHT]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
			var step := InputEventJoypadButton.new()
			step.button_index = pair[1]
			InputMap.action_add_event(pair[0], step)
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_view.draw.connect(_draw_view)
	_view.gui_input.connect(_on_gui_input)
	add_child(_view)
	# THE POINTER: a small pale dot with a dark rim in the middle of the screen,
	# where the eye is pointed (what is looked at is what is worked, plugged, cut).
	_reticle = Control.new()
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.draw.connect(func() -> void:
		var k := UiFit.scale(_reticle.size)
		var mid := _reticle.size * 0.5
		_reticle.draw_circle(mid, 3.6 * k, Color(0, 0, 0, 0.28))
		_reticle.draw_circle(mid, 2.2 * k, Color(1, 1, 1, 0.62)))
	add_child(_reticle)
	move_child(_reticle, 0)


func _exit_tree() -> void:
	menu_open = false


func _process(delta: float) -> void:
	_reticle.visible = not (menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open
			or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open or UniTruck.driving)
	var want := 1.0 if menu_open else 0.0
	if _shown != want:
		_shown = move_toward(_shown, want, delta * 7.0)
		_view.queue_redraw()
	if _made_for > 0.0:
		_made_for = maxf(_made_for - delta, 0.0)
		_view.queue_redraw()
	if menu_open:
		_pad()
	else:
		_pad_on = false


# ------------------------------------------------------------------ the stacks

## Put `count` of `id` in the bag: like stacks first, then the first empty slot,
## hotbar first. Returns how many did not fit.
func add(id: String, count: int) -> int:
	for i in BAG:
		if count <= 0:
			break
		if slots[i] != null and slots[i][0] == id and int(slots[i][1]) < STACK:
			var fit := mini(count, STACK - int(slots[i][1]))
			slots[i][1] = int(slots[i][1]) + fit
			count -= fit
	for i in BAG:
		if count <= 0:
			break
		if slots[i] == null:
			var fit := mini(count, STACK)
			slots[i] = [id, fit]
			count -= fit
	if _view != null:
		_view.queue_redraw()
	return count


## One off the stack in the hotbar slot in hand. True if there was one to take.
func take_selected() -> bool:
	var stack: Variant = slots[selected]
	if stack == null:
		return false
	stack[1] = int(stack[1]) - 1
	if int(stack[1]) <= 0:
		slots[selected] = null
	if _view != null:
		_view.queue_redraw()
	return true


func count_of(id: String) -> int:
	var n := 0
	for i in BAG:
		if slots[i] != null and slots[i][0] == id:
			n += int(slots[i][1])
	return n


## Take `count` of `id` out of the bag, wherever it lies. False (and nothing
## taken) if there is not that much.
func take(id: String, count: int) -> bool:
	if count_of(id) < count:
		return false
	for i in range(BAG - 1, -1, -1):          # the bag's own rows first, the hotbar last
		if count <= 0:
			break
		if slots[i] != null and slots[i][0] == id:
			var out := mini(count, int(slots[i][1]))
			slots[i][1] = int(slots[i][1]) - out
			count -= out
			if int(slots[i][1]) <= 0:
				slots[i] = null
	if _view != null:
		_view.queue_redraw()
	return true


# ------------------------------------------------------------------ making things

func can_craft(recipe: int) -> bool:
	if Vitals.debug:
		return true
	var needs: Dictionary = RECIPES[recipe]["needs"]
	for id in needs:
		if count_of(id) < int(needs[id]):
			return false
	return true


## Make one of recipe `recipe`: its makings out of the bag, the thing into it.
## False if the makings are not there, or there is nowhere to put it.
func craft(recipe: int) -> bool:
	if recipe < 0 or recipe >= RECIPES.size() or not can_craft(recipe):
		return false
	var needs: Dictionary = RECIPES[recipe]["needs"] if not Vitals.debug else {}
	for id in needs:
		take(id, int(needs[id]))
	if add(String(RECIPES[recipe]["makes"]), 1) > 0:
		for id in needs:                         # no room: the makings go back
			add(id, int(needs[id]))
		return false
	_made = recipe
	_made_for = 0.45
	return true


# ------------------------------------------------------------------ open and shut

## Open the bag with `theirs` over it (an array of slots as the bag's are, nine
## to a row), under `title`: the loot transfer screen. What is moved is moved in
## `theirs` itself.
func open_loot(title: String, theirs: Array) -> void:
	set_open(false)
	_loot = theirs
	_loot_name = title
	looting = true
	set_open(true, false)
	_view.queue_redraw()


## The slot numbered `i`: the bag's, or (from BAG on) what is being looted.
func _stack(i: int) -> Variant:
	return slots[i] if i < BAG else _loot[i - BAG]


func _set_stack(i: int, stack: Variant) -> void:
	if i < BAG:
		slots[i] = stack
	else:
		_loot[i - BAG] = stack


func _slot_count() -> int:
	return BAG + (_loot.size() if looting else 0)


func _loot_rows() -> int:
	return (_loot.size() + 8) / 9 if looting else 0


## Everything being looted, into the bag, as far as it fits.
func take_all() -> void:
	for i in _loot.size():
		if _loot[i] != null:
			var left := add(_loot[i][0], int(_loot[i][1]))
			if left > 0:
				_loot[i][1] = left
			else:
				_loot[i] = null
	_view.queue_redraw()


## A slot shift-clicked: its whole stack over to the other side, as far as it fits.
func _slot_send(i: int) -> void:
	var there: Variant = _stack(i)
	if there == null or not looting:
		return
	var left := int(there[1])
	if i >= BAG:
		left = add(there[0], left)
	else:
		for j in _loot.size():
			if left <= 0:
				break
			if _loot[j] != null and _loot[j][0] == there[0] and int(_loot[j][1]) < STACK:
				var fit := mini(left, STACK - int(_loot[j][1]))
				_loot[j][1] = int(_loot[j][1]) + fit
				left -= fit
		for j in _loot.size():
			if left <= 0:
				break
			if _loot[j] == null:
				var fit := mini(left, STACK)
				_loot[j] = [there[0], fit]
				left -= fit
	if left > 0:
		there[1] = left
	else:
		_set_stack(i, null)

## Open or shut; `craft`: the crafting menu, not the bag (one or the other).
func set_open(open: bool, craft := false) -> void:
	if open == menu_open and (not open or craft == crafting):
		return
	# (Shut, or from one to the other: nothing left on the cursor; it goes back
	# to where it was picked up from, or into the bag.)
	if _held != null and (not open or menu_open):
		_drop(-1)
	_dragging = false
	_fresh = false
	_menu_slot = -1
	var was_open := menu_open
	menu_open = open
	crafting = open and craft
	if not open or craft:
		looting = false
		_all_hover = false
	_view.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	if open:
		if not was_open:
			_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_hover = -1
		_craft_hover = -1
		_tab_hover = -1
		if _was_captured and not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_view.queue_redraw()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"wv_bag"):
		set_open(not (menu_open and not crafting), false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"wv_craft"):
		set_open(not (menu_open and crafting), true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"wv_slot_prev") or event.is_action_pressed(&"wv_slot_next"):
		var by := -1 if event.is_action_pressed(&"wv_slot_prev") else 1
		if menu_open:
			return                       # (the menu's own, `_pad`)
		elif not UniTruck.driving:
			selected = posmod(selected + by, HOTBAR)
		_view.queue_redraw()
		get_viewport().set_input_as_handled()
	elif menu_open and crafting and event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_tab = posmod(_tab + (1 if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), TABS.size())
		_view.queue_redraw()
		get_viewport().set_input_as_handled()
	elif menu_open and event.is_action_pressed(&"ui_cancel"):
		if _menu_slot >= 0:
			_menu_slot = -1
			_view.queue_redraw()
		else:
			set_open(false)
		get_viewport().set_input_as_handled()
	elif menu_open and not crafting and InputMap.has_action(&"wv_drop") and event.is_action_pressed(&"wv_drop") and not event.is_echo():
		drop_pointed(Input.is_action_pressed(&"wv_run"))
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if menu_open and crafting and k >= KEY_1 and k < KEY_1 + TABS.size():
			_tab = k - KEY_1
			_view.queue_redraw()
		elif k >= KEY_1 and k <= KEY_9:
			selected = k - KEY_1
			_view.queue_redraw()
	elif not menu_open and event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# A tap on the hotbar picks that slot.
		for i in HOTBAR:
			if _slot_rect(i).has_point((event as InputEventMouseButton).position):
				selected = i
				_view.queue_redraw()
				get_viewport().set_input_as_handled()
	elif menu_open and event is InputEventMouseMotion:
		_view.queue_redraw()


# ------------------------------------------------------------------ layout

func _k() -> float:
	return UiFit.scale(_view.size)


func _panel_rect() -> Rect2:
	var k := _k()
	var cell := 84.0 * k
	var w := cell * 9.0 + 56.0 * k
	var h := cell * 4.0 + 132.0 * k + _loot_drop()
	return Rect2(Vector2((_view.size.x - w) * 0.5, (_view.size.y - h) * 0.5), Vector2(w, h))


## How far the bag's own part of the panel is pushed down by what is looted over it.
func _loot_drop() -> float:
	return (84.0 * float(_loot_rows()) + 76.0) * _k() if looting else 0.0


## TAKE ALL, at the right of the loot's title.
func _all_rect() -> Rect2:
	var k := _k()
	var p := _panel_rect()
	return Rect2(Vector2(p.end.x - 33.0 * k - 150.0 * k, p.position.y + 22.0 * k), Vector2(150.0, 40.0) * k)


const CRAFT_W := 720.0
const CRAFT_ROW := 56.0
const CRAFT_TOP := 138.0      # the title and the tabs, above the first row


## The recipes under the tab chosen, by their places in RECIPES.
func _tab_recipes() -> Array:
	var out: Array = []
	for i in RECIPES.size():
		if int(RECIPES[i]["tab"]) == _tab:
			out.append(i)
	return out


func _most_rows() -> int:
	var most := 1
	for t in TABS.size():
		var n := 0
		for r: Dictionary in RECIPES:
			if int(r["tab"]) == t:
				n += 1
		most = maxi(most, n)
	return most


## The crafting panel: in the middle of the screen, as tall as its longest tab
## needs (so it does not change size from tab to tab).
func _craft_rect() -> Rect2:
	var k := _k()
	var size := Vector2(CRAFT_W, CRAFT_TOP + CRAFT_ROW * float(_most_rows()) + 16.0) * k
	return Rect2((_view.size - size) * 0.5, size)


func _tab_rect(t: int) -> Rect2:
	var k := _k()
	var c := _craft_rect()
	var gap := 8.0 * k
	var w := (c.size.x - 28.0 * k - gap * float(TABS.size() - 1)) / float(TABS.size())
	return Rect2(c.position + Vector2(14.0 * k + (w + gap) * float(t), 74.0 * k), Vector2(w, 46.0 * k))


func _tab_at(at: Vector2) -> int:
	for t in TABS.size():
		if _tab_rect(t).has_point(at):
			return t
	return -1


## The row of the `n`th recipe under the tab chosen.
func _craft_row(n: int) -> Rect2:
	var k := _k()
	var c := _craft_rect()
	return Rect2(c.position + Vector2(14.0, CRAFT_TOP + CRAFT_ROW * float(n)) * k, Vector2(CRAFT_W - 28.0, CRAFT_ROW - 6.0) * k)


## The recipe (its place in RECIPES) whose row is at `at`, or -1.
func _craft_at(at: Vector2) -> int:
	var list := _tab_recipes()
	for n in list.size():
		if _craft_row(n).has_point(at):
			return list[n]
	return -1


func _slot_rect(i: int) -> Rect2:
	var k := _k()
	var cell := 84.0 * k
	var s := Vector2(74.0, 74.0) * k
	if not menu_open:
		var x0 := (_view.size.x - cell * 9.0) * 0.5
		return Rect2(Vector2(x0 + cell * float(i) + 5.0 * k, _view.size.y - cell - 26.0 * k), s)
	var p := _panel_rect()
	var left := p.position.x + 28.0 * k + 5.0 * k
	if i < HOTBAR:
		return Rect2(Vector2(left + cell * float(i), p.end.y - cell - 22.0 * k), s)
	if i >= BAG:
		var n := i - BAG
		return Rect2(Vector2(left + cell * float(n % 9), p.position.y + 76.0 * k + cell * float(n / 9)), s)
	var j := i - HOTBAR
	return Rect2(Vector2(left + cell * float(j % 9), p.position.y + _loot_drop() + 76.0 * k + cell * float(j / 9)), s)


func _slot_at(at: Vector2) -> int:
	for i in _slot_count():
		if _slot_rect(i).has_point(at):
			return i
	return -1


## The slot a stack let go at lands in: the one under it, or the nearest whose
## cell (the slot and half the gap round it) it is in. A drop in the gap between
## two slots fell through to nothing.
func _slot_near(at: Vector2) -> int:
	var hit := _slot_at(at)
	if hit >= 0:
		return hit
	var gap := 6.0 * _k()
	var best := -1
	var best_d := INF
	for i in _slot_count():
		var r := _slot_rect(i).grow(gap)
		if r.has_point(at):
			var d := r.get_center().distance_squared_to(at)
			if d < best_d:
				best_d = d
				best = i
	return best


# ------------------------------------------------------------------ the clicks

func _on_gui_input(event: InputEvent) -> void:
	if not menu_open:
		return
	if event is InputEventMouseMotion:
		var at := (event as InputEventMouseMotion).position
		if _held != null and _from >= 0 and not _dragging \
				and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 \
				and at.distance_to(_press_at) > DRAG_FROM * _k():
			_dragging = true
		_hover = -1 if crafting else (_slot_near(at) if _held != null else _slot_at(at))
		if _menu_slot >= 0:
			var row := _menu_row_at(at)
			_menu_row = row if row >= 0 else _menu_row
			_hover = _menu_slot
			_view.queue_redraw()
		_all_hover = looting and _all_rect().has_point(at)
		_craft_hover = _craft_at(at) if crafting else -1
		_tab_hover = _tab_at(at) if crafting else -1
		return
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	if not mb.pressed:
		# LET GO AFTER A DRAG: the stack goes where it was let go.
		if mb.button_index == MOUSE_BUTTON_LEFT and _dragging:
			_dragging = false
			_fresh = false
			if _held != null and not _panel_rect().has_point(mb.position):
				# (Dragged out of the bag and let go: dropped.)
				# (Nowhere for it to lie: home.)
				if drop_held(true) == 0:
					_drop(-1)
			else:
				_drop(_slot_near(mb.position))
			_view.queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_LEFT and _fresh:
			# A CLICK ON A STACK, not a drag: it goes back, and its little menu is up.
			_fresh = false
			var slot := _from
			if _held != null and slot >= 0:
				_drop(-1)
				_open_menu(slot)
			_view.queue_redraw()
		return
	if _menu_slot >= 0:
		# (Its menu is up: a row of it, or away with it.)
		var row := _menu_row_at(mb.position)
		var slot := _menu_slot
		_menu_slot = -1
		if row >= 0 and mb.button_index == MOUSE_BUTTON_LEFT:
			_menu_do(slot, _menu_rows[row])
		_view.queue_redraw()
		return
	if crafting:
		# The crafting menu: a tab, a row, or (outside it) shut.
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var tab := _tab_at(mb.position)
		var row := _craft_at(mb.position)
		if tab >= 0:
			_tab = tab
		elif row >= 0:
			craft(row)
		elif not _craft_rect().has_point(mb.position):
			set_open(false)
		_view.queue_redraw()
		return
	var i := _slot_at(mb.position)
	if i < 0 and looting and mb.button_index == MOUSE_BUTTON_LEFT and _all_rect().has_point(mb.position):
		take_all()
		return
	if i < 0:
		if not _panel_rect().has_point(mb.position) and _held == null:
			set_open(false)       # a click outside shuts the bag
		elif not _panel_rect().has_point(mb.position):
			# (With a stack on the cursor: dropped. A right click, one of it.)
			drop_held(mb.button_index == MOUSE_BUTTON_LEFT)
			_view.queue_redraw()
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed and _held == null and looting:
		_slot_send(i)
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		var had := _held != null
		_slot_take_or_put(i)
		if not had and _held != null:
			_press_at = mb.position      # (picked up: a drag, if it moves off before it is let go)
			_dragging = false
			_fresh = true
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_slot_half_or_one(i)
	_view.queue_redraw()


## A slot clicked (or A on a controller): pick its stack up, put the one on the
## cursor down (onto a like stack as far as it goes), or swap the two.
func _slot_take_or_put(i: int) -> void:
	if i < HOTBAR:
		selected = i
	var there: Variant = _stack(i)
	if _held == null:
		_held = there
		_set_stack(i, null)
		_from = i if there != null else -1
		return
	if there != null and there[0] == _held[0]:
		var fit := mini(int(_held[1]), STACK - int(there[1]))
		there[1] = int(there[1]) + fit
		_held[1] = int(_held[1]) - fit
		if int(_held[1]) <= 0:
			_held = null
			_from = -1
		return
	_set_stack(i, _held)
	_held = there
	# A SWAP: what was there goes where this came from (still empty), not onto the
	# cursor to be put somewhere by hand.
	if _held != null and _from >= 0 and _from != i and _stack(_from) == null:
		_set_stack(_from, _held)
		_held = null
	_from = i if _held != null else -1


## A dragged stack let go over slot `i` (-1: not over a slot). Onto a like stack
## as far as it goes, onto an empty slot, or swapped with what is there (which
## goes back to where the dragged one came from). Whatever is left over, or let go
## off the slots or back where it started, goes home.
func _drop(i: int) -> void:
	if _held == null:
		return
	if i >= 0 and i != _from:
		var there: Variant = _stack(i)
		if there != null and there[0] == _held[0]:
			var fit := mini(int(_held[1]), STACK - int(there[1]))
			there[1] = int(there[1]) + fit
			_held[1] = int(_held[1]) - fit
			if int(_held[1]) <= 0:
				_held = null
		else:
			_set_stack(i, _held)
			_held = there
		if i < HOTBAR:
			selected = i
	if _held != null:
		if _from >= 0 and _stack(_from) == null:
			_set_stack(_from, _held)
		else:
			add(_held[0], int(_held[1]))
		_held = null
	_from = -1


# ---- the little menu, and dropping ----

func _open_menu(i: int) -> void:
	var stack: Variant = _stack(i)
	if stack == null:
		return
	_menu_rows = ["MOVE"]
	if int(stack[1]) > 1:
		_menu_rows.append("HALF")
	if looting:
		_menu_rows.append("TAKE" if i >= BAG else "STORE")
	_menu_rows.append("DROP ONE" if int(stack[1]) > 1 else "DROP")
	if int(stack[1]) > 1:
		_menu_rows.append("DROP ALL")
	_menu_slot = i
	_menu_row = 0
	_hover = i


func _menu_do(i: int, what: String) -> void:
	if _stack(i) == null:
		return
	match what:
		"MOVE":
			_slot_take_or_put(i)
		"HALF":
			_slot_half_or_one(i)
		"TAKE", "STORE":
			_slot_send(i)
		"DROP ONE", "DROP":
			drop_slot(i, false)
		"DROP ALL":
			drop_slot(i, true)


## Where the little menu is: beside its slot, kept on the screen.
func _menu_rect() -> Rect2:
	var k := _k()
	var slot := _slot_rect(_menu_slot)
	var size := Vector2(190.0, 50.0 * float(_menu_rows.size()) + 12.0) * k
	var at := Vector2(slot.end.x + 8.0 * k, slot.position.y)
	if at.x + size.x > _view.size.x - 8.0 * k:
		at.x = slot.position.x - 8.0 * k - size.x
	at.y = clampf(at.y, 8.0 * k, maxf(8.0 * k, _view.size.y - size.y - 8.0 * k))
	return Rect2(at, size)


func _menu_row_rect(row: int) -> Rect2:
	var k := _k()
	var r := _menu_rect()
	return Rect2(r.position + Vector2(6.0, 6.0 + 50.0 * float(row)) * k, Vector2(r.size.x - 12.0 * k, 50.0 * k))


func _menu_row_at(at: Vector2) -> int:
	if _menu_slot < 0:
		return -1
	for row in _menu_rows.size():
		if _menu_row_rect(row).has_point(at):
			return row
	return -1


func _draw_menu() -> void:
	if _menu_slot < 0:
		return
	var k := _k()
	_box(_menu_rect(), Color(0.03, 0.04, 0.05, 0.97), 14.0, EDGE, 1.5)
	for row in _menu_rows.size():
		var r := _menu_row_rect(row)
		if row == _menu_row:
			_box(r.grow(-2.0 * k), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.22), 10.0)
		_label(r.position + Vector2(16, 33) * k, _menu_rows[row], 22.0, INK)


## It lies on the ground in front of the player (SCRIPT_drops.gd): true if there
## is anywhere for it to go.
func _to_ground(id: String, count: int) -> bool:
	var drops := get_node_or_null(^"../Drops")
	if drops == null or count <= 0:
		return false
	drops.call(&"drop", id, count)
	return true


## One (or all) of slot `i`'s stack is dropped: how many were.
func drop_slot(i: int, all: bool) -> int:
	var stack: Variant = _stack(i)
	if stack == null:
		return 0
	var n := int(stack[1]) if all else 1
	if not _to_ground(String(stack[0]), n):
		return 0
	stack[1] = int(stack[1]) - n
	if int(stack[1]) <= 0:
		_set_stack(i, null)
	_view.queue_redraw()
	return n


## One (or all) of what is on the cursor is dropped: how many were.
func drop_held(all: bool) -> int:
	if _held == null:
		return 0
	var n := int(_held[1]) if all else 1
	if not _to_ground(String(_held[0]), n):
		return 0
	_held[1] = int(_held[1]) - n
	if int(_held[1]) <= 0:
		_held = null
		_from = -1
	_view.queue_redraw()
	return n


## DROP, with the bag open: what is on the cursor, or else the slot pointed at.
func drop_pointed(all: bool) -> int:
	_menu_slot = -1
	if _held != null:
		return drop_held(all)
	if _hover >= 0 and _hover < _slot_count():
		return drop_slot(_hover, all)
	return 0


## A slot right-clicked (or X): take half its stack up, or put one down.
func _slot_half_or_one(i: int) -> void:
	var there: Variant = _stack(i)
	if _held == null and there != null:
		var half := (int(there[1]) + 1) / 2
		_held = [there[0], half]
		there[1] = int(there[1]) - half
		if int(there[1]) <= 0:
			_set_stack(i, null)
	elif _held != null and (there == null or (there[0] == _held[0] and int(there[1]) < STACK)):
		if there == null:
			_set_stack(i, [_held[0], 1])
		else:
			there[1] = int(there[1]) + 1
		_held[1] = int(_held[1]) - 1
		if int(_held[1]) <= 0:
			_held = null


## THE BAG AND CRAFTING ON A CONTROLLER (PadNav). In the bag: the d-pad or the
## stick goes from slot to slot (the three rows of the bag, then the hotbar at
## the foot), A picks up and puts down as a click does, X takes half or puts one
## down as a right click does, and what is picked up is shown over the slot.
## In crafting: up and down go from row to row, left and right from tab to tab,
## A makes the one lit. LB and RB go between the bag and crafting; B shuts.
var _pad_on := false            # the pad has been used since the menu opened: show its pick


func _pad() -> void:
	var step := PadNav.step()
	if PadNav.page() != 0:
		set_open(true, not crafting)
		_pad_on = true
		return
	if PadNav.back():
		set_open(false)
		return
	if crafting:
		var list := _tab_recipes()
		if step.x != 0:
			_tab = posmod(_tab + step.x, TABS.size())
			list = _tab_recipes()
			_craft_hover = list[0] if not list.is_empty() else -1
			_pad_on = true
		var at := list.find(_craft_hover)
		if step.y != 0 or (at < 0 and (PadNav.accept() or _pad_on)):
			at = clampi((at if at >= 0 else -1) + (step.y if at >= 0 else 1), 0, list.size() - 1) if not list.is_empty() else -1
			_craft_hover = list[at] if at >= 0 else -1
			_pad_on = true
		if PadNav.accept() and _craft_hover >= 0:
			craft(_craft_hover)
			_pad_on = true
	elif _menu_slot >= 0:
		# (A stack's little menu is up: up and down it, A does it, anything else away.)
		_pad_on = true
		if step.y != 0:
			_menu_row = posmod(_menu_row + step.y, _menu_rows.size())
		elif PadNav.accept():
			var slot := _menu_slot
			_menu_slot = -1
			_menu_do(slot, _menu_rows[_menu_row])
		elif step.x != 0 or PadNav.alt() or PadNav.drop():
			_menu_slot = -1
	else:
		if PadNav.drop() and _pad_on:
			drop_pointed(Input.is_action_pressed(&"wv_run"))
		elif step != Vector2i.ZERO or PadNav.accept() or PadNav.alt():
			if not _pad_on or _hover < 0:
				_hover = BAG if looting else selected
				_pad_on = true
			elif step != Vector2i.ZERO:
				_hover = _slot_moved(_hover, step)
			elif PadNav.accept() and _held == null and _stack(_hover) != null:
				_open_menu(_hover)
			elif PadNav.accept():
				_slot_take_or_put(_hover)
			elif PadNav.alt():
				_slot_half_or_one(_hover)
	_view.queue_redraw()


## Where a move from slot `i` lands: the bag's three rows of nine above, the
## hotbar's row below them.
## (What is looted lies in rows above those: rows -1, -2, ..)
func _slot_moved(i: int, by: Vector2i) -> int:
	var over := _loot_rows()
	var row := 3 if i < HOTBAR else (i - HOTBAR) / 9
	var col := i if i < HOTBAR else (i - HOTBAR) % 9
	if i >= BAG:
		row = (i - BAG) / 9 - over
		col = (i - BAG) % 9
	row = clampi(row + by.y, -over, 3)
	col = clampi(col + by.x, 0, 8)
	if row < 0:
		return mini(BAG + (row + over) * 9 + col, BAG + _loot.size() - 1)
	return col if row == 3 else HOTBAR + row * 9 + col


# ------------------------------------------------------------------ drawing

func _box(r: Rect2, fill: Color, radius: float, edge := Color(0, 0, 0, 0), width := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(radius * _k()))
	sb.corner_detail = 10
	sb.anti_aliasing = true
	if width > 0.0:
		sb.set_border_width_all(maxi(1, int(round(width * _k()))))
		sb.border_color = edge
	_view.draw_style_box(sb, r)


func _label(at: Vector2, text: String, px: float, color: Color, centred := false) -> void:
	var fs := int(px * _k())
	if centred:
		at.x -= _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5
	_view.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


func _draw_stack(r: Rect2, stack: Variant, fade := 1.0) -> void:
	if stack == null:
		return
	var k := _k()
	_view.draw_texture_rect(_icons[stack[0]], r.grow(-5.0 * k), false, Color(1, 1, 1, fade))
	if int(stack[1]) > 1:
		# The count, on a small dark pill in the corner.
		var label := str(int(stack[1]))
		var fs := int(20.0 * k)
		var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pill := Rect2(r.end - Vector2(w + 16.0 * k, 28.0 * k), Vector2(w + 12.0 * k, 24.0 * k))
		_box(pill, Color(0.03, 0.04, 0.05, 0.82 * fade), 12.0)
		_view.draw_string(_font, pill.position + Vector2(6.0, 18.5) * k, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(INK.r, INK.g, INK.b, fade))


func _draw_slot(r: Rect2, i: int, in_panel: bool) -> void:
	var picked := i == selected and i < HOTBAR
	var fill := SLOT if in_panel else Color(0.06, 0.07, 0.085, 0.62)
	if in_panel and i == _hover:
		fill = Color(1, 1, 1, 0.16)
		if _pad_on:
			_box(r.grow(4.0 * _k()), Color(0, 0, 0, 0), 16.0, ACCENT, 2.0)
	_box(r, fill, 14.0, ACCENT if picked else EDGE, 3.0 if picked else 1.5)
	if picked:
		# A short bar under the slot in hand.
		_box(Rect2(Vector2(r.get_center().x - 14.0 * _k(), r.end.y + 6.0 * _k()), Vector2(28.0, 4.0) * _k()), ACCENT, 2.0)


func _draw_view() -> void:
	var k := _k()
	if not menu_open:
		for i in HOTBAR:
			var r := _slot_rect(i)
			_draw_slot(r, i, false)
			_draw_stack(r, slots[i])
		if slots[selected] != null:
			_label(Vector2(_view.size.x * 0.5, _slot_rect(0).position.y - 16.0 * k), ITEMS[slots[selected][0]]["name"],
					22.0, Color(INK.r, INK.g, INK.b, 0.9), true)
		return
	var ease_in := 1.0 - pow(1.0 - _shown, 3.0)
	_view.draw_rect(Rect2(Vector2.ZERO, _view.size), Color(0.0, 0.01, 0.02, 0.55 * ease_in))
	_view.draw_set_transform(Vector2(0.0, (1.0 - ease_in) * 26.0 * k))
	if crafting:
		_draw_crafting(ease_in)
		_view.draw_set_transform(Vector2.ZERO)
		return
	var p := _panel_rect()
	_box(p.grow(10.0 * k), Color(0, 0, 0, 0.22 * ease_in), 34.0)          # a soft shadow
	_box(p, Color(PANEL.r, PANEL.g, PANEL.b, PANEL.a * ease_in), 26.0, EDGE, 1.5)
	var drop := _loot_drop()
	if looting:
		# WHAT IS LOOTED, over the bag: its name, TAKE ALL, its slots, and a hairline under them.
		_label(p.position + Vector2(33.0, 50.0) * k, _loot_name, 26.0, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.95 * ease_in))
		var all := _all_rect()
		_box(all, Color(1, 1, 1, 0.16 if _all_hover else 0.07), 12.0, ACCENT if _all_hover else EDGE, 1.5)
		_label(Vector2(all.get_center().x, all.position.y + 27.5 * k), "TAKE ALL", 20.0, Color(INK.r, INK.g, INK.b, 0.9 * ease_in), true)
		for n in _loot.size():
			var lr := _slot_rect(BAG + n)
			_draw_slot(lr, BAG + n, true)
			_draw_stack(lr, _loot[n], ease_in)
		_view.draw_rect(Rect2(Vector2(p.position.x + 33.0 * k, p.position.y + drop + 2.0 * k), Vector2(p.size.x - 66.0 * k, maxf(1.0, 1.5 * k))),
				Color(1, 1, 1, 0.1 * ease_in))
	_label(p.position + Vector2(33.0, 50.0) * k + Vector2(0, drop), "INVENTORY", 26.0, Color(INK.r, INK.g, INK.b, 0.92 * ease_in))
	var used := 0
	for i in BAG:
		if slots[i] != null:
			used += 1
	var tally := "%d / %d" % [used, BAG]
	var tw := _font.get_string_size(tally, HORIZONTAL_ALIGNMENT_LEFT, -1, int(20.0 * k)).x
	_label(Vector2(p.end.x - 33.0 * k - tw, p.position.y + drop + 48.0 * k), tally, 20.0, Color(INK.r, INK.g, INK.b, 0.5 * ease_in))
	# A hairline between the bag and the hotbar's row.
	var rule_y := _slot_rect(0).position.y - 12.0 * k
	_view.draw_rect(Rect2(Vector2(p.position.x + 33.0 * k, rule_y), Vector2(p.size.x - 66.0 * k, maxf(1.0, 1.5 * k))),
			Color(1, 1, 1, 0.1 * ease_in))
	for i in BAG:
		var r := _slot_rect(i)
		_draw_slot(r, i, true)
		_draw_stack(r, slots[i], ease_in)
	var mouse := _view.get_local_mouse_position()
	# (With a controller, what is picked up sits over the slot that is lit.)
	if _pad_on and _hover >= 0:
		mouse = _slot_rect(_hover).get_center() + Vector2(26, -26) * k
	if _menu_slot >= 0:
		_draw_menu()
	elif _held != null:
		_draw_stack(Rect2(mouse - Vector2(40, 40) * k, Vector2(80, 80) * k), _held)
	elif _hover >= 0 and _hover < _slot_count() and _stack(_hover) != null:
		var name: String = ITEMS[_stack(_hover)[0]]["name"]
		var w := _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(21.0 * k)).x
		var tip := Rect2(mouse + Vector2(18, -46) * k, Vector2(w + 28.0 * k, 38.0 * k))
		_box(tip, Color(0.03, 0.04, 0.05, 0.95), 12.0, EDGE, 1.5)
		_label(tip.position + Vector2(14, 26) * k, name, 21.0, INK)
	_view.draw_set_transform(Vector2.ZERO)


## The crafting menu: its tabs, and under them a row to each recipe of the tab
## chosen, its picture and name on the left, what it takes on the right with how
## many of each you have against how many it wants.
func _draw_crafting(fade: float) -> void:
	var k := _k()
	var c := _craft_rect()
	_box(c.grow(10.0 * k), Color(0, 0, 0, 0.22 * fade), 34.0)
	_box(c, Color(PANEL.r, PANEL.g, PANEL.b, PANEL.a * fade), 26.0, EDGE, 1.5)
	_label(c.position + Vector2(28.0, 50.0) * k, "CRAFTING", 26.0, Color(INK.r, INK.g, INK.b, 0.92 * fade))
	for t in TABS.size():
		var r := _tab_rect(t)
		var on := t == _tab
		_box(r, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85 * fade) if on else Color(1, 1, 1, (0.16 if t == _tab_hover else 0.065) * fade), 12.0,
				ACCENT if on else EDGE, 1.5)
		_label(Vector2(r.get_center().x, r.position.y + 31.0 * k), TABS[t], 20.0,
				Color(0.03, 0.04, 0.05, fade) if on else Color(INK.r, INK.g, INK.b, 0.9 * fade), true)
	var list := _tab_recipes()
	for n in list.size():
		var i: int = list[n]
		var r := _craft_row(n)
		var able := can_craft(i)
		var dim := (1.0 if able else 0.42) * fade
		var fill := SLOT
		if i == _made and _made_for > 0.0:
			fill = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.1 + 0.5 * _made_for / 0.45)
		elif i == _craft_hover and able:
			fill = Color(1, 1, 1, 0.16)
		_box(r, Color(fill.r, fill.g, fill.b, fill.a * fade), 12.0, ACCENT if (able and i == _craft_hover) else EDGE, 1.5)
		var id := String(RECIPES[i]["makes"])
		var icon := Rect2(r.position + Vector2(8.0, 3.0) * k, Vector2(44.0, 44.0) * k)
		_view.draw_texture_rect(_icons[id], icon, false, Color(1, 1, 1, dim))
		_label(r.position + Vector2(64.0, 33.0) * k, ITEMS[id]["name"], 22.0, Color(INK.r, INK.g, INK.b, 0.95 * dim))
		# What it takes, laid out from the right: a small picture and "have / want".
		var x := r.end.x - 12.0 * k
		var needs: Dictionary = RECIPES[i]["needs"]
		var ids := needs.keys()
		ids.reverse()
		for need in ids:
			var have := count_of(need)
			var text := "%d/%d" % [mini(have, 999), int(needs[need])]
			var fs := int(20.0 * k)
			var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			x -= w
			var enough := have >= int(needs[need])
			var ink := INK if enough else Color(1.0, 0.45, 0.4)
			_view.draw_string(_font, Vector2(x, r.position.y + 32.0 * k), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
					Color(ink.r, ink.g, ink.b, (0.9 if enough else 0.95) * fade * (1.0 if able or not enough else 0.6)))
			x -= 40.0 * k
			_view.draw_texture_rect(_icons[need], Rect2(Vector2(x, r.position.y + 7.0 * k), Vector2(36.0, 36.0) * k), false,
					Color(1, 1, 1, fade * (1.0 if enough else 0.55)))
			x -= 16.0 * k
