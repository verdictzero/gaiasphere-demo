class_name Conveyor
extends Node3D

# CONVEYOR BELTS: machines with mouths, belts run between the mouths, and things
# riding the belts from one machine to the next.
#
# THE KIT (assets/conveyor/belt_kit.glb: the user, "replace our belt stuff with
# these parts") is nine pieces, found by name:
#
#     conveyorBeltFrameExtrudeThis      a short slice of the belt's frame
#     conveyorBeltSurfaceExtrudeThis    a short slice of the belt itself
#     conveyorBeltSupportFrameSpaceTheseIntermittently
#                                       a leg (an arch, 1.6 m as made), under the belt at intervals
#     conveyorBeltSupportFrameSpaceExtension(StackTheseUpAsNecessary)
#                                       3.2 m more of leg, to go under that
#     magicalObjectProducer             makes things, out of its one mouth
#     magicalObjectConsumer             takes things, in at its one mouth
#     splitter                          one mouth in, two out, turn about
#     storage_device                    in at one end, KEPT; full, on out at the other
#     gazebonium_refiner                in at one end, a while inside, out at the other
#
# A STORAGE IS A CHEST ON THE LINE (the user: "storage should fill up and then
# spill over into its outlet after full, storage will have a chest-like
# inventory screen"). What comes in at its mouth is put away in its slots
# (`storage_slots` of them, stacked as the bag stacks); with no room left, what
# comes in goes straight on out of its other mouth, and if that way is shut it
# waits on the belt. Nothing it has put away goes out again by itself: LOOKED
# AT AND USED, with nothing of the conveyor's in hand, its slots come up over
# the bag's (Inventory.open_loot) and are emptied, or filled, by hand. A can
# taken out is a thing in the bag (`CAN_ITEM`). It is taken up only empty.
#
# WHAT RIDES THE BELTS IS ONE OF TWO THINGS (the user: "have the magic
# generator make gazebonium fragment billboard sprites, they can go into the
# factory, and then turn into wolf cola cans"). A PRODUCER makes GAZEBONIUM
# FRAGMENTS: a piece off the sheet of crystal bits each, a sprite turned to the
# eye (SHADER_fragment_sprite). A REFINER takes a fragment and gives a CAN OF
# WOLF COLA. Which a thing is, is the low bit of its number (`kind_of`).
#
# EITHER CAN BE PICKED OFF THE LINE: looked at from near, with nothing of the
# conveyor's in hand, and used, it is off the belt and in the bag (`thing_at`).
# A storage puts each away as what it is.
#
# A BELT NEED NOT END AT A MACHINE (the user: "a belt loop back terminator as
# in the belt ends in a round shape and goes back under like around a roller
# and let items fall off into a pile the player can proximity collect vacuum
# them up, this'll let the player stop belts without them being connected so
# they can plan stuff and or see how big a pile can get"). AN OPEN END: run a
# belt from a mouth that gives, and with the TURN key it ends where you look,
# round a roller (`add_open_belt`; its `to` is null and the last of its `via`
# is its end). What reaches the end falls off onto A PILE on the ground under
# it (`Belt.pile`: how many fragments, how many cans; drawn heaped, and as big
# as it gets). STAND BY THE PILE and it is drawn up into the bag (`_vacuum`).
# AN OPEN END CAN BE TAKEN UP AGAIN: a light floats over it, and with a belt in
# hand, looked at and used, the belt is in hand again from where it ended, to
# be carried on (`open_end_at`, `_carry_on`).
#
# EVERY MOUTH THAT TAKES IS GREEN AND OPENS TOWARD THE MACHINE'S +X; EVERY ONE
# THAT GIVES IS RED AND OPENS TOWARD ITS -X (the arrows on their sides say so).
# Each machine stands on legs a metre (as made) longer than they need be: its
# floor is the kit's y = 0, and what is below goes into the ground, so on ground that
# is not quite level no leg is left in the air.
#
# A BELT IS ITS SLICE'S OUTLINE, EXTRUDED. The two slices are read for their
# OUTLINE (`_outline`): every edge of the slice that lies across the belt, with
# the normals it was modelled with, so a hard corner stays hard and a chamfer
# stays a chamfer. That outline is then swept along the belt's path, a ring of
# it wherever the path bends (`_sweep`). Nothing of the slice's length is kept:
# a belt of any length and any shape is one mesh. The legs are the leg piece,
# stood every `support_every` metres along the belt, AT ITS OWN SIZE, and under
# it as many of the extension piece as it takes to reach the ground, one on
# another (the user: "using the height extensions in a stacking manner, not
# stretching"); the lowest goes into the ground as far as it is too long
# (`_stand_supports`). Left out where another belt runs underneath.
#
# A PATH goes from a mouth that gives to a mouth that takes, by way of any points
# asked for, straight out of each mouth for `port_lead` metres and its corners
# rounded to `turn_radius` (`_route`).
#
# THE THINGS (the cola can, assets/conveyor/wolf_cola.glb) are only a distance
# along a belt each. A belt carries them at `belt_speed`, never closer than
# `item_gap`; the one at the end waits there until the machine takes it, and
# the rest close up behind it and wait too, back to whatever feeds the belt,
# which then cannot put another on. So a slow consumer backs its belt up, and a
# splitter with one way out blocked sends everything the other way.
#
# BUILT BY HAND, in the game (`explorer_path` and `inventory_path` given). The
# three machines and the BELT are things in the bag, made for nothing.
#   A MACHINE in hand is shown where it would go, its way-in mouth toward you
#   (the turn key turns it), and the use button sets it down.
#   THE BELT in hand: look at a free mouth and use it, and a belt runs from
#   there to where you look. Use the ground to PIN it there (as many pins as
#   wanted: the belt goes by way of them, at its own height over each), use a
#   free mouth of the other sort on another machine to finish it, and the other
#   button to give it up. The belt in the bag is never used up.
#   THE REMOVE BUTTON on a machine puts it back in the bag, and its belts go
#   with it; on a belt, takes the belt away.

const KIT := "res://assets/conveyor/belt_kit.glb"
## THE KIT IS USED SMALLER THAN IT WAS MADE (the user: "scale everything so a
## single-high conveyor belt support plus the belt is half the height of the
## player"). As made, a leg and the frame on it stand 1.9 m; the player is
## 1.8 m (SCRIPT_explorer.gd's capsule); so everything of the kit is `SCALE`
## of its made size, and a leg with its belt comes to 0.9 m. Every measure
## below that is the kit's (BODIES, WIDE, MOUTHS, MOUTH_DEEP) is as made, and is
## multiplied by SCALE where it is used.
const PLAYER_TALL := 1.8
const MADE_TALL := 1.9
const SCALE := PLAYER_TALL * 0.5 / MADE_TALL
const ITEM := "res://assets/conveyor/wolf_cola.glb"
const BELT_SHADER := "res://shaders/SHADER_conveyor_belt.gdshader"

const PRODUCER := &"producer"
const CONSUMER := &"consumer"
const SPLITTER := &"splitter"
const STORAGE := &"storage"
const REFINER := &"refiner"
## What each is in the bag (SCRIPT_inventory.gd), and the belt.
const PART_ITEMS := {"conv_producer": PRODUCER, "conv_consumer": CONSUMER, "conv_splitter": SPLITTER,
		"conv_storage": STORAGE, "conv_refiner": REFINER}
const BELT_ITEM := "conv_belt"
## What rides the belts, as things in the bag: a fragment, a can. And which of
## the two a thing on a belt is: the low bit of its number.
const CAN_ITEM := "conv_can"
const FRAGMENT_ITEM := "gaz_fragment"
const FRAGMENT := 0
const CAN := 1
const FRAGMENT_SHEET := "res://assets/crystal/crystal_bits.png"
const FRAGMENT_SHADER := "res://shaders/SHADER_fragment_sprite.gdshader"


static func kind_of(id: int) -> int:
	return id & 1


static func item_of(id: int) -> String:
	return CAN_ITEM if (id & 1) == CAN else FRAGMENT_ITEM
