class_name Gazebonium
extends Node3D

# GAZEBONIUM: a mineral that grows as crystals out of some of the island's bigger
# boulders, and is mined with the pickaxe.
#
# WHERE: about one boulder in `one_in` of those at least `least` metres across
# carries a cluster (assets/crystal/gazebonium_crystal.glb: a lump of matrix rock
# with the crystals standing out of it), set into its upper side and leaning
# outward, sized to the boulder. Which boulders is settled by where each boulder
# is, so it is the same every time. They are found from the boulders Flora has
# placed round the player and only exist near the player.
#
# MINING: the pickaxe, swung at a cluster, chips at it (sparks, grit, and
# shards of the crystal flying: SCRIPT_debris.gd's `shards`); the `blows`th blow
# breaks the crystals off. They FALL TO THE GROUND AS CHUNKS (`gives` of them,
# each a picture off the crystal sheet, glinting where it lies) and are gathered
# into the bag as Gazebonium by walking up to them, as stones and logs are;
# the lump of matrix is left on the boulder. A cluster once
# mined stays mined (and is in the save). The pickaxe on the boulder itself still
# quarries the boulder, as before; a boulder quarried takes its cluster with it.

@export var explorer_path: NodePath = ^"../Explorer"
@export var inventory_path: NodePath = ^"../Inventory"
@export var flora_path: NodePath = ^"../Flora"
## About one boulder in this many (of those big enough) has a cluster.
@export var one_in := 4
## The least a boulder must be across, metres.
@export var least := 1.3
## How far from the player clusters exist, and how far a swing reaches.
@export var view_range := 170.0
@export var reach := 3.4
## Blows to break one off, and the crystals it gives (fewest, most).
@export var blows := 4
@export var gives := Vector2i(2, 4)

const MODEL := "res://assets/crystal/gazebonium_crystal.glb"
const ITEM := "gazebonium"

var mined := {}                  # where the boulder stands (rounded) -> true
var _explorer: Node3D
var _bag: Inventory
var _flora: Flora
var _scene: PackedScene
var _tall := 0.7                 # how tall the model stands, its own units
var _foot := 0.0                 # how far its lowest point is under its origin
var _live := {}                  # key -> {"node", "at" (the cluster's middle), "radius", "struck"}
var _checked_at := Vector3(1e9, 0, 0)
var _wait := 0.0
var _rng := RandomNumberGenerator.new()
var _chunks: Array = []          # [the chunk's node, where it comes to rest, seconds since it broke off]
var _chunk_looks: Array = []     # a material to each of the sheet's cells used for chunks
## The cells of the crystal sheet (eight across, four down, counted along the
## rows) that are good as chunks lying on the ground: whole pieces, big.
const CHUNK_CELLS := [0, 1, 2, 3, 4, 5, 6, 7, 10, 12]
const SHEET := "res://assets/crystal/crystal_bits.png"


func _ready() -> void:
	_explorer = get_node_or_null(explorer_path)
	_bag = get_node_or_null(inventory_path) as Inventory
	_flora = get_node_or_null(flora_path) as Flora
	_scene = load(MODEL) as PackedScene
	_rng.randomize()
	# The model measured, and its crystals given a little light of their own, so
	# they catch the eye in the shade of the wood and at night.
	var probe: Node3D = _scene.instantiate()
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in probe.find_children("*", "MeshInstance3D", true, false):
		var t := mi.transform
		var up := mi.get_parent()
		while up != null and up != probe and up is Node3D:
			t = (up as Node3D).transform * t
			up = up.get_parent()
		var b: AABB = t * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat != null and String(mat.resource_name).contains("crystal") and not mat.emission_enabled:
				mat.emission_enabled = true
				mat.emission_texture = mat.albedo_texture
				mat.emission_energy_multiplier = 0.55
	_tall = maxf(box.size.y, 0.01)
	_foot = box.position.y
	probe.free()


static func _key(origin: Vector3) -> Vector3i:
	return Vector3i((origin * 4.0).round())


