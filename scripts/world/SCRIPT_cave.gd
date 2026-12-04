class_name Cave
extends Node3D
# THE CAVE (the user: "take a crack at making me a cave, so terrain hole + cave
# tunnel geometry, using cliff rocks and cliff(s) to mask entrance / gap between
# terrain and cave geometry"; and "look up best and existing terrain + cave best
# practices to make this happen").
#
# HOW GAMES DO IT, and so how this does: a height field has one height a point
# and can hold no overhang, so a cave is never the terrain's. The ground over the
# way in is CUT AWAY (Unity's terrain holes, Unreal's visibility layer, Terrain3D's
# hole bit): here `IslandField.cave_hole`, which the mesher reads cell by cell,
# so what is cut from the mesh is cut from the collision built from it, at every
# level of detail. The cave itself is a SEPARATE MESH, a tube swept along a
# curve (`IslandField.cave_path`) and roughened with noise, facing in, with its
# own collision. The hole is SMALLER than the tube (`CAVE_HOLE_SHARE`): the
# ground runs on a little way over the tube's wall, so there is no gap to see
# into. And the ragged join is HIDDEN UNDER ROCK, the way level artists do it:
# the user's cliff blocks along both lips of the way down, a brow of bigger
# ones over where it goes under, and two of the old cliff kit standing behind
# that as the cliff the cave goes into. In the dark, the rock is drawn darker
# the further in (the tube's vertex colour; SHADER_cliff_rock's `cave_dark`),
# and a pale lamp or two hang in the chamber at its end.
#
# THE TUBE: a ring every metre along the course, each an arch with a flat floor
# (`_ring`), pushed in and out by 3D noise; what of it stands wholly over the
# ground (at the mouth, over the trench) is left out. Drawn with the cliff
# rocks' own material (the terrain's rock, strata and all), so it reads as the
# same stone as the rocks and the slopes round it; its floor is earth.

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
	_covered_from = along[n - 1]
	for i in n:
		var g := _field.height_at(at[i].x, at[i].z, at[i].y)
		if along[i] > 1.0 and at[i].y + tall[i] < g - 0.4:
			_covered_from = along[i]
			break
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
				w.y += bump * 0.12
			else:
				var out := (right * p.x + Vector3.UP * (p.y - tall[i] * 0.45)).normalized()
				w += out * bump * roughness * clampf(wide[i] / 2.0, 0.0, 1.0)
			verts.append(w)
			# r: no wear; g: the sky it sees (less on the roof, deep in); b: how far in.
			cols.append(Color(1.0, 1.0 - dark * 0.25, dark, 1.0))
			above.append(1 if w.y > _field.height_at(w.x, w.z, -1e9) + 0.3 else 0)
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


## THE ROCK ROUND THE MOUTH. Blocks along both lips of the trench, from the
## mouth to where it goes under, half over the cut (so the ragged edge of the
## hole is under them) and sunk into the ground; a BROW of bigger blocks across
## the top where the tunnel goes under the ground, sat on the ground over the
## roof; and behind the brow two pieces of the old cliff kit, the face the cave
## is in. Every one turned and sized its own way (seeded: the same each time).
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
	var box := near.get_aabb()
	var count := 0
	# THE LIPS: down each side from the mouth to a little past where it goes
	# under, a block every metre and a half to three, of all sizes, leaning, its
	# inner side over the cut; and now and then a second behind it, lower down,
	# so the edge is a broken bank of rock and not a row.
	for side: float in [-1.0, 1.0]:
		var d := rng.randf_range(-1.5, 0.0)
		while d <= _covered_from + 1.0:
			var i := _step_at(along, d)
			var right := Vector3(-way[i].y, 0.0, way[i].x)
			var ahead := Vector3(way[i].x, 0.0, way[i].y)
			var size := rng.randf_range(0.3, 0.72) * lerpf(1.0, 1.25, clampf(d / maxf(_covered_from, 1.0), 0.0, 1.0))
			for row in (2 if rng.randf() < 0.45 else 1):
				var sz := size * (1.0 if row == 0 else rng.randf_range(0.55, 0.85))
				var half := box.size.x * 0.5 * sz
				var out := wide[i] * IslandField.CAVE_HOLE_SHARE + half * (0.45 if row == 0 else 1.6) + rng.randf_range(-0.15, 0.35)
				var w := at[i] + right * side * out + ahead * rng.randf_range(-0.6, 0.6)
				var g := _ground(Vector2(w.x, w.z), at[i].y)
				var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(1, 0, 0), rng.randf_range(-0.3, 0.3)) \
						* Basis(Vector3(0, 0, 1), rng.randf_range(-0.3, 0.3))
				b = b.scaled(Vector3(sz * rng.randf_range(0.85, 1.2), sz * rng.randf_range(0.45, 0.9), sz * rng.randf_range(0.85, 1.2)))
				# (Sunk: its middle a little under the ground, its foot well into it.)
				var sink := rng.randf_range(0.12, 0.3) + (0.12 if row == 1 else 0.0)
				var t := Transform3D(b, Vector3(w.x, g - box.get_center().y * b.get_scale().y - box.size.y * b.get_scale().y * sink, w.z))
				_rock(near, t, _ground_kind(w.x, w.z))
				count += 1
			d += rng.randf_range(1.5, 3.0)
	# THE BROW: where it goes under, a front rank of blocks over the far edge of
	# the cut (its ragged end is under them), hanging a little into the opening
	# as a lintel; and a bigger rank behind and above them, the face of rock the
	# way in goes into.
	var u := _step_at(along, _covered_from)
	var right := Vector3(-way[u].y, 0.0, way[u].x)
	var ahead := Vector3(way[u].x, 0.0, way[u].y)
	var roof := at[u].y + tall[u]
	var ranks := [[[-1.45, -0.5, 0.5, 1.45], -0.9, 0.3, Vector2(0.7, 0.95)], [[-1.1, 0.05, 1.2], 2.2, 3.8, Vector2(0.95, 1.25)]]
	for rank: Array in ranks:
		for s: float in rank[0]:
			var size := rng.randf_range((rank[3] as Vector2).x, (rank[3] as Vector2).y)
			var w := at[u] + right * (s * wide[u] * rng.randf_range(0.95, 1.15)) + ahead * rng.randf_range(float(rank[1]), float(rank[2]))
			var g := maxf(_ground(Vector2(w.x, w.z), roof), roof + 0.2)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(1, 0, 0), rng.randf_range(-0.12, 0.12))
			b = b.scaled(Vector3(size, size * rng.randf_range(0.7, 1.0), size))
			var foot := box.position.y * b.get_scale().y
			_rock(near, Transform3D(b, Vector3(w.x, g - foot - 1.2 * size, w.z)), _ground_kind(w.x, w.z))
			count += 1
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
	print("[cave] %d m of tunnel, open for the first %.0f m; %d rocks round its mouth" % [int(along[along.size() - 1] - along[0]), _covered_from, count])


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