## Each machine's body, as boxes ([size, middle], measured off the kit), and
## how much ground it wants round its middle.
const BODIES := {
	PRODUCER: [[Vector3(6.0, 4.07, 4.4), Vector3(-1.0, 2.035, 0)]],
	CONSUMER: [[Vector3(6.0, 4.07, 4.4), Vector3(-0.667, 2.035, 0)]],
	SPLITTER: [[Vector3(4.0, 4.07, 4.4), Vector3(4.0, 2.035, 0)], [Vector3(5.0, 4.07, 10.4), Vector3(-0.5, 2.035, 0)],
			[Vector3(3.0, 4.07, 4.2), Vector3(-4.5, 2.035, -3.1)], [Vector3(3.0, 4.07, 4.2), Vector3(-4.5, 2.035, 3.1)]],
	STORAGE: [[Vector3(21.0, 4.07, 4.4), Vector3(0, 2.035, 0)], [Vector3(14.0, 5.67, 6.35), Vector3(0, 2.835, 0)]],
	REFINER: [[Vector3(21.0, 4.07, 4.4), Vector3(0, 2.035, 0)], [Vector3(14.0, 5.67, 8.35), Vector3(0, 2.835, 0)],
			[Vector3(4.0, 7.5, 8.35), Vector3(0, 3.75, 0)]],
}
const WIDE := {PRODUCER: 3.6, CONSUMER: 3.6, SPLITTER: 6.5, STORAGE: 10.5, REFINER: 10.5}
const PIECE_OF := {PRODUCER: "magicalObjectProducer", CONSUMER: "magicalObjectConsumer", SPLITTER: "splitter",
		STORAGE: "storage_device", REFINER: "gazebonium_refiner"}
## The mouths of each, in the machine: [the belt's middle at the mouth's back
## (its height is the belt's), which way out, does it give]. A mouth's back is
## `MOUTH_DEEP` in from its opening.
const MOUTH_DEEP := 1.5
const MOUTHS := {
	PRODUCER: [[Vector2(-2.5, 0), Vector3.LEFT, true]],
	CONSUMER: [[Vector2(0.833, 0), Vector3.RIGHT, false]],
	SPLITTER: [[Vector2(4.5, 0), Vector3.RIGHT, false], [Vector2(-4.5, -3.1), Vector3.LEFT, true], [Vector2(-4.5, 3.1), Vector3.LEFT, true]],
	STORAGE: [[Vector2(9.0, 0), Vector3.RIGHT, false], [Vector2(-9.0, 0), Vector3.LEFT, true]],
	REFINER: [[Vector2(9.0, 0), Vector3.RIGHT, false], [Vector2(-9.0, 0), Vector3.LEFT, true]],
}


@export var world_path: NodePath
@export var explorer_path: NodePath
@export var inventory_path: NodePath
## How far off a machine can be set down, a mouth used, or a belt pinned.
@export var reach := 16.0
## The longest belt there can be, metres.
@export var belt_most := 200.0
## Metres a second every belt runs at.
@export var belt_speed := 1.25
## The least distance between two things on a belt, centre to centre.
@export var item_gap := 0.25
## How tall a thing stands on the belt, metres (the can is scaled to it).
@export var item_height := 0.27
## A leg under the belt every this many metres.
@export var support_every := 2.0
## No leg this close to either end of a belt (the ends are inside machines).
@export var support_clear := 1.2
## How far a belt runs straight out of a mouth before it may turn.
@export var port_lead := 1.2
## The radius a belt's corners are rounded to.
@export var turn_radius := 1.2
## What a producer makes a second, and the most a consumer takes (0: all of it).
@export var producer_rate := 1.5
@export var consumer_rate := 0.0
## How many slots a storage has (nine to a row of its screen), how far off it
## is opened from, and how long a refiner has each thing, seconds.
@export var storage_slots := 9
@export var storage_reach := 6.0
## From how far a thing is picked off a belt, how near the look must pass it,
## and how big a fragment is, metres.
@export var pick_reach := 3.5
@export var pick_near := 0.3
@export var fragment_size := 0.32
@export var refine_seconds := 2.0
## An open end's pile: how near it you stand for it to be drawn up into the bag
## (metres, past the pile's own edge), how many a second, how many of it are
## drawn at the most (it can hold any number), and how wide a pile of one is.
@export var vacuum_reach := 1.6
@export var vacuum_rate := 40.0
@export var pile_drawn := 1500
@export var pile_grain := 0.15
## Stops everything where it is.
@export var paused := false


class Port:
	var part: Part
	var at: Vector3          # in the part: the middle of the belt's top, at the mouth's back
	var out: Vector3         # in the part: straight out of the mouth
	var gives := false
	var belt: Belt

	func place() -> Vector3:
		return part.node.transform * at

	func heading() -> Vector3:
		return (part.node.transform.basis * out).normalized()


class Part:
	var kind: StringName
	var node: Node3D
	var ins: Array[Port] = []
	var outs: Array[Port] = []
	var rate := 0.0          # a producer: made a second. a consumer: the most taken (0: no limit)
	var wait := 0.0
	var count := 0           # made, taken, or passed on
	var turn := 0            # a splitter: which way out is next
	var jammed := false      # makes nothing, takes nothing
	var held := PackedInt32Array()   # a refiner: what is inside, the first in first
	var slots: Array = []            # a storage: its slots, as the bag's are (null or [id, count])
	var spilled := 0                 # a storage: how many it has passed on, full


class Belt:
	var from: Port
	var to: Port
	var via := PackedVector3Array()
	var pts: PackedVector3Array      # the path, a point every `step`
	var tans: PackedVector3Array
	var step := 0.25
	var length := 0.0
	var at := PackedFloat32Array()   # each thing's distance along, THE FRONT ONE FIRST
	var ids := PackedInt32Array()
	var node: MeshInstance3D
	var pile := Vector2i.ZERO        # an open end's: fragments, cans
	var drawn_up := 0.0              # (the part of one, between frames)


# An outline: its edges, two points each, across (x) and up from the belt's top (y).
class Outline:
	var pos := PackedVector2Array()
	var nrm := PackedVector2Array()
	var flip := PackedByteArray()
	var low := 0.0
	var material: Material


var parts: Array[Part] = []
var belts: Array[Belt] = []
var made := 0
var picked := 0                  # taken off the belts by hand

var _world: Node
var _frame: Outline
var _surface: Outline
var _belt_top := 1.75            # the belt's top above the kit's floor
var _piece := {}                 # name -> the kit's MeshInstance3D, kept out of the tree
var _support_mesh: Mesh
var _support_xf := Transform3D()
var _support_tall := 1.6
var _supports: MultiMeshInstance3D
var _ext_xf := Transform3D()
var _ext_tall := 3.2
var _extensions: MultiMeshInstance3D
var _supports_stale := false
var _items: MultiMeshInstance3D
var _fragments: MultiMeshInstance3D
var _item_xf := Transform3D()
var _belt_mat: ShaderMaterial
var _travel := 0.0
var _ready_done := false
var _explorer: Node3D
var _bag: Inventory
var _turns := 0
var _ghost: Node3D
var _ghost_of := ""
var _ghost_ok: StandardMaterial3D
var _ghost_no: StandardMaterial3D
var _plan := {}
var _from: Port                  # the mouth the belt in hand runs from
var _pins := PackedVector3Array()
var _preview: MeshInstance3D
var _preview_key := ""
var _preview_ok := false
var _hint: Label


