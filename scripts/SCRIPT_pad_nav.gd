class_name PadNav
extends RefCounted

# MENUS ON A CONTROLLER (the user's review of the controller: every menu was
# mouse or touch only). One place that turns the pad into what a menu needs:
#
#   step()     a move: the d-pad or the left stick, Vector2i(-1/0/1, -1/0/1)
#              (y down is +1); held, it repeats (a beat, then quicker)
#   accept()   A, just pressed: choose, press, tick, pick up
#   back()     B, just pressed: close, put back, leave
#   alt()      X, just pressed: the second thing (take half a stack, ...)
#   page()     LB or RB, just pressed: -1 or +1 (the next tab, pane, layer)
#   zoom()     the triggers, held: -1..1 (RT in, LT out), for a map
#   look()     the right stick: Vector2, for panning a map
#
# Each is worked out once a frame, whoever asks first, so every menu open
# that frame sees the same and none eats another's press. Only the pad is
# read here: the keyboard and the mouse go on as each menu already has them.

const DEAD := 0.5
const FIRST := 0.36          # seconds before a held move repeats
const AGAIN := 0.11          # ... and between repeats after

static var _frame := -1
static var _step := Vector2i.ZERO
static var _held := Vector2i.ZERO
static var _held_for := 0.0
static var _next_at := 0.0
static var _accept := false
static var _back := false
static var _alt := false
static var _drop := false
static var _page := 0
static var _was := {}        # a button -> was it down last frame
## FOR TESTS: a pad that is not there (tests/CHECK_pad_menus.gd). Buttons held
## (JoyButton -> true) and axes (JoyAxis -> value); while either is not empty,
## it is read instead of any real pad, and a pad counts as present.
static var fake_buttons := {}
static var fake_axes := {}


static func _button(b: JoyButton) -> bool:
	if not fake_buttons.is_empty() or not fake_axes.is_empty():
		return bool(fake_buttons.get(b, false))
	for pad in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(pad, b):
			return true
	return false


static func _axis(a: JoyAxis) -> float:
	if not fake_buttons.is_empty() or not fake_axes.is_empty():
		return float(fake_axes.get(a, 0.0))
	var most := 0.0
	for pad in Input.get_connected_joypads():
		var v := Input.get_joy_axis(pad, a)
		if absf(v) > absf(most):
			most = v
	return most


static func _just(b: JoyButton) -> bool:
	var now := _button(b)
	var before := bool(_was.get(b, false))
	_was[b] = now
	return now and not before


static func _update() -> void:
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return
	_frame = frame
	var dt := 1.0 / maxf(Engine.get_frames_per_second(), 10.0)
	var want := Vector2i.ZERO
	var lx := _axis(JOY_AXIS_LEFT_X)
	var ly := _axis(JOY_AXIS_LEFT_Y)
	want.x = (-1 if _button(JOY_BUTTON_DPAD_LEFT) or lx < -DEAD else (1 if _button(JOY_BUTTON_DPAD_RIGHT) or lx > DEAD else 0))
	want.y = (-1 if _button(JOY_BUTTON_DPAD_UP) or ly < -DEAD else (1 if _button(JOY_BUTTON_DPAD_DOWN) or ly > DEAD else 0))
	_step = Vector2i.ZERO
	if want == Vector2i.ZERO:
		_held = Vector2i.ZERO
	elif want != _held:
		_held = want
		_held_for = 0.0
		_next_at = FIRST
		_step = want
	else:
		_held_for += dt
		if _held_for >= _next_at:
			_next_at += AGAIN
			_step = want
	_accept = _just(JOY_BUTTON_A)
	_back = _just(JOY_BUTTON_B)
	_alt = _just(JOY_BUTTON_X)
	_drop = _just(JOY_BUTTON_Y)
	var lb := _just(JOY_BUTTON_LEFT_SHOULDER)
	var rb := _just(JOY_BUTTON_RIGHT_SHOULDER)
	_page = (-1 if lb else 0) + (1 if rb else 0)


static func step() -> Vector2i:
	_update()
	return _step


static func accept() -> bool:
	_update()
	return _accept


static func back() -> bool:
	_update()
	return _back


static func alt() -> bool:
	_update()
	return _alt


## Y: in the bag, drop what is pointed at.
static func drop() -> bool:
	_update()
	return _drop


static func page() -> int:
	_update()
	return _page


static func zoom() -> float:
	_update()
	return clampf(_axis(JOY_AXIS_TRIGGER_RIGHT) - _axis(JOY_AXIS_TRIGGER_LEFT), -1.0, 1.0)


static func look() -> Vector2:
	_update()
	var v := Vector2(_axis(JOY_AXIS_RIGHT_X), _axis(JOY_AXIS_RIGHT_Y))
	return v if v.length() > 0.2 else Vector2.ZERO


## Is any menu up (the explorer stands still under one: the stick and A are
## the menu's then, not walking and jumping).
static func menu_up() -> bool:
	return Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open \
			or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open


## Is a pad there at all (to show which item is picked, and the pad's hints).
static func present() -> bool:
	return not fake_buttons.is_empty() or not fake_axes.is_empty() or not Input.get_connected_joypads().is_empty()
