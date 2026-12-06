extends SceneTree

# WHERE THE CAVE'S WALLS ARE OPEN (no window: quick). The walls are one surface;
# an edge of it that only one face has is the rim of an opening. There should be
# one: the mouth. Every open edge is listed by where it is against the way in
# (metres in, aside, over the floor there, over the ground), so a hole in the
# wall, or a stretch of rim standing out of the ground, is found by number.
#
#   godot --headless --path . --script res://tests/PROBE_cave_seams.gd

func _initialize() -> void:
	var field: IslandField = (load("res://data/ISLANDFIELD_forest_003_r2.tres") as IslandField).duplicate(true)
	field.prepare()
	var path := field.cave_path()
	field.cave_system()
	var origin: Vector3 = (path["at"] as PackedVector3Array)[0]
	var made: Array = Cave._walls_kept(field, origin, 0.6, 0.55)
	var verts: PackedVector3Array = made[0]
	var idx: PackedInt32Array = made[1]
	print("seams: %d points, %d faces" % [verts.size(), idx.size() / 3])
	var uses := {}          # edge (low, high) -> [count, count the other way]
	for t in range(0, idx.size(), 3):
		for e in 3:
			var a := idx[t + e]
			var b := idx[t + (e + 1) % 3]
			var key := mini(a, b) * 4000000 + maxi(a, b)
			if not uses.has(key):
				uses[key] = [0, 0]
			uses[key][0 if a < b else 1] += 1
	var open: Array = []
	var odd := 0
	for key: int in uses:
		var u: Array = uses[key]
		if u[0] + u[1] == 1:
			open.append(key)
		elif u[0] != u[1]:
			odd += 1
	print("seams: %d open edges; %d edges whose faces are wound against each other or shared by more than two" % [open.size(), odd])
	var al: PackedFloat32Array = path["along"]
	var at: PackedVector3Array = path["at"]
	var under := float(path["under"])
	var rows := {}
	var far := 0
	for key: int in open:
		var a := verts[key / 4000000] + origin
		var b := verts[key % 4000000] + origin
		var m := (a + b) * 0.5
		var w := field.cave_where(m.x, m.z)
		if w.y < 0.0:
			far += 1
			continue
		var si := mini(int(w.y), al.size() - 2)
		var along := lerpf(al[si], al[si + 1], w.y - float(si))
		if along > under + 14.0 or w.x > 8.0:
			far += 1
			continue
		var f := Vector2((path["ahead"] as PackedVector2Array)[si])
		var side := signf(Vector2(m.x - at[si].x, m.z - at[si].z).dot(Vector2(-f.y, f.x)))
		var floor_y := lerpf(at[si].y, at[si + 1].y, w.y - float(si))
		var ground := field.height_at(m.x, m.z, -1e9)
		var row := "%5.1f" % (snappedf(along - under, 0.5))
		if not rows.has(row):
			rows[row] = []
		(rows[row] as Array).append("[aside %+.1f, %.1f up, %+.1f to the ground]" % [w.x * side, m.y - floor_y, m.y - ground])
	print("seams: %d open edges far from the mouth (holes in the walls, if any)" % far)
	var keys := rows.keys()
	keys.sort_custom(func(x: String, y: String) -> bool: return float(x) < float(y))
	for row: String in keys:
		print("seams: %s m past where it goes under: %s" % [row, " ".join(PackedStringArray(rows[row]))])
	quit(0)