func _ready() -> void:
	_setup()
	_explorer = get_node_or_null(explorer_path) as Node3D
	_bag = get_node_or_null(inventory_path) as Inventory
	if _bag == null:
		return
	add_to_group(&"usable")
	_ghost_ok = Building._ghost_material(Color(0.5, 0.85, 1.0, 0.42))
	_ghost_no = Building._ghost_material(Color(1.0, 0.25, 0.2, 0.42))
	_preview = MeshInstance3D.new()
	_preview.name = "BeltPreview"
	_preview.visible = false
	add_child(_preview)
	var layer := CanvasLayer.new()
	add_child(layer)
	_hint = Label.new()
	_hint.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_hint.add_theme_font_size_override(&"font_size", 20)
	_hint.add_theme_color_override(&"font_color", Color(0.93, 0.95, 0.97, 0.85))
	_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_hint.add_theme_constant_override(&"outline_size", 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top = -214.0
	_hint.offset_bottom = -188.0
	_hint.offset_left = -500.0
	_hint.offset_right = 500.0
	_hint.visible = false
	layer.add_child(_hint)


func _setup() -> void:
	if _ready_done:
		return
	_ready_done = true
	_world = get_node_or_null(world_path)
	var kit: Node = (load(KIT) as PackedScene).instantiate()
	for mi: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		_piece[String(mi.name)] = mi
		mi.transform = Transform3D(Basis().scaled(Vector3.ONE * SCALE), Vector3.ZERO) * mi.transform
	var frame := _find("conveyorBeltFrame")
	var surface := _find("conveyorBeltSurface")
	var support := _find("conveyorBeltSupportFrameSpaceTheseIntermittently")
	var extension := _find("conveyorBeltSupportFrameSpaceExtension")
	# The belt's top is where the surface slice lies; everything is measured from it.
	_belt_top = (surface.transform * surface.mesh.get_aabb()).get_center().y
	_surface = _outline(surface, _belt_top)
	_frame = _outline(frame, _belt_top)
	_belt_mat = ShaderMaterial.new()
	_belt_mat.shader = load(BELT_SHADER)
	var was := _surface.material as BaseMaterial3D
	if was != null:
		_belt_mat.set_shader_parameter(&"belt", was.albedo_color)
	_surface.material = _belt_mat
	_support_mesh = support.mesh
	_support_xf = support.transform
	var box := _support_xf * _support_mesh.get_aabb()
	_support_tall = box.end.y
	_support_xf.origin.y -= box.position.y
	_supports = MultiMeshInstance3D.new()
	_supports.name = "Supports"
	_supports.multimesh = MultiMesh.new()
	_supports.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_supports.multimesh.mesh = _support_mesh
	add_child(_supports)
	# (The extension: its top where the leg's foot is.)
	_ext_xf = extension.transform
	var ext_box := _ext_xf * extension.mesh.get_aabb()
	_ext_tall = ext_box.size.y
	_ext_xf.origin.y -= ext_box.end.y
	_extensions = MultiMeshInstance3D.new()
	_extensions.name = "SupportExtensions"
	_extensions.multimesh = MultiMesh.new()
	_extensions.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_extensions.multimesh.mesh = extension.mesh
	add_child(_extensions)
	# The thing carried: its mesh, stood on its base and scaled to `item_height`.
	var can: Node3D = (load(ITEM) as PackedScene).instantiate()
	var can_mesh: MeshInstance3D = can.find_children("*", "MeshInstance3D", true, false)[0]
	var xf := can_mesh.transform
	var up: Node = can_mesh.get_parent()
	while up != null and up is Node3D:
		xf = (up as Node3D).transform * xf
		up = up.get_parent()
	var can_box := xf * can_mesh.mesh.get_aabb()
	var k := item_height / maxf(can_box.size.y, 0.001)
	_item_xf = Transform3D(Basis().scaled(Vector3.ONE * k), Vector3(0, -can_box.position.y * k, 0)) * xf
	_items = MultiMeshInstance3D.new()
	_items.name = "Items"
	_items.multimesh = MultiMesh.new()
	_items.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_items.multimesh.mesh = can_mesh.mesh
	add_child(_items)
	can.free()
	# The fragments: a square each, turned to the eye by its shader.
	var square := QuadMesh.new()
	square.size = Vector2.ONE
	var shine := ShaderMaterial.new()
	shine.shader = load(FRAGMENT_SHADER)
	shine.set_shader_parameter(&"sheet", load(FRAGMENT_SHEET))
	square.material = shine
	_fragments = MultiMeshInstance3D.new()
	_fragments.name = "Fragments"
	_fragments.multimesh = MultiMesh.new()
	_fragments.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_fragments.multimesh.use_custom_data = true
	_fragments.multimesh.mesh = square
	_fragments.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fragments)
	# (The kit's pieces are kept, out of the tree, to be copied for each machine.)
	for mi: MeshInstance3D in _piece.values():
		mi.get_parent().remove_child(mi)
	kit.free()


func _exit_tree() -> void:
	clear()
	for mi: MeshInstance3D in _piece.values():
		if is_instance_valid(mi) and not mi.is_inside_tree():
			mi.free()
	_piece.clear()


func _find(starts: String) -> MeshInstance3D:
	for key: String in _piece:
		if key.begins_with(starts):
			return _piece[key]
	push_error("conveyor: the kit has no piece named %s..." % starts)
	return null


# ---- machines ----

## A machine set down: `kind` is PRODUCER, CONSUMER, SPLITTER, STORAGE or REFINER; `xf` is where
## its floor's middle goes (in this node). EVERY MOUTH OF THE KIT'S MACHINES
## OPENS ALONG ITS OWN X: one that takes toward +X, one that gives toward -X
## (`MOUTHS`).
func add_part(kind: StringName, xf: Transform3D) -> Part:
	_setup()
	var p := Part.new()
	p.kind = kind
	var solid := StaticBody3D.new()
	for box: Array in BODIES[kind]:
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = (box[0] as Vector3) * SCALE
		shape.shape = bs
		shape.position = (box[1] as Vector3) * SCALE
		solid.add_child(shape)
	solid.set_meta(&"conveyor_part", true)
	p.node = solid
	p.node.name = "%s%d" % [String(kind).capitalize(), parts.size()]
	p.node.transform = xf
	add_child(p.node)
	p.node.add_child(part_model(kind))
	if kind == STORAGE:
		p.slots.resize(storage_slots)
	if kind == PRODUCER:
		p.rate = producer_rate
	elif kind == CONSUMER:
		p.rate = consumer_rate
	for mouth: Array in MOUTHS[kind]:
		_port(p, Vector3((mouth[0] as Vector2).x * SCALE, _belt_top, (mouth[0] as Vector2).y * SCALE), mouth[1], mouth[2])
	parts.append(p)
	return p


## A machine's body alone, as the kit has it, standing on its floor.
func part_model(kind: StringName) -> MeshInstance3D:
	_setup()
	var piece := _find(PIECE_OF[kind] as String)
	var body := piece.duplicate() as MeshInstance3D
	# (Where the piece stood in the kit, and which way it was turned there, is
	# the kit's layout and not the machine's: only its height off the floor is.)
	body.transform = Transform3D(Basis().scaled(Vector3.ONE * SCALE), Vector3(0, piece.position.y, 0))
	return body


## One of the things carried, by itself, standing on its base.
func can_model() -> MeshInstance3D:
	_setup()
	var mi := MeshInstance3D.new()
	mi.mesh = _items.multimesh.mesh
	mi.transform = _item_xf
	return mi


## A straight length of belt by itself (the bag's picture of it).
func belt_model(length := 3.0) -> MeshInstance3D:
	_setup()
	var b := Belt.new()
	_route(b, PackedVector3Array([Vector3(-length * 0.5, _belt_top, 0), Vector3(length * 0.5, _belt_top, 0)]))
	var mi := MeshInstance3D.new()
	mi.mesh = _belt_mesh(b)
	return mi


func _port(p: Part, at: Vector3, out: Vector3, gives: bool) -> void:
	var port := Port.new()
	port.part = p
	port.at = at
	port.out = out
	port.gives = gives
	if gives:
		p.outs.append(port)
	else:
		p.ins.append(port)


# ---- belts ----

## A belt from a mouth that gives to a mouth that takes, by way of `via` (points
## in this node, AT THE HEIGHT OF THE BELT'S TOP). Null if either is in use.
func add_belt(from: Port, to: Port, via := PackedVector3Array()) -> Belt:
	if from == null or to == null or not from.gives or to.gives or from.belt != null or to.belt != null:
		push_warning("conveyor: a belt goes from a free mouth that gives to a free mouth that takes")
		return null
	return _lay(from, to, via)


## A belt from a mouth that gives to AN OPEN END: by way of `via`, the last of
## which is where it ends (round a roller; what gets there falls onto its pile).
func add_open_belt(from: Port, via: PackedVector3Array) -> Belt:
	if from == null or not from.gives or from.belt != null or via.is_empty():
		push_warning("conveyor: an open belt goes from a free mouth that gives, to a point")
		return null
	return _lay(from, null, via)


func _lay(from: Port, to: Port, via: PackedVector3Array) -> Belt:
	var b := Belt.new()
	b.from = from
	b.to = to
	b.via = via
	if to != null:
		_route(b, _corners(from, to, via, Vector3.ZERO))
	else:
		_route(b, _corners(from, null, via.slice(0, via.size() - 1), via[via.size() - 1]))
	b.node = MeshInstance3D.new()
	b.node.name = "Belt%d" % belts.size()
	b.node.mesh = _belt_mesh(b)
	add_child(b.node)
	if to == null:
		_round_off(b)
	from.belt = b
	if to != null:
		to.belt = b
	belts.append(b)
	_supports_stale = true
	return b


