class_name Console
extends CanvasLayer

# THE CONSOLE (the user: "give me an in game console that i can use to spawn
# stuff change time etc"). The key left of 1 (` or ~) opens and shuts it; so
# does F10. A line is typed and ENTER runs it; UP and DOWN go through what was
# typed before; TAB finishes a word; ESC shuts it. `help` lists everything.
#
# While it is open the keys are its own (nothing else in the game hears them)
# and the player stands still. Every command is `run(line)`, which gives back
# what it has to say: so anything else may call it, and a test does.
#
# ON A PHONE (the user: "add a way to open the console on mobile, with a
# command palette"): the touch controls' CON button opens and shuts it
# (`wv_console`), and under its lines is THE PALETTE: every command as a
# button, and, a command tapped, the things it can be given as buttons (the
# hours, the weathers, every item ...), until the line is whole, and then it
# is run. Nothing need be typed. It is there with a mouse too.
#
# TO ADD A COMMAND: a line in COMMANDS (its name, how it is used, what it
# does) and a branch in `_do`.

const COMMANDS := [
	["help", "help", "this list"],
	["give", "give <item> [count]", "put things in the bag"],
	["items", "items [part of a name]", "the things there are to give"],
	["time", "time <hour 0-24 | dawn | noon | dusk | night | midnight>", "set the clock"],
	["clock", "clock <on | off>", "let time pass, or hold it"],
	["daylength", "daylength <minutes>", "real minutes to a whole day"],
	["timescale", "timescale <x>", "how fast everything goes (1 is usual)"],
	["weather", "weather <name>", "clear, cloudy, overcast, foggy, rain, storm, snow, golden_fog"],
	["tp", "tp <x> <z> | ring | home | heap | watcher", "go somewhere"],
	["pos", "pos", "where you are"],
	["fly", "fly", "fly, or stop"],
	["god", "god", "nothing harms you and nothing is used up (the F3 mode)"],
	["heal", "heal", "health, food, water, breath and rest all full, the mind clear"],
	["kill", "kill", "die, and come back in the ring"],
	["set", "set <health | hunger | hydration | stamina | oxygen | fatigue | psychosis> <0-100>", "set a meter"],
	["spawn", "spawn <decoy | screen | bedroll | heap | phantom | cabin>", "put one where you stand"],
	["watcher", "watcher <here | where | begin | scare>", "bring its round to you, ask where it is, start its night again, drive it off"],
	["bass", "bass <hunt | away>", "in the water: set the angler bass on yourself, or send it off"],
	["heat", "heat <amount> | heat clear", "mark the ground where you stand, or wipe all heat"],
	["grudge", "grudge <amount>", "set its grudge"],
	["concern", "concern <amount>", "set its concern for the nearest site"],
	["status", "status", "the Watcher's side of things, and yours"],
	["clear", "clear", "wipe this screen"],
]

## THE PALETTE: for each command that takes something, what can be tapped for
## each word after it, in turn ("@items": every item there is). A command not
## here is run as soon as it is tapped.
const PALETTE := {
	"give": [["@items"], ["1", "10", "64"]],
	"spawn": [["decoy", "screen", "bedroll", "heap", "phantom", "cabin"]],
	"time": [["dawn", "noon", "dusk", "night", "midnight"]],
	"weather": [["clear", "cloudy", "overcast", "foggy", "rain", "storm", "snow", "golden_fog"]],
	"tp": [["ring", "home", "heap", "watcher"]],
	"watcher": [["here", "where", "begin", "scare"]],
	"bass": [["hunt", "away"]],
	"heat": [["3", "10", "30", "clear"]],
	"concern": [["0", "2", "4", "6"]],
	"grudge": [["0", "1", "3", "6"]],
	"set": [["health", "hunger", "hydration", "stamina", "oxygen", "fatigue", "psychosis"], ["0", "25", "50", "75", "100"]],
	"clock": [["on", "off"]],
	"timescale": [["0.5", "1", "2", "5", "10"]],
	"daylength": [["5", "15", "36", "60"]],
}
## The commands, in the order the palette shows them.
const ORDER := ["give", "spawn", "time", "weather", "tp", "watcher", "bass", "heat", "concern", "grudge", "set", "heal", "god", "fly", "kill", "status", "pos", "clock", "timescale", "daylength", "help", "clear"]

