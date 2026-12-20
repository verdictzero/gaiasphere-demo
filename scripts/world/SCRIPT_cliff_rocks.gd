class_name CliffRocks
extends Node3D

# ROCK AGAINST THE WALLS OF THE TABLELANDS (IslandField's mesa_*): mostly THE
# BLOCK (the user's own chunk of cliff, assets/cliff_block: one at every place
# along every wall, half in it, turned any way round and scaled a lot, so the
# tiers are built of stacked blocks as in the example it came from), with
# clusters of shards and now and then one of the old kit among them.
#
# (Of the shards, as first written:) SHARDS OF ROCK CROWDED AGAINST THE WALLS. A wall in a height field is a smooth sheet stretched between two
# levels; from any distance it reads as a ramp painted grey. So the walls are
# lined with rock, the way a real escarpment is: TALL, JAGGED SHARDS (the user:
# "more jagged, layered, almost no gaps, they can overlap, think tall aspect
# ratio shards"), several deep, the back ones pressed into the wall and standing
# to its top or over it, the front ones shorter and leaning out, all of them
# overlapping, so the wall disappears behind broken columns of stone.
#
# THE SHARDS are made here, not modelled (`shard_mesh`): an irregular five- to
# eight-sided column about five times as tall as it is wide, WIDER AT THE TOP THAN
# THE FOOT (the user: "wider at the top as a rule"), stepped out and in as it rises
# like stacked strata, drifting off true, its top broken off on a jagged slant,
# every face flat so every edge is sharp. A dozen of them, each
# handed down through every level of detail the simplifier makes (MeshLods). Their
# surface is the terrain's own rock (SHADER_cliff_rock.gdshader, with every value
# copied off the terrain's material), so where a shard goes into the wall the
# grain runs on across the join.
#
# WHERE: the island is searched once on a fine grid for wall; wherever it is one
# (not the island's outer edge, nor the middle the tablelands leave alone) a
# cluster of shards goes. That runs on a worker thread with its own copy of the
# field, and its answer is kept in user:// (keyed by everything that shapes it).
#
# DRAWN as MultiMeshes, one per shard and level of detail in each 256 m square,
# handed over by distance through a dither (SHADERINC_lod_fade); the last level
# at any distance: rocks never go. SOLID where the player is: a hull for each
# shard within `solid_reach`, gathered again as the player moves.

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
## Metres between the points the walls are searched at.
@export var search_step := 4.5
## How steep (rise over run) the ground must be to count as a wall.
@export var wall_slope := 1.05
## ON THE HILLS (the tablelands off: the island as it was, smooth and rolling) the
## rock is PEPPERED over the steep faces, not built along walls: ground at least
## this steep takes a rock at this share of the places searched, each sized to
## the face it stands in, between these heights (metres). (The slope is past
## where the terrain's shader has the face all rock, `cliff_face`: a model
## always stands in rock of its own kind, never in grass.)
@export var hill_slope := 0.57
@export_range(0.0, 1.0) var pepper := 1.0
@export var hill_height := Vector2(3.0, 11.0)
## The share of those places that take a second, smaller block between.
@export_range(0.0, 1.0) var fill := 0.8
@export var enabled := true
## Shards to a place on the wall, (least, most).
@export var cluster := Vector2i(2, 4)
## Height against the wall's: the back row's, and the front row's.
@export var back_height := Vector2(0.95, 1.3)
@export var front_height := Vector2(0.45, 0.8)
## A shard's width against its height (it is tall and thin).
@export var aspect := Vector2(0.17, 0.28)
@export var solid_reach := 60.0
## The share of places on a wall that also get one of the old kit's masses.
@export var kit_share := 0.06

## How many different shards are made.
const SHARDS := 12
## AND THE OLD KIT, mixed in (the user: "keep the old kit though and mix it in as
## necessary"): buttresses, slabs and pillars from assets/cliff, made to hang from
## an island's rim, so their origin is at their top. Where a wall is tall enough,
## one place in `kit_share` gets one, faced out of the wall, with the shards
## wedged in round and in front of it. Numbered after the shards.
## name, (min, max) of the wall heights it suits, metres
const KIT := [
	["cliff_buttress_a", 8.0, 90.0],
	["cliff_buttress_b", 8.0, 90.0],
	["cliff_slab_a", 4.0, 45.0],
	["cliff_pillar_a", 14.0, 90.0],
	["cliff_pillar_b", 14.0, 90.0],
]
## How much of each one's height is under the ground it stands on (the pillars
## narrow downward: the whole narrow end).
const KIT_SUNK := [0.06, 0.06, 0.06, 0.2, 0.26]
const TILE := 256.0
const LOD_BAND := 0.12
## The side of the small squares the blocks' near levels are drawn in.
const NEAR_TILE := 40.0
const CACHE_VERSION := 23   # (the layout; how it is drawn is not kept)
## Past this every rock in a square is drawn in ONE draw, as the simplest shard
## (at this distance one broken column is as good as another): a draw a square,
## not one for every kind of rock in it.
const FAR_AT := 600.0
## What a build ships (tests/BAKE_island.gd writes it), read before user://.
const BAKED := "res://data/bake/cliff_rocks.bake"
const CELL := 32.0
## (Baked by tools/bake_cliff_block.py: its vertex colour carries edge wear and
## crevice light for the shader.)
const BLOCK := "res://assets/cliff_block/cliff_block.glb"
## Triangles in the block's second level of detail.
const BLOCK_LOD1 := 700
## And in its first: the block as handed over is 6,724.
const BLOCK_LOD0 := 1000
## Of the places on a wall, the share that also get a few shards in front.
## (NONE NOW: the user, "let's remove those shards entirely from the game". The
## walls are the block and the old kit; the shards' shapes are still made, as
## the first numbers of the kinds, and none is placed.)
const SHARD_SHARE := 0.0

