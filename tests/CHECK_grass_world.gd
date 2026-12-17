extends SceneTree

# THE GRASS, THINNED AND DRAWN SHORT, IN THE WORLD: the real scene. A tile's
# clumps lie in order of lot; each tile is drawn only as far down that order as
# its distance leaves; nothing the shader would draw is cut off; and the phone's
# presets put a thick patch round the player and little beyond.
#
#   godot --headless --path . --script res://tests/CHECK_grass_world.gd

var _scene: Node
var _fails := 0
var _step := 0
var _n := 0
var _rows := []


func _initialize() -> void:
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("grass: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _layer(flora: Flora) -> Dictionary:
	for layer: Dictionary in flora.get("_layers"):
		if String(layer["name"]) == "grass":
			return layer
	return {}


## [tiles open, clumps in them, clumps sent to the card, clumps cut that the
## shader would have drawn, clumps within 12 m, of those drawn whole]
func _tally(flora: Flora, at: Vector3) -> Array:
	var layer := _layer(flora)
	var thin: Dictionary = flora.get("_thin")
	var tiles := 0
	var all := 0
	var sent := 0
	var wrong := 0
	var near := 0
	var near_whole := 0
	var unordered := 0
	for key: Vector2i in layer["tiles"]:
		var t: Dictionary = layer["tiles"][key]
		if not (t["lods"] as Dictionary).has(0) or t["lods"][0][0] == null:
			continue
		var mm := (t["lods"][0][0] as MultiMeshInstance3D).multimesh
		var buf: PackedFloat32Array = t["bufs"][0]
		var n := buf.size() / Flora.STRIDE_CUSTOM
		var shown := n if mm.visible_instance_count < 0 else mm.visible_instance_count
		tiles += 1
		all += n
		sent += shown
		var last := -1.0
		for k in n:
			var i := k * Flora.STRIDE_CUSTOM
			var lot := buf[i + 14]
			if lot < last - 0.0001:
				unordered += 1
			last = lot
			var d := Vector3(buf[i + 3], buf[i + 7], buf[i + 11]).distance_to(at)
			var share := float(thin["share"]) * lerpf(1.0, float(thin["keep"]), smoothstep(float(thin["start"]), float(thin["end"]), d))
			var kept := clampf((share * (1.0 + Flora.THIN_FADE) - lot) / Flora.THIN_FADE, 0.0, 1.0)
			if kept > 0.0 and k >= shown:
				wrong += 1
			if d < 12.0:
				near += 1
				if kept >= 1.0:
					near_whole += 1
	return [tiles, all, sent, wrong, near, near_whole, unordered]


func _process(_d: float) -> bool:
	var explorer := _scene.get_node("Explorer") as Node3D
	var flora := _scene.get_node("Flora") as Flora
	if not bool(explorer.get("arrived")) or not bool(flora.get("_prefilled")):
		return false
	var menu := _scene.get_node("GraphicsMenu") as GraphicsMenu
	_n += 1
	match _step:
		0:
			if _n < 40:
				return false
			# Out on open ground with grass about: the meadow by the wreck.
			var world := _scene.get_node("GaiaSphere")
			var best := explorer.global_position
			var most := -1
			var layer := _layer(flora)
			for key: Vector2i in layer["cache"]:
				var size := (layer["cache"][key][0] as PackedByteArray).size()
				var mid := Vector3((float(key.x) + 0.5) * 10.0, 0, (float(key.y) + 0.5) * 10.0)
				if size > most and mid.distance_to(explorer.global_position) < 250.0:
					most = size
					best = mid
			best.y = float(world.call(&"height_at", best, 0.0))
			explorer.process_mode = Node.PROCESS_MODE_DISABLED
			explorer.global_position = best + Vector3.UP * 0.2
			print("grass: (stood at %s, the thickest tile near: %d clumps)" % [best, most / Flora.GRASS_BYTES])
			_step = 1
			_n = 0
		1:
			if _n < 30:
				return false
			var level := _rows.size()
			if level < 12:
				var kind := "MOBILE" if level < 6 else "DESKTOP"
				if _n == 30:
					var p := GraphicsMenu.preset(kind, level % 6)
					for key: String in p:
						menu.values[key] = p[key]
					menu.apply()
					return false
				if _n < 60:
					return false
				var cam := root.get_camera_3d().global_position
				var tally := _tally(flora, cam)
				_rows.append(tally)
				if OS.has_environment("GRASS_SAYS"):
					var gl := _layer(flora)
					var with0 := 0
					for k: Vector2i in gl["tiles"]:
						if (gl["tiles"][k]["lods"] as Dictionary).has(0):
							with0 += 1
					print("grass:   (tiles %d, with level 0 %d, cache %d, unpacked %d, unpacking %d, relook %s, lods keys %s)" % [(gl["tiles"] as Dictionary).size(), with0, (gl["cache"] as Dictionary).size(),
							(gl["unpacked"] as Dictionary).size(), (gl["unpacking"] as Dictionary).size(), gl.get("relook"),
							[] if (gl["tiles"] as Dictionary).is_empty() else ((gl["tiles"] as Dictionary).values()[0]["lods"] as Dictionary).keys()])
				print("grass: %-7s %-9s  reach %2.0f m  %3d tiles  %6d clumps in range, %6d sent (%2d%%)  near 12 m: %d of %d whole" % [
						kind, GraphicsMenu.LEVELS[level % 6], float(_layer(flora)["radius"]), tally[0], tally[1], tally[2],
						int(round(100.0 * float(tally[2]) / maxf(float(tally[1]), 1.0))), tally[5], tally[4]])
				_n = 29
				return false
			var wrong := 0
			var unordered := 0
			for r: Array in _rows:
				wrong += int(r[3])
				unordered += int(r[6])
			_check("every tile's clumps lie in order of lot", unordered == 0, "(%d out of order)" % unordered)
			_check("nothing the shader would draw is cut off", wrong == 0, "(%d)" % wrong)
			_check("fewer clumps are sent than lie in range, at every level", _rows.all(func(r: Array) -> bool: return int(r[2]) < int(r[1])))
			var high: Array = _rows[GraphicsMenu.MOBILE_DEFAULT]
			_check("the phone's default: the grass within 12 m is nearly all there", float(high[5]) > 0.9 * float(high[4]) and int(high[4]) > 500, "(%d of %d)" % [high[5], high[4]])
			var low: Array = _rows[0]
			_check("  and at its lowest, a third of it still (its density is 60%)", float(low[5]) > 0.33 * float(low[4]), "(%d of %d)" % [low[5], low[4]])
			_check("  for under half of what a desktop's HIGH sends", float(high[2]) < 0.5 * float(_rows[9][2]), "(%d against %d)" % [high[2], _rows[9][2]])
			# Walk: the counts follow, and still nothing is cut off.
			var p := GraphicsMenu.preset("MOBILE", GraphicsMenu.MOBILE_DEFAULT)
			for key: String in p:
				menu.values[key] = p[key]
			menu.apply()
			_step = 2
			_n = 0
		2:
			if _n % 6 != 0:
				return false
			explorer.global_position += Vector3(1.7, 0, 1.1)
			if _n < 240:
				if _n > 30:
					var tally := _tally(flora, root.get_camera_3d().global_position)
					if int(tally[3]) > 0:
						_check("walking, nothing the shader would draw is cut off", false, "(%d at step %d)" % [tally[3], _n])
						_step = 3
				return false
			_check("walking 70 m, nothing the shader would draw was ever cut off", true)
			_step = 3
		3:
			print("grass: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails > 0 else 0)
			return true
	return false
