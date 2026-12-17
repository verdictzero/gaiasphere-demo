class_name CrashedShuttle
extends Node3D

# THE SHUTTLE, WHERE IT CAME DOWN: under the mere, on the slope of its outer
# shelf, nose down the slope and its open rear door up it, flooded, its red
# lights still on and air still getting out of it. The game starts inside.
#
# IT IS WHERE THE PLAYER ARRIVES. The explorer asks its landing spot four things
# (`settled`, `pod()`, `hatch_spot()`, `hatch_facing()`, as SCRIPT_landing_spot.gd
# answers them) and this answers the same, with a place to stand in the aisle
# behind the seats, looking out of the door and up the slope to the light. You
# come to in the water: swim out and up.
#
# WHERE: on the shore side of the mere, straight across from the causeway, at
# the foot of the shelf that falls from the shore to the bed, in the divot it
# dug there, with the gouge it ploughed down the beach and the shelf behind it
# (both are terrain: FlowTerrain's crash). The hull lies along the gouge, tail
# up it and nose out on the bed, a little sunk in the sand, rolled a little to
# one side, with heaps of the rock it turned up round the divot's rim and
# either side of the gouge (`debris`: laid down by SCRIPT_flora.gd as boulders,
# so the pickaxe breaks them).
#
# The hull is solid (its own mesh, both faces), so its floor can be stood on and
# its walls stop you; what grew or lay on the bed under it is cleared.

@export var world_path: NodePath = ^"../GaiaSphere"
@export var water_path: NodePath = ^"../RiverWater"
@export var explorer_path: NodePath = ^"../Explorer"
## The model's size against how it was made (its aisle is 1.8 m high as made).
@export var size := 1.25
## Metres its belly is sunk into the sand of its divot.
@export var sunk := 0.12
## Degrees it lies over to one side.
@export var roll := 7.0
## How many places on the hull leak air.
@export var leaks := 9

const MODEL := "res://assets/shuttle/shuttle.glb"
## In the model's own metres: where you come to (the aisle floor behind the
## seats), and the places air gets out (engines, seams along the top, the nose,
## the windscreen's edge, the door).
const STAND := Vector3(0.0, -0.88, -1.6)
const LEAKS := [Vector3(-2.6, 0.9, -4.6), Vector3(2.6, 0.9, -4.6), Vector3(0.0, 2.1, -2.2), Vector3(-1.4, 1.6, 0.4),
	Vector3(1.5, 1.5, 1.6), Vector3(0.0, 0.95, 4.4), Vector3(-1.9, 0.5, 3.4), Vector3(3.9, 0.2, -1.5),
	Vector3(-4.0, 0.2, -1.2), Vector3(0.0, 0.9, -5.0), Vector3(0.9, 1.9, -0.8)]

## True once it is placed. (The landing spot's flag, with its meaning.)
var settled := false
var _facing := Vector3.FORWARD
var _centre := Vector2.ZERO
var _heading := Vector2.RIGHT
var _level := 0.0
var _cleared := false


