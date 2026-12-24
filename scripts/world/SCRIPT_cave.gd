class_name Cave
extends Node3D
# THE CAVE (the user: "take a crack at making me a cave, so terrain hole + cave
# tunnel geometry, using cliff rocks and cliff(s) to mask entrance / gap between
# terrain and cave geometry"; and "look up best and existing terrain + cave best
# practices to make this happen").
#
# And then: "make cave entrances natural subtle transitions using cliff rocks to
# mask transition from terrain to cave, cliff rocks can be used to mask the
# ground using a steppingstone like effect, or if you can figure out an even
# better way to make a visually appealing transition, do that".
#
# HOW GAMES DO IT, and so how this does: a height field has one height a point
# and can hold no overhang, so a cave is never the terrain's. But everything UP
# TO the overhang can be: so THE GROUND ITSELF GOES DOWN TO THE MOUTH
# (`IslandField.cave_dell`): a hollow sunk into the slope, a ramp of bare earth
# between banks, ending at a headwall where the ground stands back up. Only the
# mouth in that headwall is CUT AWAY (Unity's terrain holes, Unreal's visibility
# layer, Terrain3D's hole bit: here `IslandField.cave_hole`, which the mesher
# reads cell by cell, so what is cut from the mesh is cut from the collision,
# at every level of detail). The cave is a SEPARATE MESH, a tube swept along a
# curve (`IslandField.cave_path`) and roughened with noise, facing in, with its
# own collision; it starts a little before the headwall, its floor lying on the
# ramp's, and the hole is SMALLER than it (`CAVE_HOLE_SHARE`): the ground runs
# on over the tube's wall, no gap to see into.
#
# THE JOIN IS UNDER ROCK, the way level artists do it, and every seam has its
# own: the mouth is FRAMED (a jamb block either side, a long lintel across
# them, a crown of bigger blocks and two of the old cliff kit above and behind:
# the outcrop the cave is in); the banks have OUTCROPS, thick by the mouth and
# petering out up the hollow; and where the ground's floor becomes the cave's
# there are STEPPING STONES, flat slabs sunk in the earth from out in the grass
# down the ramp and on into the dark, with rubble beside them: the eye follows
# the stones across the seam and never finds it. In the dark, the rock is drawn
# darker the further in (the tube's vertex colour; SHADER_cliff_rock's
# `cave_dark`), and a pale lamp or two hang in the chamber at its end.
#
# THE TUBE: a ring every metre along the course, each an arch with a flat floor
# (`_ring`), pushed in and out by 3D noise. Drawn with the cliff rocks' own
# material (the terrain's rock, strata and all), so it reads as the same stone
# as the rocks and the slopes round it; its floor is earth.

@export var world_path: NodePath
@export var rocks_path: NodePath
## The grid its walls are meshed on, metres a cell.
@export_range(0.3, 1.5) var cell_size := 0.6
## How far its walls are pushed in and out, metres.
@export var roughness := 0.55
## How dark the rock deep in is drawn (0: as outside).
@export_range(0.0, 1.0) var darkness := 0.15

const PIECE := 14.0
## Where a piece of the walls goes from one level of detail to the next, metres
## from its middle; past the last it is not drawn at all (it is underground: it
## is only ever seen from in the cave). And the overlap either side of each.
const LOD_AT := [0.0, 42.0, 95.0, 240.0]
const LOD_MARGIN := 0.0          # (no band between levels: a view arriving inside one found neither drawn)
## How far below the mouth's ground a floor begins to be wet gravel, and is all of it.
const LOW_FROM := 27.0
const LOW_FULL := 34.0
const BLOCK := "res://assets/cliff_block/cliff_block.glb"
## How far before where the tunnel goes under its walls begin (the middle of
## their rim), metres: the rock of the mouth stands there.
const RIM := 1.4
const KIT := "res://assets/cliff/%s/%s_lod%d.gltf"

var _world: Node
var _field: IslandField
var _rock_mat: Material
var _hulls := {}             # mesh -> ConvexPolygonShape3D
var _covered_from := 0.0     # how far in the roof first goes under the ground
var _thread: Thread
## Its walls are in (they are made on a thread: some seconds the first time).
var built := false
## THE SURFACE, NOT DRAWN FROM DEEP IN. Its rocks and plants reach down through
## the terrain's occluder, so nothing hid them from below (1.9 of the 2.5 million
## faces drawn in the Great Cavern, and as many again in the sun's shadows).
## More than `deep_under` metres below the mouth, in the cave, they are hidden.
## The ground itself stays: it is what keeps the sun out.
@export var surface_paths: Array[NodePath] = [^"../CliffRocks", ^"../Flora", ^"../Understory", ^"../BerryBushes", ^"../CloudSea"]
@export var deep_under := 11.5
var deep := false
## The eye is in the cave (any passage of it). SCRIPT_explorer.gd reads it: under
## the cloud sea's level in here is not having fallen off the island.
static var inside := false
var _gloom_to := 0.0
var _buried_to := 0.0
var _mouth_y := 0.0          # the first mouth's ground: depth is read from it
## THE DARK, BY DEPTH (the user: "make the caves have lighting again, but make
## them darker and darker as you descend"): how much of the sky's light is
## still there just inside, and how deep (metres under the first mouth) it is
## all but gone.
@export_range(0.0, 1.0) var gloom_top := 0.3
@export_range(0.0, 1.0) var gloom_bottom := 0.97
@export var gloom_deep := 160.0
## LAMPS along the passages, a pale cold glow every so many metres, each the
## fainter the deeper it is, and none past `gloom_deep`.
@export var lamp_every := 55.0
@export var lamp_energy := 2.4
@export var lamp_range := 16.0
var _hint: Label
var _tick := 0
var _box := AABB()           # the cliff block's
var _blocks: Array = []      # [Transform3D (world), ground kind, solid]


func _ready() -> void:
	_world = get_node_or_null(world_path)
	if _world == null or not _world.has_method(&"get_field"):
		return
	_field = _world.call(&"get_field")
	if _field == null or not _field.cave_enabled:
		return
	var path := _field.cave_path()
	if path.is_empty():
		return
	if _world.has_method(&"origin_offset"):
		position = -(_world.call(&"origin_offset") as Vector3)
	var rocks := get_node_or_null(rocks_path)
	_rock_mat = rocks.get(&"_material") as Material if rocks != null else null
	if _rock_mat == null:
		var plain := StandardMaterial3D.new()
		plain.albedo_color = Color(0.45, 0.43, 0.4)
		_rock_mat = plain
	_covered_from = float(path["under"])
	_field.cave_system()
	_thread = Thread.new()
	_thread.start(_build_walls.bind(_field.clone(), (path["at"] as PackedVector3Array)[0]))
	# (The rock round every mouth, and the lamps.)
	_mouth_y = float(path["mouth"])
	var ways := _field.cave_ways()
	for k in ways.size():
		_dress(ways[k], k)
		_gate(k)
	_lamps()
	_world_setup()
	add_to_group(&"usable")
	process_physics_priority = 50        # (after the player has moved: `_hold`)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_hint = Label.new()
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.66
	_hint.anchor_bottom = 0.7
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text = "IT IS DARK DOWN HERE   ·   %s: FLASHLIGHT" % ("D-PAD UP" if PadNav.present() else ("LIGHT" if DisplayServer.is_touchscreen_available() else "L"))
	_hint.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_hint.add_theme_font_size_override(&"font_size", 24)
	_hint.add_theme_color_override(&"font_color", Color(0.8, 0.95, 1.0))
	_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	_hint.add_theme_constant_override(&"outline_size", 6)
	_hint.visible = false
	layer.add_child(_hint)
	_ask = _hint.duplicate() as Label
	_ask.anchor_top = 0.58
	_ask.anchor_bottom = 0.62
	_ask.add_theme_font_size_override(&"font_size", 30)
	_ask.visible = false
	layer.add_child(_ask)
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_shade)


# ------------------------------------------------------------------ the rock it is in

const KX := 1
const KY := 1 << 21
const KZ := 1 << 42
const KOFF := 1 << 20