var _field: IslandField
var _meshes: Array = []    # shard -> [lod meshes]
var _lod_ends: Array = []  # shard -> [distances]
var _far_mesh: Mesh         # the block at its very simplest: every rock past `far`
var _hulls := {}           # shard -> hull points of a coarse level
var _kit_size: Array = []  # kit -> size in metres, as made
var _kit_low: Array = []   # kit -> how far below its origin it reaches, as made
var _material: ShaderMaterial
var _rocks: Array = []     # [kind, Transform3D, Color: the ground beside it (see `_ground_at`)]
var _task := -1
var _result: Array = []
var _solid: StaticBody3D
var _solid_at := Vector3(1e9, 0, 0)
var _explorer: Node3D
## How the rocks are drawn by distance: see `_apply_view`.
const ALL_REACH := 6000.0
var view := {"lod": 1.0, "far": FAR_AT, "reach": ALL_REACH, "shadow": 250.0, "occlusion": true}
var _near: Array = []      # every near MultiMeshInstance3D (meta: its own lo and hi)
var _far: Array = []       # every square's far one
var _cells := {}           # Vector2i (CELL metres) -> [indices into _rocks], for what is solid


var _laid := false


var _solid_task := -1
var _solid_made: StaticBody3D


func _ready() -> void:
	var world := get_node_or_null(world_path)
	_explorer = get_node_or_null(explorer_path) as Node3D
	if world == null or not world.has_method(&"get_field"):
		return
	_field = world.call(&"get_field")
	_feet = {}
	cave_field = null
	if _field != null and _field.cave_enabled:
		_field.cave_path()           # (built here, on this thread, before anyone reads it)
		cave_field = _field
	layout_key = ""
	if _field == null or not enabled:
		set_process(false)
		return
	add_to_group(Prewarm.GROUP)
	for i in SHARDS:
		var lods: Array = MeshLods.chain(shard_mesh(i), 16)
		# (TWO LEVELS OF A SHARD, its own and its simplest: there are twelve kinds
		# of them, and every level of every kind is a draw in every square. A
		# shard is a hundred-odd triangles to begin with.)
		if lods.size() > 2:
			lods = [lods[0], lods.back()]
		_meshes.append(lods)
		_lod_ends.append(MeshLods.distances(lods.size(), 45.0, 1.7))
	var sizes := {}
	for entry in JSON.parse_string(FileAccess.get_file_as_string("res://assets/cliff/manifest.json")):
		var sz: Array = entry["size_m"]
		sizes[entry["name"]] = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
	for kind in KIT:
		var lods: Array = MeshLods.chain(Flora._mesh_of("res://assets/cliff/%s/%s_lod0.gltf" % [kind[0], kind[0]]) as ArrayMesh)
		if lods.size() > 3:
			lods = [lods[0], lods[lods.size() / 2], lods.back()]
		_meshes.append(lods)
		var size: Vector3 = sizes.get(kind[0], Vector3(16, 26, 11))
		_kit_size.append(size)
		_kit_low.append((lods[0] as Mesh).get_aabb().position.y)
		_lod_ends.append(MeshLods.distances(lods.size(), maxf(size.x, size.y) * 1.2))
	# THE BLOCK (assets/cliff_block, tools/bake_cliff_block.py): the user's own
	# chunk of cliff, the main thing the walls are built of. Numbered after the kit.
	var block := Flora._mesh_of(BLOCK) as ArrayMesh
	# ITS SECOND LEVEL IS 700 TRIANGLES (the user's figure), not the half the
	# simplifier's chain would give next: the whole block only within 30 m, then
	# straight to 700, then on down the chain from there.
	var halves: Array = MeshLods.chain(block, 24)
	# (And its first, the block itself, taken down to 1000: the user's figure too.)
	var chain: Array = [MeshLods.reduced(block, BLOCK_LOD0), MeshLods.reduced(block, BLOCK_LOD1)]
	# (THEN TWO MORE AND NO MORE, about 210 and 52 triangles: every level is
	# another draw of every square in reach, and its triangles besides.)
	for want: int in [300, 75]:
		for m: ArrayMesh in halves:
			if m.surface_get_array_index_len(0) / 3 < want:
				chain.append(m)
				break
	_far_mesh = halves.back()
	_meshes.append(chain)
	var box := block.get_aabb()
	_kit_size.append(box.size)
	_kit_low.append(box.position.y)
	_lod_ends.append([30.0, 55.0, 130.0].slice(0, chain.size() - 1))
	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/SHADER_cliff_rock.gdshader")
	var terrain := world.get(&"terrain_material") as ShaderMaterial
	if terrain != null:
		for p in ["ground_albedo", "ground_normal", "macro_noise", "rock_size", "rock_tint", "brightness",
				"macro_strength", "normal_strength", "triplanar_sharpness", "detail_distance",
				# (and what the tops are drawn with: the ground's own surfaces)
				"stochastic", "stochastic_scale", "moss_size", "soil_size", "litter_size", "sand_size",
				"meadow_size", "dry_size", "floor_size", "moss_tint", "soil_tint", "litter_tint", "sand_tint",
				"meadow_tint", "dry_tint", "floor_tint",
				"strata_strength", "strata_bed", "strata_warp", "strata_dip",
				"strata_colour", "strata_colour_bed", "strata_colour_a", "strata_colour_b", "strata_colour_c",
				"strata_colour_d", "strata_colour_e", "normal_reach", "stochastic_reach"]:
			var v: Variant = terrain.get_shader_parameter(p)
			if v != null:
				_material.set_shader_parameter(p, v)
	laid_out = false
	layout_key = _cache_path()
	var cached := _read_cache()
	if not cached.is_empty():
		_rocks = cached
		_laid = true
		_build()
		return
	var copy := _field.clone()
	_task = WorkerThreadPool.add_task(func() -> void: _result = _layout(copy), false, "cliff rocks")