func _ready() -> void:
	var world := get_node_or_null(world_path)
	if world == null or not world.has_method(&"get_field"):
		return
	var field: IslandField = world.call(&"get_field")
	if field == null:
		return
	if not field._ready:
		field.prepare()
	var isl: Variant = field.island_in_cell(field.hub_cell())
	var flows: Variant = field.flows_for(isl) if isl != null else null
	if flows == null or not flows.has_lagoon():
		push_warning("crashed_shuttle: no mere to lie in")
		return
	_level = float(isl.base_y) + float(flows.lagoon_level())
	var middle: Vector2 = flows.lagoon_center()
	# The ground has the place dug into it already (FlowTerrain's crash: a divot at
	# the foot of the shelf, and the gouge it ploughed coming down the shore).
	var site: PackedVector2Array = flows.crash_site()
	if site[1] == Vector2.ZERO:
		push_warning("crashed_shuttle: the mere has no crash dug in it")
		return
	var at: Vector2 = site[0]
	var fall: Vector2 = -site[1]
	var steep := 0.0
	var ground := field.height_at(at.x, at.y, 0.0)
	# THE HULL IS LONGER THAN THE SLOPE IS EVEN: the shelf steepens above it and
	# flattens into the bed below. It lies on the two ends of itself, tail up the
	# shelf and nose out on the flat, at whatever pitch that comes to.
	var reach := 4.4 * size
	var tail := field.height_at(at.x - fall.x * reach, at.y - fall.y * reach, ground)
	var nose := field.height_at(at.x + fall.x * reach, at.y + fall.y * reach, ground)
	steep = atan2(tail - nose, reach * 2.0)
	ground = maxf((tail + nose) * 0.5, ground - 0.4)
	# ON THE BED, NOT IN IT: stood on the highest ground under any part of its
	# belly (down its length and out to both sides), each point taken along the
	# hull's own pitch back to its middle, so no part of the bed stands up
	# through its floor.
	var across := Vector2(-fall.y, fall.x)
	for along_i in 7:
		var d_along := lerpf(-reach, reach, float(along_i) / 6.0)
		for side_m: float in [-1.6 * size, 0.0, 1.6 * size]:
			var q := at + fall * d_along + across * side_m
			ground = maxf(ground, field.height_at(q.x, q.y, ground) + d_along * tan(steep))
	# Its nose (the model's +z) down the fall of the ground and along it; its
	# belly on the bed, a hand's depth into the sand.
	var along := Vector3(fall.x * cos(steep), -sin(steep), fall.y * cos(steep)).normalized()
	var up := Vector3(fall.x * sin(steep), cos(steep), fall.y * sin(steep)).normalized()
	var basis := Basis(up.cross(along).normalized(), up, along).rotated(along, deg_to_rad(roll))
	# A little sunk into the sand of its divot.
	global_transform = Transform3D(basis.scaled(Vector3.ONE * size), Vector3(at.x, ground, at.y) + up * (1.3 * size - sunk))
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	add_child(model)
	make_solid(self, model)
	# Its lights are still on: red, and not steady.
	for z in [-2.6, 0.4]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.12, 0.1)
		lamp.light_energy = 1.6
		lamp.omni_range = 5.0
		lamp.position = Vector3(0, 0.55, z)
		# They throw shadows: the seats and the door frame cut the red light up.
		lamp.shadow_enabled = true
		lamp.shadow_bias = 0.06
		lamp.shadow_normal_bias = 1.2
		lamp.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		add_child(lamp)
		var flicker := FxFlicker.new()
		flicker.base = 1.6
		flicker.amount = 0.45
		lamp.add_child(flicker)
	_bubbles()
	_dust(field, at, site[1])
	_drop_box(field, at, site[1])
	var stand := global_transform * STAND
	_facing = -global_basis.z.normalized()               # out of the door, up the slope
	_facing.y = 0.0
	_facing = _facing.normalized()
	_centre = at
	_heading = Vector2(_facing.x, _facing.z)
	set_meta(&"stand", stand)
	settled = true
	print("[shuttle] on the bed at (%.0f, %.0f), %.1f m down, the ground falling %.0f degrees; you come to at %s" % [
		at.x, at.y, _level - ground, rad_to_deg(steep), stand])


