class_name TitleMenu
extends CanvasLayer

# THE TITLE SCREEN, which is also the pause menu.
#
# AT THE START it is all there is (scenes/SCENE_title.tscn, the program's first
# scene: this, and the graphics panel): a photograph of the island's forest
# (branding/title_bg.jpg: the game's own picture, at its highest settings, the
# sun coming through the firs) and the game's name on it. NOTHING OF THE ISLAND
# IS LOADED UNTIL START (or LOAD) IS PRESSED: then the game's scene is read in,
# the photograph stays up with how far along the island is, and the game opens
# by itself when it is ready. Escape (or the MENU touch button) in the game
# brings the menu back over the game itself, which stops while it is up: START
# reads RESUME then, and SAVE can be used.
# (The game's scene run by itself, as a test may, has the title the old way:
# over the island as it loads, START greyed until it has.)
#
#   START / RESUME   into the game
#   SAVE             writes the game to user://save.dat (one save)
#   LOAD             reads it back
#   OPTIONS          the game's settings panels, one tab for each there is
#                    (graphics, environment, options: whichever are in the
#                    scene), drawn as themselves with the tabs across the top
#   QUIT             (not on a phone, which has its own way out)
#
# WHAT A SAVE HOLDS: where you stand and which way you face; health, hunger,
# stamina and breath; the bag and what is in hand; the hour and the weather;
# EVERYTHING BUILT (every piece of every building, every power
# part with its charge and every cable as it lies); every
# tree felled and rock quarried; where the truck is. Not the cows (a herd is made
# up again overnight anyway).
# A load takes down what is built and builds what the save has. One thing it
# cannot do is stand a felled tree back up: trees felled since the save stay
# felled until the game is started afresh.

const SAVE := "user://save.dat"
const SAVE_VERSION := 1
const PANEL := Color(0.075, 0.085, 0.1, 0.9)
const EDGE := Color(1, 1, 1, 0.16)
const ACCENT := Color(0.24, 0.73, 0.76)
const INK := Color(0.95, 0.96, 0.98)
## The settings panels there may be, and what each tab says.
const PANES := [["GraphicsMenu", "GRAPHICS"], ["EnvironmentMenu", "ENVIRONMENT"], ["OptionsMenu", "OPTIONS"], ["CrtMenu", "CRT"]]

const GAME := "res://scenes/SCENE_gaiasphere_demo.tscn"

## True while it is up: nothing in the game takes input.
static var menu_open := false
## From the title to the game's own menu: START was pressed (and LOAD, if it was).
static var entering := false
static var pending_load := false

var _front := false               # the title by itself: no island behind it
var _going_detail := ""
## Kinds of file never read ahead on other threads (see `_enter`).
const NOT_AHEAD := ["gdshader", "gdshaderinc", "tres", "res", "material", "tscn", "scn"]
const PRELOAD_LIST := "res://data/preload_list.txt"
var _ahead: PackedStringArray = []      # asked for so far
var _queue: PackedStringArray = []      # still to be asked for
## HOW MANY ARE READ AHEAD AT ONCE. All two hundred were asked for together, each
## free to start threads of its own, and on an eight-thread PC (2027.56) the game
## stopped dead a second and a half in: they had the threads tied up waiting on
## one another. Now a few at a time, and none starting threads of its own: two
## fewer than the threads the pool has, so one is always free for whatever a
## load is waiting on (and the scene itself is being read on another).
## (`--no-read-ahead` on the command line reads nothing ahead at all.)
var AHEAD_AT_ONCE: int = clampi(OS.get_processor_count() - 3, 1, 6)
var _log_left := 0.0
var _log_done := {}
## What was read ahead, held until the game's own parts have taken it from the
## cache (a resource nobody holds is let go): emptied by the loading cover.
static var held: Array[Resource] = []
var SETTING_UP: String = LoadingCover.with_percent(LoadingCover.SAYS["setting_up"], int(round(LoadingCover.PART["read"] * 100.0)))
var _read_whole := 0
var _going := false               # ... and START pressed: the game being read in
var _auto := false                # in the game, come from the title: opens by itself