func _process(_delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(_delta)
	Hitch.add(&"Cliffs", hitch_from)


func _frame_job(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_rocks = _result
		_laid = true
		_write_cache(_rocks)
		_build()
	if _solid_task >= 0 and WorkerThreadPool.is_task_completed(_solid_task):
		WorkerThreadPool.wait_for_task_completion(_solid_task)
		_solid_task = -1
		_take_solid()
	if _rocks.is_empty() or _explorer == null:
		return
	# (Round the truck when it is being driven: the driver's own body is left
	# where they got in, and the rocks were solid there and nowhere the truck was.)
	var here := _explorer.global_position
	var ridden: Variant = _explorer.get("driving")
	if ridden is Node3D:
		here = (ridden as Node3D).global_position
	if here.distance_to(_solid_at) > solid_reach * 0.25:
		_make_solid(here)


# ------------------------------------------------------------------ the shards

## Shard number `which`: a column one unit tall and about one across, its foot a
## little below 0 (it stands in the ground) and its broken tip about 1. Flat
## faces throughout. Made the same way every time for the same number.
static func shard_mesh(which: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5A4D + which * 7919
	var sides := rng.randi_range(5, 8)
	# The outline: uneven sides, uneven radii.
	var angles: Array = []
	for i in sides:
		angles.append((float(i) + rng.randf_range(-0.3, 0.3)) / float(sides) * TAU)
	var radii: Array = []
	for i in sides:
		radii.append(rng.randf_range(0.55, 1.0) * 0.34)     # (narrow at the foot: it widens upward)
	# The rings it rises through: narrowing, drifting, and here and there stepped
	# in (a stratum's ledge) or out (the next one standing proud).
	var rings: Array = []          # [y, scale, offset]
	var levels := rng.randi_range(7, 10)
	var scale := 1.0
	var off := Vector2.ZERO
	var drift := Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05))
	for k in levels:
		var t := float(k) / float(levels - 1)
		var y := lerpf(-0.08, 0.86, t) + (rng.randf_range(-0.02, 0.02) if k > 0 and k < levels - 1 else 0.0)
		if k > 0:
			# WIDER AT THE TOP, as a rule (the user's): it flares as it rises, a
			# stratum standing out over the one below now and then, and now and
			# then one tucked in under it.
			scale *= rng.randf_range(1.02, 1.08)
			if rng.randf() < 0.3:
				scale *= rng.randf_range(1.08, 1.18)        # a band standing out over the last
			elif rng.randf() < 0.15:
				scale *= rng.randf_range(0.9, 0.96)         # one tucked in under the next
			off += drift + Vector2(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.03, 0.03))
		rings.append([y, scale, off, []])
	# Each ring's points, a little roughened.
	for ring: Array in rings:
		var pts: Array = ring[3]
		for i in sides:
			var r := float(radii[i]) * float(ring[1]) * rng.randf_range(0.92, 1.06)
			var a := float(angles[i]) + rng.randf_range(-0.05, 0.05)
			pts.append(Vector3(cos(a) * r + (ring[2] as Vector2).x, float(ring[0]), sin(a) * r + (ring[2] as Vector2).y))
	# The top broken off on a slant, up to a point set off the middle.
	var top: Array = rings[rings.size() - 1][3]
	var tilt := Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.35, 0.35))
	for i in sides:
		var q: Vector3 = top[i]
		top[i] = Vector3(q.x, q.y + tilt.dot(Vector2(q.x, q.z)) + rng.randf_range(-0.03, 0.03), q.z)
	var centre := Vector3.ZERO
	for q: Vector3 in top:
		centre += q
	centre /= float(sides)
	# (Broken off, not sharpened: a low point, the top a jagged slant.)
	var apex := centre + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.02, 0.08), rng.randf_range(-0.12, 0.12))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in rings.size() - 1:
		var lo: Array = rings[k][3]
		var hi: Array = rings[k + 1][3]
		var axis := Vector3((rings[k][2] as Vector2).x, 0.0, (rings[k][2] as Vector2).y)
		for i in sides:
			var j := (i + 1) % sides
			var out: Vector3 = ((lo[i] + lo[j] + hi[i]) / 3.0 - axis) * Vector3(1, 0, 1)
			_tri(st, lo[i], hi[i], lo[j], out)
			_tri(st, lo[j], hi[i], hi[j], out)
	for i in sides:
		_tri(st, top[i], apex, top[(i + 1) % sides], Vector3.UP)
	var base: Array = rings[0][3]
	var bottom := Vector3(0.0, -0.08, 0.0)
	for i in sides:
		_tri(st, base[(i + 1) % sides], bottom, base[i], Vector3.DOWN)
	# (Indexed, or the simplifier has nothing to work on and makes no levels.)
	st.index()
	return st.commit()


