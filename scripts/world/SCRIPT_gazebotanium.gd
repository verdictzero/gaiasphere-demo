class_name Gazebotanium
extends Node3D

# GAZEBOTANIUM: a mineral that grows as clusters of crystal IN THE CAVE (the
# user: "move the gazebotanium crystals to the cave, more crystals the deeper
# you go"), and is mined with the pickaxe. There is none on the lake's floor
# any more.
#
# WHERE: along every passage of the cave (IslandField.cave_system), every few
# metres, by a hash of which passage and how far along it: a cluster, or a few
# together, or none. HARDLY ANY NEAR THE WAYS IN, AND MORE AND MORE THE FURTHER
# DOWN (`share_top` of the places at the top, `share_deep` of them 160 m down),
# and bigger down there too. Each is the crystal model (assets/crystal/
# gazebotanium_crystal.glb: the crystals and the lump of rock they stand out
# of, which is one thing), standing on the passage's floor off to one side of
# the way through, turned and sized by the same hash, GLOWING: in the dark
# down there they are seen from far off, though they light nothing. Which
# places is the same every time. Only those near the player exist.
#
# MINING: the pickaxe, swung at a cluster, chips at it (sparks, grit, and shards
# of crystal flying: SCRIPT_debris.gd's `shards`); the `blows`th blow breaks it
# up, and THE WHOLE OF IT GOES: crystals and the rock under them. It leaves
# CHUNKS lying on the floor (`gives` of them, each a picture off the crystal
# sheet), gathered into the bag as Gazebotanium by coming up to them.
#
# THEY GROW BACK. A cluster mined is gone for `regrow_days` days of the game's
# clock (three), and then stands there again. What has been mined, and when, is
# in the save.

@export var explorer_path: NodePath = ^"../Explorer"
@export var inventory_path: NodePath = ^"../Inventory"
@export var world_path: NodePath = ^"../GaiaSphere"
@export var enviro_path: NodePath = ^"../Enviro"
## The side of the squares the clusters are kept by, metres.
@export var spacing := 9.0
## A place for crystal every this many metres of passage; and the share of those
## places that have any, by the ways in and `deep_at` metres under the first mouth.
@export var every := 3.5
@export_range(0.0, 1.0) var share_top := 0.012
@export_range(0.0, 1.0) var share_deep := 0.32
@export var deep_at := 160.0
## The most clusters at a place (one to this many, the more the deeper).
@export var most := 2
## How much bigger the deepest stand than the highest.
@export var deep_size := 1.6
## How tall a cluster stands, metres (least, most).
@export var stands := Vector2(0.7, 1.5)
## How far from the player clusters exist, and how far a swing reaches.
@export var view_range := 110.0
@export var reach := 3.4
## Blows to break one up, and the chunks it leaves (fewest, most).
@export var blows := 4
@export var gives := Vector2i(2, 4)
## Days before a cluster that was mined stands there again.
@export var regrow_days := 3.0

const MODEL := "res://assets/crystal/gazebotanium_crystal.glb"
const ITEM := "gazebotanium"
const SHEET := "res://assets/crystal/crystal_bits.png"
## The cells of the crystal sheet (eight across, four down, counted along the
## rows; it is laid out biggest piece first) that are good as chunks: whole, big.
const CHUNK_CELLS := [0, 1, 2, 3, 4, 5, 6, 7, 10, 12]

var mined := {}                  # [square x, square z, which cluster in it] -> the day it was mined
var _explorer: Node3D
var _bag: Inventory
var _field: IslandField
var _places := {}                # square -> [[which, where on the floor, how tall, turned how far], ...]: all there are
var _placed := false
var _enviro: Node
var _scene: PackedScene
var _tall := 0.7                 # how tall the model stands, its own units
var _foot := 0.0                 # how far its lowest point is under its origin
var _live := {}                  # square -> the clusters standing in it: [{"key", "node", "at", "radius", "struck"}, ...]
var _todo: Array = []
var _at_square := Vector2i(1 << 30, 0)
var _days := 0.0
var _hour_was := -1.0
var _regrow_check := 0.0
var _rng := RandomNumberGenerator.new()
var _chunks: Array = []          # [the chunk's node, where it comes to rest, seconds since it broke off]
var _chunk_looks: Array = []     # a material to each of the sheet's cells used for chunks