## The roller's radius at an open end, and the belt's width.
func roller() -> Vector2:
	var wide := 0.0
	# (As wide as the frame, and thick enough to be seen for what it is.)
	for q in _frame.pos:
		wide = maxf(wide, absf(q.x) * 2.0)
	return Vector2(clampf(absf(_frame.low) * 0.5, 0.16, 0.22), maxf(wide, 0.2))


# An open end: the roller the belt goes back under round, and the light over it
# that says it can be taken up again.
func _round_off(b: Belt) -> void:
	var size := roller()
	var end := along(b, b.length)
	var drum := MeshInstance3D.new()
	drum.name = "Roller"
	var shape := CylinderMesh.new()
	shape.top_radius = size.x
	shape.bottom_radius = size.x
	shape.height = size.y
	shape.radial_segments = 20
	shape.rings = 1
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.2, 0.13, 0.36)
	rubber.roughness = 0.85
	shape.material = rubber
	drum.mesh = shape
	# (Its axis across the belt, its top level with the belt's.)
	drum.transform = Transform3D(Basis(end.basis.y, end.basis.x, end.basis.z), end.origin - end.basis.y * size.x)
	b.node.add_child(drum)
	var light := MeshInstance3D.new()
	light.name = "Handle"
	var gem := SphereMesh.new()
	gem.radius = 0.07
	gem.height = 0.14
	gem.radial_segments = 12
	gem.rings = 6
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(0.45, 0.95, 1.0)
	gem.material = lit
	light.mesh = gem
	light.position = end.origin + Vector3.UP * 0.42
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.node.add_child(light)


## Where an open end's pile lies (in this node): on the ground, just past the roller.
func pile_at(b: Belt) -> Vector3:
	var end := along(b, b.length)
	var on := -end.basis.z
	on.y = 0.0
	on = on.normalized() if on.length() > 0.01 else Vector3.FORWARD
	var at := end.origin + on * (roller().x + 0.3)
	at.y = _ground(at)
	return at


## How wide (its radius) a pile of `n` is.
func pile_radius(n: int) -> float:
	return pile_grain * pow(float(maxi(n, 1)), 1.0 / 3.0)


# A belt's corners: out of `from`'s mouth, by way of `via`, into `to`'s (or, with
# no `to`, as far as `loose`). (Straight out of a mouth for `port_lead`, or for
# less where the next corner is nearer than that.)
func _corners(from: Port, to: Port, via: PackedVector3Array, loose: Vector3) -> PackedVector3Array:
	var a := from.place()
	var b := to.place() if to != null else loose
	var next := via[0] if not via.is_empty() else b
	var prev := via[via.size() - 1] if not via.is_empty() else a
	var ctrl := PackedVector3Array()
	ctrl.append(a)
	ctrl.append(a + from.heading() * minf(port_lead, a.distance_to(next) * 0.45))
	ctrl.append_array(via)
	if to != null:
		ctrl.append(b + to.heading() * minf(port_lead, b.distance_to(prev) * 0.45))
	ctrl.append(b)
	return ctrl


## A belt taken away, and whatever was on it.
func remove_belt(b: Belt) -> void:
	if not belts.has(b):
		return
	belts.erase(b)
	b.node.queue_free()
	# (An open end's pile is not lost with it: it lies there, to be picked up.)
	var drops := get_node_or_null(^"../Drops")
	if b.to == null and drops != null and b.pile != Vector2i.ZERO:
		var lies := to_global(pile_at(b))
		drops.call(&"put", FRAGMENT_ITEM, b.pile.x, lies)
		drops.call(&"put", CAN_ITEM, b.pile.y, lies + Vector3(0.5, 0, 0))
	b.from.belt = null
	if b.to != null:
		b.to.belt = null
	b.from = null
	b.to = null
	_supports_stale = true


## A machine taken away, and the belts at its mouths.
func remove_part(p: Part) -> void:
	if not parts.has(p):
		return
	for port: Port in p.ins + p.outs:
		if port.belt != null:
			remove_belt(port.belt)
		port.part = null
	p.ins.clear()
	p.outs.clear()
	p.node.queue_free()
	parts.erase(p)


## Everything taken away.
func clear() -> void:
	for b in belts:
		b.node.queue_free()
		b.from = null
		b.to = null
	for p in parts:
		p.node.queue_free()
		# (A machine and its mouths hold each other: let go, or neither is freed.)
		for port: Port in p.ins + p.outs:
			port.part = null
			port.belt = null
		p.ins.clear()
		p.outs.clear()
	belts.clear()
	parts.clear()
	made = 0
	_supports_stale = true


# The path: the corners of `ctrl` rounded (each to an arc that leaves the
# corner's two legs at a tangent, `turn_radius` where there is room for it),
# then walked at an even step.
func _route(b: Belt, ctrl: PackedVector3Array) -> void:
	var dense := PackedVector3Array()
	dense.append(ctrl[0])
	var last := ctrl.size() - 1
	for i in range(1, last):
		var p := ctrl[i]
		var din := p - ctrl[i - 1]
		var dout := ctrl[i + 1] - p
		var lin := din.length()
		var lout := dout.length()
		if lin < 0.001 or lout < 0.001:
			continue
		din /= lin
		dout /= lout
		var ang := din.angle_to(dout)
		if ang < 0.01:
			continue
		# (A leg shared with another corner is shared half and half.)
		var room_in := lin * (1.0 if i == 1 else 0.5)
		var room_out := lout * (1.0 if i == last - 1 else 0.5)
		var d := minf(turn_radius * tan(ang * 0.5), minf(room_in, room_out))
		var a := p - din * d
		var c := p + dout * d
		var n := maxi(2, ceili(ang / deg_to_rad(3.0)))
		for k in n + 1:
			var t := float(k) / float(n)
			dense.append(a.lerp(p, t).lerp(p.lerp(c, t), t))
	dense.append(ctrl[last])
	var total := 0.0
	for i in range(1, dense.size()):
		total += dense[i].distance_to(dense[i - 1])
	var count := maxi(1, roundi(total / 0.25))
	b.step = total / float(count)
	b.length = total
	b.pts = PackedVector3Array()
	b.pts.append(dense[0])
	var seg := 1
	var gone := 0.0          # the path's length up to dense[seg - 1]
	for i in range(1, count):
		var want := b.step * float(i)
		while seg < dense.size() - 1 and gone + dense[seg].distance_to(dense[seg - 1]) < want:
			gone += dense[seg].distance_to(dense[seg - 1])
			seg += 1
		var l := dense[seg].distance_to(dense[seg - 1])
		b.pts.append(dense[seg - 1].lerp(dense[seg], (want - gone) / maxf(l, 0.00001)))
	b.pts.append(dense[dense.size() - 1])
	b.tans = PackedVector3Array()
	for i in b.pts.size():
		var ahead := b.pts[mini(i + 1, b.pts.size() - 1)]
		var behind := b.pts[maxi(i - 1, 0)]
		b.tans.append((ahead - behind).normalized())


## Where a thing `s` metres along a belt is, and how it sits: x across the belt,
## y up off it, -z the way it is going.
func along(b: Belt, s: float) -> Transform3D:
	var f := clampf(s / b.step, 0.0, float(b.pts.size() - 1))
	var i := mini(int(f), b.pts.size() - 2)
	f -= float(i)
	var t := b.tans[i].lerp(b.tans[i + 1], f).normalized()
	var r := _across(t)
	return Transform3D(Basis(r, r.cross(t), -t), b.pts[i].lerp(b.pts[i + 1], f))


static func _across(t: Vector3) -> Vector3:
	var r := t.cross(Vector3.UP)
	return r.normalized() if r.length_squared() > 0.000001 else Vector3.RIGHT


# ---- the outline, and the sweep ----