func _process(_delta: float) -> void:
	if not settled:
		return
	var explorer := get_node_or_null(explorer_path) as Node3D
	# The dust over the skid is only there while there is anyone near enough to
	# see it (hidden particles are not worked out at all).
	if _dust_holder != null and explorer != null:
		var cam := get_viewport().get_camera_3d()
		var eye := cam.global_position if cam != null else explorer.global_position
		var a: Vector2 = _dust_line[0]
		var ab: Vector2 = (_dust_line[1] as Vector2) - a
		var q := Vector2(eye.x, eye.z)
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var show := q.distance_to(a + ab * t) < DUST_SEEN
		if show != _dust_holder.visible:
			_dust_holder.visible = show
	if explorer == null or not bool(explorer.get("arrived")):
		return
	# IN THE CABIN THE WATER DOES NOT LIFT YOU. Left to float, a swimmer goes up
	# to the roof, along it (it slopes up to the door) and out, all in a few
	# seconds and without touching anything. Inside, they hang where they are.
	var inside: Vector3 = global_transform.affine_inverse() * explorer.global_position
	var in_cabin := absf(inside.x) < 1.25 and inside.y > -1.2 and inside.y < 0.9 and inside.z > -4.9 and inside.z < 3.3
	explorer.set(&"buoyancy", 0.0 if in_cabin else 1.0)
	if _cleared:
		return
	_cleared = true
	var flora := get_node_or_null(^"../Flora")
	if flora != null and flora.has_method(&"clear_ground"):
		var flat := Basis(Vector3.UP, atan2(global_basis.z.x, global_basis.z.z))
		flora.call(&"clear_ground", Transform3D(flat, global_position), Vector2(5.4, 6.4) * size)


