class_name CrtMenu
extends CanvasLayer

# THE CRT (its panel, once F8's, is no longer opened by anything). The whole picture drawn as a tube television
# shows it (shaders/SHADER_crt.gdshader): bowed glass, scanlines, the colour
# bleeding sideways, a ghost, snow, a hum bar, bloom. It is drawn over the world
# and UNDER everything else (the HUD and the menus are not behind the glass), on
# a layer of its own below every other (the title's photograph is drawn on one
# lower still, so the title's name and buttons are in front too). Off unless
# switched on here, or the player is walking off the island's edge.
#
# Every row but the first is one strength of the pass, a slider; the buttons
# along the top are whole looks. What is set is kept (user://crt.cfg).

# property, label, kind ("slide" | "tick"), low, high, step, how it is shown
const PER_COLUMN := 12
const ROWS := [
	["on", "CRT", "tick"],
	["curve", "Curvature", "slide", 0.0, 0.08, 0.001, "n3"],
	["scan", "Scanlines", "slide", 0.0, 0.6, 0.01, "%"],
	["scan_size", "Scanline size", "slide", 2.0, 10.0, 1.0, "px"],
	["mask", "RGB sub-pixels", "slide", 0.0, 0.4, 0.01, "%"],
	["mask_size", "Sub-pixel size", "slide", 1.0, 4.0, 1.0, "px"],
	["vignette", "Vignette", "slide", 0.0, 0.6, 0.01, "%"],
	["gain", "Brightness", "slide", 0.8, 1.6, 0.01, "x"],
	["bleed", "Chroma bleed", "slide", 0.0, 1.0, 0.01, "%"],
	["bleed_width", "Bleed width", "slide", 0.25, 4.0, 0.05, "x"],
	["crawl", "Dot crawl", "slide", 0.0, 0.4, 0.01, "%"],
	["crawl_speed", "Dot crawl speed", "slide", 0.0, 30.0, 0.5, "n1"],
	["ghost", "Ghosting", "slide", 0.0, 0.2, 0.005, "n3"],
	["ghost_offset", "Ghost distance", "slide", 2.0, 30.0, 0.5, "px"],
	["noise", "Noise", "slide", 0.0, 0.15, 0.0025, "n3"],
	["hum", "Hum bar", "slide", 0.0, 0.1, 0.0025, "n3"],
	["hum_speed", "Hum bar speed", "slide", 0.0, 6.0, 0.1, "n1"],
	["jitter", "Line jitter", "slide", 0.0, 3.0, 0.05, "n2"],
	["phosphor", "Phosphor bleed", "slide", 0.0, 1.0, 0.01, "%"],
	["glow_threshold", "Glow threshold", "slide", 0.0, 1.0, 0.01, "%"],
	["aberration", "Chromatic aberration", "slide", 0.0, 1.0, 0.01, "%"],
	["bloom", "Bloom", "slide", 0.0, 1.0, 0.01, "%"],
	["saturation", "Saturation", "slide", 0.0, 2.0, 0.01, "%"],
]
## The look it has to begin with (the one it was tuned to where it came from).
const DEFAULTS := {"curve": 0.048, "scan": 0.2, "scan_size": 3.0, "mask": 0.0, "mask_size": 1.0, "vignette": 0.18,
	"gain": 1.2, "bleed": 0.8, "bleed_width": 1.0, "crawl": 0.1, "crawl_speed": 9.0, "ghost": 0.1, "ghost_offset": 6.0,
	"noise": 0.0705, "hum": 0.02, "hum_speed": 1.3, "jitter": 0.0, "phosphor": 0.0, "glow_threshold": 0.7,
	"aberration": 1.0, "bloom": 0.2, "saturation": 1.0}
