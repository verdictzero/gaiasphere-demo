extends SceneTree

# THE CONSOLE, IN THE WORLD: the real scene. It opens on its key, takes a
# typed line, and its commands do what they say.
#
#   godot --headless --path . --script res://tests/CHECK_console_world.gd

var _scene: Node
var _fails := 0
var _step := 0
var _n := 0
var _ms0 := 0


func _initialize() -> void:
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("console: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _key(code: Key, unicode := 0) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = unicode if down else 0
		e.pressed = down
		Input.parse_input_event(e)


func _process(_d: float) -> bool:
	var explorer := _scene.get_node("Explorer") as Node3D
	if not bool(explorer.get("arrived")):
		return false
	var con := _scene.get_node("Console") as Console
	var vitals := _scene.get_node("Vitals") as Vitals
	var enviro := _scene.get_node("Enviro")
	var bag := _scene.get_node("Inventory") as Inventory
	var line := _scene.get_node("Watchers") as Watchers
	var after := _scene.get_node("Afterlife") as Afterlife
	_n += 1
	match _step:
		0:
			if _n < 30:
				return false
			_check("it is shut to begin with", not Console.open)
			_key(KEY_QUOTELEFT, 96)
			_step = 1
			_n = 0
		1:
			if _n < 5:
				return false
			_check("its key opens it, and the player stands still", Console.open and explorer.get("asleep") == true and vitals.asleep == false)
			for c in "give log 7":
				_key(KEY_A, c.unicode_at(0))
			_step = 2
			_n = 0
		2:
			if _n < 5:
				return false
			_check("what is typed is on its line", con.typed == "give log 7", "('%s')" % con.typed)
			var had := bag.count_of("log")
			_key(KEY_ENTER)
			_step = 3
			_n = 0
			set_meta(&"had", had)
		3:
			if _n < 5:
				return false
			_check("ENTER runs it", bag.count_of("log") == int(get_meta(&"had")) + 7 and con.typed == "", "(%d logs)" % bag.count_of("log"))
			_key(KEY_ESCAPE)
			_step = 4
			_n = 0
		4:
			if _n < 5:
				return false
			_check("ESC shuts it, and the player can move again", not Console.open and explorer.get("asleep") != true)
			# The commands, run as anything may run them.
			_check("help lists them", con.run("help").contains("spawn") and con.run("nonsense").contains("no command"))
			_check("items finds things", con.run("items bed").contains("bedroll"))
			_check("give refuses what there is not", con.run("give moonbeam").contains("no item"))
			con.run("time night")
			_check("time sets the clock", is_equal_approx(float(enviro.get("hour")), 22.0), "(%s)" % con.run("time"))
			con.run("time 13.5")
			_check("  to a number too", is_equal_approx(float(enviro.get("hour")), 13.5))
			con.run("clock off")
			_check("clock holds it", enviro.get("advance") == false)
			con.run("clock on")
			con.run("weather storm")
			_check("weather turns", String(enviro.get("weather")) == "storm")
			con.run("weather clear")
			con.run("set psychosis 80")
			con.run("set hunger 12")
			_check("set sets a meter", is_equal_approx(vitals.psychosis, 80.0) and absf(vitals.hunger - 12.0) < 0.5)
			con.run("heal")
			_check("heal mends", vitals.hunger > 99.0 and vitals.psychosis < 1.0)
			con.run("god")
			_check("god is the debug mode", Vitals.debug)
			con.run("god")
			_check("pos says where", con.run("pos").begins_with("x "), "(%s)" % con.run("pos"))
			var from := explorer.global_position
			_check("tp ring goes to the ring", con.run("tp ring") == "there" and Afterlife.sanctuary(explorer.global_position), "(%.0f m moved)" % from.distance_to(explorer.global_position))
			explorer.global_position = from
			_check("tp refuses the sea", con.run("tp 99999 99999").contains("off the island"))
			con.run("fly")
			_check("fly flies", explorer.get("flying") == true)
			con.run("fly")
			var stealth := _scene.get_node("Stealth")
			var things := (stealth.get("things") as Array).size()
			con.run("spawn decoy")
			_check("spawn decoy sets one down", (stealth.get("things") as Array).size() == things + 1)
			con.run("spawn heap")
			_check("spawn heap lays one", after.remains.size() == 1)
			var said := con.run("spawn cabin")
			_check("spawn cabin makes a site", line.sites().size() == 1, "(%s)" % said)
			con.run("concern 4")
			_check("concern sets its concern for it", is_equal_approx(line.concern_of(line.sites()[0]["sq"]), 4.0))
			con.run("grudge 3")
			_check("grudge sets its grudge", is_equal_approx(line.grudge, 3.0))
			var near := line.heat_near(line.field_of(explorer.global_position), 110.0)
			con.run("heat 10")
			_check("heat marks the ground", line.heat_near(line.field_of(explorer.global_position), 110.0) > near + 5.0)
			con.run("heat clear")
			_check("  and clears", line.heat.is_empty())
			con.run("time night")
			con.run("watcher here")
			var b := line.bearing(explorer.global_position)
			_check("watcher here brings its round near", float(b["metres"]) < 200.0, "(%.0f m; %s)" % [float(b["metres"]), con.run("watcher where")])
			_check("status tells all", con.run("status").contains("site:") and con.run("status").contains("deaths"))
			print(con.run("status"))
			con.run("timescale 2")
			_check("timescale sets the pace", is_equal_approx(Engine.time_scale, 2.0))
			con.run("timescale 1")
			_check("TAB finishes a word", con.finish("wea") == "weather " and con.finish("give bedr") == "give bedroll ")
			con.run("kill")
			_ms0 = Time.get_ticks_msec()
			_step = 5
		5:
			if Time.get_ticks_msec() - _ms0 < 5000:
				return false
			_check("kill kills: they are back in the ring", after.deaths == 1 and Afterlife.sanctuary(explorer.global_position))
			print("console: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails > 0 else 0)
			return true
	return false
