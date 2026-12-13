extends SceneTree

# GRASS ON THE GROUND, CHEAPLY (Flora._place_grass): each clump's height comes
# from the landform where that is the ground, and from the full sample only where
# something is dished into it. Over stretches of the island (the wreck's meadow,
# by the wreck itself, and out in the wood): every clump sits on the ground as
# the full sample has it, and the tiles are placed faster than with the full
# sample for every clump.
#
#   godot --headless --path . --script res://tests/CHECK_grass_ground.gd

var _scene: Node
var _fails := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("grass ground: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_delta: float) -> bool:
	var flora := _scene.get_node("Flora") as Flora
	if not flora._prefilled:
		return false
	var f: IslandField = flora._field
	var isl: IslandField.Island = f.island_in_cell(f.hub_cell())
	var glade := Flora.glade()
	var wreck: Vector2 = flora._wreck
	var mids := [Vector2(glade.x, glade.y), wreck, isl.center + Vector2(420.0, 60.0), isl.center + Vector2(-80.0, 520.0), isl.center + Vector2(-460.0, -300.0)]
	var grass: Dictionary = {}
	for layer in flora._layers:
		if String(layer["name"]) == "grass":
			grass = layer
	var keys: Array[Vector2i] = []
	for mid: Vector2 in mids:
		for kz in range(-4, 4):
			for kx in range(-4, 4):
				keys.append(Vector2i(floori(mid.x / 10.0) + kx, floori(mid.y / 10.0) + kz))
	var clumps := 0
	var worst := 0.0
	var off := 0
	var t := Time.get_ticks_usec()
	var bufs := []
	for key in keys:
		bufs.append(flora._place_grass(f, grass, key)[0])
	var cheap_ms := (Time.get_ticks_usec() - t) / 1000.0
	Flora.grass_full_height = true
	t = Time.get_ticks_usec()
	var full := []
	for key in keys:
		full.append(flora._place_grass(f, grass, key)[0])
	var full_ms := (Time.get_ticks_usec() - t) / 1000.0
	Flora.grass_full_height = false
	var same := true
	for i in keys.size():
		var buf: PackedFloat32Array = bufs[i]
		var ref: PackedFloat32Array = full[i]
		if buf.size() != ref.size():
			same = false
		for k in range(0, buf.size(), Flora.STRIDE_CUSTOM):
			clumps += 1
			var x := buf[k + 3]
			var y := buf[k + 7] + 0.03
			var z := buf[k + 11]
			var err := absf(y - f.height_at(x, z, y))
			worst = maxf(worst, err)
			if err > 0.03:
				off += 1
	_check("the same clumps either way", same, "(%d tiles)" % keys.size())
	_check("every clump on the ground as the full sample has it", off == 0,
			"(%d clumps, worst %.3f m, %d more than 3 cm off)" % [clumps, worst, off])
	_check("faster than the full sample for every clump", cheap_ms < full_ms * 0.8,
			"(%.1f ms a tile, against %.1f)" % [cheap_ms / keys.size(), full_ms / keys.size()])
	print("grass ground: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(_fails)
	return true
