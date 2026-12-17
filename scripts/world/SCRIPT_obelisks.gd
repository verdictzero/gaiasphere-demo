class_name Obelisks
extends Node3D

# THE OBELISKS. Old carved stones, left all over the island by whoever was here
# before, and nobody now knows what for. Five of them (assets/obelisk, made by
# tools/build_obelisks.py): THE EYE MONOLITH, a tall slab with an eye carved in
# one face; THE EYE CUBE; THE SMALL SPIRE, a pointed stone on a stepped foot,
# and the same spire BROKEN (its point gone) and BROKEN TO A STUMP.
#
# Every one has MOSS on it, laid from above (SHADER_obelisk): on whatever of it
# faces the sky, however it has come to lean.
#
# THREE THINGS ARE MADE OF THEM:
#
#   THE HENGE   in the middle of the island, on the islet in the mere, round
#               the stone the sword stands in: SEVEN of the eye monoliths in a
#               ring, each with its eye turned INWARD, standing all but true
#               (they were set to stand, and have).
#   THE WAY TO IT  along the land bridge that crosses the mere to the islet: the
#               small spires down both its edges, a pair every dozen metres or
#               so as they were set, and as they are now: one a little along
#               from where it should be, one leaning, one broken short, one
#               gone; worse the nearer the water has got to them.
#   THE RUINS   scattered over the whole island, one here and there, of every
#               kind: sunk in the ground, all leaning, some far over, a few
#               fallen flat.
#
# Where they are is the same every time (worked out from the island, once, at
# the start). They are solid. Nothing grows through one: the ground under each
# is swept (Flora.clear_ground) once the wood is planted.

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
@export var flora_path: NodePath = ^"../Flora"
## THE HENGE: how many stones, the ring's radius (metres), how tall a stone stands.
@export var henge_stones := 7
@export var henge_radius := 15.5
@export var henge_tall := 12.0
## THE WAY TO IT: metres between pairs, and how tall a whole spire stands.
@export var way_spacing := 12.5
@export var way_tall := 6.0
## THE RUINS: the side of the squares the island is divided into (metres) and
## the share of them with a stone in.
@export var ruin_spacing := 95.0
@export_range(0.0, 1.0) var ruin_share := 0.7
## How far off they are drawn, metres (the monoliths further: they are landmarks).
@export var seen_from := 900.0

const FOLDER := "res://assets/obelisk/"
## Each kind: its file, and how tall it is to stand (metres) when it is a ruin.
const KINDS := {
	"monolith": ["obelisk_eye_monolith", 8.5],
	"cube": ["obelisk_eye_cube", 2.6],
	"spire": ["obelisk_small_spire", 6.5],
	"broken": ["obelisk_small_spire_damaged_A", 6.5],
	"stump": ["obelisk_small_spire_damaged_B", 6.5],
}
## (The broken spires are the whole spire's own size with their tops off: all
## three are scaled as the whole one is, by ITS height.)
const SPIRE_AS := "spire"

## Every stone there is: {"kind", "at" (its Transform3D), "reach" (metres round it)}.
var stones: Array = []
var _meshes := {}                # kind -> Mesh
var _looks := {}                 # kind -> ShaderMaterial
var _boxes := {}                 # kind -> AABB, as modelled
var _swept := false
var _explorer: Node3D
static var _spots: Array = []    # [Vector2 where, reach]: for `covers`


func _ready() -> void:
	_explorer = get_node_or_null(explorer_path)
	var world := get_node_or_null(world_path)
	if world == null or not world.has_method(&"get_field"):
		return
	var field: IslandField = world.call(&"get_field")
	if field == null:
		return
	_load()
	_lay(field)
	_build()
	print("[obelisks] %d stones: %d in the henge, %d along the way to it, %d ruins" % [stones.size(), _count("henge"), _count("way"), _count("ruin")])


func _count(of: String) -> int:
	var n := 0
	for s: Dictionary in stones:
		n += 1 if String(s["of"]) == of else 0
	return n


