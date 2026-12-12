extends SceneTree

# KEEPING UP AT TRUCK SPEED. The world loaded as the game loads it, then a camera
# of our own driven round the island at `--speed` m/s (default 30, the truck's
# top end), a couple of metres over the ground. Each frame every top-level node's
# _process is run here with a stopwatch on it, and what the streamers still owe
# is counted:
#
#   flora  - tiles within a layer's drawn radius that are not placed yet
#   ground - chunks within the near-detail reach not yet at the level they want
#
#   godot --headless --path . --script res://tests/TIME_drive.gd -- --speed=30 --secs=60

var _scene: Node
var _cover_seen := false
var _frame := 0
var _cam: Camera3D
var _taken: Array[Node] = []
var _driving := false
var _t := 0.0
var _speed := 30.0
var _secs := 60.0
var _ring := 600.0
var _sums := {}
var _worst := {}
var _frames: Array[float] = []
var _owed_flora := {}
var _owed_ground: Array[int] = []
var _t0 := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--speed="):
			_speed = float(a.split("=")[1])
		elif a.begins_with("--secs="):
			_secs = float(a.split("=")[1])
		elif a.begins_with("--ring="):
			_ring = float(a.split("=")[1])
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _place(t: float) -> Transform3D:
	var ang := t * _speed / _ring
	var p := Vector3(cos(ang) * _ring, 0.0, sin(ang) * _ring)
	var gaia := _scene.get_node("GaiaSphere")
	p.y = float(gaia.call("height_at", p, 0.0)) + 2.5
	var fwd := Vector3(-sin(ang), 0.0, cos(ang))
	return Transform3D(Basis.looking_at(fwd, Vector3.UP), p)


func _start_drive() -> void:
	_cam = Camera3D.new()
	_cam.far = 4000.0
	root.add_child(_cam)
	_cam.global_transform = _place(0.0)
	_cam.make_current()
	for c in _scene.get_children():
		if c.is_processing() and c.has_method(&"_process"):
			c.set_process(false)
			_taken.append(c)
	if "--everywhere" in OS.get_cmdline_user_args():
		_plant_route()
	_driving = true
	_bench()
	_t0 = Time.get_ticks_msec()
	print("[drive] %d m/s round a %d m ring for %d s" % [_speed, _ring, _secs])


func _owed() -> void:
	var flora := _scene.get_node("Flora")
	var layers: Array = flora.get("_layers")
	var at := _cam.global_position
	for li in layers.size():
		var layer: Dictionary = layers[li]
		var radius := float(layer.get("radius_now", layer["radius"]))
		var n := 0
		for key in layer["asked"]:
			if Flora._tile_distance(key, float(layer["tile"]), at) < radius:
				n += 1
		var name := "%d" % li
		_owed_flora[name] = maxi(int(_owed_flora.get(name, 0)), n)
	# Ground: chunks inside the near reach whose live level is coarser than wanted.
	var gaia := _scene.get_node("GaiaSphere")
	var near: PackedFloat32Array = gaia.get("near_distances")
	var reach := near[near.size() - 1]
	var behind := 0
	var eye: Vector3 = at + (gaia.call("origin_offset") as Vector3)
	for cell in gaia.get("_islands"):
		var state: Dictionary = gaia.get("_islands")[cell]
		if state.has("classifying"):
			continue
		var cs := float(gaia.get("chunk_size"))
		var isl = state["isl"]
		for k in state["land"]:
			var ck: Vector2i = k
			if bool(state["land"][ck]):
				continue
			var x0 := float(state["base_x"]) + float(ck.x) * cs
			var z0 := float(state["base_z"]) + float(ck.y) * cs
			var dist := float(gaia.call("_rect_distance", x0, z0, x0 + cs, z0 + cs, isl.base_y, eye))
			if dist > reach:
				continue
			var want := maxi(maxi(int(gaia.call("_lod_for", dist, -1)), int(gaia.call("_finest_for", state, ck, x0, z0))),
					int(gaia.get("_near_floor")))
			var live: Dictionary = state["chunks"].get(ck, {})
			if live.is_empty() or int(live["lod"]) > want:
				behind += 1
				if _t >= _secs:
					var pk := "%d,%d,%d,%d" % [cell.x, cell.y, ck.x, ck.y]
					print("[drive]   behind %s dist %.0f want %d live %s pending %s" % [ck, dist, want,
							str(live.get("lod", "-")), str((gaia.get("_pending") as Dictionary).has(pk))])
	_owed_ground.append(behind)