## One flat triangle, wound to face `outward` (roughly: away from the shard).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot(outward) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	# GODOT'S FRONT FACE IS CLOCKWISE: with the normal toward the eye, the corners
	# go round the other way from the way the cross product above has them. They
	# were added a, b, c, so every shard was INSIDE OUT: its outer faces culled,
	# and the far walls' insides drawn through it (the user: "this weird inverted
	# shard ... several of these in all multi-cliff faces").
	for v: Vector3 in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)


# ------------------------------------------------------------------ where

## Every shard: [which, transform]. A pure function of the field.
func _layout(field: IslandField) -> Array:
	var out: Array = []
	var isl: IslandField.Island = field.island_in_cell(field.hub_cell())
	if isl == null:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = field.world_seed ^ 0xC11FF
	var reach := isl.radius * 1.15
	var n := int(reach * 2.0 / search_step)
	var hills := not field.mesa_enabled
	var keep := 0.0 if hills else field.mesa_keep + field.mesa_keep_ease * 0.3
	var steep := hill_slope if hills else wall_slope
	var back := 6.0 if hills else 12.0
	# (Inside the middle only the cows' meadow's own walls: FlowTerrain's meadow.)
	var flows: FlowTerrain = field.flows_for(isl)
	var meadow := Vector2.INF
	if flows != null and flows.crash_site()[1] != Vector2.ZERO:
		meadow = flows._meadow_c
	var mere := -1e9
	if flows != null:
		mere = float(isl.base_y) + float(flows.lagoon_level())
	var stats := [0, 0, 0, 0, 0, 0, 0, 0]
	for j in n:
		for i in n:
			var p := isl.center + Vector2(-reach + (float(i) + rng.randf()) * search_step,
					-reach + (float(j) + rng.randf()) * search_step)
			# THE TERRACES BY THE WRECK ARE WALLS TOO (the user: "we repeat that in
			# the start terrace area"): on the meadow's hill the little cliffs
			# between its tiers are lined with rock like any other, right in to
			# the mere; only the shuttle's own skid, the ramp through them, is
			# kept clear.
			var on_hill := meadow != Vector2.INF and p.distance_to(meadow) < FlowTerrain.MEADOW_R + FlowTerrain.MEADOW_RAMP
			if p.distance_to(isl.center) < keep and not on_hill:
				continue
			# (No rock on the shuttle's path: the exception to the rule.)
			if flows != null and flows.crash_clear(p.x, p.y) < (11.0 if on_hill else (90.0 if hills else 130.0)):
				continue
			var m := field.mask_for(isl, p.x, p.y)
			if m < (0.04 if hills else field.mesa_shore * 1.5):
				continue          # the island's own edge: its wall is not a tableland's
			if field.cave_near(p.x, p.y, 9.0):
				continue          # (the cave's mouth has rock of its own: SCRIPT_cave.gd)
			var h := field.height_at(p.x, p.y, -1e9)
			var hx := field.height_at(p.x + 2.0, p.y, h)
			var hz := field.height_at(p.x, p.y + 2.0, h)
			var grad := Vector2(hx - h, hz - h) / 2.0
			# (Not under the mere: its banks are the steepest ground there is, and a
			# cliff nobody sees is no cliff.)
			if hills and h < mere + 1.2:
				continue
			if hills and OS.has_environment("CLIFF_STATS"):
				for t in 8:
					if grad.length() >= 0.3 + 0.1 * t:
						stats[t] += 1
			if grad.length() < steep:
				continue
			if hills and rng.randf() > pepper:
				continue
			var out_dir := -grad.normalized()          # down the wall: the way it looks
			var along := Vector2(-out_dir.y, out_dir.x)
			# (A terrace's tread is eleven metres: measured nearer in, or the wall
			# above is taken for part of this one.)
			var back_here := 4.5 if on_hill else back
			var top := field.height_at(p.x - out_dir.x * back_here, p.y - out_dir.y * back_here, h)
			var foot := field.height_at(p.x + out_dir.x * back_here, p.y + out_dir.y * back_here, h)
			var tall := top - foot
			if tall < (2.4 if on_hill else 3.0):
				continue
			if hills:
				# An outcrop in a slope, not a tier's wall: as big as the face is steep,
				# within its limits, its foot and top taken about where it stands.
				tall = clampf(tall * rng.randf_range(0.6, 1.2), hill_height.x, hill_height.y)
				foot = h - tall * 0.5
				top = h + tall * 0.5
			# The ground at the wall's top, for the rocks' own tops to carry on.
			# (Read well back from the edge, on the level: at the lip itself the
			# ground is steep, and steep ground is bare of wood and half rock, which
			# is not what the plateau beside the rock is.)
			var turf := _ground_at(field, p - out_dir * 12.0).lerp(_ground_at(field, p - out_dir * 20.0), 0.5)
			# THE BLOCK, at every place: half in the wall, turned any way round, and
			# scaled a lot (the user: "just randomize its rotation and scale a lot"),
			# about as tall as the tier it stands against.
			var bsize: Vector3 = _kit_size[KIT.size()]
			var by := tall * rng.randf_range(0.85, 1.35) / bsize.y
			var bscale := Vector3(by * rng.randf_range(0.7, 1.9), by, by * rng.randf_range(0.7, 1.9))
			var bturn := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.14, 0.14)) \
					* Basis(Vector3.BACK, rng.randf_range(-0.14, 0.14))
			var bat := p - out_dir * rng.randf_range(0.0, 1.5) + along * rng.randf_range(-1.5, 1.5)
			# (Its middle a little under the wall's: its foot in the ground below.)
			var bmid := (foot + top) * 0.5 - (float(_kit_low[KIT.size()]) + bsize.y * 0.5) * by - rng.randf_range(0.3, 1.2)
			out.append([SHARDS + KIT.size(), Transform3D(bturn.scaled_local(bscale), Vector3(bat.x, bmid, bat.y)), turf])
			# AND MIDWAY UP THE FACE, BETWEEN: on a hill's face a second, smaller
			# block more often than not, half sunk in the slope a little way along
			# it and up or down it from the first, so a face is filled with rock
			# standing out of it and not dotted with single outcrops.
			if hills and rng.randf() < fill:
				var fs := by * rng.randf_range(0.45, 0.8)
				var fscale := Vector3(fs * rng.randf_range(0.8, 1.7), fs, fs * rng.randf_range(0.8, 1.7))
				var fturn := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)) \
						* Basis(Vector3.BACK, rng.randf_range(-0.2, 0.2))
				var fat := p + along * rng.randf_range(-1.0, 1.0) * search_step * 0.9 + out_dir * rng.randf_range(-0.6, 0.6) * back
				var fh := field.height_at(fat.x, fat.y, h)
				var fmid := fh - (float(_kit_low[KIT.size()]) + bsize.y * 0.5) * fs - rng.randf_range(0.1, 0.5) * bsize.y * fs
				out.append([SHARDS + KIT.size(), Transform3D(fturn.scaled_local(fscale), Vector3(fat.x, fmid, fat.y)), turf])
			# Now and then one of the old kit's masses, in the wall, faced out of it.
			if rng.randf() < kit_share:
				var kit := _kit_for(rng, tall)
				if kit >= 0:
					var size: Vector3 = _kit_size[kit]
					var ks := tall * rng.randf_range(0.7, 1.15) / size.y / (1.0 - float(KIT_SUNK[kit]))
					var kx := ks * rng.randf_range(0.8, 1.2)
					var kz := ks * rng.randf_range(0.8, 1.15)
					var half := size.z * kz * 0.5
					var kat := p + out_dir * (half * (1.0 - 2.0 * 0.45))
					var kb := Basis(Vector3.UP, atan2(out_dir.x, out_dir.y) + rng.randf_range(-0.35, 0.35)) \
							* Basis(Vector3.RIGHT, rng.randf_range(-0.1, 0.1)) * Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12))
					# (Stood on its underside: the kit hangs from its top.)
					# ITS NARROW END IN THE GROUND: a pillar tapers downward to a point, so
					# a fifth and more of it is sunk; and the ground is taken at the lowest
					# of its footprint, so on a slope its outer side is not left in the air.
					var kfoot := foot
					for step: Vector2 in [Vector2.ZERO, out_dir, -out_dir, along, -along]:
						var kp := Vector2(kat.x, kat.y) + step * half
						kfoot = minf(kfoot, field.height_at(kp.x, kp.y, h))
					var sunk := size.y * ks * float(KIT_SUNK[kit])
					var ky := kfoot - sunk - rng.randf_range(0.8, 2.5) - float(_kit_low[kit]) * ks
					out.append([SHARDS + kit, Transform3D(kb.scaled_local(Vector3(kx, ks, kz)), Vector3(kat.x, ky, kat.y)), turf])
			# And at some, a cluster of shards in front: the back of it in the wall and
			# over its top, the front shorter and leaning out, overlapping.
			if rng.randf() >= SHARD_SHARE:
				continue
			for c in rng.randi_range(cluster.x, cluster.y):
				var row := rng.randf()                  # 0 at the wall, 1 at the front
				var hr := lerpf(rng.randf_range(back_height.x, back_height.y),
						rng.randf_range(front_height.x, front_height.y), row)
				var height := tall * hr
				var width := clampf(height * rng.randf_range(aspect.x, aspect.y), 1.0, 9.0)
				# WEDGED IN TOGETHER (the user's): the rows pushed into one another and
				# each shard into its neighbours, so no daylight shows between them.
				var at := p + out_dir * lerpf(-width * 0.7, width * 0.55, row) \
						+ along * rng.randf_range(-search_step * 0.5, search_step * 0.5)
				var ground := foot if row > 0.4 else lerpf(foot, h, 0.3)
				var basis := Basis(Vector3.UP, rng.randf() * TAU)
				# Leaning out from the wall a little, more in front; never straight.
				var lean_axis := Vector3(along.x, 0.0, along.y)
				basis = Basis(lean_axis, rng.randf_range(-0.05, 0.08 + 0.12 * row)) \
						* Basis(Vector3(out_dir.x, 0.0, out_dir.y), rng.randf_range(-0.07, 0.07)) * basis
				var depth := width * rng.randf_range(0.7, 1.1)
				out.append([rng.randi_range(0, SHARDS - 1),
						Transform3D(basis.scaled_local(Vector3(width, height, depth)),
						Vector3(at.x, ground - rng.randf_range(0.3, 1.5), at.y)), turf])
	if OS.has_environment("CLIFF_STATS"):
		print("[cliffs] places above the water at least 0.3, 0.4 ... 1.0 steep: ", stats)
	return out