## SOLID: every mesh of the model, as it is, both faces of it (you are inside as
## well as out). The triangles are put into `ship`'s own frame first, so the
## shapes themselves carry no scale: a scaled shape is not one every physics
## engine will stand for.
static func make_solid(ship: Node3D, model: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Hull"
	ship.add_child(body)
	var size := ship.global_basis.get_scale().x
	# (The body is set against the ship's scale, so it is plain metres inside.)
	body.scale = Vector3.ONE / size
	var into := body.global_transform.affine_inverse()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := mi as MeshInstance3D
		var faces := mesh_node.mesh.get_faces()
		if faces.is_empty():
			continue
		var to_body := into * mesh_node.global_transform
		for i in faces.size():
			faces[i] = to_body * faces[i]
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	return body


# ------------------------------------------------------------------ the landing spot's answers

func pod() -> Node3D:
	return self


func hatch_spot() -> Vector3:
	return get_meta(&"stand") if settled else Vector3.ZERO


func hatch_facing() -> Vector3:
	return _facing


func landing_centre() -> Vector2:
	return _centre


func landing_heading() -> Vector2:
	return _heading


# ------------------------------------------------------------------ what it threw up

## ROCK PILES round the divot and along the gouge: what the hull turned up out of
## the bed and the hill and shouldered aside, in heaps of a few each. They are the
## island's own boulders, laid down with the rest by SCRIPT_flora.gd from this
## list, so they are drawn, solid and broken with the pickaxe like any other
## (SCRIPT_mining.gd). Each is [kind (Flora.BOULDERS), where]: plain metres.
##
## A LOT OF IT (the user: "a LOT more rock debris around the crashed shuttle and
## its crash path, especially at the front of the shuttle"):
##   - IN FRONT OF THE NOSE, the most: what the hull shoved ahead of it as it
##     ploughed to a stop, a bank of it heaped across its way (a crescent round
##     the nose, the biggest stones in it) and more thrown on out past that;
##   - round the rest of the divot, on its rim and thrown out past it;
##   - all down the skid, close together, on its berms, in the trench and flung;
##   - and over all of it, gravel: small stones by the hundred (too small to stop
##     a foot: Flora gives none under GRAVEL a collider), by the thousand.
## None under the hull itself (its length and breadth, and a little more).
static func debris(field: IslandField, at: Vector2, back: Vector2) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 60317
	var side := Vector2(-back.y, back.x)
	var fore := -back                                   # the way the nose points
	var bowl := FlowTerrain.CRASH_BOWL
	# Heaps: [where, how many, how far they spread, how big the biggest].
	var heaps: Array = []
	# IN FRONT OF THE NOSE: the bank it shoved up, a crescent across its way just
	# past the nose, close-packed and of the biggest stones ...
	var nose := HULL_HALF_LENGTH + 1.5
	for bank in 3:
		for i in 30:
			var t := (float(i) + rng.randf_range(-0.4, 0.4)) / 29.0
			var swing := lerpf(-1.4, 1.4, t)                   # radians either side of the nose
			var reach := nose + float(bank) * 3.5 + rng.randf_range(0.5, 3.5) + 3.0 * (1.0 - cos(swing))
			heaps.append([at + fore.rotated(swing) * reach, rng.randi_range(8, 16), rng.randf_range(1.2, 3.0),
					rng.randf_range(1.6, 3.4) * (1.0 - 0.2 * float(bank))])
	# ... and on out past it, a fan of what flew, thinning and smaller with distance.
	for i in 90:
		var swing := rng.randf_range(-1.0, 1.0) * rng.randf_range(0.3, 1.3)
		var reach := nose + 8.0 + bowl * 2.4 * pow(rng.randf(), 0.8)
		var far := clampf((reach - nose) / (bowl * 2.4), 0.0, 1.0)
		heaps.append([at + fore.rotated(swing) * reach, rng.randi_range(3, 5 + int(8.0 * (1.0 - far))),
				rng.randf_range(0.8, 2.6), rng.randf_range(0.6, 0.8 + 1.4 * (1.0 - far))])
	# ROUND THE REST OF THE DIVOT, at no regular spacing, some on the rim and
	# some thrown well out past it, none in the mouth of the skid.
	for i in rng.randi_range(55, 65):
		var dir := back.rotated(rng.randf_range(0.4, TAU - 0.4))
		var out := bowl * (rng.randf_range(0.6, 1.3) if rng.randf() < 0.6 else rng.randf_range(1.3, 2.6))
		heaps.append([at + dir * out, rng.randi_range(5, 12), rng.randf_range(0.8, 3.0), rng.randf_range(0.9, 2.4)])
	# ALONG THE SKID: wherever it threw them, mostly onto the berms, now and then
	# far out to one side, and some left lying in the trench itself; close together.
	var along := rng.randf_range(8.0, 12.0)
	while along < FlowTerrain.CRASH_GOUGE * 0.95:
		var wander := 1.2 * sin(along * 0.16) + 2.0 * sin(along * 0.037)
		var wide := lerpf(FlowTerrain.CRASH_WIDE, FlowTerrain.CRASH_WIDE * 0.6, along / FlowTerrain.CRASH_GOUGE)
		var roll := rng.randf()
		var off: float
		if roll < 0.22:
			off = rng.randf_range(-0.6, 0.6) * wide                        # in the trench
		elif roll < 0.8:
			off = (1.0 if rng.randf() < 0.5 else -1.0) * wide * rng.randf_range(0.95, 1.6)   # on a berm
		else:
			off = (1.0 if rng.randf() < 0.5 else -1.0) * wide * rng.randf_range(1.8, 3.8)    # flung
		# Fewer and smaller the further back up the hill, where it hit softest.
		var spent := 1.0 - along / FlowTerrain.CRASH_GOUGE
		heaps.append([at + back * along + side * (wander + off), rng.randi_range(3, 7 + int(9.0 * spent)),
				rng.randf_range(0.6, 2.8), rng.randf_range(0.6, 1.0 + 1.3 * spent)])
		along += rng.randf_range(0.6, 2.0)
	var out: Array = []
	for heap: Array in heaps:
		var centre: Vector2 = heap[0]
		var count: int = heap[1]
		for n in count:
			# Sizes fall away steeply: a few big ones, many small.
			var width := lerpf(0.3, float(heap[3]), pow(rng.randf(), 1.6)) if n > 0 else float(heap[3]) * rng.randf_range(0.8, 1.1)
			var p := centre + Vector2.from_angle(rng.randf() * TAU) * float(heap[2]) * sqrt(rng.randf()) * (0.0 if n == 0 else 1.0)
			_stone(out, field, rng, at, fore, p, width)
	# GRAVEL over all of it: round the wreck (thickest in front of the nose), and
	# all down the skid, in the trench and on the berms.
	# (A QUARTER OF WHAT THERE WAS: the user, "reduce the number of rocks, small
	# rocks, in the shuttle crash path". They were 5,750 meshes in a few tiles.)
	for i in 900:
		var swing := rng.randf_range(-PI, PI) * (0.45 if rng.randf() < 0.6 else 1.0)
		var reach := bowl * 2.2 * sqrt(rng.randf())
		_stone(out, field, rng, at, fore, at + fore.rotated(swing) * reach, rng.randf_range(0.12, 0.4))
	for i in 550:
		var d := FlowTerrain.CRASH_GOUGE * 0.95 * pow(rng.randf(), 1.3)
		var wide := lerpf(FlowTerrain.CRASH_WIDE, FlowTerrain.CRASH_WIDE * 0.6, d / FlowTerrain.CRASH_GOUGE)
		var wander := 1.2 * sin(d * 0.16) + 2.0 * sin(d * 0.037)
		var off := rng.randf_range(-1.0, 1.0) * wide * rng.randf_range(0.2, 2.0)
		_stone(out, field, rng, at, fore, at + back * d + side * (wander + off), rng.randf_range(0.12, 0.4))
	return out


## How far the hull reaches from its middle along its length, and across, metres
## (its `size` 1.25 taken in): no stone is laid inside that.
const HULL_HALF_LENGTH := 6.0
const HULL_HALF_WIDTH := 2.6


static func _stone(out: Array, field: IslandField, rng: RandomNumberGenerator, at: Vector2, fore: Vector2, p: Vector2, width: float) -> void:
	var rel := p - at
	if absf(rel.dot(fore)) < HULL_HALF_LENGTH + width * 0.5 and absf(rel.dot(Vector2(-fore.y, fore.x))) < HULL_HALF_WIDTH + width * 0.5:
		return
	var ground := field.height_at(p.x, p.y, 0.0)
	var kind := rng.randi_range(0, Flora.BOULDERS.size() - 1)
	var turn := Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6)))
	# Not quite round: squashed or stretched a little, each its own way.
	var shape := Vector3(rng.randf_range(0.8, 1.2), rng.randf_range(0.7, 1.1), rng.randf_range(0.8, 1.2)) * width
	out.append([kind, Transform3D(turn * Basis.from_scale(shape), Vector3(p.x, ground - 0.15 * width, p.y))])