# A slice's outline. The slice is cut ACROSS THE BELT (the kit's belt runs along
# x): a triangle that lies flat in one of those cuts is an end cap and is left
# out; of the rest, every edge that lies in a cut is a piece of the outline,
# kept with the two normals it has there. Up is measured from `top`.
func _outline(piece: MeshInstance3D, top: float) -> Outline:
	var o := Outline.new()
	o.material = piece.mesh.surface_get_material(0)
	var arrays := piece.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var xf := piece.transform
	var seen := {}
	var turned := 0.0
	var middle := Vector2.ZERO
	for t in range(0, index.size(), 3):
		var p: Array[Vector3] = []
		var n: Array[Vector3] = []
		for k in 3:
			p.append(xf * verts[index[t + k]])
			n.append((xf.basis * norms[index[t + k]]).normalized())
		if absf(p[0].x - p[1].x) < 0.0001 and absf(p[1].x - p[2].x) < 0.0001:
			continue
		for k in 3:
			var a := k
			var c := (k + 1) % 3
			if absf(p[a].x - p[c].x) > 0.0001:
				continue
			var pa := Vector2(p[a].z, p[a].y - top)
			var pc := Vector2(p[c].z, p[c].y - top)
			if pa.distance_to(pc) < 0.0001:
				continue
			var na := Vector2(n[a].z, n[a].y)
			var nc := Vector2(n[c].z, n[c].y)
			var square := (pc - pa).orthogonal().normalized()
			na = na.normalized() if na.length() > 0.01 else square
			nc = nc.normalized() if nc.length() > 0.01 else square
			# (The same edge turns up at every cut along the slice, and from the
			# triangle on either side of it: once is enough.)
			var key := "%s %s" % [pa.snappedf(0.001), pc.snappedf(0.001)] if _before(pa, pc) \
					else "%s %s" % [pc.snappedf(0.001), pa.snappedf(0.001)]
			key += " %s" % (na + nc).snappedf(0.05)
			if seen.has(key):
				continue
			seen[key] = true
			o.pos.append(pa)
			o.pos.append(pc)
			o.nrm.append(na)
			o.nrm.append(nc)
			middle += pa + pc
	if o.pos.is_empty():
		return o
	middle /= float(o.pos.size())
	# A slice modelled inside out (its normals pointing into it) is turned the
	# right way: on the whole, an outline's normals point away from its middle.
	for i in o.pos.size():
		turned += o.nrm[i].dot(o.pos[i] - middle)
	o.low = o.pos[0].y
	for i in o.pos.size():
		if turned < -0.001:
			o.nrm[i] = -o.nrm[i]
		o.low = minf(o.low, o.pos[i].y)
	# Which way round each edge's two triangles go, for their front to be the
	# side its normals are on (the kit's x, y, z being along, up, across).
	for i in range(0, o.pos.size(), 2):
		var d := o.pos[i + 1] - o.pos[i]
		var n := o.nrm[i] + o.nrm[i + 1]
		o.flip.append(1 if d.y * n.x - d.x * n.y < 0.0 else 0)
	return o


static func _before(a: Vector2, b: Vector2) -> bool:
	return a.x < b.x if absf(a.x - b.x) > 0.0005 else a.y < b.y


# The belt's mesh: the frame's outline and the surface's, each swept along the
# path. A ring of the outline is put only where the path bends (and at its
# ends): a straight run is one span however long.
func _belt_mesh(b: Belt) -> ArrayMesh:
	var rings := PackedInt32Array()
	var n := b.pts.size()
	for i in n:
		if i == 0 or i == n - 1 or b.tans[i].angle_to(b.tans[i - 1]) > 0.0005 or b.tans[i].angle_to(b.tans[i + 1]) > 0.0005:
			rings.append(i)
	var mesh := ArrayMesh.new()
	for o: Outline in [_frame, _surface]:
		if o.pos.is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _sweep(b, rings, o))
		mesh.surface_set_material(mesh.get_surface_count() - 1, o.material)
	return mesh