func _ready() -> void:
	_explorer = get_node_or_null(explorer_path)
	_bag = get_node_or_null(inventory_path) as Inventory
	_enviro = get_node_or_null(enviro_path)
	var world := get_node_or_null(world_path)
	if world != null and world.has_method(&"get_field"):
		_field = world.call(&"get_field")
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
			# (NO GLOW OF ITS OWN: the user, "make crystals sparser and not glow". The
			# cave is wholly dark and the crystal is found by the flashlight.)
			if mat != null and String(mat.resource_name).contains("crystal"):
				mat.emission_enabled = false
	_tall = maxf(box.size.y, 0.01)
	_foot = box.position.y
	probe.free()



static func _lot(seed_value: int, i: int, salt: int) -> float:
	var h := (seed_value * 73856093) ^ (i * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFFFF) / float(0x1000000)


## The day and the part of it gone, counted from the start of the game.
func today() -> float:
	return _days + (float(_enviro.get("hour")) / 24.0 if _enviro != null else 0.0)


## Where the clusters of a square stand: [[which, where on the floor, how tall, turned how far], ...].
func _sites(square: Vector2i) -> Array:
	if not _placed:
		_place()
	return _places.get(square, [])


## EVERY CLUSTER THERE IS, found once: along every passage of the cave.
func _place() -> void:
	_placed = true
	_places = {}
	if _field == null:
		return
	var sys := _field.cave_system()
	if sys.is_empty():
		return
	var top := float(_field.cave_path()["mouth"])
	var count := 0
	for n in sys.size():
		var pas: Dictionary = sys[n]
		var at: PackedVector3Array = pas["at"]
		var wide: PackedFloat32Array = pas["wide"]
		var gone := 0.0
		var next := every * 0.5
		var place := 0
		for i in range(1, at.size() - 1):
			gone += at[i].distance_to(at[i - 1])
			if gone < next:
				continue
			next += every
			place += 1
			# (None in the daylight of a way in.)
			if pas.has("under") and (pas["along"] as PackedFloat32Array)[i] < float(pas["under"]) + 12.0:
				continue
			var seed_value := n * 51787 + place * 90263
			var down := clampf((top - at[i].y) / deep_at, 0.0, 1.0)
			if _lot(seed_value, 0, 11) > lerpf(share_top, share_deep, down * down):
				continue
			var f := at[i + 1] - at[i - 1]
			f.y = 0.0
			f = f.normalized()
			var r := Vector3(-f.z, 0.0, f.x)
			for k in 1 + int(_lot(seed_value, 0, 12) * (float(most) + 1.0) * down * down):
				# (Off to a side, out of the way through; a wide room has them across it.)
				var side := -1.0 if _lot(seed_value, k, 13) < 0.5 else 1.0
				var out := wide[i] * lerpf(0.5, 0.82, _lot(seed_value, k, 14))
				if wide[i] > 5.0 and _lot(seed_value, k, 17) < 0.5:
					out = wide[i] * _lot(seed_value, k, 14) * 0.6
				var p := at[i] + r * side * out + f * (_lot(seed_value, k, 18) - 0.5) * 2.0
				# (On the floor that is there: in the cave, and nothing of it under it.)
				if not _field.cave_inside(p.x, p.y + 0.6, p.z) or _field.cave_inside(p.x, p.y - 2.2, p.z):
					continue
				var tall := lerpf(stands.x, stands.y, _lot(seed_value, k, 15)) * lerpf(1.0, deep_size, down)
				var square := Vector2i(int(floor(p.x / spacing)), int(floor(p.z / spacing)))
				if not _places.has(square):
					_places[square] = []
				(_places[square] as Array).append([(_places[square] as Array).size(), p, tall, _lot(seed_value, k, 16) * TAU])
				count += 1
	print("[gazebotanium] %d clusters of crystal in the cave" % count)


## How many clusters stand between two depths under the first mouth, metres (for tests).
func count_between(from_down: float, to_down: float) -> int:
	if not _placed:
		_place()
	var top := float(_field.cave_path()["mouth"]) if _field != null and not _field.cave_path().is_empty() else 0.0
	var n := 0
	for square in _places:
		for site: Array in _places[square]:
			var down := top - (site[1] as Vector3).y
			if down >= from_down and down < to_down:
				n += 1
	return n


func _grow(square: Vector2i) -> void:
	var standing: Array = []
	for site: Array in _sites(square):
		var key := Vector3i(square.x, square.y, int(site[0]))
		if mined.has(key):
			continue
		var tall := float(site[2])
		var size := tall / _tall
		var basis := Basis(Vector3.UP, float(site[3])).scaled(Vector3.ONE * size)
		var bed: Vector3 = site[1]
		var node: Node3D = _scene.instantiate()
		add_child(node)
		# (Its foot a little into the bed, so that it stands in it on a slope.)
		node.global_transform = Transform3D(basis, bed - Vector3.UP * (_foot + _tall * 0.08) * size)
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = view_range
		standing.append({"key": key, "node": node, "at": bed + Vector3.UP * tall * 0.45, "radius": tall * 0.6, "struck": 0})
	_live[square] = standing


