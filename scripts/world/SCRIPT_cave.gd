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
## Points round each ring of the tube.
@export_range(8, 48) var ring_points := 22
## How far its walls are pushed in and out, metres.
@export var roughness := 0.55
## How dark the rock deep in is drawn (0: as outside).
@export_range(0.0, 1.0) var darkness := 0.62

const BLOCK := "res://assets/cliff_block/cliff_block.glb"
const KIT := "res://assets/cliff/%s/%s_lod%d.gltf"

var _world: Node
var _field: IslandField
var _rock_mat: Material
var _hulls := {}             # mesh -> ConvexPolygonShape3D
var _covered_from := 0.0     # how far in the roof first goes under the ground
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
	_tube(path)
	_dress(path)
	_lamps(path)


# ------------------------------------------------------------------ the tube

## A point of the ring `j` of `count`, in the ring's own frame (x to the right,
## y up from the floor), for a bore `half` wide and `tall` high; and whether it
## is on the floor.
static func _ring(j: int, count: int, half: float, tall: float) -> Array:
	# An ellipse standing a little into the floor, its foot cut flat: the floor.
	var a := TAU * float(j) / float(count) - PI * 0.5
	var cy := tall * 0.45
	var p := Vector2(cos(a) * half, cy + sin(a) * tall * 0.55)
	var on_floor := p.y <= 0.0
	if on_floor:
		p.y = 0.0
	return [p, on_floor]