static func _lot(key: Vector3i, salt: int) -> float:
	var h := (key.x * 73856093) ^ (key.y * 19349663) ^ (key.z * 83492791) ^ (salt * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFFFF) / float(0x1000000)


## The clusters there should be round the player, from the boulders that stand there.
func _look() -> void:
	if _flora == null or _explorer == null:
		return
	var layer: Dictionary = _flora.call(&"_rock_layer")
	if layer.is_empty():
		return
	var here := _explorer.global_position
	_checked_at = here
	var tile := float(layer["tile"])
	var cache: Dictionary = layer["cache"]
	var kinds: Array = layer["kinds"]
	var spans := PackedFloat32Array()
	for kind: Dictionary in kinds:
		var box := (kind["lods"][0] as Mesh).get_aabb()
		spans.append(maxf(box.size.x, maxf(box.size.y, box.size.z)))
	var wanted := {}
	var n := int(ceil(view_range / tile))
	var at_tile := Vector2i(int(floor(here.x / tile)), int(floor(here.z / tile)))
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var bufs: Variant = cache.get(at_tile + Vector2i(dx, dz))
			if bufs == null:
				continue
			for k in kinds.size():
				var buf: PackedFloat32Array = bufs[k]
				for i in range(0, buf.size(), Flora.STRIDE):
					var origin := Vector3(buf[i + 3], buf[i + 7], buf[i + 11])
					if origin.distance_to(here) > view_range:
						continue
					var span := spans[k] * Vector3(buf[i + 1], buf[i + 5], buf[i + 9]).length()
					var key := _key(origin)
					if span < least or int(_lot(key, 1) * float(one_in)) != 0:
						continue
					wanted[key] = [origin, span]
	for key in _live.keys():
		if not wanted.has(key):
			(_live[key]["node"] as Node).queue_free()
			_live.erase(key)
	for key: Vector3i in wanted:
		if _live.has(key):
			continue
		var origin: Vector3 = wanted[key][0]
		var span := float(wanted[key][1])
		# Set into the boulder's upper side, leaning out the way it faces.
		var a := _lot(key, 2) * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var size := clampf(span * 0.5, 0.8, 2.6) / _tall
		var lean := Basis(out.cross(Vector3.UP).normalized(), -deg_to_rad(lerpf(12.0, 38.0, _lot(key, 3))))
		var basis := (lean * Basis(Vector3.UP, _lot(key, 4) * TAU)).scaled(Vector3.ONE * size)
		var at := origin + out * span * 0.3 + Vector3.UP * span * 0.27
		var node: Node3D = _scene.instantiate()
		add_child(node)
		node.global_transform = Transform3D(basis, at - basis.y * (_foot + _tall * 0.22))
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = view_range
		var entry := {"node": node, "at": at + basis.y.normalized() * _tall * size * 0.3, "radius": _tall * size * 0.55, "struck": 0}
		_live[key] = entry
		if mined.has(key):
			_bare(entry)


## A cluster with its crystals gone: only the lump of matrix left.
func _bare(entry: Dictionary) -> void:
	for mi: MeshInstance3D in (entry["node"] as Node).find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat != null and String(mat.resource_name).contains("crystal"):
				mi.visible = false


func _process(delta: float) -> void:
	_gather(delta)
	_wait -= delta
	if _wait > 0.0 or _explorer == null:
		return
	_wait = 1.0
	if _explorer.global_position.distance_to(_checked_at) > 14.0 or _live.is_empty():
		_look()


## The cluster a swing from `from` along `dir` would land on (its key), or null.
func _aimed(from: Vector3, dir: Vector3) -> Variant:
	var best: Variant = null
	var nearest := reach + 1.0
	var d := dir.normalized()
	for key in _live:
		if mined.has(key):
			continue
		var entry: Dictionary = _live[key]
		var to: Vector3 = (entry["at"] as Vector3) - from
		var along := to.dot(d)
		if along < 0.0 or along > reach + float(entry["radius"]):
			continue
		if (to - d * along).length() <= float(entry["radius"]) and along < nearest:
			nearest = along
			best = key
	return best