## THE CAVE'S WALLS, all its passages as ONE surface. Every passage is a volume
## (an arch on a flat floor, swept along its course); the air is all of them
## together, less the pillars; and the surface between air and rock is meshed
## from that (surface nets: a point in every cell of a grid the surface passes
## through, a quad across every grid edge that crosses it). So where passages
## meet, or a passage opens into a room, there is no join to make: it is one
## space. Returns [verts (relative to `origin`), indices, colours]. Slow (some
## seconds): run on a thread, and kept on disk after (`_walls_kept`).
static func _walls(field: IslandField, origin: Vector3, cell: float, roughness: float) -> Array:
	var sys := field.cave_system()
	var way_in: Dictionary = field.cave_path()
	var grid := {}                 # lattice point -> distance to the surface (under 0: air)
	var inv := 1.0 / cell
	var reach := cell * 2.5 + roughness
	for pas: Dictionary in sys:
		var at: PackedVector3Array = pas["at"]
		var wide: PackedFloat32Array = pas["wide"]
		var tall: PackedFloat32Array = pas["tall"]
		var i := 0
		while i < at.size() - 1:
			# (Two metres a piece in the wide rooms: their pieces lie over each other.)
			var j := mini(i + (2 if wide[i] > 4.0 else 1), at.size() - 1)
			var a := at[i] - origin
			var b := at[j] - origin
			var ab := b - a
			var ab2 := maxf(ab.length_squared(), 1e-6)
			var hw := maxf(wide[i], wide[j])
			var ht := maxf(tall[i], tall[j])
			var x0 := int(floor((minf(a.x, b.x) - hw - reach) * inv))
			var x1 := int(ceil((maxf(a.x, b.x) + hw + reach) * inv))
			var y0 := int(floor((minf(a.y, b.y) - reach) * inv))
			var y1 := int(ceil((maxf(a.y, b.y) + ht + reach) * inv))
			var z0 := int(floor((minf(a.z, b.z) - hw - reach) * inv))
			var z1 := int(ceil((maxf(a.z, b.z) + hw + reach) * inv))
			for iz in range(z0, z1 + 1):
				var pz := float(iz) * cell
				for ix in range(x0, x1 + 1):
					var px := float(ix) * cell
					# (Where it is along this piece: by XZ and the floor's own slope.)
					var t := clampf(((px - a.x) * ab.x + (pz - a.z) * ab.z) / maxf(ab.x * ab.x + ab.z * ab.z, 1e-6), 0.0, 1.0)
					var cx := a.x + ab.x * t
					var cz := a.z + ab.z * t
					var cy := a.y + ab.y * t
					var half := lerpf(wide[i], wide[j], t)
					var high := lerpf(tall[i], tall[j], t)
					var dh2 := (px - cx) * (px - cx) + (pz - cz) * (pz - cz)
					if dh2 > (half + reach) * (half + reach):
						continue
					var ry := high * 0.55
					var mid := cy + high * 0.45
					var small := minf(half, ry)
					var kxz := (KOFF + ix) + (KOFF + iz) * KZ
					for iy in range(y0, y1 + 1):
						var py := float(iy) * cell
						var dy := (py - mid) / ry
						var d := maxf((sqrt(dh2 / (half * half) + dy * dy) - 1.0) * small, cy - py)
						var key := kxz + (KOFF + iy) * KY
						if d < float(grid.get(key, 9.0)):
							grid[key] = d
			i = j
	# THE PILLARS, left standing: rock again within their girth (it waists a little).
	for pil: Array in IslandField.CAVE_PILLARS:
		var c := field.cave_point(pil[0], pil[1], 0.0) - origin
		var r := float(pil[2]) + reach
		for iz in range(int(floor((c.z - r) * inv)), int(ceil((c.z + r) * inv)) + 1):
			for ix in range(int(floor((c.x - r) * inv)), int(ceil((c.x + r) * inv)) + 1):
				var dist := Vector2(float(ix) * cell - c.x, float(iz) * cell - c.z).length()
				if dist > r:
					continue
				var kxz := (KOFF + ix) + (KOFF + iz) * KZ
				for iy in range(int(floor((c.y - 60.0) * inv)), int(ceil(c.y * inv))):
					var key := kxz + (KOFF + iy) * KY
					if grid.has(key):
						var girth := float(pil[2]) * (1.0 + 0.25 * sin(float(iy) * cell * 0.9 + float(pil[0])))
						grid[key] = maxf(float(grid[key]), girth - dist)
	# A POINT IN EVERY CELL THE SURFACE PASSES THROUGH: the mean of where it
	# crosses the cell's edges.
	var corner := [0, KX, KY, KX + KY, KZ, KX + KZ, KY + KZ, KX + KY + KZ]
	var cpos := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]
	var edges := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]
	var verts := PackedVector3Array()
	var vert_of := {}
	var vals := PackedFloat32Array()
	vals.resize(8)
	# (Every cell that touches a point of air: the lattice is only filled a
	# little way past the air, so a cell of the wall can have its own corner
	# outside it. Left out, such cells were holes in the wall.)
	var cells := {}
	for key: int in grid:
		if float(grid[key]) < 0.0:
			for c in 8:
				cells[key - int(corner[c])] = true
	for key: int in cells:
		var air := 0
		for c in 8:
			var v := float(grid.get(key + int(corner[c]), 9.0))
			vals[c] = v
			if v < 0.0:
				air += 1
		if air == 0 or air == 8:
			continue
		var sum := Vector3.ZERO
		var count := 0
		for e: Array in edges:
			var va := vals[e[0]]
			var vb := vals[e[1]]
			if (va < 0.0) != (vb < 0.0):
				sum += (cpos[e[0]] as Vector3).lerp(cpos[e[1]], va / (va - vb))
				count += 1
		var base := Vector3(float((key & (KY - 1)) - KOFF), float(((key >> 21) & (KY - 1)) - KOFF), float((key >> 42) - KOFF))
		vert_of[key] = verts.size()
		verts.append((base + sum / float(count)) * cell)
	# A QUAD ACROSS EVERY GRID EDGE THAT CROSSES IT, between the four cells round
	# that edge, turned to face the air.
	var idx := PackedInt32Array()
	var axes := [[KX, KY, KZ, Vector3(1, 0, 0)], [KY, KZ, KX, Vector3(0, 1, 0)], [KZ, KX, KY, Vector3(0, 0, 1)]]
	# (From every point of the lattice, and from the unfilled points just before a
	# point of air.)
	var froms := {}
	var turned := 0
	for key: int in grid:
		froms[key] = true
		if float(grid[key]) < 0.0:
			froms[key - KX] = true
			froms[key - KY] = true
			froms[key - KZ] = true
	for key: int in froms:
		var va := float(grid.get(key, 9.0))
		for ax: Array in axes:
			var vb := float(grid.get(key + int(ax[0]), 9.0))
			if (va < 0.0) == (vb < 0.0):
				continue
			var u: int = ax[1]
			var w: int = ax[2]
			var q := [key - u - w, key - w, key, key - u]
			if not (vert_of.has(q[0]) and vert_of.has(q[1]) and vert_of.has(q[2]) and vert_of.has(q[3])):
				continue
			var i0: int = vert_of[q[0]]
			var i1: int = vert_of[q[1]]
			var i2: int = vert_of[q[2]]
			var i3: int = vert_of[q[3]]
			var to_air: Vector3 = (ax[3] as Vector3) * (1.0 if vb < 0.0 else -1.0)
			# (The whole quad's way, by its diagonals: one corner of it can be
			# nearly flat on another, and its faces then faced the rock: holes.)
			var nrm := (verts[i2] - verts[i0]).cross(verts[i3] - verts[i1])
			if ((verts[i1] - verts[i0]).cross(verts[i2] - verts[i0]).dot(to_air) < 0.0) != (nrm.dot(to_air) < 0.0):
				turned += 1
			# (Godot's front face is clockwise: the normal of (a, b, c) counted
			# anticlockwise points AWAY from the side it is seen from.)
			if nrm.dot(to_air) < 0.0:
				idx.append_array([i0, i1, i2, i0, i2, i3])
			else:
				idx.append_array([i0, i2, i1, i0, i3, i2])
	if turned > 0:
		print("[cave] %d faces of its walls turned to face the air" % turned)
	# ROUGH WALLS: every point moved along the wall's own way by 3D noise, the
	# floors hardly. (The wall's way: the mean of its faces'.)
	var nrms: Array[Vector3] = []
	nrms.resize(verts.size())
	nrms.fill(Vector3.ZERO)
	for t in range(0, idx.size(), 3):
		var n := (verts[idx[t + 2]] - verts[idx[t]]).cross(verts[idx[t + 1]] - verts[idx[t]])
		nrms[idx[t]] += n
		nrms[idx[t + 1]] += n
		nrms[idx[t + 2]] += n
	var noise := FastNoiseLite.new()
	noise.seed = field.world_seed ^ 0xCA7E
	noise.frequency = 1.0 / 3.2
	noise.fractal_octaves = 3
	var cols := PackedColorArray()
	cols.resize(verts.size())
	# (Every way in has a mouth: where each goes under.)
	var ways := field.cave_ways()
	var mouths: Array[Vector3] = []
	for way: Dictionary in ways:
		mouths.append((way["at"] as PackedVector3Array)[IslandField.cave_step(way["along"], float(way["under"]))] - origin)
	var keep := PackedByteArray()
	keep.resize(verts.size())
	for v in verts.size():
		var n := nrms[v].normalized()
		var world := verts[v] + origin
		var flat := smoothstep(0.55, 0.9, n.y)
		verts[v] += n * noise.get_noise_3dv(world) * lerpf(roughness, 0.1, flat)
		# HOW FAR IN (the dark: 0 at the mouth, 1 from 9 m under on), and at the
		# mouth, what of it stands out in the open before the headwall: left out.
		var dark := 1.0
		keep[v] = 1
		var at_mouth := false
		for mouth: Vector3 in mouths:
			if Vector2(verts[v].x - mouth.x, verts[v].z - mouth.z).length_squared() < 30.0 * 30.0 and verts[v].y > mouth.y - 6.0 and verts[v].y < mouth.y + 12.0:
				at_mouth = true
		if at_mouth:
			var w := field.cave_where(world.x, world.z)
			if w.y >= 0.0:
				var way: Dictionary = ways[int(w.z)]
				var under := float(way["under"])
				var wall_from := under - IslandField.CAVE_HEADWALL
				var al: PackedFloat32Array = way["along"]
				var si := mini(int(w.y), al.size() - 2)
				var along := lerpf(al[si], al[si + 1], w.y - float(si))
				dark = smoothstep(-1.0, 9.0, along - under)
				if along < wall_from - 4.0 or (along < wall_from and world.y > field.height_at(world.x, world.z, -1e9) + 0.3):
					keep[v] = 0
		# (SHADER_cave's: g how LOW it is, the low rooms wet and gravelled; b how far in.)
		var low := smoothstep(LOW_FROM, LOW_FULL, float(way_in["mouth"]) - world.y)
		cols[v] = Color(1.0, low, dark, 1.0)
	var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		# (A face with ANY point left out goes. Kept, such faces were a lip of cave
		# wall half a metre high standing out of the ramp along both its sides,
		# and a rim of it standing out before the rock of the mouth: the user,
		# "a whole bunch of gaps around the cave entrance between the cave mesh
		# and the terrain mesh".)
		if keep[idx[t]] == 1 and keep[idx[t + 1]] == 1 and keep[idx[t + 2]] == 1:
			kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
	return [verts, kept, cols]