var _view: Control
var _backdrop: Control
var _behind: CanvasLayer
var _tabs: CanvasLayer
var _tab_view: Control
var _font: Font
var _logo: Texture2D
var _photo: Texture2D
var _boot := true                 # the title, before the game has been entered
var _ready_to_play := false
var _options := false
var _pane := 0
var _panes: Array = []            # [node, label] of those in the scene
var _hover := -1
var _note := ""
var _note_left := 0.0
var _was_captured := false
var _pane_layers := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 210
	menu_open = true
	_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	_logo = load("res://branding/logo.png")
	if ResourceLoader.exists("res://branding/title_bg.jpg"):
		_photo = load("res://branding/title_bg.jpg")
	if not InputMap.has_action(&"wv_menu"):
		InputMap.add_action(&"wv_menu")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_ESCAPE
		InputMap.action_add_event(&"wv_menu", key)
		# (Start on a controller: the menu, as on any game. The bag is Back.)
		var start := InputEventJoypadButton.new()
		start.button_index = JOY_BUTTON_START
		InputMap.action_add_event(&"wv_menu", start)
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.draw.connect(_draw_view)
	_view.gui_input.connect(_on_gui_input)
	add_child(_view)
	var behind := CanvasLayer.new()
	behind.layer = -2
	add_child(behind)
	_behind = behind
	_backdrop = Control.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.draw.connect(_draw_backdrop)
	behind.add_child(_backdrop)
	# The tabs go over the panels they choose between.
	_tabs = CanvasLayer.new()
	_tabs.layer = layer + 2
	_tabs.visible = false
	add_child(_tabs)
	_tab_view = Control.new()
	_tab_view.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tab_view.custom_minimum_size = Vector2(0, 80)
	_tab_view.mouse_filter = Control.MOUSE_FILTER_PASS
	_tab_view.draw.connect(_draw_tabs)
	_tab_view.gui_input.connect(_on_tab_input)
	_tabs.add_child(_tab_view)
	for entry: Array in PANES:
		var node := get_node_or_null("../" + String(entry[0]))
		if node != null and node.has_method(&"set_open"):
			node.process_mode = Node.PROCESS_MODE_ALWAYS
			_panes.append([node, String(entry[1])])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_front = get_node_or_null(^"../Explorer") == null
	if _front:
		_ready_to_play = true
		return
	if entering:
		entering = false
		_auto = true
		# (THE GAME BEING MADE READY: the loading screen is the loading cover's
		# and nothing of the title is drawn over it, SCRIPT_loading_cover.gd.)
		return
	# RUN BY A SCRIPT (the bake, the tests, the renders: `godot --script ...`), there
	# is nobody to press START: it stands aside, and comes up only if asked for.
	# (VES_TITLE in the environment: a test of the title itself, which wants it.)
	if get_tree().get_script() != null and not OS.has_environment("VES_TITLE"):
		menu_open = false
		_boot = false
		_view.visible = false
		_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer = 60
		_tabs.layer = 62


func _exit_tree() -> void:
	if not _going:
		menu_open = false
	get_tree().paused = false


func _loaded() -> bool:
	var explorer := get_node_or_null(^"../Explorer")
	return explorer != null and bool(explorer.get("arrived"))