func _tube(path: Dictionary) -> void:
	var at: PackedVector3Array = path["at"]
	var way: PackedVector2Array = path["ahead"]
	var wide: PackedFloat32Array = path["wide"]
	var tall: PackedFloat32Array = path["tall"]
	var along: PackedFloat32Array = path["along"]
	var noise := FastNoiseLite.new()
	noise.seed = _field.world_seed ^ 0xCA7E
	noise.frequency = 1.0 / 3.2
	noise.fractal_octaves = 3
	var n := at.size()
	var k := ring_points
	# Where the roof first goes under the ground (darkness is measured from it).
	_covered_from = float(path["under"])
	# It starts a little before the headwall; up to the headwall only what of it
	# is in the ground is kept (its floor, lying on the ramp's), from there all.
	var wall_from := _covered_from - IslandField.CAVE_HEADWALL
	var first := maxi(_step_at(along, wall_from - 4.0) - 1, 0)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var above := PackedByteArray()      # 1: this point stands over the ground
	for i in n:
		var right := Vector3(-way[i].y, 0.0, way[i].x)
		var dark := smoothstep(-1.0, 9.0, along[i] - _covered_from)
		for j in k:
			var r: Array = _ring(j, k, maxf(wide[i], 0.05), maxf(tall[i], 0.05))
			var p: Vector2 = r[0]
			var w := at[i] + right * p.x + Vector3.UP * p.y
			var bump := noise.get_noise_3dv(w)
			if bool(r[1]):
				w.y += bump * 0.12 + 0.03
			else:
				var out := (right * p.x + Vector3.UP * (p.y - tall[i] * 0.45)).normalized()
				w += out * bump * roughness * clampf(wide[i] / 2.0, 0.0, 1.0)
			verts.append(w)
			# r: no wear; g: the sky it sees (less on the roof, deep in); b: how far in.
			cols.append(Color(1.0, 1.0 - dark * 0.25, dark, 1.0))
			above.append(1 if i < first or (along[i] < wall_from and w.y > _field.height_at(w.x, w.z, -1e9) + 0.3) else 0)
	var idx := PackedInt32Array()
	for i in n - 1:
		for j in k:
			var a := i * k + j
			var b := i * k + (j + 1) % k
			var c := (i + 1) * k + (j + 1) % k
			var d := (i + 1) * k + j
			for tri: Array in [[a, b, c], [a, c, d]]:
				if above[tri[0]] == 1 and above[tri[1]] == 1 and above[tri[2]] == 1:
					continue
				# (Wound to face IN: the inside is what is seen.)
				idx.append_array([tri[0], tri[2], tri[1]])
	# A FLANGE round it just inside the mouth, standing out into the ground: what
	# is seen through any slit between the cut ground's edge and the tube is
	# rock in shadow, never the sky. (Both faces.)
	var fl := mini(_step_at(along, _covered_from + 1.0), n - 2)
	var fright := Vector3(-way[fl].y, 0.0, way[fl].x)
	for face in 2:
		var base := verts.size()
		for j in k:
			var v := verts[fl * k + j]
			var r: Array = _ring(j, k, maxf(wide[fl], 0.05), maxf(tall[fl], 0.05))
			var out := (fright * (r[0] as Vector2).x + Vector3.UP * ((r[0] as Vector2).y - tall[fl] * 0.45)).normalized()
			verts.append(v)
			# (Kept UNDER the ground: stood through it, its edge was a row of dark
			# teeth behind the lintel, seen from above.)
			var tip := v + out * (0.0 if bool(r[1]) else 3.5)
			tip.y = maxf(minf(tip.y, _field.height_at(tip.x, tip.z, tip.y) - 0.35), v.y - 3.5)
			verts.append(tip)
			cols.append(Color(1.0, 0.8, 0.75, 1.0))
			cols.append(Color(1.0, 0.8, 0.75, 1.0))
		for j in k:
			var a := base + j * 2
			var b := base + ((j + 1) % k) * 2
			idx.append_array([a, a + 1, b + 1, a, b + 1, b] if face == 0 else [a, b + 1, a + 1, a, b, b + 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in verts.size():
		st.set_color(cols[v])
		st.add_vertex(verts[v] - at[0])
	for i in idx:
		st.add_index(i)
	st.generate_normals()
	var mesh := st.commit()
	# One instance in a MultiMesh: the rock material reads what ground is on its
	# tops from the instance's custom data. The floor is earth.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 1.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Tube"
	mmi.multimesh = mm
	var mat := _rock_mat.duplicate() as Material
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter(&"cave_dark", darkness)
	mmi.material_override = mat
	mmi.position = at[0]
	add_child(mmi)
	# SOLID: its own faces, both sides (nothing falls out through a back face).
	var faces := PackedVector3Array()
	for i in idx:
		faces.append(verts[i] - at[0])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "TubeSolid"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.position = at[0]
	add_child(body)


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
func _dress(path: Dictionary) -> void:
	var at: PackedVector3Array = path["at"]
	var way: PackedVector2Array = path["ahead"]
	var wide: PackedFloat32Array = path["wide"]
	var tall: PackedFloat32Array = path["tall"]
	var along: PackedFloat32Array = path["along"]
	var rng := RandomNumberGenerator.new()
	rng.seed = _field.world_seed ^ 0xCA7E5
	var block := Flora._mesh_of(BLOCK) as ArrayMesh
	var near := MeshLods.reduced(block, 1500)
	_box = near.get_aabb()
	_blocks.clear()
	var under := _covered_from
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
	for side: float in [-1.0, 1.0]:
		var sc := Vector3(rng.randf_range(0.5, 0.62), rng.randf_range(0.66, 0.78), rng.randf_range(0.5, 0.62))
		var w := at[u] + right * side * (wide[u] * 0.92 + _box.size.x * sc.x * 0.5) - ahead * rng.randf_range(0.7, 1.3)
		_block(w, floor_u - 1.0, sc, across + rng.randf_range(-0.35, 0.35) + (PI if side > 0.0 else 0.0), lean.call(0.07), true, true)
	var lsc := Vector3(rng.randf_range(1.15, 1.3), rng.randf_range(0.3, 0.36), rng.randf_range(0.55, 0.65))
	_block(at[u] - ahead * 0.9 + right * rng.randf_range(-0.4, 0.4), roof - 0.45, lsc, across + rng.randf_range(-0.12, 0.12), lean.call(0.05), true, true)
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
	print("[cave] %d m of tunnel, under the ground from %.0f m in; %d rocks round its mouth" % [int(along[along.size() - 1] - along[0]), _covered_from, count])


## LAMPS in the dark: a pale cold glow where the chamber is, and fainter ones on
## the way down, so what is in there can be seen.
func _lamps(path: Dictionary) -> void:
	var at: PackedVector3Array = path["at"]
	var tall: PackedFloat32Array = path["tall"]
	var n := at.size()
	for spot: Array in [[0.84, 5.0, 22.0], [0.6, 3.0, 15.0], [0.38, 1.6, 11.0]]:
		var i := clampi(int(float(n) * float(spot[0])), 0, n - 1)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(0.62, 0.78, 1.0)
		lamp.light_energy = float(spot[1])
		lamp.omni_range = float(spot[2])
		lamp.shadow_enabled = false
		lamp.position = at[i] + Vector3.UP * tall[i] * 0.7
		add_child(lamp)


## The cave's course and how far in it is covered (for tests).
func covered_from() -> float:
	return _covered_from