## What the other looks are written against, each listing only what it moves.
const BASE := {"curve": 0.022, "scan": 0.2, "scan_size": 3.0, "mask": 0.13, "mask_size": 1.0, "vignette": 0.18,
	"gain": 1.2, "bleed": 0.55, "bleed_width": 1.0, "crawl": 0.1, "crawl_speed": 9.0, "ghost": 0.045, "ghost_offset": 6.0,
	"noise": 0.03, "hum": 0.02, "hum_speed": 1.3, "jitter": 0.6, "phosphor": 0.3, "glow_threshold": 0.55,
	"aberration": 0.45, "bloom": 0.12, "saturation": 1.0}
const BUTTONS := [
	["DEFAULT", null],
	["ORIGINAL", {}],
	["CLEAN RGB", {"bleed": 0.0, "crawl": 0.0, "ghost": 0.0, "noise": 0.0, "hum": 0.0, "jitter": 0.0, "scan": 0.24, "mask": 0.16, "aberration": 0.2}],
	["CHANNEL 3", {"bleed": 0.85, "bleed_width": 1.6, "crawl": 0.22, "ghost": 0.09, "ghost_offset": 9.0, "noise": 0.06, "hum": 0.04, "jitter": 1.2, "saturation": 1.1}],
	["ARCADE", {"curve": 0.035, "scan": 0.38, "scan_size": 4.0, "mask": 0.22, "bloom": 0.3, "phosphor": 0.45, "saturation": 1.15, "bleed": 0.15, "crawl": 0.0, "ghost": 0.0, "noise": 0.01, "hum": 0.0, "jitter": 0.0}],
	["WORN TUBE", {"curve": 0.04, "vignette": 0.35, "bloom": 0.35, "phosphor": 0.5, "aberration": 0.75, "gain": 1.1, "saturation": 0.85, "noise": 0.05, "glow_threshold": 0.45}],
]
const FILE := "user://crt.cfg"

const PANEL := Color(0.075, 0.085, 0.1, 0.93)
const EDGE := Color(1, 1, 1, 0.14)
const ACCENT := Color(1.0, 0.8, 0.45)
const INK := Color(0.93, 0.95, 0.97)

## True while the panel is up: the sword stands down.
static var menu_open := false
## OFF THE CHANNEL, 0..1 (SCRIPT_signal_edge.gd's: the island's edge). The set
## comes on for it if it was switched off, fading in as the signal goes.
static var detune := 0.0
var _detune_shown := -1.0

## On the title screen this panel has to stand over the title's own layer.
@export var over_all := false

## Whether the pass is on, and what every strength is at.
## OFF, but for the island's edge (the user: "lets get rid of the CRT shader
## except for when you're going out of bounds"): the pass still comes on by
## itself as the signal goes (`detune`), and F8's panel can still switch it on
## for good. (Kept under a new name in the file, so a set that was left on
## under the old one is off now too.)
var on := false
var values := {}
var _pass: ColorRect
var _mat: ShaderMaterial
var _dirty := false
var _view: Control
var _font: Font
var _drag := -1
var _was_captured := false
## The pad: which item it is on (the buttons along the top, then the rows),
## which of the buttons, whether a pad was there at the last drawing, and the
## frame the panel opened, whose press is not one in it too.
var _focus := 0
var _focus_button := 0
var _pad_was := false
var _opened_at := -1


func _ready() -> void:
	layer = 230 if over_all else 36
	menu_open = false
	_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		on = bool(cfg.get_value("crt", "switched_on", false))
		for key: String in DEFAULTS:
			values[key] = float(cfg.get_value("crt", key, DEFAULTS[key]))
	if OS.get_cmdline_user_args().has("--crt"):
		on = true
	# The pass: over the world, under every other layer.
	var under := CanvasLayer.new()
	under.layer = -1
	add_child(under)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/SHADER_crt.gdshader")
	_pass = ColorRect.new()
	_pass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pass.material = _mat
	under.add_child(_pass)
	_push()
	# NO PANEL ANY MORE (the user: "kill the f8 pane"): nothing opens it, no key,
	# no button, no entry in the title's options. The action is left with no key
	# on it, so what asks after it finds it and nothing fires it.
	if not InputMap.has_action(&"wv_crt"):
		InputMap.add_action(&"wv_crt")
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	_view.gui_input.connect(_on_gui_input)
	add_child(_view)


