extends SceneTree

# THE LINE OF WATCHERS, and FIRE OVER WATER, in the whole world.
#
#   fire    a bonfire and a column of smoke stood on the land bridge, looked at
#           from above with the mere behind them: they are to be SEEN against
#           the water (watchers_fire.png; before, the water painted them out).
#   line    the seven set going at night, much faster than they go (so that the
#           island is crossed in the test's time): there are seven; they come
#           up; NONE IS EVER UP WITH ITS FOOT UNDER WATER; they are abreast, on
#           their lanes; the line takes its next band at the far shore
#           (watchers_line.png, from above).
#
#   godot --path . --script res://tests/RENDER_watchers.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _fails := 0
var _line: Watchers
var _wet := 0
var _most_up := 0
var _bands_seen := {}
var _frames := 0
var _shot_line := false
var _askew := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("watchers: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _view(from: Vector3, to: Vector3) -> void:
	var explorer := _scene.get_node("Explorer")
	var cam := root.get_camera_3d()
	explorer.flying = true
	explorer.velocity = Vector3.ZERO
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := to - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	var world := _scene.get_node("GaiaSphere")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover"):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 11.0
			enviro.set_weather("clear", 0.0)
			_step = 0
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var field: IslandField = world.call(&"get_field")
	var off: Vector3 = world.call(&"origin_offset")
	match _step:
		0:
			# FIRE OVER WATER: on the land bridge's middle, seen from above its
			# side, the mere behind.
			var flows: FlowTerrain = field.flows_for(field.island_in_cell(field.hub_cell()))
			var ends := flows.causeway_ends()
			var mid2 := (ends[0] + ends[1]) * 0.5
			var along := (ends[1] - ends[0]).normalized()
			var across := Vector2(-along.y, along.x)
			var at := Vector3(mid2.x - off.x, 0.0, mid2.y - off.z)
			at.y = float(world.call(&"height_at", at, 0.0))
			Fx.spawn(_scene, "bonfire", at, 2.5)
			Fx.spawn(_scene, "smoke_column_black", at + Vector3(along.x, 0.0, along.y) * 5.0, 2.5)
			Fx.spawn(_scene, "wall_of_fire", at - Vector3(along.x, 0.0, along.y) * 6.0, 2.0)
			_view(at + Vector3(across.x, 0.0, across.y) * 16.0 + Vector3.UP * 13.0, at + Vector3.UP * 2.0)
			_wait = 200
		1:
			root.get_texture().get_image().save_png(_out.path_join("watchers_fire.png"))
			# THE LINE, at night, fast.
			_line = _scene.get_node("Watchers") as Watchers
			_check("there are seven of them", _line != null and _line.watchers.size() == 7, "(%d)" % (_line.watchers.size() if _line != null else 0))
			_scene.get_node("Enviro").hour = 1.0
			for w in _line.watchers:
				w.always = true
			_line.pace = 10.0
			var c := field.island_in_cell(field.hub_cell()).center
			_view(Vector3(c.x - off.x, 420.0, c.y - off.z + 5.0), Vector3(c.x - off.x, 0.0, c.y - off.z))
			_wait = 1
		2:
			# Watched for a long while: every frame, each one that is up.
			_frames += 1
			var up := 0
			var water := _scene.get_node("RiverWater")
			var zs := PackedFloat32Array()
			for w in _line.watchers:
				if w.presence > 0.3:
					up += 1
					var foot := w.global_position
					foot.y = float(world.call(&"height_at", foot, foot.y))
					if Watcher.under_water(water, foot) or not bool(world.call(&"is_land", foot)):
						_wet += 1
						if _wet <= 6:
							print("watchers: (frame %d: %s up %.2f at %s; under water %s, on land %s; its place dry %s)" % [_frames, w.name, w.presence, foot,
									Watcher.under_water(water, foot), world.call(&"is_land", foot), w.post_dry])
				if w.presence >= 1.0:
					zs.append(w.global_position.z)
			for z in zs:
				_askew = maxf(_askew, absf(z - zs[0]))
			_most_up = maxi(_most_up, up)
			_bands_seen[_line.band] = true
			if up >= 5 and not _shot_line and _frames > 300:
				_shot_line = true
				var mid := Vector3.ZERO
				for w in _line.watchers:
					mid += w.global_position / 7.0
				_view(mid + Vector3(0.0, 230.0, 150.0), mid)
				_wait = 30
				_step = 20
				return false
			# (Most of the way through, the line is put near the end of its lanes:
			# it is to turn there and take the next seven.)
			if _frames == 1700:
				_line.front = _line.heading * (_line._span(_line.band) - 40.0)
			if _frames < 2600:
				return false
			_check("they come up", _most_up >= 4, "(%d up at once at the most)" % _most_up)
			_check("none is ever up with its foot under water or off the island", _wet == 0, "(%d times in %d frames)" % [_wet, _frames])
			_check("those that are up are abreast", _askew < 1.0, "(%.2f m out of line at the worst)" % _askew)
			_check("the line takes band after band", _bands_seen.size() >= 2, "(%d bands gone down)" % _bands_seen.size())
			print("watchers: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			return true
		20:
			root.get_texture().get_image().save_png(_out.path_join("watchers_line.png"))
			_step = 2
			return false
	_step += 1
	return false
