class_name Flora
extends Node3D

# EVERYTHING THAT GROWS OR LIES ON THE ISLAND: firs, ferns, boulders and grass,
# placed from the same IslandField that shapes and paints the ground, and drawn
# as instanced meshes whose level of detail steps down with distance.
#
# HOW IT IS DRAWN. The island is cut into square tiles per layer. A tile near the
# camera owns one MultiMeshInstance3D per kind of plant in it, and as the camera
# moves the tile swaps that MultiMesh's mesh for a coarser or finer one: the
# instances are uploaded once and never re-packed. Near tiles are frustum-culled
# one by one. Trees are the only layer seen from across the island, so beyond the
# near tiles they are drawn as impostors merged into two island-wide MultiMeshes
# per kind (crossed planes, then camera-facing billboards) that are re-packed
# only when the camera crosses into another tile.
#
# THE ORDER OF PLANTING (the user: "rocks and terrain spawn first. trees avoid
# them and spawn second. bushes spawn third and avoid trees and rocks and decor
# like that. grass spawns fourth and follows the masking of everything else. put
# ferns in the bush category"). FOUR STAGES, each keeping off all before it:
#
#   1  ROCKS    the ground itself, the boulders, the fallen rock at the walls'
#               feet, the cliffs' rocks (CliffRocks.covers): where they will.
#   2  TREES    not where a rock lies.
#   3  BUSHES   the ferns here, the big bushes of the wood (SCRIPT_understory.gd)
#               and the berry bushes (SCRIPT_berry_bushes.gd): not where a rock
#               lies, nor against a trunk.
#   4  GRASS    none in a rock, round a trunk's foot or in the middle of a bush
#               or a fern.
#
# Nothing here is planted in turn: every tile of every layer is worked out by
# itself, on whichever thread, in any order. So a later stage ASKS where the
# earlier ones' things stand (`_spots_of`, kept once worked out) and keeps off
# them (`_hits`; the grass by a small picture of its tile, `_grass_mask`).
#
# HOW IT IS PLACED. Each layer has a `_place_*` function that turns one tile into
# instance buffers. It runs on the worker pool against a private clone of the
# field. Trees are placed for the whole island behind the loading cover; the
# other layers are placed as the camera comes near and kept.

@export var world_path: NodePath
## 0 low, 1 medium, 2 high: scales every draw and detail distance.
@export_range(0, 2) var quality := 1
## Scales how many plants there are.
@export_range(0.1, 2.0) var density := 1.0
@export var world_seed := 152

## THE FIRS (tools/build_fir.py makes them, and writes DATA_firs.gd to say what
## it made). `FIRS` are the trees proper, sixteen of them: small, medium, tall
## and giant, four of each, in that order, and of each four the first two are
## the ordinary ones and the last two the odd ones (a spire, a leaner, a fork, a
## broken top). `YOUNG_FIRS` are four saplings and four young trees.
const FirData := preload("res://scripts/world/DATA_firs.gd")
const FIRS := FirData.TREES
const YOUNG_FIRS := FirData.YOUNG
const FERNS := ["fern_small_a", "fern_medium_a", "fern_medium_b", "fern_large_a"]
const BOULDERS := ["boulder_a", "boulder_b", "boulder_c", "boulder_d", "boulder_e"]
## The first of the boulder layer's fresh-dug kinds (the crash's debris): the same
## five shapes over again in pale, mossless stone.
const DEBRIS_KIND := 5
## Crash debris smaller than this (its scale) has no collider: gravel.
const GRAVEL := 0.45

## Stages of the planting that later ones keep off (`_spots_of`).
const ROCKS := 0
const TREES := 1
const BUSHES := 2
## The side of a square of each stage's spots (its layer's own tile), and the
## widest any one of its things is across its foot, metres (how far past a
## square's edge to look).
const SPOT_TILE := [32.0, 32.0, 20.0]
const SPOT_WIDEST := [4.5, 1.2, 1.6]
## A boulder's foot as modelled (they are all some 1.8 m across, then scaled),
## and each fir's trunk at the ground, metres.
const BOULDER_FOOT := 0.85
const TRUNKS := FirData.TREE_TRUNKS
## What the firs' leaves are multiplied by (tools/build_fir_atlas.py's LEAF_TINT).
const FIR_TINT := Color(0.84, 0.82, 0.66)
## What the firs' far cards' pictures are multiplied by.
const FIR_CARD_TINT := Color(1.07, 1.035, 1.17)
## How much of a fern's, a wood bush's and a berry bush's spread no grass stands in.
const FERN_FOOT := 0.3
const BUSH_FOOT := 0.4

const STRIDE := 12          # floats per instance: a 3x4 transform
const STRIDE_CUSTOM := 16   # ... plus a custom vec4

var _world: Node
var _field: IslandField
var _extent := 1500.0
var _layers: Array[Dictionary] = []
var _pool: Array[IslandField] = []
var _pool_mutex := Mutex.new()
var _done: Array = []                  # finished tiles waiting for the main thread
var _done_mutex := Mutex.new()
var _prefill_group := -1
var _prefill_jobs: Array = []          # [layer index, tile]
var _prefill_count := 0
var _prefilled := false
var _near_mutex := Mutex.new()
var _near_done := {}                   # layer index -> a finished sorting (see _near_update)
var _near_tasks := {}                  # layer index -> its sorting's task
var _tile_tasks: Array[int] = []       # the tiles handed to the pool as the camera moves
var _closing := false                  # leaving: tiles not yet begun are not placed
var _scale := 1.0
# The islet in the mere: wooded to its shore, with a clearing in the middle for the
# sword in the stone.
var _islet := Vector2.ZERO
var _islet_radius := 0.0
var _clearing := SwordStone.MEADOW
# The mere's surface (world metres) and how far from its middle it can reach.
var _mere_level := -1e9
var _mere_reach := 0.0
var _path_a := Vector2.ZERO      # the cobbled way over the causeway: its two ends and half its width
var _path_b := Vector2.ZERO
var _path_half := 0.0
var _wreck := Vector2.ZERO
var _crash: Variant = null       # the mere's FlowTerrain, for where the shuttle's skid is
var _spots := [{}, {}, {}]       # stage -> square -> its things: x, z, how wide (a PackedFloat32Array)
var _spots_lock := Mutex.new()
var _spot_layers: Array = [{}, {}, {}]
# The bushes of the wood and the berry bushes: their squares and shares (theirs to say).
var _wood_bush := Vector2(11.0, 0.42)
var _berry_bush := Vector2(34.0, 0.32)


func _ready() -> void:
	_world = get_node_or_null(world_path)
	if _world == null or not _world.has_method(&"get_field"):
		set_process(false)       # no island: a test borrowing the meshes and materials
		return
	_field = _world.call(&"get_field")
	if not _field._ready:
		_field.prepare()
	var isl: Variant = _field.island_in_cell(_field.hub_cell())
	if isl != null:
		_extent = float(_field.island_extent(isl)) + 40.0
	if OS.has_feature("mobile"):
		quality = 0
	_scale = [0.7, 1.0, 1.35][quality]
	_islet = SwordStone.site(_field)
	var flows: Variant = _field.flows_for(isl) if isl != null else null
	if flows != null and flows.has_lagoon():
		_mere_level = float(isl.base_y) + float(flows.lagoon_level())
		var ends: PackedVector2Array = flows.causeway_ends()
		_path_a = ends[0]
		_path_b = ends[1]
		_path_half = 2.9
		_mere_reach = float(_field.get("flow_lagoon_radius")) * 1.25
	_glade = Vector3.ZERO
	_crash = flows if (flows != null and flows.has_lagoon()) else null
	if _crash != null:
		_wreck = (_crash.crash_site() as PackedVector2Array)[0]
	if flows != null and flows.has_lagoon():
		var site: PackedVector2Array = flows.crash_site()
		if site[1] != Vector2.ZERO:
			var mid := site[0] + site[1] * GLADE_UP_SHORE
			_glade = Vector3(mid.x, mid.y, GLADE_REACH)
	_islet_radius = float(_field.get("flow_lagoon_islet")) * 0.86 if _field.get("flow_lagoon_islet") != null else 0.0
	_build_layers()
	for layer in _layers:
		var at := ["boulders", "trees", "ferns"].find(String(layer["name"]))
		if at >= 0:
			_spot_layers[at] = layer
	var under := get_node_or_null(^"../Understory")
	if under != null and under.get("spacing") != null:
		_wood_bush = Vector2(float(under.get("spacing")), float(under.get("share")))
	var berry := get_node_or_null(^"../BerryBushes")
	if berry != null and berry.get("spacing") != null:
		_berry_bush = Vector2(float(berry.get("spacing")), float(berry.get("share")))


# ------------------------------------------------------------------ the order of planting

## What a stage has standing in one square of it (`SPOT_TILE` metres): x, z and
## how wide its foot, three floats each. Worked out once (by placing that tile
## as its layer would) and kept.
func _spots_of(which: int, f: IslandField, key: Vector2i) -> PackedFloat32Array:
	_spots_lock.lock()
	var have: Variant = (_spots[which] as Dictionary).get(key)
	_spots_lock.unlock()
	if have != null:
		return have
	var out := PackedFloat32Array()
	var layer: Dictionary = _spot_layers[which]
	if not layer.is_empty():
		var bufs: Array = (layer["place"] as Callable).call(f, layer, key)
		for kind in bufs.size():
			var buf: PackedFloat32Array = bufs[kind]
			for i in range(0, buf.size(), STRIDE):
				var size := Vector3(buf[i], buf[i + 4], buf[i + 8]).length()
				var foot := BOULDER_FOOT if which == ROCKS else (float(TRUNKS[mini(kind, TRUNKS.size() - 1)]) if which == TREES else FERN_FOOT)
				out.append_array([buf[i + 3], buf[i + 11], foot * size])
	if which == BUSHES:
		# And the bushes proper that stand in this square.
		var tile := float(SPOT_TILE[BUSHES])
		for pass_i in 2:
			var grid := _wood_bush.x if pass_i == 0 else _berry_bush.x
			for sz in range(int(floor(float(key.y) * tile / grid)), int(floor(float(key.y + 1) * tile / grid)) + 1):
				for sx in range(int(floor(float(key.x) * tile / grid)), int(floor(float(key.x + 1) * tile / grid)) + 1):
					var got: Variant = Understory.site_of(f, Vector2i(sx, sz), _wood_bush.x, _wood_bush.y) if pass_i == 0 \
							else BerryBushes.site_of(f, Vector2i(sx, sz), _berry_bush.x, _berry_bush.y)
					if got == null:
						continue
					var at: Vector3 = got[0]
					if floori(at.x / tile) != key.x or floori(at.z / tile) != key.y:
						continue
					if bush_barred(f, at.x, at.z, float(got[1])):
						continue
					out.append_array([at.x, at.z, float(got[1]) * BUSH_FOOT])
	_spots_lock.lock()
	(_spots[which] as Dictionary)[key] = out
	_spots_lock.unlock()
	return out


## Does anything of a stage stand within `spare` metres of a point (of its foot's edge)?
func _hits(which: int, f: IslandField, x: float, z: float, spare: float) -> bool:
	var tile := float(SPOT_TILE[which])
	var far := float(SPOT_WIDEST[which]) + spare
	for kz in range(floori((z - far) / tile), floori((z + far) / tile) + 1):
		for kx in range(floori((x - far) / tile), floori((x + far) / tile) + 1):
			var list := _spots_of(which, f, Vector2i(kx, kz))
			for i in range(0, list.size(), 3):
				var r := list[i + 2] + spare
				var dx := list[i] - x
				var dz := list[i + 1] - z
				if dx * dx + dz * dz < r * r:
					return true
	return false


## MAY A BUSH NOT STAND HERE (stage three: a fern, a bush of the wood, a berry
## bush, `wide` metres across its crown)? Not where a rock lies or a cliff's
## rock stands, nor with its middle against a trunk. (`f` is the field to ask:
## a worker's own, or the island's from the main thread.)
func bush_barred(f: IslandField, x: float, z: float, wide: float) -> bool:
	var reach := clampf(wide * 0.3, 0.25, 0.9)
	# (NOR ON THE COBBLED WAY, nor hanging over it: half its crown clear of it.)
	return _hits(ROCKS, f, x, z, reach * 0.6) or _hits(TREES, f, x, z, reach) or CliffRocks.covers(x, z, 0.4) \
			or dune(x, z) > 0.05 or _on_path(x, z, wide * 0.5 + 0.5)


## The same, asked from the main thread of the island's own field.
func bush_barred_here(x: float, z: float, wide: float) -> bool:
	return _field != null and bush_barred(_field, x, z, wide)


## A small picture of one tile of grass, a fifth of a metre to the point, a
## metre over its edges: 1 where no grass is to stand, because a rock, a
## trunk's foot or the middle of a bush or a fern is there. Empty if the whole
## tile is clear (most are, out in the meadows).
const MASK_STEP := 0.2
const MASK_OVER := 1.0
func _grass_mask(f: IslandField, x0: float, z0: float, tile: float) -> PackedByteArray:
	var n := int(ceil((tile + MASK_OVER * 2.0) / MASK_STEP))
	var mask := PackedByteArray()
	for which in 3:
		var st := float(SPOT_TILE[which])
		var far := float(SPOT_WIDEST[which]) + MASK_OVER
		# (Round a trunk a hand's width more than the trunk; a rock a little less
		# than its widest, which is in the air.)
		var grow := 0.92 if which == ROCKS else 1.0
		var more := 0.18 if which == TREES else 0.0
		for kz in range(floori((z0 - far) / st), floori((z0 + tile + far) / st) + 1):
			for kx in range(floori((x0 - far) / st), floori((x0 + tile + far) / st) + 1):
				var list := _spots_of(which, f, Vector2i(kx, kz))
				for i in range(0, list.size(), 3):
					var r := list[i + 2] * grow + more
					var cx := (list[i] - x0 + MASK_OVER) / MASK_STEP
					var cz := (list[i + 1] - z0 + MASK_OVER) / MASK_STEP
					var rc := r / MASK_STEP
					if cx + rc < 0.0 or cz + rc < 0.0 or cx - rc >= float(n) or cz - rc >= float(n):
						continue
					if mask.is_empty():
						mask.resize(n * n)
					for jz in range(maxi(int(floor(cz - rc)), 0), mini(int(ceil(cz + rc)), n - 1) + 1):
						for jx in range(maxi(int(floor(cx - rc)), 0), mini(int(ceil(cx + rc)), n - 1) + 1):
							if (float(jx) + 0.5 - cx) * (float(jx) + 0.5 - cx) + (float(jz) + 0.5 - cz) * (float(jz) + 0.5 - cz) < rc * rc:
								mask[jz * n + jx] = 1
	return mask


## Is a point of a tile's grass masked out (`_grass_mask`)?
static func _masked(mask: PackedByteArray, x: float, z: float, x0: float, z0: float, tile: float) -> bool:
	if mask.is_empty():
		return false
	var n := int(ceil((tile + MASK_OVER * 2.0) / MASK_STEP))
	var jx := int(floor((x - x0 + MASK_OVER) / MASK_STEP))
	var jz := int(floor((z - z0 + MASK_OVER) / MASK_STEP))
	return jx >= 0 and jz >= 0 and jx < n and jz < n and mask[jz * n + jx] != 0


## HOW MUCH OF THE DUNES behind the mere's beach a point is, 0..1
## (FlowTerrain.dune): sand and beach grass, and no tree, fern, bush or meadow grass.
func dune(x: float, z: float) -> float:
	return float(_crash.dune(x, z)) if _crash != null else 0.0


