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
@export_range(0.0, 1.0) var share := 0.85
## How far from the player bushes exist, metres.
@export var view_range := 400.0
## Metres at which a bush steps down to its next coarser level; past the last it
## is its impostor. (A phone steps down sooner.)
@export var lod_distances: Array[float] = [9.0, 17.0, 30.0, 50.0, 80.0, 115.0]

const FOLDER := "res://assets/understory/"
const LOD_BAND := 0.12
const REFILL := 3.0
## The far ones (the impostors) are listed again only every so many metres: there
## are thousands of them, and nothing about one changes as the player walks.
const FAR_REFILL := 14.0

var _field: IslandField
var _flora: Node
var _explorer: Node3D
var _kinds: Array = []           # each bush: its MultiMeshes, one to a level (the impostor's last)
var _live := {}                  # square -> [which bush, where it stands (a Transform3D)], or null
var _todo: Array = []
var _cleared: Array = []
var _stale := true
var _filled_at := Vector3(1e9, 0, 0)
var _far_stale := true
var _far_tick := 0               # frames since the far ones were listed (while squares are still coming in)
var _far_filled_at := Vector3(1e9, 0, 0)
var _at_square := Vector2i(1 << 30, 0)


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
	m.set_shader_parameter("near_gone", 1.9)
	m.set_shader_parameter("near_full", 4.6)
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
			if level > 2:
				nodes[level].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_kinds.append(levels)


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


## Every bush dealt to the level its distance calls for (to two, near a hand-over).
func _fill() -> void:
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
	var lists: Array = []
	for levels: Array in _kinds:
		var per: Array = []
		for level in levels.size():
			per.append([])
		lists.append(per)
	for sq in _live:
		if _live[sq] == null:
			continue
		var kind := int(_live[sq][0])
		var at: Transform3D = _live[sq][1]
		var away := (at.origin - here).length()
		var count: int = (_kinds[kind] as Array).size()
		if far and away >= lod_distances[count - 2] * (1.0 - LOD_BAND) - FAR_REFILL - REFILL:
			(lists[kind][count - 1] as Array).append(at)
		if away > near_reach:
			continue
		for level in count - 1:
			var lo := lod_distances[level - 1] * (1.0 - LOD_BAND) - REFILL if level > 0 else -1.0
			var hi := lod_distances[level] * (1.0 + LOD_BAND) + REFILL
			if away >= lo and away <= hi:
				(lists[kind][level] as Array).append(at)
	for kind in _kinds.size():
		var count: int = (_kinds[kind] as Array).size()
		for level in count:
			if level == count - 1 and not far:
				continue
			var mm: MultiMesh = _kinds[kind][level]
			var list: Array = lists[kind][level]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i])
				mm.set_instance_custom_data(i, Color(1, 0, 0, 0))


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
	# In the wood (thicker the deeper in), and on ground a bush would grow in.
	if float(s.get("forest", 0.0)) < 0.2 + 0.25 * BerryBushes._rand(seed_value, 0, 64) or surface == "rock" or surface == "sand" \
			or float(s.get("slope", 0.0)) > 0.45 or float(s.get("flatten", 0.0)) > 0.2 or float(s.get("flow_weight", 0.0)) > 0.15:
		return null
	if f.cave_near(x, z, 4.0):
		return null          # (not in the cave's mouth)
	# THE RINGS (Flora.meadow_edge): none in a meadow's grass, few in the band of
	# ferns round it, and thick with the trees beyond.
	# (BUT THE WOOD ROUND THE ISLAND'S EDGE, `Flora.rim_of`, is thick with them
	# under its trees whatever the meadows' noise says of the place.)
	var edge := Flora.meadow_edge(x, z)
	if Flora.rim_of(s) <= 0.5 and (edge < 2.0 or BerryBushes._rand(seed_value, 0, 68) < 0.8 * Flora.ring_of(edge)):
		return null
	if Vector2(x, z).distance_to(SwordStone.site(f)) < SwordStone.MEADOW * 0.7:
		return null
	var lot := BerryBushes._rand(seed_value, 0, 65)
	var size := lerpf(1.0, 1.8, BerryBushes._rand(seed_value, 0, 66))
	var kind := int(lot * float(CROWNS.size())) % CROWNS.size()
	return [Vector3(x, float(s["height"]) - 0.08, z), float(CROWNS[kind]) * size, lot, size, BerryBushes._rand(seed_value, 0, 67) * TAU]


