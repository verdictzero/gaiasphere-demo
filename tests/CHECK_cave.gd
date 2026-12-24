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


func _mouth(field: IslandField, isl: IslandField.Island, k: int, bx: float, bz: float, pivot: Vector3) -> void:
	var way: Dictionary = field.cave_ways()[k]
	var at: PackedVector3Array = way["at"]
	var uncut: PackedFloat32Array = way["ground"]
	var n := at.size()
	var covered := IslandField.cave_step(way["along"], float(way["under"]))
	var name := "way in %d" % (k + 1)
	var ramp := maxi(covered - 4, 3)
	var on_ramp := field.height_at(at[ramp].x, at[ramp].z)
	_check("%s: on the ramp the ground is down at the cave's floor" % name, absf(on_ramp - at[ramp].y) < 0.15 and uncut[ramp] - on_ramp > 0.5,
			"(%.2f off it; %.1f m under the uncut ground)" % [on_ramp - at[ramp].y, uncut[ramp] - on_ramp])
	var trench := at[maxi(covered - 1, 3)]
	var under := at[mini(covered + 10, n - 1)]
	var right := Vector3(-(way["ahead"] as PackedVector2Array)[3].y, 0, (way["ahead"] as PackedVector2Array)[3].x)
	var beside := trench + right * 9.0
	var made := {}
	for cells in [256, 64, 32]:
		var over := func(p: Vector3) -> bool:
			var ci := int(floor((p.x - bx) / 128.0))
			var cj := int(floor((p.z - bz) / 128.0))
			var key := Vector3i(ci, cj, cells)
			if not made.has(key):
				made[key] = ChunkMesher.build(field, isl, bx, bz, ci, cj, 128.0, cells, pivot)
			return _covered(made[key]["top"], pivot, p.x, p.z)
		# (At 4 m a cell the mouth is smaller than a cell or two: only ever seen
		# from far off, and never the collision. Not held to it.)
		if cells >= 64:
			_check("%s, %d cells: no ground at the mouth" % [name, cells], not over.call(trench))
		_check("%s, %d cells: ground on the ramp" % [name, cells], over.call(at[ramp]))
		_check("%s, %d cells: ground beside it" % [name, cells], over.call(beside))
		_check("%s, %d cells: ground over the tunnel past where it goes under" % [name, cells], over.call(under))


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
	# EVERY WAY IN's hollow and hole. (Only the first's was looked at once, and the
	# other four were shut by the ground.) On the ramp the ground is down at the
	# cave's floor, under the uncut ground (by less where the hollow is
	# short); at the mouth there is none, and
	# there is again to the side and over the tunnel further in.
	for k in field.cave_ways().size():
		_mouth(field, isl, k, bx, bz, pivot)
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
		# (A further way in comes down from the open: CHECK_cave_deep.gd is its check.)
		if (sys[pi] as Dictionary).has("under"):
			continue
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
	# IN PIECES, AT THREE LEVELS: every piece has faces, all the faces are in a
	# piece, and each further level has fewer.
	var pieces: Array = Cave._pieces(walls)
	var count := [0, 0, 0]
	var empty := 0
	for piece: Array in pieces:
		for level in 3:
			var n_faces := (piece[1 + level] as ArrayMesh).surface_get_array_index_len(0) / 3
			count[level] += n_faces
			if n_faces == 0 or (piece[1 + level] as ArrayMesh).surface_get_array_len(0) == 0:
				empty += 1
	_check("the walls are in pieces, none of them empty, with every face", pieces.size() > 20 and empty == 0 and count[0] == (walls[1] as PackedInt32Array).size() / 3,
			"(%d pieces)" % pieces.size())
	_check("each piece at three levels of detail, fewer faces each", count[1] < count[0] * 0.45 and count[2] < count[1] * 0.6,
			"(%d, %d and %d faces)" % count)
	# THE OCCLUDER (the coarse ground under the ground). Every step of every
	# passage is under a square of it that is either LEFT OUT (the way in, near
	# the surface: it would cut through the tunnel) or wholly OVER the roof (from
	# in there the surface is behind it, and from the surface the cave is). The
	# mouth is under a hole; the deep rooms are all under whole squares.
	var occ_grid := 32.0
	var extent_o := float(field.island_extent(isl))
	var over_least := 1e9
	var holes := {}
	var deep_in_hole := 0
	for pi in sys.size():
		var pat: PackedVector3Array = sys[pi]["at"]
		var ptall: PackedFloat32Array = sys[pi]["tall"]
		for i in range(0, pat.size(), 2):
			var gx := floorf((pat[i].x + extent_o) / occ_grid) * occ_grid - extent_o
			var gz := floorf((pat[i].z + extent_o) / occ_grid) * occ_grid - extent_o
			if TerrainOccluders.left_out(field, gx, gz, occ_grid):
				holes[Vector2(gx, gz)] = true
				deep_in_hole += 1 if not (sys[pi] as Dictionary).has("under") else 0
				continue
			for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
				over_least = minf(over_least, TerrainOccluders.point_height(field, gx + c.x * occ_grid, gz + c.y * occ_grid, occ_grid, 1.5) - pat[i].y - ptall[i])
	_check("the occluder is whole over the roof of all the cave but its way in", over_least > 1.0, "(%.1f m over a roof at least)" % over_least)
	var mgx := floorf((at[covered].x + extent_o) / occ_grid) * occ_grid - extent_o
	var mgz := floorf((at[covered].z + extent_o) / occ_grid) * occ_grid - extent_o
	_check("... with a hole in it over the mouth, a few squares", TerrainOccluders.left_out(field, mgx, mgz, occ_grid) and holes.size() <= 9 * field.cave_ways().size(),
			"(%d squares left out; %d steps of the deep passages under them)" % [holes.size(), deep_in_hole])
	print("cave: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit()
