extends SceneTree

# SLEEP, IN THE WORLD: the real scene, at night. The bedroll can be made; lain
# down on it, sleep comes, the night goes by faster, and the Watcher (stood in
# front of the sleeper with its light on them) does not see them; woken, it does.
#
#   godot --headless --path . --script res://tests/CHECK_sleep_world.gd

var _scene: Node
var _fails := 0
var _step := 0
var _n := 0
var _hour0 := 0.0
var _ms0 := 0


func _initialize() -> void:
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("sleep world: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_d: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if not bool(explorer.get("arrived")):
		return false
	var sleep := _scene.get_node("Sleep") as Sleep
	var vitals := _scene.get_node("Vitals") as Vitals
	var enviro := _scene.get_node("Enviro")
	var line := _scene.get_node("Watchers") as Watchers
	var w := line.watchers[0]
	_n += 1
	match _step:
		0:
			if _n < 30:
				return false
			var bag := _scene.get_node("Inventory") as Inventory
			_check("there is a bedroll to make", Inventory.ITEMS.has("bedroll") and ResourceLoader.exists(Inventory.ITEMS["bedroll"]["icon"]))
			_check("  and it goes in the bag", bag.add("bedroll", 1) == 0 or bag.count_of("bedroll") == 1, "(%d)" % bag.count_of("bedroll"))
			enviro.set("hour", 0.5)
			# (Onto dry open ground: the start is by the wreck and the water.)
			var world := _scene.get_node("GaiaSphere")
			var water := _scene.get_node("RiverWater")
			var from: Vector3 = explorer.global_position
			for k in 400:
				var at := from + Vector3(cos(float(k) * 0.7), 0.0, sin(float(k) * 0.7)) * (40.0 + float(k) * 2.0)
				at.y = float(world.call(&"height_at", at, -1e9))
				if at.y > -1e8 and bool(world.call(&"is_land", at)) and not Watcher.under_water(water, at):
					explorer.process_mode = Node.PROCESS_MODE_DISABLED
					explorer.global_position = at
					explorer.set("swimming", false)
					explorer.set("deep", 0.0)
					print("sleep world: (stood at %s)" % at)
					break
			_step = 1
			_n = 0
		1:
			if _n < 20:
				return false
			_check("it is night", sleep.is_night())
			sleep.nods_off = Vector2(1.0, 1.0)
			sleep.wakes_worst = 0.0
			sleep.wakes_open = 0.0
			var why := sleep.cannot()
			var lay := sleep.lie_down()
			_check("lies down", lay and explorer.get("asleep") == true, "(cannot: '%s'; lay %s; state %d; flying %s swimming %s driving %s; body asleep %s)" % [
					why, lay, sleep.state, explorer.get("flying"), explorer.get("swimming"), explorer.get("driving"), explorer.get("asleep")])
			_step = 2
			_n = 0
		2:
			if sleep.state != Sleep.ASLEEP and _n < 600:
				return false
			_check("sleep comes", sleep.state == Sleep.ASLEEP and vitals.asleep and Engine.time_scale > 5.0, "(after %d frames)" % _n)
			_hour0 = float(enviro.get("hour"))
			_ms0 = Time.get_ticks_msec()
			# The Watcher, put in front of the sleeper with its light on them.
			line.set_process(false)
			w.always = true
			w.patrol = false
			w.set_process(false)
			# (Where it has a clear line to them.)
			var world2 := _scene.get_node("GaiaSphere")
			for k in 24:
				var at: Vector3 = explorer.global_position + Vector3(cos(float(k) * 0.26), 0.0, sin(float(k) * 0.26)) * 22.0
				at.y = float(world2.call(&"height_at", at, at.y))
				w.global_position = at
				var eye: Vector3 = at + Vector3(0, w.tall * Watcher.EYE_UP, 0)
				if w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, explorer.global_position + Vector3(0, 1.0, 0))).is_empty():
					break
			w.presence = 1.0
			w.call(&"_show")
			w.set("_spot", explorer.global_position)
			_step = 3
			_n = 0
		3:
			if _n < 5:
				return false
			_check("the watcher does not see a sleeper", not bool(w.call(&"_sees")))
			vitals.asleep = false
			var eye: Vector3 = w.eye_at()
			var chest: Vector3 = explorer.global_position + Vector3(0, 1.0, 0)
			var hit := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, chest))
			_check("  and does see them awake", bool(w.call(&"_sees")), "(eye %s, chest %s, spot %s, in the way: %s)" % [eye, chest, w.get("_spot"), hit.get("collider", "nothing")])
			vitals.asleep = true
			_step = 4
			_n = 0
		4:
			if _n < 120:
				return false
			var gone := fposmod(float(enviro.get("hour")) - _hour0, 24.0)
			# (Against the clock: awake, an hour of the day takes day_minutes * 2.5 seconds.)
			var secs := float(Time.get_ticks_msec() - _ms0) / 1000.0
			var times := gone * float(enviro.get("day_minutes")) * 2.5 / maxf(secs, 0.001)
			_check("the night goes by fast asleep", times > sleep.speed * 0.6, "(%.2f hours in %.1f s: %.1f times as fast as awake)" % [gone, secs, times])
			sleep.get_up()
			_check("up again", sleep.state == Sleep.UP and not vitals.asleep and is_equal_approx(Engine.time_scale, 1.0) and explorer.get("asleep") == false)
			print("sleep world: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails > 0 else 0)
			return true
	return false