## Which bush stands in a square, and where; or null. STAGE THREE of the
## planting (SCRIPT_flora.gd): not where a rock lies, nor against a trunk.
func _site(square: Vector2i) -> Variant:
	var got: Variant = site_of(_field, square, spacing, share)
	if got == null:
		return null
	var where: Vector3 = got[0]
	for zone: Array in _cleared:
		var at: Vector3 = (zone[0] as Transform3D) * Vector3(where.x, (zone[2] as Vector3).y, where.z)
		if absf(at.x) <= (zone[1] as Vector2).x and absf(at.z) <= (zone[1] as Vector2).y:
			return null
	if _flora != null and bool(_flora.call(&"bush_barred_here", where.x, where.z, float(got[1]))):
		return null
	var kind := int(float(got[2]) * float(_kinds.size())) % maxi(_kinds.size(), 1)
	return [kind, Transform3D(Basis(Vector3.UP, float(got[4])).scaled(Vector3.ONE * float(got[3])), where)]


## Ground that has been built on (see Flora.clear_ground): no bush stands there
## from now on, and one that did is gone. (A bush is wide: a margin round it.)
func clear_ground(frame: Transform3D, half: Vector2) -> void:
	var inv := frame.affine_inverse()
	var wide := half + Vector2(1.6, 1.6)
	_cleared.append([inv, wide, frame.origin])
	for sq in _live.keys():
		if _live[sq] == null:
			continue
		var o: Vector3 = (_live[sq][1] as Transform3D).origin
		var at: Vector3 = inv * Vector3(o.x, frame.origin.y, o.z)
		if absf(at.x) <= wide.x and absf(at.z) <= wide.y:
			_live[sq] = null
			_stale = true


func _process(_delta: float) -> void:
	if _explorer == null or _field == null or _kinds.is_empty():
		return
	var here := _explorer.global_position
	if _eye().distance_to(_filled_at) > REFILL:
		_stale = true
	if _eye().distance_to(_far_filled_at) > FAR_REFILL:
		_far_stale = true
		_stale = true
	_far_tick += 1
	var square := Vector2i(int(floor(here.x / spacing)), int(floor(here.z / spacing)))
	# (Looked at again every fifth square crossed, not every one: the list is
	# thousands of squares long, and four squares' slack is added to the reach.)
	if absi(square.x - _at_square.x) > 4 or absi(square.y - _at_square.y) > 4:
		_at_square = square
		var reach_squares := int(ceil(view_range / spacing)) + 4
		var wanted := {}
		for dz in range(-reach_squares, reach_squares + 1):
			for dx in range(-reach_squares, reach_squares + 1):
				var sq := square + Vector2i(dx, dz)
				if Vector2((float(sq.x) + 0.5) * spacing - here.x, (float(sq.y) + 0.5) * spacing - here.z).length() > view_range + spacing * 5.0:
					continue
				wanted[sq] = true
				if not _live.has(sq):
					_todo.append(sq)
		for sq in _live.keys():
			if not wanted.has(sq):
				if _live[sq] != null:
					_stale = true
					_far_stale = true
				_live.erase(sq)
		# (Nearest first: what is round the player is there soonest.)
		_todo.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - square).length_squared() > (b - square).length_squared())
	# A few squares a frame: asking the ground what it is is not free.
	for i in mini(_todo.size(), 20):
		var sq: Vector2i = _todo.pop_back()
		if _live.has(sq):
			continue
		var site: Variant = _site(sq)
		_live[sq] = site
		if site != null:
			_stale = true
			_far_stale = true
	if _stale:
		_fill()