func _load() -> void:
	var moss: Texture = load("res://textures/terrain/ground_albedo.jpg")
	for kind: String in KINDS:
		var file := String(KINDS[kind][0])
		var scene: Node3D = (load(FOLDER + file + ".glb") as PackedScene).instantiate()
		var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_meshes[kind] = mi.mesh
		_boxes[kind] = mi.mesh.get_aabb()
		scene.free()
		var look := ShaderMaterial.new()
		look.shader = load("res://shaders/SHADER_obelisk.gdshader")
		look.set_shader_parameter("albedo_tex", load(FOLDER + file + "_basecolor.jpg"))
		look.set_shader_parameter("normal_tex", load(FOLDER + file + "_normal.jpg"))
		look.set_shader_parameter("orm_tex", load(FOLDER + file + "_orm.jpg"))
		look.set_shader_parameter("ground_albedo", moss)
		_looks[kind] = look


## How big a kind is drawn for it to stand `tall` metres (a broken spire by the whole spire's height).
func _scale_for(kind: String, tall: float) -> float:
	var by: AABB = _boxes[SPIRE_AS if kind in ["broken", "stump"] else kind]
	return tall / by.size.y


## One stone stood at `where` on the ground: turned `yaw`, leaning `lean` radians
## toward `lean_to` (an angle round the compass), sunk `sunk` of its own height.
func _stand(of: String, kind: String, field: IslandField, where: Vector2, tall: float, yaw: float, lean: float, lean_to: float, sunk: float) -> void:
	var ground := field.height_at(where.x, where.y, -1e9)
	if ground < -1e8:
		return
	var size := _scale_for(kind, tall)
	var box: AABB = _boxes[kind]
	var over := Vector3(cos(lean_to), 0.0, sin(lean_to))
	var basis := Basis(over.cross(Vector3.UP).normalized(), -lean) * Basis(Vector3.UP, yaw)
	# Its foot (the middle of its base) on the ground, less what it has sunk; and
	# a leaning stone a little deeper, so that no corner of its foot is in the air.
	var foot := Vector3(0.0, box.position.y, 0.0) * size
	var wide := maxf(box.size.x, box.size.z) * size
	var long := box.size.y * size
	# ONE THAT HAS FALLEN LIES ALONG THE GROUND IT FELL ON: its lean is set by the
	# ground at its foot and at its head, so that on a slope neither end is in
	# the air (some were, by two metres: they were laid level whatever the hill).
	if absf(lean) > deg_to_rad(45.0):
		var head := where + Vector2(over.x, over.z) * long * sin(absf(lean))
		var rise := field.height_at(head.x, head.y, ground) - ground
		lean = clampf(PI * 0.5 - atan2(rise, long * sin(absf(lean))), deg_to_rad(50.0), deg_to_rad(125.0))
		basis = Basis(over.cross(Vector3.UP).normalized(), -lean) * Basis(Vector3.UP, yaw)
	else:
		# ONE THAT STANDS has its foot in the ground at its LOWEST corner: on a
		# slope the ground falls away under one side of it.
		for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			ground = minf(ground, field.height_at(where.x + corner.x * wide * 0.5, where.y + corner.y * wide * 0.5, ground))
	var deep := sunk * box.size.y * size + sin(absf(lean)) * wide * 0.5
	# (ONE THAT HAS FALLEN LIES ON THE GROUND, not in it: turned about its foot
	# its whole length is at its foot's height, so sunk as a standing one is it
	# was buried to its upper side. It is laid with most of its thickness out.)
	deep = -wide * 0.22 if absf(lean) > deg_to_rad(45.0) else deep
	var at := Vector3(where.x, ground - deep, where.y) - basis * foot
	var reach := wide * 0.5 + sin(absf(lean)) * box.size.y * size
	# What is swept bare under it: its own foot's width, and as long as it lies
	# (a strip under a fallen one, not a square round it).
	var lies := sin(absf(lean)) * box.size.y * size
	var swept := Transform3D(Basis(Vector3.UP, -lean_to), Vector3(where.x + over.x * lies * 0.5, ground, where.y + over.z * lies * 0.5))
	stones.append({"of": of, "kind": kind, "at": Transform3D(basis.scaled(Vector3.ONE * size), at), "reach": reach, "where": where,
			"swept": swept, "swept_half": Vector2(wide * 0.5 + lies * 0.5 + 0.25, wide * 0.5 + 0.25)})


