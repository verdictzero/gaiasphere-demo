extends SceneTree

# GRASS, CHEAPLY AND OFF THE SAND (Flora._place_grass). The grass is worked out
# on a lattice, a look at the field every 1.28 m, and each clump's height comes
# from the four points round it. Over stretches of the island (the wreck's
# meadow, by the wreck, out in the wood, round the mere's shore and down at the
# sea): every clump sits on the ground, a tile is quick to place, and no clump
# stands on a beach: not on the sea's sand, the mere's strand or the dunes.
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
	var flows: FlowTerrain = f.flows_for(isl)
	var glade := Flora.glade()
	var mids := [Vector2(glade.x, glade.y), flora._wreck, isl.center + Vector2(420.0, 60.0), isl.center + Vector2(-80.0, 520.0), isl.center + Vector2(-460.0, -300.0)]
	# Round the mere's outer shore, and out to the sea along four bearings.
	var mid: Vector2 = flows.lagoon_center()
	for i in 8:
		var th := TAU * float(i) / 8.0
		mids.append(mid + Vector2.from_angle(th) * (flows.lagoon_shores(th).y + 10.0))
	var extent := float(f.island_extent(isl))
	for i in 4:
		var dir := Vector2.from_angle(TAU * (float(i) + 0.3) / 4.0)
		var r := extent
		while r > 0.0 and not bool(f.sample(isl.center.x + dir.x * r, isl.center.y + dir.y * r).get("on_land", false)):
			r -= 10.0
		mids.append(isl.center + dir * (r - 25.0))
	var grass: Dictionary = {}
	for layer in flora._layers:
		if String(layer["name"]) == "grass":
			grass = layer
	var seen := {}
	var keys: Array[Vector2i] = []
	for at: Vector2 in mids:
		for kz in range(-4, 4):
			for kx in range(-4, 4):
				var key := Vector2i(floori(at.x / 10.0) + kx, floori(at.y / 10.0) + kz)
				if not seen.has(key):
					seen[key] = true
					keys.append(key)
	var t := Time.get_ticks_usec()
	var bufs := []
	for key in keys:
		bufs.append(flora._place_grass(f, grass, key)[0])
	var ms := (Time.get_ticks_usec() - t) / 1000.0 / keys.size()
	var clumps := 0
	var worst := 0.0
	var off := 0
	var on_sand := 0
	var on_strand := 0
	var in_dunes := 0
	var level := float(isl.base_y) + float(flows.lagoon_level())
	for buf: PackedFloat32Array in bufs:
		for k in range(0, buf.size(), Flora.STRIDE_CUSTOM):
			clumps += 1
			var x := buf[k + 3]
			var y := buf[k + 7] + 0.03
			var z := buf[k + 11]
			var s := f.sample(x, z)
			var err := absf(y - float(s["height"])) if bool(s.get("on_land", false)) else 9.0
			worst = maxf(worst, err)
			if err > 0.12:
				off += 1
			if (s.get("weights", Color(1, 0, 0, 0)) as Color).a > 0.5:
				on_sand += 1
			if float(s.get("flow_weight", 0.0)) > 0.1 and y < level + 1.8 and Vector2(x, z).distance_to(mid) < 420.0:
				on_strand += 1
			if flows.dune(x, z) > 0.35:
				in_dunes += 1
	_check("there is grass", clumps > 20000, "(%d clumps in %d tiles)" % [clumps, keys.size()])
	_check("every clump on the ground", off == 0, "(worst %.3f m off the field's own height, %d more than 12 cm)" % [worst, off])
	_check("none on the sea's sand", on_sand == 0, "(%d)" % on_sand)
	_check("none on the mere's strand", on_strand == 0, "(%d)" % on_strand)
	_check("none in the dunes", in_dunes == 0, "(%d)" % in_dunes)
	_check("a tile is quick to place", ms < 30.0, "(%.1f ms a tile)" % ms)
	print("grass ground: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(_fails)
	return true