## WHAT THE GROUND IS at a point, as the rocks' shader wants it (INSTANCE_CUSTOM):
## r the wood there (the field's forest), g b a the shares of ground, earth and
## sand in the terrain's own splat (its rock left out: this is for what is not).
func _ground_at(field: IslandField, at: Vector2) -> Color:
	var s := field.sample(at.x, at.y)
	var w: Color = s.get("weights", Color(1, 0, 0, 0))
	return Color(float(s.get("forest", 0.0)), w.r, w.g, w.a)


## One of the kit that suits a wall this tall, or -1.
func _kit_for(rng: RandomNumberGenerator, tall: float) -> int:
	var fits: Array = []
	for i in KIT.size():
		if tall >= float(KIT[i][1]) and tall <= float(KIT[i][2]):
			fits.append(i)
	return -1 if fits.is_empty() else int(fits[rng.randi_range(0, fits.size() - 1)])


# ------------------------------------------------------------------ kept

func _cache_path() -> String:
	var key := "%s|%s|%s|%s|%d|%s|%s|%s|%s|%s|%s|%s|%s|%d|%s|%s|%s|%s|%s|%s|%s" % ["%s/%s" % [_field.mesa_enabled, fill], hill_slope, pepper, hill_height, CACHE_VERSION, _field.world_seed, _field.mesa_height,
			_field.mesa_levels, _field.mesa_scale, _field.mesa_warp, _field.mesa_riser, _field.mesa_ramps,
			_field.canyon_width, SHARDS * 100 + KIT.size(), search_step, wall_slope, cluster, back_height, front_height, aspect,
			kit_share]
	if _field.cave_enabled:
		key += "|cave %s %s %s" % [_field.cave_at, _field.cave_heading_deg, IslandField.CAVE_DOORS]
	return "user://cliff_rocks_%s.bin" % key.md5_text().substr(0, 12)