## The pass as the values stand.
func _push() -> void:
	for key: String in values:
		_mat.set_shader_parameter(key, float(values[key]))
	_push_detune()


## The channel as it stands: how far off it, and (the set switched off) how
## much of the set is let in for it.
func _push_detune() -> void:
	_detune_shown = detune
	_pass.visible = on or detune > 0.001
	_mat.set_shader_parameter(&"detune", detune)
	_mat.set_shader_parameter(&"strength", 1.0 if on else smoothstep(0.0, 0.4, detune))


func _keep() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("crt", "switched_on", on)
	for key: String in values:
		cfg.set_value("crt", key, values[key])
	cfg.save(FILE)
	_dirty = false


func _exit_tree() -> void:
	menu_open = false


func _process(_delta: float) -> void:
	if detune != _detune_shown and _mat != null:
		_push_detune()
	if menu_open:
		_pad()


func _read(key: String) -> Variant:
	return on if key == "on" else values[key]


func _write(key: String, value: Variant) -> void:
	if key == "on":
		on = bool(value)
	else:
		values[key] = float(value)
	_dirty = true
	_push()
	# (Drawn again whatever wrote it: a tick flipped by a click redrew nothing,
	# so the switch stood as it was while the pass itself went on and off.)
	if _view != null:
		_view.queue_redraw()


func set_open(open: bool) -> void:
	if open or open == menu_open:
		return          # (it is never opened: see _ready)
	if open:
		for other_name in ["GraphicsMenu", "EnvironmentMenu", "OptionsMenu", "Inventory", "MapMenu"]:
			var other := get_node_or_null("../" + other_name)
			if other != null and other.has_method(&"set_open"):
				other.call(&"set_open", false)
	menu_open = open
	_opened_at = Engine.get_process_frames()
	_view.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	if open:
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_drag = -1
		if _dirty:
			_keep()
		if _was_captured and not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_view.queue_redraw()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"wv_crt"):
		set_open(not menu_open)
		get_viewport().set_input_as_handled()
	elif menu_open and event.is_action_pressed(&"ui_cancel") and not (event is InputEventJoypadButton):
		# (The pad's B is the pad's own, below: in the title's OPTIONS it is the title's.)
		set_open(false)
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ layout

func _k() -> float:
	return UiFit.scale(_view.size)


func _panel_rect() -> Rect2:
	var k := _k()
	var size := Vector2(1560.0, 196.0 + 50.0 * float(PER_COLUMN)) * k
	return Rect2((_view.size - size) * 0.5, size)


func _row_rect(i: int) -> Rect2:
	var k := _k()
	var p := _panel_rect()
	var w := (p.size.x - 68.0 * k - 48.0 * k) * 0.5
	return Rect2(p.position + Vector2(34.0 * k + (w + 48.0 * k) * float(i / PER_COLUMN), (150.0 + 50.0 * float(i % PER_COLUMN)) * k),
			Vector2(w, 50.0 * k))


func _control_rect(i: int) -> Rect2:
	var k := _k()
	var r := _row_rect(i)
	if ROWS[i][2] == "tick":
		return Rect2(Vector2(r.end.x - 122.0 * k, r.position.y + 10.0 * k), Vector2(56.0, 30.0) * k)
	return Rect2(Vector2(r.position.x + 290.0 * k, r.position.y + 10.0 * k), Vector2(260.0, 30.0) * k)


