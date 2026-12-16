extends SceneTree

# DYING AND COMING BACK, IN THE WORLD: the real scene. A few pieces built, a
# full bag, and the player killed: they wake in the ring at first light with
# the hotbar, the rest lies where they fell, and what was built is a ruin.
#
#   godot --headless --path . --script res://tests/CHECK_afterlife_world.gd

var _scene: Node
var _fails := 0
var _step := 0
var _n := 0
var _fell := Vector3.ZERO
var _built := 0
var _ms0 := 0


func _initialize() -> void:
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("afterlife world: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _pieces(building: Node) -> int:
	var n := 0
	for b: Dictionary in building.get("_buildings"):
		n += (b["slots"] as Dictionary).size()
	return n


func _process(_d: float) -> bool:
	var explorer := _scene.get_node("Explorer") as Node3D
	if not bool(explorer.get("arrived")):
		return false
	var after := _scene.get_node("Afterlife") as Afterlife
	var vitals := _scene.get_node("Vitals") as Vitals
	var enviro := _scene.get_node("Enviro")
	var bag := _scene.get_node("Inventory") as Inventory
	var building := _scene.get_node("Building")
	var line := _scene.get_node("Watchers") as Watchers
	var world := _scene.get_node("GaiaSphere")
	_n += 1
	match _step:
		0:
			if _n < 30:
				return false
			var mid: Variant = after.ring()
			_check("there is a ring to wake in", mid is Vector3, "(%s)" % [mid])
			_check("  and the start is not in it", not Afterlife.sanctuary(explorer.global_position))
			enviro.set("hour", 23.0)
			# Foundations laid in a row near the start, each counted as the game counts them.
			var from: Vector3 = explorer.global_position
			for k in 40:
				var at := from + Vector3(10.0 + float(k % 8) * 4.2, 0.0, 6.0 + float(k / 8) * 4.2)
				at.y = float(world.call(&"height_at", at, -1e9))
				if at.y < -1e8:
					continue
				var plan: Dictionary = building.call(&"aim", "foundation", at + Vector3(0, 3.0, 0), Vector3(0.05, -1.0, 0.05).normalized(), 0)
				if not plan.is_empty() and bool(plan["free"]):
					building.call(&"build", plan)
					Watchers.raise((plan["at"] as Transform3D).origin)
			_built = _pieces(building)
			_check("something is built", _built >= 4 and line.sites().size() >= 1, "(%d pieces, %d sites)" % [_built, line.sites().size()])
			bag.slots[1] = ["log", 7]
			bag.slots[15] = ["log", 30]
			bag.slots[30] = ["stone", 9]
			vitals.psychosis = 60.0
			_fell = explorer.global_position
			Vitals.debug = false
			vitals.die("YOU DIED")
			_ms0 = Time.get_ticks_msec()
			_step = 1
		1:
			if Time.get_ticks_msec() - _ms0 < 5000:
				return false
			var mid: Vector3 = after.ring()
			var off := Vector2(explorer.global_position.x - mid.x, explorer.global_position.z - mid.z).length()
			_check("they wake in the ring", Afterlife.sanctuary(explorer.global_position) and off > 1.0, "(%.1f m from its middle, %.0f m from where they fell)" % [off, explorer.global_position.distance_to(_fell)])
			_check("  on the ground", absf(explorer.global_position.y - float(world.call(&"height_at", explorer.global_position, 0.0))) < 3.0, "(%.1f over it)" % (explorer.global_position.y - float(world.call(&"height_at", explorer.global_position, 0.0))))
			_check("  at first light", absf(float(enviro.get("hour")) - after.wakes_at) < 0.5, "(hour %.2f)" % float(enviro.get("hour")))
			_check("  alive", vitals.health > 99.0 and after.deaths == 1)
			_check("the hotbar is kept and the rest is not", bag.slots[1] != null and bag.slots[15] == null and bag.slots[30] == null)
			_check("  it lies where they fell", after.remains.size() == 1 and ((after.remains[0]["node"] as Node3D).global_position - _fell).length() < 2.0)
			var left := _pieces(building)
			_check("what was built is a ruin", left < _built and after.last_wreck.x == _built - left, "(%d of %d pieces left)" % [left, _built])
			_check("psychosis is at the first death's floor", is_equal_approx(vitals.psychosis, after.haunt_per_death), "(%.0f)" % vitals.psychosis)
			_check("the Watcher holds it against them", line.grudge >= after.death_grudge * 0.99, "(%.2f)" % line.grudge)
			var w := line.watchers[0]
			w.always = true
			w.presence = 1.0
			w.global_position = explorer.global_position + Vector3(8, 0, 0)
			w.set("_spot", explorer.global_position)
			_check("in the ring the Watcher does not see them", not bool(w.call(&"_sees")))
			var sleep := _scene.get_node("Sleep") as Sleep
			_check("  and there is no sleeping there", sleep.cannot() == "NOT IN THE RING", "('%s')" % sleep.cannot())
			print("afterlife world: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails > 0 else 0)
			return true
	return false