static var open := false

## The words tapped so far of a line being made in the palette; and its page.
var picked: PackedStringArray = []
var page := 0
var _was_captured := false

var lines: PackedStringArray = []
var typed := ""
var history: PackedStringArray = []
var _at := -1
var _view: Control
var _font: Font
var _was_asleep := false


func _ready() -> void:
	layer = 60
	open = false
	_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	_view.visible = false
	add_child(_view)
	if not InputMap.has_action(&"wv_console"):
		InputMap.add_action(&"wv_console")
	say("CONSOLE.  help  lists the commands.  ~  shuts it.")


func _exit_tree() -> void:
	open = false


func say(what: String) -> void:
	for l in what.split("\n"):
		lines.append(l)
	while lines.size() > 200:
		lines.remove_at(0)
	if _view != null:
		_view.queue_redraw()


func set_open(to: bool) -> void:
	if to == open:
		return
	open = to
	_view.visible = to
	# (THE PLAYER STANDS STILL while it is typed in: the body's own stillness,
	# which is not the sleep the Watcher asks after.)
	var explorer := get_node_or_null(^"../Explorer")
	if explorer != null and explorer.get("asleep") != null:
		if to:
			_was_asleep = explorer.get("asleep") == true
			explorer.set("asleep", true)
		else:
			explorer.set("asleep", _was_asleep)
	# (The pointer is free while it is open, for the palette.)
	if to:
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		picked = []
		page = 0
	elif _was_captured and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_view.queue_redraw()


# ------------------------------------------------------------ THE PALETTE

## What can be tapped now: the commands, or what the one being made takes next.
func choices() -> PackedStringArray:
	if picked.is_empty():
		return PackedStringArray(ORDER)
	var takes: Array = PALETTE[picked[0]][picked.size() - 1]
	if takes == ["@items"]:
		var ids := PackedStringArray(Inventory.ITEMS.keys())
		ids.sort()
		return ids
	return PackedStringArray(takes)


## A word tapped: the line is the longer by it, and run when it is whole.
func pick(word: String) -> void:
	picked.append(word)
	page = 0
	if PALETTE.has(picked[0]) and picked.size() - 1 < (PALETTE[picked[0]] as Array).size():
		_view.queue_redraw()
		return
	var line := " ".join(picked)
	picked = []
	say("> " + line)
	var answer := run(line)
	if answer != "":
		say(answer)


## How tall its lines' panel is, for a screen of `size`.
func _panel(size: Vector2) -> float:
	var k := clampf(size.y / 720.0, 0.8, 2.0)
	return minf(size.y * 0.42, 15.0 * k * 1.3 * 20.0)


