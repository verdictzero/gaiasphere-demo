class_name Sleep
extends CanvasLayer

# SLEEP (the user: "more psychosis equals less sleep quality equals you wake up
# more during the night. The watcher can only detect you when you're awake. So
# sleeping through the night is important").
#
# A BEDROLL (crafted: SCRIPT_inventory.gd) in the hand, and the use button:
# you LIE DOWN where you stand. Then:
#
#   LYING     awake, on your back, looking about. You are falling asleep: it
#             takes `nods_off` seconds (least, most: the more psychosis the
#             longer; half as long again in the open). THE WATCHER CAN STILL
#             SEE YOU, and while it has you in its light you do not sleep at
#             all. Move, and you get up.
#   ASLEEP    the night goes by `speed` times as fast, the eyes all but shut.
#             Fatigue goes (all of it in one whole night), and the mind is
#             eased under a roof or troubled in the open (Vitals.sleep). THE
#             WATCHER DOES NOT SEE A SLEEPER (SCRIPT_watcher.gd asks Vitals'
#             `asleep`): its light goes over you and on.
#
# AND YOU WAKE. A sound mind under a roof sleeps through; a disturbed one
# wakes, `wakes_worst` times a night at the worst of it, and the open adds
# `wakes_open` more: by chance, at any moment of the night. Woken, you are
# LYING again, the night at its own pace, the Watcher wherever its round has
# brought it, and must fall asleep again.
#
# It ends at first light. By day there is no sleeping unless you are tired
# (fatigue past Vitals' `tired_at`), and then only until you are rested.
#
# TO BUILD ON THIS: a bed is a thing that calls `lie_down()`; `woke` and
# `slept` are there to hang sounds and sights on; `state` says which it is.

enum { UP, LYING, ASLEEP }

signal lay_down
signal slept            # fell asleep
signal woke(in_the_night: bool)
signal got_up

@export var explorer_path: NodePath = ^"../Explorer"
@export var vitals_path: NodePath = ^"../Vitals"
@export var inventory_path: NodePath = ^"../Inventory"
@export var enviro_path: NodePath = ^"../Enviro"
## The thing in the hand that is lain down on.
@export var bed_item := "bedroll"
## How many times as fast the night goes by asleep.
@export var speed := 10.0
## Seconds lying before sleep comes: with a sound mind, and at the worst.
@export var nods_off := Vector2(6.0, 45.0)
## Wakings in a whole night at the worst of psychosis, and what sleeping in the
## open adds to that.
@export var wakes_worst := 5.0
@export var wakes_open := 0.7
## The least a sleep lasts before a waking, seconds of the night.
@export var least_sleep := 25.0
## How long a whole night is, seconds (asked of the sky at the start, if there is one).
@export var night_length := 975.0
## How high the eyes are lying down, metres.
@export var lying_eyes := 0.35

var state := UP
## For a test with no sky: true or false says whether it is night.
var night_override: Variant = null
var _explorer: Node3D
var _vitals: Vitals
var _bag: Inventory
var _lids: ColorRect
var _words: Label
var _nod := 0.0             # seconds lain toward sleep
var _slept := 0.0           # seconds of this sleep
var _told := 0.0            # seconds the words stay up
var _by_day := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 28
	_rng.randomize()
	_explorer = get_node_or_null(explorer_path)
	_vitals = get_node_or_null(vitals_path) as Vitals
	_bag = get_node_or_null(inventory_path) as Inventory
	var enviro := get_node_or_null(enviro_path)
	if enviro != null and enviro.get("day_minutes") != null:
		var tilt := deg_to_rad(float(enviro.get("latitude"))) if enviro.get("latitude") != null else 0.0
		night_length = float(enviro.get("day_minutes")) * 60.0 * (PI - 2.0 * asin(clampf(0.05 / maxf(cos(tilt), 0.01), 0.0, 1.0))) / TAU
	_lids = ColorRect.new()
	_lids.color = Color(0, 0, 0, 0)
	_lids.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lids.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lids)
	_words = Label.new()
	_words.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_words.add_theme_font_size_override(&"font_size", 22)
	_words.add_theme_color_override(&"font_color", Color(0.93, 0.95, 0.97, 0.85))
	_words.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_words.add_theme_constant_override(&"outline_size", 5)
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_words.offset_left = -400.0
	_words.offset_right = 400.0
	_words.offset_top = 90.0
	_words.offset_bottom = 120.0
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_words)


func _exit_tree() -> void:
	if state == ASLEEP:
		Engine.time_scale = 1.0


func is_night() -> bool:
	if night_override != null:
		return bool(night_override)
	return _vitals != null and _vitals.is_night()


func _sheltered() -> bool:
	return _vitals != null and _vitals.under_cover()


## Can sleep be had now? "" if so; if not, why not, in words for the screen.
func cannot() -> String:
	if _explorer == null or _vitals == null:
		return "NO"
	if _explorer.get("flying") == true or _explorer.get("swimming") == true or _explorer.get("driving") != null:
		return "NOT HERE"
	if not is_night() and _vitals.fatigue < _vitals.tired_at:
		return "YOU ARE NOT TIRED"
	return ""


