extends SceneTree

# THE OBELISKS ON THE GROUND, AND THE WAY TO THE HENGE. No stone floats: every
# one touches the ground, a fallen one at both its ends, and none is buried past
# its middle. The cobbled way runs on from the mere's beaches into the wood at
# both ends, with its spires along all of it.
#
#   godot --headless --path . --script res://tests/CHECK_obelisks_ground.gd

var _scene: Node
var _fails := 0
var _n := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("obelisks: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_delta: float) -> bool:
	_n += 1
	if _n < 3:
		return false
	var ob := _scene.get_node("Obelisks") as Obelisks
	var world := _scene.get_node("GaiaSphere")
	var f: IslandField = world.call(&"get_field")
	var isl: IslandField.Island = f.island_in_cell(f.hub_cell())
	var flows: FlowTerrain = f.flows_for(isl)
	var floating := 0
	var one_end := 0
	var buried := 0
	var worst := 0.0
	for stone: Dictionary in ob.stones:
		var at: Transform3D = stone["at"]
		var box: AABB = ob.get("_boxes")[stone["kind"]]
		# The gap under each of its eight corners; and under each end's four.
		var low := 1e9
		var ends := [1e9, 1e9]
		for k in 8:
			var c := at * (box.position + box.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1))
			var gap := c.y - f.height_at(c.x, c.z, 0.0)
			low = minf(low, gap)
			ends[(k >> 1) & 1] = minf(ends[(k >> 1) & 1], gap)
		var up := at.basis.y.normalized().y
		var fallen := up < 0.5
		var mid := at * box.get_center()
		var mid_gap := mid.y - f.height_at(mid.x, mid.z, 0.0)
		var bad := ""
		if low > 0.05:
			floating += 1
			bad = "floats %.2f m clear" % low
		elif fallen and maxf(ends[0], ends[1]) > 0.35:
			one_end += 1
			bad = "one end %.2f m in the air" % maxf(ends[0], ends[1])
		elif mid_gap < (-0.2 if fallen else -box.size.y * at.basis.get_scale().x * 0.15):
			buried += 1
			bad = "its middle %.2f m under" % -mid_gap
		worst = maxf(worst, maxf(low, maxf(ends[0], ends[1]) if fallen else low))
		if bad != "":
			print("obelisks:      %s %s at (%.0f, %.0f), leaning %.0f deg: %s" % [stone["of"], stone["kind"], mid.x, mid.z, rad_to_deg(acos(clampf(up, -1, 1))), bad])
	_check("%d stones: none floats clear of the ground" % ob.stones.size(), floating == 0, "(%d)" % floating)
	_check("a fallen stone lies on the ground at both ends", one_end == 0, "(%d)" % one_end)
	_check("none is buried past its middle", buried == 0, "(%d)" % buried)
	# THE WAY: where its ends are, against the water's edge.
	var ends: PackedVector2Array = flows.causeway_ends()
	var c: Vector2 = flows.lagoon_center()
	var dir := (ends[1] - ends[0]).normalized()
	var th := dir.angle()
	var sh := flows.lagoon_shores(th)
	var inner := (ends[0] - c).dot(dir)
	var outer := (ends[1] - c).dot(dir)
	print("obelisks: (the mere's shores on the way: %.0f and %.0f m from its middle; the way runs %.0f to %.0f; dunes to %.0f back)" % [sh.x, sh.y, inner, outer, FlowTerrain.DUNE_TO])
	_check("the way runs past the outer beach and the dunes into the wood", outer > sh.y + FlowTerrain.DUNE_TO + 15.0, "(%.0f m past the water)" % (outer - sh.y))
	_check("and past the islet's beach to the henge's glade", inner < sh.x - 25.0 or inner < 24.0, "(%.0f m in from the water, %.0f from the middle)" % [sh.x - inner, inner])
	var flora := _scene.get_node("Flora") as Flora
	_check("nothing may grow on its new lengths", flora.call(&"_on_path", ends[1].x - dir.x * 2.0, ends[1].y - dir.y * 2.0, 0.0) and flora.call(&"_on_path", ends[0].x + dir.x * 2.0, ends[0].y + dir.y * 2.0, 0.0))
	print("obelisks: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
