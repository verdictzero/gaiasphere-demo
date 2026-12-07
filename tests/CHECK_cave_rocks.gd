extends SceneTree

# THE ROCK STOOD IN THE CAVE IS IN ITS ROCK (the user: "we've still got some
# stray rock shards standing alone / not touching a wall / floating in the
# caves"). Every cliff model stood in the cave (SCRIPT_cave's `_furnish`) is
# asked where its own corners are in the cave's shape (every passage together,
# the sum the walls are made by): a good part of each must be in the wall, the
# roof or the floor, deeper than the walls' own roughness. None may stand free.
#
#   godot --headless --path . --script res://tests/CHECK_cave_rocks.gd

class World extends Node:
	var field: IslandField
	func get_field() -> IslandField:
		return field

var _cave: Cave
var _field: IslandField
var _frames := 0
var _ok := false


func _initialize() -> void:
	_field = (load("res://data/ISLANDFIELD_forest_003_r2.tres") as IslandField).duplicate(true)
	_field.prepare()
	var world := World.new()
	world.name = "World"
	world.field = _field
	root.add_child(world)
	_cave = Cave.new()
	_cave.world_path = ^"../World"
	var from := Time.get_ticks_msec()
	root.add_child(_cave)
	print("cave rocks: stood in %d ms (with the mouth's own)" % (Time.get_ticks_msec() - from))


func _rock_at(p: Vector3, sys: Array) -> float:
	var best := 9.0
	for pas: Dictionary in sys:
		var at: PackedVector3Array = pas["at"]
		var wide: PackedFloat32Array = pas["wide"]
		var tall: PackedFloat32Array = pas["tall"]
		for i in at.size() - 1:
			var a := at[i]
			if absf(a.x - p.x) > 30.0 or absf(a.z - p.z) > 30.0:
				continue
			var ab := at[i + 1] - a
			var t := clampf(((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / maxf(ab.x * ab.x + ab.z * ab.z, 1e-6), 0.0, 1.0)
			var half := lerpf(wide[i], wide[i + 1], t)
			var high := lerpf(tall[i], tall[i + 1], t)
			if half < 0.05 or high < 0.05:
				continue            # (a passage pinched shut: no air, and no sum to do)
			var cy := a.y + ab.y * t
			var dx := p.x - a.x - ab.x * t
			var dz := p.z - a.z - ab.z * t
			var ry := high * 0.55
			var dy := (p.y - cy - high * 0.45) / ry
			best = minf(best, maxf((sqrt((dx * dx + dz * dz) / (half * half) + dy * dy) - 1.0) * minf(half, ry), cy - p.y))
	return best


## What a stood thing is, for the eye: its size, and how far its top and its
## foot are from the floor of the passage step nearest it.
func _what(cs: CollisionShape3D, sys: Array) -> String:
	var pts := (cs.shape as ConvexPolygonShape3D).points
	var box := AABB(_cave.position + cs.transform * pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(_cave.position + cs.transform * p)
	var c := box.get_center()
	var best := 1e9
	var floor_y := 0.0
	var room := Vector2.ZERO
	var off := 0.0
	for pas: Dictionary in sys:
		var at: PackedVector3Array = pas["at"]
		for i in at.size():
			var d := at[i].distance_to(c)
			if d < best:
				best = d
				floor_y = at[i].y
				room = Vector2((pas["wide"] as PackedFloat32Array)[i], (pas["tall"] as PackedFloat32Array)[i])
				off = Vector2(at[i].x - c.x, at[i].z - c.z).length()
	var deepest := -9.0
	for p in pts:
		deepest = maxf(deepest, _rock_at(_cave.position + cs.transform * p, sys))
	var over := c
	while over.y < c.y + 30.0 and _rock_at(over, sys) < 0.0:
		over.y += 0.1
	print("      deepest corner %.2f in the rock; the roof over its middle is %.1f over its top" % [deepest, over.y - box.end.y])
	return "%.1f x %.1f x %.1f, foot %.1f and top %.1f over the floor, %.1f m aside in a passage %.1f wide (half) and %.1f tall" % [
			box.size.x, box.size.y, box.size.z, box.position.y - floor_y, box.end.y - floor_y, off, room.x, room.y]


var _judged := false


func _process(_d: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	if _judged:
		# (Its walls are being made on a thread: it is waited for, or leaving hangs.)
		if _cave.built or _frames > 60000:
			quit(0 if _ok else 1)
			return true
		return false
	var body := _cave.get_node_or_null(^"FurnishSolid")
	if body == null:
		print("cave rocks: FAIL nothing was stood in the cave")
		quit(1)
		return true
	var sys := _field.cave_system()
	var free := 0
	var thin := 0
	var count := 0
	var least := 1.0
	for cs: CollisionShape3D in body.get_children():
		var hull := cs.shape as ConvexPolygonShape3D
		if hull == null:
			continue                # (a stalagmite's post)
		count += 1
		var pts := hull.points
		var inside := 0
		var asked := 0
		for k in range(0, pts.size(), maxi(pts.size() / 40, 1)):
			asked += 1
			if _rock_at(_cave.position + cs.transform * pts[k], sys) > 0.3:
				inside += 1
		var share := float(inside) / float(maxi(asked, 1))
		least = minf(least, share)
		if inside == 0:
			free += 1
			print("cave rocks:   free: %s" % _what(cs, sys))
		elif share < 0.15:
			thin += 1
			print("cave rocks:   barely in (%.0f%%): %s" % [share * 100.0, _what(cs, sys)])
	print("cave rocks: %s none of the %d stands free of the rock %s" % ["ok  " if free == 0 else "FAIL", count, "(%d do)" % free])
	print("cave rocks: %s each has a good part of itself in the rock (the least: %.0f%% of its corners; %d under 15%%)" % ["ok  " if thin == 0 else "FAIL", least * 100.0, thin])
	var ok := free == 0 and thin == 0 and count > 100
	print("cave rocks: %s" % ("ALL OK" if ok else "FAILED"))
	_ok = ok
	_judged = true
	return false