func _clear(square: Vector2i) -> void:
	for entry: Dictionary in _live[square]:
		(entry["node"] as Node).queue_free()
	_live.erase(square)


func _process(delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(delta)
	Hitch.add(&"Crystals", hitch_from)


func _frame_job(delta: float) -> void:
	_gather(delta)
	if _explorer == null or _field == null:
		return
	if _enviro != null:
		var hour := float(_enviro.get("hour"))
		if _hour_was >= 0.0 and hour < _hour_was - 12.0:
			_days += 1.0
		_hour_was = hour
	# THEY GROW BACK: looked at now and then; a square with one due is grown again.
	_regrow_check -= delta
	if _regrow_check <= 0.0 and not mined.is_empty():
		_regrow_check = 2.0
		var now := today()
		for key: Vector3i in mined.keys():
			if now - float(mined[key]) >= regrow_days:
				mined.erase(key)
				var square := Vector2i(key.x, key.y)
				if _live.has(square):
					_clear(square)
					_todo.append(square)
	# The squares round the player.
	var here := _explorer.global_position
	var near := Vector2i(int(floor(here.x / spacing)), int(floor(here.z / spacing)))
	if near != _at_square:
		_at_square = near
		var n := int(ceil(view_range / spacing))
		var wanted := {}
		for dz in range(-n, n + 1):
			for dx in range(-n, n + 1):
				if Vector2(dx, dz).length() * spacing > view_range + spacing:
					continue
				var sq := near + Vector2i(dx, dz)
				wanted[sq] = true
				if not _live.has(sq):
					_todo.append(sq)
		for sq in _live.keys():
			if not wanted.has(sq):
				_clear(sq)
		_todo.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - near).length_squared() > (b - near).length_squared())
	# A few squares a frame: asking the ground what it is is not free.
	for i in mini(_todo.size(), 6):
		var sq: Vector2i = _todo.pop_back()
		if not _live.has(sq):
			_grow(sq)


## The cluster a swing from `from` along `dir` would land on, or null.
func _aimed(from: Vector3, dir: Vector3) -> Variant:
	var best: Variant = null
	var nearest := reach + 1.0
	var d := dir.normalized()
	var on := Vector2i(int(floor(from.x / spacing)), int(floor(from.z / spacing)))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for entry: Dictionary in _live.get(on + Vector2i(dx, dz), []):
				var to: Vector3 = (entry["at"] as Vector3) - from
				var along := to.dot(d)
				if along < 0.0 or along > reach + float(entry["radius"]):
					continue
				if (to - d * along).length() <= float(entry["radius"]) and along < nearest:
					nearest = along
					best = entry
	return best


## A swing of the pickaxe. True if it met a cluster.
func strike(from: Vector3, dir: Vector3) -> bool:
	var found: Variant = _aimed(from, dir)
	if found == null:
		return false
	var entry: Dictionary = found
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
	# THE LAST BLOW: it breaks up, and all of it goes, the rock it grew on too.
	var key: Vector3i = entry["key"]
	mined[key] = today()
	Watchers.disturb(Watchers.MINED)
	(entry["node"] as Node).queue_free()
	(_live[Vector2i(key.x, key.y)] as Array).erase(entry)
	if mining != null:
		mining.call(&"_burst", at, Vector3.UP, 16, 14, float(entry["radius"]) * 0.6)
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
	# (On the passage's floor, the cluster's own; and not thrown into the wall.)
	rest.y = from.y - spread * 0.75
	if _field != null and not _field.cave_inside(rest.x, rest.y + 0.5, rest.z):
		rest = Vector3(from.x, rest.y, from.z) + Vector3(cos(a), 0, sin(a)) * 0.4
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


## What has been mined and when, and the day it is, for the save; and those put back.
func saved() -> Dictionary:
	return {"mined": mined.duplicate(), "days": _days}


func restore(data: Variant) -> void:
	mined.clear()
	if data is Dictionary:
		_days = float((data as Dictionary).get("days", 0.0))
		var was: Dictionary = (data as Dictionary).get("mined", {})
		for key in was:
			if key is Vector3i:
				mined[key] = float(was[key])
	for sq in _live.keys():
		_clear(sq)
	_todo.clear()
	_at_square = Vector2i(1 << 30, 0)
