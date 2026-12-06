extends SceneTree

# THE ORDER OF PLANTING (SCRIPT_flora.gd): rocks, then trees keeping off them,
# then bushes (ferns among them) keeping off rocks and trunks, then grass
# keeping off all of it. Looked at over a stretch of the island, in the game's
# own scene: every tree against the rocks, every fern and bush against rocks
# and trunks, every clump of grass against everything.
#
#   godot --headless --path . --script res://tests/CHECK_planting_order.gd

var _scene: Node
var _fails := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("planting order: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


## The nearest of a stage's things to a point: how far its foot's edge is (negative: inside it).
func _clear(flora: Flora, which: int, f: IslandField, x: float, z: float) -> float:
	var best := 1e9
	var tile := float(Flora.SPOT_TILE[which])
	for kz in range(floori((z - 6.0) / tile), floori((z + 6.0) / tile) + 1):
		for kx in range(floori((x - 6.0) / tile), floori((x + 6.0) / tile) + 1):
			var list := flora._spots_of(which, f, Vector2i(kx, kz))
			for i in range(0, list.size(), 3):
				best = minf(best, Vector2(list[i] - x, list[i + 1] - z).length() - list[i + 2])
	return best


func _process(_delta: float) -> bool:
	var flora := _scene.get_node("Flora") as Flora
	if not flora._prefilled or not CliffRocks.laid_out:
		return false
	var f: IslandField = flora._field
	var t0 := Time.get_ticks_msec()
	# Four stretches of the island: the meadow up the shore from the wreck, and
	# three places out in the wood, where there is some of everything.
	var glade := Flora.glade()
	var isl: IslandField.Island = f.island_in_cell(f.hub_cell())
	var mids := [Vector2(glade.x, glade.y), isl.center + Vector2(420.0, 60.0), isl.center + Vector2(-80.0, 520.0), isl.center + Vector2(-460.0, -300.0)]
	var counts := [0, 0, 0, 0]
	var bad := [0, 0, 0, 0]
	var worst := [0.0, 0.0, 0.0, 0.0]
	var masked_tiles := 0
	var grass: Dictionary = {}
	for layer in flora._layers:
		if String(layer["name"]) == "grass":
			grass = layer
	for mid: Vector2 in mids:
		for kz in range(floori((mid.y - 90.0) / 32.0), floori((mid.y + 90.0) / 32.0) + 1):
			for kx in range(floori((mid.x - 90.0) / 32.0), floori((mid.x + 90.0) / 32.0) + 1):
				counts[0] += flora._spots_of(Flora.ROCKS, f, Vector2i(kx, kz)).size() / 3
				var trees := flora._spots_of(Flora.TREES, f, Vector2i(kx, kz))
				for i in range(0, trees.size(), 3):
					counts[1] += 1
					var gap := _clear(flora, Flora.ROCKS, f, trees[i], trees[i + 1]) - trees[i + 2]
					if gap < 0.2:
						bad[1] += 1
						worst[1] = minf(worst[1], gap)
		for kz in range(floori((mid.y - 90.0) / 20.0), floori((mid.y + 90.0) / 20.0) + 1):
			for kx in range(floori((mid.x - 90.0) / 20.0), floori((mid.x + 90.0) / 20.0) + 1):
				var bushes := flora._spots_of(Flora.BUSHES, f, Vector2i(kx, kz))
				for i in range(0, bushes.size(), 3):
					counts[2] += 1
					var gap := minf(_clear(flora, Flora.ROCKS, f, bushes[i], bushes[i + 1]) - 0.1, _clear(flora, Flora.TREES, f, bushes[i], bushes[i + 1]) - 0.2)
					if gap < 0.0:
						bad[2] += 1
						worst[2] = minf(worst[2], gap)
		for kz in range(floori((mid.y - 40.0) / 10.0), floori((mid.y + 40.0) / 10.0) + 1):
			for kx in range(floori((mid.x - 40.0) / 10.0), floori((mid.x + 40.0) / 10.0) + 1):
				var buf: PackedFloat32Array = flora._place_grass(f, grass, Vector2i(kx, kz))[0]
				if not flora._grass_mask(f, float(kx) * 10.0, float(kz) * 10.0, 10.0).is_empty():
					masked_tiles += 1
				for i in range(0, buf.size(), Flora.STRIDE_CUSTOM):
					counts[3] += 1
					var x := buf[i + 3]
					var z := buf[i + 11]
					# (The picture is a fifth of a metre to the point: that much, and a
					# rock's 8% let in, is leave.)
					var gap := minf(_clear(flora, Flora.ROCKS, f, x, z) + 0.45, minf(_clear(flora, Flora.TREES, f, x, z), _clear(flora, Flora.BUSHES, f, x, z)) + 0.3)
					if gap < 0.0:
						bad[3] += 1
						worst[3] = minf(worst[3], gap)

	print("planting order: %d rocks, %d trees, %d bushes and ferns, %d clumps of grass looked at (%d of its tiles had something to keep off), in %.1f s" % [
			counts[0], counts[1], counts[2], counts[3], masked_tiles, (Time.get_ticks_msec() - t0) / 1000.0])
	_check("there is some of everything there", counts[0] > 5 and counts[1] > 50 and counts[2] > 50 and counts[3] > 1000)
	_check("no tree stands in a rock", bad[1] == 0, "(%d do; the worst %.2f m in)" % [bad[1], -worst[1]])
	_check("no bush or fern stands in a rock or against a trunk", bad[2] == 0, "(%d do; the worst %.2f m in)" % [bad[2], -worst[2]])
	_check("no grass stands in a rock, a trunk's foot or a bush's middle", bad[3] == 0, "(%d do; the worst %.2f m in)" % [bad[3], -worst[3]])
	print("planting order: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
