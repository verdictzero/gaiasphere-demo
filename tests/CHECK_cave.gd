extends SceneTree

# THE CAVE'S HOLLOW AND HOLE, in the terrain itself (no window: quick). The
# ground goes down to the cave's floor on the way in (the hollow: there IS
# ground on the ramp, and it is the cave's floor's height), the chunk the mouth
# is in is built at three levels of detail: at the mouth, in the headwall, there
# is no ground (no triangle of the surface, which is also the collision), past
# where the tunnel goes under there is, and so there is out to the side. The
# course itself: a floor that goes down, a roof under the ground from the
# covered point on, a chamber at the end wider than the tunnel.
#
#   godot --headless --path . --script res://tests/CHECK_cave.gd

const ChunkMesher := preload("res://scripts/world/SCRIPT_chunk_mesher.gd")

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("cave: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


## Is there a triangle of the chunk's surface over (x, z)?
func _covered(top: Array, pivot: Vector3, x: float, z: float) -> bool:
	var verts: PackedVector3Array = top[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = top[Mesh.ARRAY_INDEX]
	var p := Vector2(x - pivot.x, z - pivot.z)
	for t in range(0, idx.size(), 3):
		var a := Vector2(verts[idx[t]].x, verts[idx[t]].z)
		var b := Vector2(verts[idx[t + 1]].x, verts[idx[t + 1]].z)
		var c := Vector2(verts[idx[t + 2]].x, verts[idx[t + 2]].z)
		if Geometry2D.point_is_inside_triangle(p, a, b, c):
			return true
	return false


func _initialize() -> void:
	var field: IslandField = (load("res://data/ISLANDFIELD_forest_003_r2.tres") as IslandField).duplicate(true)
	field.prepare()
	var path := field.cave_path()
	_check("the island has a cave", not path.is_empty())
	if path.is_empty():
		quit(1)
		return
	var at: PackedVector3Array = path["at"]
	var tall: PackedFloat32Array = path["tall"]
	var wide: PackedFloat32Array = path["wide"]
	var along: PackedFloat32Array = path["along"]
	var n := at.size()
	_check("its floor goes down, the chamber at the end below the mouth", at[n - 1].y < at[5].y - 8.0, "(%.1f m)" % (at[5].y - at[n - 1].y))
	_check("the chamber is wider than the tunnel", Array(wide.slice(n - 16)).max() > wide[n / 2] * 1.8)
	var covered := -1
	var thin := 1e9
	var uncut: PackedFloat32Array = path["ground"]
	for i in n:
		var g := uncut[i]
		if covered < 0 and along[i] > 1.0 and at[i].y + tall[i] < g - 0.4:
			covered = i
		elif covered >= 0:
			thin = minf(thin, g - at[i].y - tall[i])
	_check("its roof goes under the ground, and stays under it to the end", covered > 0 and thin > 1.0,
			"(from %.0f m in; %.1f m of ground over it at least)" % [along[maxi(covered, 0)], thin])
	var isl: IslandField.Island = field.island_in_cell(field.hub_cell())
	var extent := field.island_extent(isl)
	var bx := isl.center.x - extent
	var bz := isl.center.y - extent
	var pivot := Vector3(isl.center.x, isl.base_y, isl.center.y)
	_check("the course knows where it goes under", is_equal_approx(float(path["under"]), along[maxi(covered, 0)]))
	# THE HOLLOW: on the ramp the ground is down at the cave's floor, well under
	# the uncut ground; 30 m off to the side it is as it was.
	var ramp := maxi(covered - 4, 3)
	var on_ramp := field.height_at(at[ramp].x, at[ramp].z)
	_check("on the ramp the ground is down at the cave's floor", absf(on_ramp - at[ramp].y) < 0.15 and uncut[ramp] - on_ramp > 1.0,
			"(%.2f off it; %.1f m under the uncut ground)" % [on_ramp - at[ramp].y, uncut[ramp] - on_ramp])
	var trench := at[maxi(covered - 1, 3)]
	var under := at[mini(covered + 10, n - 1)]
	var right := Vector3(-(path["ahead"] as PackedVector2Array)[3].y, 0, (path["ahead"] as PackedVector2Array)[3].x)
	var beside := trench + right * 9.0
	var ramp_at := at[ramp]
	var ci := int(floor((trench.x - bx) / 128.0))
	var cj := int(floor((trench.z - bz) / 128.0))
	for cells in [256, 64, 32]:
		var res: Dictionary = ChunkMesher.build(field, isl, bx, bz, ci, cj, 128.0, cells, pivot)
		var top: Array = res["top"]
		# (At 4 m a cell the mouth is smaller than a cell or two: only ever seen
		# from far off, and never the collision. Not held to it.)
		if cells >= 64:
			_check("%d cells: no ground at the mouth" % cells, not _covered(top, pivot, trench.x, trench.z))
		_check("%d cells: ground on the ramp" % cells, _covered(top, pivot, ramp_at.x, ramp_at.z))
		_check("%d cells: ground beside it" % cells, _covered(top, pivot, beside.x, beside.z))
		var ui := int(floor((under.x - bx) / 128.0))
		var uj := int(floor((under.z - bz) / 128.0))
		var res_u: Dictionary = res if ui == ci and uj == cj else ChunkMesher.build(field, isl, bx, bz, ui, uj, 128.0, cells, pivot)
		_check("%d cells: ground over the tunnel past where it goes under" % cells, _covered(res_u["top"], pivot, under.x, under.z))
	# THE SYSTEM past the way in: every passage's roof well under the ground,
	# every one of them met by another (no room nothing leads to), and its walls
	# meshed as one closed surface with faces enough.
	var sys := field.cave_system()
	_check("the cave is a system of passages", sys.size() >= 5, "(%d)" % sys.size())
	var total := 0.0
	for pi in range(1, sys.size()):
		var pas: Dictionary = sys[pi]
		var pat: PackedVector3Array = pas["at"]
		var ptall: PackedFloat32Array = pas["tall"]
		var least := 1e9
		for i in pat.size():
			least = minf(least, field.height_at(pat[i].x, pat[i].z, -1e9) - pat[i].y - ptall[i])
			if i > 0:
				total += pat[i].distance_to(pat[i - 1])
		var met := false
		for pj in sys.size():
			if pj == pi:
				continue
			var oat: PackedVector3Array = sys[pj]["at"]
			var ow: PackedFloat32Array = sys[pj]["wide"]
			for k in oat.size():
				if oat[k].distance_to(pat[0]) < ow[k] + 2.0:
					met = true
					break
		_check("the %s: under the ground all its way, and it starts in another passage" % pas["name"], least > 3.0 and met,
				"(%.1f m of ground over it at least)" % least)
	var t0 := Time.get_ticks_msec()
	var walls: Array = Cave._walls(field, at[0], 0.6, 0.55)
	_check("its walls are meshed", (walls[0] as PackedVector3Array).size() > 5000 and (walls[1] as PackedInt32Array).size() > 30000,
			"(%d points, %d faces, %.0f m of passage past the way in, %d ms)" % [(walls[0] as PackedVector3Array).size(), (walls[1] as PackedInt32Array).size() / 3, total, Time.get_ticks_msec() - t0])
	print("cave: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit()