func _process(delta: float) -> void:
	_note_left = maxf(_note_left - delta, 0.0)
	if menu_open:
		_pad()
	if _going:
		LoadingCover.alive()
		var read := []
		var status := ResourceLoader.load_threaded_get_status(GAME, read)
		var sum := float(read[0]) if not read.is_empty() else 0.0
		var waiting := status == ResourceLoader.THREAD_LOAD_IN_PROGRESS or not _queue.is_empty()
		# (The next few asked for, as those before them finish.)
		var busy := 0
		for path in _ahead:
			busy += 1 if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS else 0
		while busy < AHEAD_AT_ONCE and not _queue.is_empty():
			var next := _queue[0]
			_queue.remove_at(0)
			if ResourceLoader.load_threaded_request(next, "", false) == OK:
				_ahead.append(next)
				busy += 1
		for path in _ahead:
			var got := []
			var st := ResourceLoader.load_threaded_get_status(path, got)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				waiting = true
				sum += float(got[0]) if not got.is_empty() else 0.0
			else:
				sum += 1.0
		if LoadingCover.VERBOSE:
			_log_reading(_d_of_frame(), status, sum)
		if waiting:
			_read_whole = int(LoadingCover.PART["read"] * 100.0 * sum / float(1 + _ahead.size() + _queue.size()))
			_going_detail = LoadingCover.with_percent(LoadingCover.SAYS["reading_game"], _read_whole)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				status = ResourceLoader.THREAD_LOAD_IN_PROGRESS
		if status == ResourceLoader.THREAD_LOAD_LOADED and _going_detail != SETTING_UP:
			LoadingCover.log_line("STAGE read in: the scene and everything read ahead; now the scene goes in and its parts set themselves up (the screen stands still for this)")
			# (Said and drawn before the scene goes in: putting it in the tree
			# holds the screen still while every part of the world sets itself up.)
			_going_detail = SETTING_UP
			_view.queue_redraw()
			return
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			held.clear()
			for path in _ahead:
				if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
					var r := ResourceLoader.load_threaded_get(path)
					if r != null:
						held.append(r)
			_ahead.clear()
			set_process(false)
			get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(GAME) as PackedScene)
			return
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_going = false
			entering = false
			_say("THE GAME COULD NOT BE READ")
	if not _ready_to_play and _loaded():
		_ready_to_play = true
		if _auto:
			_auto = false
			if pending_load and not load_game():
				_say("NO SAVE THAT CAN BE READ")
			pending_load = false
			play()
	if menu_open:
		# The game stands still behind it, once there is a game to stand still.
		if _ready_to_play and not _front and not get_tree().paused:
			get_tree().paused = true
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# A panel shut from inside itself (its own key, a click beside it): back to
		# the buttons, unless another has been opened.
		if _options and not _pane_open():
			_leave_options()
	_view.queue_redraw()
	_tab_view.queue_redraw()
	# THE TITLE'S PICTURE IS GONE THE MOMENT THE TITLE IS: it is on a layer of
	# its own and was only drawn again when the menu was, so once the menu shut
	# it stayed as last drawn, over the game.
	var wanted := menu_open and _boot and not _going and not _auto
	if _backdrop.visible != wanted:
		_backdrop.visible = wanted
	if wanted:
		_backdrop.queue_redraw()


func _d_of_frame() -> float:
	return get_process_delta_time()


## The loading log while the game is read in: each file read ahead as it
## finishes (or fails), and every second how far along and what is still
## being read.
func _log_reading(delta: float, status: int, sum: float) -> void:
	for path in _ahead:
		if _log_done.has(path):
			continue
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_log_done[path] = true
			LoadingCover.log_line("  read %s" % path)
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_log_done[path] = true
			LoadingCover.log_line("  FAILED to read %s (status %d)" % [path, st])
	if float(Time.get_ticks_msec()) < _log_left:
		return
	_log_left = float(Time.get_ticks_msec()) + LoadingCover.LOG_EVERY * 1000.0
	var still: Array = []
	for path in _ahead:
		if not _log_done.has(path):
			still.append(path.get_file())
	for path in _queue:
		still.append(path.get_file())
	LoadingCover.log_line("%s  ·  the scene %s  ·  %d of %d read ahead still being read%s  ·  frame %.0f ms  ·  memory %.0f MB" % [
		_going_detail, ["invalid", "being read", "FAILED", "read"][clampi(status, 0, 3)], still.size(), _ahead.size() + _queue.size(),
		(": " + ", ".join(still.slice(0, 6)) + ("..." if still.size() > 6 else "")) if not still.is_empty() else "",
		delta * 1000.0, float(OS.get_static_memory_usage()) / 1048576.0])


func _pane_open() -> bool:
	for entry: Array in _panes:
		if bool((entry[0] as Node).get(&"menu_open")):
			return true
	return false


