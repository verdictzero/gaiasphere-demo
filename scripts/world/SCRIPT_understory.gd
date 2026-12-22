class_name Understory
extends Node3D

# THE UNDERSTORY: big evergreen bushes on the floor of the wood, for the look of
# it and nothing else. Five of them, of different sizes (assets/understory,
# tools/build_understory_bushes.py), built as the berry bush is built (twig cards
# through the middle, leafy domes round the outside) and drawn in the berry
# bush's own shader, wearing two photographs of leaf rosettes.
#
# NOTHING CAN BE DONE TO THEM: they are not cut, stripped, gathered from or walked
# into (no body). They are there to be looked past.
#
# THE EYE DOES NOT GET LOST IN ONE. A bush the camera is close to thins out
# through a dither and is gone before the camera is in it (the shader's
# `near_gone` / `near_full`), so walking through the wood is never a screen full
# of leaves.
#
# EACH IS DRAWN AT ONE OF SEVEN LEVELS by how far off it is: six meshes (five
# thousand triangles of small domes close to, under a hundred of flat cards far
# off) and then an IMPOSTOR, one upright quad turned to the eye and drawn from
# eight baked pictures of the bush (SHADER_part_impostor). All the bushes of one
# kind at one level are one MultiMesh, and the levels hand over to each other
# through a dither, as the berry bush's do.
#
# ONLY THE ONES NEAR THE PLAYER EXIST. The island is divided into squares of
# `spacing` metres; a hash of the square says whether a bush stands in it, which
# of the five, where, how big and turned which way, and the ground decides
# whether it may (in the wood, on grass or soil, not on a slope, a path, sand,
# rock or built-on ground).

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
## The side of a square, metres: at most one bush in each.
@export var spacing := 5.5
## The share of squares in the wood that hold a bush.
## (The user: "less large bushes, make non berry 3d bushes a bit smaller and
## sparser and fade sooner": it was 0.85, of bushes up to 1.8 times the model.)
@export_range(0.0, 1.0) var share := 0.5
## How far from the player bushes exist, metres.
@export var view_range := 260.0
## Metres at which a bush steps down to its next coarser level; past the last it
## is its impostor. (A phone steps down sooner.)
@export var lod_distances: Array[float] = [7.0, 13.0, 23.0, 38.0, 60.0, 85.0]
## THE SPRITE BUSHES, between the modelled ones: how far off they are drawn,
## metres, and how near the eye they give out (wholly there from the second,
## gone at the first), so that a card turning to face the eye is never close
## enough to be seen doing it.
## (The user: "make 2d bushes have a VASTLY longer render distance, switch
## normal grass to billboards at the same distance": it was 150, and the
## grasses' 110.)
@export var sprite_reach := 600.0
## (The user: "make bilboard vegetation fade 50% closer to player": it was 9
## and 17, and the grasses' 6 and 12.)
@export var sprite_near := Vector2(4.5, 8.5)

const FOLDER := "res://assets/understory/"
const LOD_BAND := 0.12
const REFILL := 3.0
## The far ones (the impostors) are listed again only every so many metres: there
## are thousands of them, and nothing about one changes as the player walks.
const FAR_REFILL := 14.0