## LIE DOWN (the bedroll does; a bed will). False, and words why, if it cannot be.
func lie_down() -> bool:
	if state != UP:
		return false
	var why := cannot()
	if why != "":
		_say(why, 2.0)
		return false
	state = LYING
	_nod = 0.0
	_by_day = not is_night()
	_explorer.set("asleep", true)
	_eyes(lying_eyes)
	lay_down.emit()
	return true


## UP AGAIN, from lying or from sleep.
func get_up() -> void:
	if state == UP:
		return
	_wake_body()
	state = UP
	_explorer.set("asleep", false)
	_eyes(float(_explorer.get("eye_height")) if _explorer.get("eye_height") != null else 1.6)
	got_up.emit()


func _wake_body() -> void:
	if state == ASLEEP:
		Engine.time_scale = 1.0
		_vitals.asleep = false


func _eyes(high: float) -> void:
	var cam: Variant = _explorer.get("_cam")
	if cam is Camera3D and is_inside_tree():
		create_tween().tween_property(cam, "position:y", high, 0.6).set_trans(Tween.TRANS_SINE)


func _say(what: String, seconds: float) -> void:
	if _words != null:
		_words.text = what
		_told = seconds


## How long sleep takes to come now, seconds lying.
func nod_time() -> float:
	return lerpf(nods_off.x, nods_off.y, _vitals.scrutiny()) * (1.0 if _sheltered() else 1.5)


## Wakings to a whole night, as things stand.
func wakes_a_night() -> float:
	return wakes_worst * _vitals.scrutiny() + (0.0 if _sheltered() else wakes_open)


func _watched() -> bool:
	if not is_inside_tree():
		return false
	for w: Node in get_tree().get_nodes_in_group(&"watchers"):
		if w.get("seeing") == true:
			return true
	return false


func _process(delta: float) -> void:
	# (`delta` asleep is the night's, `speed` times the clock's: the words and
	# the eyelids go by the clock.)
	var real := delta / maxf(Engine.time_scale, 0.01)
	_told = maxf(_told - real, 0.0)
	if _words != null:
		_words.visible = _told > 0.0 or state != UP
	if _explorer == null or _vitals == null:
		return
	var menu := Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open
	if state == UP:
		_shut(0.0, real)
		if not menu and _bag != null and _bag.slots[_bag.selected] != null and String(_bag.slots[_bag.selected][0]) == bed_item:
			if _told <= 0.0:
				_words.text = "LIE DOWN" if cannot() == "" else cannot()
				_words.visible = true
			if InputMap.has_action(&"wv_attack") and Input.is_action_just_pressed(&"wv_attack"):
				lie_down()
		return
	# Up, by moving; or because something is wrong.
	var stirred := not menu and InputMap.has_action(&"wv_forward") and (Input.get_vector(&"wv_left", &"wv_right", &"wv_forward", &"wv_back").length() > 0.5 or Input.is_action_just_pressed(&"wv_up"))
	if stirred or _vitals.health <= 0.0 or _explorer.get("arrived") == false:
		get_up()
		return
	step(delta)
	_shut(0.94 if state == ASLEEP else 0.75 * smoothstep(0.3, 1.0, _nod / maxf(nod_time(), 0.1)), real)


## The eyelids, toward `much` shut.
func _shut(much: float, real: float) -> void:
	if _lids != null:
		_lids.color.a = move_toward(_lids.color.a, much, real * 1.2)


## What lying and sleeping do in `delta` seconds (of the night, asleep).
func step(delta: float) -> void:
	if state == LYING:
		# (In its light there is no sleeping.)
		if _watched():
			_nod = 0.0
			_say("IT SEES YOU", 1.0)
			return
		if cannot() != "":
			_say("MORNING" if _by_day == false else "RESTED", 3.0)
			get_up()
			return
		_nod += delta
		if _told <= 0.0:
			_say("FALLING ASLEEP", 0.5)
		if _nod >= nod_time():
			state = ASLEEP
			_slept = 0.0
			_vitals.asleep = true
			Engine.time_scale = speed
			_say("ASLEEP", 2.0)
			slept.emit()
		return
	if state != ASLEEP:
		return
	_slept += delta
	_vitals.sleep(delta / maxf(night_length, 1.0) * 8.0, _sheltered(), is_night())
	# The end of it: first light; or, by day, rested.
	if (not _by_day and not is_night()) or (_by_day and _vitals.fatigue <= 0.0):
		_wake_body()
		_say("MORNING" if not _by_day else "RESTED", 3.0)
		woke.emit(false)
		get_up()
		return
	# Woken in the night: by chance, the likelier the worse the mind.
	if _slept >= least_sleep and _rng.randf() < wakes_a_night() / maxf(night_length, 1.0) * delta:
		_wake_body()
		state = LYING
		_nod = 0.0
		_say("YOU WAKE", 2.5)
		woke.emit(true)