# ------------------------------------------------------------------ in and out

func show_menu() -> void:
	if menu_open:
		return
	menu_open = true
	_boot = false
	layer = 60
	_tabs.layer = 62
	_view.visible = true
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


## From the title: the game's scene is read in (on another thread, the title still
## drawing), and its own menu takes over from this one.
func _enter(with_save: bool) -> void:
	if _going:
		return
	_leave_options()
	if ResourceLoader.load_threaded_request(GAME, "", false) != OK:
		_say("THE GAME COULD NOT BE READ")
		return
	# AND WHAT THE GAME'S PARTS READ AS THEY SET THEMSELVES UP (models, 4K
	# textures: seconds of it), read now on other threads while the spinner
	# goes round, so their own load() finds them waiting (tests/LIST_preload.gd).
	LoadingCover.started_ms = Time.get_ticks_msec()
	LoadingCover.log_line("PLAY: reading the game's scene, %s, on another thread" % GAME)
	LoadingCover.start_watchdog()
	_ahead.clear()
	_queue.clear()
	if not "--no-read-ahead" in OS.get_cmdline_user_args() and not "--no-read-ahead" in OS.get_cmdline_args():
		var list := FileAccess.get_file_as_string(PRELOAD_LIST)
		for line in list.split("\n", false):
			var path := line.strip_edges()
			# NO SHADERS OR MATERIALS AMONG THEM (2027.61 on Linux, started by a
			# double-click, died of a segmentation fault 2.9 s in, six shaders
			# being read at once while the scene's own thread read the same ones;
			# never from a console, where printing slows the threads). They are
			# small, and the scene and its parts read them themselves, one thread.
			if path != "" and not path.get_extension() in NOT_AHEAD and ResourceLoader.exists(path):
				_queue.append(path)
	LoadingCover.log_line("and %d of its models and textures to read ahead, %d at a time (%s)%s" % [_queue.size(), AHEAD_AT_ONCE, PRELOAD_LIST,
			"" if not _queue.is_empty() else "   (--no-read-ahead: none)"])
	_log_left = 0.0
	_read_whole = 0
	_going = true
	entering = true
	pending_load = with_save


func play() -> void:
	if _front:
		_enter(false)
		return
	if not _ready_to_play:
		return
	_leave_options()
	menu_open = false
	_boot = false
	_view.visible = false
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _enter_options(pane: int) -> void:
	if _panes.is_empty():
		return
	_options = true
	_pane = clampi(pane, 0, _panes.size() - 1)
	_tabs.visible = true
	for i in _panes.size():
		var node: CanvasLayer = _panes[i][0]
		if not _pane_layers.has(node):
			_pane_layers[node] = node.layer
		node.layer = layer + 1
		node.call(&"set_open", i == _pane)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _leave_options() -> void:
	if not _options:
		return
	_options = false
	_tabs.visible = false
	for entry: Array in _panes:
		var node: CanvasLayer = entry[0]
		if bool(node.get(&"menu_open")):
			node.call(&"set_open", false)
		if _pane_layers.has(node):
			node.layer = int(_pane_layers[node])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	# A PRESS ON A BUTTON IS TAKEN HERE, as raw input (a mouse button, or a finger),
	# and not left to the panel's own `gui_input`: this is the one screen that must
	# not fail to answer, and here nothing can stand between it and the press.
	if menu_open and not _options:
		var at := Vector2.INF
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			at = (event as InputEventMouseButton).position
		elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			at = (event as InputEventScreenTouch).position
		elif event is InputEventMouseMotion:
			_hover_at((event as InputEventMouseMotion).position)
		if at != Vector2.INF:
			# (A finger also arrives as a mouse press a moment later: one of the two.)
			var now := Time.get_ticks_msec()
			if now - _pressed_at < 250:
				get_viewport().set_input_as_handled()
				return
			var buttons := _buttons()
			for i in buttons.size():
				if _button_rect(i, buttons.size()).has_point(at) and bool(buttons[i][2]):
					_pressed_at = now
					get_viewport().set_input_as_handled()
					_press(String(buttons[i][1]))
					return
	if not event.is_action_pressed(&"wv_menu"):
		return
	if menu_open:
		if _options:
			_leave_options()
			get_viewport().set_input_as_handled()
		elif not _boot:
			play()
			get_viewport().set_input_as_handled()
		return
	# In the game: Escape shuts whatever panel is up first (theirs to do), and
	# brings this up only when none is.
	if Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open:
		return
	if _ready_to_play:
		show_menu()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ the buttons