var _field: IslandField
var _flora: Node
var _explorer: Node3D
var _kinds: Array = []           # each bush: its MultiMeshes, one to a level (the impostor's last); and last of all the sprites', its one
var _bush_kinds := 0
var _range := 0.0                # how far off blocks are kept: the modelled bushes' reach or the sprites', whichever is further
var _sprite_far := PackedFloat32Array()      # kind -> how far off its sprites are listed (0: not sprites)
# THE BUSHES ARE KEPT BY THE BLOCK, eight squares a side, and NOTHING OF THEM IS
# WORKED OUT ON THE MAIN THREAD (the user: "we need to eliminate stuttering from
# loading stuff"; measured, tests/CHECK_hitches.gd: asking the ground about
# twenty squares a frame and dealing twenty thousand bushes to their levels
# every three metres walked was 3.6 ms of every frame at a truck's speed, and a
# quarter of a second at the worst). A worker asks the ground about a whole
# block and hands back its bushes as rows of floats; another deals the bushes
# to their levels and hands back each level's MultiMesh buffer whole, and all
# the main thread does is take them.
const BLOCK := 8
## One bush in a block's rows: which of the five, x, y, z, its size, its turn.
const ROW := 6
## (A sprite plant's row: its set's kind, x, y, z, its height in metres, and
## which photograph of the set, with SPRITE_MIRROR added to mirror it.)
const SPRITE_MIRROR := 100.0
## THE SETS OF PHOTOGRAPHS (tools/build_bush_sprites.py): the bushes of the
## wood's floor, and the tall seeding grasses of the turf (the user: "add these
## grasses into the mix as well (for grass areas)"). `near`: gone at the first
## and whole from the second, metres from the eye; `tall`: least and most.
const SPRITE_SETS := [
	{"name": "SpriteBushes", "path": "res://textures/flora/bush_sprites.webp", "photos": 8, "aspect": 1.4146,
		"reach": 600.0, "near": Vector2(4.5, 8.5), "tall": Vector2(1.5, 2.5), "tint": Color(0.74, 0.8, 0.7), "cut": 0.42, "bend": 0.16},
	{"name": "SpriteGrasses", "path": "res://textures/flora/grass_sprites.webp", "photos": 4, "aspect": 1.0667,
		"reach": 600.0, "near": Vector2(3.0, 6.0), "tall": Vector2(1.0, 1.7), "tint": Color(0.86, 0.88, 0.8), "cut": 0.3, "bend": 0.3},
	# (FIREWEED, the user: "mix these fire weeds in as well": stands of it in the
	# turf, where the lot of a wide patch of ground says so.)
	{"name": "SpriteFireweed", "path": "res://textures/flora/fireweed_sprites.webp", "photos": 4, "aspect": 0.5862,
		"reach": 600.0, "near": Vector2(3.0, 6.0), "tall": Vector2(1.4, 2.1), "tint": Color(0.84, 0.86, 0.84), "cut": 0.36, "bend": 0.28},
	# (COTTON GRASS, the user: "mix these grasses in as well": one tussock in
	# three of the turf's grasses.)
	{"name": "SpriteCottonGrass", "path": "res://textures/flora/cottongrass_sprites.webp", "photos": 4, "aspect": 1.1579,
		"reach": 600.0, "near": Vector2(3.0, 6.0), "tall": Vector2(0.85, 1.35), "tint": Color(0.86, 0.88, 0.82), "cut": 0.3, "bend": 0.3},
	# (SHEEP SORREL, the user: "add these sheep sorrel weeds as well": a low
	# red-flowered weed, one in five of the turf's grasses.)
	{"name": "SpriteSorrel", "path": "res://textures/flora/sorrel_sprites.webp", "photos": 4, "aspect": 0.7797,
		"reach": 600.0, "near": Vector2(2.5, 5.0), "tall": Vector2(0.6, 1.0), "tint": Color(0.86, 0.88, 0.84), "cut": 0.25, "bend": 0.28},
	# (BUNCHBERRY, the user: "add these bunchberries to the mix as low ground
	# cover, hence the wide aspect": carpets of it on the wood's floor, a card
	# a clump, wide and under knee height. Too low to be worth drawing far off.)
	{"name": "SpriteBunchberry", "path": "res://textures/flora/bunchberry_sprites.webp", "photos": 4, "aspect": 1.8387,
		"reach": 220.0, "near": Vector2(2.0, 4.0), "tall": Vector2(0.3, 0.44), "tint": Color(0.84, 0.88, 0.82), "cut": 0.4, "bend": 0.07},
]
## Blocks being asked about at once.
const SITING := 3
var _blocks := {}                # block -> its bushes (a PackedFloat32Array of ROWs)
var _asked := {}                 # block -> true while a worker has it
var _todo: Array = []            # blocks still to ask about, the nearest LAST
var _mutex := Mutex.new()
var _sited: Array = []           # from the workers: [block, rows]
var _dealt: Array = []           # from the dealer: [far, buffers (kind -> level -> PackedFloat32Array or null), eye]
var _tasks: Array[int] = []
var _dealing := false
var _closing := false
var _cleared: Array = []
var _stale := true
var _filled_at := Vector3(1e9, 0, 0)
var _far_stale := true
var _far_tick := 0               # frames since the far ones were listed (while squares are still coming in)
var _far_filled_at := Vector3(1e9, 0, 0)
var _at_square := Vector2i(1 << 30, 0)      # the block the player was last in


