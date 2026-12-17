extends SceneTree

# WALKING THE ISLAND, WHAT MAKES A FRAME LONG (Hitch). The real scene; the
# player is carried at a run (and then at a truck's speed) across the island
# while every per-frame job is timed. Prints the jobs, worst first, and how
# many frames ran long. Headless, so it is the scripts' own time that is
# measured, not the drawing.
#
#   godot --headless --path . --script res://tests/CHECK_hitches.gd [-- --budget=8]

var _scene: Node
var _step := 0
var _n := 0
var _last := 0
var _frames := PackedInt32Array()
var _dir := Vector3(1, 0, 0)
var _went := 0.0
var _budget := 0.0
var _fails := 0
var _when := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--budget="):
			_budget = float(a.trim_prefix("--budget="))
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _leg(name: String) -> void:
	var over16 := 0
	var over33 := 0
	var worst := 0
	var sum := 0
	for f in _frames:
		over16 += 1 if f > 16667 else 0
		over33 += 1 if f > 33333 else 0
		worst = maxi(worst, f)
		sum += f
	print("hitches: %s: %.0f m in %d frames (%.1f s): mean %.2f ms, worst %.1f ms, %d over 16.7 ms, %d over 33 ms" % [name, _went, _frames.size(),
			float(sum) / 1e6, float(sum) / 1000.0 / maxf(_frames.size(), 1), float(worst) / 1000.0, over16, over33])
	for line in Hitch.report(22):
		print("hitches:    ", line)
	if _budget > 0.0 and float(worst) / 1000.0 > _budget * 4.0:
		_fails += 1
	Hitch.clear()
	_frames.clear()
	_went = 0.0


func _process(_d: float) -> bool:
	var explorer := _scene.get_node("Explorer") as Node3D
	var flora := _scene.get_node("Flora") as Flora
	if not bool(explorer.get("arrived")) or not bool(flora.get("_prefilled")):
		return false
	var world := _scene.get_node("GaiaSphere")
	var now := Time.get_ticks_usec()
	_n += 1
	if _step == 0:
		# Settle where they came to, then set off inland.
		if _n < 240:
			return false
		explorer.process_mode = Node.PROCESS_MODE_DISABLED
		var f: IslandField = world.call(&"get_field")
		var isl: IslandField.Island = f.island_in_cell(f.hub_cell())
		var to := Vector3(isl.center.x, 0, isl.center.y) - explorer.global_position
		to.y = 0.0
		# (Across the way to the middle, not at the mere: round the island.)
		_dir = to.normalized().rotated(Vector3.UP, 1.2)
		Hitch.clear()
		_step = 1
		_last = now
		_when = now
		return false
	var took := now - _last
	_last = now
	_frames.append(took)
	var speed := 7.0 if _step == 1 else 22.0
	var move := speed * minf(float(took) / 1e6, 0.1)
	_went += move
	# (A slow turn, so it does not walk off the island.)
	_dir = _dir.rotated(Vector3.UP, 0.0016 * move)
	var at := explorer.global_position + _dir * move
	at.y = float(world.call(&"height_at", at, at.y)) + 0.2
	explorer.global_position = at
	if _step == 1 and _went > 450.0:
		_leg("at a run, 7 m/s")
		_step = 2
	elif _step == 2 and _went > 1400.0:
		_leg("at a truck's speed, 22 m/s")
		print("hitches: %s" % ("DONE" if _fails == 0 else "OVER BUDGET"))
		quit(1 if _fails > 0 else 0)
		return true
	return false