func _read_cache() -> Array:
	# What the build shipped, if it was made from this island as it is now.
	var b := FileAccess.open(BAKED, FileAccess.READ)
	if b != null:
		var held: Variant = b.get_var()
		if held is Dictionary and String(held.get("key", "")) == _cache_path() and held.get("rocks") is Array:
			return held["rocks"]
	var f := FileAccess.open(_cache_path(), FileAccess.READ)
	if f == null:
		return []
	var v: Variant = f.get_var()
	return v if v is Array else []


## For the bake (tests/BAKE_island.gd): true once the rocks are placed, and the
## layout written where a build will ship it.
func placed() -> bool:
	return _task < 0 and (_laid or _field == null or not enabled)


func save_bake() -> int:
	var f := FileAccess.open(BAKED, FileAccess.WRITE)
	if f == null:
		return 0
	f.store_var({"key": _cache_path(), "rocks": _rocks})
	return _rocks.size()


func _write_cache(rocks: Array) -> void:
	var f := FileAccess.open(_cache_path(), FileAccess.WRITE)
	if f != null:
		f.store_var(rocks)


# ------------------------------------------------------------------ drawn

## WHERE THE ROCKS STAND, for whatever must keep off them (Flora's trees, ferns
## and grass): true if (x, z) is under one, or within `spare` metres of it. Each
## is taken as a disc about its middle. Read from any thread once `laid_out`.
static var laid_out := true
## What the layout was made from (the cache's name): Flora's bake goes by it too.
static var layout_key := ""
static var _feet := {}        # Vector2i (FOOT m cells) -> [Vector3(x, z, radius)]
const FOOT := 16.0


## The field with a cave in it, if there is one (nothing grows in its trench).
static var cave_field: IslandField


static func covers(x: float, z: float, spare := 0.0) -> bool:
	if cave_field != null and cave_field.cave_near(x, z, spare + 2.0):
		return true
	var got: Variant = _feet.get(Vector2i(int(floor(x / FOOT)), int(floor(z / FOOT))))
	if got == null:
		return false
	for d: Vector3 in got:
		var r := d.z + spare
		if (x - d.x) * (x - d.x) + (z - d.y) * (z - d.y) < r * r:
			return true
	return false