## The bushes' own material: the berry bush's shader with the rosette sheet.
static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/SHADER_berry_bush.gdshader")
	m.set_shader_parameter("albedo_tex", load(FOLDER + "understory_basecolor.png"))
	m.set_shader_parameter("normal_tex", load(FOLDER + "understory_normal.png"))
	m.set_shader_parameter("tint", Color(0.8, 0.86, 0.74))
	m.set_shader_parameter("backlight", Color(0.1, 0.16, 0.04))
	m.set_shader_parameter("wind_bend", 0.16)
	m.set_shader_parameter("wind_flutter", 0.02)
	# (Thinning from five bush-widths' worth of metres off, gone at two.)
	# (ALMOST INSIDE IT before it thins, the user: it was 1.9 and 4.6, and a bush
	# faded from several steps off.)
	# (And then "fade a bit sooner so theyre fully gone when the player is
	# standing in them": gone from a bush's own half-width off.)
	m.set_shader_parameter("near_gone", 1.15)
	m.set_shader_parameter("near_full", 2.3)
	return m


func _ready() -> void:
	var world := get_node_or_null(world_path)
	_explorer = get_node_or_null(explorer_path)
	if world == null or not world.has_method(&"get_field"):
		set_process(false)
		return
	_field = world.call(&"get_field")
	_flora = get_node_or_null(^"../Flora")
	if _flora != null and not _flora.has_method(&"bush_barred_here"):
		_flora = null
	if OS.has_feature("mobile"):
		view_range *= 0.6
		for i in lod_distances.size():
			lod_distances[i] *= 0.65
	for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "bushes.json")):
		var name := String(entry["name"])
		var mat := material()
		mat.set_shader_parameter("height", float(entry["height"]))
		var levels: Array[MultiMesh] = []
		var nodes: Array[MultiMeshInstance3D] = []
		for level in lod_distances.size():
			var path := "%sbush_%s_lod%d.glb" % [FOLDER, name, level]
			if not ResourceLoader.exists(path):
				break
			nodes.append(_multimesh(BerryBushes._model(path), mat))
			levels.append(nodes[-1].multimesh)
		# The last level: the impostor.
		var picture: Dictionary = entry.get("impostor", {})
		if not picture.is_empty() and ResourceLoader.exists("%sbush_%s_impostor.png" % [FOLDER, name]):
			var quad := QuadMesh.new()
			quad.size = Vector2(2.0, 1.0)
			var flat := ShaderMaterial.new()
			flat.shader = load("res://shaders/SHADER_part_impostor.gdshader")
			flat.set_shader_parameter("albedo_tex", load("%sbush_%s_impostor.png" % [FOLDER, name]))
			flat.set_shader_parameter("views", float(picture.get("views", 8)))
			flat.set_shader_parameter("half_wide", float(picture["half_wide"]))
			flat.set_shader_parameter("tall", float(picture["tall"]))
			flat.set_shader_parameter("mid", float(picture["mid"]))
			flat.set_shader_parameter("tint", Color(0.8, 0.86, 0.74))
			nodes.append(_multimesh(quad, flat))
			nodes[-1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			levels.append(nodes[-1].multimesh)
		# Where each level takes over and hands on, for the dither between them.
		for level in nodes.size():
			nodes[level].set_instance_shader_parameter(&"lod_in", lod_distances[level - 1] if level > 0 else 0.0)
			nodes[level].set_instance_shader_parameter(&"lod_out", lod_distances[level] if level < nodes.size() - 1 else 0.0)
			# (Only the two nearest levels: the bushes' shadows were 80,000 triangles a frame.)
			if level > 0:
				nodes[level].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_kinds.append(levels)
	_bush_kinds = _kinds.size()
	_sprites()


## THE SPRITE PLANTS' MULTIMESHES, one to a set of photographs (SPRITE_SETS):
## each a kind of its own after the modelled bushes, with the one level, listed
## with the far ones (every FAR_REFILL metres).
func _sprites() -> void:
	_sprite_far = PackedFloat32Array()
	_range = view_range
	_sprite_far.resize(_bush_kinds)
	for each: Dictionary in SPRITE_SETS:
		var path := String(each["path"])
		if not ResourceLoader.exists(path):
			break
		var reach := float(each["reach"]) * (sprite_reach / 600.0) * (0.5 if OS.has_feature("mobile") else 1.0)
		var near: Vector2 = each["near"]
		if each == SPRITE_SETS[0]:
			near = sprite_near
		var quad := QuadMesh.new()
		quad.size = Vector2(float(each["aspect"]), 1.0)
		quad.center_offset = Vector3(0.0, 0.5, 0.0)
		quad.subdivide_depth = 3          # (so the wind bends a card in a curve; four corners only sheared it)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/SHADER_bush_sprite.gdshader")
		mat.set_shader_parameter("sprites", load(path))
		mat.set_shader_parameter("aspect", float(each["aspect"]))
		mat.set_shader_parameter("tint", each["tint"])
		mat.set_shader_parameter("cut", float(each["cut"]))
		mat.set_shader_parameter("wind_bend", float(each["bend"]))
		mat.set_shader_parameter("near_gone", near.x)
		mat.set_shader_parameter("near_full", near.y)
		mat.set_shader_parameter("far_full", reach * 0.8)
		mat.set_shader_parameter("far_gone", reach)
		var node := _multimesh(quad, mat)
		node.name = String(each["name"])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_kinds.append([node.multimesh])
		_sprite_far.append(reach + FAR_REFILL + REFILL)
		_range = maxf(_range, reach + FAR_REFILL + REFILL)


func _multimesh(mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.extra_cull_margin = 16384.0
	add_child(mmi)
	return mmi


func _eye() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		return cam.global_position
	return _explorer.global_position if _explorer != null else Vector3.ZERO


## Every bush dealt to the level its distance calls for (to two, near a
## hand-over): begun here, done on a worker (`_deal`), taken in `_take_dealt`.
func _fill() -> void:
	if _dealing:
		return
	_stale = false
	var here := _eye()
	_filled_at = here
	# (The impostors' lists only when the far ones are due: see FAR_REFILL.)
	var far := _far_stale and (_todo.is_empty() or _far_tick >= 30 or here.distance_to(_far_filled_at) > FAR_REFILL)
	if far:
		_far_tick = 0
		_far_stale = false
		_far_filled_at = here
	var near_reach := lod_distances[lod_distances.size() - 1] * (1.0 + LOD_BAND) + REFILL
	# Only the blocks that can matter: all of them for the far ones, else those
	# within the meshes' reach.
	var side := spacing * float(BLOCK)
	var rows: Array = []
	for block: Vector2i in _blocks:
		if not far and Vector2((float(block.x) + 0.5) * side - here.x, (float(block.y) + 0.5) * side - here.z).length() > near_reach + side:
			continue
		rows.append(_blocks[block])
	var counts := PackedInt32Array()
	for levels: Array in _kinds:
		counts.append(levels.size())
	_dealing = true
	_tasks.append(WorkerThreadPool.add_task(_deal.bind(rows, here, far, counts, PackedFloat32Array(lod_distances), near_reach, _sprite_far, view_range)))


## ON A WORKER: each level's MultiMesh buffer (a transform's twelve floats and
## the four of its custom data, a bush), for every kind.
func _deal(rows: Array, here: Vector3, far: bool, counts: PackedInt32Array, dists: PackedFloat32Array, near_reach: float, sprite_far: PackedFloat32Array, bush_far: float) -> void:
	var out: Array = []
	for kind in counts.size():
		var per: Array = []
		for level in counts[kind]:
			per.append(PackedFloat32Array() if (far or level < counts[kind] - 1) else null)
		out.append(per)
	var one := PackedFloat32Array()
	one.resize(16)
	for block: PackedFloat32Array in rows:
		for i in range(0, block.size(), ROW):
			var kind := int(block[i])
			if kind >= counts.size():
				continue
			var at := Vector3(block[i + 1], block[i + 2], block[i + 3])
			var away := (at - here).length()
			var count := counts[kind]
			if count == 1:
				# A sprite: the one level, a card of its height, told its photograph.
				if far and away <= sprite_far[kind]:
					var tall := block[i + 4]
					var photo := block[i + 5]
					one[0] = tall
					one[1] = 0.0
					one[2] = 0.0
					one[3] = at.x
					one[4] = 0.0
					one[5] = tall
					one[6] = 0.0
					one[7] = at.y
					one[8] = 0.0
					one[9] = 0.0
					one[10] = tall
					one[11] = at.z
					one[12] = 1.0
					one[13] = fmod(photo, SPRITE_MIRROR)
					one[14] = 1.0 if photo >= SPRITE_MIRROR else 0.0
					out[kind][0].append_array(one)
				continue
			if away > bush_far:
				continue          # (blocks are kept as far as the sprites reach; a modelled bush's impostor is not)
			one[13] = 0.0
			one[14] = 0.0
			var to_far := far and away >= dists[count - 2] * (1.0 - LOD_BAND) - FAR_REFILL - REFILL
			if not to_far and away > near_reach:
				continue
			var size := block[i + 4]
			var c := cos(block[i + 5]) * size
			var s := sin(block[i + 5]) * size
			one[0] = c
			one[1] = 0.0
			one[2] = s
			one[3] = at.x
			one[4] = 0.0
			one[5] = size
			one[6] = 0.0
			one[7] = at.y
			one[8] = -s
			one[9] = 0.0
			one[10] = c
			one[11] = at.z
			one[12] = 1.0
			if to_far:
				out[kind][count - 1].append_array(one)   # (not through a cast: that appends to a copy)
			if away > near_reach:
				continue
			for level in count - 1:
				var lo := dists[level - 1] * (1.0 - LOD_BAND) - REFILL if level > 0 else -1.0
				var hi := dists[level] * (1.0 + LOD_BAND) + REFILL
				if away >= lo and away <= hi:
					out[kind][level].append_array(one)
	_mutex.lock()
	_dealt.append([far, out])
	_mutex.unlock()


## What the dealer handed back, put on the MultiMeshes: a buffer each, whole.
func _take_dealt() -> void:
	_mutex.lock()
	var got := _dealt
	_dealt = []
	_mutex.unlock()
	for deal: Array in got:
		_dealing = false
		var out: Array = deal[1]
		for kind in mini(out.size(), _kinds.size()):
			for level in (out[kind] as Array).size():
				if out[kind][level] == null:
					continue
				var buf: PackedFloat32Array = out[kind][level]
				var mm: MultiMesh = _kinds[kind][level]
				mm.instance_count = buf.size() / 16
				if not buf.is_empty():
					mm.buffer = buf


## ON A WORKER: the bushes of one block, asked of a field of its own.
func _site_block(block: Vector2i, kinds: int, zones: Array, sprite_kind: int) -> void:      # (sprite_kind: how many sets of sprites there are)
	var rows := PackedFloat32Array()
	if not _closing:
		var f: IslandField = _flora.call(&"_take_field") if _flora != null else _field.clone()
		for dz in BLOCK:
			for dx in BLOCK:
				var square := Vector2i(block.x * BLOCK + dx, block.y * BLOCK + dz)
				var got: Variant = site_of(f, square, spacing, share)
				if sprite_kind > 0:
					for sprite: Array in sprites_of(f, square, spacing, got):
						var spot: Vector3 = sprite[0]
						var which := int(sprite[3])
						if which >= sprite_kind:
							continue
						if _in_zones(zones, spot) or (_flora != null and bool(_flora.call(&"bush_barred", f, spot.x, spot.z, 1.2 if which == 0 else 0.5))):
							continue
						rows.append_array([float(kinds + which), spot.x, spot.y, spot.z, float(sprite[1]), float(sprite[2])])
				if got == null:
					continue
				var where: Vector3 = got[0]
				if _in_zones(zones, where) or (_flora != null and bool(_flora.call(&"bush_barred", f, where.x, where.z, float(got[1])))):
					continue
				rows.append_array([float(int(float(got[2]) * float(kinds)) % maxi(kinds, 1)), where.x, where.y, where.z, float(got[3]), float(got[4])])
		if _flora != null:
			_flora.call(&"_give_field", f)
	_mutex.lock()
	_sited.append([block, rows])
	_mutex.unlock()


static func _in_zones(zones: Array, where: Vector3) -> bool:
	for zone: Array in zones:
		var at: Vector3 = (zone[0] as Transform3D) * Vector3(where.x, (zone[2] as Vector3).y, where.z)
		if absf(at.x) <= (zone[1] as Vector2).x and absf(at.z) <= (zone[1] as Vector2).y:
			return true
	return false


## Every bush there is now: [which of the five, where it stands] each. (For
## tests and anything that wants to look; not used in drawing them.)
func bushes() -> Array:
	var out: Array = []
	for block: Vector2i in _blocks:
		var rows: PackedFloat32Array = _blocks[block]
		for i in range(0, rows.size(), ROW):
			if int(rows[i]) < _bush_kinds:
				out.append([int(rows[i]), Vector3(rows[i + 1], rows[i + 2], rows[i + 3])])
	return out


## Blocks still to be asked about, or being asked about now.
func pending() -> int:
	return _todo.size() + _asked.size()


func _exit_tree() -> void:
	_closing = true
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()


## How wide each of the five is across its crown as modelled, metres.
const CROWNS := [2.1, 2.8, 3.4, 4.4, 5.5]


## WHERE A SQUARE'S BUSH WOULD STAND, by the square and the ground alone (so
## that anything may ask, on any thread, of its own field: Flora's grass keeps
## off them): [where (on the ground), how wide its crown, which of the five by
## lot (0..1), its size, how it is turned], or null. Whether it then MAY stand
## there (a rock, a trunk: Flora.bush_barred) is for whoever asks.
static func site_of(f: IslandField, square: Vector2i, spacing_m: float, share_of: float) -> Variant:
	var seed_value := square.x * 73471 + square.y * 39119
	if BerryBushes._rand(seed_value, 0, 61) > share_of:
		return null
	var x := (float(square.x) + 0.1 + 0.8 * BerryBushes._rand(seed_value, 0, 62)) * spacing_m
	var z := (float(square.y) + 0.1 + 0.8 * BerryBushes._rand(seed_value, 0, 63)) * spacing_m
	var s := f.sample(x, z)
	if not bool(s.get("on_land", false)):
		return null
	var surface := String(s.get("surface", ""))
	# THE ISLET'S RING OF WOOD (the user: "the ring of forest on the island has
	# no understory, populate it"): Flora stands trees there whatever the field
	# makes of its ground, which it calls levelled, unwooded and a meadow, and
	# each of those kept every bush out.
	var islet := on_islet(f, x, z)
	# In the wood (thicker the deeper in), and on ground a bush would grow in.
	if surface == "rock" or surface == "sand" or float(s.get("slope", 0.0)) > 0.45 or float(s.get("flow_weight", 0.0)) > 0.15:
		return null
	if not islet and (float(s.get("forest", 0.0)) < 0.2 + 0.25 * BerryBushes._rand(seed_value, 0, 64) or float(s.get("flatten", 0.0)) > 0.2):
		return null
	if f.cave_near(x, z, 4.0):
		return null          # (not in the cave's mouth)
	# THE RINGS (Flora.meadow_edge): none in a meadow's grass, few in the band of
	# ferns round it, and thick with the trees beyond.
	# (BUT THE WOOD ROUND THE ISLAND'S EDGE, `Flora.rim_of`, is thick with them
	# under its trees whatever the meadows' noise says of the place.)
	var edge := Flora.meadow_edge(x, z)
	if not islet and Flora.rim_of(s) <= 0.5 and (edge < 2.0 or BerryBushes._rand(seed_value, 0, 68) < 0.8 * Flora.ring_of(edge)):
		return null
	if Vector2(x, z).distance_to(SwordStone.site(f)) < SwordStone.MEADOW * 0.7:
		return null
	# (Mostly the small ones: the lot squared is under a fifth nearly half the time.)
	var lot := BerryBushes._rand(seed_value, 0, 65)
	lot *= lot
	var size := lerpf(0.75, 1.3, BerryBushes._rand(seed_value, 0, 66))
	var kind := int(lot * float(CROWNS.size())) % CROWNS.size()
	return [Vector3(x, float(s["height"]) - 0.08, z), float(CROWNS[kind]) * size, lot, size, BerryBushes._rand(seed_value, 0, 67) * TAU]


## Whether a spot is in the ring of wood on the mere's islet: off the sword
## stone's meadow and short of the islet's shore (as Flora's trees take it).
static func on_islet(f: IslandField, x: float, z: float) -> bool:
	var from_stone := Vector2(x, z).distance_to(SwordStone.site(f))
	return from_stone >= SwordStone.MEADOW and from_stone < float(f.flow_lagoon_islet) * 0.86


## THE SPRITE PLANTS OF A SQUARE: [[where, how tall in metres, which photograph
## (SPRITE_MIRROR added to mirror it), which of SPRITE_SETS], ...].
##
## BUSHES between the modelled ones all through the wood, and thick wherever
## its ground is fallen leaves, not turf (the user: "populate leaf splat field
## areas with these as well"): up to three a square there, one in two or three
## squares elsewhere. GRASSES wherever the ground is turf, in the wood's
## patches of it and in the meadows, about one a square; and FIREWEED among
## them in stands. `bush` is the
## square's own modelled bush (site_of), which they keep clear of.
static func sprites_of(f: IslandField, square: Vector2i, spacing_m: float, bush: Variant) -> Array:
	var out: Array = []
	var seed_value := square.x * 73471 + square.y * 39119
	# (Three candidates of anything; and then THREE MORE THAT ARE ONLY THE
	# FLOWERING WEEDS, the user: "increase flowering weed density
	# substantially": fireweed in its stands, sheep sorrel through the turf.)
	# (And four that are only BUNCHBERRY, under the trees, in carpets.)
	for n in 10:
		var x := (float(square.x) + BerryBushes._rand(seed_value, n, 71)) * spacing_m
		var z := (float(square.y) + BerryBushes._rand(seed_value, n, 72)) * spacing_m
		var leaves := Flora.turf(x, z) < 0.5
		var lot := BerryBushes._rand(seed_value, n, 73)
		# (On turf: a bush now and then, else perhaps a grass.)
		var which := 0
		# (FIREWEED GROWS IN STANDS: a patch of ground some twenty metres
		# across either has it, and then thickly, or has none. Nearly half
		# the patches now: it was little over a quarter.)
		var patch := Vector2i(int(floor(x / 19.0)), int(floor(z / 19.0)))
		var stand := BerryBushes._rand(patch.x * 73471 + patch.y * 39119, 0, 77) > 0.55 \
				and Vector2(fposmod(x, 19.0) - 9.5, fposmod(z, 19.0) - 9.5).length() < 4.5 + 5.0 * BerryBushes._rand(patch.x * 73471 + patch.y * 39119, 0, 78)
		if n >= 6:
			var plot := Vector2i(int(floor(x / 13.0)), int(floor(z / 13.0)))
			var plot_seed := plot.x * 73471 + plot.y * 39119
			if BerryBushes._rand(plot_seed, 0, 81) < 0.5 or lot > 0.9 \
					or Vector2(fposmod(x, 13.0) - 6.5, fposmod(z, 13.0) - 6.5).length() > 3.5 + 3.0 * BerryBushes._rand(plot_seed, 0, 82):
				continue
			which = 5
		elif n >= 3:
			if leaves:
				continue
			if stand and lot < 0.85:
				which = 2
			elif lot < 0.5:
				which = 4
			else:
				continue
		elif not leaves and lot > 0.14:
			which = 1
			if stand and lot < 0.14 + 0.7:
				which = 2
			elif lot > 0.14 + 0.36:
				continue
			elif BerryBushes._rand(seed_value, n, 79) < 0.34:
				which = 3
			elif BerryBushes._rand(seed_value, n, 79) > 0.78:
				which = 4
		elif leaves and lot > 0.8:
			continue
		if bush != null and Vector2(x, z).distance_to(Vector2((bush[0] as Vector3).x, (bush[0] as Vector3).z)) < float(bush[1]) * 0.5 + (0.7 if which == 0 else 0.3):
			continue
		var s := f.sample(x, z)
		if not bool(s.get("on_land", false)):
			continue
		var surface := String(s.get("surface", ""))
		var islet := on_islet(f, x, z)
		if surface == "rock" or surface == "sand" or float(s.get("slope", 0.0)) > 0.5 or (float(s.get("flatten", 0.0)) > 0.2 and not islet) \
				or float(s.get("flow_weight", 0.0)) > 0.15:
			continue
		# (A bush on turf only under the trees. On fallen leaves, anywhere: the
		# open fields of leaf litter were bare ground with nothing to shed it.)
		if which == 5 and not islet and float(s.get("forest", 0.0)) < 0.35:
			continue          # (bunchberry is of the wood's floor)
		if which == 0 and not leaves and not islet:
			if float(s.get("forest", 0.0)) < 0.16:
				continue
			if Flora.rim_of(s) <= 0.5 and Flora.meadow_edge(x, z) < 2.0:
				continue          # (no bush in a meadow's grass)
		if f.cave_near(x, z, 4.0) or Vector2(x, z).distance_to(SwordStone.site(f)) < SwordStone.MEADOW * 0.7:
			continue
		var kind: Dictionary = SPRITE_SETS[which]
		var photos := int(kind["photos"])
		var photo := float(int(BerryBushes._rand(seed_value, n, 74) * float(photos)) % photos)
		if BerryBushes._rand(seed_value, n, 75) > 0.5:
			photo += SPRITE_MIRROR
		var tall: Vector2 = kind["tall"]
		out.append([Vector3(x, float(s["height"]) - 0.06, z), lerpf(tall.x, tall.y, BerryBushes._rand(seed_value, n, 76)), photo, which])
	return out


## Ground that has been built on (see Flora.clear_ground): no bush stands there
## from now on, and one that did is gone. (A bush is wide: a margin round it.)
func clear_ground(frame: Transform3D, half: Vector2) -> void:
	var inv := frame.affine_inverse()
	var wide := half + Vector2(1.6, 1.6)
	var zone := [inv, wide, frame.origin]
	_cleared.append(zone)
	for block: Vector2i in _blocks:
		var rows: PackedFloat32Array = _blocks[block]
		var kept := PackedFloat32Array()
		for i in range(0, rows.size(), ROW):
			if not _in_zones([zone], Vector3(rows[i + 1], rows[i + 2], rows[i + 3])):
				kept.append_array(rows.slice(i, i + ROW))
		if kept.size() != rows.size():
			_blocks[block] = kept
			_stale = true
			_far_stale = true


func _process(_delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(_delta)
	Hitch.add(&"Understory", hitch_from)


func _frame_job(_delta: float) -> void:
	if _explorer == null or _field == null or _kinds.is_empty():
		return
	var here := _explorer.global_position
	if _eye().distance_to(_filled_at) > REFILL:
		_stale = true
	if _eye().distance_to(_far_filled_at) > FAR_REFILL:
		_far_stale = true
		_stale = true
	_far_tick += 1
	var side := spacing * float(BLOCK)
	var block := Vector2i(int(floor(here.x / side)), int(floor(here.z / side)))
	if block != _at_square:
		_at_square = block
		var reach := int(ceil(_range / side)) + 1
		var wanted := {}
		_todo.clear()
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var b := block + Vector2i(dx, dz)
				if Vector2((float(b.x) + 0.5) * side - here.x, (float(b.y) + 0.5) * side - here.z).length() > _range + side * 1.5:
					continue
				wanted[b] = true
				if not _blocks.has(b) and not _asked.has(b):
					_todo.append(b)
		for b: Vector2i in _blocks.keys():
			if not wanted.has(b):
				if not (_blocks[b] as PackedFloat32Array).is_empty():
					_stale = true
					_far_stale = true
				_blocks.erase(b)
		# (Nearest first: what is round the player is there soonest.)
		_todo.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - block).length_squared() > (b - block).length_squared())
	# What the workers have done.
	_mutex.lock()
	var sited := _sited
	_sited = []
	_mutex.unlock()
	for got: Array in sited:
		_asked.erase(got[0])
		var rows: PackedFloat32Array = got[1]
		# (Ground built on while it was being asked about.)
		if not _cleared.is_empty() and not rows.is_empty():
			var kept := PackedFloat32Array()
			for i in range(0, rows.size(), ROW):
				if not _in_zones(_cleared, Vector3(rows[i + 1], rows[i + 2], rows[i + 3])):
					kept.append_array(rows.slice(i, i + ROW))
			rows = kept
		_blocks[got[0]] = rows
		if not rows.is_empty():
			_stale = true
			_far_stale = true
	_take_dealt()
	while _asked.size() < SITING and not _todo.is_empty():
		var b: Vector2i = _todo.pop_back()
		if _blocks.has(b) or _asked.has(b):
			continue
		_asked[b] = true
		_tasks.append(WorkerThreadPool.add_task(_site_block.bind(b, _bush_kinds, _cleared.duplicate(), _kinds.size() - _bush_kinds)))
	if _tasks.size() > 24:
		var still: Array[int] = []
		for task in _tasks:
			if WorkerThreadPool.is_task_completed(task):
				WorkerThreadPool.wait_for_task_completion(task)
			else:
				still.append(task)
		_tasks = still
	if _stale:
		_fill()
