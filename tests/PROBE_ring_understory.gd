extends SceneTree

# HOW MUCH UNDERSTORY STANDS WHERE: round the sword stone's islet by distance
# from it, and in the wood at the island's edge (Flora.rim_of), squares of land,
# how many hold a modelled bush, and how many sprite plants.
#
#   godot --headless --path . --script res://tests/PROBE_ring_understory.gd

var _scene: Node


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _tally(f: IslandField, flora: Flora, square: Vector2i, into: Dictionary) -> void:
	var sp := 5.5
	var x := (float(square.x) + 0.5) * sp
	var z := (float(square.y) + 0.5) * sp
	var s := f.sample(x, z)
	if not bool(s.get("on_land", false)):
		return
	into["land"] = int(into.get("land", 0)) + 1
	into["forest"] = float(into.get("forest", 0.0)) + float(s.get("forest", 0.0))
	var surface := String(s.get("surface", ""))
	into[surface] = int(into.get(surface, 0)) + 1
	var got: Variant = Understory.site_of(f, square, sp, 0.5)
	if got != null:
		into["sited"] = int(into.get("sited", 0)) + 1
		var w: Vector3 = got[0]
		if not flora.bush_barred(f, w.x, w.z, float(got[1])):
			into["bush"] = int(into.get("bush", 0)) + 1
	for sprite: Array in Understory.sprites_of(f, square, sp, got):
		var at: Vector3 = sprite[0]
		var key := "sprite%d" % int(sprite[3])
		if flora.bush_barred(f, at.x, at.z, 1.2 if int(sprite[3]) == 0 else 0.5):
			key += "_barred"
		into[key] = int(into.get(key, 0)) + 1


func _process(_delta: float) -> bool:
	var flora := _scene.get_node("Flora") as Flora
	if not flora._prefilled:
		return false
	var f: IslandField = flora._field
	var mid := SwordStone.site(f)
	var flows: FlowTerrain = f.flows_for(f.island_in_cell(f.hub_cell()))
	print("ring: the mere's shores (inner, outer) ", flows.lagoon_shores(0.0), " level ", flows.lagoon_level(), " clearing ", flora._clearing)
	for bearing in 2:
		for i in 26:
			var at := mid + Vector2.from_angle(1.1 + 2.6 * float(bearing)) * (float(i) * 8.0)
			var s := f.sample(at.x, at.y)
			print("ring: line%d %3d m: h %.1f forest %.2f %s flow %.2f flat %.2f edge %.0f dune %.2f rim %.2f land %s" % [bearing, i * 8, float(s.get("height", 0.0)), float(s.get("forest", 0.0)),
					String(s.get("surface", "")), float(s.get("flow_weight", 0.0)), float(s.get("flatten", 0.0)), Flora.meadow_edge(at.x, at.y), flora.dune(at.x, at.y), Flora.rim_of(s), str(s.get("on_land", false))])
	var bins := {}
	for dz in range(-40, 41):
		for dx in range(-40, 41):
			var sq := Vector2i(int(floor(mid.x / 5.5)) + dx, int(floor(mid.y / 5.5)) + dz)
			var away := Vector2((float(sq.x) + 0.5) * 5.5, (float(sq.y) + 0.5) * 5.5).distance_to(mid)
			var bin := int(away / 15.0)
			if bin > 12:
				continue
			if not bins.has(bin):
				bins[bin] = {}
			_tally(f, flora, sq, bins[bin])
	for bin in 13:
		if bins.has(bin):
			print("ring: %3d-%3d m from the stone: %s" % [bin * 15, bin * 15 + 15, bins[bin]])
	# The wood at the edge: along eight bearings, every square from the middle out.
	var isl: IslandField.Island = f.island_in_cell(f.hub_cell())
	var rim := {}
	var inland := {}
	for i in 16:
		var dir := Vector2.from_angle(TAU * float(i) / 16.0)
		var r := 100.0
		while r < float(f.island_extent(isl)) + 50.0:
			var p := isl.center + dir * r
			var sq := Vector2i(int(floor(p.x / 5.5)), int(floor(p.y / 5.5)))
			var s := f.sample(p.x, p.y)
			_tally(f, flora, sq, rim if Flora.rim_of(s) > 0.5 else inland)
			r += 5.5
	print("ring: the wood at the edge: ", rim)
	print("ring: inland on the same lines: ", inland)
	quit(0)
	return true