func _footprints() -> void:
	var feet := {}
	for rock: Array in _rocks:
		var t: Transform3D = rock[1]
		var box: AABB = (_meshes[int(rock[0])][0] as Mesh).get_aabb()
		var mid := t * box.get_center()
		var r := 0.42 * maxf(box.size.x * t.basis.x.length(), box.size.z * t.basis.z.length())
		var lo := Vector2i(int(floor((mid.x - r - 2.0) / FOOT)), int(floor((mid.z - r - 2.0) / FOOT)))
		var hi := Vector2i(int(floor((mid.x + r + 2.0) / FOOT)), int(floor((mid.z + r + 2.0) / FOOT)))
		for cz in range(lo.y, hi.y + 1):
			for cx in range(lo.x, hi.x + 1):
				var c := Vector2i(cx, cz)
				if not feet.has(c):
					feet[c] = []
				feet[c].append(Vector3(mid.x, mid.z, r))
	_feet = feet
	laid_out = true


func _build() -> void:
	_footprints()
	var tiles := {}            # Vector2i -> {kind: [transforms]}
	_cells.clear()
	for index in _rocks.size():
		var rock: Array = _rocks[index]
		var t: Transform3D = rock[1]
		var key := Vector2i(int(floor(t.origin.x / TILE)), int(floor(t.origin.z / TILE)))
		if not tiles.has(key):
			tiles[key] = {}
		var per: Dictionary = tiles[key]
		if not per.has(rock[0]):
			per[rock[0]] = []
		per[rock[0]].append([t, rock[2]])
		var cell := Vector2i(int(floor(t.origin.x / CELL)), int(floor(t.origin.z / CELL)))
		# (Taken out, added to and put back: appending to it through a cast added
		# to a copy, every cell stayed empty and NO ROCK WAS EVER SOLID.)
		var held: PackedInt32Array = _cells.get(cell, PackedInt32Array())
		held.append(index)
		_cells[cell] = held
	var half_diag := TILE * 0.71
	# The far stand-in is the block at its very simplest (a couple of dozen
	# triangles), put into each rock's own box.
	var far_mesh: Mesh = _far_mesh
	var far_box := far_mesh.get_aabb()
	var boxes: Array = []
	for lods: Array in _meshes:
		boxes.append((lods[0] as Mesh).get_aabb())
	var draws := 0
	for key: Vector2i in tiles:
		var origin := Vector3((float(key.x) + 0.5) * TILE, 0.0, (float(key.y) + 0.5) * TILE)
		var far := PackedFloat32Array()        # every rock in the square, as the simplest shard
		for k: int in tiles[key]:
			var list: Array = tiles[key][k]
			var lods: Array = _meshes[k]
			var ends: Array = _lod_ends[k]
			for entry: Array in list:
				var t: Transform3D = entry[0]
				var turf: Color = entry[1]
				var b := t.basis
				var o := t.origin - origin
				if k != SHARDS + KIT.size():
					var box: AABB = boxes[k]
					var fit := b * Basis.from_scale(box.size / far_box.size)
					o += b * box.get_center() - fit * far_box.get_center()
					b = fit
				far.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
						turf.r, turf.g, turf.b, turf.a])
			# THE BLOCKS' NEAR LEVELS IN SMALL SQUARES OF THEIR OWN: a draw is
			# every rock in its square, so a 256 m square drew all its hundred-odd
			# blocks at a thousand triangles each for the few the player stood by.
			var cells := {}
			if k == SHARDS + KIT.size():
				for entry: Array in list:
					var at: Vector3 = (entry[0] as Transform3D).origin
					var cell := Vector2i(floori(at.x / NEAR_TILE), floori(at.z / NEAR_TILE))
					if not cells.has(cell):
						cells[cell] = []
					(cells[cell] as Array).append(entry)
			for l in lods.size():
				var lo := float(ends[l - 1]) if l > 0 else 0.0
				var hi := 1e9 if l == lods.size() - 1 else float(ends[l])
				var fine := not cells.is_empty() and l < lods.size() - 1
				var groups: Array = cells.values() if fine else [list]
				for group: Array in groups:
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.use_custom_data = true
					mm.mesh = lods[l]
					mm.instance_count = group.size()
					for i in group.size():
						var t: Transform3D = group[i][0]
						mm.set_instance_transform(i, Transform3D(t.basis, t.origin - origin))
						mm.set_instance_custom_data(i, group[i][1])
					var mmi := MultiMeshInstance3D.new()
					mmi.multimesh = mm
					mmi.material_override = _material
					mmi.position = origin
					# (Where it is drawn from and to is `_apply_view`'s, from these.)
					mmi.set_meta(&"lo", lo)
					mmi.set_meta(&"hi", hi)
					mmi.set_meta(&"half", (NEAR_TILE if fine else TILE) * 0.71)
					add_child(mmi)
					_near.append(mmi)
					draws += 1
		# ROCKS NEVER GO: past FAR_AT the whole square in one draw, at any distance.
		var fm := MultiMesh.new()
		fm.transform_format = MultiMesh.TRANSFORM_3D
		fm.use_custom_data = true
		fm.mesh = far_mesh
		fm.instance_count = far.size() / 16
		fm.buffer = far
		var fmi := MultiMeshInstance3D.new()
		fmi.multimesh = fm
		fmi.material_override = _material
		fmi.position = origin
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fmi)
		_far.append(fmi)
	_apply_view()
	var count := [0, 0, 0]
	for rock in _rocks:
		var k := int(rock[0])
		count[0 if k < SHARDS else (1 if k < SHARDS + KIT.size() else 2)] += 1
	print("[cliffs] %d blocks, %d shards and %d of the old kit against the walls, in %d squares (%d near draws at most)" % [
			count[2], count[0], count[1], tiles.size(), draws])