## The walls, from disk if these very ones were made before (by the course, the
## system and how they are meshed), made and kept if not.
static func _walls_kept(field: IslandField, origin: Vector3, cell: float, roughness: float) -> Array:
	var key := var_to_str([field.cave_at, field.cave_heading_deg, field.world_seed, IslandField.CAVE_COURSE, IslandField.CAVE_BORE,
			IslandField.CAVE_TALL, IslandField.CAVE_SYSTEM, IslandField.CAVE_PILLARS, IslandField.CAVE_DOORS, IslandField.CAVE_DOOR_COURSE,
			IslandField.CAVE_DOOR_BORE, IslandField.CAVE_DOOR_TALL, IslandField.CAVE_ROOMS, IslandField.CAVE_RUNS, cell, roughness, origin, LOW_FROM, LOW_FULL, 8]).md5_text()
	var file := "user://cave_%s.bin" % key
	if FileAccess.file_exists(file):
		var f := FileAccess.open(file, FileAccess.READ)
		var got: Variant = f.get_var() if f != null else null
		if got is Array and (got as Array).size() == 3:
			return got
	var made := _walls(field, origin, cell, roughness)
	var out := FileAccess.open(file, FileAccess.WRITE)
	if out != null:
		out.store_var(made)
	return made


## THE WALLS IN PIECES, each at three levels of detail (the user: "make sure
## cave sections have LODs"): [[middle (relative to `origin`), full mesh, a
## quarter of its faces, a fourteenth], ...]. A piece is what of the surface
## lies in a cube `PIECE` metres a side (so a light reaches the pieces near it:
## the renderer lights a mesh with only so many, and what is behind the camera
## or the rock is not drawn). The simplifier does not move a piece's border, so
## two pieces at different levels still meet.
static func _pieces(made: Array) -> Array:
	var verts: PackedVector3Array = made[0]
	var idx: PackedInt32Array = made[1]
	var cols: PackedColorArray = made[2]
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var n := (verts[idx[t + 2]] - verts[idx[t]]).cross(verts[idx[t + 1]] - verts[idx[t]])
		nrms[idx[t]] += n
		nrms[idx[t + 1]] += n
		nrms[idx[t + 2]] += n
	# (Plain arrays: a packed one taken out of a dictionary is a copy, and what
	# was added to it was lost: the first time, every piece was empty and the
	# cave had no walls to see, only to stand on.)
	var pieces := {}               # Vector3i -> Array of int
	for t in range(0, idx.size(), 3):
		var mid := (verts[idx[t]] + verts[idx[t + 1]] + verts[idx[t + 2]]) / 3.0
		var pk := Vector3i((mid / PIECE).floor())
		if not pieces.has(pk):
			pieces[pk] = []
		(pieces[pk] as Array).append_array([idx[t], idx[t + 1], idx[t + 2]])
	var out: Array = []
	for pk: Vector3i in pieces:
		var pidx: Array = pieces[pk]
		var middle := (Vector3(pk) + Vector3.ONE * 0.5) * PIECE
		var remap := {}
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var pc := PackedColorArray()
		var pi := PackedInt32Array()
		for i: int in pidx:
			if not remap.has(i):
				remap[i] = pv.size()
				pv.append(verts[i] - middle)
				pn.append(nrms[i].normalized())
				pc.append(cols[i])
			pi.append(remap[i])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pv
		arrays[Mesh.ARRAY_NORMAL] = pn
		arrays[Mesh.ARRAY_COLOR] = pc
		arrays[Mesh.ARRAY_INDEX] = pi
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var faces := pi.size() / 3
		# (A piece of a few faces, a corner of a cube the surface only clips, is
		# left as it is: there is nothing in it to take out.)
		var mid_mesh: ArrayMesh = MeshLods.reduced(mesh, faces / 4) if faces >= 96 else mesh
		var far_mesh: ArrayMesh = MeshLods.reduced(mesh, faces / 14) if faces >= 96 else mesh
		out.append([middle, mesh, mid_mesh, far_mesh])
	return out


## THE WALLS' MATERIAL: SHADER_cave (six surfaces from Poly Haven, laid on in
## world space and blended), with the cliff rocks' own large noise and
## brightness so it sits with the rock round the mouth.
func _wall_material() -> Material:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/SHADER_cave.gdshader")
	mat.set_shader_parameter(&"cave_albedo", load("res://textures/cave/cave_albedo.jpg"))
	mat.set_shader_parameter(&"cave_normal", load("res://textures/cave/cave_normal.jpg"))
	mat.set_shader_parameter(&"cave_dark", darkness)
	if _rock_mat is ShaderMaterial:
		# (Not the cliffs' tint or tile size: the cave's own textures are its own.)
		for p in ["macro_noise", "triplanar_sharpness"]:
			var v: Variant = (_rock_mat as ShaderMaterial).get_shader_parameter(p)
			if v != null:
				mat.set_shader_parameter(p, v)
	return mat


