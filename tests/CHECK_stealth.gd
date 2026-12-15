extends SceneTree

# THE STEALTH GAME'S FRAMEWORK (SCRIPT_watchers.gd, SCRIPT_stealth.gd,
# SCRIPT_delusions.gd): a decoy draws the Watcher's light and burns out; a
# screen hides heat; a piece taken down takes its heat with it; a grudge
# brings its round's beginning to the player; the needle says where it is;
# and a disturbed mind is lied to, a sound one is not.
#
#   godot --headless --path . --script res://tests/CHECK_stealth.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("stealth: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_d: float) -> bool:
	var body := Node3D.new()
	body.name = "Explorer"
	root.add_child(body)
	var line := Watchers.new()
	line.count = 0
	root.add_child(line)
	line.count = 1          # (none made, but the lanes laid out as for one)
	line.set("_reach", 1000.0)
	line.set("_bands", 11)
	line.set("_ready_to_go", true)
	line.band = 5
	line.front = 0.0
	var lane_x := float(line.call(&"_lane", 5, 0))
	var here := Vector2(lane_x, 0)
	var stealth := Stealth.new()
	root.add_child(stealth)
	# A DECOY.
	var decoy := stealth.set_down("decoy", Vector3(lane_x + 50.0, 0, 30.0))
	stealth.call(&"_tend", 0.5)
	_check("a decoy is hot", line.heat_near(here, 110.0) > 3.0 and line.lingering() < 0.85, "(heat %.1f, pace %.2f)" % [line.heat_near(here, 110.0), line.lingering()])
	var drawn := 0
	for i in 300:
		var hot: Variant = line.hot_spot(Vector3(lane_x, 0, 0))
		if hot is Vector3 and Vector2(hot.x - decoy.global_position.x, hot.z - decoy.global_position.z).length() < 30.0:
			drawn += 1
	_check("  and the light is drawn to it", drawn > 120, "(%d of 300 looks)" % drawn)
	_check("  looked at, it is found", not stealth.thing_on(decoy.global_position + Vector3(0, 0, 2), Vector3(0, 0, -1)).is_empty())
	stealth.call(&"_tend", stealth.decoy_days * 2160.0 + 10.0)
	_check("  and it burns out", stealth.things.is_empty() and line.heat_near(here, 110.0) == 0.0 and line.lingering() == 1.0)
	# A SCREEN, over a building.
	body.global_position = Vector3(lane_x + 20.0, 0, 20.0)
	for i in 6:
		Watchers.disturb(Watchers.BUILT)
	var bare := line.heat_near(here, 110.0)
	stealth.set_down("screen", body.global_position + Vector3(3, 0, 0))
	stealth.call(&"_tend", 0.5)
	var screened := line.heat_near(here, 110.0)
	stealth.set_down("screen", body.global_position + Vector3(-3, 0, 0))
	stealth.call(&"_tend", 0.5)
	var twice := line.heat_near(here, 110.0)
	_check("a screen halves the heat by it, two quarter it", absf(screened / bare - 0.5) < 0.02 and absf(twice / bare - 0.25) < 0.02, "(%.1f, %.1f, %.1f)" % [bare, screened, twice])
	for thing: Dictionary in stealth.things.duplicate():
		stealth.take_up(thing)
	_check("  taken up, it is all there again", absf(line.heat_near(here, 110.0) - bare) < 0.01)
	# TAKEN DOWN AGAIN.
	for i in 6:
		Watchers.conceal(Watchers.BUILT)
	_check("pieces taken down take their heat with them", line.heat.is_empty(), "(%s)" % [line.heat])
	# A GRUDGE: where the round begins.
	body.global_position = Vector3(-700, 0, -600)
	var near := 0
	for i in 400:
		line.begin()
		if line.band == 0 and line.heading > 0.0:
			near += 1
	_check("with no grudge it begins anywhere", near > 60 and near < 150, "(%d of 400 at the player's corner)" % near)
	line.grudge = 6.0
	near = 0
	for i in 400:
		line.begin()
		if line.band == 0 and line.heading > 0.0:
			near += 1
	_check("with a grudge, mostly by the player", near > 300, "(%d of 400)" % near)
	line.call(&"_on_saw")
	_check("being seen is a mark and a grudge", line.grudge == 7.0 and line.heat_near(Vector2(-700, -600), 60.0) > 0.0)
	# THE NEEDLE.
	line.band = 5
	line.front = 300.0
	line.set("_was_night", true)
	body.global_position = Vector3(lane_x, 0, 0)
	var says := Stealth.needle_words(line.bearing(body.global_position), Vector3(0, 0, 1))
	_check("the needle says where it is", says == "IT IS 300 M AHEAD   ·   ON YOUR LANE", "(%s)" % says)
	says = Stealth.needle_words(line.bearing(body.global_position + Vector3(-400, 0, 300)), Vector3(0, 0, 1))
	_check("  and how many lanes over", says.contains("2 LANES OVER") and says.contains("400 M"), "(%s)" % says)
	line.set("_was_night", false)
	_check("  and hangs still by day", Stealth.needle_words(line.bearing(body.global_position), Vector3(0, 0, 1)) == "THE NEEDLE HANGS STILL")
	# DELUSIONS.
	var mind := Delusions.new()
	root.add_child(mind)
	mind.stage_override = 1
	var straight := true
	for id in 6:
		straight = straight and Delusions.warp(50.0, id) == 50.0 and Delusions.say("indoors", ["in the open"], id) == "indoors"
	_check("an uneasy mind is told the truth", straight and Delusions.lying() == 0.0)
	mind.stage_override = 3
	var off := 0.0
	var lied := 0
	for id in 200:
		off = maxf(off, absf(Delusions.warp(50.0, id) - 50.0))
		if Delusions.say("indoors", ["in the open"], id) != "indoors":
			lied += 1
	_check("an unhinged one is lied to: its bars", off > 8.0 and off <= mind.bars_off, "(up to %.1f off)" % off)
	_check("  and its words", lied > 90 and lied < 180, "(%d of 200)" % lied)
	_check("  and the same lie twice running", Delusions.say("a", ["b"], 3) == Delusions.say("a", ["b"], 3))
	var ghost := mind.phantom()
	_check("a phantom is a Watcher that is not one", ghost != null and ghost.phantom and not ghost.is_in_group(Watcher.GROUP) and not bool(ghost.call(&"_sees")))
	print("stealth: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