## Is a point on the cobbled way across the causeway (or within `spare` metres
## of it)? Nothing grows on the cobbles; the verges either side are green.
func _on_path(x: float, z: float, spare: float) -> bool:
	# (Nor in the shuttle's skid and divot: ploughed earth.)
	if _crash != null:
		var c: Vector2 = _crash.crash_weight(x, z)
		if c.x > 0.3 or c.y > 0.15:
			return true
	if _path_half <= 0.0:
		return false
	var ab := _path_b - _path_a
	var p := Vector2(x, z) - _path_a
	var t := clampf(p.dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (p - ab * t).length() < _path_half + spare


# ------------------------------------------------------------------ assets

static func _mesh_of(path: String) -> ArrayMesh:
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("flora: cannot load " + path)
		return null
	var scene := packed.instantiate()
	var found: ArrayMesh = null
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		found = (n as MeshInstance3D).mesh as ArrayMesh
		break
	scene.free()
	return found


static func _shader_mat(shader: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## A fir's meshes, nearest first (tools/build_fir.py). The near ones are the
## trunk's bark and the leaves, two surfaces; the far ones, and every level of
## a sapling, are ONE, their trunk drawn with the leaves from the bark on the
## leaves' own picture: a single draw.
static func _fir_meshes(fir: String, bark: Material, needles: Material) -> Array:
	var lods: Array = []
	for i in int(FirData.LEVELS[fir]):
		var m := _mesh_of("res://assets/fir/%s/%s_lod%d.gltf" % [fir, fir, i])
		if m.get_surface_count() > 1:
			m.surface_set_material(0, bark)
			m.surface_set_material(1, needles)
		else:
			m.surface_set_material(0, needles)
		lods.append(m)
	return lods


## THE FAR FIRS' CARD: one mesh for every kind there is, five rows of two
## corners. A corner's x is its side (-1, 1) and its y its row; the kind's own
## outline, and where on the sheet its picture is, SHADER_impostor puts on it
## (its `sheet_cards`), by the kind each instance says it is.
static func _fir_card_mesh() -> ArrayMesh:
	var at := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	for row in 5:
		at.append_array([Vector3(-1.0, float(row), 0.0), Vector3(1.0, float(row), 0.0)])
		normals.append_array([Vector3.BACK, Vector3.BACK])
		if row < 4:
			var a := row * 2
			index.append_array([a, a + 3, a + 1, a, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The far cards of a layer of firs: the one mesh twice over, [turned to the
## camera's plane (the middle distance), turned to the camera (beyond
## `cross_reach`)], with these kinds' outlines and pictures in its material, in
## the layer's own order. `vanish`: SHADER_impostor's vanish_heights.
static func _fir_cards(firs: Array, vanish: float) -> Array:
	var rects := PackedFloat32Array()
	var ys := PackedFloat32Array()
	var ws := PackedFloat32Array()
	var tips := PackedFloat32Array()
	var sheet: Vector2 = FirData.CARD_SHEET
	for k in 24:
		if k >= firs.size():
			rects.append_array([0.0, 0.0, 0.0, 0.0])
			ys.append_array([0.0, 0.0, 0.0, 0.0])
			ws.append_array([0.0, 0.0, 0.0, 0.0])
			tips.append_array([1.0, 0.0, 0.0, 0.0])
			continue
		var card: Dictionary = FirData.CARDS[firs[k]]
		var rect: Array = card["rect"]
		var rows: Array = card["rows"]
		rects.append_array([float(rect[0]) / sheet.x, float(rect[1]) / sheet.y, float(rect[2]) / sheet.x, float(rect[3]) / sheet.y])
		ys.append_array([float(rows[0]), float(rows[2]), float(rows[4]), float(rows[6])])
		ws.append_array([float(rows[1]), float(rows[3]), float(rows[5]), float(rows[7])])
		tips.append_array([float(rows[8]), float(rows[9]), 0.0, 0.0])
	var out: Array = []
	for board in 2:
		var mesh := _fir_card_mesh()
		mesh.surface_set_material(0, _shader_mat("res://shaders/SHADER_impostor.gdshader", {
			"albedo_tex": load("res://assets/fir/textures/impostors/fir_cards_basecolor.png"),
			"normal_tex": load("res://assets/fir/textures/impostors/fir_cards_normal.png"),
			# (The tint and the sun's reach are set by eye and by measure against the
			# last mesh at the hand-over, under the sun from four sides:
			# tests/RENDER_fir.gd's match_*.)
			"tint": FIR_CARD_TINT, "billboard": true, "face_plane": board == 0, "lod_timed": true,
			# (Lit as the round crown it stands for: SHADER_impostor's volume_light.)
			"volume_light": true, "sun_reach": 0.65, "sheet_cards": true, "vanish_heights": vanish,
			"card_rect": rects, "card_y": ys, "card_w": ws, "card_tip": tips}))
		out.append(mesh)
	return out


## How far off each of these kinds' far cards is drawn at all, metres, the
## biggest of each (`vanish` heights of it: SHADER_impostor's vanish_heights).
## `_repack_step` leaves a kind out of the far buffers of tiles beyond it.
static func _card_reaches(firs: Array, vanish: float, biggest: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for fir: String in firs:
		out.append(vanish * float((FirData.CARDS[fir]["rows"] as Array)[8]) * biggest)
	return out


func _build_layers() -> void:
	# THE FIRS' LEAVES, every level of every one: one picture (tools/build_fir_atlas.py:
	# the photographed sprigs, whole limbs composed of them, and a strip of bark),
	# one material. (FIR_TINT is the atlas tool's LEAF_TINT: the wood painted
	# into the limbs' pictures, and the far levels' trunks, are coloured for it.)
	var needles := _shader_mat("res://shaders/SHADER_foliage.gdshader", {
		"albedo_tex": load("res://assets/fir/textures/fir_atlas_basecolor.png"),
		"tint": FIR_TINT, "wind_bend": 0.55, "wind_flutter": 0.04,
		"backlight": Color(0.1, 0.14, 0.05)})
	var bark := _shader_mat("res://shaders/SHADER_bark.gdshader", {
		"albedo_tex": load("res://assets/fir/textures/pine_bark_basecolor.jpg"),
		"normal_tex": load("res://assets/fir/textures/pine_bark_normal.jpg"),
		"orm_tex": load("res://assets/fir/textures/pine_bark_orm.jpg"), "wind_bend": 0.55})
	var frond := _shader_mat("res://shaders/SHADER_foliage.gdshader", {
		"albedo_tex": load("res://assets/fern/textures/fern_frond_basecolor.png"),
		"tint": Color(0.8, 0.9, 0.7), "alpha_cut": 0.4, "roughness": 0.65,
		"wind_bend": 0.07, "wind_flutter": 0.02, "backlight": Color(0.2, 0.26, 0.06)})

	# (A TREE HANDS OVER BY THE CLOCK: see SHADERINC_lod_fade's lod_timed, and `_lod_eye`.)
	for mat: ShaderMaterial in [needles, bark]:
		mat.set_shader_parameter("lod_timed", true)

	# --- trees: meshes near, one card each far
	var tree_kinds: Array[Dictionary] = []
	for fir: String in FIRS:
		# The trunk, to walk into: a post as thick as this fir's foot.
		var trunk := CylinderShape3D.new()
		trunk.radius = TRUNKS[FIRS.find(fir)] * 1.2
		trunk.height = 8.0
		tree_kinds.append({"lods": _fir_meshes(fir, bark, needles), "shape": trunk, "shape_lift": 4.0})
	_layers.append({
		# FIVE LEVELS: the four meshes hand over at these distances, then from
		# `radius` (TREE_MESH_REACH) the far card, which is the picture of the
		# nearest mesh. (`cross_reach` is where a second set of cards used to
		# take over from the first: out of reach now, so there is one set.)
		"name": "trees", "tile": 32.0, "radius": TREE_MESH_REACH * _scale, "stride": STRIDE,
		"dists": [9.0 * _scale, 18.0 * _scale, 32.0 * _scale],
		"shadow_lods": 4 if quality > 0 else 3,
		"kinds": tree_kinds, "place": _place_trees, "prefill": true,
		"cross_reach": 1.0e5, "height": 50.0, "collide": true,
		"far_cards": _fir_cards(FIRS, 0.0),
		# Each tree picks its own level (see _near_update): not a tile at a time.
		"near_field": true, "timed": true,
	})

	# --- the young wood: saplings and young firs, in thickets (`_place_young`).
	# Not felled and not walked into. Three levels (a sapling has two), then
	# the far card, and that only as far as the tree is worth drawing at all
	# (YOUNG_VANISH heights of it).
	var young_kinds: Array[Dictionary] = []
	for fir: String in YOUNG_FIRS:
		young_kinds.append({"lods": _fir_meshes(fir, bark, needles)})
	_layers.append({
		"name": "young", "tile": 32.0, "radius": YOUNG_MESH_REACH * _scale, "stride": STRIDE,
		"dists": [10.0 * _scale, 22.0 * _scale],
		"shadow_lods": 2 if quality > 0 else 1,
		"kinds": young_kinds, "place": _place_young, "prefill": true,
		"cross_reach": 1.0e5, "height": 12.0,
		"far_cards": _fir_cards(YOUNG_FIRS, YOUNG_VANISH),
		"far_reach": _card_reaches(YOUNG_FIRS, YOUNG_VANISH, YOUNG_SIZE_MOST),
		"near_field": true, "timed": true,
	})

	# --- ferns: three meshes, then their own impostors, then nothing
	var fern_kinds: Array[Dictionary] = []
	for fern in FERNS:
		var lods: Array = []
		for i in 3:
			var m := _mesh_of("res://assets/fern/%s/%s_lod%d.gltf" % [fern, fern, i])
			m.surface_set_material(0, frond)
			lods.append(m)
		var atlas := "res://assets/fern/textures/impostors/%s_impostor_" % fern
		# (Far off, the crossed cards: sixteen triangles, where the nearest mesh is three hundred.)
		# (And of its four cards the two that cross square: eight triangles. Past
		# twenty metres there are thousands of these in the wood, 140,000
		# triangles of them measured, and two cards read as a fern from there.)
		var cross := _two_cards(_mesh_of("res://assets/fern/%s/%s_lod3_cross.gltf" % [fern, fern]))
		cross.surface_set_material(0, _shader_mat("res://shaders/SHADER_impostor.gdshader", {
			"albedo_tex": load(atlas + "basecolor.png"),
			"tint": Color(0.85, 0.95, 0.75)}))
		lods.append(cross)
		fern_kinds.append({"lods": lods})
	_layers.append({
		# (Nearer hand-overs than they had, 9, 24 and 50 m out to 95: there are
		# thousands of ferns in view and they were 90,000 triangles of the frame.
		# And no shadows of their own: under the trees' they do not show.)
		"name": "ferns", "tile": 20.0, "radius": 68.0 * _scale, "stride": STRIDE,
		"dists": [6.0 * _scale, 12.0 * _scale, 22.0 * _scale], "shadow_lods": 0,
		"kinds": fern_kinds, "prefill": true, "place": _place_ferns, "height": 2.0, "near_field": true,
	})

	# (No plain bushes: the only bushes are the berry bushes, SCRIPT_berry_bushes.gd.)

	# --- seaweed, under the mere
	var weed := _shader_mat("res://shaders/SHADER_foliage.gdshader", {
		"albedo_tex": load("res://assets/seaweed/textures/seaweed_atlas_basecolor.png"),
		"tint": Color(0.4, 0.5, 0.26), "alpha_cut": 0.4, "roughness": 0.22, "specular": 0.45,
		"wind_bend": 1.5, "wind_flutter": 0.08, "atlas_columns": 2.0, "push_bend": 0.45,
		"backlight": Color(0.1, 0.16, 0.04)})
	_layers.append({
		# (Measured from the shore, tests/TIME_draws.gd: 290,000 triangles of weed,
		# nearly all of it past where its bands can be told apart through water.)
		"name": "seaweed", "tile": 24.0, "radius": 80.0 * _scale, "stride": STRIDE_CUSTOM,
		"dists": [10.0 * _scale, 24.0 * _scale], "shadow_lods": 0,
		"kinds": [{"lods": [_seaweed_mesh(weed, 5), _seaweed_mesh(weed, 2), _seaweed_mesh(weed, 1)]}],
		"prefill": true, "place": _place_seaweed, "height": 8.0,
	})

	# --- boulders
	var rock: Material = load("res://materials/MAT_boulder.tres")
	var boulder_kinds: Array[Dictionary] = []
	for b in BOULDERS:
		# Every level the simplifier makes from the finest of the boulder's own
		# (MeshLods): eight or so, each held only as near as it is worth.
		var lod0 := _mesh_of("res://assets/boulder/%s/%s_lod0.gltf" % [b, b])
		lod0.surface_set_material(0, rock)
		var chain: Array = MeshLods.chain(lod0, 12)
		# FOUR LEVELS OF THE EIGHT OR SO, and not the finest: every level of every
		# kind is a draw (there are ten kinds), and the boulders were 85 draws and
		# 180,000 triangles of the frame at the phone's preset.
		var lods: Array = chain
		if chain.size() > 4:
			lods = []
			for j in 4:
				lods.append(chain[1 + int(round(float(j) * float(chain.size() - 2) / 3.0))])
		boulder_kinds.append({"lods": lods, "shape": (chain[mini(4, chain.size() - 1)] as ArrayMesh).create_convex_shape(true, true),
				"shape_lift": 0.0})
	# AND THE SAME FIVE AGAIN AS FRESH-DUG ROCK (kinds DEBRIS_KIND and up): what
	# the shuttle tore out of the ground coming down. Never weathered and never
	# grown over: pale, clean stone, no moss, its broken faces still bright.
	var dug := (rock as ShaderMaterial).duplicate() as ShaderMaterial
	dug.set_shader_parameter("moss_amount", 0.0)
	dug.set_shader_parameter("rock_tint", Color(2.15, 1.95, 1.65))
	dug.set_shader_parameter("macro_variation", 0.25)
	dug.set_shader_parameter("ground_occlusion_height", 0.2)
	for i in BOULDERS.size():
		var fresh: Array = []
		for m: ArrayMesh in boulder_kinds[i]["lods"]:
			var copy := m.duplicate() as ArrayMesh
			copy.surface_set_material(0, dug)
			fresh.append(copy)
		boulder_kinds.append({"lods": fresh, "shape": boulder_kinds[i]["shape"], "shape_lift": 0.0})
	var steps: Array = []
	for d in MeshLods.distances((boulder_kinds[0]["lods"] as Array).size(), 3.0, 2.4):
		steps.append(float(d) * _scale)
	_layers.append({
		# (Past `radius` the bigger boulders are still drawn, island-wide, at their
		# simplest: `_far_rocks`. Rocks never go.)
		"name": "boulders", "tile": 32.0, "radius": maxf(160.0 * _scale, float(steps.back()) * 1.2), "stride": STRIDE,
		"dists": steps, "shadow_lods": 1,
		"kinds": boulder_kinds, "prefill": true, "place": _place_boulders, "height": 8.0, "collide": true,
		"near_field": true,
	})

	# --- beach grass: the dunes behind the mere's beach (FlowTerrain.dune), tall
	# clumps of it, three crossed cards each cut from the user's photos (five
	# clumps side by side in one atlas, assets/beach_grass), swaying a long way.
	var dune_reach := 170.0 * _scale
	var marram := _shader_mat("res://shaders/SHADER_foliage.gdshader", {
		"albedo_tex": load("res://assets/beach_grass/beach_grass_atlas.png"),
		"tint": Color(0.92, 0.92, 0.86), "alpha_cut": 0.42, "roughness": 0.75,
		"wind_bend": 0.45, "wind_flutter": 0.06, "atlas_columns": 5.0, "push_bend": 0.5,
		"backlight": Color(0.07, 0.06, 0.03), "specular": 0.05,
		"fade_start": dune_reach * 0.8, "fade_end": dune_reach * 0.98,
		# (Walked into, it dissolves as the bushes do, from just short of touching it.)
		"near_gone": 0.3, "near_solid": 1.0})
	_layers.append({
		"name": "beach_grass", "tile": 24.0, "radius": dune_reach, "stride": STRIDE_CUSTOM,
		"dists": [], "shadow_lods": 0,
		"kinds": [{"lods": [_cards_mesh(marram, 3)]}],
		"prefill": true, "place": _place_beach_grass, "height": 2.5,
	})

	# --- grass: crossed quads cut from the clump photos, one atlas, one draw per tile
	var reach := 62.0 * _scale
	var blades := _shader_mat("res://shaders/SHADER_foliage.gdshader", {
		"albedo_tex": load("res://assets/grass/textures/grass_atlas_basecolor.png"),
		# (Three-quarters of the way to the green of the meadow ground it stands in,
		# leafy_grass as the terrain draws it: the blades also take light through
		# their leaves, which the ground does not.)
		"tint": Color(0.78, 0.88, 0.64), "alpha_cut": 0.36, "roughness": 0.7,
		"wind_bend": 0.16, "wind_flutter": 0.04, "atlas_columns": 3.0, "push_bend": 0.3,
		"backlight": Color(0.035, 0.05, 0.015), "specular": 0.04, "thin_start": reach * THIN_FROM, "thin_end": reach * THIN_TO, "thin_keep": 0.22,
		"thin_fade": THIN_FADE, "fade_start": reach * 0.75, "fade_end": reach * 0.98})
	_blades = blades
	_thin = {"start": reach * THIN_FROM, "end": reach * THIN_TO, "keep": 0.22, "share": 1.0}
	_layers.append({
		"name": "grass", "tile": 10.0, "radius": reach, "stride": STRIDE_CUSTOM,
		"dists": [], "shadow_lods": 0,
		"kinds": [{"lods": [_grass_mesh(blades)]}], "prefetch": 70.0, "place": _place_grass, "height": 1.5,
		# (Kept packed small, and opened out when a tile is drawn: `_pack_grass`.)
		"packed": true,
	})

	for layer in _layers:
		layer["tiles"] = {}          # Vector2i -> {bufs, lods: {level: [mmi per kind]}}
		layer["unpacked"] = {}       # (grass) tile -> [clumps, lots, from what]: opened out, not yet drawn
		layer["unpacking"] = {}      # (grass) tile -> true while a worker has it
		layer["cache"] = {}          # Vector2i -> bufs, kept once placed
		layer["asked"] = {}
		layer["cam_tile"] = Vector2i(1 << 30, 0)
		# As built, so the graphics menu can scale them (see apply_view).
		layer["radius0"] = layer["radius"]
		layer["dists0"] = (layer["dists"] as Array).duplicate()
		layer["shadow_lods0"] = layer["shadow_lods"]
		if layer.has("cross_reach"):
			layer["cross0"] = layer["cross_reach"]
		var holder := Node3D.new()
		holder.name = String(layer["name"]).capitalize()
		add_child(holder)
		layer["holder"] = holder
		if layer.has("cross_reach"):
			layer["far"] = _far_instances(layer, holder)


var _blades: ShaderMaterial
## HOW THE GRASS THINS WITH DISTANCE (SHADER_foliage's thin_*): it is all there
## to `THIN_FROM` of its reach, and down to its far share by `THIN_TO`; a clump
## dissolves over the last `THIN_FADE` of its lot. `_thin` is those as they
## stand now (start, end, keep, share), for `_grass_shown`.
const THIN_FROM := 0.2
const THIN_TO := 0.7
const THIN_FADE := 0.12
var _thin := {}


## How many of a tile's `lots` (its clumps' lots, in order, 0 to 255) can be
## drawn at all with the nearest of them `near` metres off: the rest are not
## sent to the card. (The shader does the same sum clump by clump.)
func _grass_shown(lots: PackedByteArray, near: float) -> int:
	if _thin.is_empty():
		return lots.size()
	var share := float(_thin["share"]) * lerpf(1.0, float(_thin["keep"]), smoothstep(float(_thin["start"]), float(_thin["end"]), near))
	var under := share * (1.0 + THIN_FADE) * 255.0
	return lots.size() if under > 255.0 else lots.bsearch(int(ceil(under)))


## THE GRAPHICS MENU'S HAND ON THE PLANTS. Each is a multiple of what the layers
## were built with: `veg` how far the plant meshes are drawn, `lod` how far each
## level of detail is held before the next takes over, `impostor` how far the
## trees' crossed cards reach before the flat boards, `grass` how far the grass
## runs. `grass_keep` is the share of grass clumps drawn; `grass_far` the share
## of THOSE still drawn at the far end of it (the grass thins with distance);
## `shadows` whether plants cast any. Everything open is closed and reopened to
## the new distances.
func apply_view(veg: float, lod: float, impostor: float, grass: float, grass_keep: float, shadows: bool, grass_far := 0.22,
		grass_thick := THIN_FROM) -> void:
	# (The grass is at its full density out to `grass_thick` of its reach, and
	# down to its far share half the rest of the way on.)
	var thin_from := clampf(grass_thick, 0.05, 0.7)
	var thin_to := thin_from + (0.98 - thin_from) * 0.6
	for layer in _layers:
		var radius0 := float(layer["radius0"])
		if String(layer["name"]) == "grass":
			var reach := radius0 * grass
			layer["radius"] = reach
			if _blades != null:
				_blades.set_shader_parameter("thin_start", reach * thin_from)
				_blades.set_shader_parameter("thin_end", reach * thin_to)
				_blades.set_shader_parameter("thin_keep", grass_far)
				_blades.set_shader_parameter("fade_start", reach * 0.75)
				_blades.set_shader_parameter("fade_end", reach * 0.98)
				_blades.set_shader_parameter("keep_share", grass_keep)
				_thin = {"start": reach * thin_from, "end": reach * thin_to, "keep": grass_far, "share": grass_keep}
		else:
			var dists: Array = []
			for d in layer["dists0"]:
				dists.append(float(d) * lod)
			# The last hand-over has to fall inside what is drawn at all.
			var radius := radius0 * veg
			if not dists.is_empty():
				radius = maxf(radius, float(dists[-1]) * 1.15)
			layer["dists"] = dists
			layer["radius"] = radius
			if layer.has("cross0"):
				layer["cross_reach"] = maxf(float(layer["cross0"]) * impostor, radius * 1.3)
		layer["shadow_lods"] = int(layer["shadow_lods0"]) if shadows else 0
		layer["rebin"] = true
		layer["levels_due"] = true
		var tiles: Dictionary = layer["tiles"]
		for key in tiles:
			var held: Dictionary = tiles[key]["lods"]
			for level in held:
				_close_level(held[level])
			held.clear()
		if layer.has("far"):
			var mms: Dictionary = layer["far"]["mms"]
			for slot in mms:
				var mmi: MultiMeshInstance3D = mms[slot]
				var cross_reach := float(layer["cross_reach"])
				mmi.set_instance_shader_parameter(&"lod_in", cross_reach if slot.z % 2 == 1 else float(layer["radius"]))
				mmi.set_instance_shader_parameter(&"lod_out", 0.0 if slot.z % 2 == 1 else cross_reach)
		layer["cam_tile"] = Vector2i(1 << 30, 0)


## Two quads crossed at right angles, a metre tall and a metre wide, rooted at the
## origin, with one upward normal. The foliage shader draws both faces of each.
static func _grass_mesh(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var a := PI * 0.5 * k + 0.3
		var dx := Vector3(cos(a), 0, sin(a)) * 0.5
		var corners := [[-dx, Vector2(0.001, 1)], [dx, Vector2(0.999, 1)],
				[dx + Vector3.UP, Vector2(0.999, 0)], [-dx + Vector3.UP, Vector2(0.001, 0)]]
		for order in [[0, 1, 2, 0, 2, 3]]:
			for i in order:
				var uv: Vector2 = corners[i][1]
				st.set_normal(Vector3(0, 1, 0))
				st.set_uv(uv)
				st.set_uv2(Vector2(1.0 - uv.y, 0.0))
				st.set_color(Color.WHITE * (0.6 + 0.4 * (1.0 - uv.y)))
				st.add_vertex(corners[i][0])
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


## `cards` crossed cards a metre wide and a metre tall, rooted at the origin, the
## whole of the texture on each (a tall clump: its instances are scaled narrower).
static func _cards_mesh(mat: Material, cards: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in cards:
		var a := PI * float(k) / float(cards) + 0.3
		var dx := Vector3(cos(a), 0, sin(a)) * 0.5
		var corners := [[-dx, Vector2(0.001, 1)], [dx, Vector2(0.999, 1)],
				[dx + Vector3.UP, Vector2(0.999, 0)], [-dx + Vector3.UP, Vector2(0.001, 0)]]
		for i in [0, 1, 2, 0, 2, 3]:
			var uv: Vector2 = corners[i][1]
			st.set_normal(Vector3(0, 1, 0))
			st.set_uv(uv)
			st.set_uv2(Vector2(1.0 - uv.y, 0.0))
			st.set_color(Color.WHITE * (0.6 + 0.4 * (1.0 - uv.y)))
			st.add_vertex(corners[i][0])
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


## A frond of seaweed a metre tall and half a metre across, rooted at the origin:
## two crossed cards, cut into bands up their height so they can sway.
## Of a mesh of crossed cards (each card a quad, front then back faces), the
## cards whose faces look along x or z only: the two that cross square.
static func _two_cards(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var from: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, from.size(), 3):
		var n := normals[from[i]]
		if absf(n.x) < 0.05 or absf(n.z) < 0.05:
			kept.append_array([from[i], from[i + 1], from[i + 2]])
	if kept.is_empty() or kept.size() == from.size():
		return mesh
	arrays[Mesh.ARRAY_INDEX] = kept
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func _seaweed_mesh(mat: Material, bands: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var a := PI * 0.5 * float(k) + 0.4
		var ax := Vector3(cos(a), 0, sin(a)) * 0.25
		for i in bands:
			var y0 := float(i) / float(bands)
			var y1 := float(i + 1) / float(bands)
			# The frond arcs over as it rises (the current has leaned it), so it is not a post.
			var b0 := Vector3(0.34 * y0 * y0, 0.0, 0.1 * sin(y0 * 4.0))
			var b1 := Vector3(0.34 * y1 * y1, 0.0, 0.1 * sin(y1 * 4.0))
			var c := [[-ax + Vector3.UP * y0 + b0, Vector2(0.001, 1.0 - y0)], [ax + Vector3.UP * y0 + b0, Vector2(0.999, 1.0 - y0)],
					[ax + Vector3.UP * y1 + b1, Vector2(0.999, 1.0 - y1)], [-ax + Vector3.UP * y1 + b1, Vector2(0.001, 1.0 - y1)]]
			for j in [0, 1, 2, 0, 2, 3]:
				var pos: Vector3 = c[j][0]
				st.set_normal(Vector3(0, 1, 0))
				st.set_uv(c[j][1])
				st.set_uv2(Vector2(clampf(pos.y, 0.0, 1.0) * clampf(pos.y, 0.0, 1.0), 0.0))        # the tip swings, the root holds
				st.set_color(Color.WHITE * (0.6 + 0.4 * pos.y))
				st.add_vertex(pos)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


## UNDER THE MERE: where the seaweed and the sunken rocks gather. Clumps sit on a
## lattice (nearly every cell has one, and they run into each other: the bed is
## more weed than not), each with its own middle, reach and vigour.
## Returns (metres from the nearest clump's middle, that clump's reach, its vigour
## 0..1), or a reach of 0 where there is none near.
static func clump_at(x: float, z: float) -> Vector3:
	var cell := 17.0
	var cx := int(floor(x / cell))
	var cz := int(floor(z / cell))
	var best := Vector3(1e9, 0.0, 0.0)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var ix := cx + dx
			var iz := cz + dz
			if _hash(ix, iz, 101) > 0.9:
				continue
			var mid := Vector2((float(ix) + 0.15 + 0.7 * _hash(ix, iz, 102)) * cell, (float(iz) + 0.15 + 0.7 * _hash(ix, iz, 103)) * cell)
			var d := mid.distance_to(Vector2(x, z))
			if d < best.x:
				best = Vector3(d, 5.0 + 8.5 * _hash(ix, iz, 104), 0.4 + 0.6 * _hash(ix, iz, 105))
	return best


func _far_instances(_layer: Dictionary, holder: Node3D) -> Dictionary:
	# Filled by `_repack_far`: one MultiMesh per (impostor, FAR_CELL square of
	# island), each with that square's bounds, so the far forest is frustum- and
	# occlusion-culled square by square instead of being one island-wide draw.
	# (`tiles`: each tile's plants as the cards want them, `_far_tile`.)
	return {"holder": holder, "mms": {}, "tiles": {}}


# ------------------------------------------------------------------ placement
# These run on worker threads. `f` is a private clone of the field.

static func _hash(x: int, z: int, salt: int) -> float:
	var h := (x * 73856093) ^ (z * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / float(0x1000000)


static func _smooth_noise(x: float, z: float, salt: int) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	return lerpf(lerpf(_hash(ix, iz, salt), _hash(ix + 1, iz, salt), fx),
			lerpf(_hash(ix, iz + 1, salt), _hash(ix + 1, iz + 1, salt), fx), fz)


# THE SAME NOISE, IN 32 BITS, so the terrain shader can work out exactly the same
# thing (SHADER_terrain.gdshader's `wood_zones`): GDScript's ints are 64-bit and a
# shader's 32, so every product is cut to 32 bits as a shader's would be.
static func _hash32(x: int, z: int, salt: int) -> float:
	const M := 0xFFFFFFFF
	var h := (((x & M) * 73856093) & M) ^ (((z & M) * 19349663) & M) ^ (((salt & M) * 83492791) & M)
	h = ((h ^ (h >> 13)) * 1274126177) & M
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / float(0x1000000)


static func _noise32(x: float, z: float, salt: int) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	return lerpf(lerpf(_hash32(ix, iz, salt), _hash32(ix + 1, iz, salt), fx),
			lerpf(_hash32(ix, iz + 1, salt), _hash32(ix + 1, iz + 1, salt), fx), fz)


## THE WOOD'S OWN PLACES, each 0..1 (only in the wood: see `_wood`): x, a DRIFT OF
## FERNS, thick, knee-deep, no grass under it; y, a CLEARING, bare leafy floor,
## nothing growing. The terrain shader paints the clearings' floor from this same
## arithmetic, so the bare ground is exactly where nothing grows.
static func wood_zones(x: float, z: float) -> Vector2:
	var fern := smoothstep(0.56, 0.68, _noise32(x / 38.0, z / 38.0, 81) * 0.7 + _noise32(x / 13.0, z / 13.0, 83) * 0.3)
	var clear := smoothstep(0.69, 0.77, _noise32(x / 30.0, z / 30.0, 82) * 0.75 + _noise32(x / 9.0, z / 9.0, 84) * 0.25)
	return Vector2(fern * (1.0 - clear), clear)


## THE PATCHES OF GRASS, 0 (bare ground between them) to 1 (turf), with a narrow
## edge. Grass grows in these and nowhere else (the user: "make the grass
## terrain splats tighter and higher contrast and larger, and only put grass in
## those areas, instead of everywhere"), and the terrain shader paints the turf
## from this same arithmetic (SHADERINC_ground_lay's `grass_patch`), so the
## green on the ground is exactly where the blades stand.
static func turf(x: float, z: float) -> float:
	return smoothstep(0.515, 0.54, _noise32(x / 44.0, z / 44.0, 85) * 0.72 + _noise32(x / 13.0, z / 13.0, 86) * 0.28)


## How much a point is in the wood (the field's forest), as the shader takes it.
static func _wood(forest: float) -> float:
	return smoothstep(0.15, 0.6, forest)


## MEADOWS: open ground among the trees, a few hundred metres across, where the
## forest stops and the grass grows thick. 0 in the wood, 1 well inside a meadow.
static func meadow(x: float, z: float) -> float:
	var n := _smooth_noise(x / 210.0, z / 210.0, 71) * 0.7 + _smooth_noise(x / 70.0, z / 70.0, 72) * 0.3
	var open := smoothstep(0.56, 0.66, n)
	if _glade.z > 0.0:
		# The one meadow that is put there: its edge ragged like the others'.
		var far := Vector2(x - _glade.x, z - _glade.y).length() + (_smooth_noise(x / 16.0, z / 16.0, 73) - 0.5) * 16.0
		open = maxf(open, 1.0 - smoothstep(_glade.z * 0.72, _glade.z, far))
	return open


## THE RINGS (the user's): the land is laid out in bands round each meadow. The
## meadow itself is GRASS; round it runs a band of FERNS, some twenty metres deep;
## and beyond that is the wood proper, TREES AND BUSHES mixed and thick. This is
## how far a point is into the wood from the nearest meadow's edge, in metres
## (roughly: the edge is a line of the meadows' noise, which climbs about a
## hundredth a metre), negative inside the meadow.
static func meadow_edge(x: float, z: float) -> float:
	var n := _smooth_noise(x / 210.0, z / 210.0, 71) * 0.7 + _smooth_noise(x / 70.0, z / 70.0, 72) * 0.3
	var e := (0.58 - n) * 100.0
	if _glade.z > 0.0:
		var far := Vector2(x - _glade.x, z - _glade.y).length() + (_smooth_noise(x / 16.0, z / 16.0, 73) - 0.5) * 16.0
		e = minf(e, far - _glade.z * 0.9)
	return e


## How much a point is in the band of ferns round a meadow, 0..1.
static func fern_ring(x: float, z: float) -> float:
	return ring_of(meadow_edge(x, z))


static func ring_of(e: float) -> float:
	return smoothstep(-3.0, 3.0, e) * (1.0 - smoothstep(FERN_BAND - 6.0, FERN_BAND + 2.0, e))


## How deep the band of ferns is, metres.
## HOW FAR A TREE IS A MESH, metres (at the vegetation distance's 1x); past it,
## a billboard. It was 140, with two more meshes of a few wide cards each from 55
## on: those never looked like the tree either side of them (the user: "one of
## the tree LODs is visually inconsistent with the others", then "work on even
## greater consistency with tree LODs", "optimize trees if possible"). The
## billboard is a picture of the nearest mesh itself, lit as it is, so from here
## out every tree is the same tree as the one beside the player, for two
## triangles in place of several hundred and one draw in place of two.
const TREE_MESH_REACH := 60.0
## The same for a sapling or a young fir, and how far off its card is drawn at
## all, in heights of the tree (a sapling as tall as a man is gone at 110 m, a
## young tree of eight metres at 500): there it is a dozen pixels of a phone's
## screen, among trees five times its height. And past that it is not in the
## far buffers either (`far_reach`): there are three of these to every tree, and
## a card that has shrunk to nothing still costs its ten corners.
const YOUNG_MESH_REACH := 44.0
const YOUNG_VANISH := 60.0
## The biggest `_place_young` makes one, of its kind's own size.
const YOUNG_SIZE_MOST := 1.22
const FERN_BAND := 22.0
## The squares the ferns clump in, metres, and how far in to its clump's middle
## a fern is drawn (0 not at all, 1 all on one spot).
const FERN_CLUMP := 7.2
const FERN_PULL := 0.62


## THE MEADOW BY THE WRECK: the first open ground you come to up the shore from
## where the shuttle went in, so there are cows to be found at once. (x, z, its
## reach in metres); a reach of 0 when there is none.
const GLADE_UP_SHORE := FlowTerrain.MEADOW_UP
const GLADE_REACH := 60.0
static var _glade := Vector3.ZERO


static func glade() -> Vector3:
	return _glade


static func _push(buf: PackedFloat32Array, basis: Basis, at: Vector3) -> void:
	buf.append_array([basis.x.x, basis.y.x, basis.z.x, at.x, basis.x.y, basis.y.y, basis.z.y, at.y,
			basis.x.z, basis.y.z, basis.z.z, at.z])


func _blank(layer: Dictionary) -> Array:
	var bufs: Array = []
	for i in (layer["kinds"] as Array).size():
		bufs.append(PackedFloat32Array())
	return bufs


func _place_trees(f: IslandField, layer: Dictionary, key: Vector2i) -> Array:
	var bufs := _blank(layer)
	var grid := 14.0
	var tile := float(layer["tile"])
	var pair := _stand_of(key)
	var x0 := float(key.x) * tile
	var z0 := float(key.y) * tile
	var c0x := int(floor(x0 / grid))
	var c0z := int(floor(z0 / grid))
	for cz in range(c0z, int(floor((z0 + tile) / grid)) + 1):
		for cx in range(c0x, int(floor((x0 + tile) / grid)) + 1):
			var x := (float(cx) + 0.15 + 0.7 * _hash(cx, cz, 1)) * grid
			var z := (float(cz) + 0.15 + 0.7 * _hash(cx, cz, 2)) * grid
			if x < x0 or x >= x0 + tile or z < z0 or z >= z0 + tile:
				continue
			if _on_path(x, z, 1.3):
				continue
			# (Nor in the dunes behind the mere's beach: the wood stops raggedly at them.)
			if dune(x, z) > 0.08 + 0.5 * _hash(cx, cz, 14):
				continue
			var s := f.sample(x, z)
			if not bool(s.get("on_land", false)):
				continue
			var surface := String(s.get("surface", ""))
			var from_stone := Vector2(x, z).distance_to(_islet)
			var want := lerpf(0.16, 0.9, float(s.get("forest", 0.0))) * density
			# (At the edge of the world the wood closes in: `rim_of`.)
			var rim := rim_of(s)
			if from_stone < _islet_radius:
				# The islet is deep wood whatever the field makes of its ground.
				if from_stone < _clearing:
					continue
				want = 0.95 * density
			elif (surface == "rock" and rim < 0.5) or surface == "sand" or float(s.get("flatten", 0.0)) > 0.3 \
					or float(s.get("flow_weight", 0.0)) > 0.3:
				continue
			want = maxf(want, 0.97 * rim * density)
			if float(s.get("slope", 0.0)) > STEEP * (1.6 if rim > 0.5 else 1.0) or CliffRocks.covers(x, z, 1.5):
				continue
			# (And not out by the island's edge: EDGE.)
			if float(s.get("mask", 1.0)) < EDGE * (0.85 + 0.5 * _hash(cx, cz, 9)):
				continue
			# Meadows are open: the wood thins at their edge and stops inside.
			if from_stone >= _islet_radius and rim < 0.5 and _hash(cx, cz, 8) < meadow(x, z) * 1.15:
				continue
			# (And few in the band of ferns round a meadow, or round the stone's.)
			if rim < 0.5 and _hash(cx, cz, 15) < 0.7 * maxf(fern_ring(x, z), ring_of(from_stone - _clearing)):
				continue
			if _hash(cx, cz, 3) > want:
				continue
			var pick := _hash(cx, cz, 4)
			var kind: int = pair[0] if pick < 0.58 else (pair[1] if pick < 0.87 else pair[2])
			var size := 0.85 + 0.3 * _hash(cx, cz, 5)
			# STAGE TWO: not where a rock lies (its trunk clear of the rock's foot).
			if _hits(ROCKS, f, x, z, float(TRUNKS[kind]) * size + 0.25):
				continue
			var basis := Basis(Vector3.UP, _hash(cx, cz, 6) * TAU)
			basis = Basis(Vector3(1, 0, 0), (_hash(cx, cz, 7) - 0.5) * 0.07) * basis
			_push(bufs[kind], basis.scaled(Vector3.ONE * size), Vector3(x, float(s["height"]) - 0.25 - float(s.get("slope", 0.0)) * 5.0, z))
	_place_rim(f, bufs, pair, x0, z0, tile)
	return bufs


## WHICH FIRS STAND IN A TILE: three of the sixteen. A stand is of an age, so
## the size is chosen by a slow hash and drifts across the island instead of
## being shuffled tree by tree: [most of them: one of the size's two ordinary
## firs, a good many: the other, or (in some tiles) one of the next size up,
## and a few: one of the size's two odd ones (the spire, the leaner, the fork,
## the broken top), the same one across a stand]. Few kinds in a place is few
## draws there, too.
static func _stand_of(key: Vector2i) -> Array:
	var size := clampi(int(_hash(key.x >> 1, key.y >> 1, 11) * 4.0), 0, 3)
	var first := size * 4
	var odd := first + 2 + (1 if _hash(key.x >> 1, key.y >> 1, 16) < 0.5 else 0)
	var other := first + ((key.x + 1) & 1)
	if _hash(key.x, key.y, 12) > 0.6:
		other = mini(size + 1, 3) * 4 + (key.y & 1)
	return [first + (key.x & 1), other, odd]


## THE YOUNG WOOD: saplings and young firs. They come up in THICKETS (a slow
## noise: here a patch of them, there none), thickest where the light gets in:
## at the edge of a meadow, in the band of ferns round it, where the wood is
## thin; fewer under deep wood, and only a stray one out in the grass. Not on the path, sand, rock, a cliff or the dunes, nor
## against a trunk or on a boulder. Each tile draws from two kinds of sapling
## and two of young tree, saplings the more.
const YOUNG_GRID := 4.6
func _place_young(f: IslandField, layer: Dictionary, key: Vector2i) -> Array:
	var bufs := _blank(layer)
	var grid := YOUNG_GRID
	var tile := float(layer["tile"])
	var turn := int(_hash(key.x >> 1, key.y >> 1, 81) * 4.0) & 3
	var saplings := [turn, (turn + 1 + (key.x & 1)) & 3]
	var young := [4 + ((turn + key.y) & 3), 4 + ((turn + 2 + (key.x & 1)) & 3)]
	var x0 := float(key.x) * tile
	var z0 := float(key.y) * tile
	for cz in range(int(floor(z0 / grid)), int(floor((z0 + tile) / grid)) + 1):
		for cx in range(int(floor(x0 / grid)), int(floor((x0 + tile) / grid)) + 1):
			# (Never more than seven in ten of the places, so most are passed over
			# before the ground is asked about.)
			var chance := _hash(cx, cz, 82)
			if chance > 0.7 * density:
				continue
			var x := (float(cx) + 0.1 + 0.8 * _hash(cx, cz, 83)) * grid
			var z := (float(cz) + 0.1 + 0.8 * _hash(cx, cz, 84)) * grid
			if x < x0 or x >= x0 + tile or z < z0 or z >= z0 + tile:
				continue
			var thicket := smoothstep(0.5, 0.74, _smooth_noise(x / 23.0, z / 23.0, 85) * 0.75 + _smooth_noise(x / 7.0, z / 7.0, 86) * 0.25)
			var edge := meadow_edge(x, z)
			# How much the place is a meadow's margin: just inside its edge and on
			# out through the ferns.
			var margin := smoothstep(-9.0, -1.0, edge) * (1.0 - smoothstep(FERN_BAND * 0.6, FERN_BAND + 10.0, edge))
			var open := smoothstep(-4.0, -16.0, edge)            # well out in the grass
			# (The most that could be wanted here, whatever the ground is.)
			var most := maxf(thicket * 0.7, margin * 0.42) * (1.0 - open) + 0.012
			if chance > most * density:
				continue
			if _on_path(x, z, 1.0) or dune(x, z) > 0.05:
				continue
			var s := f.sample(x, z)
			if not bool(s.get("on_land", false)):
				continue
			var surface := String(s.get("surface", ""))
			var rim := rim_of(s)
			var from_stone := Vector2(x, z).distance_to(_islet)
			if from_stone < _clearing:
				continue
			if (surface == "rock" and rim < 0.5) or surface == "sand" or float(s.get("flatten", 0.0)) > 0.3 \
					or float(s.get("flow_weight", 0.0)) > 0.3:
				continue
			if float(s.get("slope", 0.0)) > STEEP or CliffRocks.covers(x, z, 0.8):
				continue
			if float(s.get("mask", 1.0)) < EDGE * (0.85 + 0.5 * _hash(cx, cz, 87)):
				continue
			# Thickest where the wood is thin; under deep wood a thicket is half of one.
			var forest := float(s.get("forest", 0.0)) if from_stone >= _islet_radius else 0.9
			var want := maxf(thicket * lerpf(0.7, 0.36, forest), margin * 0.42) * (1.0 - open) + 0.012
			if chance > want * density:
				continue
			var pick := _hash(cx, cz, 88)
			var kind: int
			if pick < 0.64:
				kind = saplings[0] if pick < 0.4 else saplings[1]
			else:
				kind = young[0] if pick < 0.86 else young[1]
			var size := 0.72 + (YOUNG_SIZE_MOST - 0.72) * _hash(cx, cz, 89)
			var trunk := float(FirData.YOUNG_TRUNKS[kind]) * size
			# (Clear of a rock, and of a tree's trunk by a stride.)
			if _hits(ROCKS, f, x, z, trunk + 0.3) or _hits(TREES, f, x, z, trunk + 0.7):
				continue
			var basis := Basis(Vector3.UP, _hash(cx, cz, 90) * TAU)
			basis = Basis(Vector3(1, 0, 0), (_hash(cx, cz, 91) - 0.5) * 0.12) * basis
			_push(bufs[kind], basis.scaled(Vector3.ONE * size), Vector3(x, float(s["height"]) - 0.03 - float(s.get("slope", 0.0)) * 1.2, z))
	return bufs


## How far into the wood at the island's edge a sample is, 0..1 (`RIM_*`).
static func rim_of(s: Dictionary) -> float:
	if not bool(s.get("on_land", false)) or float(s.get("mask", 1.0)) > RIM_MASK:
		return 0.0
	var h := float(s["height"])
	var inward := 1.0 - smoothstep(RIM_MASK * 0.8, RIM_MASK, float(s.get("mask", 1.0)))
	return inward * (1.0 - smoothstep(RIM_SEA + RIM_TOP * 0.5, RIM_SEA + RIM_TOP, h)) \
			* (1.0 - smoothstep(RIM_SEA - RIM_UNDER * 0.6, RIM_SEA - RIM_UNDER, h))


## THE RIM'S OWN TREES, on the closer grid, between the ordinary ones: where
## the wood at the edge is (`rim_of`), all but every spot that is not a path,
## water, a rock or a trunk already.
func _place_rim(f: IslandField, bufs: Array, pair: Array, x0: float, z0: float, tile: float) -> void:
	var grid := RIM_GRID
	for cz in range(int(floor(z0 / grid)), int(floor((z0 + tile) / grid)) + 1):
		for cx in range(int(floor(x0 / grid)), int(floor((x0 + tile) / grid)) + 1):
			var x := (float(cx) + 0.1 + 0.8 * _hash(cx, cz, 71)) * grid
			var z := (float(cz) + 0.1 + 0.8 * _hash(cx, cz, 72)) * grid
			if x < x0 or x >= x0 + tile or z < z0 or z >= z0 + tile:
				continue
			if _on_path(x, z, 1.3):
				continue
			var s := f.sample(x, z)
			var rim := rim_of(s)
			if rim <= 0.0 or _hash(cx, cz, 73) > rim * 0.92 * density:
				continue
			if float(s.get("flatten", 0.0)) > 0.3 or float(s.get("flow_weight", 0.0)) > 0.3 \
					or String(s.get("surface", "")) == "sand" or float(s.get("slope", 0.0)) > STEEP * 1.6 \
					or CliffRocks.covers(x, z, 1.5):
				continue
			var pick := _hash(cx, cz, 74)
			var kind: int = pair[0] if pick < 0.56 else (pair[1] if pick < 0.9 else pair[2])
			var size := 0.8 + 0.4 * _hash(cx, cz, 75)
			if _hits(ROCKS, f, x, z, float(TRUNKS[kind]) * size + 0.25):
				continue
			var basis := Basis(Vector3.UP, _hash(cx, cz, 76) * TAU)
			basis = Basis(Vector3(1, 0, 0), (_hash(cx, cz, 77) - 0.5) * 0.07) * basis
			_push(bufs[kind], basis.scaled(Vector3.ONE * size), Vector3(x, float(s["height"]) - 0.25 - float(s.get("slope", 0.0)) * 5.0, z))


func _place_ferns(f: IslandField, layer: Dictionary, key: Vector2i) -> Array:
	var bufs := _blank(layer)
	var grid := 2.4
	var tile := float(layer["tile"])
	var x0 := float(key.x) * tile
	var z0 := float(key.y) * tile
	var kinds := [int(_hash(key.x, key.y, 21) * 4.0) % 4, int(_hash(key.x, key.y, 22) * 3.0) % 3]
	var n := int(round(tile / grid))
	# (Is any of this tile in the wood round the island's edge? Its corners and its middle.)
	var tile_rim := 0.0
	for corner: Vector2 in [Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		tile_rim = maxf(tile_rim, rim_of(f.sample(x0 + corner.x * tile, z0 + corner.y * tile)))
	for iz in n:
		for ix in n:
			var cx := key.x * n + ix
			var cz := key.y * n + iz
			# Ferns come in drifts: a slow hash decides where they are thick.
			var drift := _hash(cx >> 2, cz >> 2, 23) * 0.6 + _hash(cx >> 4, cz >> 4, 24) * 0.4
			var x := x0 + (float(ix) + _hash(cx, cz, 26)) * grid
			var z := z0 + (float(iz) + _hash(cx, cz, 27)) * grid
			# IN TIGHT CLUMPS (the user: "also clump ferns tighter"). The ground is
			# cut into squares of FERN_CLUMP metres; three in five hold a clump,
			# somewhere in their middle, and a fern of such a square is drawn most
			# of the way in to it. The rest hold the odd stray and no more.
			var gx := floori(x / FERN_CLUMP)
			var gz := floori(z / FERN_CLUMP)
			var clumped := _hash(gx, gz, 38) < 0.6
			if clumped:
				x = lerpf(x, (float(gx) + 0.3 + 0.4 * _hash(gx, gz, 39)) * FERN_CLUMP, FERN_PULL)
				z = lerpf(z, (float(gz) + 0.3 + 0.4 * _hash(gx, gz, 40)) * FERN_CLUMP, FERN_PULL)
				# (Kept in its own tile: the grass's mask looks for a fern in the tile it was sown in.)
				x = clampf(x, x0, x0 + tile - 0.01)
				z = clampf(z, z0, z0 + tile - 0.01)
			elif _hash(cx, cz, 41) > 0.1:
				continue
			# THE FERNS ARE THE BAND ROUND A MEADOW (`fern_ring`), thick there. Deep
			# in the wood, among the trees and bushes, only the odd drift of them;
			# out in the meadow's grass, none.
			# AND THE WOOD ROUND THE ISLAND'S EDGE (`rim_of`; the user: "make sure
			# forest surrounding island has significant understory bushes and
			# ferns"): thick with them under its trees, meadow's noise or no.
			# (Asked of the ground only in tiles that are in that wood.)
			var s := {}
			var rim := 0.0
			if tile_rim > 0.25:
				s = f.sample(x, z)
				rim = rim_of(s)
			# (AND THE ISLET'S RING OF WOOD, the same: its ground is levelled and,
			# by the meadows' noise, a meadow, and had no fern in it.)
			var from_islet := Vector2(x, z).distance_to(_islet)
			var on_islet := from_islet >= _clearing and from_islet < _islet_radius
			if on_islet:
				rim = maxf(rim, 0.9)
			var edge := minf(meadow_edge(x, z), from_islet - _clearing)
			if rim <= 0.5 and edge < -3.0 - 4.0 * _hash(cx, cz, 32):
				continue
			var ring := ring_of(edge)
			var zones := wood_zones(x, z)
			if rim <= 0.5 and zones.y > 0.35 and ring < 0.5:
				continue
			# (Half as likely again in a clump, for the squares that have none.)
			if _hash(cx, cz, 25) > maxf(maxf(maxf((drift - 0.28) * 1.5, zones.x * 1.4) * 0.45, ring * 1.3), rim * 0.6) * density \
					* (1.5 if clumped else 1.0):
				continue
			if _on_path(x, z, 1.3) or dune(x, z) > 0.05:
				continue
			if s.is_empty():
				s = f.sample(x, z)
			if not bool(s.get("on_land", false)):
				continue
			var surface := String(s.get("surface", ""))
			if surface == "rock" or surface == "sand":
				continue
			# (None on a cliff's face, ROCK_FACE, nor in a cliff's rock.)
			if float(s.get("slope", 0.0)) > STEEP * (1.6 if rim > 0.5 else 1.0) or CliffRocks.covers(x, z, 0.4) \
					or float(s.get("mask", 1.0)) < EDGE * (0.8 + 0.5 * _hash(cx, cz, 37)) \
					or float(s.get("flow_weight", 0.0)) > 0.4 \
					or (float(s.get("flatten", 0.0)) > 0.25 and not on_islet):
				continue
			if ring < 0.5 and not on_islet and _hash(cx, cz, 28) > 0.3 + 0.7 * float(s.get("forest", 0.0)):
				continue
			var kind: int = kinds[0] if _hash(cx, cz, 29) < 0.6 else kinds[1]
			var size := 0.75 + 0.6 * _hash(cx, cz, 30)
			# STAGE THREE (a fern is a bush): not in a rock, not against a trunk.
			if _hits(ROCKS, f, x, z, 0.2) or _hits(TREES, f, x, z, 0.4):
				continue
			var basis := Basis(Vector3.UP, _hash(cx, cz, 31) * TAU).scaled(Vector3.ONE * size)
			_push(bufs[kind], basis, Vector3(x, float(s["height"]) - 0.03, z))
			# In a drift, they crowd: a second fern beside the first.
			var wood := _wood(float(s.get("forest", 0.0)))
			if maxf(zones.x * wood, ring) > 0.5 and _hash(cx, cz, 33) < maxf(zones.x, ring * 0.85):
				var x2 := x + grid * 0.6 * (_hash(cx, cz, 34) - 0.5)
				var z2 := z + grid * 0.3
				var size2 := 0.85 + 0.6 * _hash(cx, cz, 35)
				if _hits(ROCKS, f, x2, z2, 0.2) or _hits(TREES, f, x2, z2, 0.4):
					continue
				_push(bufs[kind], Basis(Vector3.UP, _hash(cx, cz, 36) * TAU).scaled(Vector3.ONE * size2),
						Vector3(x2, f.height_at(x2, z2, float(s["height"])) - 0.03, z2))
	return bufs



func _place_seaweed(f: IslandField, layer: Dictionary, key: Vector2i) -> Array:
	var buf := PackedFloat32Array()
	if _mere_reach <= 0.0:
		return [buf]
	var grid := 0.5
	var tile := float(layer["tile"])
	var x0 := float(key.x) * tile
	var z0 := float(key.y) * tile
	if Vector2(x0 + tile * 0.5, z0 + tile * 0.5).distance_to(_islet) > _mere_reach + tile:
		return [buf]
	var n := int(round(tile / grid))
	for iz in n:
		for ix in n:
			var cx := key.x * n + ix
			var cz := key.y * n + iz
			var x := x0 + (float(ix) + _hash(cx, cz, 111)) * grid
			var z := z0 + (float(iz) + _hash(cx, cz, 112)) * grid
			var c := clump_at(x, z)
			# Thick in the middle of a clump, thinning toward its edge; and the fronds
			# themselves shorten the same way, tall at the heart, small outside. Between
			# the clumps the bed is not bare: short weed, thinly, everywhere.
			var inward := maxf(1.0 - c.x / c.y, 0.0) if c.y > 0.0 else 0.0
			var rich := c.z
			var stand := false           # one of the wreck's own stands of weed
			# ROUND THE WRECK THE WEED IS THICK: besides the bed's own clumps, a
			# stand of it in most of the 9 m squares within WRECK_WEED of the
			# shuttle, each a few metres across, tall at its heart.
			if _crash != null:
				var from_wreck := Vector2(x, z).distance_to(_wreck)
				if from_wreck < WRECK_WEED:
					var sx := int(floor(x / 9.0))
					var sz := int(floor(z / 9.0))
					for oz in range(-1, 2):
						for ox in range(-1, 2):
							if _hash(sx + ox, sz + oz, 131) > 0.72:
								continue
							var mid := Vector2((float(sx + ox) + 0.2 + 0.6 * _hash(sx + ox, sz + oz, 132)) * 9.0,
									(float(sz + oz) + 0.2 + 0.6 * _hash(sx + ox, sz + oz, 133)) * 9.0)
							var reach := 2.6 + 3.4 * _hash(sx + ox, sz + oz, 134)
							var into := 1.0 - Vector2(x, z).distance_to(mid) / reach
							# (Thinning out toward the edge of the wreck's ground.)
							into *= 1.0 - smoothstep(WRECK_WEED * 0.7, WRECK_WEED, from_wreck)
							if into > inward * rich:
								inward = into
								rich = 1.0
								stand = true
			if _hash(cx, cz, 113) > inward * (0.35 + inward) * 1.25 * rich * density + 0.07 * density:
				continue
			# THE SHUTTLE WENT THROUGH IT: none in its trench or on the berms, and
			# out from there what is left is thin, short and torn, back to whole
			# weed a few widths off.
			var swept := 1.0
			if _crash != null:
				var off: float = _crash.crash_swath(x, z)
				if off < 1.9:
					continue
				# (The stands that have grown up round the wreck since are whole.)
				swept = 1.0 if stand else smoothstep(1.9, 4.5, off)
				if _hash(cx, cz, 121) > 0.15 + 0.85 * swept:
					continue
			var ground := f.height_at(x, z, 1e9)
			var depth := _mere_level - ground
			if depth < 1.1:
				continue
			var tall := (0.6 + 4.6 * inward * rich) * (0.7 + 0.6 * _hash(cx, cz, 114)) * lerpf(0.3, 1.0, swept)
			tall = minf(tall, depth * 0.92)
			var wide := tall * (0.55 + 0.35 * _hash(cx, cz, 115)) * 2.0 * 0.5
			var basis := Basis(Vector3.UP, _hash(cx, cz, 116) * TAU)
			basis = Basis(Vector3(1, 0, 0), (_hash(cx, cz, 117) - 0.5) * 0.7) * Basis(Vector3(0, 0, 1), (_hash(cx, cz, 120) - 0.5) * 0.7) * basis
			_push(buf, basis.scaled_local(Vector3(wide, tall, wide)), Vector3(x, ground - 0.05, z))
			buf.append_array([float(int(_hash(cx, cz, 118) * 2.0) % 2), _hash(cx, cz, 119), 1.0, 0.0])
	return [buf]


func _place_boulders(f: IslandField, layer: Dictionary, key: Vector2i) -> Array:
	var bufs := _blank(layer)
	var grid := 16.0
	var tile := float(layer["tile"])
	var n := int(round(tile / grid))
	for iz in n:
		for ix in n:
			var cx := key.x * n + ix
			var cz := key.y * n + iz
			var x := (float(cx) + _hash(cx, cz, 41)) * grid
			var z := (float(cz) + _hash(cx, cz, 42)) * grid
			if _on_path(x, z, 1.3):
				continue
			# THE BED OF THE MERE IS STREWN WITH ROCK: one chance in every four metres
			# of it rather than every sixteen, thickest among the weed, mostly small
			# stones with a big one now and then.
			if _mere_reach > 0.0 and Vector2((float(cx) + 0.5) * grid, (float(cz) + 0.5) * grid).distance_to(_islet) < _mere_reach + grid:
				for sz in 4:
					for sx in 4:
						var ux := cx * 4 + sx
						var uz := cz * 4 + sz
						var bx := (float(ux) + _hash(ux, uz, 141)) * grid * 0.25
						var bz := (float(uz) + _hash(ux, uz, 142)) * grid * 0.25
						if Vector2(bx, bz).distance_to(_islet) >= _mere_reach or _on_path(bx, bz, 1.3):
							continue
						var clump := clump_at(bx, bz)
						var amid := 1.0 - clampf(clump.x / maxf(clump.y * 1.4, 0.01), 0.0, 1.0) if clump.y > 0.0 else 0.0
						if _hash(ux, uz, 143) > (0.3 + 0.55 * amid) * density:
							continue
						var bed := f.sample(bx, bz)
						if not bool(bed.get("on_land", false)) or float(bed["height"]) >= _mere_level - 1.0:
							continue
						var kind_b := int(_hash(ux, uz, 144) * 5.0) % 5
						var roll := _hash(ux, uz, 145)
						var size_b := 0.22 + roll * roll * 1.1 + (2.2 * _hash(ux, uz, 146) if _hash(ux, uz, 147) > 0.93 else 0.0)
						var lie := Basis(Vector3.UP, _hash(ux, uz, 148) * TAU) * Basis(Vector3(1, 0, 0), (_hash(ux, uz, 149) - 0.5) * 0.9)
						_push(bufs[kind_b], lie.scaled(Vector3.ONE * size_b), Vector3(bx, float(bed["height"]) - 0.12 * size_b, bz))
			var s := f.sample(x, z)
			if not bool(s.get("on_land", false)) or float(s.get("flatten", 0.0)) > 0.2:
				continue
			if Vector2(x, z).distance_to(_islet) < _clearing:
				continue
			var w: Color = s.get("weights", Color(1, 0, 0, 0))
			var flow := float(s.get("flow_weight", 0.0))
			# (The bed of the mere has had its rocks already, above.)
			if _mere_reach > 0.0 and float(s["height"]) < _mere_level - 1.0 and Vector2(x, z).distance_to(_islet) < _mere_reach:
				continue
			if flow > 0.55:
				continue
			# More of them where the ground is already rock, and along the rivers.
			var want := 0.07 + 0.6 * w.b + 0.35 * smoothstep(0.1, 0.4, flow)
			if _hash(cx, cz, 43) > want * density:
				continue
			var kind := int(_hash(cx, cz, 44) * 5.0) % 5
			var big := _hash(cx, cz, 45)
			var size := 0.35 + big * big * big * 3.0
			var basis := Basis(Vector3.UP, _hash(cx, cz, 46) * TAU)
			basis = Basis(Vector3(1, 0, 0), (_hash(cx, cz, 47) - 0.5) * 0.7) * basis
			basis = Basis(Vector3(0, 0, 1), (_hash(cx, cz, 48) - 0.5) * 0.7) * basis
			_push(bufs[kind], basis.scaled(Vector3.ONE * size), Vector3(x, float(s["height"]) - 0.1 * size, z))
	# FALLEN ROCK at the foot of the tablelands' walls (IslandField's mesa_*): where
	# the ground is level but a wall rises close by, a heap of what came off it,
	# mostly small, now and then one the size of a car, lying toward the wall.
	if f.mesa_enabled:
		# (A whole number of cells to the tile, so every rock lies in the tile that
		# holds it: its colliders and its level of detail go by the tile.)
		var tn := 5
		var tg := tile / float(tn)
		for iz in tn:
			for ix in tn:
				var cx := key.x * tn + ix
				var cz := key.y * tn + iz
				if _hash(cx, cz, 61) > 0.55 * density:
					continue
				var x := (float(cx) + _hash(cx, cz, 62)) * tg
				var z := (float(cz) + _hash(cx, cz, 63)) * tg
				if _on_path(x, z, 1.0):
					continue
				var h := f.height_at(x, z, -1e9)
				if h < -1e8 or absf(f.height_at(x + 1.5, z, h) - h) > 0.9 or absf(f.height_at(x, z + 1.5, h) - h) > 0.9:
					continue          # not at the foot: on the wall, or off the land
				var best := 0.0
				var wall := Vector2.ZERO
				for d in 6:
					var dir := Vector2.from_angle(TAU * float(d) / 6.0 + _hash(cx, cz, 64))
					var rise := f.height_at(x + dir.x * 9.0, z + dir.y * 9.0, h) - h
					if rise > best:
						best = rise
						wall = dir
				if best < 7.0:
					continue
				var count := 1 + int(_hash(cx, cz, 65) * 4.0)
				for r in count:
					var u := _hash(cx * 7 + r, cz * 13 - r, 66)
					var size_t := 0.35 + 2.4 * pow(u, 3.0)
					var off := wall * (_hash(cx + r, cz, 67) * 3.0) + Vector2(_hash(cx, cz + r, 68) - 0.5, _hash(cx - r, cz, 69) - 0.5) * 4.0
					var bx := x + off.x
					var bz := z + off.y
					var kind_t := int(_hash(cx + 3 * r, cz - 5 * r, 70) * 5.0) % 5
					var lie := Basis(Vector3.UP, _hash(cx, cz, 71 + r) * TAU) * Basis(Vector3(1, 0, 0), (_hash(cz, cx, 72 + r) - 0.5) * 0.9)
					_push(bufs[kind_t], lie.scaled(Vector3.ONE * size_t), Vector3(bx, f.height_at(bx, bz, h) - 0.15 * size_t, bz))
	# The rock the shuttle turned up round its divot and along its skid, those of
	# it that lie in this tile (SCRIPT_crashed_shuttle.gd's `debris`).
	for d in _crash_debris(f):
		var where: Transform3D = d[1]
		if int(floor(where.origin.x / tile)) == key.x and int(floor(where.origin.z / tile)) == key.y:
			_push(bufs[DEBRIS_KIND + int(d[0])], where.basis, where.origin)
	return bufs


var _debris: Variant = null
var _debris_lock := Mutex.new()


func _crash_debris(f: IslandField) -> Array:
	_debris_lock.lock()
	if _debris == null:
		_debris = []
		if _crash != null:
			var site: PackedVector2Array = _crash.crash_site()
			if site[1] != Vector2.ZERO:
				_debris = CrashedShuttle.debris(f, site[0], site[1])
	var out: Array = _debris
	_debris_lock.unlock()
	return out


## THE DUNES' GRASS (`dune`): tall clumps of beach grass, thickest in the middle
## of the dunes and in drifts, thinning out to the beach in front and the wood
## behind. Not on the cobbles or the skid, nor in a rock, nor on a steep face.
const MARRAM_CLUMP := 2.6
const MARRAM_PULL := 0.6


func _place_beach_grass(f: IslandField, layer: Dictionary, key: Vector2i) -> Array:
	var buf := PackedFloat32Array()
	if _crash == null:
		return [buf]
	var tile := float(layer["tile"])
	var x0 := float(key.x) * tile
	var z0 := float(key.y) * tile
	# (Most tiles are nowhere near the mere: a look at the ring first.)
	var mid: Vector2 = _crash.lagoon_center()
	var far := Vector2(x0 + tile * 0.5, z0 + tile * 0.5).distance_to(mid)
	var shape: Array = _crash.lagoon_shape()
	var rs: Vector2 = shape[1]
	var wob := float(shape[2])
	if far < rs.y * (1.0 - wob) - tile or far > rs.y * (1.0 + wob) + FlowTerrain.DUNE_TO + 10.0 + tile:
		return [buf]
	var grid := 0.7
	var n := int(round(tile / grid))
	for iz in n:
		for ix in n:
			var cx := key.x * n + ix
			var cz := key.y * n + iz
			var x := x0 + (float(ix) + _hash(cx, cz, 71)) * grid
			var z := z0 + (float(iz) + _hash(cx, cz, 72)) * grid
			# IN TIGHT CLUMPS (the user: "make the beach grass taller and tighter
			# clumped"): each is drawn most of the way to the middle of the nearest
			# tussock, on a lattice of its own, so they stand in knots with bare
			# sand between and not as a thin scatter over all of it.
			var tx := int(floor(x / MARRAM_CLUMP))
			var tz := int(floor(z / MARRAM_CLUMP))
			var knot := Vector2((float(tx) + 0.2 + 0.6 * _hash(tx, tz, 80)) * MARRAM_CLUMP, (float(tz) + 0.2 + 0.6 * _hash(tx, tz, 81)) * MARRAM_CLUMP)
			x = lerpf(x, knot.x, MARRAM_PULL)
			z = lerpf(z, knot.y, MARRAM_PULL)
			var d := dune(x, z)
			if d <= 0.0:
				continue
			# (And not every tussock is there: more of them toward the back.)
			if _hash(tx, tz, 82) > 0.45 + 0.5 * smoothstep(0.2, 0.7, float(_crash.dune_back(x, z))):
				continue
			# A BARRIER AT THE BACK (the user: "thicker patches of beach grass,
			# farther up the beach, making a biome transition barrier"): stray
			# clumps out on the open sand, thickening the further back, and up at
			# the back massed in patches all but shoulder to shoulder before the wood.
			var back := float(_crash.dune_back(x, z))
			var mass := lerpf(0.12, 1.0, smoothstep(0.25, 0.7, back))
			# In patches: a slow noise decides where it is thick, the more so at the back.
			var patch := smoothstep(0.25, 0.6, _smooth_noise(x / 7.0, z / 7.0, 73))
			var drift := lerpf(0.3, 1.0, patch) * lerpf(1.0, 1.6, smoothstep(0.4, 0.8, back))
			if _hash(cx, cz, 74) > pow(d, 0.5) * mass * drift * 1.6 * density:
				continue
			if _on_path(x, z, 0.8) or CliffRocks.covers(x, z, 0.4):
				continue
			var y := f.height_at(x, z, 0.0)
			# (Out of the water, and off any slope too steep to hold sand.)
			if y < _mere_level + 0.35:
				continue
			var gx := f.height_at(x + 1.0, z, y) - y
			var gz := f.height_at(x, z + 1.0, y) - y
			if gx * gx + gz * gz > 0.6 * 0.6:
				continue
			if _hits(ROCKS, f, x, z, 0.2):
				continue
			# (TALLER AGAIN, the user: waist to chest high, 1.1 to 1.9 m, and narrower
			# than it is tall. It had been cut to the meadow grass's half metre.)
			var tall := 1.1 + 0.8 * _hash(cx, cz, 75)
			var basis := Basis(Vector3.UP, _hash(cx, cz, 76) * TAU).scaled(Vector3(tall * 0.62, tall, tall * 0.62))
			_push(buf, basis, Vector3(x, y - 0.05, z))
			buf.append_array([float(int(_hash(cx, cz, 77) * 5.0) % 5), _hash(cx, cz, 78), _hash(cx, cz, 79), 0.0])
	return [buf]


func _place_grass(f: IslandField, layer: Dictionary, key: Vector2i) -> Array:
	var buf := PackedFloat32Array()
	var grid := 0.32        # very thick underfoot; the shader thins it with distance
	var tile := float(layer["tile"])
	var x0 := float(key.x) * tile
	var z0 := float(key.y) * tile
	var n := int(round(tile / grid))
	# CHEAP ENOUGH TO PLACE AS THE PLAYER MOVES (it was baked for the whole island,
	# which took the build most of an hour and each download some 300 MB). The
	# field is looked at on a LATTICE, a point every `step` metres (four clumps),
	# and everything slow is worked out there once: what the ground is, how much
	# grass it wants, meadow, wood, dune and beach. A clump takes the nearest
	# point's answer, and its height from the four points round it. (The drawn
	# ground is flat between vertices 2 m apart, so a height from points 1.28 m
	# apart is as true to it as the field's own.)
	var step := grid * 4.0
	var m := int(ceil((tile + 1.0) / step)) + 1        # (a metre over, for the steepness look)
	var near_islet := Vector2(x0 + tile * 0.5, z0 + tile * 0.5).distance_to(_islet) < _clearing * 1.15 + tile
	var near_mere := _mere_reach > 0.0 and Vector2(x0 + tile * 0.5, z0 + tile * 0.5).distance_to(_islet) < _mere_reach + tile
	var high := PackedFloat32Array()       # the ground's height (NAN off the land)
	var wants := PackedFloat32Array()      # how much grass (0: none at all)
	var patchy := PackedFloat32Array()     # the least a patch thins it to
	var meadows := PackedFloat32Array()
	var steep := PackedByteArray()
	var edge := PackedFloat32Array()
	high.resize(m * m)
	wants.resize(m * m)
	patchy.resize(m * m)
	meadows.resize(m * m)
	steep.resize(m * m)
	edge.resize(m * m)
	var any := false
	var dunes := false        # some of the tile is dune: each clump looks for itself
	for jz in m:
		for jx in m:
			var j := jz * m + jx
			var lx := x0 + float(jx) * step
			var lz := z0 + float(jz) * step
			var s := f.sample(lx, lz)
			if not bool(s.get("on_land", false)):
				high[j] = NAN
				continue
			var y := float(s["height"])
			high[j] = y
			steep[j] = 1 if float(s.get("slope", 0.0)) > STEEP * 0.25 else 0
			edge[j] = smoothstep(EDGE * 0.6, EDGE * 1.2, float(s.get("mask", 1.0)))
			var from_islet := Vector2(lx, lz).distance_to(_islet) if near_islet else 1e9
			if (float(s.get("flow_weight", 0.0)) > 0.5 or float(s.get("flatten", 0.0)) > 0.3) and from_islet > _clearing * 1.15:
				continue
			# NONE ON A BEACH: not on the sea's sand, nor the mere's strand (the
			# shader's: its shore up to a couple of metres over the water), nor
			# in the dunes behind it (`_place_beach_grass` has those).
			var w: Color = s.get("weights", Color(1, 0, 0, 0))
			if w.a > 0.3:
				continue
			if near_mere and float(s.get("flow_weight", 0.0)) > 0.02 and y < _mere_level + 2.4:
				continue
			var sand := dune(lx, lz)
			if sand > 0.0:
				dunes = true
			if sand > 0.2:
				continue
			# (Grass on the soil too, thinner; none for the rock's or the sand's share.)
			var want := clampf(w.r * 1.8 + w.g * 0.9, 0.0, 1.0) * (1.0 - 0.3 * float(s.get("forest", 0.0)))
			want *= 1.0 - smoothstep(0.1, 0.3, w.a)
			var meadow := 1.0 - smoothstep(_clearing * 0.8, _clearing * 1.15, from_islet)
			meadow = maxf(meadow, Flora.meadow(lx, lz) * clampf(w.r * 2.5 + 0.4, 0.0, 1.0))
			if meadow > 0.0:
				# Meadows (and the one round the stone) are all grass, thick and even.
				want = maxf(want, meadow * 1.3)
			# In the wood: a little thinner in a clearing or a drift of ferns, never bare.
			var wood := _wood(float(s.get("forest", 0.0)))
			if wood > 0.0:
				var zones := wood_zones(lx, lz)
				want *= 1.0 - 0.35 * wood * clampf(zones.y * 1.3 + zones.x, 0.0, 1.0)
			want *= 1.0 - sand / 0.2
			# (The band of ferns round a meadow is the ferns': the grass thins under them.)
			want *= 1.0 - 0.55 * maxf(fern_ring(lx, lz), ring_of(from_islet - _clearing))
			wants[j] = want
			patchy[j] = meadow
			meadows[j] = meadow
			if want > 0.0:
				any = true
	if not any:
		return [buf]
	# WHERE THE GROUND BREAKS (a bank's top, a crater's lip): a point whose height
	# is not the mean of its neighbours' either way. Four points do not hold the
	# shape there, and a clump by such a point asks the field itself. A slope,
	# however steep, is no break.
	var broken := PackedByteArray()
	broken.resize(m * m)
	for jz in m:
		for jx in m:
			var j := jz * m + jx
			var h := high[j]
			if is_nan(h):
				broken[j] = 1
				continue
			var bend := 0.0
			if jx > 0 and jx < m - 1:
				bend = maxf(bend, absf(high[j - 1] + high[j + 1] - 2.0 * h))
			if jz > 0 and jz < m - 1:
				bend = maxf(bend, absf(high[j - m] + high[j + m] - 2.0 * h))
			if is_nan(bend) or bend > BREAK:
				broken[j] = 1
	# STAGE FOUR: where everything before it stands, in this tile.
	var mask := _grass_mask(f, x0, z0, tile)
	var inv := 1.0 / step
	for iz in n:
		for ix in n:
			var px := x0 + (float(ix) + 0.5) * grid
			var pz := z0 + (float(iz) + 0.5) * grid
			var j := int((pz - z0) * inv + 0.5) * m + int((px - x0) * inv + 0.5)
			var want := wants[j]
			if want <= 0.0:
				continue
			var cx := key.x * n + ix
			var cz := key.y * n + iz
			var patch := maxf(0.6 + 0.4 * _hash(cx >> 3, cz >> 3, 51), patchy[j])
			if _hash(cx, cz, 52) > want * patch * 1.1 * density:
				continue
			if _on_path(px, pz, 0.3):
				continue
			if near_islet and Vector2(px, pz).distance_to(_islet) < 1.3:
				continue
			var x := x0 + (float(ix) + _hash(cx, cz, 53)) * grid
			var z := z0 + (float(iz) + _hash(cx, cz, 54)) * grid
			# ONLY IN A PATCH OF TURF (`turf`), thinning over its narrow edge.
			var in_turf := turf(x, z)
			if in_turf <= 0.0 or _hash(cx, cz, 67) > in_turf * 1.2:
				continue
			if CliffRocks.covers(x, z, 0.3) or _masked(mask, x, z, x0, z0, tile):
				continue
			# Thinning out to nothing well short of the island's edge.
			if _hash(cx, cz, 60) > edge[j]:
				continue
			if dunes and dune(x, z) > 0.2:
				continue
			var y := _lattice_y(f, high, broken, m, x0, z0, inv, x, z)
			if is_nan(y):
				continue
			# NONE ON ROCK: not on a cliff's face (the blade's own ground, looked at
			# only where the ground about is steep at all), nor in a cliff's rock.
			if steep[j] != 0:
				var gx := _lattice_y(f, high, broken, m, x0, z0, inv, x + 1.0, z) - y
				var gz := _lattice_y(f, high, broken, m, x0, z0, inv, x, z + 1.0) - y
				if is_nan(gx) or is_nan(gz) or gx * gx + gz * gz > ROCK_FACE * ROCK_FACE:
					continue
			var variant := float(int(_hash(cx, cz, 55) * 3.0) % 3)
			var tall := 0.45 + 0.55 * _hash(cx, cz, 56)
			var wide := tall * (1.0 if variant < 0.5 else (1.2 if variant < 1.5 else 1.45))
			var basis := Basis(Vector3.UP, _hash(cx, cz, 57) * TAU).scaled(Vector3(wide, tall, wide))
			_push(buf, basis, Vector3(x, y - 0.03, z))
			buf.append_array([variant, _hash(cx, cz, 58), _hash(cx, cz, 59), 0.0])
			# MEADOWS ARE THICK: a second clump between this and the next.
			var meadow := meadows[j]
			if meadow > 0.5 and _hash(cx, cz, 60) < (meadow - 0.4) * 1.4 * density:
				var x2 := x + grid * 0.5
				var z2 := clampf(z + grid * (_hash(cx, cz, 61) - 0.5), z0, z0 + tile)
				var tall2 := 0.5 + 0.55 * _hash(cx, cz, 62)
				var y2 := _lattice_y(f, high, broken, m, x0, z0, inv, x2, z2)
				if is_nan(y2) or _masked(mask, x2, z2, x0, z0, tile) or turf(x2, z2) < 0.5:
					continue
				_push(buf, Basis(Vector3.UP, _hash(cx, cz, 63) * TAU).scaled(Vector3(tall2 * 1.15, tall2, tall2 * 1.15)),
						Vector3(x2, y2 - 0.03, z2))
				buf.append_array([float(int(_hash(cx, cz, 64) * 3.0) % 3), _hash(cx, cz, 65), _hash(cx, cz, 66), 0.0])
	return [buf]


## How far a lattice point's height may be from the mean of its neighbours' (twice
## over, metres) before the ground is taken to break there.
const BREAK := 0.1


## The ground's height at a point of a grass tile, from the four lattice points
## round it (`high`, `m` a side, `inv` points a metre). Where one of the four is
## off the land (the shore) or the ground breaks there, the field's own height; NAN
## where there is none.
func _lattice_y(f: IslandField, high: PackedFloat32Array, broken: PackedByteArray, m: int, x0: float, z0: float, inv: float, x: float, z: float) -> float:
	var u := clampf((x - x0) * inv, 0.0, float(m) - 1.001)
	var v := clampf((z - z0) * inv, 0.0, float(m) - 1.001)
	var iu := int(u)
	var iv := int(v)
	var k := iv * m + iu
	if broken[k] != 0 or broken[k + 1] != 0 or broken[k + m] != 0 or broken[k + m + 1] != 0:
		return f.height_at(x, z, NAN)
	var a := high[k]
	var b := high[k + 1]
	var c := high[k + m]
	var d := high[k + m + 1]
	u -= float(iu)
	v -= float(iv)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


# ------------------------------------------------------------------ grass, kept small
#
# ALL THE ISLAND'S GRASS IS PLACED IN THE BUILD (the user: "PRE-BAKE ALL GRASS ...
# driving in the truck causes grass to lag behind"): a truck at speed crosses
# tiles faster than their grass could be worked out, so none of it is worked out
# in play any more. It is millions of clumps, and as drawn a clump is sixteen
# floats, hundreds of megabytes of them; so a tile's grass is KEPT as fourteen
# bytes a clump and opened out into what is drawn only when the tile is
# (`_unpack_grass`), which is a few hundred clumps and no work to speak of.
#
#   0  u16  x in the tile (a metre's margin either side)     2  u16  z likewise
#   4  f32  height                                           8  u8   turned (256ths of a turn)
#   9  u8   how tall (1/200 m)                               10 u8   how wide for its height (1/100)
#   11 u8   which clump of the atlas    12, 13  u8  its two lots (the shader's shade and thinning)
const GRASS_BYTES := 14
## How far round the wreck the weed stands thick (`_place_seaweed`), metres.
const WRECK_WEED := 85.0
## Set by tests/BAKE_island.gd: plant the grass of the whole island, not only
## round where the player starts.
static var grass_everywhere := false


static func _pack_grass(buf: PackedFloat32Array, key: Vector2i, tile: float) -> PackedByteArray:
	var n := buf.size() / STRIDE_CUSTOM
	var out := PackedByteArray()
	out.resize(n * GRASS_BYTES)
	var x0 := float(key.x) * tile - 1.0
	var z0 := float(key.y) * tile - 1.0
	var span := 65535.0 / (tile + 2.0)
	for k in n:
		var i := k * STRIDE_CUSTOM
		var o := k * GRASS_BYTES
		var wide := Vector2(buf[i], buf[i + 8]).length()
		var tall := buf[i + 5]
		out.encode_u16(o, clampi(int(round((buf[i + 3] - x0) * span)), 0, 65535))
		out.encode_u16(o + 2, clampi(int(round((buf[i + 11] - z0) * span)), 0, 65535))
		out.encode_float(o + 4, buf[i + 7])
		out[o + 8] = int(round(fposmod(atan2(-buf[i + 8], buf[i]), TAU) / TAU * 256.0)) & 255
		out[o + 9] = clampi(int(round(tall * 200.0)), 0, 255)
		out[o + 10] = clampi(int(round(wide / maxf(tall, 0.001) * 100.0)), 0, 255)
		out[o + 11] = clampi(int(round(buf[i + 12])), 0, 255)
		out[o + 12] = clampi(int(round(buf[i + 13] * 255.0)), 0, 255)
		out[o + 13] = clampi(int(round(buf[i + 14] * 255.0)), 0, 255)
	return out


static func _unpack_grass(data: PackedByteArray, key: Vector2i, tile: float) -> PackedFloat32Array:
	var n := data.size() / GRASS_BYTES
	var buf := PackedFloat32Array()
	buf.resize(n * STRIDE_CUSTOM)
	var x0 := float(key.x) * tile - 1.0
	var z0 := float(key.y) * tile - 1.0
	var span := (tile + 2.0) / 65535.0
	# IN ORDER OF LOT (the last byte), lowest first: so that a tile can be drawn
	# short, only the clumps the distance leaves (`_grass_shown`). A counting sort.
	var starts := PackedInt32Array()
	starts.resize(257)
	for k in n:
		starts[int(data[k * GRASS_BYTES + 13]) + 1] += 1
	for v in 256:
		starts[v + 1] += starts[v]
	for k in n:
		var o := k * GRASS_BYTES
		var lot := int(data[o + 13])
		var i := starts[lot] * STRIDE_CUSTOM
		starts[lot] += 1
		var yaw := float(data[o + 8]) / 256.0 * TAU
		var tall := float(data[o + 9]) / 200.0
		var wide := tall * float(data[o + 10]) / 100.0
		buf[i] = cos(yaw) * wide
		buf[i + 2] = sin(yaw) * wide
		buf[i + 3] = x0 + float(data.decode_u16(o)) * span
		buf[i + 5] = tall
		buf[i + 7] = data.decode_float(o + 4)
		buf[i + 8] = -sin(yaw) * wide
		buf[i + 10] = cos(yaw) * wide
		buf[i + 11] = z0 + float(data.decode_u16(o + 2)) * span
		buf[i + 12] = float(data[o + 11])
		buf[i + 13] = float(data[o + 12]) / 255.0
		buf[i + 14] = float(data[o + 13]) / 255.0
	return buf


## A tile's buffers as they are drawn, from what the cache holds for it.
func _drawn(layer: Dictionary, key: Vector2i, held: Array) -> Array:
	if not layer.has("packed"):
		return held
	return [_unpack_grass(held[0], key, float(layer["tile"]))]


# ------------------------------------------------------------------ threading

func _take_field() -> IslandField:
	_pool_mutex.lock()
	var f: IslandField = _pool.pop_back() if not _pool.is_empty() else null
	_pool_mutex.unlock()
	return f if f != null else _field.clone()


func _give_field(f: IslandField) -> void:
	_pool_mutex.lock()
	_pool.append(f)
	_pool_mutex.unlock()


func _work(li: int, key: Vector2i) -> void:
	if _closing:
		return
	var layer := _layers[li]
	var f := _take_field()
	var bufs: Array = (layer["place"] as Callable).call(f, layer, key)
	_give_field(f)
	if layer.has("packed"):
		bufs = [_pack_grass(bufs[0], key, float(layer["tile"]))]
	_done_mutex.lock()
	_done.append([li, key, bufs])
	_done_mutex.unlock()


## ON A WORKER: a tile of grass opened out from its packed form, in order of
## lot, and its lots as bytes (for `_grass_shown`). `data` is what it was opened
## from: checked against the cache when it is taken, in case that was swept since.
func _unpack_work(li: int, key: Vector2i, data: PackedByteArray, tile: float) -> void:
	if _closing:
		return
	var buf := _unpack_grass(data, key, tile)
	var lots := PackedByteArray()
	lots.resize(buf.size() / STRIDE_CUSTOM)
	for k in lots.size():
		lots[k] = int(round(buf[k * STRIDE_CUSTOM + 14] * 255.0))
	_done_mutex.lock()
	_unpacked.append([li, key, buf, lots, data])
	_done_mutex.unlock()


func _prefill_one(i: int) -> void:
	var job: Array = _prefill_jobs[i]
	_work(int(job[0]), job[1])
	_done_mutex.lock()
	_prefill_count += 1
	_done_mutex.unlock()


# Leaving while plants are still being placed: let the workers finish first, or
# they run on into a node that is gone.
func _exit_tree() -> void:
	if _prefill_group >= 0 and not _prefilled:
		WorkerThreadPool.wait_for_group_task_completion(_prefill_group)
	for li in _near_tasks:
		WorkerThreadPool.wait_for_task_completion(_near_tasks[li])
	# (And every tile still being placed: they read this node and the island's
	# flows. Those not begun see `_closing` and stop at once.)
	_closing = true
	for task in _tile_tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tile_tasks.clear()


# THE LOADING COVER'S HOOKS: everything is planted behind the loading screen, so
# nothing has to be worked out while the player is moving. Trees, ferns, bushes,
# seaweed and boulders are placed for the whole island, and so is the grass in a
# build (`grass_everywhere`, kept packed: "grass, kept small" above). Run from
# the editor or a test with no bake, grass is placed for `GRASS_PRELOAD` metres
# round where the player starts and after that `prefetch` metres ahead of what
# is drawn (see _update_layer), which is also what fills any tile a bake lacks.
const GRASS_PRELOAD := 320.0


func prefill_covered() -> void:
	pass


## THE PLANTING IS BAKED INTO THE BUILD, like the terrain. Working out where
## every plant on the island stands takes minutes on a desktop and far longer on
## a phone, and the answer never changes: it is a pure function of the island's
## settings and this code. `tests/BAKE_island.gd` runs it once and writes
## data/bake/flora_<signature>.bake; the game reads that back in a second or two
## and only places whatever the file does not hold. No file, or one whose
## signature no longer matches, and it is all worked out here as before.
const BAKE_STORE := "flora"
const BAKE_VERSION := 13
## Ground steeper than this (rise over run) is a cliff's face and bare: where the
## terrain's shader begins to draw it as rock (`cliff_face` there: 0.55).
const ROCK_FACE := 0.52
## The same steepness as the field's samples give it ("slope" there is ONE MINUS
## THE NORMAL'S HEIGHT, not rise over run: 0.113 is a rise of 0.52, 27 degrees).
## Trees, ferns and grass stop there. (They were tested against the field's
## figure as if it were rise over run, and so grew on ground up to 60 degrees.)
const STEEP := 0.113
## NOTHING GROWS OUT BY THE ISLAND'S EDGE: no trees, ferns or grass nearer it than
## about this, in the field's mask units (0 at the edge, 1 at the middle: 0.05 of
## a 1250 m island is 60 m), the line ragged and the grass thinning out to it.
const EDGE := 0.004
## THE WOOD AT THE EDGE OF THE WORLD (the user: "make the edges very very tree
## thick, before the player stops existing, so the trees fade into the cloud
## sea"). Round the outside of the island, where the ground comes down to the
## cloud deck (CloudSea.sea_altitude, `RIM_SEA` here: the planting is worked out
## without the scene), the wood closes in: from `RIM_TOP` metres over the deck it
## thickens, all but solid down the slope, and on down `RIM_UNDER` metres into
## the cloud, where it is lost. Only where the island is near its edge (its mask
## under `RIM_MASK`: an inland hollow as low is not the edge). A second, closer
## grid of trees (`RIM_GRID` metres) fills it in between the ordinary ones.
const RIM_SEA := -30.0
const RIM_TOP := 32.0
const RIM_UNDER := 16.0
const RIM_MASK := 0.34
const RIM_GRID := 7.5
const SOURCES := [
	"res://scripts/world/SCRIPT_flora.gd",
	"res://scripts/world/DATA_firs.gd",
	"res://scripts/world/SCRIPT_island_field.gd",
	"res://scripts/world/SCRIPT_flow_terrain.gd",
	"res://scripts/world/SCRIPT_sword_stone.gd",
	"res://scripts/world/SCRIPT_understory.gd",
	"res://scripts/world/SCRIPT_berry_bushes.gd",
	"res://scripts/world/SCRIPT_crashed_shuttle.gd",
]

var _bake_tried := false
var _bake_task := -1
var _bake_read: Dictionary = {}
var bake_source := ""


## Only declared settings and the code go in: nothing computed, so a phone and
## the machine that baked arrive at the same name.
func bake_signature() -> String:
	return BakeStore.signature_for(BAKE_VERSION, [_field, {
		"density": density, "seed": world_seed,
		"code": BakeStore.source_digest(SOURCES),
		"cliffs": CliffRocks.layout_key,
	}])


## Write every tile placed so far. Returns the number of tiles, or -1.
func save_bake(path: String) -> int:
	var out := {}
	var n := 0
	for layer in _layers:
		out[String(layer["name"])] = layer["cache"]
		n += (layer["cache"] as Dictionary).size()
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return -1
	f.store_var(out)
	f.close()
	return n


func _read_bake(path: String) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	var v: Variant = f.get_var()
	f.close()
	if v is Dictionary:
		_bake_read = v


func prefill_step() -> bool:
	if _prefilled or _layers.is_empty():
		return true
	# (Nothing is planted until the cliffs' rocks are down: plants keep off them.)
	if not CliffRocks.laid_out:
		return false
	if not _bake_tried:
		_bake_tried = true
		var path := BakeStore.find_bake(BAKE_STORE, bake_signature())
		if path != "":
			bake_source = path
			_bake_task = WorkerThreadPool.add_task(_read_bake.bind(path), false, "flora bake")
	if _bake_task >= 0:
		if not WorkerThreadPool.is_task_completed(_bake_task):
			return false
		WorkerThreadPool.wait_for_task_completion(_bake_task)
		_bake_task = -1
		var held := 0
		for layer in _layers:
			var got: Variant = _bake_read.get(String(layer["name"]))
			if got is Dictionary:
				layer["cache"] = got
				layer["cam_tile"] = Vector2i(1 << 30, 0)
				held += (got as Dictionary).size()
		_bake_read = {}
		print("[flora] read %d planted tiles from %s" % [held, bake_source])
	if _prefill_group < 0:
		var start := Vector2.ZERO
		var explorer := get_node_or_null(^"../Explorer") as Node3D
		if explorer != null:
			start = Vector2(explorer.global_position.x, explorer.global_position.z)
		for li in _layers.size():
			var layer := _layers[li]
			var whole := bool(layer.get("prefill", false))
			if not whole and String(layer["name"]) != "grass":
				continue
			var cache: Dictionary = layer["cache"]
			var tile := float(layer["tile"])
			var n := int(ceil(_extent / tile))
			for z in range(-n, n):
				for x in range(-n, n):
					var c := Vector2((float(x) + 0.5) * tile, (float(z) + 0.5) * tile)
					if c.length() > _extent + tile:
						continue
					if not whole and not grass_everywhere and c.distance_to(start) > GRASS_PRELOAD:
						continue
					if cache.has(Vector2i(x, z)):
						continue
					_prefill_jobs.append([li, Vector2i(x, z)])
		if _prefill_jobs.is_empty():
			_prefilled = true
			_far_rocks()
			return true
		_prefill_group = WorkerThreadPool.add_group_task(_prefill_one, _prefill_jobs.size(), -1, false, "flora")
		return false
	if not WorkerThreadPool.is_group_task_completed(_prefill_group):
		return false
	WorkerThreadPool.wait_for_group_task_completion(_prefill_group)
	_drain(1 << 30)
	_prefilled = true
	_far_rocks()
	var report := ""
	for layer in _layers:
		var total := 0
		for bufs in (layer["cache"] as Dictionary).values():
			for buf in bufs:
				total += buf.size() / (GRASS_BYTES if layer.has("packed") else int(layer["stride"]))
		report += "%s %d  " % [layer["name"], total]
	print("[flora] planted: %s(%d tiles)" % [report, _prefill_jobs.size()])
	return true


func prefill_ratio() -> float:
	if _prefilled:
		return 1.0
	if _bake_task >= 0:
		return 0.5
	if _prefill_group < 0 or _prefill_jobs.is_empty():
		return 0.0
	return float(_prefill_count) / float(_prefill_jobs.size())


func prefill_label() -> String:
	return "planting the forest"


# ------------------------------------------------------------------ each frame

var _unpacked: Array = []        # from the workers: [layer, tile, its clumps, their lots, what it was opened from]


func _drain(limit: int) -> void:
	_done_mutex.lock()
	var take := _done.slice(0, limit)
	_done = _done.slice(limit)
	var opened := _unpacked
	_unpacked = []
	_done_mutex.unlock()
	for item in opened:
		var grass := _layers[int(item[0])]
		(grass["unpacking"] as Dictionary).erase(item[1])
		(grass["unpacked"] as Dictionary)[item[1]] = [item[2], item[3], item[4]]
		grass["relook"] = true
	# (Forget the tile tasks that are done, so the list stays short.)
	if _tile_tasks.size() > 32:
		var still: Array[int] = []
		for task in _tile_tasks:
			if WorkerThreadPool.is_task_completed(task):
				WorkerThreadPool.wait_for_task_completion(task)
			else:
				still.append(task)
		_tile_tasks = still
	for item in take:
		var layer := _layers[int(item[0])]
		(layer["cache"] as Dictionary)[item[1]] = item[2]
		(layer["asked"] as Dictionary).erase(item[1])
		if not _cleared.is_empty():
			_sweep(layer, item[1], _cleared)       # (ground built on stays bare as it streams in)
		layer["relook"] = true       # look again: a tile arrived (and is only drawn, see _update_layer)


func _process(_dt: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(_dt)
	Hitch.add(&"Flora", hitch_from)


func _frame_job(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _layers.is_empty() or not CliffRocks.laid_out:
		return
	# NOT WHILE THE LOADING SCREEN PLANTS EVERYTHING (prefill_step): each tile
	# drained made every layer look again, and a look while hundreds of tiles
	# arrive is a fifth of a second a frame (measured, tests/TIME_loading.gd):
	# the loading screen's spinner stuck for most of a minute. The planting takes
	# them all in at once when it is done, and the layers look then.
	if _prefill_group >= 0 and not _prefilled:
		return
	var t := Hitch.now()
	_drain(24)
	Hitch.add(&"Flora.arrived", t)
	var at := cam.global_position
	_track_heading(at, _dt)
	_lod_eye(at, _dt)
	for li in _layers.size():
		t = Hitch.now()
		_update_layer(li, at)
		Hitch.add(StringName("Flora." + String(_layers[li]["name"])), t)


## WHERE THE CAMERA IS GOING, metres a second, smoothed: tiles are asked for
## nearest to where it will be `LEAD` seconds from now (`_update_layer`). A jump
## (a teleport, a respawn) starts it again from nothing.
const LEAD := 1.5
## Tiles of one streamed layer being placed at once (see `_update_layer`).
const MAX_ASKED := 16
var _heading := Vector3.ZERO
var _last_at := Vector3.INF


func _track_heading(at: Vector3, dt: float) -> void:
	if _last_at != Vector3.INF and dt > 0.0:
		var v := (at - _last_at) / dt
		v.y = 0.0
		if v.length() > 120.0:
			_heading = Vector3.ZERO
		else:
			_heading = _heading.lerp(v, clampf(dt * 3.0, 0.0, 1.0))
	_last_at = at


static func _tile_distance(key: Vector2i, tile: float, at: Vector3) -> float:
	var lo := Vector2(float(key.x) * tile, float(key.y) * tile)
	var dx := maxf(maxf(lo.x - at.x, at.x - (lo.x + tile)), 0.0)
	var dz := maxf(maxf(lo.y - at.z, at.z - (lo.y + tile)), 0.0)
	return sqrt(dx * dx + dz * dz)


## WHAT CAN BE WALKED INTO. Tree trunks and boulders get collision, but only the
## ones in the tile the camera is in and the eight round it: a few dozen shapes on
## one static body. Seventeen thousand trunks in the physics world would buy nothing.
##
## TILE BY TILE. Crossing into another tile used to free every shape and make
## them all again; now the three tiles left behind go and the three come into are
## made, and those a couple a frame (`COL_TILES_A_FRAME`): the wreck's rock heaps
## are hundreds of shapes a tile, and at truck speed a tile is crossed a second.
const COL_TILES_A_FRAME := 1


func _rebuild_colliders(layer: Dictionary, cam_tile: Vector2i) -> void:
	# A BODY TO A TILE, its shapes put on it BEFORE it goes into the world, so
	# the physics takes a tile's worth in one go. (They were added one at a time
	# to a single body already in the world, which works over that body's every
	# shape each time: measured, tests/CHECK_hitches.gd, at 130 ms for a tile of
	# the wreck's rock heaps, and over 4 ms in one frame in twelve at speed.)
	var held: Dictionary = layer.get("col_tiles", {})
	layer["col_tiles"] = held
	for key in held.keys():
		var d: Vector2i = key - cam_tile
		if absi(d.x) <= 1 and absi(d.y) <= 1:
			continue
		if is_instance_valid(held[key]):
			(held[key] as Node).queue_free()
		held.erase(key)
	var cache: Dictionary = layer["cache"]
	var stride := int(layer["stride"])
	var kinds: Array = layer["kinds"]
	var budget := COL_TILES_A_FRAME
	layer["col_due"] = false
	# The tile underfoot first, then the eight round it.
	for key in [cam_tile, cam_tile + Vector2i(1, 0), cam_tile + Vector2i(-1, 0), cam_tile + Vector2i(0, 1),
			cam_tile + Vector2i(0, -1), cam_tile + Vector2i(1, 1), cam_tile + Vector2i(-1, -1),
			cam_tile + Vector2i(1, -1), cam_tile + Vector2i(-1, 1)]:
		if held.has(key):
			continue
		var bufs: Variant = cache.get(key)
		if bufs == null:
			if not bool(layer.get("prefill", false)):
				layer["col_due"] = true    # (still being placed)
			continue
		if budget <= 0:
			layer["col_due"] = true
			break
		budget -= 1
		var body := StaticBody3D.new()
		body.name = "Colliders_%d_%d" % [key.x, key.y]
		for k in kinds.size():
			var shape: Shape3D = kinds[k].get("shape")
			var buf: PackedFloat32Array = bufs[k]
			if shape == null:
				continue
			for i in range(0, buf.size(), stride):
				var basis := Basis(Vector3(buf[i], buf[i + 4], buf[i + 8]), Vector3(buf[i + 1], buf[i + 5], buf[i + 9]),
						Vector3(buf[i + 2], buf[i + 6], buf[i + 10]))
				# (The crash's gravel stops nothing: too small to, and too many.)
				if k >= DEBRIS_KIND and basis.get_scale().x < GRAVEL:
					continue
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.transform = Transform3D(basis, Vector3(buf[i + 3], buf[i + 7], buf[i + 11])
						+ basis.y * float(kinds[k].get("shape_lift", 0.0)))
				body.add_child(cs)
		(layer["holder"] as Node3D).add_child(body)
		held[key] = body


## The bodies a layer's colliders are on now (one to a tile round the camera).
func _col_bodies(layer: Dictionary) -> Array:
	var out: Array = []
	for body: Variant in (layer.get("col_tiles", {}) as Dictionary).values():
		if is_instance_valid(body):
			out.append(body)
	return out


# ------------------------------------------------------------------ felling

func _tree_layer() -> Dictionary:
	for layer in _layers:
		if String(layer["name"]) == "trees":
			return layer
	return {}


## The first tree a reach of `reach` metres from `from` along `dir` meets, or {}.
## Looked for among the placed trees themselves (the tiles round `from`), so it
## does not depend on which trunks have colliders at the moment.
func tree_on(from: Vector3, dir: Vector3, reach: float, slack := 0.35) -> Dictionary:
	var layer := _tree_layer()
	if layer.is_empty():
		return {}
	var tile := float(layer["tile"])
	var cache: Dictionary = layer["cache"]
	var kinds: Array = layer["kinds"]
	var a := Vector2(from.x, from.z)
	var d := Vector2(dir.x, dir.z)
	d = d.normalized() if d.length() > 0.001 else Vector2.ZERO
	var at_tile := Vector2i(int(floor(from.x / tile)), int(floor(from.z / tile)))
	var best := {}
	var best_t := 1e9
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := at_tile + Vector2i(dx, dz)
			var bufs: Variant = cache.get(key)
			if bufs == null:
				continue
			for k in kinds.size():
				var buf: PackedFloat32Array = bufs[k]
				for i in range(0, buf.size(), STRIDE):
					var p := Vector2(buf[i + 3], buf[i + 11])
					var t := clampf((p - a).dot(d), 0.0, reach)
					var size := Vector3(buf[i + 1], buf[i + 5], buf[i + 9]).length()
					var r := float((kinds[k]["shape"] as CylinderShape3D).radius) / 1.2 * size
					if (a + d * t).distance_to(p) > r + slack or t >= best_t:
						continue
					var h := float((kinds[k]["lods"][0] as Mesh).get_aabb().size.y) * size
					if from.y < buf[i + 7] - 1.0 or from.y > buf[i + 7] + h:
						continue
					best_t = t
					best = {"key": key, "kind": k, "index": i, "radius": r, "height": h, "size": size,
						"origin": Vector3(buf[i + 3], buf[i + 7], buf[i + 11]),
						"basis": Basis(Vector3(buf[i], buf[i + 4], buf[i + 8]), Vector3(buf[i + 1], buf[i + 5], buf[i + 9]),
							Vector3(buf[i + 2], buf[i + 6], buf[i + 10])).orthonormalized()}
	return best


## Is a line from `from` along `dir` (toward the sun, say) cut off by a tree's
## crown within `reach` metres? Each tree round `from` taken as a cone: its point
## at the tree's top, as wide as the tree at a sixth of the way up, bare trunk
## below that. By the placed trees themselves, as `tree_on` is; a few hundred
## multiplications, no physics.
func tree_shade(from: Vector3, dir: Vector3, reach := 70.0) -> bool:
	var layer := _tree_layer()
	if layer.is_empty() or dir.y <= 0.01:
		return false
	var tile := float(layer["tile"])
	var cache: Dictionary = layer["cache"]
	var kinds: Array = layer["kinds"]
	var wide := PackedFloat32Array()
	var tall := PackedFloat32Array()
	for kind: Dictionary in kinds:
		var box := (kind["lods"][0] as Mesh).get_aabb()
		wide.append(maxf(box.size.x, box.size.z) * 0.5)
		tall.append(box.size.y)
	var a := Vector2(from.x, from.z)
	var flat := Vector2(dir.x, dir.z)
	var d := flat.normalized() if flat.length() > 0.001 else Vector2.ZERO
	var rise := dir.y / maxf(flat.length(), 0.001)        # metres up for a metre along
	# Only the tiles the line passes over (and those a crown's width to either
	# side of it), and only as far as a tree could still be tall enough to reach it.
	var highest := 0.0
	for h in tall:
		highest = maxf(highest, h * 1.6)
	reach = minf(reach, highest / maxf(rise, 0.01))
	var side := Vector2(-d.y, d.x) * 7.0
	var tiles := {}
	var along := 0.0
	while along <= reach + tile * 0.5:
		var mid := a + d * minf(along, reach)
		for off: Vector2 in [Vector2.ZERO, side, -side]:
			tiles[Vector2i(int(floor((mid.x + off.x) / tile)), int(floor((mid.y + off.y) / tile)))] = true
		along += tile * 0.5
	for key: Vector2i in tiles:
		if true:
			var bufs: Variant = cache.get(key)
			if bufs == null:
				continue
			for k in kinds.size():
				var buf: PackedFloat32Array = bufs[k]
				for i in range(0, buf.size(), STRIDE):
					var p := Vector2(buf[i + 3], buf[i + 11])
					var t := (p - a).dot(d)
					if t < 0.0 or t > reach:
						continue
					var size := Vector3(buf[i + 1], buf[i + 5], buf[i + 9]).length()
					var up := (from.y + rise * t - buf[i + 7]) / (tall[k] * size)
					if up < 0.16 or up > 1.0:
						continue
					if (a + d * t).distance_to(p) < wide[k] * size * (1.0 - up) / 0.84:
						return true
	return false


## The full mesh of a kind of tree (`tree_on`'s "kind"), for a tree that has
## left the instance buffers and is drawn on its own while it falls.
func tree_mesh(kind: int) -> Mesh:
	var layer := _tree_layer()
	return null if layer.is_empty() else (layer["kinds"][kind]["lods"][0] as Mesh)


## Take a tree `tree_on` found out of the wood: its meshes, its impostors and its
## collider all go, for as long as this run lasts.
func fell(tree: Dictionary) -> void:
	taken.append(["trees", tree["origin"]])
	_take_out(_tree_layer(), tree, 0.6)


## EVERY TREE FELLED AND ROCK QUARRIED THIS GAME, for the save: [which layer,
## where it stood]. `take_again` takes each out of a fresh island.
var taken: Array = []


func take_again(list: Array) -> void:
	for entry: Array in list:
		var layer: Dictionary = _tree_layer() if String(entry[0]) == "trees" else _rock_layer()
		if layer.is_empty():
			continue
		var at: Vector3 = entry[1]
		var already := false
		for mine: Array in taken:
			if String(mine[0]) == String(entry[0]) and (mine[1] as Vector3).distance_to(at) < 0.05:
				already = true
				break
		if already:
			continue
		var tile := float(layer["tile"])
		var key := Vector2i(int(floor(at.x / tile)), int(floor(at.z / tile)))
		var bufs: Variant = (layer["cache"] as Dictionary).get(key)
		if bufs == null:
			continue
		for k in (bufs as Array).size():
			var buf: PackedFloat32Array = bufs[k]
			var found := -1
			for i in range(0, buf.size(), STRIDE):
				if absf(buf[i + 3] - at.x) < 0.05 and absf(buf[i + 11] - at.z) < 0.05:
					found = i
					break
			if found >= 0:
				taken.append([String(entry[0]), at])
				_take_out(layer, {"key": key, "kind": k, "index": found, "origin": at},
						0.6 if String(entry[0]) == "trees" else 0.02)
				break


func _rock_layer() -> Dictionary:
	for layer in _layers:
		if String(layer["name"]) == "boulders":
			return layer
	return {}


## The boulder a reach of `reach` metres from `from` along `dir` strikes, or {}.
## Boulders near the player are solid (`_rebuild_colliders`), so this is a ray
## against the real stone: "at" is where it lands on the rock and "normal" the
## face there. "size" is the boulder's scale, "span" its width in metres.
func rock_on(from: Vector3, dir: Vector3, reach: float, skip: Array[RID] = []) -> Dictionary:
	var layer := _rock_layer()
	if layer.is_empty() or dir.length() < 0.001:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * reach)
	q.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var body := hit.get("collider") as StaticBody3D
	if body == null or not _col_bodies(layer).has(body):
		return {}
	var stone := body.shape_owner_get_owner(body.shape_find_owner(int(hit["shape"]))) as Node3D
	if stone == null or stone.is_queued_for_deletion():
		return {}
	var origin := stone.position
	var tile := float(layer["tile"])
	var cache: Dictionary = layer["cache"]
	var kinds: Array = layer["kinds"]
	var at_tile := Vector2i(int(floor(origin.x / tile)), int(floor(origin.z / tile)))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := at_tile + Vector2i(dx, dz)
			var bufs: Variant = cache.get(key)
			if bufs == null:
				continue
			for k in kinds.size():
				var buf: PackedFloat32Array = bufs[k]
				for i in range(0, buf.size(), STRIDE):
					if absf(buf[i + 3] - origin.x) > 0.01 or absf(buf[i + 7] - origin.y) > 0.01 or absf(buf[i + 11] - origin.z) > 0.01:
						continue
					var size := Vector3(buf[i + 1], buf[i + 5], buf[i + 9]).length()
					var box: AABB = (kinds[k]["lods"][0] as Mesh).get_aabb()
					var basis := Basis(Vector3(buf[i], buf[i + 4], buf[i + 8]), Vector3(buf[i + 1], buf[i + 5], buf[i + 9]),
							Vector3(buf[i + 2], buf[i + 6], buf[i + 10]))
					return {"key": key, "kind": k, "index": i, "size": size, "origin": origin, "basis": basis,
						"centre": origin + basis * box.get_center(),
						"span": (box.size.x + box.size.y + box.size.z) / 3.0 * size,
						"at": hit["position"], "normal": hit["normal"]}
	return {}


## The low mesh of a kind of boulder (`rock_on`'s "kind"), for the rubble one
## breaks into.
func rock_mesh(kind: int) -> Mesh:
	var layer := _rock_layer()
	if layer.is_empty():
		return null
	var lods: Array = layer["kinds"][kind]["lods"]
	return lods[mini(3, lods.size() - 1)] as Mesh


## Take a boulder `rock_on` found out of the world: its meshes and its collider.
func quarry(rock: Dictionary) -> void:
	taken.append(["rocks", rock["origin"]])
	_take_out(_rock_layer(), rock, 0.02)


## ROCKS NEVER GO. Past the boulder layer's radius, where its tiles stop being
## drawn, every boulder big enough to be seen from there (over 0.8 m) is drawn
## island-wide at its simplest, one MultiMesh per kind per FAR_CELL square (so
## the squares out of view are culled), dithering in exactly where the near ones
## dither out (lod_in: the layer's radius). Built once the island is planted.
func _far_rocks() -> void:
	var layer := _rock_layer()
	if layer.is_empty() or layer.has("far_rocks"):
		return
	var kinds: Array = layer["kinds"]
	var packed := {}         # Vector3i(cell x, cell z, kind) -> PackedFloat32Array
	for key in layer["cache"]:
		var bufs: Array = layer["cache"][key]
		for k in bufs.size():
			var buf: PackedFloat32Array = bufs[k]
			for i in range(0, buf.size(), STRIDE):
				if Vector3(buf[i + 1], buf[i + 5], buf[i + 9]).length() < 0.8:
					continue
				var slot := Vector3i(int(floor(buf[i + 3] / FAR_CELL)), int(floor(buf[i + 11] / FAR_CELL)), k)
				var into: PackedFloat32Array = packed.get(slot, PackedFloat32Array())
				into.append_array(buf.slice(i, i + STRIDE))
				packed[slot] = into
	var holder := Node3D.new()
	holder.name = "FarRocks"
	add_child(holder)
	var count := 0
	for slot: Vector3i in packed:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var lods: Array = kinds[slot.z]["lods"]
		mm.mesh = lods[lods.size() - 1]
		var buf: PackedFloat32Array = packed[slot]
		mm.instance_count = buf.size() / STRIDE
		mm.buffer = buf
		count += mm.instance_count
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.custom_aabb = AABB(Vector3(slot.x * FAR_CELL - 10.0, -60.0, slot.y * FAR_CELL - 10.0),
				Vector3(FAR_CELL + 20.0, 260.0, FAR_CELL + 20.0))
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_instance_shader_parameter(&"lod_in", float(layer["radius"]))
		mmi.set_instance_shader_parameter(&"lod_out", 0.0)
		holder.add_child(mmi)
	layer["far_rocks"] = holder
	print("[flora] %d far rocks, drawn to the horizon" % count)


## One plant or stone out of a layer's instance buffers, and its collider (the
## one standing within `near` metres of it) with it.
func _take_out(layer: Dictionary, tree: Dictionary, near: float) -> void:
	if layer.is_empty() or tree.is_empty():
		return
	var key: Vector2i = tree["key"]
	var bufs: Variant = (layer["cache"] as Dictionary).get(key)
	if bufs == null:
		return
	var buf: PackedFloat32Array = bufs[int(tree["kind"])]
	var i := int(tree["index"])
	if i + STRIDE > buf.size():
		return
	var cut := buf.slice(0, i)
	cut.append_array(buf.slice(i + STRIDE))
	bufs[int(tree["kind"])] = cut
	# The tile's open levels take the shorter buffer as they stand: nothing is
	# closed, rebuilt or reopened, so a felling costs one buffer upload a level.
	layer["rebin"] = true
	var tiles: Dictionary = layer["tiles"]
	if tiles.has(key):
		tiles[key]["bufs"] = bufs
		var held: Dictionary = tiles[key]["lods"]
		for lod in held:
			var mmi: MultiMeshInstance3D = held[lod][int(tree["kind"])]
			if mmi == null:
				continue
			mmi.multimesh.instance_count = cut.size() / STRIDE
			if not cut.is_empty():
				mmi.multimesh.buffer = cut
	# Its collider goes now. The far impostors are not repacked for one tree
	# (that walks every tile on the island): a tree near enough to fell is drawn
	# as a mesh, and the impostors catch up at the next tile crossed.
	var origin: Vector3 = tree["origin"]
	for body: Node in _col_bodies(layer):
		for c in body.get_children():
			var at: Vector3 = (c as Node3D).position
			if absf(at.x - origin.x) < near and absf(at.z - origin.z) < near:
				c.queue_free()


# ------------------------------------------------------------------ building on it

var _cleared: Array = []     # ground that has been built on: [world to its own frame, half its size]


## BUILT-ON GROUND GROWS NOTHING. Everything standing in a rectangle of ground
## (`frame` is its middle and which way it faces, `half` half its width and depth,
## metres) goes: grass, ferns, bushes, trees, boulders and their colliders. It
## stays gone for the run, for tiles placed later as well as those here now.
## `spare`: the names of layers left standing there (a fire that takes the grass,
## the ferns and the bushes and leaves the trees: ["trees", "boulders"]).
## HOW WOODED IT IS at a place, 0 (open ground) to 1 (in among the trees): by
## the trees standing within `within` metres of it, `full` of them being a wood.
## (For what being out in the open means to the player: SCRIPT_vitals.gd.)
func wooded_at(at: Vector3, within := 14.0, full := 5) -> float:
	for layer in _layers:
		if String(layer["name"]) != "trees":
			continue
		var tile := float(layer["tile"])
		var cache: Dictionary = layer["cache"]
		var stride := int(layer["stride"])
		var count := 0
		for z in range(int(floor((at.z - within) / tile)), int(floor((at.z + within) / tile)) + 1):
			for x in range(int(floor((at.x - within) / tile)), int(floor((at.x + within) / tile)) + 1):
				var key := Vector2i(x, z)
				if not cache.has(key):
					continue
				for buf: PackedFloat32Array in _drawn(layer, key, cache[key]):
					for i in range(0, buf.size(), stride):
						if Vector2(buf[i + 3] - at.x, buf[i + 11] - at.z).length() < within:
							count += 1
		return clampf(float(count) / float(maxi(full, 1)), 0.0, 1.0)
	return 0.0


func clear_ground(frame: Transform3D, half: Vector2, spare := PackedStringArray()) -> void:
	var zone := [frame.affine_inverse(), half, frame.origin, half.length(), spare]
	_cleared.append(zone)
	for layer in _layers:
		var tile := float(layer["tile"])
		var cache: Dictionary = layer["cache"]
		var lo := Vector2i(int(floor((frame.origin.x - half.length()) / tile)), int(floor((frame.origin.z - half.length()) / tile)))
		var hi := Vector2i(int(floor((frame.origin.x + half.length()) / tile)), int(floor((frame.origin.z + half.length()) / tile)))
		for z in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				if cache.has(Vector2i(x, z)):
					_sweep(layer, Vector2i(x, z), [zone])


## One tile of one layer, with whatever stands in any of `zones` taken out.
func _sweep(layer: Dictionary, key: Vector2i, zones: Array) -> void:
	var tile := float(layer["tile"])
	var middle := Vector3((float(key.x) + 0.5) * tile, 0.0, (float(key.y) + 0.5) * tile)
	var near: Array = []
	for zone in zones:
		var c: Vector3 = zone[2]
		if (zone[4] as PackedStringArray).has(String(layer["name"])):
			continue
		if Vector2(c.x - middle.x, c.z - middle.z).length() <= float(zone[3]) + tile * 0.7072:
			near.append(zone)
	if near.is_empty():
		return
	var bufs: Array = _drawn(layer, key, (layer["cache"] as Dictionary)[key])
	var stride := int(layer["stride"])
	var open: Variant = (layer["tiles"] as Dictionary).get(key)
	var gone := false
	for k in bufs.size():
		var buf: PackedFloat32Array = bufs[k]
		var kept := PackedFloat32Array()
		for i in range(0, buf.size(), stride):
			var out := false
			for zone in near:
				var at: Vector3 = (zone[0] as Transform3D) * Vector3(buf[i + 3], (zone[2] as Vector3).y, buf[i + 11])
				if absf(at.x) <= (zone[1] as Vector2).x and absf(at.z) <= (zone[1] as Vector2).y:
					out = true
					break
			if not out:
				kept.append_array(buf.slice(i, i + stride))
		if kept.size() == buf.size():
			continue
		gone = true
		bufs[k] = kept
		if open != null:
			for lod in open["lods"]:
				var mmi: MultiMeshInstance3D = open["lods"][lod][k]
				if mmi == null:
					continue
				mmi.multimesh.instance_count = kept.size() / stride
				if not kept.is_empty():
					mmi.multimesh.buffer = kept
	if not gone:
		return
	if layer.has("packed"):
		(layer["cache"] as Dictionary)[key] = [_pack_grass(bufs[0], key, tile)]
	if open != null:
		open["bufs"] = bufs
	layer["rebin"] = true
	for body: Node in _col_bodies(layer):
		for c in body.get_children():
			for zone in near:
				var at: Vector3 = (zone[0] as Transform3D) * Vector3((c as Node3D).position.x, (zone[2] as Vector3).y, (c as Node3D).position.z)
				if absf(at.x) <= (zone[1] as Vector2).x and absf(at.z) <= (zone[1] as Vector2).y:
					c.queue_free()
					break


## Half the hand-over band, as a share of the distance: SHADERINC_lod_fade's
## lod_band as it is by default. (Which levels a tile draws is worked out with
## this, the widest any plant's band is: the trees' own is far narrower.)
const LOD_BAND := 0.12
## THE TREES' HAND-OVER IS TIMED (SHADERINC_lod_fade's `lod_timed`): how long a
## tree takes to go from one level to the next once it has crossed the distance,
## seconds, and how far the eye moves before the trees' levels are looked at again.
@export_range(0.1, 2.0) var tree_lod_seconds := 0.6
const LOD_EYE_STEP := 1.0
## How far behind the camera the place the trees' levels are taken from can be
## (a fade's worth of travel): each tree is handed to the levels it could want
## from anywhere within this, on top of the usual slack.
const LOD_EYE_LAG := 6.0
var _lod_was := Vector3.ZERO
var _lod_now := Vector3.ZERO
var _lod_t := 1.0
var _lod_rate := 1.0
var _lod_set := false


## Where the timed plants' levels are taken from, and how far the fade between
## the last place and this one has got. Every frame.
func _lod_eye(at: Vector3, dt: float) -> void:
	if not _lod_set or at.distance_to(_lod_now) > 400.0:
		# (The first look, or a jump across the island: nothing to fade from.)
		_lod_set = true
		_lod_was = at
		_lod_now = at
		_lod_t = 1.0
	_lod_t = minf(_lod_t + dt * _lod_rate, 1.0)
	if _lod_t >= 1.0 and at.distance_to(_lod_now) > LOD_EYE_STEP:
		_lod_was = _lod_now
		_lod_now = at
		_lod_t = 0.0
		# (Going fast, the fades are shorter: the place must not fall far behind.)
		var speed := _heading.length()
		_lod_rate = 1.0 / clampf(LOD_EYE_LAG * 0.6 / maxf(speed, 0.01), 0.15, tree_lod_seconds)
	RenderingServer.global_shader_parameter_set(&"lod_eye_was", Vector4(_lod_was.x, _lod_was.y, _lod_was.z, 0.0))
	RenderingServer.global_shader_parameter_set(&"lod_eye_now",
			Vector4(_lod_now.x, _lod_now.y, _lod_now.z, smoothstep(0.0, 1.0, _lod_t)))


## The nearest and farthest a tile's plants can be from the camera.
func _tile_span(layer: Dictionary, key: Vector2i, at: Vector3) -> Vector2:
	var tile := float(layer["tile"])
	var flat := _tile_distance(key, tile, at)
	var dy := maxf(0.0, at.y - float(layer["height"]))
	var near := sqrt(flat * flat + dy * dy)
	# The farthest a plant's ROOT in it can be (that is what a level is chosen by):
	# across the tile's diagonal, and a few metres for ground that is not level.
	return Vector2(near, near + tile * 1.4143 + 6.0)


func _update_layer(li: int, at: Vector3) -> void:
	var layer := _layers[li]
	var tile := float(layer["tile"])
	var cam_tile := Vector2i(int(floor(at.x / tile)), int(floor(at.z / tile)))
	var tiles: Dictionary = layer["tiles"]
	var radius := float(layer["radius"])
	# High above the island nothing near the ground is near the camera.
	if at.y > radius + float(layer["height"]) + 60.0:
		radius = 0.0
	# MOVED, or only A TILE ARRIVED: either way which tiles are drawn is worked out
	# again, but the far impostors and the colliders are only redone for the first.
	# A tile arriving made both happen too, every time one did.
	var moved: bool = cam_tile != layer["cam_tile"] or radius != float(layer.get("radius_now", -1.0))
	if moved or layer.get("relook", false):
		layer["relook"] = false
		layer["cam_tile"] = cam_tile
		layer["radius_now"] = radius
		layer["rebin"] = true          # (the tiles in range are about to change)
		layer["levels_due"] = true
		var cache: Dictionary = layer["cache"]
		var asked: Dictionary = layer["asked"]
		# Tiles are held a band (and a tile) past the radius, so the last level can
		# dither out, or hand over to the impostors, instead of vanishing.
		var hold := radius * (1.0 + LOD_BAND) + tile if radius > 0.0 else 0.0
		# Placed further out than it is drawn, so a tile is ready before it is wanted
		# however fast the player is going.
		var ahead := hold + float(layer.get("prefetch", 0.0)) if radius > 0.0 else 0.0
		var reach := int(ceil(ahead / tile)) + 1
		var wanted := {}
		var ask: Array = []           # [how far from where the camera is going, tile]
		var streamed := not bool(layer.get("prefill", false))
		var going := at + _heading * LEAD
		if radius > 0.0:
			for z in range(cam_tile.y - reach, cam_tile.y + reach + 1):
				for x in range(cam_tile.x - reach, cam_tile.x + reach + 1):
					var key := Vector2i(x, z)
					var away := _tile_distance(key, tile, at)
					if away > ahead:
						continue
					if away > hold:
						if streamed and not cache.has(key) and not asked.has(key) \
								and Vector2((float(x) + 0.5) * tile, (float(z) + 0.5) * tile).length() <= _extent + tile:
							ask.append([_tile_distance(key, tile, going) + away, key])
						continue
					if Vector2((float(x) + 0.5) * tile, (float(z) + 0.5) * tile).length() > _extent + tile:
						continue
					wanted[key] = true
					if tiles.has(key):
						continue
					if cache.has(key):
						if layer.has("packed"):
							# GRASS IS OPENED OUT ON A WORKER (`_unpack_work`), not here:
							# a tile's two thousand clumps unpacked and put in order was a
							# millisecond or two, and stepping into a new tile wants a
							# whole row of them at once: the hitch at every tile's edge.
							# It is drawn when it comes back (a frame or two; these are
							# the tiles past where the grass has faded out).
							var ready: Dictionary = layer["unpacked"]
							var packed_now: PackedByteArray = cache[key][0]
							# (Is it what the tile holds NOW: by its length. Not `is_same`: an
							# array that has been to a worker and back is another one.)
							if ready.has(key) and (ready[key][2] as PackedByteArray).size() == packed_now.size():
								tiles[key] = {"bufs": [ready[key][0]], "lots": ready[key][1], "lods": {}}
								ready.erase(key)
							elif not (layer["unpacking"] as Dictionary).has(key):
								ready.erase(key)
								(layer["unpacking"] as Dictionary)[key] = true
								# (Ahead of the planting and siting in the pool: these are small,
								# and the grass is waiting on them to be seen at all.)
								_tile_tasks.append(WorkerThreadPool.add_task(_unpack_work.bind(li, key, packed_now, tile), true))
						else:
							tiles[key] = {"bufs": _drawn(layer, key, cache[key]), "lods": {}}
					elif streamed and not asked.has(key):
						# (Drawn range before prefetch: these are wanted now.)
						ask.append([_tile_distance(key, tile, going) + away - 1e4, key])
		# NEAREST TO WHERE THE CAMERA IS GOING FIRST, AND ONLY A FEW AT A TIME. The
		# square was walked row by row from a corner, and every tile handed to the
		# pool as it was met: so at speed the tiles behind were placed before the
		# ones in front, and the pool held hundreds of them, many out of range by
		# the time they were reached. Now the ones not handed out this time are
		# asked for again when the next tile arrives (`_drain` looks again).
		if not ask.is_empty():
			var room := MAX_ASKED - asked.size()
			if room > 0:
				ask.sort_custom(func(a, b): return a[0] < b[0])
				for j in mini(room, ask.size()):
					var key: Vector2i = ask[j][1]
					asked[key] = true
					_tile_tasks.append(WorkerThreadPool.add_task(_work.bind(li, key)))
		for key in tiles.keys():
			if not wanted.has(key):
				for lod in tiles[key]["lods"]:
					_close_level(tiles[key]["lods"][lod])
				tiles.erase(key)
		if layer.has("packed"):
			var ready: Dictionary = layer["unpacked"]
			for key in ready.keys():
				if not wanted.has(key):
					ready.erase(key)
		if layer.has("far") and moved:
			_repack_far(layer, at, radius)
		if layer.get("collide", false):
			_rebuild_colliders(layer, cam_tile)
	elif layer.get("col_due", false):
		_rebuild_colliders(layer, cam_tile)
	if layer.has("repack"):
		_repack_step(layer)
	if layer.get("near_field", false):
		_near_update(li, at, radius)
		return
	# WHICH LEVELS EACH TILE DRAWS, every frame: usually one, and two while any of
	# its plants are in the band round a hand-over distance (the shader then picks,
	# plant by plant and pixel by pixel, which of the two shows).
	# (NOT WHILE THE CAMERA STANDS STILL: a few hundred tiles a layer were
	# measured every frame for nothing. Half a metre moved, or the tiles in range
	# changed, and it is done again.)
	if not bool(layer.get("levels_due", true)) and at.distance_squared_to(layer.get("seen_at", Vector3.INF)) < 0.25:
		return
	layer["levels_due"] = false
	layer["seen_at"] = at
	var dists: Array = layer["dists"]
	var levels := dists.size() + 1
	var grass := layer.has("packed")
	for key in tiles:
		var t: Dictionary = tiles[key]
		var span := _tile_span(layer, key, at)
		var held: Dictionary = t["lods"]
		# GRASS IS DRAWN SHORT: only as many of the tile's clumps as its distance
		# leaves (they lie in order of lot), not all of them for the shader to fold away.
		if grass and held.has(0) and held[0][0] != null:
			if not t.has("lots"):
				var buf: PackedFloat32Array = t["bufs"][0]
				var lots := PackedByteArray()
				lots.resize(buf.size() / STRIDE_CUSTOM)
				for k in lots.size():
					lots[k] = int(round(buf[k * STRIDE_CUSTOM + 14] * 255.0))
				t["lots"] = lots
			# (By how far off it is ON THE GROUND, less the metre its clumps may lie
			# outside it: `span` takes the ground for level at zero, and on a hill
			# would call near grass far and cut what the shader would draw.)
			var shown := _grass_shown(t["lots"], maxf(_tile_distance(key, tile, at) - 1.6, 0.0))
			if shown != int(t.get("shown", -2)):
				t["shown"] = shown
				((held[0][0] as MultiMeshInstance3D).multimesh).visible_instance_count = shown
		for lod in levels:
			var lo := 0.0 if lod == 0 else float(dists[lod - 1])
			var hi := radius if lod == levels - 1 else float(dists[lod])
			var need := span.x <= hi * (1.0 + LOD_BAND) and span.y >= lo * (1.0 - LOD_BAND)
			if need and not held.has(lod):
				held[lod] = _open_level(layer, key, t["bufs"], lod, lo, hi)
				t.erase("shown")
				layer["levels_due"] = true       # (and its grass is cut short next frame)
			elif not need and held.has(lod):
				_close_level(held[lod])
				held.erase(lod)


func _close_level(mmis: Array) -> void:
	for mmi in mmis:
		if mmi != null:
			mmi.queue_free()


## EVERY PLANT NEAR THE CAMERA, SORTED INTO ITS OWN LEVEL OF DETAIL. Trees, bushes,
## ferns and boulders are not drawn a tile at a time (every plant in a tile at
## every level any of them needs, and a draw call per tile per kind per level):
## each plant goes into the one level its own distance calls for, or the two it
## is passing between, and the result is ONE MultiMesh per kind per level for
## everything in range. A few dozen draws where there were hundreds, and nothing
## submitted at a level it is not shown at.
##
## The sorting is done on a worker thread, from a snapshot of the tiles in range,
## whenever the camera has moved `step` metres (a fraction of the narrowest
## hand-over band, so nothing is ever caught at the wrong level): thousands of
## bushes are too many to sort between two frames on a phone. The main thread
## only hands the finished buffers to the MultiMeshes.
##
## A SORTING IS OUT OF DATE BY THE TIME IT IS SHOWN: the camera has gone on while
## the thread worked (and on a phone, with the pool busy laying terrain, it can
## wait its turn for a good part of a second). A plant handed to exactly the
## levels its distance called for when the sorting began is then at none of them:
## past where the one it is in lets go, and not yet in the next. It vanishes, and
## comes back at the next sorting, which is what a ring of trees blinking out
## ahead of a running player was. So each plant is given to every level it could
## be wanted at within `slack` metres either way of where it stood, the slack
## growing with how fast the camera is going; the shader shows it at the right
## one (and folds it away at the others), whichever the camera has reached. And
## a layer with few plants in range (the trees, the boulders) is not sent to a
## thread at all: it is sorted there and then, and is never out of date.
func _near_update(li: int, at: Vector3, radius: float) -> void:
	var layer := _layers[li]
	# How fast the camera is going, let down slowly so one still frame does not forget a sprint.
	var now := Time.get_ticks_msec()
	var since := maxf(float(now - int(layer.get("seen_ms", now))) / 1000.0, 0.001)
	var was: Vector3 = layer.get("seen_at", at)
	layer["seen_ms"] = now
	layer["seen_at"] = at
	layer["speed"] = maxf(float(layer.get("speed", 0.0)) * 0.97, minf(was.distance_to(at) / since, 80.0))
	# A sorting that has come back: put it on screen.
	_near_mutex.lock()
	var done: Variant = _near_done.get(li)
	_near_done.erase(li)
	_near_mutex.unlock()
	if done != null:
		_near_show(layer, done)
		layer["sorting"] = false
		if _near_tasks.has(li):
			WorkerThreadPool.wait_for_task_completion(_near_tasks[li])       # (done already: this lets the pool forget it)
			_near_tasks.erase(li)
	if layer.get("sorting", false):
		return
	var dists: Array = layer["dists"]
	var step := 0.5
	if not dists.is_empty():
		step = clampf(float(dists[0]) * LOD_BAND * 0.45, 0.4, 2.5)
	var last: Vector3 = layer.get("binned_at", Vector3(1e9, 0, 0))
	if not layer.get("rebin", true) and last.distance_to(at) <= step:
		return
	layer["rebin"] = false
	layer["binned_at"] = at
	var los := PackedFloat32Array()
	var his := PackedFloat32Array()
	for lod in dists.size() + 1:
		los.append(0.0 if lod == 0 else float(dists[lod - 1]))
		his.append(radius if lod == dists.size() else float(dists[lod]))
	# The tiles in range, as they are now. (A tile's buffers are replaced, never
	# changed in place, so the thread can read these while the game goes on.)
	var snapshot: Array = []
	var plants := 0
	if radius > 0.0:
		for key in (layer["tiles"] as Dictionary):
			var bufs: Array = layer["tiles"][key]["bufs"]
			snapshot.append(bufs.duplicate())
			for buf in bufs:
				plants += (buf as PackedFloat32Array).size()
	plants /= int(layer["stride"])
	# Half a second's travel of slack, and the step it is sorted at, and a little.
	var slack := clampf(float(layer["speed"]) * 0.5, 0.0, 16.0) + step + 0.5
	# (The trees' levels are taken from a place a little behind the camera: `_lod_eye`.)
	var lag := LOD_EYE_LAG if bool(layer.get("timed", false)) else 0.0
	slack += lag
	if plants <= NEAR_AT_ONCE:
		_near_sort(li, snapshot, at, los, his, int(layer["stride"]), (layer["kinds"] as Array).size(), step + 0.5 + lag)
		_near_mutex.lock()
		var sorted: Variant = _near_done.get(li)
		_near_done.erase(li)
		_near_mutex.unlock()
		if sorted != null:
			_near_show(layer, sorted)
		return
	layer["sorting"] = true
	var task := WorkerThreadPool.add_task(
			_near_sort.bind(li, snapshot, at, los, his, int(layer["stride"]), (layer["kinds"] as Array).size(), slack), true, "flora levels")
	_near_tasks[li] = task


## Fewer plants in range than this are sorted where they stand, not on a thread.
const NEAR_AT_ONCE := 1500


func _near_sort(li: int, snapshot: Array, at: Vector3, los: PackedFloat32Array, his: PackedFloat32Array,
		stride: int, kinds: int, slack: float) -> void:
	var levels := los.size()
	var packed: Array = []
	for k in kinds:
		var per: Array = []
		for lod in levels:
			per.append(PackedFloat32Array())
		packed.append(per)
	var flat: Array = []
	for i in kinds * levels:
		flat.append(PackedFloat32Array())
	for bufs: Array in snapshot:
		for k in kinds:
			var buf: PackedFloat32Array = bufs[k]
			for i in range(0, buf.size(), stride):
				var d := Vector3(buf[i + 3] - at.x, buf[i + 7] - at.y, buf[i + 11] - at.z).length()
				for lod in levels:
					if d > his[lod] * (1.0 + LOD_BAND) + slack:
						continue
					if lod > 0 and d < los[lod] * (1.0 - LOD_BAND) - slack:
						break
					# (Taken out of the list while it grows and put back: a packed array
					# reached through a list is a copy, and appending to one that is
					# held in two places copies the whole of it every time.)
					var slot := k * levels + lod
					var acc: PackedFloat32Array = flat[slot]
					flat[slot] = null
					acc.append_array(buf.slice(i, i + stride))
					flat[slot] = acc
	for k in kinds:
		for lod in levels:
			packed[k][lod] = flat[k * levels + lod]
	_near_mutex.lock()
	_near_done[li] = {"packed": packed, "at": at, "los": los, "his": his}
	_near_mutex.unlock()


func _near_show(layer: Dictionary, done: Dictionary) -> void:
	var packed: Array = done["packed"]
	var los: PackedFloat32Array = done["los"]
	var his: PackedFloat32Array = done["his"]
	var at: Vector3 = done["at"]
	var kinds: Array = layer["kinds"]
	var stride := int(layer["stride"])
	var near: Dictionary = layer.get("near", {})
	layer["near"] = near
	var reach := his[his.size() - 1] * (1.0 + LOD_BAND) + 80.0
	var box := AABB(at - Vector3(reach, 80.0, reach), Vector3(reach * 2.0, 220.0, reach * 2.0))
	for k in kinds.size():
		for lod in los.size():
			var buf: PackedFloat32Array = packed[k][lod]
			var slot := Vector2i(k, lod)
			var mmi: MultiMeshInstance3D = near.get(slot)
			if mmi == null:
				if buf.is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = stride == STRIDE_CUSTOM
				mm.mesh = kinds[k]["lods"][mini(lod, (kinds[k]["lods"] as Array).size() - 1)]
				mmi = MultiMeshInstance3D.new()
				mmi.multimesh = mm
				(layer["holder"] as Node3D).add_child(mmi)
				near[slot] = mmi
			mmi.multimesh.instance_count = buf.size() / stride
			if not buf.is_empty():
				mmi.multimesh.buffer = buf
			mmi.custom_aabb = box
			mmi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod < int(layer["shadow_lods"])
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			mmi.set_instance_shader_parameter(&"lod_in", los[lod])
			mmi.set_instance_shader_parameter(&"lod_out", his[lod])


## One level of detail of one tile: a MultiMeshInstance3D per kind of plant in it,
## told where it takes over (`lo`) and where it gives way (`hi`).
func _open_level(layer: Dictionary, key: Vector2i, bufs: Array, lod: int, lo: float, hi: float) -> Array:
	var tile := float(layer["tile"])
	var stride := int(layer["stride"])
	var kinds: Array = layer["kinds"]
	var mmis: Array = []
	for k in kinds.size():
		var buf: PackedFloat32Array = bufs[k]
		if buf.is_empty():
			mmis.append(null)
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = stride == STRIDE_CUSTOM
		var lods: Array = kinds[k]["lods"]
		mm.mesh = lods[mini(lod, lods.size() - 1)]
		mm.instance_count = buf.size() / stride
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		# The buffer's first origin gives the tile's ground height without another query.
		var y := buf[7]
		var h := float(layer["height"])
		mmi.custom_aabb = AABB(Vector3(float(key.x) * tile - h * 0.3, y - 30.0, float(key.y) * tile - h * 0.3),
				Vector3(tile + h * 0.6, h + 60.0, tile + h * 0.6))
		mmi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod < int(layer["shadow_lods"])
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		mmi.set_instance_shader_parameter(&"lod_in", lo)
		mmi.set_instance_shader_parameter(&"lod_out", hi)
		(layer["holder"] as Node3D).add_child(mmi)
		mmis.append(mmi)
	return mmis


const FAR_CELL := 512.0


## The trees beyond the near tiles, as impostors: one set of cards from `radius`
## out to `cross_reach`, another beyond, ALL KINDS MERGED within each FAR_CELL
## square (they share a mesh and a sheet of pictures: `_fir_cards`). A tile in the band round either distance goes into both sides of it,
## and the shader hands over between them plant by plant.
## THE FAR IMPOSTORS ARE REPACKED A SLICE A FRAME. Repacking walks every tree
## tile on the island, and done all at once on each tile crossed it was a 30 to
## 40 ms frame every second at truck speed (tests/TIME_drive.gd). So a crossing
## starts a job, `_repack_step` takes up to `REPACK_BUDGET_USEC` of a frame at it,
## and the MultiMeshes are swapped when it is through; the tile's width of slack
## in which impostors each tile is in covers the few frames that takes. And only
## the squares whose tiles changed are uploaded again.
const REPACK_BUDGET_USEC := 2500


func _repack_far(layer: Dictionary, at: Vector3, radius: float) -> void:
	layer["repack"] = {"keys": (layer["cache"] as Dictionary).keys(), "i": 0, "packed": {}, "marks": {},
			"at": at, "radius": radius}


func _repack_step(layer: Dictionary) -> void:
	var job: Dictionary = layer["repack"]
	var t0 := Time.get_ticks_usec()
	var tile := float(layer["tile"])
	var cross_reach := float(layer["cross_reach"])
	var cache: Dictionary = layer["cache"]
	var keys: Array = job["keys"]
	var packed: Dictionary = job["packed"]   # Vector3i(cell x, cell z, board) -> buffer
	var marks: Dictionary = job["marks"]     # the same -> what went into it, to tell if it changed
	var at: Vector3 = job["at"]
	var radius: float = job["radius"]
	var reaches: PackedFloat32Array = layer.get("far_reach", PackedFloat32Array())
	var i: int = job["i"]
	while i < keys.size():
		if (i & 31) == 0 and Time.get_ticks_usec() - t0 > REPACK_BUDGET_USEC:
			job["i"] = i
			return
		var key: Vector2i = keys[i]
		i += 1
		var bufs: Variant = cache.get(key)
		if bufs == null:
			continue
		var span := _tile_span(layer, key, at)
		var cx := int(floor((float(key.x) + 0.5) * tile / FAR_CELL))
		var cz := int(floor((float(key.y) + 0.5) * tile / FAR_CELL))
		for board in 2:
			# A tile's width of slack either way: this is only redone when the camera
			# crosses into another tile.
			if board == 0 and (span.y < radius * (1.0 - LOD_BAND) - tile or span.x > cross_reach * (1.0 + LOD_BAND) + tile):
				continue
			if board == 1 and span.y < cross_reach * (1.0 - LOD_BAND) - tile:
				continue
			# EVERY KIND IN THE ONE BUFFER (`_far_tile`): a square of the island is one
			# draw, however many kinds of tree stand in it.
			var from := _far_tile(layer, key, bufs)
			# ...LESS THE KINDS TOO SMALL TO BE SEEN FROM HERE (`far_reach`; the
			# shader has shrunk their cards to nothing by then). The kinds are in
			# the buffer in their order, the smallest first, so it is the front of
			# it that goes. (A tile's width of slack, as above.)
			if not reaches.is_empty():
				var skip := 0
				for k in mini((bufs as Array).size(), reaches.size()):
					if reaches[k] + tile >= span.x:
						break
					skip += ((bufs as Array)[k] as PackedFloat32Array).size() / STRIDE * STRIDE_CUSTOM
				if skip > 0:
					from = from.slice(skip)
			if from.is_empty():
				continue
			var slot := Vector3i(cx, cz, board)
			var into: PackedFloat32Array = packed.get(slot, PackedFloat32Array())
			packed[slot] = null       # (held in one place while it grows: see `_near_sort`)
			into.append_array(from)
			packed[slot] = into
			marks[slot] = int(marks.get(slot, 0)) + hash(key) + from.size()
	layer.erase("repack")
	var far: Dictionary = layer["far"]
	var mms: Dictionary = far["mms"]
	var had: Dictionary = far.get("marks", {})
	for slot in mms:
		var mmi: MultiMeshInstance3D = mms[slot]
		if not packed.has(slot):
			mmi.multimesh.instance_count = 0
		if slot.z % 2 == 0:
			mmi.set_instance_shader_parameter(&"lod_in", radius)
	for slot in packed:
		var mmi: MultiMeshInstance3D = mms.get(slot)
		if mmi == null:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = layer["far_cards"][slot.z % 2]
			mmi = MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.custom_aabb = AABB(Vector3(slot.x * FAR_CELL - 30.0, -20.0, slot.y * FAR_CELL - 30.0),
					Vector3(FAR_CELL + 60.0, 140.0, FAR_CELL + 60.0))
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.set_instance_shader_parameter(&"lod_in", cross_reach if slot.z % 2 == 1 else radius)
			mmi.set_instance_shader_parameter(&"lod_out", 0.0 if slot.z % 2 == 1 else cross_reach)
			(far["holder"] as Node3D).add_child(mmi)
			mms[slot] = mmi
		elif had.get(slot, -1) == marks[slot] and mmi.multimesh.instance_count > 0:
			continue          # the same tiles as last time: nothing to upload
		var buf: PackedFloat32Array = packed[slot]
		mmi.multimesh.instance_count = buf.size() / STRIDE_CUSTOM
		mmi.multimesh.buffer = buf
	far["marks"] = marks


## A tile's plants as their far cards are drawn: each one's place, and after it
## which kind it is and whether its picture is turned over (1 or -1: half of
## them are, so a wood of one kind is not one silhouette over and over), which
## SHADER_impostor's `sheet_cards` reads. Made once for a tile and kept; made
## again when a tree has gone from it (told by its length).
func _far_tile(layer: Dictionary, key: Vector2i, bufs: Array) -> PackedFloat32Array:
	var count := 0
	for buf: PackedFloat32Array in bufs:
		count += buf.size() / STRIDE
	var kept: Dictionary = layer["far"]["tiles"]
	var have: Variant = kept.get(key)
	if have != null and (have as PackedFloat32Array).size() == count * STRIDE_CUSTOM:
		return have
	var out := PackedFloat32Array()
	out.resize(count * STRIDE_CUSTOM)
	var o := 0
	for k in bufs.size():
		var buf: PackedFloat32Array = bufs[k]
		for i in range(0, buf.size(), STRIDE):
			for j in STRIDE:
				out[o + j] = buf[i + j]
			out[o + 12] = float(k)
			out[o + 13] = 1.0 if (int(absf(buf[i + 3]) * 3.7 + absf(buf[i + 11]) * 5.3) & 1) == 0 else -1.0
			out[o + 14] = 0.0
			out[o + 15] = 0.0
			o += STRIDE_CUSTOM
	kept[key] = out
	return out