# ------------------------------------------------------------------ air getting out

## A bubble, baked as a ball for a light to work on. Three layers: [0] its colour,
## with how much of it is there (a faint body, more toward the edge where a real
## one turns the light back, and the very thinnest ring of solid wall round the
## rim); [1] a ball's normals, the whole of it, so the sun, the torch and the
## wreck's lamps put their own shine on it where they would; [2] roughness in red
## and metalness in green. No shine is painted on.
static func bubble_layers() -> Array:
	var side := 128
	var colour := Image.create(side, side, true, Image.FORMAT_RGBA8)
	var lie := Image.create(side, side, true, Image.FORMAT_RGBA8)
	var feel := Image.create(side, side, true, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / float(side) * 2.0 - Vector2.ONE
			var r := p.length()
			var inside := 1.0 - smoothstep(0.965, 0.995, r)
			# CUT OUT, NOT SPECKLED: a bubble is its bright wall and the glint on it,
			# and clear through the middle. Each pixel of it is wholly there or
			# wholly not (the material cuts at half), so nothing of it is drawn as
			# a screen of dots: that was the grain.
			# The wall: a firm ring at the rim, a little heavier at its foot.
			var foot := 0.5 + 0.5 * clampf(p.y, -1.0, 1.0)
			var wall := smoothstep(0.80 - 0.06 * foot, 0.86 - 0.06 * foot, r) * inside
			# The glint: a crescent up and to the left, and a dot of light across from it.
			var turn := atan2(-p.y, -p.x)                       # 0 toward the left, a quarter turn up
			var crescent := smoothstep(0.42, 0.5, r) * (1.0 - smoothstep(0.62, 0.7, r)) \
					* (1.0 - smoothstep(0.45, 0.6, absf(turn - 0.8)))
			var dot := 1.0 - smoothstep(0.07, 0.11, p.distance_to(Vector2(0.36, 0.38)))
			colour.set_pixel(x, y, Color(0.97, 1.0, 1.0, clampf(maxf(wall, maxf(crescent, dot)), 0.0, 1.0)))
			var flat := p.limit_length(0.985)
			var n := Vector3(flat.x, -flat.y, sqrt(maxf(1.0 - flat.length_squared(), 0.0))).normalized()
			lie.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
			# Glassy all over, and a little of a mirror.
			feel.set_pixel(x, y, Color(0.12, 0.1, 0.0, 1.0))
	var out: Array = []
	for img: Image in [colour, lie, feel]:
		img.generate_mipmaps()
		out.append(ImageTexture.create_from_image(img))
	return out


## WHAT IT DUG UP IS STILL IN THE AIR: dust drifting over the skid all the way up
## the hill. (Nothing in the water: the silt over the trench there was taken out.)
const DUST_SEEN := 220.0
var _dust_holder: Node3D
var _dust_line: Array = [Vector2.ZERO, Vector2.ZERO]


func _dust(field: IslandField, at: Vector2, back: Vector2) -> void:
	var holder := Node3D.new()
	holder.name = "Dust"
	_dust_holder = holder
	_dust_line = [at, at + back * FlowTerrain.CRASH_GOUGE]
	holder.top_level = true
	add_child(holder)
	holder.global_transform = Transform3D.IDENTITY
	var turn := Basis(Vector3.UP, atan2(-back.y, back.x))      # x along the skid
	var seg := 16.0
	var along := -4.0
	while along < FlowTerrain.CRASH_GOUGE:
		var mid := at + back * (along + seg * 0.5)
		var ground := field.height_at(mid.x, mid.y, 0.0)
		if ground > _level + 0.3:
			# IN THE AIR: a low haze of dust lying along the skid, lifting off it and
			# thinning, and the finer stuff higher up.
			for layer in [
				{"texture": "puff_soft_03", "amount": 12, "lifetime": 12.0, "play": "pick", "size": 7.0, "grow": 1.7,
					"color": [0.66, 0.56, 0.43, 0.24], "fade": "in_out", "line": seg, "spread": FlowTerrain.CRASH_WIDE,
					"rise": 0.3, "drift": 0.25, "lit": true, "turn": 5.0, "world": true, "lift": 1.2},
				{"texture": "dust_bits_01", "amount": 10, "lifetime": 9.0, "play": "pick", "size": 1.6, "grow": 1.3,
					"color": [0.74, 0.64, 0.5, 0.5], "fade": "in_out", "line": seg, "spread": FlowTerrain.CRASH_WIDE * 1.3,
					"rise": 0.5, "drift": 0.5, "lit": true, "turn": 20.0, "world": true, "lift": 2.5},
			]:
				var haze := Fx._particles(layer, true)
				if haze != null:
					holder.add_child(haze)
					haze.global_transform = Transform3D(turn, Vector3(mid.x, ground + float(layer["lift"]), mid.y))
		along += seg


## THE CARGO BOX IT DROPPED COMING DOWN (SCRIPT_cargo_box.gd): UNDER THE WATER,
## JUST BEHIND THE WRECK (the user: "put the starter crate underwater just
## behind the shuttle"). On the bed of the gouge a few metres back from the
## hull's tail, at the nearest place deep enough that the whole box is under
## (`BOX_UNDER` of water over its foot); if the bed is nowhere that deep so
## near, at the deepest of it. Lying askew, its lamp blinking down there.
const BOX_BEHIND := Vector2(3.0, 16.0)       ## how far back from the hull's tail it is looked for, metres
const BOX_UNDER := 1.4


func _drop_box(field: IslandField, at: Vector2, back: Vector2) -> void:
	var spot := at + back * (HULL_HALF_LENGTH + BOX_BEHIND.x)
	var deepest := INF
	var along := HULL_HALF_LENGTH + BOX_BEHIND.x
	while along <= HULL_HALF_LENGTH + BOX_BEHIND.y:
		# (On the gouge's floor, which wanders: the lowest ground across it there.)
		var here := at + back * along
		var low := INF
		for step in range(-4, 5):
			var q := at + back * along + Vector2(-back.y, back.x) * float(step)
			var h := field.height_at(q.x, q.y, INF)
			if h < low:
				low = h
				here = q
		if low < deepest:
			deepest = low
			spot = here
		if low < _level - BOX_UNDER:
			break
		along += 1.0
	var box := CargoBox.new()
	box.name = "CargoBox"
	box.place = Vector3(spot.x, field.height_at(spot.x, spot.y, _level) - 0.1, spot.y)
	box.yaw = atan2(back.x, back.y) + 0.6
	get_parent().add_child.call_deferred(box)
	print("[shuttle] its cargo box lies %.0f m behind the wreck, %.1f m of water over its foot, at %s" % [
			(spot - at).length(), _level - box.place.y, box.place])


func _bubbles() -> void:
	var layers := bubble_layers()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = layers[0]
	mat.normal_enabled = true
	mat.normal_texture = layers[1]
	mat.roughness = 1.0
	mat.roughness_texture = layers[2]
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.metallic = 1.0
	mat.metallic_texture = layers[2]
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	# NOT BLENDED. Under water the whole view is redrawn from a copy of the screen
	# taken before anything see-through is drawn (SHADER_underwater, and the
	# water's own surface from above), so a blended bubble is painted over and
	# never seen. So it is drawn solid and CUT OUT: its wall and its glint there,
	# its middle not (`bubble_layers`), each pixel one or the other. (It used to
	# be a screen of dots, as many as it was opaque: that read as grain.)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	# (Under half, so a small bubble far off keeps its ring.)
	mat.alpha_scissor_threshold = 0.35
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	quad.material = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = 8841
	for i in mini(leaks, LEAKS.size()):
		var from: Vector3 = global_transform * (LEAKS[i] as Vector3)
		var climb := maxf(_level - from.y - 0.15, 0.5)
		var p := GPUParticles3D.new()
		p.name = "Leak%d" % i
		# A steady string from most, a fat gout now and then from a few.
		var gout := i % 4 == 3
		p.amount = 70 if gout else 44
		var pace := 1.5 if gout else 1.15
		p.lifetime = climb / pace
		p.explosiveness = 0.75 if gout else 0.0
		p.randomness = 0.5
		p.preprocess = p.lifetime * rng.randf()
		p.local_coords = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 0.16 if gout else 0.06
		m.direction = Vector3.UP
		m.spread = 6.0
		m.initial_velocity_min = pace * 0.9
		m.initial_velocity_max = pace * 1.1
		m.gravity = Vector3.ZERO
		# They wander as they climb, and swell a little as the water above thins.
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 0.35
		m.turbulence_noise_scale = 2.2
		m.turbulence_influence_min = 0.03
		m.turbulence_influence_max = 0.09
		# All sizes, from beads to a fist: a string of small ones with the odd big
		# one among them, a gout the other way about.
		m.scale_min = 0.1 if not gout else 0.18
		m.scale_max = 1.25 if not gout else 2.3
		var swell := Curve.new()
		swell.add_point(Vector2(0.0, 0.55))
		swell.add_point(Vector2(1.0, 1.0))
		var swell_tex := CurveTexture.new()
		swell_tex.curve = swell
		m.scale_curve = swell_tex
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.03, 0.97, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var ramp := GradientTexture1D.new()
		ramp.gradient = g
		m.color_ramp = ramp
		p.process_material = m
		p.draw_pass_1 = quad
		p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, climb + 3.0, 6))
		add_child(p)
		p.global_transform = Transform3D(Basis(), from)
