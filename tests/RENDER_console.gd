extends SceneTree

# THE CONSOLE AND ITS PALETTE, SEEN: no island, only the console. Taps make a
# line from the palette; pictures of it go to renders/.
#
#   xvfb-run ... godot --path . --script res://tests/RENDER_console.gd

var _con: Console
var _n := 0
var _fails := 0


func _initialize() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.33, 0.3)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_con = Console.new()
	_con.name = "Console"
	root.add_child(_con)


func _check(what: String, ok: bool, detail := "") -> void:
	print("palette: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _tap(words: String) -> bool:
	for chip: Array in _con.chips():
		if String(chip[1]) == words:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = true
			e.position = (chip[0] as Rect2).get_center()
			_con._input(e)
			return true
	return false


func _shot(called: String) -> void:
	root.get_texture().get_image().save_png("res://renders/%s.png" % called)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 5:
		var e := InputEventAction.new()
		e.action = &"wv_console"
		e.pressed = true
		_con._input(e)
		_check("the CON button's action opens it", Console.open)
		_con.say("> status\nhour 22.00, clear\nwatcher: lane 7 of 14, grudge 3.0, 12.0 heat on 4 squares, 1 lures")
	elif _n == 12:
		_shot("console_palette")
		var inside := true
		for chip: Array in _con.chips():
			inside = inside and Rect2(Vector2.ZERO, Vector2(root.size)).encloses(chip[0])
		_check("every button is on the screen", inside, "(%d of them)" % _con.chips().size())
		_check("a command that takes something asks for it", _tap("TIME") and _con.picked == PackedStringArray(["time"]) and _con.choices().has("dusk"))
		_check("  BACK goes back", _tap("BACK") and _con.picked.is_empty())
		_check("two words deep", _tap("SET") and _tap("PSYCHOSIS") and _con.picked.size() == 2 and _con.choices().has("75"))
	elif _n == 18:
		_shot("console_palette_set")
		var before := _con.lines.size()
		_check("the last word runs the line", _tap("75") and _con.picked.is_empty() and _con.lines.size() > before and _con.lines[before] == "> set psychosis 75", "('%s')" % _con.lines[before])
		_check("a command that takes nothing runs at once", _tap("HELP") and _con.picked.is_empty() and "\n".join(_con.lines).contains("spawn <decoy"))
		_check("give lists the items", _tap("GIVE") and _con.choices().has("bedroll"))
		var shown := _con.chips().filter(func(c: Array) -> bool: return not (String(c[2]) in ["<", ">", "x"])).size()
		_check("  all of them, or a MORE button for the rest", shown == _con.choices().size() or _pages() > 1, "(%d of %d shown, %d pages)" % [shown, _con.choices().size(), _pages()])
	elif _n == 24:
		_shot("console_palette_give")
		var logs := "\n".join(_con.lines)
		_check("an item and a count give it (here, with no bag, its usage)", _tap("LOG") and _tap("10") and "\n".join(_con.lines).contains("> give log 10"))
		_check("BACK from the items", _tap("GIVE") and _tap("BACK") and _con.picked.is_empty())
		_check("SHUT shuts it", _tap("SHUT") and not Console.open)
		print("palette: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
		quit(1 if _fails > 0 else 0)
		return true
	return false


func _pages() -> int:
	for chip: Array in _con.chips():
		if String(chip[2]) == ">":
			return int(String(chip[1]).get_slice("/", 1))
	return 1