## A swing of the pickaxe. True if it met a cluster.
func strike(from: Vector3, dir: Vector3) -> bool:
	var key: Variant = _aimed(from, dir)
	if key == null:
		return false
	var entry: Dictionary = _live[key]
	var at: Vector3 = entry["at"]
	var out := (from - at).normalized()
	var face := at + out * float(entry["radius"]) * 0.8
	var mining := get_node_or_null(^"../Mining")
	if mining != null:
		mining.call(&"_burst", face, out, 6, 4)
		mining.call(&"_sparks", face, out)
	# Chips of the crystal itself, off where the point went in.
	MechDebris.shards(self, face, 9, 4.5)
	entry["struck"] = int(entry["struck"]) + 1
	if int(entry["struck"]) < blows:
		return true
	# THE LAST BLOW: the crystals come away, into the bag.
	mined[key] = true
	_bare(entry)
	if mining != null:
		mining.call(&"_burst", at, Vector3.UP, 12, 12, float(entry["radius"]) * 0.6)
	MechDebris.shards(self, at, 46, 7.0, 0.22)
	for n in _rng.randi_range(gives.x, gives.y):
		_drop_chunk(at, float(entry["radius"]))
	return true


## A chunk of crystal broken off at `from`: thrown a little way and left lying.
func _drop_chunk(from: Vector3, spread: float) -> void:
	if _chunk_looks.is_empty():
		var sheet: Texture2D = load(SHEET)
		for cell: int in CHUNK_CELLS:
			var look := StandardMaterial3D.new()
			look.albedo_texture = sheet
			look.uv1_scale = Vector3(1.0 / 8.0, 1.0 / 4.0, 1.0)
			look.uv1_offset = Vector3(float(cell % 8) / 8.0, float(cell / 8) / 4.0, 0.0)
			look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			look.alpha_scissor_threshold = 0.5
			look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			look.billboard_keep_scale = true
			look.cull_mode = BaseMaterial3D.CULL_DISABLED
			look.roughness = 0.25
			look.emission_enabled = true
			look.emission_texture = sheet
			look.emission_energy_multiplier = 0.7
			_chunk_looks.append(look)
	var a := _rng.randf() * TAU
	var rest := from + Vector3(cos(a), 0, sin(a)) * (spread + _rng.randf_range(0.5, 1.8))
	var world := get_node_or_null(^"../GaiaSphere")
	rest.y = float(world.call(&"height_at", rest, from.y - 1.5)) if world != null else from.y - 1.0
	var size := _rng.randf_range(0.34, 0.5)
	var chunk := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _chunk_looks[_rng.randi() % _chunk_looks.size()]
	chunk.mesh = quad
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chunk)
	chunk.global_position = from
	rest.y += size * 0.42
	# Up and over, and down to where it lies.
	var over := (from + rest) * 0.5 + Vector3(0, 1.1 + _rng.randf() * 0.7, 0)
	var fall := chunk.create_tween()
	fall.tween_property(chunk, "global_position", over, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fall.tween_property(chunk, "global_position", rest, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_chunks.append([chunk, rest, 0.0])


## Chunks lying about, walked up to: into the bag.
func _gather(delta: float) -> void:
	if _chunks.is_empty() or _explorer == null:
		return
	var here := _explorer.global_position
	for i in range(_chunks.size() - 1, -1, -1):
		var c: Array = _chunks[i]
		c[2] = float(c[2]) + delta
		if float(c[2]) < 0.7 or (c[1] as Vector3).distance_to(here + Vector3(0, 0.3, 0)) > 2.3:
			continue
		if _bag != null and _bag.add(ITEM, 1) > 0:
			continue                  # (no room: it stays where it lies)
		(c[0] as Node).queue_free()
		_chunks.remove_at(i)


## Which clusters have been mined, for the save; and those put back.
func saved() -> Array:
	return mined.keys()


func restore(list: Array) -> void:
	mined.clear()
	for key in list:
		if key is Vector3i:
			mined[key] = true
	for key in _live.keys():
		(_live[key]["node"] as Node).queue_free()
	_live.clear()
	_checked_at = Vector3(1e9, 0, 0)
	_wait = 0.0