func _process(dt: float) -> bool:
	if not _driving:
		_frame += 1
		if _scene.has_node("LoadingCover"):
			_cover_seen = true
		elif (_cover_seen or _frame > 20) and bool(_scene.get_node("Flora").get("_prefilled")):
			# Let it settle a few seconds where it starts before setting off.
			if _frame > 0 and _cam == null:
				_start_drive()
		return false
	var wall := (Time.get_ticks_msec() - _t0) / 1000.0
	# Real time: the workers build in real time, so the camera must move in it.
	_t = wall
	_cam.global_transform = _place(_t)
	var f0 := Time.get_ticks_usec()
	for c in _taken:
		if not is_instance_valid(c):
			continue
		var t := Time.get_ticks_usec()
		c.call(&"_process", dt)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		_sums[c.name] = float(_sums.get(c.name, 0.0)) + ms
		if ms > 25.0:
			print("[drive]   spike %.1f s: %s %.1f ms" % [_t, c.name, ms])
		_worst[c.name] = maxf(float(_worst.get(c.name, 0.0)), ms)
	_frames.append((Time.get_ticks_usec() - f0) / 1000.0)
	_owed()
	if _t >= _secs:
		_report(wall)
		return true
	return false


func _report(wall: float) -> void:
	var n := _frames.size()
	var names := _sums.keys()
	names.sort_custom(func(a, b): return _sums[a] > _sums[b])
	print("[drive] %d frames, %.1f s wall" % [n, wall])
	for k in names.slice(0, 8):
		print("[drive]   %-18s mean %6.2f ms  worst %7.1f ms" % [k, _sums[k] / n, _worst[k]])
	var sorted := _frames.duplicate()
	sorted.sort()
	print("[drive] all _process: median %.2f  p95 %.2f  p99 %.2f  worst %.1f ms" % [
			sorted[n / 2], sorted[n * 95 / 100], sorted[n * 99 / 100], sorted[n - 1]])
	var over := 0
	for f in _frames:
		if f > 16.0:
			over += 1
	print("[drive] frames over 16 ms: %d" % over)
	print("[drive] flora tiles owed in view (worst, per layer): ", _owed_flora)
	var g := _owed_ground.duplicate()
	g.sort()
	var mean := 0.0
	for x in _owed_ground:
		mean += x
	print("[drive] ground speed seen %.1f m/s, finest level allowed %d" % [float(_scene.get_node("GaiaSphere").get("_speed")),
			int(_scene.get_node("GaiaSphere").get("_near_floor"))])
	print("[drive] ground chunks behind (mean %.1f, p95 %d, worst %d)" % [
			mean / maxi(g.size(), 1), g[g.size() * 95 / 100], g[g.size() - 1]])


# What a grass tile costs to place, on this thread, and how many each layer has asked for.
func _bench() -> void:
	var flora := _scene.get_node("Flora")
	var layers: Array = flora.get("_layers")
	var f: IslandField = flora.call("_take_field")
	for li in layers.size():
		var layer: Dictionary = layers[li]
		var tile := float(layer["tile"])
		var at := _cam.global_position
		var t := Time.get_ticks_usec()
		var n := 0
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var key := Vector2i(int(floor(at.x / tile)) + dx, int(floor(at.z / tile)) + dz)
				(layer["place"] as Callable).call(f, layer, key)
				n += 1
		print("[drive] %s: %.2f ms a tile (tile %d m, radius %.0f m)" % [layer["name"], (Time.get_ticks_usec() - t) / 1000.0 / n, tile, float(layer["radius"])])
	flora.call("_give_field", f)
	var grass: Dictionary = layers[layers.size() - 1]
	var t := Time.get_ticks_usec()
	var n := 0
	for key in (grass["cache"] as Dictionary).keys().slice(0, 200):
		flora.call("_drawn", grass, key, grass["cache"][key])
		n += 1
	print("[drive] grass unpack: %.2f ms a tile" % ((Time.get_ticks_usec() - t) / 1000.0 / maxi(n, 1)))
	for li in layers.size():
		var layer: Dictionary = layers[li]
		if layer.has("far"):
			t = Time.get_ticks_usec()
			flora.call("_repack_far", layer, _cam.global_position, float(layer["radius"]))
			print("[drive] %s repack far: %.1f ms over %d tiles" % [layer["name"], (Time.get_ticks_usec() - t) / 1000.0, (layer["cache"] as Dictionary).size()])


# --everywhere: the grass along the whole route planted before setting off, as the
# shipped game's bake holds the whole island's (the bake is made in the release
# build), so what is timed is drawing it, not placing it.
func _plant_route() -> void:
	var flora := _scene.get_node("Flora")
	var layers: Array = flora.get("_layers")
	var li := layers.size() - 1
	var grass: Dictionary = layers[li]
	var tile := float(grass["tile"])
	var keys := {}
	var t := 0.0
	while t <= _secs + 2.0:
		var p := _place(t).origin
		for dz in range(-16, 17):
			for dx in range(-16, 17):
				var key := Vector2i(int(floor(p.x / tile)) + dx, int(floor(p.z / tile)) + dz)
				if not (grass["cache"] as Dictionary).has(key):
					keys[key] = true
		t += 0.25
	var list := keys.keys()
	var t0 := Time.get_ticks_msec()
	var g := WorkerThreadPool.add_group_task(func(i: int): flora.call("_work", li, list[i]), list.size())
	WorkerThreadPool.wait_for_group_task_completion(g)
	flora.call("_drain", 1 << 30)
	print("[drive] planted %d grass tiles along the route in %d ms" % [list.size(), Time.get_ticks_msec() - t0])