## THE MENU ON A CONTROLLER (PadNav): up and down go from button to button
## (the lit one is the one A presses), A presses it, B resumes the game; in
## OPTIONS, LB and RB go from pane to pane and B comes back out (the panes do
## their own rows, SCRIPT_options_menu.gd and the rest).
func _pad() -> void:
	if _going or _auto:
		return
	if _options:
		var by := PadNav.page()
		if by != 0:
			_enter_options(posmod(_pane + by, _panes.size()))
		if PadNav.back():
			_leave_options()
		return
	var list := _buttons()
	if list.is_empty():
		return
	var live: Array = []
	for i in list.size():
		if bool(list[i][2]):
			live.append(i)
	if live.is_empty():
		return
	var step := PadNav.step()
	if (_hover < 0 or not live.has(_hover)) and (step.y != 0 or PadNav.accept() or PadNav.present()):
		_hover = live[0]
	elif step.y != 0:
		_hover = live[posmod(live.find(_hover) + step.y, live.size())]
	if PadNav.accept() and _hover >= 0 and live.has(_hover):
		_press(String(list[_hover][1]))
	elif PadNav.back() and not _boot:
		play()


func _buttons() -> Array:
	if _going or _auto:
		return []
	var out: Array = [["START" if _boot else "RESUME", "play", _ready_to_play]]
	if not _boot:
		# (The map and the systems screen, which have no button of their own on a
		# controller.)
		out.append(["MAP", "map", _ready_to_play])
		out.append(["SYSTEMS", "systems", _ready_to_play])
	out.append(["SAVE", "save", _ready_to_play and not _boot])
	out.append(["LOAD", "load", _ready_to_play and FileAccess.file_exists(SAVE)])
	out.append(["OPTIONS", "options", not _panes.is_empty()])
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		out.append(["QUIT", "quit", true])
	return out


func _k() -> float:
	return UiFit.scale(_view.size)


func _button_rect(i: int, n: int) -> Rect2:
	var k := _k()
	var size := Vector2(380.0, 64.0) * k
	var top := _view.size.y * 0.47
	return Rect2(Vector2((_view.size.x - size.x) * 0.5, top + (size.y + 16.0 * k) * float(i)), size)


var _pressed_at := -1000


func _hover_at(at: Vector2) -> void:
	_hover = -1
	var list := _buttons()
	for i in list.size():
		if _button_rect(i, list.size()).has_point(at):
			_hover = i


## (Presses are taken in `_input`; this only keeps them from going on through to
## the game behind.)
func _on_gui_input(_event: InputEvent) -> void:
	pass


func _press(what: String) -> void:
	match what:
		"play":
			play()
		"save":
			_say("SAVED" if save_game() else "COULD NOT SAVE")
		"load":
			if _front:
				_enter(true)
			elif load_game():
				play()
			else:
				_say("NO SAVE THAT CAN BE READ")
		"options":
			_enter_options(_pane)
		"map", "systems":
			play()
			var scene := get_tree().current_scene
			var screen := scene.find_child("MapMenu" if what == "map" else "NetworkMenu", true, false) if scene != null else null
			if screen != null and screen.has_method(&"set_open"):
				screen.call(&"set_open", true)
		"quit":
			get_tree().quit()


func _say(text: String) -> void:
	_note = text
	_note_left = 2.5


# ------------------------------------------------------------------ the tabs