static func _lot(seed_value: int, i: int, salt: int) -> float:
	var h := (seed_value * 73856093) ^ (i * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFFFF) / float(0x1000000)


func _lay(field: IslandField) -> void:
	stones.clear()
	var isl: IslandField.Island = field.island_in_cell(field.hub_cell())
	if isl == null:
		return
	var seed_value := int(field.world_seed) ^ 0x0BE115
	var flows: FlowTerrain = field.flows_for(isl)
	var middle := SwordStone.site(field)
	# ---- THE HENGE: seven, eyes inward (a monolith's eye is on its +Z face).
	for i in henge_stones:
		var a := TAU * float(i) / float(henge_stones) + 0.31
		var where := middle + Vector2(cos(a), sin(a)) * henge_radius
		var inward := middle - where
		# (All but true: a degree or two, and one of them a little more.)
		var lean := deg_to_rad(lerpf(0.4, 2.6, _lot(seed_value, i, 1)) + (4.5 if i == 4 else 0.0))
		_stand("henge", "monolith", field, where, henge_tall * lerpf(0.94, 1.05, _lot(seed_value, i, 2)), atan2(inward.x, inward.y),
				lean, _lot(seed_value, i, 3) * TAU, lerpf(0.04, 0.09, _lot(seed_value, i, 4)))
	# ---- THE WAY TO IT: the spires down both edges of the land bridge.
	if flows != null and flows.has_lagoon():
		var ends := flows.causeway_ends()
		var run := ends[1] - ends[0]
		var far := run.length()
		if far > 20.0:
			var along := run / far
			var across := Vector2(-along.y, along.x)
			var pairs := int((far - 14.0) / way_spacing)
			for p in pairs + 1:
				var s := 7.0 + (far - 14.0) * float(p) / float(maxi(pairs, 1))
				for side in 2:
					var i := p * 2 + side
					# (How far gone this one is: by its own lot, and worse toward
					# the middle of the crossing, where the water is all round it.)
					var mid_water := 1.0 - absf(s / far - 0.5) * 2.0
					var decay := clampf(_lot(seed_value, i, 11) * 0.8 + mid_water * 0.3, 0.0, 1.0)
					if _lot(seed_value, i, 12) < 0.07 + 0.06 * mid_water:
						continue                                  # gone altogether
					var kind := "spire" if decay < 0.5 else ("broken" if decay < 0.78 else "stump")
					var where := ends[0] + along * (s + (_lot(seed_value, i, 13) - 0.5) * 3.6 * (0.4 + decay)) \
							+ across * (FlowTerrain.CAUSEWAY_HALF - 1.6 + (_lot(seed_value, i, 14) - 0.5) * 1.8) * (1.0 if side == 0 else -1.0)
					# It leans the way the bank falls, mostly: outward.
					var out_way := (across * (1.0 if side == 0 else -1.0)).angle() + (_lot(seed_value, i, 15) - 0.5) * 1.6
					_stand("way", kind, field, where, way_tall * lerpf(0.92, 1.08, _lot(seed_value, i, 16)),
							(_lot(seed_value, i, 17) - 0.5) * 0.7 + (PI * 0.5 if _lot(seed_value, i, 18) < 0.5 else 0.0),
							deg_to_rad(lerpf(1.0, 6.0, _lot(seed_value, i, 19)) + 13.0 * decay * decay), out_way, lerpf(0.05, 0.16, _lot(seed_value, i, 20)))
	# ---- THE RUINS: one here and there over the whole island.
	var kinds := ["spire", "spire", "broken", "broken", "stump", "cube", "cube", "monolith", "monolith", "spire"]
	var cells := int(ceil(isl.radius / ruin_spacing))
	for cz in range(-cells, cells + 1):
		for cx in range(-cells, cells + 1):
			var i := cx * 7919 + cz * 104729
			if _lot(seed_value, i, 31) > ruin_share:
				continue
			var where := isl.center + Vector2((float(cx) + 0.12 + 0.76 * _lot(seed_value, i, 32)) * ruin_spacing,
					(float(cz) + 0.12 + 0.76 * _lot(seed_value, i, 33)) * ruin_spacing)
			# On the island proper: not down its edge's slope, not in or by the
			# mere or the river, not on a wall, not in the shuttle's path.
			if field.mask_for(isl, where.x, where.y) < field.edge_slope_band + 0.03:
				continue
			var s := field.sample(where.x, where.y)
			if not bool(s.get("on_land", false)) or float(s.get("flow_weight", 0.0)) > 0.1 or float(s.get("slope", 1.0)) > 0.4:
				continue
			if flows != null and (flows.blocks_trail(where.x, where.y, 14.0) or flows.crash_clear(where.x, where.y) < 45.0):
				continue
			var kind: String = kinds[int(_lot(seed_value, i, 34) * float(kinds.size())) % kinds.size()]
			var tall := float(KINDS[kind][1]) * lerpf(0.7, 1.5, _lot(seed_value, i, 35))
			# All leaning; one in eight fallen right over.
			var fallen := _lot(seed_value, i, 36) < 0.125 and kind != "cube"
			var lean := deg_to_rad(lerpf(74.0, 87.0, _lot(seed_value, i, 37)) if fallen else lerpf(5.0, 29.0, pow(_lot(seed_value, i, 37), 1.4)))
			_stand("ruin", kind, field, where, tall, _lot(seed_value, i, 38) * TAU, lean, _lot(seed_value, i, 39) * TAU,
					lerpf(0.02, 0.05, _lot(seed_value, i, 40)) if fallen else lerpf(0.08, 0.3, _lot(seed_value, i, 40)))
	_spots.clear()
	for stone: Dictionary in stones:
		_spots.append([stone["where"], float(stone["reach"])])