func _button_rect(i: int) -> Rect2:
	var k := _k()
	var p := _panel_rect()
	var w := (p.size.x - 68.0 * k - 12.0 * k * float(BUTTONS.size() - 1)) / float(BUTTONS.size())
	return Rect2(p.position + Vector2(34.0 * k + (w + 12.0 * k) * float(i), 80.0 * k), Vector2(w, 46.0 * k))


# ------------------------------------------------------------------ input

func _slide(i: int, x: float) -> void:
	var row: Array = ROWS[i]
	var track := _control_rect(i)
	var t := clampf((x - track.position.x) / track.size.x, 0.0, 1.0)
	_slide_to(i, lerpf(float(row[3]), float(row[4]), t))


## A slider (or a choice) set to a value, snapped to its step: the mouse's drag
## and the pad both.
func _slide_to(i: int, v: float) -> void:
	var row: Array = ROWS[i]
	v = clampf(snappedf(v, float(row[5])), float(row[3]), float(row[4]))
	_write(row[0], v)
	_view.queue_redraw()


func _flip(i: int) -> void:
	_write(ROWS[i][0], not bool(_read(ROWS[i][0])))


func _on_gui_input(event: InputEvent) -> void:
	if not menu_open:
		return
	if event is InputEventMouseMotion:
		if _drag >= 0:
			_slide(_drag, (event as InputEventMouseMotion).position.x)
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mb.pressed:
		_drag = -1
		return
	for i in BUTTONS.size():
		if _button_rect(i).has_point(mb.position):
			_press(i)
			return
	for i in ROWS.size():
		if not _row_rect(i).has_point(mb.position):
			continue
		if ROWS[i][2] == "tick":
			_flip(i)
		elif _control_rect(i).grow(14.0 * _k()).has_point(mb.position):
			_drag = i
			_slide(i, mb.position.x)
		return
	if not _panel_rect().has_point(mb.position):
		set_open(false)


## A whole look: the defaults, or the base with what this one moves.
func _press(i: int) -> void:
	var look: Dictionary = DEFAULTS if BUTTONS[i][1] == null else BASE.merged(BUTTONS[i][1], true)
	for key: String in look:
		_write(key, look[key])


## THE PAD: up and down go through the buttons along the top and then the rows,
## a column at a time; on the buttons left and right pick one and A presses it;
## on a row left and right flip a tick or move a slider a notch, and A flips the tick or moves the slider up a notch.
## LB and RB go to the column beside; B shuts the panel. In the title's OPTIONS
## the title has B, LB and RB itself.
func _pad() -> void:
	if PadNav.present() != _pad_was:
		_pad_was = PadNav.present()
		_view.queue_redraw()
	if Engine.get_process_frames() == _opened_at:
		return
	var titled := TitleMenu.menu_open
	if PadNav.back() and not titled:
		set_open(false)
		return
	var move := PadNav.step()
	if move.y != 0:
		_focus = posmod(_focus + move.y, ROWS.size() + 1)
		_view.queue_redraw()
	var page := 0 if titled else PadNav.page()
	if page != 0 and _focus > 0:
		_focus = 1 + clampi(_focus - 1 + page * PER_COLUMN, 0, ROWS.size() - 1)
		_view.queue_redraw()
	if _focus == 0:
		if move.x != 0:
			_focus_button = clampi(_focus_button + move.x, 0, BUTTONS.size() - 1)
			_view.queue_redraw()
		elif PadNav.accept():
			_press(_focus_button)
			_view.queue_redraw()
		return
	var i := _focus - 1
	if move.x != 0:
		_nudge(i, move.x)
	elif PadNav.accept():
		_nudge(i, 1)


## A row moved one notch: a tick flipped, a slider by
## a twentieth of its run (or by its own step, if that is more).
func _nudge(i: int, way: int) -> void:
	var row: Array = ROWS[i]
	if row[2] == "tick":
		_flip(i)
		_view.queue_redraw()
		return
	var notch := maxf(float(row[5]), snappedf((float(row[4]) - float(row[3])) / 20.0, float(row[5])))
	var v := float(_read(row[0])) + notch * float(way)
	_slide_to(i, v)