func _tab_rect(i: int) -> Rect2:
	var k := _k()
	var n := _panes.size() + 1                # and BACK
	var w := 230.0 * k
	var gap := 12.0 * k
	var total := w * float(n) + gap * float(n - 1)
	return Rect2(Vector2((_view.size.x - total) * 0.5 + (w + gap) * float(i), 12.0 * k), Vector2(w, 46.0 * k))


func _on_tab_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	for i in _panes.size() + 1:
		if _tab_rect(i).has_point(mb.position):
			if i == _panes.size():
				_leave_options()
			else:
				_enter_options(i)
			_tab_view.accept_event()
			return


func _draw_tabs() -> void:
	if not _options:
		return
	var k := _k()
	_tab_view.custom_minimum_size = Vector2(0, 70.0 * k)
	for i in _panes.size() + 1:
		var r := _tab_rect(i)
		var on := i == _pane and i < _panes.size()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85) if on else Color(0.06, 0.07, 0.09, 0.92)
		sb.set_corner_radius_all(int(12.0 * k))
		sb.set_border_width_all(maxi(1, int(1.5 * k)))
		sb.border_color = ACCENT if on else EDGE
		sb.anti_aliasing = true
		_tab_view.draw_style_box(sb, r)
		var text: String = "BACK" if i == _panes.size() else String(_panes[i][1])
		var fs := int(21.0 * k)
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_tab_view.draw_string(_font, Vector2(r.get_center().x - w * 0.5, r.position.y + 31.0 * k), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(0.03, 0.04, 0.05) if on else INK)


# ------------------------------------------------------------------ drawing

func _label(at: Vector2, text: String, px: float, color: Color, align := 1) -> void:
	var fs := int(px * _k())
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_view.draw_string(_font, at - Vector2(w * 0.5 * float(align), 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


## The title's picture, on a layer of its own UNDER the CRT's glass (the pass is
## on layer -1, SCRIPT_crt_menu.gd), so that the picture is behind the glass
## and the name, the buttons and every panel are in front of it.
func _draw_backdrop() -> void:
	if not menu_open or not _boot:
		return
	var full := Rect2(Vector2.ZERO, _backdrop.size)
	if true:
		# The photograph, filling the screen whatever its shape.
		_backdrop.draw_rect(full, Color(0.02, 0.04, 0.03))
		if _photo != null:
			var ps := Vector2(_photo.get_size())
			var fit := maxf(full.size.x / ps.x, full.size.y / ps.y)
			var size := ps * fit
			_backdrop.draw_texture_rect(_photo, Rect2((full.size - size) * 0.5, size), false)
		# Darker toward the foot, where the buttons are, and a little all over.
		# (One smooth shade from top to foot: bands of it showed as lines.)
		var mid := full.size.y * 0.55
		var top := Color(0, 0, 0, 0.12)
		var half := Color(0, 0, 0, 0.12 + 0.4 * 0.55 * 0.55)
		var low := Color(0, 0, 0, 0.52)
		_backdrop.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(full.size.x, 0), Vector2(full.size.x, mid), Vector2(0, mid)]),
				PackedColorArray([top, top, half, half]))
		_backdrop.draw_polygon(PackedVector2Array([Vector2(0, mid), Vector2(full.size.x, mid), Vector2(full.size.x, full.size.y), Vector2(0, full.size.y)]),
				PackedColorArray([half, half, low, low]))