func _build() -> void:
	var solid := StaticBody3D.new()
	solid.name = "Solid"
	add_child(solid)
	for stone: Dictionary in stones:
		var kind := String(stone["kind"])
		var mi := MeshInstance3D.new()
		mi.mesh = _meshes[kind]
		mi.material_override = _looks[kind]
		mi.visibility_range_end = seen_from * (2.4 if kind == "monolith" else 1.0)
		mi.visibility_range_end_margin = 30.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mi)
		mi.global_transform = stone["at"]
		# Solid: its own box (a spire's a little narrower than its foot, being a spire).
		var box: AABB = _boxes[kind]
		var size := (stone["at"] as Transform3D).basis.get_scale().x
		var shape := BoxShape3D.new()
		shape.size = box.size * size * Vector3(0.86, 1.0, 0.86)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = Transform3D((stone["at"] as Transform3D).basis.orthonormalized(), (stone["at"] as Transform3D) * box.get_center())
		solid.add_child(cs)


## Is there a stone standing over this place (with `spare` metres to spare)?
static func covers(x: float, z: float, spare := 0.0) -> bool:
	for spot: Array in _spots:
		if (spot[0] as Vector2).distance_to(Vector2(x, z)) < float(spot[1]) + spare:
			return true
	return false


func _process(_delta: float) -> void:
	# Once the wood is planted: nothing left growing through a stone.
	if _swept or _explorer == null or not bool(_explorer.get("arrived")):
		return
	_swept = true
	set_process(false)
	var flora := get_node_or_null(flora_path)
	if flora == null or not flora.has_method(&"clear_ground"):
		return
	for stone: Dictionary in stones:
		flora.call(&"clear_ground", stone["swept"], stone["swept_half"])
