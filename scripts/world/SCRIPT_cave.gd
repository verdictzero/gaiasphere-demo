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
	_furnish()
	_lamps()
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
		for p in ["macro_noise", "brightness", "rock_tint", "rock_size", "triplanar_sharpness"]:
			var v: Variant = (_rock_mat as ShaderMaterial).get_shader_parameter(p)
			if v != null:
				mat.set_shader_parameter(p, v)
	return mat


func _process(dt: float) -> void:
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
	var now := cover > deep_under
	if now == deep:
		return
	deep = now
	for np in surface_paths:
		var n := get_node_or_null(np) as Node3D
		if n != null:
			n.visible = not deep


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
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Rocks"
	mmi.multimesh = mm
	mmi.material_override = _rock_mat
	mmi.position = origin
	mmi.visibility_range_end = 1500.0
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


## THE CLIFF MODELS IN THE CAVE (the user: "start peppering my cliff models with
## the right textures inside the caves for more structural variety on the walls
## ... I just want wall structural variety and maybe use some of the cliff
## models as obstructing visual interest building stuff as well inside the
## caves"). Along every passage, past the way in's own dressing:
##   IN THE WALLS   the block, buttresses, slabs and pillars sunk into one wall
##                  or the other so a part stands out of it: ribs, bulges,
##                  half columns, each its own size and turn;
##   OVERHEAD       shelves and fangs hung from the roof, clear of a head;
##   IN THE WAY     in the rooms, blocks and slabs stood on the floor off to
##                  the sides of the way through, to be walked round and seen past.
## NOTHING COMES WITHIN `FURNISH_CLEAR` METRES OF ANY PASSAGE'S MIDDLE below
## head height (so every passage, and every junction, stays open: a rock that
## would is pushed back into the wall, or left out). Drawn with the cave's own
## textures (SHADER_cave's `placed`), darker and wetter by where each stands;
## solid; in batches by kind and stretch of passage, so the lamps reach them
## and what is round the bend is not drawn.
const FURNISH_CLEAR := 1.25
## How much of a column's height is under the floor (its narrow end).
const COLUMN_SUNK := 0.24
const FURNISH_KIT := ["cliff_buttress_a", "cliff_buttress_b", "cliff_slab_a", "cliff_pillar_a", "cliff_pillar_b", "cliff_shelf_a", "cliff_fang_a", "cliff_fang_b"]
var furnished := 0
var dripstones := 0