func _draw_view() -> void:
	if not menu_open:
		return
	# START PRESSED: from here until the game is there it is the loading screen
	# (the same one the loading cover draws once the game's scene is in:
	# LoadingCover.draw_screen), and nothing of the title is left on it.
	if _going:
		var big: String = LoadingCover.SAYS["loading"] if _read_whole <= 0 else String(LoadingCover.SAYS["loading_percent"]) % _read_whole
		if _going_detail == SETTING_UP:
			big = String(LoadingCover.SAYS["loading_percent"]) % int(round(LoadingCover.PART["read"] * 100.0))
		LoadingCover.draw_screen(_view, _font, _logo, big, true, _going_detail)
		return
	if _auto:
		return
	var k := _k()
	var full := Rect2(Vector2.ZERO, _view.size)
	if not _boot:
		_view.draw_rect(full, Color(0.0, 0.01, 0.02, 0.62))
	if _options:
		return
	# The name.
	var lw := minf(full.size.x * 0.62, 900.0 * k)
	var lh := lw * float(_logo.get_height()) / float(_logo.get_width())
	_view.draw_texture_rect(_logo, Rect2(Vector2((full.size.x - lw) * 0.5, full.size.y * 0.42 - lh - 26.0 * k), Vector2(lw, lh)), false)
	var buttons := _buttons()
	for i in buttons.size():
		var r := _button_rect(i, buttons.size())
		var live := bool(buttons[i][2])
		var hot := live and i == _hover
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.9) if hot else PANEL
		sb.set_corner_radius_all(int(14.0 * k))
		sb.set_border_width_all(maxi(1, int(2.0 * k)))
		sb.border_color = ACCENT if live else EDGE
		sb.anti_aliasing = true
		_view.draw_style_box(sb, r)
		var ink := Color(0.03, 0.04, 0.05) if hot else (INK if live else Color(INK.r, INK.g, INK.b, 0.35))
		_label(Vector2(r.get_center().x, r.position.y + 42.0 * k), String(buttons[i][0]), 28.0, ink)
	var foot := Vector2(full.size.x * 0.5, full.size.y - 34.0 * k)
	if _note_left > 0.0:
		_label(foot, _note, 24.0, Color(1.0, 0.86, 0.4, minf(_note_left, 1.0)))
	elif _ready_to_play:
		_label(foot, "%s" % String(ProjectSettings.get_setting("application/config/version", "")), 18.0, Color(INK.r, INK.g, INK.b, 0.45))


# ------------------------------------------------------------------ saving and loading