func _process(dt: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(dt)
	Hitch.add(&"Cave", hitch_from)


func _frame_job(dt: float) -> void:
	# THE DARK (the user: "deeper you go the darker it is ... i want the player
	# to have to use the flashlight"): the sky's light goes out as the eye goes
	# under (`_gloom_to`, below), over a moment, not at a step.
	if Enviro.gloom != _gloom_to:
		Enviro.gloom = move_toward(Enviro.gloom, _gloom_to, dt * 0.6)
	if Enviro.buried != _buried_to:
		Enviro.buried = move_toward(Enviro.buried, _buried_to, dt * 0.6)
	# (And in the dark with the torch off, how to light it is said.)
	if _hint != null:
		var eye := get_viewport().get_camera_3d()
		var torch := eye.get_node_or_null(^"Flashlight") as Light3D if eye != null else null
		_hint.visible = Enviro.gloom > 0.7 and torch != null and not torch.visible and not Inventory.menu_open and not TitleMenu.menu_open
	_ask_frame()
	_tick += 1
	if _tick % 10 != 0 or _field == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position - global_position
	# HOW FAR UNDER: the light starts to go where the roof closes over (a
	# mouth's own daylight reaches a little way in), and from there it is the
	# depth that takes it: dim near the top, darker each level down, and all
	# but black at the bottom.
	var cover := 0.0
	inside = _field.cave_inside(p.x, p.y, p.z, 1.5)
	if inside:
		cover = maxf(_field.height_at(p.x, p.z, p.y) - p.y, 0.0)
	_buried_to = smoothstep(3.0, 12.0, cover)
	_gloom_to = _buried_to * gloom_at(_mouth_y - p.y)
	if in_cave:
		# (All the dark there is, whatever the ground overhead: the island is not there.)
		_buried_to = 1.0
		_gloom_to = 1.0             # (wholly unlit: nothing of the sky's, at any depth)
	# IN THE OTHER WORLD THAN WHERE THEY ARE STOOD (a death, a save loaded, the
	# console): it is changed over to that one. (Flown out of the cave, through its
	# rock, too; but not flown into it: that is only looking.)
	var who := get_node_or_null(^"../Explorer")
	if who != null and (in_cave or not bool(who.get(&"flying"))):
		_astray = _astray + 1 if _in_the_cave(p) != in_cave else 0
		if _astray > 12 and _going < 0:
			_set_world(not in_cave)


## Whether `p` (the cave's own frame) is in the cave itself, past a way in's gates.
func _in_the_cave(p: Vector3) -> bool:
	if not _field.cave_inside(p.x, p.y, p.z, 8.0 if in_cave else 0.5):
		return false
	for gate: Dictionary in _gates:
		if _step_in(gate, p, 0, int(gate["stop"]) + 3, 2.5) >= 0:
			return false
	return true


# ------------------------------------------------------------------ a world of its own

## THE CAVE IS ITS OWN WORLD (the user: "lets also separate the caves into a
## distinct world. you can see the cave entrance (dark, no interior light) go in
## to that, and have it ask ENTER CAVE SYSTEM? and then you'll spawn in the cave
## a ways away from the entrance which will always be around a corner, this will
## also help with other island system not interfering with the cave etc").
##
## The tunnels are still where they were, under the island. But some way in from
## each mouth the way is shut by a black wall (`_gate`), and further on by
## another for who is inside. WHILE IN THE CAVE THE ISLAND IS OFF (`_set_world`):
## its ground, plants, rocks, clouds, beasts and watchers are neither drawn nor run.
##
## NEITHER WALL IS EVER SEEN, AND THE QUESTION COMES AT THE MOUTH (the user: "make
## sure the cave entrance isnt visible and his hidden around corners the player
## cant see, they should be prompted to enter the cave system much sooner"). It
## stood just past the first corner and was walked up to, and only there did it
## ask. Now ENTER CAVE SYSTEM? is asked from ASK_OUT before the roof closes over
## and all the way in from there; the passage can be walked down as far as its
## first corner (the STOP: `_hold`), from where it is seen going on round it; and
## the wall is a corner or more past that, where nothing the player can stand on
## has it in sight. The same coming out: the cave is walked back up to its own
## stop, asking LEAVE CAVE SYSTEM? the last ASK_IN of it, with its wall out of
## sight round the bends beyond. Yes fades to black and puts the player down past
## the other stop. (tests/CHECK_cave_gates.gd holds every way in to all of this.)
static var in_cave := false
## Each way in's gates, metres along its passage (`passage_in`): how far in the
## player walks from the island, where the black wall is that shuts it then;
## where the wall is that shuts it for who is in the cave, how far back up they
## walk, and where they are put down, coming in.
const GATES := [
	[21.0, 68.0, 18.0, 46.0, 55.0],
	[19.0, 62.0, 20.0, 60.0, 69.0],
	[18.0, 70.0, 20.0, 60.0, 69.0],
	[18.0, 66.0, 20.0, 60.0, 69.0],
	[18.0, 62.0, 20.0, 60.0, 69.0],
]
## How far before where the roof closes over the question is asked from, going
## in; and how far before the cave's own stop, coming out.
const ASK_OUT := 6.0
const ASK_IN := 6.0
## What of the island is put away while the player is in the cave: not drawn,
## and (but for the ground, which is still stood under) not run.
const ISLAND := ["GaiaSphere", "Flora", "CliffRocks", "Understory", "BerryBushes", "CloudSea", "FogPatches",
		"Causeway", "Obelisks", "Watchers", "CowHerds", "ForestMotes", "Wildfire", "CrashedShuttle", "LandingSpot"]
## One a way in: "at" and "ahead" (its passage, a step a metre), "wide", "tall";
## the steps "asks" (from where it asks), "stop", "out" (the outer wall's), "in"
## (the inner wall's), "back" (the cave's own stop); "box" round all between the
## stops; "shut_out" and "shut_in", the walls; and the places "mouth", "by" (an
## eye at the stop), "outer", "inner" (the walls' middles), "arrive", "leave".
var _gates: Array = []
var _ask: Label
var _shade: ColorRect
var _aimed := -1
var _going := -1             # the gate being gone through, while the screen is dark
var _astray := 0
var _put_away := {}          # node -> [was visible, its process mode]


## THE WHOLE PASSAGE from way in `k`'s mouth to its room (the first's is one
## course; a further one's course is cut short of its closed-off end and the run
## to its room follows): "at", "ahead", "wide", "tall", "along", "under".
static func passage_in(field: IslandField, k: int) -> Dictionary:
	var way: Dictionary = field.cave_ways()[k]
	var at := (way["at"] as PackedVector3Array).duplicate()
	var wide := (way["wide"] as PackedFloat32Array).duplicate()
	var tall := (way["tall"] as PackedFloat32Array).duplicate()
	var along := (way["along"] as PackedFloat32Array).duplicate()
	for pas: Dictionary in field.cave_system():
		if not String(pas["name"]).begins_with("way in %d - " % (k + 1)):
			continue
		var n0 := at.size() - 4
		for list: Variant in [at, wide, tall, along]:
			list.resize(n0)
		var on: PackedVector3Array = pas["at"]
		for i in on.size():
			along.append(along[along.size() - 1] + on[i].distance_to(at[at.size() - 1]))
			at.append(on[i])
			wide.append((pas["wide"] as PackedFloat32Array)[i])
			tall.append((pas["tall"] as PackedFloat32Array)[i])
	var ahead := PackedVector2Array()
	for i in at.size():
		var d := at[mini(i + 1, at.size() - 1)] - at[maxi(i - 1, 0)]
		ahead.append(Vector2(d.x, d.z).normalized())
	return {"at": at, "ahead": ahead, "wide": wide, "tall": tall, "along": along, "under": way["under"]}


## Way in `k`'s two black walls, how far the player walks to either side of
## them, and the two places they are put.
func _gate(k: int) -> void:
	var way := passage_in(_field, k)
	var at: PackedVector3Array = way["at"]
	var ahead: PackedVector2Array = way["ahead"]
	var along: PackedFloat32Array = way["along"]
	var wide: PackedFloat32Array = way["wide"]
	var tall: PackedFloat32Array = way["tall"]
	var set_at: Array = GATES[mini(k, GATES.size() - 1)]
	if along[along.size() - 1] < float(set_at[1]) + 2.0:
		push_warning("cave: way in %d is too short for its gates" % (k + 1))
		return
	var step := func(d: float) -> int:
		return clampi(IslandField.cave_step(along, d), 1, at.size() - 2)
	var under := float(way["under"])
	var im: int = step.call(under)
	var stop: int = step.call(float(set_at[0]))
	var i0: int = step.call(float(set_at[1]))
	var i1: int = step.call(float(set_at[2]))
	var back: int = step.call(float(set_at[3]))
	var ia: int = step.call(float(set_at[4]))
	var il: int = step.call(maxf(under - 5.0, 1.0))
	var box := AABB(at[stop], Vector3.ZERO)
	for i in range(stop, back + 1):
		box = box.expand(at[i])
	_gates.append({
		"at": at, "ahead": ahead, "wide": wide, "tall": tall,
		"asks": step.call(maxf(under - ASK_OUT, 0.0)), "stop": stop, "out": i0, "in": i1, "back": back,
		"asks_in": step.call(along[back] + ASK_IN), "box": box.grow(7.0),
		"shut_out": _wall(at[i0], ahead[i0], wide[i0], tall[i0]), "shut_in": _wall(at[i1], ahead[i1], wide[i1], tall[i1]),
		"mouth": at[im], "by": at[stop] + Vector3.UP * 1.6, "outer": at[i0] + Vector3.UP * 1.5, "inner": at[i1] + Vector3.UP * 1.5,
		"arrive": at[ia] + Vector3.UP * 0.3, "arrive_yaw": atan2(-ahead[ia].x, -ahead[ia].y),
		"leave": at[il] + Vector3.UP * 0.4, "leave_yaw": atan2(ahead[il].x, ahead[il].y),
	})


## The step of `gate`'s passage, of those from `from` to `to`, that `p` (the
## cave's own frame) is at, or -1 if it is not in the passage there. `spare`: how
## far past its walls' line counts.
static func _step_in(gate: Dictionary, p: Vector3, from: int, to: int, spare := 1.5) -> int:
	var at: PackedVector3Array = gate["at"]
	var best := 1e9
	var found := -1
	for i in range(maxi(from, 0), mini(to, at.size() - 1) + 1):
		var d := Vector2(p.x - at[i].x, p.z - at[i].z).length_squared()
		if d < best:
			best = d
			found = i
	if found < 0:
		return -1
	var reach := (gate["wide"] as PackedFloat32Array)[found] + spare
	var up := p.y - at[found].y
	return found if best < reach * reach and up > -2.0 and up < (gate["tall"] as PackedFloat32Array)[found] + 0.5 else -1


func _physics_process(_dt: float) -> void:
	_hold()


## AS FAR AS THE STOP AND NO FURTHER: who walks past it is stood back at it, and
## the wall beyond is never come in sight of. (No body across the way: a sword's
## stroke, a wall being built and a watcher's eye would all find one there with
## nothing to be seen. Flying, which goes through the rock, is let alone.)
func _hold() -> void:
	if _gates.is_empty() or _going >= 0:
		return
	var who := get_node_or_null(^"../Explorer") as CharacterBody3D
	if who == null or bool(who.get(&"flying")):
		return
	# (Driven in, it is the truck's nose that is stopped, and the truck.)
	var truck: RigidBody3D = null
	var nose := Vector3.ZERO
	if who.get(&"driving") != null:
		truck = (who.get(&"driving") as Object).get(&"body") as RigidBody3D
		if truck != null:
			nose = truck.linear_velocity.normalized() * 2.5 + truck.global_position - who.global_position
	var p := who.global_position + nose - global_position
	for gate: Dictionary in _gates:
		if not (gate["box"] as AABB).has_point(p):
			continue
		var stop: int = gate["stop"]
		var back: int = gate["back"]
		var i := _step_in(gate, p, stop - 2, back + 2)
		if i < 0:
			continue
		var mine := back if in_cave else stop
		var ahead := (gate["ahead"] as PackedVector2Array)[mine] * (-1.0 if in_cave else 1.0)
		var way := Vector3(ahead.x, 0.0, ahead.y)
		var foot := (gate["at"] as PackedVector3Array)[mine]
		var past := (p - foot).dot(way)
		var steps := (mine - i) if in_cave else (i - mine)
		if steps < 0 or (steps < 4 and past <= 0.0):
			continue
		var body: Node3D = truck if truck != null else who
		if steps < 4 and past < 3.0:
			body.global_position -= way * past
		else:
			# (Well past it, by whatever way: put back on the floor at it.)
			body.global_position = foot + global_position + Vector3.UP * (0.3 if truck == null else 1.5)
		var speed: StringName = &"linear_velocity" if truck != null else &"velocity"
		var v: Vector3 = body.get(speed)
		body.set(speed, v - way * maxf(v.dot(way), 0.0))
		return


## A black wall across the passage: nothing is seen past it, and nothing walks through.
func _wall(foot: Vector3, way: Vector2, wide: float, tall: float) -> StaticBody3D:
	# (Into the rock all round, but no further than it need: a passage doubling
	# back under itself had the edge of a bigger one stood out in it.)
	var size := Vector3(wide * 2.0 + 3.0, tall + 3.0, 0.5)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	black.disable_fog = true
	var box := BoxMesh.new()
	box.size = size
	box.material = black
	var body := StaticBody3D.new()
	body.position = foot + Vector3.UP * tall * 0.5
	body.rotation.y = atan2(way.x, way.y)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return body


## THE CAVE'S ROCK IS DRAWN ONLY IN THE CAVE, but for each way in from its mouth
## to its outer wall: from the island the rest was a hundred to two hundred
## thousand triangles a frame (tests/TIME_draws.gd) of rock under the ground.
func _by_mouth(box: AABB) -> bool:
	for gate: Dictionary in _gates:
		var at: PackedVector3Array = gate["at"]
		for i in int(gate["out"]) + 2:
			if box.grow((gate["wide"] as PackedFloat32Array)[i] + 1.5).has_point(at[i] + Vector3.UP * (gate["tall"] as PackedFloat32Array)[i] * 0.5):
				return true
	return false


## The walls and the rock that are there in this world, and not the other's.
func _walls_shown() -> void:
	for piece in get_children():
		if piece.has_meta(&"by_mouth"):
			(piece as Node3D).visible = in_cave or bool(piece.get_meta(&"by_mouth"))
	for gate: Dictionary in _gates:
		for end: String in ["shut_out", "shut_in"]:
			var there := in_cave == (end == "shut_in")
			var wall: StaticBody3D = gate[end]
			wall.visible = there
			wall.process_mode = Node.PROCESS_MODE_INHERIT if there else Node.PROCESS_MODE_DISABLED


func _world_setup() -> void:
	in_cave = false
	for lamp in get_children():
		if lamp is OmniLight3D:
			(lamp as OmniLight3D).visible = false
	_walls_shown()


## The island put away and the cave lit (`cave`), or the other way about.
func _set_world(cave: bool) -> void:
	if cave == in_cave:
		return
	in_cave = cave
	_astray = 0
	for lamp in get_children():
		if lamp is OmniLight3D:
			# (NO LAMPS: the user, "make cave wholly unlit, flashlight necessary".)
			(lamp as OmniLight3D).visible = false
	_walls_shown()
	var scene := get_parent()
	if cave:
		for name: String in ISLAND:
			var node := scene.get_node_or_null(name)
			if node == null:
				continue
			_put_away[node] = [node.get("visible"), node.process_mode]
			if node is Node3D:
				(node as Node3D).visible = false
			if name != "GaiaSphere":
				node.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		for node: Node in _put_away:
			if not is_instance_valid(node):
				continue
			if node is Node3D:
				(node as Node3D).visible = bool(_put_away[node][0])
			node.process_mode = _put_away[node][1]
		_put_away.clear()
		_buried_to = 0.0
		_gloom_to = 0.0


## The way in (or, in the cave, out) that is being gone along at `from`: in its
## hollow or its passage, from where it asks to its stop, and looking the way it goes.
func _gate_at(from: Vector3, dir: Vector3) -> int:
	var p := from - global_position
	var look := Vector2(dir.x, dir.z).normalized()
	for g in _gates.size():
		var gate: Dictionary = _gates[g]
		if p.distance_squared_to(gate["inner" if in_cave else "by"]) > 60.0 * 60.0:
			continue
		var i := _step_in(gate, p, int(gate["back"]) - 2, int(gate["asks_in"])) if in_cave \
				else _step_in(gate, p, int(gate["asks"]), int(gate["stop"]) + 2, 2.5)
		if i < 0:
			continue
		var at: PackedVector3Array = gate["at"]
		# (Not out past the end of the stretch, whose last step is the nearest from there.)
		var last: int = gate["asks_in"] if in_cave else gate["asks"]
		if i == last and Vector2(p.x - at[i].x, p.z - at[i].z).dot((gate["ahead"] as PackedVector2Array)[i]) * (1.0 if in_cave else -1.0) > 0.5:
			continue
		var to := at[i - 4] if in_cave else at[i + 4]
		if look.dot(Vector2(to.x - p.x, to.z - p.z).normalized()) > 0.45:
			return g
	return -1


## Whether something else is to be used here (a box, a door): it comes first.
func _other_use(from: Vector3, dir: Vector3) -> bool:
	for thing in get_tree().get_nodes_in_group(&"usable"):
		if thing != self and bool(thing.call(&"can_use", from, dir)):
			return true
	return false


func can_use(from: Vector3, dir: Vector3) -> bool:
	return _going < 0 and not UniTruck.driving and _gate_at(from, dir) >= 0


func use_label() -> String:
	return "LEAVE CAVE SYSTEM?" if in_cave else "ENTER CAVE SYSTEM?"


func try_use(from: Vector3, dir: Vector3) -> bool:
	if _going >= 0 or Inventory.menu_open or TitleMenu.menu_open:
		return false
	var i := _gate_at(from, dir)
	if i < 0 or UniTruck.driving or _other_use(from, dir):
		return false
	_going = i
	var tween := create_tween()
	tween.tween_property(_shade, "color:a", 1.0, 0.45)
	tween.tween_callback(_cross)
	tween.tween_interval(0.35)
	tween.tween_property(_shade, "color:a", 0.0, 0.7)
	tween.tween_callback(func() -> void: _going = -1)
	return true


## In the dark of the fade: the worlds are changed over and the player moved.
func _cross() -> void:
	var gate: Dictionary = _gates[_going]
	var entering := not in_cave
	_set_world(entering)
	var who := get_node_or_null(^"../Explorer") as CharacterBody3D
	if who == null:
		return
	who.global_position = global_position + (gate["arrive" if entering else "leave"] as Vector3)
	who.rotation.y = float(gate["arrive_yaw" if entering else "leave_yaw"])
	who.velocity = Vector3.ZERO
	Enviro.gloom = 1.0 if entering else 0.0
	Enviro.buried = 1.0 if entering else 0.0


## The question, all the way from where it is first asked to the stop.
func _ask_frame() -> void:
	if _ask == null:
		return
	var cam := get_viewport().get_camera_3d()
	var shown := cam != null and not Inventory.menu_open and not TitleMenu.menu_open \
			and can_use(cam.global_position, -cam.global_basis.z) and not _other_use(cam.global_position, -cam.global_basis.z)
	_ask.visible = shown
	if shown:
		_ask.text = "%s   ·   %s: YES" % [use_label(),
				"RT" if PadNav.present() else ("USE" if DisplayServer.is_touchscreen_available() else "CLICK")]


## How dark it is in the cave at `depth` metres under the first mouth.
func gloom_at(depth: float) -> float:
	return lerpf(gloom_top, gloom_bottom, smoothstep(0.0, gloom_deep, depth))


## THE LAMPS: along every passage, one each `lamp_every` metres, up near the
## roof, fainter the deeper (none where the dark is to be whole).
func _lamps() -> void:
	var n := 0
	for pas: Dictionary in _field.cave_system():
		var at: PackedVector3Array = pas["at"]
		var tall: PackedFloat32Array = pas["tall"]
		var gone := 0.0
		var next := lamp_every * 0.5
		for i in range(1, at.size()):
			gone += at[i].distance_to(at[i - 1])
			if gone < next:
				continue
			next += lamp_every
			var depth := _mouth_y - at[i].y
			var dim := 1.0 - smoothstep(0.0, gloom_deep, depth)
			if dim < 0.08 or tall[i] < 1.5:
				continue
			var lamp := OmniLight3D.new()
			lamp.name = "CaveLamp%d" % n
			lamp.light_color = Color(0.62, 0.78, 1.0)
			lamp.light_energy = lamp_energy * dim
			lamp.omni_range = lamp_range
			lamp.omni_attenuation = 1.2
			lamp.shadow_enabled = false
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = 70.0
			lamp.distance_fade_length = 20.0
			lamp.position = at[i] + Vector3.UP * tall[i] * 0.7
			lamp.set_meta(&"depth", depth)
			lamp.add_to_group(LightCuller.FADE)      # (put out behind the rock, over a moment)
			add_child(lamp)
			n += 1


func _build_walls(field: IslandField, origin: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	var made := _walls_kept(field, origin, cell_size, roughness)
	var pieces := _pieces(made)
	_walls_in.call_deferred(made, pieces, origin, Time.get_ticks_msec() - t0)


## The walls made: drawn (each piece's three levels, handed over by distance,
## and none at all from far off) and solid.
func _walls_in(made: Array, pieces: Array, origin: Vector3, took: int) -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	var verts: PackedVector3Array = made[0]
	var idx: PackedInt32Array = made[1]
	var mat := _wall_material()
	var drawn := [0, 0, 0]
	for piece: Array in pieces:
		for level in 3:
			var mesh: ArrayMesh = piece[1 + level]
			if level > 0 and mesh == piece[level]:
				continue           # (too few faces to take any out: the level before serves)
			drawn[level] += mesh.surface_get_array_index_len(0) / 3
			var mmi := MeshInstance3D.new()
			mmi.name = "Walls_%d_%d" % [get_child_count(), level]
			mmi.mesh = mesh
			mmi.material_override = mat
			mmi.position = origin + (piece[0] as Vector3)
			# (Its last level is whichever is the last it has.)
			var last: bool = level == 2 or piece[2 + level] == mesh
			mmi.visibility_range_begin = LOD_AT[level]
			mmi.visibility_range_end = LOD_AT[3] if last else LOD_AT[level + 1]
			mmi.visibility_range_begin_margin = 0.0 if level == 0 else LOD_MARGIN
			mmi.visibility_range_end_margin = LOD_MARGIN
			mmi.set_meta(&"cave_level", level)
			# (From the island only the rock by a mouth is ever seen: `_walls_shown`.)
			var bounds := mesh.get_aabb()
			bounds.position += mmi.position
			var by_mouth := _by_mouth(bounds)
			mmi.set_meta(&"by_mouth", by_mouth)
			mmi.visible = in_cave or by_mouth
			# (And what is seen from the island casts no shadow: the sun does not
			# reach it, and it was a quarter of a million triangles in its maps.)
			#
			# AND ONLY THE FINE LEVEL EVER CASTS ONE (the user: "there are unseen
			# shadow casters all over the cave system"). A level out of its range
			# is not drawn but was still put in the torch's shadow map, so the
			# coarse walls, which cut the passage's corners, stood unseen in the
			# beam and blacked out half of what it lit (tests/PROBE_cave_shadows.gd).
			if by_mouth or level > 0:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
	# SOLID: its own faces, both sides (nothing falls out through a back face).
	var faces := PackedVector3Array()
	faces.resize(idx.size())
	for i in idx.size():
		faces[i] = verts[idx[i]]
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "WallsSolid"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.position = origin
	add_child(body)
	built = true
	print("[cave] its walls: %d faces in %d pieces (%d and %d at the further levels), %d ms" % [drawn[0], pieces.size(), drawn[1], drawn[2], took])


func _exit_tree() -> void:
	Enviro.gloom = 0.0
	Enviro.buried = 0.0
	inside = false
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


# ------------------------------------------------------------------ the rock

## A rock of `mesh` stood at `t` (world, the field's frame), drawn and solid.
func _rock(mesh: Mesh, t: Transform3D, ground: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(t.basis, Vector3.ZERO))
	mm.set_instance_custom_data(0, ground)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _rock_mat
	mmi.position = t.origin
	mmi.visibility_range_end = 1500.0
	add_child(mmi)
	if not _hulls.has(mesh):
		_hulls[mesh] = mesh.create_convex_shape(true, true)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = _hulls[mesh]
	cs.transform = Transform3D(t.basis, Vector3.ZERO)
	body.add_child(cs)
	body.position = t.origin
	add_child(body)


func _ground_kind(x: float, z: float) -> Color:
	var s := _field.sample(x, z)
	var w: Color = s.get("weights", Color(1, 0, 0, 0))
	return Color(float(s.get("forest", 0.0)), w.r, w.g, w.a)


## The step of the course `d` metres in.
static func _step_at(along: PackedFloat32Array, d: float) -> int:
	var i := 0
	while i < along.size() - 1 and along[i] < d:
		i += 1
	return i


## Where the ground is under `w` (XZ), or `fallback`.
func _ground(w: Vector2, fallback: float) -> float:
	return _field.height_at(w.x, w.y, fallback)


## A cliff block of `scale`, turned `yaw` and leant by `lean`, its TOP at `top`
## (or with `from_foot`, its foot at `top`), over `w` (XZ). Kept for `_blocks_out`.
func _block(w: Vector3, y: float, scale: Vector3, yaw: float, lean: Basis, solid: bool, from_foot := false) -> void:
	var b := (lean * Basis(Vector3.UP, yaw)).scaled_local(scale)
	var edge := _box.position.y if from_foot else _box.end.y
	_blocks.append([Transform3D(b, Vector3(w.x, y - edge * scale.y, w.z)), _ground_kind(w.x, w.z), solid])


## All the blocks kept by `_block`, drawn as one MultiMesh; the solid ones solid.
const ROCKS_NEAR := 55.0


func _blocks_out(mesh: Mesh, origin: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = _blocks.size()
	var hull := mesh.create_convex_shape(true, true)
	var body := StaticBody3D.new()
	body.name = "RocksSolid"
	body.position = origin
	for i in _blocks.size():
		var t: Transform3D = _blocks[i][0]
		t.origin -= origin
		mm.set_instance_transform(i, t)
		mm.set_instance_custom_data(i, _blocks[i][1])
		if bool(_blocks[i][2]):
			var cs := CollisionShape3D.new()
			cs.shape = hull
			cs.transform = t
			body.add_child(cs)
	# TWO LEVELS: the rock as it is within ROCKS_NEAR of the mouth, casting
	# shadows; past that a couple of hundred triangles each and none. (As one
	# level at any distance, each mouth was a hundred thousand triangles seen
	# and several times that in the sun's shadow maps: tests/TIME_draws.gd.)
	var far_mm := mm.duplicate() as MultiMesh
	far_mm.mesh = MeshLods.reduced(mesh as ArrayMesh, 220)
	# (And the near ones' shadows are cast by the simple rock, drawn for its
	# shadow only: the whole rock in the sun's maps was 220,000 triangles.)
	for level in 3:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = ["Rocks", "RocksFar", "RocksShade"][level]
		mmi.multimesh = mm if level == 0 else far_mm
		mmi.material_override = _rock_mat
		mmi.position = origin
		mmi.visibility_range_begin = ROCKS_NEAR if level == 1 else 0.0
		mmi.visibility_range_end = 1500.0 if level == 1 else ROCKS_NEAR
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if level == 2 \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	add_child(body)


## THE ROCK ROUND THE MOUTH (see the top of the file): the frame, the crown and
## the cliff behind it, the outcrops on the hollow's banks, the stepping stones
## and their rubble. Every one turned and sized its own way (seeded: the same
## each time).
func _dress(path: Dictionary, which := 0) -> void:
	var at: PackedVector3Array = path["at"]
	var way: PackedVector2Array = path["ahead"]
	var wide: PackedFloat32Array = path["wide"]
	var tall: PackedFloat32Array = path["tall"]
	var along: PackedFloat32Array = path["along"]
	var rng := RandomNumberGenerator.new()
	rng.seed = _field.world_seed ^ (0xCA7E5 + which * 7919)
	var block := Flora._mesh_of(BLOCK) as ArrayMesh
	var near := MeshLods.reduced(block, 1500)
	_box = near.get_aabb()
	_blocks.clear()
	var under := float(path["under"])
	var wall_from := under - IslandField.CAVE_HEADWALL
	var u := _step_at(along, under)
	var right := Vector3(-way[u].y, 0.0, way[u].x)
	var ahead := Vector3(way[u].x, 0.0, way[u].y)
	var floor_u := at[u].y
	var roof := floor_u + tall[u]
	var across := atan2(-right.z, right.x)      # a block's long side across the way
	var lean := func(by: float) -> Basis:
		return Basis(Vector3(1, 0, 0), rng.randf_range(-by, by)) * Basis(Vector3(0, 0, 1), rng.randf_range(-by, by))
	# THE FRAME. A jamb either side, standing from under the floor to over the
	# roof, its inner face at the tunnel's wall; and a long lintel across them.
	# THEY STAND ON THE CAVE'S OWN RIM (`RIM` metres before where it goes under:
	# the cave's walls begin there, PROBE_cave_seams.gd), so its edge is inside
	# them: stood further in, a metre of the cave's wall stood out in front of
	# them with nothing round it. Their inner faces a little inside the tunnel's
	# wall, which wanders in and out of its line.
	for side: float in [-1.0, 1.0]:
		var sc := Vector3(rng.randf_range(0.5, 0.62), rng.randf_range(0.66, 0.78), rng.randf_range(0.5, 0.62))
		var w := at[u] + right * side * (wide[u] * 0.8 + _box.size.x * sc.x * 0.5) - ahead * (RIM + rng.randf_range(-0.2, 0.2))
		_block(w, floor_u - 1.0, sc, across + rng.randf_range(-0.2, 0.2) + (PI if side > 0.0 else 0.0), lean.call(0.07), true, true)
	var lsc := Vector3(rng.randf_range(1.15, 1.3), rng.randf_range(0.3, 0.36), rng.randf_range(0.55, 0.65))
	_block(at[u] - ahead * RIM + right * rng.randf_range(-0.4, 0.4), roof - 0.55, lsc, across + rng.randf_range(-0.12, 0.12), lean.call(0.05), true, true)
	# AND A SHOULDER in each top corner, lying aslant between the jamb and the
	# lintel over the arch's curve: the corner of the frame is square and the
	# cave's arch is round, and between the two the rim showed against the sky.
	for side: float in [-1.0, 1.0]:
		var ssc := Vector3(2.4, 1.5, 2.8) / _box.size * rng.randf_range(0.95, 1.15)
		var w := at[u] + right * side * wide[u] * 0.86 - ahead * (RIM + rng.randf_range(-0.2, 0.2))
		var slant := Basis(ahead, side * rng.randf_range(0.6, 0.8))
		_block(w, floor_u + tall[u] * 0.66, ssc, across, slant, true, true)
	# AND A FOOT ROCK inside each jamb, squat, sunk in the floor just behind it:
	# down there the cave's wall bellies out wider than the jamb's inner face and
	# starts a little further in, and a sliver of the world's underside showed
	# between the two from the grass outside. (Its own dice: the rest lie as before.)
	var foot_rng := RandomNumberGenerator.new()
	foot_rng.seed = _field.world_seed ^ (0xF007 + which * 104729)
	for side: float in [-1.0, 1.0]:
		var fsc := Vector3(1.5, 2.7, 2.6) / _box.size * foot_rng.randf_range(0.95, 1.12)
		var w := at[u] + right * side * (wide[u] * 0.64 + 0.75) - ahead * (RIM - 0.9 + foot_rng.randf_range(-0.15, 0.15))
		_block(w, floor_u - 0.6, fsc, across + foot_rng.randf_range(-0.15, 0.15), Basis(ahead, -side * foot_rng.randf_range(0.05, 0.16)), true, true)
	# And a THRESHOLD SLAB before each foot rock, flat, a hand over the ground:
	# the near corner of the cut in the ground lies there, and showed as a black
	# patch in the leaves with a chink of the underside beside it. (Not solid:
	# the ground under it is.)
	for side: float in [-1.0, 1.0]:
		var tsc := Vector3(1.9, 0.6, 1.9) / _box.size * foot_rng.randf_range(0.95, 1.1)
		var w := at[u] + right * side * 2.1 - ahead * (RIM + 1.1 + foot_rng.randf_range(-0.1, 0.1))
		_block(w, _ground(Vector2(w.x, w.z), floor_u) + 0.2, tsc, foot_rng.randf() * TAU, Basis.IDENTITY, false)
	# And a CAP behind the lintel, lying in the headwall over the far edge of the
	# cut: that edge runs cell by cell, askew to the way in, and from above its
	# steps were a row of dark teeth between the lintel and the crown.
	for k in 2:
		var csc := Vector3(rng.randf_range(1.0, 1.15), rng.randf_range(0.3, 0.36), rng.randf_range(0.5, 0.6))
		_block(at[u] + ahead * (1.0 + 1.5 * float(k)) + right * rng.randf_range(-0.5, 0.5), roof - 0.1 + 1.1 * float(k), csc,
				across + rng.randf_range(-0.2, 0.2), lean.call(0.06), true, true)
	# THE CROWN: bigger blocks over and behind the lintel, sat into the ground
	# over the roof, and shoulders out to either side on the headwall.
	for s: float in [-1.1, 0.05, 1.2]:
		var size := rng.randf_range(0.9, 1.2)
		var w := at[u] + right * (s * wide[u] * rng.randf_range(0.95, 1.15)) + ahead * rng.randf_range(1.8, 3.6)
		var g := maxf(_ground(Vector2(w.x, w.z), roof), roof + 0.2)
		_block(w, g - 1.2 * size, Vector3(size, size * rng.randf_range(0.7, 1.0), size), rng.randf() * TAU, lean.call(0.12), true, true)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var size := rng.randf_range(0.5, 0.8) * (1.0 - 0.25 * float(k))
			var w := at[u] + right * side * (wide[u] + 3.2 + 3.0 * float(k) + rng.randf_range(-0.6, 0.6)) - ahead * rng.randf_range(-0.5, 1.6 + 1.5 * float(k))
			var g := _ground(Vector2(w.x, w.z), roof)
			_block(w, g - _box.size.y * size * rng.randf_range(0.3, 0.42), Vector3(size * rng.randf_range(0.9, 1.25), size * rng.randf_range(0.6, 0.9), size), rng.randf() * TAU, lean.call(0.2), true, true)
	# THE BANKS' OUTCROPS: thick and big by the headwall, fewer and smaller up
	# the hollow, none in a row; some with a smaller one beside.
	for side: float in [-1.0, 1.0]:
		var d := rng.randf_range(-2.5, -0.5)
		while d < wall_from:
			var share := clampf(d / maxf(wall_from, 1.0), 0.0, 1.0)      # 0 at the top of the hollow, 1 by the headwall
			var i := _step_at(along, d)
			var r := Vector3(-way[i].y, 0.0, way[i].x)
			var f := Vector3(way[i].x, 0.0, way[i].y)
			var deep := maxf((path["ground"] as PackedFloat32Array)[i] - at[i].y, 0.0)
			var bank := IslandField.CAVE_BANK.x + IslandField.CAVE_BANK.y * deep
			for k in (2 if rng.randf() < 0.4 else 1):
				var size := rng.randf_range(0.22, 0.4) * lerpf(0.8, 1.6, share) * (1.0 if k == 0 else rng.randf_range(0.4, 0.65))
				var w := at[i] + r * side * (wide[i] * 0.85 + bank * rng.randf_range(0.12, 0.75) + _box.size.x * size * 0.3) + f * rng.randf_range(-0.8, 0.8)
				var g := _ground(Vector2(w.x, w.z), at[i].y)
				_block(w, g - _box.size.y * size * rng.randf_range(0.28, 0.45), Vector3(size * rng.randf_range(0.85, 1.3), size * rng.randf_range(0.45, 0.85), size * rng.randf_range(0.85, 1.3)),
						rng.randf() * TAU, lean.call(0.3), true, true)
			d += rng.randf_range(1.6, 3.4) * lerpf(1.5, 0.75, share)
	# THE STEPPING STONES: flat slabs sunk in the floor, from out in the grass
	# before the hollow, down its ramp, over where the ground's floor becomes the
	# cave's and on into the dark; laid to the floor's own slope, to one side and
	# the other. (Not solid: they are a hand proud of the floor, which is.) And
	# rubble beside them, thickest at the mouth.
	var d := rng.randf_range(-8.0, -7.0)
	var hand := 1.0
	var floor_at := func(dd: float, off: Vector3) -> float:
		var i := _step_at(along, dd)
		var p := at[i] + off
		return _ground(Vector2(p.x, p.z), at[i].y) if dd < wall_from - 0.5 else at[i].y
	while d < under + 7.0:
		var i := _step_at(along, d)
		var r := Vector3(-way[i].y, 0.0, way[i].x)
		var f := Vector3(way[i].x, 0.0, way[i].y)
		var off := r * (hand * rng.randf_range(0.35, 1.0)) + (at[0] - f * (along[0] - d) - at[i] if d < along[0] else Vector3.ZERO)
		off.y = 0.0
		var sc := Vector3(rng.randf_range(0.26, 0.46), rng.randf_range(0.07, 0.1), rng.randf_range(0.26, 0.46))
		if d < 0.0:
			sc *= Vector3(0.8, 1.0, 0.8)
		var y0: float = floor_at.call(d, off)
		var rise: float = (float(floor_at.call(d + 1.0, off)) - float(floor_at.call(d - 1.0, off))) * 0.5
		var tilt := Basis(Quaternion(Vector3.UP, (Vector3.UP - f * clampf(rise, -0.6, 0.6)).normalized()))
		_block(at[i] + off, y0 + rng.randf_range(0.07, 0.15), sc, rng.randf() * TAU, tilt * (lean.call(0.04) as Basis), false)
		# (Rubble by it: more of it the nearer the mouth.)
		var near_mouth := 1.0 - clampf(absf(d - wall_from) / 9.0, 0.0, 1.0)
		for k in int(round(rng.randf_range(0.0, 1.4) + 2.2 * near_mouth)):
			var size := rng.randf_range(0.05, 0.13)
			var ro := r * rng.randf_range(-1.0, 1.0) * (wide[i] * 0.8 + (2.5 if d < wall_from else -0.4)) + f * rng.randf_range(-1.0, 1.0) + Vector3(off.x, 0.0, off.z) * (1.0 if d < along[0] else 0.0)
			var ry: float = floor_at.call(d, ro)
			_block(at[i] + ro, ry - _box.size.y * size * rng.randf_range(0.3, 0.5), Vector3(size * rng.randf_range(0.8, 1.4), size * rng.randf_range(0.5, 1.0), size * rng.randf_range(0.8, 1.4)),
					rng.randf() * TAU, lean.call(0.4), false, true)
		hand = -hand
		d += rng.randf_range(1.5, 2.3)
	_blocks_out(near, at[u])
	var count := _blocks.size()
	# AND BEHIND IT, THE CLIFF: a buttress either side, turned to face out of the cave.
	var kit_names := ["cliff_buttress_a", "cliff_buttress_b"]
	for side: float in [-1.0, 1.0]:
		var name_of: String = kit_names[0 if side < 0.0 else 1]
		var kit := Flora._mesh_of(KIT % [name_of, name_of, 0]) as ArrayMesh
		if kit == null:
			continue
		var kb := kit.get_aabb()
		var scale := rng.randf_range(0.42, 0.52)
		var w := at[u] + right * side * (wide[u] + rng.randf_range(1.5, 3.0)) + ahead * rng.randf_range(6.5, 8.5)
		var g := _ground(Vector2(w.x, w.z), roof)
		var face := Basis.looking_at(-ahead, Vector3.UP) * Basis(Vector3.UP, side * 0.5 + rng.randf_range(-0.2, 0.2))
		var b := face.scaled(Vector3.ONE * scale)
		_rock(kit, Transform3D(b, Vector3(w.x, g - kb.position.y * scale - kb.size.y * scale * 0.45, w.z)), _ground_kind(w.x, w.z))
		count += 1
	print("[cave] way in %d: %d m of tunnel, under the ground from %.0f m in; %d rocks round its mouth" % [which + 1, int(along[along.size() - 1] - along[0]), under, count])


## NOTHING STANDS IN THE CAVE (the user: "rework caves, don touch the
## enterances, but remove rocks and stalagmites/tites and use the new texture
## set"): the cliff models once stood in its walls, hung from its roof and stood
## on its floor, and the dripstone made here, are gone. Its walls, ceilings and
## floors are the user's textures (SHADER_cave); its mouths keep their rock (`_dress`).


## The cave's course and how far in it is covered (for tests).
func covered_from() -> float:
	return _covered_from