func _focus_rect() -> Rect2:
	if _focus == 0:
		return _button_rect(_focus_button)
	var k := _k()
	return _row_rect(_focus - 1).grow_individual(12.0 * k, 0.0, 12.0 * k, 0.0)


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


func _label(at: Vector2, text: String, px: float, color: Color, align := 0) -> void:
	var fs := int(px * _k())
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_view.draw_string(_font, at - Vector2(w * 0.5 * float(align), 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


func _shown(row: Array) -> String:
	var v := float(_read(row[0]))
	match String(row[6]):
		"%":
			return "%d%%" % int(round(v * 100.0))
		"px":
			return "%s px" % String.num(v, 1)
		"x":
			return "%.2fx" % v
		"n1":
			return "%.1f" % v
		"n2":
			return "%.2f" % v
	return "%.3f" % v


func _draw_view() -> void:
	if not menu_open:
		return
	var k := _k()
	var p := _panel_rect()
	_box(p.grow(10.0 * k), Color(0, 0, 0, 0.22), 34.0)
	_box(p, PANEL, 26.0, EDGE, 1.5)
	_label(p.position + Vector2(34.0, 52.0) * k, "CRT", 26.0, Color(INK.r, INK.g, INK.b, 0.92))
	_label(Vector2(p.end.x - 34.0 * k, p.position.y + 50.0 * k), "F8 to close", 19.0, Color(INK.r, INK.g, INK.b, 0.45), 2)
	for i in BUTTONS.size():
		var b := _button_rect(i)
		_box(b, Color(1, 1, 1, 0.07), 12.0, EDGE, 1.5)
		_label(Vector2(b.get_center().x, b.position.y + 31.0 * k), BUTTONS[i][0], 20.0, INK, 1)
	for i in ROWS.size():
		var row: Array = ROWS[i]
		var r := _row_rect(i)
		if i % PER_COLUMN > 0:
			_view.draw_rect(Rect2(r.position, Vector2(r.size.x, maxf(1.0, k))), Color(1, 1, 1, 0.06))
		_label(r.position + Vector2(0.0, 33.0 * k), row[1], 21.0, Color(INK.r, INK.g, INK.b, 0.88))
		var c := _control_rect(i)
		if row[2] == "tick":
			var on := bool(_read(row[0]))
			_box(c, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85) if on else Color(1, 1, 1, 0.1), 15.0, EDGE, 1.5)
			var knob := Vector2(c.end.x - 15.0 * k if on else c.position.x + 15.0 * k, c.get_center().y)
			_view.draw_circle(knob, 11.0 * k, Color(0.04, 0.05, 0.06) if on else Color(INK.r, INK.g, INK.b, 0.8))
			_label(Vector2(r.end.x, r.position.y + 33.0 * k), "ON" if on else "OFF", 20.0, Color(INK.r, INK.g, INK.b, 0.7), 2)
			continue
		var t := clampf(inverse_lerp(float(row[3]), float(row[4]), float(_read(row[0]))), 0.0, 1.0)
		var track := Rect2(Vector2(c.position.x, c.get_center().y - 3.0 * k), Vector2(c.size.x, 6.0 * k))
		_box(track, Color(1, 1, 1, 0.12), 3.0)
		_box(Rect2(track.position, Vector2(track.size.x * t, track.size.y)), ACCENT, 3.0)
		_view.draw_circle(Vector2(track.position.x + track.size.x * t, c.get_center().y), 11.0 * k, INK)
		_label(Vector2(r.end.x, r.position.y + 33.0 * k), _shown(row), 20.0, Color(INK.r, INK.g, INK.b, 0.8), 2)
	# (Where the pad is, only while there is a pad.)
	if PadNav.present():
		_box(_focus_rect(), Color(0, 0, 0, 0), 12.0, ACCENT, 2.0)