func save_game() -> bool:
	var root := get_parent()
	var explorer := root.get_node_or_null(^"Explorer") as Node3D
	if explorer == null:
		return false
	var truck := root.get_node_or_null(^"UniTruck")
	# (Saved from the driver's seat, you are saved standing beside the truck.)
	var data := {
		"version": SAVE_VERSION,
		"player": {"at": explorer.global_position, "yaw": explorer.rotation.y, "pitch": float(explorer.get("_pitch")),
			"flying": bool(explorer.get("flying"))},
	}
	var vitals := root.get_node_or_null(^"Vitals")
	if vitals != null:
		data["vitals"] = {"health": vitals.get("health"), "hunger": vitals.get("hunger"), "stamina": vitals.get("stamina"),
			"oxygen": vitals.get("oxygen"), "hydration": vitals.get("hydration"), "god": Vitals.debug}
	var bag := root.get_node_or_null(^"Inventory")
	if bag != null:
		data["bag"] = {"slots": (bag.get("slots") as Array).duplicate(true), "selected": bag.get("selected")}
	var cargo := root.get_node_or_null(^"CargoBox")
	if cargo != null:
		data["cargo_box"] = cargo.call(&"saved")
	var enviro := root.get_node_or_null(^"Enviro")
	if enviro != null:
		data["sky"] = {"hour": enviro.get("hour"), "weather": enviro.get("weather")}
	var building := root.get_node_or_null(^"Building")
	if building != null and building.has_method(&"saved"):
		data["built"] = building.call(&"saved")
	var power := root.get_node_or_null(^"Power")
	if power != null:
		data["power"] = power.call(&"saved")
	var conveyor := root.get_node_or_null(^"Conveyor")
	if conveyor != null:
		data["conveyor"] = conveyor.call(&"saved")
	var drops := root.get_node_or_null(^"Drops")
	if drops != null:
		data["drops"] = drops.call(&"saved")
	var crystals := root.get_node_or_null(^"Gazebotanium")
	if crystals != null:
		data["gazebotanium"] = crystals.call(&"saved")
	var round := root.get_node_or_null(^"Watchers")
	if round != null and round.has_method(&"saved"):
		data["watchers"] = round.call(&"saved")
	var after := root.get_node_or_null(^"Afterlife")
	if after != null and after.has_method(&"saved"):
		data["afterlife"] = after.call(&"saved")
	var flora := root.get_node_or_null(^"Flora")
	if flora != null:
		data["taken"] = (flora.get("taken") as Array).duplicate(true)
	if truck != null and truck.get("body") != null:
		data["truck"] = (truck.get("body") as Node3D).global_transform
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(data)
	f.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE):
		return false
	var f := FileAccess.open(SAVE, FileAccess.READ)
	if f == null:
		return false
	var got: Variant = f.get_var()
	f.close()
	if not (got is Dictionary) or int((got as Dictionary).get("version", 0)) != SAVE_VERSION:
		return false
	var data: Dictionary = got
	var root := get_parent()
	var explorer := root.get_node_or_null(^"Explorer") as CharacterBody3D
	if explorer == null:
		return false
	var truck := root.get_node_or_null(^"UniTruck")
	if truck != null and UniTruck.driving:
		truck.call(&"get_out")
	# The world first, then you into it.
	var flora := root.get_node_or_null(^"Flora")
	if flora != null and data.has("taken"):
		flora.call(&"take_again", data["taken"])
	var building := root.get_node_or_null(^"Building")
	if building != null and data.has("built"):
		building.call(&"restore", data["built"])
	var power := root.get_node_or_null(^"Power")
	if power != null:
		power.call(&"restore", data.get("power", {}))
	var conveyor := root.get_node_or_null(^"Conveyor")
	if conveyor != null:
		conveyor.call(&"restore", data.get("conveyor", {}))
	var drops := root.get_node_or_null(^"Drops")
	if drops != null:
		drops.call(&"restore", data.get("drops", []))
	var crystals := root.get_node_or_null(^"Gazebotanium")
	if crystals != null:
		crystals.call(&"restore", data.get("gazebotanium", {}))
	var round := root.get_node_or_null(^"Watchers")
	if round != null and round.has_method(&"restore"):
		round.call(&"restore", data.get("watchers", {}))
	var after := root.get_node_or_null(^"Afterlife")
	if after != null and after.has_method(&"restore"):
		after.call(&"restore", data.get("afterlife", {}))
	if truck != null and data.has("truck") and truck.get("body") != null:
		var body := truck.get("body") as RigidBody3D
		body.global_transform = data["truck"]
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
	var enviro := root.get_node_or_null(^"Enviro")
	if enviro != null and data.has("sky"):
		enviro.set("hour", float(data["sky"]["hour"]))
		enviro.call(&"set_weather", String(data["sky"]["weather"]), 0.0)
	var bag := root.get_node_or_null(^"Inventory")
	if bag != null and data.has("bag"):
		var slots: Array = (data["bag"]["slots"] as Array).duplicate(true)
		# (A save may hold something there no longer is: that slot comes back empty.)
		for i in slots.size():
			if slots[i] != null and not Inventory.ITEMS.has(String(slots[i][0])):
				slots[i] = null
		bag.set("slots", slots)
		bag.set("selected", int(data["bag"]["selected"]))
	# (After the bag: a save from before the box kept anything is judged by it.)
	var cargo := root.get_node_or_null(^"CargoBox")
	if cargo != null:
		cargo.call(&"restore", data.get("cargo_box", {}))
	var vitals := root.get_node_or_null(^"Vitals")
	if vitals != null and data.has("vitals"):
		for key in ["health", "hunger", "stamina", "oxygen", "hydration"]:
			vitals.set(key, float(data["vitals"].get(key, 100.0)))
		Vitals.debug = bool(data["vitals"].get("god", false))
	var player: Dictionary = data["player"]
	explorer.global_position = player["at"]
	explorer.velocity = Vector3.ZERO
	explorer.rotation = Vector3(0.0, float(player["yaw"]), 0.0)
	explorer.set("_pitch", float(player["pitch"]))
	var cam := explorer.get("_cam") as Camera3D
	if cam != null:
		cam.rotation.x = float(player["pitch"])
	explorer.set("flying", bool(player.get("flying", false)))
	return true