func _furnish() -> void:
	var sys := _field.cave_system()
	if sys.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = _field.world_seed ^ 0xF0221
	# The models: the block first, then the kit; each taken down to a few hundred faces.
	var meshes: Array = []
	var block := Flora._mesh_of(BLOCK) as ArrayMesh
	if block != null:
		meshes.append(MeshLods.reduced(block, 700))
	for name_of: String in FURNISH_KIT:
		var kit := Flora._mesh_of(KIT % [name_of, name_of, 0]) as ArrayMesh
		meshes.append(MeshLods.reduced(kit, 600) if kit != null else null)
	if meshes.is_empty() or meshes[0] == null:
		return
	var mouth_y := _field.cave_point(0.0, 0.0, 0.0).y
	var batches := {}            # [kind, passage, stretch] -> [[Transform3D, Color], ...]
	var solid: Array = []        # [kind, Transform3D]
	# How near a point comes to any passage's middle, flat, among the steps whose
	# floor is within reach of it up and down.
	var clear_of := func(p: Vector3, foot: float, top: float) -> float:
		var best := 1e9
		for pas: Dictionary in sys:
			var at: PackedVector3Array = pas["at"]
			for i in at.size():
				if top < at[i].y + 0.2 or foot > at[i].y + 2.3:
					continue
				best = minf(best, Vector2(at[i].x - p.x, at[i].z - p.z).length())
		return best
	# WHERE THE ROCK REALLY IS (the user: "we've still got some stray rock shards
	# standing alone / not touching a wall / floating in the caves"). A thing was
	# stood by its own passage's width and height at its own step, as if that
	# passage were alone: but passages run into each other, into rooms, over and
	# under each other, and the wall, the roof or the floor it was stood against
	# was then not there. So the cave's own shape is asked (the same sum the
	# walls are made by, `_walls`, before their roughness): every piece of every
	# passage, and how far a point is into the rock (under 0: in the air).
	var pieces_all: Array = []
	for pas: Dictionary in sys:
		var at: PackedVector3Array = pas["at"]
		var wide: PackedFloat32Array = pas["wide"]
		var tall: PackedFloat32Array = pas["tall"]
		for i in at.size() - 1:
			pieces_all.append([at[i], at[i + 1] - at[i], wide[i], wide[i + 1], tall[i], tall[i + 1]])
	# (The pieces near a place: only they are asked.)
	var pieces_by := func(p: Vector3, within: float) -> Array:
		var near: Array = []
		for s: Array in pieces_all:
			var a: Vector3 = s[0]
			if absf(a.x - p.x) < within + float(s[2]) and absf(a.z - p.z) < within + float(s[2]) and absf(a.y - p.y) < 45.0:
				near.append(s)
		return near
	var rock_at := func(p: Vector3, segs: Array) -> float:
		var best := 9.0
		for s: Array in segs:
			var a: Vector3 = s[0]
			var ab: Vector3 = s[1]
			var t := clampf(((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / maxf(ab.x * ab.x + ab.z * ab.z, 1e-6), 0.0, 1.0)
			var half := lerpf(s[2], s[3], t)
			var high := lerpf(s[4], s[5], t)
			if half < 0.05 or high < 0.05:
				continue            # (a passage pinched shut: no air, and no sum to do)
			var cy := a.y + ab.y * t
			var dx := p.x - a.x - ab.x * t
			var dz := p.z - a.z - ab.z * t
			var ry := high * 0.55
			var dy := (p.y - cy - high * 0.45) / ry
			best = minf(best, maxf((sqrt((dx * dx + dz * dz) / (half * half) + dy * dy) - 1.0) * minf(half, ry), cy - p.y))
		return best
	# How far from a point in the air, one way, to the rock (under 0: the point is
	# in the rock already, or there is none that way within `far`).
	var to_rock := func(p: Vector3, dir: Vector3, far: float, segs: Array) -> float:
		if float(rock_at.call(p, segs)) >= 0.0:
			return -1.0
		var d := 0.0
		while d < far:
			d += 0.5
			if float(rock_at.call(p + dir * d, segs)) >= 0.0:
				var lo := d - 0.5
				var hi := d
				for k in 4:
					var mid := (lo + hi) * 0.5
					if float(rock_at.call(p + dir * mid, segs)) >= 0.0:
						hi = mid
					else:
						lo = mid
				return hi
		return -1.0
	var left_out := 0
	var corners := {}            # kind -> the corners of its solid shape
	for n in sys.size():
		var pas: Dictionary = sys[n]
		var at: PackedVector3Array = pas["at"]
		var wide: PackedFloat32Array = pas["wide"]
		var tall: PackedFloat32Array = pas["tall"]
		var along: PackedFloat32Array = pas["along"]
		var gone := 0.0
		var next := rng.randf_range(1.0, 3.0)
		for i in range(1, at.size() - 1):
			gone += at[i].distance_to(at[i - 1])
			if pas.has("under") and along[i] < float(pas["under"]) + 9.0:
				continue                    # (a mouth has its own rock)
			if gone < next:
				continue
			var room := wide[i] > 4.0
			# (Thicker in the rooms: there is more wall, and more to stand rock in.)
			next = gone + rng.randf_range(1.6, 3.4) * (0.6 if room else 1.0)
			var f := (at[i + 1] - at[i - 1])
			f.y = 0.0
			f = f.normalized()
			var r := Vector3(-f.z, 0.0, f.x)
			var half := wide[i]
			var high := tall[i]
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var roll := rng.randf()
			var segs: Array = pieces_by.call(at[i], 14.0)
			var kind := 0
			var t := Transform3D()
			var foot := 0.0
			var top := 0.0
			var flat := 0.0              # its reach from its middle, flat
			if roll < 0.2 and high > 3.0:
				# OVERHEAD: a shelf or a fang hung from the roof (a fang point down).
				kind = 1 + [5, 6, 7][rng.randi() % 3]
				var mesh: ArrayMesh = meshes[kind]
				if mesh == null:
					continue
				var box := mesh.get_aabb()
				var fang := kind >= 7
				var want := high * rng.randf_range(0.28, 0.5) * (1.0 if fang else 0.6)
				var sc := want / box.size.y
				sc = minf(sc, half * rng.randf_range(0.9, 1.5) / maxf(box.size.x, box.size.z))
				var b := Basis(Vector3.UP, rng.randf() * TAU)
				if fang:
					# (As it is made: its broad root up, in the roof, its point down. It
					# was turned over once, and hung by its tip.)
					b = b * Basis(Vector3(1, 0, 0), rng.randf_range(-0.25, 0.25))
				var stretch := rng.randf_range(0.9, 1.3)
				b = b.scaled_local(Vector3(sc, sc * stretch, sc))
				var c := at[i] + r * side * half * rng.randf_range(0.0, 0.75) + f * rng.randf_range(-0.5, 0.5)
				# ITS ROOT IN THE ROOF THAT IS THERE: the roof is found over its middle
				# and over its root's four sides, and its top is put over the highest
				# of them, so no side of its root shows under the roof.
				var reach := maxf(box.size.x, box.size.z) * sc * 0.3
				var roof_y := -INF
				for off: Vector3 in [Vector3.ZERO, r * reach, -r * reach, f * reach, -f * reach]:
					var from := Vector3(c.x + off.x, at[i].y + 1.0, c.z + off.z)
					var up: float = to_rock.call(from, Vector3.UP, 40.0, segs)
					if up >= 0.0:
						roof_y = maxf(roof_y, from.y + up)
				if roof_y == -INF:
					left_out += 1
					continue
				var long := box.size.y * sc * stretch
				top = roof_y + 0.5 + long * 0.12
				foot = top - long
				c.y = (top + foot) * 0.5
				if foot < at[i].y + 2.35:
					continue                # (not over a head)
				# (And its top is IN rock: not up a chimney over its middle, with roof
				# only to its sides; not through a thin floor into the passage above.)
				if float(rock_at.call(Vector3(c.x, top - 0.1, c.z), segs)) < 0.3:
					left_out += 1
					continue
				t = Transform3D(b, c - b * box.get_center())
			elif room and roll < 0.42:
				# IN THE WAY: a block or a slab stood on the room's floor, off to a side.
				# (Not the buttresses: stood alone they are shards.)
				kind = [0, 0, 3][rng.randi() % 3]
				var mesh: ArrayMesh = meshes[kind]
				if mesh == null:
					continue
				var box := mesh.get_aabb()
				var want := rng.randf_range(1.6, 3.6) * clampf(half / 6.0, 0.7, 1.5)
				var sc := want / maxf(box.size.x, box.size.z)
				var squat := rng.randf_range(0.7, 1.25)
				var b := (Basis(Vector3(1, 0, 0), rng.randf_range(-0.3, 0.3)) * Basis(Vector3.UP, rng.randf() * TAU)).scaled_local(Vector3(sc, sc * squat, sc))
				flat = want * 0.5
				var c := at[i] + r * side * half * rng.randf_range(0.35, 0.8) + f * rng.randf_range(-1.0, 1.0)
				var tall_is := box.size.y * sc * squat
				# (On the floor that is there under it.)
				var down: float = to_rock.call(Vector3(c.x, at[i].y + 1.0, c.z), Vector3.DOWN, 30.0, segs)
				if down < 0.0:
					left_out += 1
					continue
				var floor_y := at[i].y + 1.0 - down
				# (A quarter of it and more in the floor, whatever its height: a flat
				# one put by its middle's height stood a hand over the ground.)
				c.y = floor_y + tall_is * 0.5 - maxf(tall_is * rng.randf_range(0.25, 0.45), 0.6)
				foot = floor_y
				top = c.y + box.size.y * sc * squat * 0.5
				t = Transform3D(b, c - b * box.get_center())
			else:
				# IN THE WALL: sunk in, a part of it standing out.
				kind = [0, 0, 1, 2, 3, 3, 4, 5][rng.randi() % 8]
				var mesh: ArrayMesh = meshes[kind]
				if mesh == null:
					continue
				var box := mesh.get_aabb()
				var column := kind == 4 or kind == 5
				var want := high * (rng.randf_range(1.15, 1.5) if column else rng.randf_range(0.45, 1.0))
				var sc := want / box.size.y
				var girth := maxf(box.size.x, box.size.z) * sc
				# (Not wider than a good part of the passage.)
				if girth > half * 1.6:
					sc *= half * 1.6 / girth
					girth = half * 1.6
				var b := (Basis(Vector3(0, 0, 1), rng.randf_range(-0.22, 0.22)) * Basis(Vector3.UP, rng.randf() * TAU)).scaled_local(Vector3(sc, sc * rng.randf_range(0.9, 1.2), sc))
				flat = girth * 0.42
				var c := at[i] + f * rng.randf_range(-0.6, 0.6)
				# (A column narrows downward, to a point: that whole narrow end is in
				# the floor, so it stands on its girth and not on its tip.)
				c.y = at[i].y + (box.size.y * sc * (0.5 - COLUMN_SUNK) if column else high * rng.randf_range(0.15, 0.6))
				foot = c.y - box.size.y * sc * 0.5
				top = c.y + box.size.y * sc * 0.5
				# THE WALL THAT IS THERE: looked for out from the passage's middle, at
				# the height the cave is widest within the thing's own. None within
				# reach (the passage opens into another there): left out. Its middle
				# is put INSIDE that wall, by a part of its thinner way, so the half
				# of it that shows stands out of the rock and none of it stands free.
				var from := Vector3(c.x, clampf(at[i].y + high * 0.45, maxf(foot, at[i].y + 0.3), top), c.z)
				var wall: float = to_rock.call(from, r * side, half * 1.6 + 3.0, segs)
				if wall < 0.0:
					left_out += 1
					continue
				var thin := minf(box.size.x, box.size.z) * sc * 0.5
				c += r * side * (wall + 0.3 + thin * rng.randf_range(0.0, 0.45))
				half = wall
				t = Transform3D(b, c - b * box.get_center())
			# KEPT OFF THE WAY THROUGH: pushed back from the nearest passage's middle
			# until it is clear of it; left out if that takes it out of sight.
			if flat > 0.0:
				var c := t * (meshes[kind] as ArrayMesh).get_aabb().get_center()
				var ok := false
				for attempt in 6:
					var near: float = clear_of.call(c, foot, top)
					if near >= flat + FURNISH_CLEAR:
						ok = true
						break
					var push := r * side * (flat + FURNISH_CLEAR - near + 0.1)
					c += push
					t.origin += push
				if not ok or absf((c - at[i]).dot(r)) > half + flat * 0.75 + 0.6:
					continue
			# AND, HOWEVER IT CAME TO STAND THERE, A GOOD PART OF IT IS IN THE ROCK: its
			# own corners are asked (those of the shape it is solid by), and with
			# fewer than a fifth of them well in, it is left out.
			if not corners.has(kind):
				corners[kind] = ((meshes[kind] as ArrayMesh).create_convex_shape(true, true) as ConvexPolygonShape3D).points
			var pts: PackedVector3Array = corners[kind]
			var asked := 0
			var sunk := 0
			for k in range(0, pts.size(), maxi(pts.size() / 40, 1)):
				asked += 1
				if float(rock_at.call(t * pts[k], segs)) > 0.35:
					sunk += 1
			if sunk * 5 < asked:
				left_out += 1
				continue
			var world_at := t * (meshes[kind] as ArrayMesh).get_aabb().get_center()
			var dark := 1.0
			if pas.has("under"):
				dark = smoothstep(-1.0, 9.0, along[i] - float(pas["under"]))
			var low := smoothstep(LOW_FROM, LOW_FULL, mouth_y - world_at.y)
			var key := [kind, n, int(gone / 26.0)]
			if not batches.has(key):
				batches[key] = []
			(batches[key] as Array).append([t, Color(dark, low, 0.0, 0.0)])
			solid.append([kind, t])
	# DRIPSTONE (the user: "if you want to generate some stalagmites or
	# stalactites ... do that too"): made here (`_dripstone`), a few shapes of
	# it, each a unit long and a unit across at its root. In clusters along every
	# passage: STALACTITES hung from the roof where it really is (the highest of
	# the passages over that spot, their roots sunk in it), their tips over a
	# head in the way through; STALAGMITES stood on the floor off the way
	# through, now and then right under one that hangs.
	var drip_from := meshes.size()
	for k in 4:
		meshes.append(_dripstone(_field.world_seed ^ (0xD21B + k * 977)))
	var drips := 0
	var stumps: Array = []       # [middle, radius, height] of the stalagmites that are solid
	for n in sys.size():
		var pas: Dictionary = sys[n]
		var at: PackedVector3Array = pas["at"]
		var wide: PackedFloat32Array = pas["wide"]
		var tall: PackedFloat32Array = pas["tall"]
		var along: PackedFloat32Array = pas["along"]
		var gone := 0.0
		var next := rng.randf_range(2.0, 5.0)
		for i in range(1, at.size() - 1):
			gone += at[i].distance_to(at[i - 1])
			if (pas.has("under") and along[i] < float(pas["under"]) + 6.0) or gone < next:
				continue
			next = gone + rng.randf_range(2.5, 6.0) * (0.7 if wide[i] > 4.0 else 1.0)
			var f := (at[i + 1] - at[i - 1])
			f.y = 0.0
			f = f.normalized()
			var r := Vector3(-f.z, 0.0, f.x)
			var heart := at[i] + r * rng.randf_range(-0.8, 0.8) * wide[i] + f * rng.randf_range(-0.5, 0.5)
			var dark := 1.0 if not pas.has("under") else smoothstep(-1.0, 9.0, along[i] - float(pas["under"]))
			var key := [drip_from + rng.randi() % 4, n, int(gone / 26.0)]
			var near_here: Array = pieces_by.call(heart, 10.0)
			for k in rng.randi_range(3, 8):
				var p := heart + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * minf(1.0 + wide[i] * 0.22, 2.4)
				p.y = at[i].y + 1.0
				# (The roof and the floor that are there, over and under it.)
				var up_to: float = to_rock.call(p, Vector3.UP, 40.0, near_here)
				var down_to: float = to_rock.call(p, Vector3.DOWN, 30.0, near_here)
				if up_to < 0.0 or down_to < 0.0 or up_to + down_to < 1.6:
					continue                # (not in the cave there, or no room)
				var span := Vector2(p.y - down_to, p.y + up_to)
				var room := span.y - span.x
				var low := smoothstep(LOW_FROM, LOW_FULL, mouth_y - span.x)
				key[0] = drip_from + rng.randi() % 4
				if not batches.has(key.duplicate()):
					batches[key.duplicate()] = []
				var hangs := rng.randf() < 0.72
				var long := rng.randf_range(0.25, 0.5) * minf(room, 7.0) * rng.randf_range(0.35, 1.0)
				var girth := long * rng.randf_range(0.1, 0.2) + 0.05
				var turn := Basis(Vector3(1, 0, 0), rng.randf_range(-0.07, 0.07)) * Basis(Vector3.UP, rng.randf() * TAU)
				var in_way: bool = float(clear_of.call(p, span.x, span.x + 2.0)) < FURNISH_CLEAR + girth
				if hangs:
					# (Its tip over a head where it is in the way through.)
					if in_way:
						long = minf(long, room - 2.4)
					if long < 0.25:
						continue
					var root := Vector3(p.x, span.y + 0.8, p.z)
					(batches[key] as Array).append([Transform3D(turn.scaled_local(Vector3(girth * 2.0, long + 0.8, girth * 2.0)), root), Color(dark, low, 0.0, 0.0)])
					drips += 1
				if (not hangs or rng.randf() < 0.3) and not in_way:
					var up := long * rng.randf_range(0.4, 0.9) if hangs else long * 0.8
					var fat := girth * rng.randf_range(1.2, 1.8)
					var root := Vector3(p.x, span.x - 0.3, p.z)
					var stood := (turn * Basis(Vector3(1, 0, 0), PI)).scaled_local(Vector3(fat * 2.0, up + 0.3, fat * 2.0))
					(batches[key] as Array).append([Transform3D(stood, root), Color(dark, low, 0.0, 0.0)])
					drips += 1
					if up > 0.55:
						stumps.append([Vector3(p.x, span.x + up * 0.35, p.z), fat * 0.6, up * 0.7])
	# (Nothing that is not a place: said, and left out.)
	for key: Array in batches.keys():
		var whole: Array = []
		for e: Array in batches[key]:
			if (e[0] as Transform3D).is_finite():
				whole.append(e)
			else:
				print("[cave] a thing of kind %d in passage %d has no place (%s): left out" % [key[0], key[1], e[0]])
		if whole.is_empty():
			batches.erase(key)
		else:
			batches[key] = whole
	solid = solid.filter(func(e: Array) -> bool: return (e[1] as Transform3D).is_finite())
	# DRAWN, a batch at a time.
	var mat := _wall_material() as ShaderMaterial
	mat.set_shader_parameter(&"placed", true)
	for key: Array in batches:
		var list: Array = batches[key]
		var middle := Vector3.ZERO
		for e: Array in list:
			middle += (e[0] as Transform3D).origin
		middle /= float(list.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[key[0]]
		mm.instance_count = list.size()
		for j in list.size():
			var tj: Transform3D = list[j][0]
			tj.origin -= middle
			mm.set_instance_transform(j, tj)
			mm.set_instance_custom_data(j, list[j][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Furnish_%d_%d_%d" % key
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.position = middle
		mmi.visibility_range_end = 170.0
		mmi.visibility_range_end_margin = 8.0
		add_child(mmi)
	# SOLID.
	var hulls := {}
	var body := StaticBody3D.new()
	body.name = "FurnishSolid"
	for e: Array in solid:
		if not hulls.has(e[0]):
			hulls[e[0]] = (meshes[e[0]] as ArrayMesh).create_convex_shape(true, true)
		var cs := CollisionShape3D.new()
		cs.shape = hulls[e[0]]
		cs.transform = e[1]
		body.add_child(cs)
	for e: Array in stumps:
		var cs := CollisionShape3D.new()
		var post := CylinderShape3D.new()
		post.radius = e[1]
		post.height = e[2]
		cs.shape = post
		cs.position = e[0]
		body.add_child(cs)
	add_child(body)
	furnished = solid.size()
	dripstones = drips
	print("[cave] %d cliff models stood in it and %d stalactites and stalagmites, in %d batches (%d left out: no wall, roof or floor where they would have stood)" % [furnished, drips, batches.size(), left_out])


## A STALACTITE, made: a unit long, hanging from the origin down to y = -1, a
## unit across at its root (flared there, where it runs into the roof), tapering
## to a point, its girth wavering and its line a little bent. Stood the other
## way up it is a stalagmite. Each seed its own.
static func _dripstone(seed_of: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_of
	var sides := 7
	var rings := 7
	var taper := rng.randf_range(0.9, 1.7)
	var ph := rng.randf() * TAU
	var bend := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.03, 0.12)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var middles: Array = []
	for k in rings + 1:
		var t := float(k) / float(rings)
		var mid := Vector3(bend.x * t * t, -t, bend.y * t * t)
		middles.append(mid)
		var rad := 0.5 * pow(1.0 - t, taper) * (1.0 + 0.16 * sin(float(k) * 2.3 + ph)) + 0.5 * 0.5 * pow(maxf(1.0 - t * 5.0, 0.0), 2.0)
		rad = maxf(rad, 0.012)
		for j in sides:
			var a := TAU * float(j) / float(sides) + float(k) * 0.35
			var wob := 1.0 + 0.14 * sin(a * 3.0 + ph + float(k))
			var out := Vector3(cos(a), 0.0, sin(a))
			verts.append(mid + out * rad * wob)
			normals.append((out + Vector3(0, -0.35, 0)).normalized())
	var index := PackedInt32Array()
	for k in rings:
		for j in sides:
			var a := k * sides + j
			var b := k * sides + (j + 1) % sides
			var c := (k + 1) * sides + j
			var d := (k + 1) * sides + (j + 1) % sides
			for tri: Array in [[a, b, c], [b, d, c]]:
				# (Wound to face out: Godot's front is clockwise.)
				var face := (verts[tri[1]] - verts[tri[0]]).cross(verts[tri[2]] - verts[tri[0]])
				var out := (verts[tri[0]] + verts[tri[1]] + verts[tri[2]]) / 3.0 - (middles[k] as Vector3).lerp(middles[k + 1], 0.5)
				if face.dot(out) > 0.0:
					index.append_array(PackedInt32Array([tri[0], tri[2], tri[1]]))
				else:
					index.append_array(PackedInt32Array(tri))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The cave's course and how far in it is covered (for tests).
func covered_from() -> float:
	return _covered_from