## HOW FAR EACH LEVEL IS DRAWN, from `view` (the options panel's sliders): every
## hand-over distance times `lod`; past `far` a square's rocks in one draw; past
## `reach` nothing (ALL_REACH or more: never, "rocks never go"); shadows cast by
## the levels that end within `shadow`; `occlusion` whether what the ground hides
## is left undrawn. Each rock's own hand-over is the shader's dither, by its own
## distance; a square as a whole is only drawn while any of it may need to be.
func _apply_view() -> void:
	var half_diag := TILE * 0.71
	var lod := float(view["lod"])
	var reach := float(view["reach"])
	var endless := reach >= ALL_REACH
	var far := float(view["far"]) if endless else minf(float(view["far"]), reach)
	var hide := not bool(view["occlusion"])
	for mmi: MultiMeshInstance3D in _near:
		var lo := float(mmi.get_meta(&"lo")) * lod
		var hi := minf(float(mmi.get_meta(&"hi")) * lod, far)
		half_diag = float(mmi.get_meta(&"half", TILE * 0.71))
		mmi.visible = lo < far
		mmi.ignore_occlusion_culling = hide
		mmi.set_instance_shader_parameter(&"lod_in", lo)
		mmi.set_instance_shader_parameter(&"lod_out", hi)
		mmi.visibility_range_begin = maxf(0.0, lo * (1.0 - LOD_BAND) - half_diag)
		mmi.visibility_range_end = hi * (1.0 + LOD_BAND) + half_diag
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if hi <= float(view["shadow"]) \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	half_diag = TILE * 0.71
	for fmi: MultiMeshInstance3D in _far:
		fmi.visible = endless or reach > far
		fmi.ignore_occlusion_culling = hide
		fmi.set_instance_shader_parameter(&"lod_in", far)
		fmi.set_instance_shader_parameter(&"lod_out", 0.0 if endless else reach)
		fmi.visibility_range_begin = maxf(0.0, far * (1.0 - LOD_BAND) - half_diag)
		fmi.visibility_range_end = 0.0 if endless else reach * (1.0 + LOD_BAND) + half_diag


## One of `view`'s settings, from the options panel.
func set_view(key: String, value: Variant) -> void:
	view[key] = value
	_apply_view()


## The shards round `here` made solid: a hull each, out to `solid_reach`.
## THE BODY IS MADE ON A WORKER, hulls and all, and only put into the world
## here (the old one dropped as it goes in). Made in the frame, along a rock
## wall, it was a 72 ms stop every few seconds at a truck's speed
## (tests/CHECK_hitches.gd).
func _make_solid(here: Vector3) -> void:
	if _solid_task >= 0:
		return
	_solid_at = here
	var near := PackedInt32Array()
	var c0 := Vector2i(int(floor((here.x - solid_reach) / CELL)), int(floor((here.z - solid_reach) / CELL)))
	var c1 := Vector2i(int(floor((here.x + solid_reach) / CELL)), int(floor((here.z + solid_reach) / CELL)))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			near.append_array(_cells.get(Vector2i(cx, cz), PackedInt32Array()))
	# (The hull of each kind of shard, once, here: a mesh is not to be read on a worker.)
	for k in _meshes.size():
		if not _hulls.has(k):
			var chain: Array = _meshes[k]
			_hulls[k] = ((chain[mini(2, chain.size() - 1)] as ArrayMesh).create_convex_shape(true, true) as ConvexPolygonShape3D).points
	_solid_task = WorkerThreadPool.add_task(func() -> void: _solid_made = _solid_body(here, near), true, "cliff hulls")   # (ahead of the streaming: you can walk into these)


## (On a worker.) A body, not in the world, holding the hulls of the rocks in `near` within reach of `here`.
func _solid_body(here: Vector3, near: PackedInt32Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Solid"
	for index in near:
		var rock: Array = _rocks[index]
		var t: Transform3D = rock[1]
		if Vector2(t.origin.x - here.x, t.origin.z - here.z).length() > solid_reach:
			continue
		# (Its scale put into the hull's points: a shape is not to be scaled unevenly.)
		var scale := t.basis.get_scale()
		var pts := PackedVector3Array()
		for q: Vector3 in _hulls[int(rock[0])]:
			pts.append(q * scale)
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = hull
		cs.transform = Transform3D(t.basis.orthonormalized(), t.origin)
		body.add_child(cs)
	return body


func _take_solid() -> void:
	if _solid != null:
		_solid.queue_free()
	_solid = _solid_made
	_solid_made = null
	add_child(_solid)
	if OS.has_environment("CLIFF_SOLID_SAYS"):
		print("[cliffs] solid round %s: %d bodies" % [_solid_at.round(), _solid.get_child_count()])


func _exit_tree() -> void:
	if _solid_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_solid_task)
		_solid_task = -1
	if _solid_made != null:
		_solid_made.free()
		_solid_made = null


## FIRST TIMES (SCRIPT_prewarm.gd): one shard drawn behind the loading screen, so
## the shader is built before the first wall comes into view.
func warm(stage: Node3D) -> void:
	if _material == null or _meshes.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = (_meshes[0] as Array).back()
	mi.material_override = _material
	mi.scale = Vector3.ONE * 0.01
	stage.add_child(mi)