func _sweep(b: Belt, rings: PackedInt32Array, o: Outline) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var per := o.pos.size()
	for ri in rings.size():
		var i := rings[ri]
		var t := b.tans[i]
		var r := _across(t)
		var u := r.cross(t)
		var s := b.step * float(i)
		for k in per:
			verts.append(b.pts[i] + r * o.pos[k].x + u * o.pos[k].y)
			norms.append((r * o.nrm[k].x + u * o.nrm[k].y).normalized())
			# (Across the belt in metres, and along it in metres: what the
			# belt's moving pattern is drawn from.)
			uvs.append(Vector2(o.pos[k].x, s))
		if ri == 0:
			continue
		var here := ri * per
		var back := here - per
		for e in range(0, per, 2):
			var quad := [back + e, back + e + 1, here + e + 1, here + e]
			if o.flip[e >> 1] == 1:
				quad.reverse()
			index.append_array(PackedInt32Array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays


# ---- the legs ----

func _ground(at: Vector3) -> float:
	if _world != null and _world.has_method(&"height_at"):
		return to_local(Vector3(0, float(_world.call(&"height_at", to_global(at), to_global(Vector3(at.x, 0, at.z)).y)), 0)).y
	return 0.0


# A leg every `support_every` metres, the row of them centred on the belt, each
# turned to the belt's heading there, its top at the frame's underside, AND
# NEVER STRETCHED: under it go as many extensions as reach the ground, each
# under the last, and what is too long of the lowest piece is in the ground.
# None within `support_clear` of an end, and none where it would come down
# through another belt running below.
func _stand_supports() -> void:
	_supports_stale = false
	var legs: Array[Transform3D] = []
	var more: Array[Transform3D] = []
	for b in belts:
		var span := b.length - support_clear * 2.0
		if span < 0.0:
			continue
		var count := int(span / support_every) + 1
		var first := (b.length - float(count - 1) * support_every) * 0.5
		for i in count:
			var xf := along(b, first + float(i) * support_every)
			var top := xf.origin.y + _frame.low
			if _belt_below(b, xf.origin):
				continue
			var foot := _ground(xf.origin)
			if top - foot < 0.05:
				continue
			var ahead := Vector3(-xf.basis.z.x, 0, -xf.basis.z.z).normalized()
			var stand := Basis(ahead, Vector3.UP, ahead.cross(Vector3.UP))
			var under := top - _support_tall
			legs.append(Transform3D(stand, Vector3(xf.origin.x, under, xf.origin.z)) * _support_xf)
			while under > foot + 0.01 and more.size() < 4096:
				more.append(Transform3D(stand, Vector3(xf.origin.x, under, xf.origin.z)) * _ext_xf)
				under -= _ext_tall
	_stood = [legs, more]
	for pair: Array in [[_supports, legs], [_extensions, more]]:
		var mm := (pair[0] as MultiMeshInstance3D).multimesh
		var all: Array[Transform3D] = pair[1]
		mm.instance_count = all.size()
		for i in all.size():
			mm.set_instance_transform(i, all[i])


## Where every leg stands, and every extension ([legs, extensions], a Transform3D each).
var _stood: Array = [[], []]


func stood() -> Array:
	if _supports_stale:
		_stand_supports()
	return _stood


## How many legs stand, and how many extensions under them.
func supports() -> Vector2i:
	if _supports_stale:
		_stand_supports()
	return Vector2i(_supports.multimesh.instance_count, _extensions.multimesh.instance_count)


func _belt_below(mine: Belt, at: Vector3) -> bool:
	for b in belts:
		if b == mine:
			continue
		for p in b.pts:
			if p.y < at.y - 0.5 * SCALE and Vector2(p.x - at.x, p.z - at.z).length_squared() < 1.7 * 1.7 * SCALE * SCALE:
				return true
	return false


# ---- what moves ----

func _process(delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(delta)
	Hitch.add(&"Belts", hitch_from)


func _frame_job(delta: float) -> void:
	if _supports_stale:
		_stand_supports()
	if not paused:
		advance(minf(delta, 0.1))
	if _bag != null and _explorer != null:
		_vacuum(_explorer.global_position, delta)
	_show_items()
	if _bag != null:
		_build()


## Everything moved on by `dt` seconds.
func advance(dt: float) -> void:
	_travel += belt_speed * dt
	for p in parts:
		p.wait = maxf(p.wait - dt, 0.0)
		if p.kind == PRODUCER and not p.jammed and p.wait <= 0.0 and p.rate > 0.0 \
				and p.outs[0].belt != null and _room(p.outs[0].belt):
			made += 1
			_put(p.outs[0].belt, made * 2 + FRAGMENT)
			p.count += 1
			p.wait = 1.0 / p.rate
		# (A refiner: the first in goes out, when there is room for it and it
		# has had its time.)
		if p.kind == REFINER and not p.held.is_empty() and not p.jammed and p.wait <= 0.0 \
				and p.outs[0].belt != null and _room(p.outs[0].belt):
			# (What comes out of a refiner is a can, whatever went in.)
			_put(p.outs[0].belt, p.held[0] | CAN)
			p.held.remove_at(0)
			p.count += 1
			if not p.held.is_empty():
				p.wait = refine_seconds
	# (The last belt laid first: a belt mostly feeds one laid after it, and so
	# finds the room that one made this same step.)
	for bi in range(belts.size() - 1, -1, -1):
		var b := belts[bi]
		var limit := INF
		var i := 0
		while i < b.at.size():
			var s := minf(b.at[i] + belt_speed * dt, limit)
			if s >= b.length:
				if b.to == null:
					# (An open end: off it falls, onto the pile.)
					if kind_of(b.ids[i]) == CAN:
						b.pile.y += 1
					else:
						b.pile.x += 1
					b.at.remove_at(i)
					b.ids.remove_at(i)
					continue
				if _take(b.to.part, b.ids[i]):
					b.at.remove_at(i)
					b.ids.remove_at(i)
					continue
				s = b.length
			s = maxf(s, b.at[i])
			b.at[i] = s
			limit = s - item_gap
			i += 1


## STOOD BY A PILE, it is drawn up into the bag (cans first): how many were.
func _vacuum(who: Vector3, dt: float) -> int:
	var got := 0
	for b in belts:
		if b.to != null or b.pile == Vector2i.ZERO:
			continue
		var at := to_global(pile_at(b))
		if Vector2(at.x - who.x, at.z - who.z).length() > vacuum_reach + pile_radius(b.pile.x + b.pile.y) or absf(at.y - who.y) > 4.0:
			b.drawn_up = 0.0
			continue
		b.drawn_up += vacuum_rate * dt
		var n := int(b.drawn_up)
		b.drawn_up -= float(n)
		var cans := mini(n, b.pile.y)
		cans -= int(_bag.add(CAN_ITEM, cans)) if cans > 0 else 0
		var bits := mini(n - cans, b.pile.x)
		bits -= int(_bag.add(FRAGMENT_ITEM, bits)) if bits > 0 else 0
		b.pile -= Vector2i(bits, cans)
		got += bits + cans
	return got


## How many lie in piles.
func piled() -> int:
	var n := 0
	for b in belts:
		n += b.pile.x + b.pile.y
	return n


func _room(b: Belt) -> bool:
	return b.at.is_empty() or b.at[b.at.size() - 1] >= item_gap


func _put(b: Belt, id: int) -> void:
	b.at.append(0.0)
	b.ids.append(id)


# The thing at the end of a belt, offered to the machine there.
func _take(p: Part, id: int) -> bool:
	if p.jammed:
		return false
	if p.kind == CONSUMER:
		if p.wait > 0.0:
			return false
		p.count += 1
		p.wait = 1.0 / p.rate if p.rate > 0.0 else 0.0
		return true
	if p.kind == STORAGE:
		# Put away, while there is room; and with none, on out the other side.
		if store(p, item_of(id), 1) == 0:
			p.count += 1
			return true
		var o := p.outs[0]
		if o.belt != null and _room(o.belt):
			_put(o.belt, id)
			p.spilled += 1
			return true
		return false
	if p.kind == REFINER:
		# (One being refined, and one waiting at the door.)
		if p.held.size() >= 2:
			return false
		if p.held.is_empty():
			p.wait = refine_seconds
		p.held.append(id)
		return true
	if p.kind == SPLITTER:
		# Turn about: the way out after the one that had the last, and if that
		# one is full the next, and if they all are it stays on the belt.
		for k in p.outs.size():
			var o := p.outs[(p.turn + k) % p.outs.size()]
			if o.belt != null and _room(o.belt):
				_put(o.belt, id)
				p.turn = (p.turn + k + 1) % p.outs.size()
				p.count += 1
				return true
	return false


## `count` of a thing into a storage's slots, stacked as the bag stacks: how
## many did NOT fit.
func store(p: Part, id: String, count: int) -> int:
	for i in p.slots.size():
		if count <= 0:
			break
		if p.slots[i] != null and p.slots[i][0] == id and int(p.slots[i][1]) < Inventory.STACK:
			var fit := mini(count, Inventory.STACK - int(p.slots[i][1]))
			p.slots[i][1] = int(p.slots[i][1]) + fit
			count -= fit
	for i in p.slots.size():
		if count <= 0:
			break
		if p.slots[i] == null:
			var fit := mini(count, Inventory.STACK)
			p.slots[i] = [id, fit]
			count -= fit
	return count


## How many of everything a storage has put away.
func stored(p: Part) -> int:
	var n := 0
	for s: Variant in p.slots:
		if s != null:
			n += int(s[1])
	return n


# ---- a storage, opened ----

## The storage looked at from near enough, with nothing of the conveyor's in
## hand (the use button is the belt's and the machines' then), or null.
func storage_at(from: Vector3, dir: Vector3) -> Part:
	if _bag == null or holding() != "":
		return null
	var hit := _ray(from, dir.normalized(), storage_reach)
	var p: Part = null if hit.is_empty() else _part_of(hit["collider"])
	return p if p != null and p.kind == STORAGE else null


func can_use(from: Vector3, dir: Vector3) -> bool:
	_looked = thing_at(from, dir)
	return not _looked.is_empty() or storage_at(from, dir) != null


func use_label() -> String:
	if not _looked.is_empty():
		return "TAKE THE %s" % String(Inventory.ITEMS[item_of(int(_looked["id"]))]["name"]).to_upper()
	return "OPEN THE STORAGE"


var _looked := {}


## Used: its slots over the bag's. (A moment later: the click that opened it is
## not also a click on the screen.)
func try_use(from: Vector3, dir: Vector3) -> bool:
	if Inventory.menu_open:
		return false
	# (A thing on a belt in front of the storage is what is taken.)
	var found := thing_at(from, dir)
	if not found.is_empty():
		return pick(found)
	var p := storage_at(from, dir)
	if p == null or Inventory.menu_open:
		return false
	get_tree().create_timer(0.05).timeout.connect(func() -> void:
		if parts.has(p) and not Inventory.menu_open and not TitleMenu.menu_open:
			_bag.open_loot("BELT STORAGE", p.slots))
	return true


## How many things are on the belts.
func riding() -> int:
	var n := 0
	for b in belts:
		n += b.at.size()
	return n


func _show_items() -> void:
	_belt_mat.set_shader_parameter(&"travel", _travel)
	var cans := _items.multimesh
	var bits := _fragments.multimesh
	var n := riding()
	for b in belts:
		n += mini(b.pile.x + b.pile.y, pile_drawn)
	for mm: MultiMesh in [cans, bits]:
		if mm.instance_count < n:
			mm.instance_count = maxi(64, nearest_po2(n))
	var can_at := 0
	var bit_at := 0
	for b in belts:
		for i in b.at.size():
			var xf := along(b, b.at[i])
			var id := b.ids[i]
			if kind_of(id) == CAN:
				# (Each turned its own way round, so the labels do not line up.)
				xf.basis = xf.basis * Basis(Vector3.UP, float(id * 2654435761 % 628) * 0.01)
				cans.set_instance_transform(can_at, xf * _item_xf)
				can_at += 1
			else:
				# (Its own piece off the sheet; its middle half its height over the belt.)
				var piece := (id >> 1) * 2654435761 % 32
				bits.set_instance_transform(bit_at, Transform3D(Basis().scaled(Vector3.ONE * fragment_size), xf.origin + Vector3.UP * fragment_size * 0.5))
				bits.set_instance_custom_data(bit_at, Color(float(piece % 8), float(piece / 8), 0, 0))
				bit_at += 1
	# THE PILES: heaped, each thing in a place of its own that it keeps.
	for b in belts:
		var all := b.pile.x + b.pile.y
		if all <= 0:
			continue
		var heap := pile_at(b)
		var wide := pile_radius(all)
		var shown := mini(all, pile_drawn)
		var shown_cans := int(round(float(shown) * float(b.pile.y) / float(all)))
		for j in shown:
			var turn := fposmod(sin(float(j) * 12.9898 + 4.1) * 43758.5453, 1.0) * TAU
			var out := sqrt(fposmod(sin(float(j) * 78.233 + 1.7) * 24634.6345, 1.0)) * wide
			var up := (wide - out) * 0.8 * fposmod(sin(float(j) * 39.425 + 9.2) * 11578.2331, 1.0)
			var at := heap + Vector3(cos(turn) * out, up, sin(turn) * out)
			if j < shown_cans:
				# (Lying as they fell.)
				var lie := Basis(Vector3(cos(turn * 3.0), 0, sin(turn * 3.0)), 1.2 + turn) * Basis(Vector3.UP, turn * 5.0)
				cans.set_instance_transform(can_at, Transform3D(lie, at + Vector3.UP * 0.06) * _item_xf)
				can_at += 1
			else:
				bits.set_instance_transform(bit_at, Transform3D(Basis().scaled(Vector3.ONE * fragment_size), at + Vector3.UP * fragment_size * 0.4))
				bits.set_instance_custom_data(bit_at, Color(float(j % 8), float((j / 8) % 4), 0, 0))
				bit_at += 1
	cans.visible_instance_count = can_at
	bits.visible_instance_count = bit_at


# ---- picked off the line ----

## The thing on a belt that is looked at from near enough: {"belt", "index",
## "id", "at" (in the world)}, or {} (also with something of the conveyor's in hand).
func thing_at(from: Vector3, dir: Vector3) -> Dictionary:
	if _bag == null or holding() != "":
		return {}
	dir = dir.normalized()
	var best := {}
	var best_d := pick_near
	for b in belts:
		for i in b.at.size():
			var at := to_global(along(b, b.at[i]).origin + Vector3.UP * item_height * 0.5)
			var t := (at - from).dot(dir)
			if t < 0.0 or t > pick_reach:
				continue
			var d := at.distance_to(from + dir * t)
			if d < best_d:
				best_d = d
				best = {"belt": b, "index": i, "id": b.ids[i], "at": at}
	return best


## It is taken off its belt and put in the bag: true if it was (the bag had room).
func pick(found: Dictionary) -> bool:
	if found.is_empty() or _bag == null:
		return false
	var b: Belt = found["belt"]
	var i := int(found["index"])
	if not belts.has(b) or i >= b.ids.size() or b.ids[i] != int(found["id"]):
		return false
	if int(_bag.add(item_of(b.ids[i]), 1)) > 0:
		return false
	b.at.remove_at(i)
	b.ids.remove_at(i)
	picked += 1
	return true


# ---- built by hand ----

func _menus() -> bool:
	return Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open or UniTruck.driving


## What of the conveyor's is in hand: a machine's item, the belt's, or "".
func holding() -> String:
	if _bag == null or _bag.slots[_bag.selected] == null:
		return ""
	var id := String(_bag.slots[_bag.selected][0])
	return id if PART_ITEMS.has(id) or id == BELT_ITEM else ""


func _ray(from: Vector3, dir: Vector3, far: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * far)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _part_of(body: Object) -> Part:
	for p in parts:
		if p.node == body:
			return p
	return null


## Where a machine would go: {} if nowhere, else "at" (in this node) and "free".
func aim_part(kind: StringName, from: Vector3, dir: Vector3) -> Dictionary:
	var hit := _ray(from, dir, reach)
	if hit.is_empty():
		return {}
	var at := to_local(hit["position"] as Vector3)
	var free: bool = (hit["normal"] as Vector3).y > Building.FLAT_NORMAL
	var on := hit["collider"] as Object
	if on != null and (on.has_meta(&"conveyor_part") or on.has_meta(&"power_device")):
		free = false
	for p in parts:
		if p.node.position.distance_to(at) < (float(WIDE[kind]) + float(WIDE[p.kind])) * SCALE:
			free = false
	# Its way-in side (the mouth of a producer or a consumer) toward whoever sets it down.
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	# (A producer's one mouth is toward its -X; every way in is toward +X.)
	var yaw := atan2(-flat.z, flat.x) + (0.0 if kind == PRODUCER else PI) + float(_turns) * deg_to_rad(15.0)
	return {"at": Transform3D(Basis(Vector3.UP, yaw), at), "free": free}


## The free mouth looked at (one that gives, or takes, if `gives` is 1 or 0; of
## a machine other than `but`), or null.
func port_at(from: Vector3, dir: Vector3, gives := -1, but: Part = null) -> Port:
	var best: Port = null
	var best_d := 1.1
	dir = dir.normalized()
	for p in parts:
		if p == but:
			continue
		for port: Port in p.ins + p.outs:
			if port.belt != null or (gives >= 0 and port.gives != (gives == 1)):
				continue
			# (The mouth's opening, not its back wall.)
			var mouth := to_global(port.place() + port.heading() * MOUTH_DEEP * SCALE)
			var t := (mouth - from).dot(dir)
			if t < 0.0 or t > reach + 2.0:
				continue
			var d := mouth.distance_to(from + dir * t)
			if d < best_d:
				best_d = d
				best = port
	return best


func _build() -> void:
	var item := holding()
	var cam := get_viewport().get_camera_3d()
	if cam == null or _menus():
		item = ""
	if item != BELT_ITEM:
		_from = null
		_pins.clear()
		_preview.visible = false
	if not PART_ITEMS.has(item) and _ghost != null:
		_ghost.visible = false
	_hint.visible = item != ""
	if item == "":
		# (Nothing of the conveyor's in hand: a thing on a belt can be taken, a
		# storage looked at can be opened.)
		if cam != null and not _menus() and can_use(cam.global_position, -cam.global_basis.z) and not _looked.is_empty():
			_hint.visible = true
			_hint.text = "USE: %s" % use_label()
		elif cam != null and not _menus() and storage_at(cam.global_position, -cam.global_basis.z) != null:
			_hint.visible = true
			_hint.text = "USE: OPEN THE STORAGE   ·   %s: TAKE IT UP (EMPTY)" % Power.other_button()
		return
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var hand := get_node_or_null(^"../SwordPlay")
	var click := Input.is_action_just_pressed(&"wv_attack") and (hand == null or bool(hand.call(&"_mouse_ready")))
	if PART_ITEMS.has(item):
		_build_part(item, from, dir, click)
	else:
		_build_belt(from, dir, click)


func _build_part(item: String, from: Vector3, dir: Vector3, click: bool) -> void:
	var kind: StringName = PART_ITEMS[item]
	if _ghost == null or _ghost_of != item:
		if _ghost != null:
			_ghost.queue_free()
		_ghost = part_model(kind)
		var holder := Node3D.new()
		holder.add_child(_ghost)
		_ghost = holder
		_ghost_of = item
		add_child(_ghost)
	_plan = aim_part(kind, from, dir)
	_ghost.visible = not _plan.is_empty()
	_hint.text = "USE: SET IT DOWN   ·   THE TURN KEY TURNS IT"
	if _plan.is_empty():
		_hint.text = "TOO FAR"
		return
	_ghost.transform = _plan["at"]
	(_ghost.get_child(0) as MeshInstance3D).material_override = _ghost_ok if bool(_plan["free"]) else _ghost_no
	if not bool(_plan["free"]):
		_hint.text = "NOT HERE: IT WANTS LEVEL GROUND, CLEAR OF OTHER MACHINES"
	elif click and (Vitals.debug or _bag.take_selected()):
		set_down(kind, _plan["at"])
		Watchers.disturb(Watchers.BUILT)
		Watchers.raise((_plan["at"] as Transform3D).origin)


## A machine set down by hand: `add_part`, and the ground cleared under it.
func set_down(kind: StringName, at: Transform3D) -> Part:
	var p := add_part(kind, at)
	for grower in [get_node_or_null(^"../Flora"), get_node_or_null(^"../BerryBushes"), get_node_or_null(^"../Understory")]:
		if grower != null and grower.has_method(&"clear_ground"):
			grower.call(&"clear_ground", global_transform * at, Vector2.ONE * (float(WIDE[kind]) * SCALE + 1.0))
	return p


func _build_belt(from: Vector3, dir: Vector3, click: bool) -> void:
	if _from != null and not parts.has(_from.part):
		_from = null
		_pins.clear()
	_end_ok = false
	if _from == null:
		_preview.visible = false
		# (An open end looked at: the belt is taken up again from there.)
		var open := open_end_at(from, dir)
		if open != null:
			_hint.text = "USE: TAKE THIS BELT UP AGAIN AND CARRY IT ON"
			if click:
				_carry_on(open)
			return
		var start := port_at(from, dir)
		_hint.text = "USE: RUN A BELT FROM THIS MOUTH" if start != null else "LOOK AT A MACHINE'S FREE MOUTH TO RUN A BELT FROM IT"
		if start != null and click:
			_from = start
			_pins.clear()
		return
	var to := port_at(from, dir, 0 if _from.gives else 1, _from.part)
	var loose := Vector3.ZERO
	var hit := {}
	if to == null:
		hit = _ray(from, dir, reach)
		if hit.is_empty() or (hit["collider"] as Object).has_meta(&"conveyor_part"):
			# (Nowhere to pin it, as when stood right at the mouth looking at
			# the machine: THE BELT IS STILL SHOWN, as far as it has got; a
			# short way out of the mouth, if it has got nowhere.)
			var stub := _pins.duplicate()
			var tip := _from.place() + _from.heading() * port_lead * 1.5
			if not stub.is_empty():
				tip = stub[stub.size() - 1]
				stub.remove_at(stub.size() - 1)
			var stub_key := "stub %d %d" % [_from.get_instance_id(), _pins.size()]
			if stub_key != _preview_key:
				_preview_key = stub_key
				var shown := Belt.new()
				_route(shown, _corners(_from, null, stub, tip))
				_preview.mesh = _belt_mesh(shown)
			_preview.visible = true
			_preview.material_override = _ghost_ok
			_hint.text = "LOOK AT THE GROUND TO PIN THE BELT, OR AT A MOUTH TO FINISH IT   ·   %s: GIVE IT UP" % Power.other_button()
			return
		loose = to_local(hit["position"] as Vector3) + Vector3.UP * _belt_top
	var key := "%s %s %d" % [to.get_instance_id() if to != null else 0, loose.snappedf(0.2), _pins.size()]
	if key != _preview_key:
		_preview_key = key
		var b := Belt.new()
		_route(b, _corners(_from, to, _pins, loose))
		_preview.mesh = _belt_mesh(b)
		_preview_ok = b.length <= belt_most
	_preview.visible = true
	_preview.material_override = _ghost_ok if _preview_ok else _ghost_no
	if not _preview_ok:
		_hint.text = "TOO LONG"
	elif to != null:
		_hint.text = "USE: FINISH THE BELT HERE   ·   %s: GIVE IT UP" % Power.other_button()
	elif _from.gives:
		_hint.text = "USE: PIN THE BELT HERE   ·   THE TURN KEY: END IT HERE, OPEN   ·   %s: GIVE IT UP" % Power.other_button()
		_end_ok = true
		_end_at = loose
	else:
		_hint.text = "USE: PIN THE BELT HERE   ·   %s: GIVE IT UP" % Power.other_button()
	if not click or not _preview_ok:
		return
	if to == null:
		_pins.append(loose)
		return
	# (Run from either end: the belt goes from the mouth that gives.)
	if _from.gives:
		add_belt(_from, to, _pins.duplicate())
	else:
		var back := _pins.duplicate()
		back.reverse()
		add_belt(to, _from, back)
	_from = null
	_pins.clear()
	_preview.visible = false
	_preview_key = ""


## The open end looked at (with a belt in hand, to take it up again), or null.
func open_end_at(from: Vector3, dir: Vector3) -> Belt:
	dir = dir.normalized()
	var best: Belt = null
	var best_d := 0.6
	for b in belts:
		if b.to != null:
			continue
		# (The roller, or the light over it.)
		for lift: float in [0.0, 0.42]:
			var at := to_global(b.pts[b.pts.size() - 1] + Vector3.UP * lift)
			var t := (at - from).dot(dir)
			if t < 0.0 or t > reach:
				continue
			var d := at.distance_to(from + dir * t)
			if d < best_d:
				best_d = d
				best = b
	return best


# An open belt taken up again: it is in hand from its mouth, pinned where it
# went and where it ended, to be carried on. (Its pile stays, as things dropped.)
func _carry_on(b: Belt) -> void:
	var start := b.from
	var went := b.via.duplicate()
	remove_belt(b)
	_from = start
	_pins = went
	_preview_key = ""


## The belt in hand ended where it is looked at, open: the belt, or null.
func end_open() -> Belt:
	if _from == null or not _from.gives or not _end_ok or not _preview_ok:
		return null
	var via := _pins.duplicate()
	via.append(_end_at)
	var b := add_open_belt(_from, via)
	_from = null
	_pins.clear()
	_preview.visible = false
	_preview_key = ""
	_end_ok = false
	return b


var _end_ok := false
var _end_at := Vector3.ZERO


func _input(event: InputEvent) -> void:
	if _bag == null or _menus():
		return
	var item := holding()
	if item == BELT_ITEM and _from != null and event.is_action_pressed(&"wv_turn") and not (event is InputEventMouseButton):
		if end_open() != null:
			get_viewport().set_input_as_handled()
		return
	if item == BELT_ITEM and _from != null and event.is_action_pressed(&"wv_charge"):
		_from = null
		_pins.clear()
		_preview_key = ""
		Power.alt_frame = Engine.get_process_frames()
		get_viewport().set_input_as_handled()
		return
	if PART_ITEMS.has(item):
		if event.is_action_pressed(&"wv_turn_back"):
			_turns -= 1
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed(&"wv_turn"):
			_turns += -1 if (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN) else 1
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"wv_delete"):
		var eye := get_viewport().get_camera_3d()
		if eye != null and remove_at(eye.global_position, -eye.global_basis.z):
			var hand := get_node_or_null(^"../SwordPlay")
			if hand != null and hand.has_method(&"knock"):
				hand.call(&"knock", "metal")
			get_viewport().set_input_as_handled()


## What of the conveyor's is looked at, taken away (a machine back into the
## bag): true if anything was.
func remove_at(from: Vector3, dir: Vector3) -> bool:
	dir = dir.normalized()
	var hit := _ray(from, dir, reach)
	var far := reach if hit.is_empty() else from.distance_to(hit["position"] as Vector3)
	var p: Part = null if hit.is_empty() else _part_of(hit["collider"])
	if p != null:
		# (A storage is taken up only empty, as a chest is.)
		if p.kind == STORAGE and stored(p) > 0:
			return false
		var at := p.node.global_position + Vector3.UP * 1.6 * SCALE
		for id: String in PART_ITEMS:
			if PART_ITEMS[id] == p.kind and _bag != null:
				_bag.add(id, 1)
		remove_part(p)
		_puff(at)
		return true
	var best: Belt = null
	var best_d := 0.7
	var best_at := Vector3.ZERO
	for b in belts:
		for i in range(0, b.pts.size(), 2):
			var q := to_global(b.pts[i])
			var t := (q - from).dot(dir)
			if t < 0.0 or t > far + 1.0:
				continue
			var d := q.distance_to(from + dir * t)
			if d < best_d:
				best_d = d
				best = b
				best_at = q
	if best == null:
		return false
	remove_belt(best)
	_puff(best_at)
	return true


func _puff(at: Vector3) -> void:
	MechDebris.burst(self, at, 9, 4.0)
	Fx.spawn(self, "dust_cloud", at, 1.3)


# ---- kept with the game ----

## The machines and the belts, to be kept (what was riding the belts is not).
func saved() -> Dictionary:
	var out := {"parts": [], "belts": []}
	for p in parts:
		(out["parts"] as Array).append([String(p.kind), p.node.transform, p.rate, p.jammed, p.held, p.slots.duplicate(true)])
	for b in belts:
		if b.to == null:
			# (An open end: no machine at its far end, and its pile.)
			(out["belts"] as Array).append([parts.find(b.from.part), b.from.part.outs.find(b.from), -1, -1, b.via, b.pile])
			continue
		(out["belts"] as Array).append([parts.find(b.from.part), b.from.part.outs.find(b.from),
				parts.find(b.to.part), b.to.part.ins.find(b.to), b.via])
	return out


func restore(data: Dictionary) -> void:
	clear()
	for row: Array in data.get("parts", []):
		var p := add_part(StringName(row[0]), row[1])
		p.rate = float(row[2])
		p.jammed = bool(row[3])
		if row.size() > 4 and row[4] is PackedInt32Array:
			p.held = row[4]
		if row.size() > 5 and row[5] is Array and p.kind == STORAGE:
			for i in mini((row[5] as Array).size(), p.slots.size()):
				p.slots[i] = row[5][i]
	for row: Array in data.get("belts", []):
		if int(row[2]) == -1 and int(row[0]) >= 0 and int(row[0]) < parts.size() and row[4] is PackedVector3Array and not (row[4] as PackedVector3Array).is_empty():
			var open := add_open_belt(parts[int(row[0])].outs[int(row[1])], row[4])
			if open != null and row.size() > 5 and row[5] is Vector2i:
				open.pile = row[5]
			continue
		if int(row[0]) < parts.size() and int(row[2]) < parts.size() and int(row[0]) >= 0 and int(row[2]) >= 0:
			add_belt(parts[int(row[0])].outs[int(row[1])], parts[int(row[2])].ins[int(row[3])], row[4])