## THE BUTTONS, as they lie now: each [where, its words, what it does: a word
## to pick, or "<" back, ">" the next page, "x" shut]. The choices in rows
## under the panel, as many rows as there is room for; the last row is back,
## more and shut.
func chips() -> Array:
	var size := _view.size
	var k := clampf(size.y / 720.0, 0.8, 2.0)
	var px := int(16.0 * k)
	var high := 40.0 * k
	var gap := 8.0 * k
	# (Clear of the touch controls' column down the left, and of the hotbar.)
	var left := (150.0 if DisplayServer.is_touchscreen_available() else 14.0) * k
	var right := size.x - 14.0 * k
	var top := _panel(size) + 12.0 * k
	var rows := maxi(int((size.y - 120.0 * k - top) / (high + gap)) - 1, 1)
	var out := []
	var row := 0
	var x := left
	var first_row := -1
	var pages := 1
	for word in choices():
		var wide := maxf(_font.get_string_size(word.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x + 26.0 * k, 64.0 * k)
		if x + wide > right and x > left:
			row += 1
			x = left
		pages = row / rows + 1
		if row / rows == page:
			if first_row < 0:
				first_row = row
			out.append([Rect2(x, top + float(row - first_row) * (high + gap), wide, high), word.to_upper(), word])
		x += wide + gap
	page = mini(page, pages - 1)
	var y := top + float(rows) * (high + gap)
	x = left
	var ends := []
	if not picked.is_empty():
		ends.append(["BACK", "<"])
	if pages > 1:
		ends.append(["MORE  %d/%d" % [page + 1, pages], ">"])
	ends.append(["SHUT", "x"])
	for e: Array in ends:
		var wide := _font.get_string_size(e[0], HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x + 30.0 * k
		out.append([Rect2(x, y, wide, high), e[0], e[1]])
		x += wide + gap
	return out


## A touch or a click at `at`: true if it was on a button (and that is done).
func press(at: Vector2) -> bool:
	for chip: Array in chips():
		if (chip[0] as Rect2).has_point(at):
			match String(chip[2]):
				"<":
					picked.remove_at(picked.size() - 1)
					page = 0
				">":
					page += 1
					if chips().filter(func(c: Array) -> bool: return not (String(c[2]) in ["<", ">", "x"])).is_empty():
						page = 0
				"x":
					set_open(false)
				_:
					pick(String(chip[2]))
			_view.queue_redraw()
			return true
	return false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"wv_console"):
		set_open(not open)
		get_viewport().set_input_as_handled()
		return
	# (The palette: a touch, or a click that is not a touch's shadow.)
	if open:
		var touch := event as InputEventScreenTouch
		var click := event as InputEventMouseButton
		if (touch != null and touch.pressed and press(touch.position)) \
				or (click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and click.device != InputEvent.DEVICE_ID_EMULATION and press(click.position)):
			get_viewport().set_input_as_handled()
			return
	var key := event as InputEventKey
	if key == null:
		return
	# (THE ~ KEY, wherever a keyboard has it; F10 is the graphics menu's.)
	var toggles := key.physical_keycode == KEY_QUOTELEFT or key.keycode == KEY_QUOTELEFT or key.keycode == KEY_ASCIITILDE
	if not open:
		if toggles and key.pressed and not key.echo:
			set_open(true)
			get_viewport().set_input_as_handled()
		return
	# (Open: every key is its own.)
	get_viewport().set_input_as_handled()
	if not key.pressed:
		return
	if toggles or key.keycode == KEY_ESCAPE:
		if not key.echo:
			set_open(false)
		return
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			var line := typed.strip_edges()
			typed = ""
			_at = -1
			if line != "":
				if history.is_empty() or history[history.size() - 1] != line:
					history.append(line)
				say("> " + line)
				var answer := run(line)
				if answer != "":
					say(answer)
		KEY_BACKSPACE:
			typed = typed.left(-1) if not key.ctrl_pressed else ""
		KEY_UP:
			if not history.is_empty():
				_at = history.size() - 1 if _at < 0 else maxi(_at - 1, 0)
				typed = history[_at]
		KEY_DOWN:
			if _at >= 0:
				_at += 1
				if _at >= history.size():
					_at = -1
					typed = ""
				else:
					typed = history[_at]
		KEY_TAB:
			typed = finish(typed)
		_:
			if key.unicode >= 32 and key.unicode != 96 and key.unicode != 126:
				typed += char(key.unicode)
	_view.queue_redraw()


## What TAB makes of `text`: its last word finished, if only one thing begins so.
func finish(text: String) -> String:
	var words := text.split(" ")
	var last := words[words.size() - 1].to_lower()
	if last == "":
		return text
	var of: Array = []
	if words.size() == 1:
		for c: Array in COMMANDS:
			of.append(c[0])
	elif words[0] == "give":
		of = Inventory.ITEMS.keys()
	elif words[0] == "weather":
		of = Enviro.WEATHERS.keys()
	elif words[0] == "spawn":
		of = ["decoy", "screen", "bedroll", "heap", "phantom", "cabin"]
	elif words[0] == "set":
		of = ["health", "hunger", "hydration", "stamina", "oxygen", "fatigue", "psychosis"]
	var fits := of.filter(func(w: Variant) -> bool: return String(w).begins_with(last))
	if fits.size() == 1:
		words[words.size() - 1] = String(fits[0])
		return " ".join(words) + " "
	if fits.size() > 1:
		say("  " + "  ".join(PackedStringArray(fits.slice(0, 24))))
	return text


func _n(path: String) -> Node:
	return get_node_or_null("../" + path) if is_inside_tree() else null


## RUN A LINE. What it has to say.
func run(line: String) -> String:
	var words := line.strip_edges().split(" ", false)
	if words.is_empty():
		return ""
	var args := words.slice(1)
	return _do(words[0].to_lower(), args)


func _usage(cmd: String) -> String:
	for c: Array in COMMANDS:
		if c[0] == cmd:
			return "use: " + String(c[1])
	return ""


func _do(cmd: String, a: PackedStringArray) -> String:
	var explorer := _n("Explorer") as Node3D
	var vitals := _n("Vitals")
	var enviro := _n("Enviro")
	var bag := _n("Inventory")
	var world := _n("GaiaSphere")
	var line := Watchers.the()
	var here := explorer.global_position if explorer != null else Vector3.ZERO
	match cmd:
		"help":
			var out := PackedStringArray()
			for c: Array in COMMANDS:
				out.append("  %s   ·   %s" % [c[1], c[2]])
			return "\n".join(out)
		"clear":
			lines.clear()
			return ""
		"items":
			var names := PackedStringArray()
			for id: String in Inventory.ITEMS:
				if a.is_empty() or id.contains(a[0].to_lower()):
					names.append(id)
			names.sort()
			return "  " + "  ".join(names) if not names.is_empty() else "nothing called that"
		"give":
			if a.is_empty() or bag == null:
				return _usage(cmd)
			var id := a[0].to_lower()
			if not Inventory.ITEMS.has(id):
				return "no item called '%s' (items lists them)" % id
			var count := maxi(int(a[1]), 1) if a.size() > 1 else 1
			var left := int(bag.call(&"add", id, count))
			return "%d %s in the bag" % [count - left, id] + (" (no room for %d)" % left if left > 0 else "")
		"time":
			if a.is_empty() or enviro == null:
				return _usage(cmd) + ("   (it is %.2f)" % float(enviro.get("hour")) if enviro != null else "")
			var named := {"dawn": 6.5, "morning": 9.0, "noon": 12.0, "day": 12.0, "dusk": 18.5, "night": 22.0, "midnight": 0.0}
			var hour := float(named[a[0].to_lower()]) if named.has(a[0].to_lower()) else (float(a[0]) if a[0].is_valid_float() else -1.0)
			if hour < 0.0 or hour > 24.0:
				return _usage(cmd)
			enviro.set("hour", fposmod(hour, 24.0))
			return "it is %.2f" % fposmod(hour, 24.0)
		"clock":
			if a.is_empty() or enviro == null or not (a[0] in ["on", "off"]):
				return _usage(cmd)
			enviro.set("advance", a[0] == "on")
			return "time passes" if a[0] == "on" else "time is held"
		"daylength":
			if a.is_empty() or enviro == null or not a[0].is_valid_float() or float(a[0]) <= 0.0:
				return _usage(cmd)
			enviro.set("day_minutes", float(a[0]))
			return "a day is %.1f minutes" % float(a[0])
		"timescale":
			if a.is_empty() or not a[0].is_valid_float():
				return _usage(cmd) + "   (it is %.2f)" % Engine.time_scale
			Engine.time_scale = clampf(float(a[0]), 0.05, 50.0)
			return "everything goes at %.2f" % Engine.time_scale
		"weather":
			if a.is_empty() or enviro == null or not Enviro.WEATHERS.has(a[0].to_lower()):
				return _usage(cmd)
			enviro.call(&"set_weather", a[0].to_lower(), 4.0)
			return "the weather turns to %s" % a[0].to_lower()
		"pos":
			if explorer == null:
				return "nobody"
			var f := line.field_of(here) if line != null else Vector2(here.x, here.z)
			return "x %.0f  z %.0f  (height %.1f)%s" % [f.x, f.y, here.y, "   in the ring" if Afterlife.sanctuary(here) else ""]
		"tp":
			if a.is_empty() or explorer == null:
				return _usage(cmd)
			var to: Variant = null
			var off: Vector3 = world.call(&"origin_offset") if world != null and world.has_method(&"origin_offset") else Vector3.ZERO
			match a[0].to_lower():
				"ring":
					var after := _n("Afterlife")
					var mid: Variant = after.call(&"ring") if after != null else null
					to = (mid as Vector3) + Vector3(5, 0, 0) if mid is Vector3 else null
				"home":
					explorer.call(&"arrive")
					return "home"
				"heap":
					var after := _n("Afterlife")
					if after != null and not (after.get("remains") as Array).is_empty():
						to = ((after.get("remains") as Array)[0]["node"] as Node3D).global_position + Vector3(1.5, 0, 0)
				"watcher":
					if line != null and not line.watchers.is_empty():
						to = line.watchers[0].post + Vector3(30, 0, 0)
				_:
					if a.size() >= 2 and a[0].is_valid_float() and a[1].is_valid_float():
						to = Vector3(float(a[0]) - off.x, 0.0, float(a[1]) - off.z)
			if not (to is Vector3):
				return "nowhere to go by that"
			var at: Vector3 = to
			if world != null and world.has_method(&"height_at"):
				var y := float(world.call(&"height_at", at, -1e9))
				if y < -1e8:
					return "that is off the island"
				at.y = y
			explorer.global_position = at + Vector3.UP * 0.5
			if explorer.get("velocity") != null:
				explorer.set("velocity", Vector3.ZERO)
			return "there"
		"fly":
			if explorer == null or explorer.get("flying") == null:
				return "no"
			explorer.set("flying", explorer.get("flying") != true)
			return "flying" if explorer.get("flying") == true else "on foot"
		"god":
			Vitals.debug = not Vitals.debug
			return "nothing harms you" if Vitals.debug else "mortal again"
		"heal":
			if vitals == null:
				return "no"
			for meter in ["health", "hunger", "hydration", "stamina", "oxygen"]:
				vitals.set(meter, 100.0)
			vitals.set("fatigue", 0.0)
			vitals.set("psychosis", 0.0)
			return "whole"
		"kill":
			if vitals == null:
				return "no"
			var was := Vitals.debug
			Vitals.debug = false
			set_open(false)
			vitals.call(&"die", "YOU DIED")
			Vitals.debug = was
			return "dead"
		"set":
			var meters := ["health", "hunger", "hydration", "stamina", "oxygen", "fatigue", "psychosis"]
			if a.size() < 2 or vitals == null or not (a[0].to_lower() in meters) or not a[1].is_valid_float():
				return _usage(cmd)
			vitals.set(a[0].to_lower(), clampf(float(a[1]), 0.0, 100.0))
			return "%s is %.0f" % [a[0].to_lower(), clampf(float(a[1]), 0.0, 100.0)]
		"spawn":
			if a.is_empty() or explorer == null:
				return _usage(cmd)
			var ahead := here - explorer.global_basis.z * 2.5
			if world != null and world.has_method(&"height_at"):
				ahead.y = float(world.call(&"height_at", ahead, here.y))
			match a[0].to_lower():
				"decoy", "screen":
					var stealth := _n("Stealth")
					if stealth == null:
						return "no"
					stealth.call(&"set_down", a[0].to_lower(), ahead)
				"bedroll":
					var sleep := _n("Sleep")
					if sleep == null:
						return "no"
					sleep.call(&"set_down", ahead)
				"heap":
					var after := _n("Afterlife")
					if after == null:
						return "no"
					var slots := [["log", 20], ["stone", 20]]
					slots.resize(9)
					after.call(&"lay", ahead, slots)
				"phantom":
					var delusions := _n("Delusions")
					if delusions == null or delusions.call(&"phantom") == null:
						return "none came (there is one already, or no ground for it)"
				"cabin":
					var building := _n("Building")
					if building == null:
						return "no"
					var laid := 0
					for k in 9:
						var at := ahead + Vector3(float(k % 3) * 4.2, 0.0, float(k / 3) * 4.2)
						if world != null and world.has_method(&"height_at"):
							at.y = float(world.call(&"height_at", at, here.y))
						var plan: Dictionary = building.call(&"aim", "foundation", at + Vector3(0, 3.0, 0), Vector3(0.05, -1.0, 0.05).normalized(), 0)
						if not plan.is_empty() and bool(plan["free"]):
							building.call(&"build", plan)
							Watchers.raise((plan["at"] as Transform3D).origin)
							Watchers.disturb(Watchers.BUILT, (plan["at"] as Transform3D).origin)
							laid += 1
					return "%d foundations laid: a site, to the Watcher" % laid if laid > 0 else "no room for it here"
				_:
					return _usage(cmd)
			return "a %s, in front of you" % a[0].to_lower()
		"watcher":
			if a.is_empty() or line == null:
				return _usage(cmd)
			match a[0].to_lower():
				"here":
					var f := line.field_of(here) - (line.get("_middle") as Vector2)
					var bands := int(line.get("_bands"))
					line.band = clampi(int(floor((f.x + line.spacing * float(bands) * 0.5) / line.spacing)), 0, bands - 1)
					line.front = f.y - line.heading * 80.0
					var night := vitals != null and vitals.has_method(&"is_night") and bool(vitals.call(&"is_night"))
					return "its round is 80 m off, coming this way" + ("" if night else "   (it is only out at night:  time night)")
				"where":
					var b := line.bearing(here)
					return ("%.0f m off, %d lanes over" % [float(b["metres"]), int(b["lanes"])]) if bool(b["out"]) else "it is not out"
				"begin":
					line.begin()
					return "its round begins again: lane %d" % line.band
				"scare":
					for w in line.watchers:
						w.scare()
					return "driven off"
			return _usage(cmd)
		"bass":
			var bass := get_node_or_null(^"../AnglerBass") as AnglerBass
			if a.is_empty() or bass == null:
				return _usage(cmd)
			match a[0].to_lower():
				"hunt":
					bass.hunt()
					return "it has noticed you" if explorer != null and float(explorer.get("deep")) > bass.depth else "it will come when you are out of your depth"
				"away":
					bass.call_off()
					return "it goes"
			return _usage(cmd)
		"heat":
			if a.is_empty() or line == null:
				return _usage(cmd)
			if a[0].to_lower() == "clear":
				line.heat.clear()
				return "all heat gone"
			if not a[0].is_valid_float():
				return _usage(cmd)
			Watchers.disturb(float(a[0]), here)
			return "%.1f heat here (%.1f near)" % [float(a[0]), line.heat_near(line.field_of(here), 110.0)]
		"grudge":
			if a.is_empty() or line == null or not a[0].is_valid_float():
				return _usage(cmd)
			line.grudge = maxf(float(a[0]), 0.0)
			return "its grudge is %.1f" % line.grudge
		"concern":
			if a.is_empty() or line == null or not a[0].is_valid_float():
				return _usage(cmd)
			var nearest := {}
			for site: Dictionary in line.sites():
				if nearest.is_empty() or (site["at"] as Vector2).distance_to(line.field_of(here)) < (nearest["at"] as Vector2).distance_to(line.field_of(here)):
					nearest = site
			if nearest.is_empty():
				return "there is no site (spawn cabin makes one)"
			line.concern[nearest["sq"]] = maxf(float(a[0]), 0.0)
			return "its concern for the site %.0f m off is %.1f of %.0f" % [(nearest["at"] as Vector2).distance_to(line.field_of(here)), float(a[0]), line.concern_full]
		"status":
			var out := PackedStringArray()
			if enviro != null:
				out.append("hour %.2f, %s%s" % [float(enviro.get("hour")), String(enviro.get("weather")), "" if enviro.get("advance") == true else ", held"])
			if vitals != null:
				out.append("health %.0f  hunger %.0f  water %.0f  fatigue %.0f  psychosis %.0f%s" % [float(vitals.get("health")), float(vitals.get("hunger")), float(vitals.get("hydration")), float(vitals.get("fatigue")), float(vitals.get("psychosis")), "  GOD" if Vitals.debug else ""])
			if line != null:
				var hot := 0.0
				for sq: Vector2i in line.heat:
					hot += float(line.heat[sq])
				out.append("watcher: lane %d of %d, grudge %.1f, %.1f heat on %d squares, %d lures" % [line.band + 1, int(line.get("_bands")), line.grudge, hot, line.heat.size(), line.lures.size()])
				for site: Dictionary in line.sites():
					out.append("  site: %d pieces, %.0f m off, concern %.1f%s" % [int(site["pieces"]), (site["at"] as Vector2).distance_to(line.field_of(here)), line.concern_of(site["sq"]), "  (it is at it now)" if line.poking == site["sq"] else ""])
			var after := _n("Afterlife")
			if after != null:
				out.append("deaths %d, heaps %d" % [int(after.get("deaths")), (after.get("remains") as Array).size()])
			return "\n".join(out)
	return "no command called '%s' (help lists them)" % cmd


func _draw_view() -> void:
	var size := _view.size
	var k := clampf(size.y / 720.0, 0.8, 2.0)
	var px := int(15.0 * k)
	var row := float(px) * 1.3
	var tall := _panel(size)
	_view.draw_rect(Rect2(0, 0, size.x, tall), Color(0.03, 0.04, 0.05, 0.88))
	_view.draw_rect(Rect2(0, tall, size.x, 2.0), Color(0.56, 0.86, 1.0, 0.7))
	var y := tall - row * 0.6
	_view.draw_string(_font, Vector2(12.0 * k, y), "> " + (typed if picked.is_empty() else " ".join(picked) + " ") + "_", HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, Color(0.56, 0.86, 1.0))
	var i := lines.size() - 1
	y -= row
	while i >= 0 and y > row * 0.5:
		_view.draw_string(_font, Vector2(12.0 * k, y), lines[i], HORIZONTAL_ALIGNMENT_LEFT, size.x - 24.0 * k, px, Color(0.9, 0.92, 0.94, 0.92))
		y -= row
		i -= 1
	# The palette.
	var chip_px := int(16.0 * k)
	for chip: Array in chips():
		var r: Rect2 = chip[0]
		var ends := String(chip[2]) in ["<", ">", "x"]
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.03, 0.04, 0.05, 0.86)
		box.border_color = Color(1, 1, 1, 0.3) if ends else Color(0.56, 0.86, 1.0, 0.75)
		box.set_border_width_all(maxi(1, int(1.5 * k)))
		box.set_corner_radius_all(int(r.size.y * 0.5))
		_view.draw_style_box(box, r)
		var words := String(chip[1])
		var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, chip_px).x
		_view.draw_string(_font, Vector2(r.position.x + (r.size.x - wide) * 0.5, r.position.y + r.size.y * 0.5 + float(chip_px) * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, chip_px, Color(0.9, 0.92, 0.94, 0.8) if ends else Color(0.93, 0.95, 0.97))
