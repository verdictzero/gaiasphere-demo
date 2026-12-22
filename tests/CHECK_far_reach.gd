extends SceneTree

# A YOUNG FIR TOO SMALL TO BE SEEN IS NOT IN THE FAR BUFFERS. Three tiles of the
# young wood with one of every kind in each: one under the camera, one 300 m
# off, one a kilometre off. Packed for the far cards (Flora._repack_step), the
# first holds all eight kinds, the second only the kinds whose card is still
# drawn at that distance (Flora's `far_reach`), the third nothing.
#
#   godot --headless --path . --script res://tests/CHECK_far_reach.gd

func _initialize() -> void:
	var flora := Flora.new()
	flora.set_process(false)
	root.add_child(flora)
	flora._build_layers()
	var layer: Dictionary = {}
	for l in flora._layers:
		if String(l["name"]) == "young":
			layer = l
	var holder := Node3D.new()
	root.add_child(holder)
	layer["far"] = flora._far_instances(layer, holder)
	var kinds := (layer["kinds"] as Array).size()
	var reaches: PackedFloat32Array = layer["far_reach"]
	var tile := float(layer["tile"])
	var cache: Dictionary = layer["cache"]
	var tiles := [Vector2i(0, 0), Vector2i(10, 0), Vector2i(32, 0)]
	for key: Vector2i in tiles:
		var bufs: Array = []
		for k in kinds:
			var x := (float(key.x) + 0.5) * tile
			var z := (float(key.y) + 0.5) * tile
			# (k + 1 of kind k, so a kind is told by how many there are of it too.)
			var buf := PackedFloat32Array()
			for n in k + 1:
				buf.append_array([1, 0, 0, x + n * 0.5, 0, 1, 0, 0, 0, 0, 1, z])
			bufs.append(buf)
		cache[key] = bufs
	var at := Vector3(tile * 0.5, 1.7, tile * 0.5)
	flora._repack_far(layer, at, float(layer["radius"]))
	while layer.has("repack"):
		flora._repack_step(layer)
	# What came out, by tile (told by x) and kind (the card's custom data).
	var got := {}
	var draws := 0
	for slot in (layer["far"]["mms"] as Dictionary):
		var mm := ((layer["far"]["mms"] as Dictionary)[slot] as MultiMeshInstance3D).multimesh
		if mm.instance_count > 0:
			draws += 1
		var buf := mm.buffer
		for i in range(0, mm.instance_count * Flora.STRIDE_CUSTOM, Flora.STRIDE_CUSTOM):
			var key := Vector2i(int(floor(buf[i + 3] / tile)), int(floor(buf[i + 11] / tile)))
			var k := int(buf[i + 12] + 0.5)
			if not got.has(key):
				got[key] = {}
			got[key][k] = int(got[key].get(k, 0)) + 1
	var ok := true
	for key: Vector2i in tiles:
		var away := flora._tile_span(layer, key, at).x
		var want := {}
		for k in kinds:
			if reaches[k] + tile >= away:
				want[k] = k + 1
		var have: Dictionary = got.get(key, {})
		var same := have.size() == want.size()
		for k in want:
			same = same and int(have.get(k, 0)) == int(want[k])
		print("far reach: the tile %.0f m off holds kinds %s (should hold %s)" % [away, str(have.keys()), str(want.keys())])
		ok = ok and same
	ok = ok and (got.get(tiles[0], {}) as Dictionary).size() == kinds and not got.has(tiles[2]) \
			and (got.get(tiles[1], {}) as Dictionary).size() < kinds and (got.get(tiles[1], {}) as Dictionary).size() > 0
	print("far reach: %d draws; reaches %s" % [draws, str(reaches)])
	print("far reach: %s" % ("ok" if ok else "FAILED"))
	quit(0 if ok else 1)
