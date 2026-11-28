class_name Power
extends Node3D

# POWER: solar panels, batteries, junction boxes and light poles (the power kit,
# SCRIPT_power_kit.gd), set down in the world and joined by CABLES you run by hand.
#
#   solar panel   makes power while the sun is up (the panel turns to follow it),
#                 by HOW MUCH OF IT THE SUN REACHES: under trees, behind a hill
#                 or a wall it makes less, in the open all it can (`sun_share`)
#   battery       takes what is to spare and gives it back when there is none
#   junction box  nothing but four sockets: where lines meet
#   light pole    lights when it is dark, if power reaches it
#   laser CIWS    a turret: draws power day and night, and while it has it stands
#                 armed, its head sweeping round. (It has nothing to shoot at
#                 yet: what it defends against is still to come. Where its beam
#                 leaves the head, and the arc it can fire through, are kept
#                 here for that: `muzzle`, CIWS_ARC.)
#
# Each is made in the bag and set down where you point with it in hand (the turn
# key turns it), as a cooking fire is; the axe takes one down again.
#
# A CABLE has a plug at each end and every part has sockets (a round one in the
# middle of each side of its box: four on most, two on a battery). With a cable in
# hand, look at a part and use it: one plug goes into the nearest free socket and
# the other is in your hand, the cable running out behind you as you walk (up to
# `cable_most` metres). The cable is a real hanging line while this goes on: it
# sags, drags after you, lies along the ground AND ON WHATEVER IS SOLID (a roof, a
# wall's top, a part, the truck: every collision layer), goes round a corner and
# pulls tight against it, and lies over the cables that are already there. Use another part to plug the
# second end in; use anything else to put the plug down where you stand (it can be
# picked up again); the turn key coils the whole cable back into the bag. A plug
# that is in a socket, or lying loose, is taken in hand again by using it.
# WHEN BOTH ENDS ARE OUT OF YOUR HAND the cable settles for a moment and then
# SETS: it stops being worked out every frame and stays as it lies, one fixed
# mesh, until an end is taken up again.
#
# WHAT IS JOINED BY CABLES IS ONE CIRCUIT (both ends of a cable in sockets). In
# each, twice a second: the panels' power goes to the lights first, what is over
# charges the batteries, what is short is drawn from them. Lights dim as power
# runs short and go out with none.

@export var explorer_path: NodePath = ^"../Explorer"
@export var inventory_path: NodePath = ^"../Inventory"
@export var world_path: NodePath = ^"../GaiaSphere"
@export var enviro_path: NodePath = ^"../Enviro"
## How far off a part can be set down.
@export var reach := 11.0
## How far off a socket or a plug can be worked.
@export var plug_reach := 6.0
## The most cable there is on one line, metres.
@export var cable_most := 70.0
## What a panel makes in full sun, and what a light draws, a second.
@export var solar_power := 6.0
@export var lamp_draw := 1.0
## What a turret draws, armed, day and night.
@export var ciws_draw := 2.0
## How near a part its meters come up.
@export var meter_reach := 5.0
## Nights of one light that a full battery holds.
@export var battery_nights := 2.0

const CABLE := "cable"
## THE KIT IS DRAWN AT HALF THE SIZE IT WAS MADE: a junction box a metre across.
const SCALE := 0.5
const SEG := 0.3                  # metres of cable between two of its points
const THICK := 0.03               # its radius
const SIDES := 6
const PLUG_OUT := 0.394 * SCALE           # where the cable leaves a plug, along the plug's +X
## Each kind: the item, what stands there, its sockets (in its own frame: where,
## and facing which way), the box that is its body.
const KINDS := {
	# (In metres as it stands, at SCALE.)
	"solar_panel": {"name": "SOLAR PANEL", "stand": 0.5, "sockets": 4, "box": [Vector3(1, 1, 1), Vector3.ZERO]},
	"battery": {"name": "BATTERY", "stand": 0.5065, "sockets": 2, "box": [Vector3(1.01, 1.51, 2.01), Vector3(0, 0.25, 0)]},
	"junction": {"name": "JUNCTION BOX", "stand": 0.5, "sockets": 4, "box": [Vector3(1, 1, 1), Vector3.ZERO]},
	"light_pole": {"name": "LIGHT POLE", "stand": 1.034, "sockets": 4, "box": [Vector3(1, 1, 1), Vector3.ZERO]},
	# (Its base is twice as wide as a box, with two sockets a side.)
	"laser_ciws": {"name": "LASER CIWS", "stand": 0.4985, "sockets": 8, "box": [Vector3(2, 1, 2), Vector3.ZERO]},
}
## How far out from a box's middle the floor of a socket is: the face is a metre
## out as the kit was made, the socket's well 0.2 deep, and the prongs' own holes
## go on in from there. A plug's shoulder sits on that floor, its prongs in the holes.
const SOCKET_IN := 0.8 * SCALE
const SOCKET_WAYS := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
const LAMP_AT := Vector3(0, 10.3, 0) * SCALE
## THE TURRET, as it was made: the riser stands this far up from the middle of the
## base and the head this far up from the riser; the beam leaves the head HERE
## (in the head's own frame) and goes out along the head's -X; and the head may
## turn right round, the beam itself swinging a further CIWS_ARC degrees (the whole
## arc, up and down and side to side) about that line.
const CIWS_RISER := Vector3(0, 0.4013, 0)
const CIWS_HEAD := Vector3(0, 1.9895, 0)
const CIWS_MUZZLE := Vector3(-1.3992, 1.1541, 0)
const CIWS_ARC := 75.0

## A part standing in the world.
class Dev extends RefCounted:
	var kind := ""
	var node: StaticBody3D
	var sockets: Array = []       # each {"at", "way" (its own frame), "cable": the Line in it or null}
	var charge := 0.0
	var lit := 0.0
	var state := ""
	var net := -1
	var lamp: OmniLight3D
	var glow: Array = []
	var glowing := true
	var tilt: Node3D
	var shaft: Node3D
	var turn: Node3D              # the turret's head (its riser stands still)
	var sun := 1.0                # how much of the panel the sun reaches, 0..1
	var flow := 0.0               # what it is giving the circuit now (taking from it, if under 0)


## A cable: its two ends (each {"dev", "socket"}, or {"hand"}, or {"at"} lying
## loose), its points, its mesh and its two plugs.
class Line extends RefCounted:
	var ends: Array = [{"at": Transform3D.IDENTITY}, {"at": Transform3D.IDENTITY}]
	var pts := PackedVector3Array()
	var old := PackedVector3Array()
	var mark := PackedVector3Array()      # where it was when last looked at for stillness
	var reel := 0.0                       # seconds it may still go on taking its slack in
	var reel_wait := 0                    # steps to the next look at its slack
	var tight := 0                        # steps on end it has been found pulled tight
	var box := AABB()                     # what holds all of it (for finding it under the eye)
	var node: MeshInstance3D
	var plugs: Array = []
	var live := true
	var still := 0.0
	var age := 0.0


var devices: Array = []           # of Dev
var cables: Array = []            # of Line

var _explorer: Node3D
var _bag: Inventory
var _world: Node
var _enviro: Node
var _carry: Line                  # the cable an end of which is in hand, and which end
var _carry_end := -1
var _turns := 0
var _ghost: Node3D
var _ghost_of := ""
var _ghost_ok: StandardMaterial3D
var _ghost_no: StandardMaterial3D
var _plan := {}
var _hint: Label
var _rubber: StandardMaterial3D
var _tick := 0.0
var _dark_lamp := {}              # a lit material -> the same with its glow off
var _step_left := 0.0
var _sun_wait := 0.0
var _plug_ghost: MeshInstance3D
var _meters: Control
var _meter_dev: Dev
var _nets := {}                   # each circuit's sums, by its number: see `_circuits`
var _sun_turn := 0
var _ghost_sun := 1.0             # the share of sun where the panel in hand would stand
var _ghost_sun_wait := 0.0
var _query: PhysicsRayQueryParameters3D
var _other := {}                  # the cables that have set, by cell: see `_others`
var _other_of: Line
var _other_stamp := -1
var _stamp := 0                   # goes up whenever a cable sets, wakes or goes


func _ready() -> void:
	_explorer = get_node_or_null(explorer_path)
	_bag = get_node_or_null(inventory_path) as Inventory
	_world = get_node_or_null(world_path)
	_enviro = get_node_or_null(enviro_path)
	_ghost_ok = Building._ghost_material(Color(0.5, 0.85, 1.0, 0.42))
	_ghost_no = Building._ghost_material(Color(1.0, 0.25, 0.2, 0.42))
	_rubber = StandardMaterial3D.new()
	_rubber.albedo_color = Color(0.035, 0.035, 0.04)
	_rubber.roughness = 0.55
	_rubber.metallic = 0.0
	add_to_group(&"usable")
	var layer := CanvasLayer.new()
	layer.layer = 29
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
	_meters = Control.new()
	_meters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meters.draw.connect(_draw_meters)
	layer.add_child(_meters)


func _menus() -> bool:
	return Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or TitleMenu.menu_open or UniTruck.driving


## The part in hand to be set down, or "".
func holding() -> String:
	if _bag == null or _bag.slots[_bag.selected] == null or _carry != null:
		return ""
	var id := String(_bag.slots[_bag.selected][0])
	return id if KINDS.has(id) else ""


func _holding_cable() -> bool:
	return _bag != null and _bag.slots[_bag.selected] != null and String(_bag.slots[_bag.selected][0]) == CABLE


## A plug is in hand.
func carrying() -> bool:
	return _carry != null


## The frame in which the other button (right click) last took a cable up: the
## hand's own use of that button stands aside for it (SCRIPT_sword_play.gd).
static var alt_frame := -10


func _input(event: InputEvent) -> void:
	if _menus():
		return
	# THE OTHER BUTTON (right click) on a cable takes the whole cable up, wherever
	# along it the eye is; so does the turn key.
	if (event.is_action_pressed(&"wv_charge") or event.is_action_pressed(&"wv_turn")) and not carrying() and holding() == "":
		var cam := get_viewport().get_camera_3d()
		var cable: Line = cable_at(cam.global_position, -cam.global_basis.z) if cam != null else null
		if cable != null:
			coil(cable)
			alt_frame = Engine.get_process_frames()
			get_viewport().set_input_as_handled()
			return
	if not event.is_action_pressed(&"wv_turn"):
		return
	if carrying():
		coil(_carry)
	elif holding() != "":
		_turns += -1 if (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN) else 1


# ------------------------------------------------------------------ the parts

## One piece of the kit with all its levels, each shown over its own stretch of
## distance; the impostor last, where it has one and `flat_last` is not asked.
static func part(piece: String, with_impostor := true) -> Node3D:
	var holder := Node3D.new()
	holder.name = piece
	var meshes := PowerKit.lods(piece)
	var far: Array = []
	for d: float in PowerKit.distances(piece):
		far.append(d * maxf(SCALE, 0.6))
	var from := 0.0
	for k in meshes.size():
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[k]
		mi.visibility_range_begin = from
		mi.visibility_range_end = float(far[k])
		# (Only the near levels throw shadows.)
		if k > 2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		from = float(far[k])
	var picture := PowerKit.impostor(piece) if with_impostor else []
	if not picture.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = picture[0]
		mi.material_override = picture[1]
		mi.visibility_range_begin = from
		mi.visibility_range_end = 900.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16.0
		holder.add_child(mi)
	elif holder.get_child_count() > 0:
		(holder.get_child(holder.get_child_count() - 1) as MeshInstance3D).visibility_range_end = maxf(from, 420.0) if with_impostor else from
	return holder


## What a kind looks like, standing on its own lowest point. `plain`: the finest
## level only (a ghost, an icon).
static func model(kind: String, plain := false) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	body.position = Vector3(0, float(KINDS[kind]["stand"]), 0)
	body.scale = Vector3.ONE * SCALE
	root.add_child(body)
	var pieces: Array = []
	match kind:
		"solar_panel":
			pieces = [["solar_box", Vector3.ZERO, true]]
		"battery":
			pieces = [["battery_box", Vector3.ZERO, true]]
		"junction":
			pieces = [["junction_box", Vector3.ZERO, true]]
		"light_pole":
			pieces = [["light_pole", Vector3.ZERO, true]]
		"laser_ciws":
			pieces = [["ciws_base", Vector3.ZERO, true]]
	for p: Array in pieces:
		var node := _piece(String(p[0]), bool(p[2]), plain)
		node.position = p[1]
		body.add_child(node)
	if kind == "laser_ciws":
		# The riser stands on the base and does not move; ONLY THE HEAD on it turns,
		# about the upright.
		var riser := _piece("ciws_riser", false, plain)
		riser.position = CIWS_RISER
		body.add_child(riser)
		var turn := Node3D.new()
		turn.name = "Turn"
		turn.position = CIWS_RISER + CIWS_HEAD
		body.add_child(turn)
		var head := _piece("ciws_emitter", true, plain)
		head.name = "Head"
		turn.add_child(head)
	if kind == "solar_panel":
		# AS THE PART IS LAYERED: the box; on it the SHAFT (the support), which turns
		# about the upright; on the shaft the actuator, and on that the panel, which
		# TILT about the actuator's own axle (the cylinder, lying along Z). Two turns at two
		# places, one axis each.
		var shaft := Node3D.new()
		shaft.name = "Shaft"
		shaft.position = Vector3(0, 1, 0)
		body.add_child(shaft)
		shaft.add_child(_piece("solar_support", false, plain))
		var tilt := Node3D.new()
		tilt.name = "Tilt"
		tilt.position = Vector3(0, 1, 0)
		shaft.add_child(tilt)
		tilt.add_child(_piece("solar_actuator", false, plain))
		tilt.add_child(_piece("solar_panel", true, plain))
	return root


static func _piece(piece: String, with_impostor: bool, plain: bool) -> Node3D:
	if not plain:
		return part(piece, with_impostor)
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = PowerKit.lods(piece)[0]
	holder.add_child(mi)
	return holder


func _socket_list(kind: String) -> Array:
	var out: Array = []
	var box: Array = KINDS[kind]["box"]
	if kind == "laser_ciws":
		# Two a side, a metre (as made) either way of the side's middle; the wells
		# as deep as a box's, in a face twice as far out.
		for way: Vector3 in SOCKET_WAYS:
			for along: float in [-1.0, 1.0]:
				out.append({"at": Vector3(0, float(KINDS[kind]["stand"]), 0) + (way * 1.8 + way.cross(Vector3.UP) * along) * SCALE,
					"way": way, "cable": null})
		return out
	for i in int(KINDS[kind]["sockets"]):
		var way: Vector3 = SOCKET_WAYS[i]
		out.append({"at": Vector3(0, float(KINDS[kind]["stand"]), 0) + way * SOCKET_IN, "way": way, "cable": null})
	return out


## Stand a part at `at` (its foot). Returns its record.
func set_down(kind: String, at: Transform3D, charge := 0.0) -> Dev:
	var body := StaticBody3D.new()
	body.name = kind
	body.add_child(model(kind))
	var box: Array = KINDS[kind]["box"]
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = box[0]
	shape.shape = bs
	shape.position = Vector3(0, float(KINDS[kind]["stand"]), 0) + (box[1] as Vector3)
	body.add_child(shape)
	var dev := Dev.new()
	dev.kind = kind
	dev.node = body
	dev.sockets = _socket_list(kind)
	dev.charge = charge
	if kind == "light_pole":
		# The post, to walk into; and the light itself.
		var post := CollisionShape3D.new()
		var ps := BoxShape3D.new()
		ps.size = Vector3(0.45, 8.6, 0.45) * SCALE
		post.shape = ps
		post.position = Vector3(0, 2.068 + 1.0 + 4.3, 0) * SCALE
		body.add_child(post)
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 1.034, 0) + LAMP_AT - Vector3(0, 0.5, 0)
		lamp.omni_range = 30.0
		lamp.omni_attenuation = 0.7
		lamp.light_color = Color(1.0, 0.93, 0.8)
		lamp.light_energy = 0.0
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 170.0
		lamp.distance_fade_length = 50.0
		lamp.visible = false
		body.add_child(lamp)
		dev.lamp = lamp
		dev.glow = _lamp_surfaces(body)
		_set_glow(dev, false)
	elif kind == "laser_ciws":
		dev.turn = body.find_child("Turn", true, false) as Node3D
		# The head, to walk into.
		var head := CollisionShape3D.new()
		var hs := BoxShape3D.new()
		hs.size = Vector3(2.4, 5.6, 2.4) * SCALE
		head.shape = hs
		head.position = Vector3(0, 0.4985, 0) + Vector3(0, 1.0 + 2.8, 0) * SCALE
		body.add_child(head)
	elif kind == "solar_panel":
		dev.sun = sun_share(at)
		dev.tilt = body.find_child("Tilt", true, false) as Node3D
		dev.shaft = body.find_child("Shaft", true, false) as Node3D
	add_child(body)
	body.global_transform = at
	body.set_meta(&"power_device", true)
	devices.append(dev)
	for grower in [get_node_or_null(^"../Flora"), get_node_or_null(^"../BerryBushes"), get_node_or_null(^"../Understory")]:
		if grower != null:
			# (Nothing grows under a part or within a good step of it: the grass and
			# ferns would stand up through it and hide its sockets and its cables.)
			var bare := Vector2((box[0] as Vector3).x, (box[0] as Vector3).z) * 0.5 + Vector2(1.1, 1.1)
			grower.call(&"clear_ground", at, bare if kind != "solar_panel" else Vector2(2.0, 2.0))
	_tick = 0.0
	return dev


## The lamp's textured levels: [the mesh instance, its lit material] for each
## surface that glows, so the glow can be put out.
func _lamp_surfaces(body: Node) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.material_override != null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat != null and mat.emission_enabled:
				if not _dark_lamp.has(mat):
					var dark := mat.duplicate() as BaseMaterial3D
					dark.emission_enabled = false
					_dark_lamp[mat] = dark
				out.append([mi, s, mat])
	return out


func _set_glow(dev: Dev, on: bool) -> void:
	if dev.glowing == on:
		return
	dev.glowing = on
	for entry: Array in dev.glow:
		(entry[0] as MeshInstance3D).set_surface_override_material(int(entry[1]), null if on else _dark_lamp[entry[2]])


func _device_of(body: Object) -> Dev:
	for dev: Dev in devices:
		if dev.node == body:
			return dev
	return null


func _socket_world(dev: Dev, i: int) -> Transform3D:
	var s: Dictionary = dev["sockets"][i]
	var frame := (dev["node"] as Node3D).global_transform
	var out: Vector3 = (frame.basis * (s["way"] as Vector3)).normalized()
	# The plug's +X is out of the socket; its Y as near upright as can be.
	var up := Vector3.UP
	var z := out.cross(up).normalized()
	return Transform3D(Basis(out, z.cross(out).normalized(), z), frame * (s["at"] as Vector3))


## Take a part down: it goes back in the bag, and whatever was plugged into it
## falls out where it was.
func remove(dev: Dev) -> void:
	for i in (dev["sockets"] as Array).size():
		var cable: Variant = dev["sockets"][i]["cable"]
		if cable != null:
			var c: Line = cable
			for e in 2:
				var end: Dictionary = c["ends"][e]
				if end.get("dev") == dev and int(end["socket"]) == i:
					var where := _socket_world(dev, i)
					c["ends"][e] = {"at": where}
					_wake(c)
	(dev["node"] as Node).queue_free()
	devices.erase(dev)
	_tick = 0.0


## The axe on a part: true if one was hit.
func strike(from: Vector3, dir: Vector3) -> bool:
	var hit := _ray(from, dir, 4.5)
	if hit.is_empty():
		return false
	var dev := _device_of(hit["collider"])
	if dev == null:
		return false
	if _bag != null:
		_bag.add(String(dev["kind"]), 1)
	remove(dev)
	return true


func _ray(from: Vector3, dir: Vector3, far: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * far)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


## Where a turret's beam leaves it, and which way: the origin is the place, -Z the
## way out (for whatever comes to aim and fire it).
func muzzle(dev: Dev) -> Transform3D:
	var head := dev.turn.get_node(^"Head") as Node3D
	var frame := head.global_transform.orthonormalized()
	return Transform3D(Basis(-frame.basis.z, frame.basis.y, frame.basis.x).orthonormalized(), head.global_transform * CIWS_MUZZLE)


# ------------------------------------------------------------------ what the use button would do

## What using would do for someone at `from` looking along `dir`: {} for nothing,
## else "do" (plug / start / take / drop) and what it needs.
func _aim(from: Vector3, dir: Vector3) -> Dictionary:
	if _menus():
		return {}
	var hit := _ray(from, dir, plug_reach)
	var dev: Dev = _device_of(hit["collider"]) if not hit.is_empty() else null
	var socket := -1
	if dev != null:
		var nearest := 1.5
		for i in (dev["sockets"] as Array).size():
			if dev["sockets"][i]["cable"] != null:
				continue
			var d := _socket_world(dev, i).origin.distance_to(hit["position"])
			if d < nearest:
				nearest = d
				socket = i
	if carrying():
		if socket >= 0:
			return {"do": "plug", "dev": dev, "socket": socket}
		return {"do": "drop", "hit": hit}
	if socket >= 0 and _holding_cable():
		return {"do": "start", "dev": dev, "socket": socket}
	# A plug looked at: in a socket, or lying loose.
	var best := {}
	var best_dot := 0.965
	for cable: Line in cables:
		for e in 2:
			var plug := (cable["plugs"][e] as Node3D).global_position
			var to := plug - from
			if to.length() > plug_reach:
				continue
			var d := dir.normalized().dot(to.normalized())
			# (Near enough, a plug need not be looked at so squarely.)
			if d > best_dot or (d > 0.9 and to.length() < 2.2 and best.is_empty()):
				best_dot = maxf(d, best_dot)
				best = {"do": "take", "cable": cable, "end": e}
	return best


func can_use(from: Vector3, dir: Vector3) -> bool:
	return not _aim(from, dir).is_empty()


func use_label() -> String:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return "USE"
	match String(_aim(cam.global_position, -cam.global_basis.z).get("do", "")):
		"plug", "start":
			return "PLUG IN"
		"take":
			return "UNPLUG"
		"drop":
			return "DROP"
	return "USE"


func try_use(from: Vector3, dir: Vector3) -> bool:
	var plan := _aim(from, dir)
	match String(plan.get("do", "")):
		"start":
			if not Vitals.debug and not _bag.take_selected():
				return false
			var cable := _new_cable()
			_plug(cable, 0, plan["dev"] as Dev, int(plan["socket"]))
			_take_up(cable, 1)
			var start := _end_point(cable, 0)
			cable["pts"] = PackedVector3Array([start, start])
			cable["old"] = PackedVector3Array([start, start])
			return true
		"plug":
			_plug(_carry, _carry_end, plan["dev"] as Dev, int(plan["socket"]))
			_carry = null
			_carry_end = -1
			return true
		"drop":
			drop()
			return true
		"take":
			_take_up(plan["cable"] as Line, int(plan["end"]))
			return true
	return false


# ------------------------------------------------------------------ cables

func _new_cable() -> Line:
	var node := MeshInstance3D.new()
	node.mesh = ArrayMesh.new()
	node.material_override = _rubber
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D.IDENTITY
	var plugs: Array = []
	for e in 2:
		var plug := part("plug_end")
		add_child(plug)
		plugs.append(plug)
	var cable := Line.new()
	cable.node = node
	cable.plugs = plugs
	cables.append(cable)
	return cable


func _plug(cable: Line, e: int, dev: Dev, socket: int) -> void:
	cable["ends"][e] = {"dev": dev, "socket": socket}
	dev["sockets"][socket]["cable"] = cable
	_lead_round(cable, e)
	_wake(cable)
	_tick = 0.0


## A CABLE DOES NOT GO THROUGH THE PART IT IS PLUGGED INTO. The moment an end
## goes into a socket, the cable's last stretch is in the wrong place (it ran to
## the hand, which may have been the other side of the part, and the socket may
## face away from where the cable comes from). So that stretch is laid again:
## straight out of the socket a little way, then ROUND the part's box by
## whichever way is shorter, to where the cable was already clear of it. From
## there on it is worked out as ever, and being outside the box to begin with it
## stays outside, pulling tight round the corners.
func _lead_round(cable: Line, e: int) -> void:
	var end: Dictionary = cable.ends[e]
	var dev := end.get("dev") as Dev
	if dev == null or cable.pts.size() < 5:
		return
	var seq := cable.pts.duplicate()
	if e == 1:
		seq.reverse()
	var frame := dev.node.global_transform
	var to_local := frame.affine_inverse()
	var box: Array = KINDS[dev.kind]["box"]
	var half := Vector2((box[0] as Vector3).x, (box[0] as Vector3).z) * 0.5 + Vector2(0.24, 0.24)
	var out_frame := _socket_world(dev, int(end["socket"]))
	var exit := out_frame.origin + out_frame.basis.x * PLUG_OUT
	var lead := exit + out_frame.basis.x * SEG
	# Where the cable is first well clear of the part.
	var j := seq.size() - 1
	for i in range(2, seq.size()):
		var l := to_local * seq[i]
		if absf(l.x) > half.x + 0.5 or absf(l.z) > half.y + 0.5:
			j = i
			break
	var a3 := to_local * seq[j]
	var l3 := to_local * lead
	var a := Vector2(a3.x, a3.z)
	var l := Vector2(l3.x, l3.z)
	var path: Array = [l]
	if _crosses(l, a, half):
		# Round by the corners, one way and the other; the shorter.
		var corners: Array = []
		for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			corners.append(c * (half + Vector2(0.1, 0.1)))
		var best: Array = []
		var best_len := 1e9
		for way: int in [1, -1]:
			var route: Array = [l]
			var from := l.angle()
			var sweep := fposmod((a.angle() - from) * float(way), TAU)
			var between: Array = []
			for c: Vector2 in corners:
				var at := fposmod((c.angle() - from) * float(way), TAU)
				if at < sweep:
					between.append([at, c])
			between.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
			for b: Array in between:
				route.append(b[1])
			var length := 0.0
			route.append(a)
			for i in route.size() - 1:
				length += (route[i] as Vector2).distance_to(route[i + 1])
			route.pop_back()
			if length < best_len:
				best_len = length
				best = route
		path = best
	# The new stretch, a point every SEG along it, falling evenly from the socket's
	# height to the cable's (the ground will take it from there).
	var line: Array = []
	for p2: Vector2 in path:
		line.append(frame * Vector3(p2.x, 0.0, p2.y))
	line.append(seq[j])
	var total := 0.0
	for i in line.size() - 1:
		total += Vector2((line[i] as Vector3).x - (line[i + 1] as Vector3).x, (line[i] as Vector3).z - (line[i + 1] as Vector3).z).length()
	var fresh := PackedVector3Array([exit])
	var count := maxi(int(ceil(total / SEG)), 1)
	for k in count:
		var want := total * float(k) / float(count)
		var gone := 0.0
		for i in line.size() - 1:
			var p0: Vector3 = line[i]
			var p1: Vector3 = line[i + 1]
			var step := Vector2(p0.x - p1.x, p0.z - p1.z).length()
			if want <= gone + step or i == line.size() - 2:
				var at := p0.lerp(p1, clampf((want - gone) / maxf(step, 1e-4), 0.0, 1.0))
				at.y = maxf(lerpf(lead.y, seq[j].y, want / maxf(total, 1e-4)), _ground(at) + THICK)
				fresh.append(at)
				break
			gone += step
	for i in range(j, seq.size()):
		fresh.append(seq[i])
	if e == 1:
		fresh.reverse()
	cable.pts = fresh
	cable.old = fresh.duplicate()


## Does the line from `a` to `b` pass through the rectangle of half-size `half`
## about the origin? (Both points being outside it.)
static func _crosses(a: Vector2, b: Vector2, half: Vector2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		if absf(d[axis]) < 1e-6:
			if absf(a[axis]) >= half[axis]:
				return false
			continue
		var near := (-half[axis] - a[axis]) / d[axis]
		var far := (half[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(near, far))
		t1 = minf(t1, maxf(near, far))
	return t0 < t1


func _unplug(cable: Line, e: int) -> void:
	var end: Dictionary = cable["ends"][e]
	if end.get("dev") != null:
		end["dev"]["sockets"][int(end["socket"])]["cable"] = null
	_tick = 0.0


## An end into the hand.
func _take_up(cable: Line, e: int) -> void:
	if carrying():
		drop()
	_unplug(cable, e)
	cable["ends"][e] = {"hand": true}
	_carry = cable
	_carry_end = e
	_wake(cable)


## The plug in hand put down: on what is looked at if that is near, else at the feet.
func drop() -> void:
	if not carrying():
		return
	_carry["ends"][_carry_end] = {"at": _drop_pose()}
	_wake(_carry)
	_carry = null
	_carry_end = -1


## Where the plug in hand would lie if it were put down now.
func _drop_pose() -> Transform3D:
	var at := (_carry["plugs"][_carry_end] as Node3D).global_transform
	var foot := at.origin
	if _explorer != null:
		foot = _explorer.global_position + Vector3(0, 0.3, 0) - _explorer.global_basis.z * 0.9
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var hit := _ray(cam.global_position, -cam.global_basis.z, 4.0)
		if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.5:
			foot = hit["position"]
	foot.y = maxf(foot.y, _ground(foot)) + 0.19 * SCALE
	# Lying on its side, the cable leaving it back toward the rest of the line.
	var pts: PackedVector3Array = _carry["pts"]
	var back := Vector3.FORWARD
	if pts.size() > 2:
		back = pts[2 if _carry_end == 0 else pts.size() - 3] - foot
	back.y = 0.0
	back = back.normalized() if back.length() > 0.01 else Vector3.FORWARD
	return Transform3D(Basis(back, Vector3.UP, back.cross(Vector3.UP)), foot)


## The whole cable back into the bag.
func coil(cable: Line) -> void:
	for e in 2:
		_unplug(cable, e)
	if cable == _carry:
		_carry = null
		_carry_end = -1
	(cable["node"] as Node).queue_free()
	for plug: Node in cable["plugs"]:
		plug.queue_free()
	cables.erase(cable)
	_stamp += 1
	if _bag != null and not Vitals.debug:
		_bag.add(CABLE, 1)


func _wake(cable: Line) -> void:
	_stamp += 1
	cable["live"] = true
	cable["still"] = 0.0
	cable["age"] = 0.0
	cable.reel = 15.0
	cable.reel_wait = 20
	cable.tight = 0


## Where an end's plug is, in the world.
func _end_frame(cable: Line, e: int) -> Transform3D:
	var end: Dictionary = cable["ends"][e]
	if end.get("dev") != null:
		return _socket_world(end["dev"], int(end["socket"]))
	if end.has("hand"):
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			# In the right hand, prongs forward, the cable out behind and down.
			var b := cam.global_basis
			return Transform3D(Basis(b.z, b.y, -b.x), cam.global_position + b.x * 0.4 - b.y * 0.34 - b.z * 0.85)
	return end.get("at", Transform3D.IDENTITY)


func _end_point(cable: Line, e: int) -> Vector3:
	var f := _end_frame(cable, e)
	return f.origin + f.basis.x * PLUG_OUT


## THE GROUND'S HEIGHT, KEPT. Asking the island for a height is dear (some 0.18 ms:
## it works the whole field out at that point) and a cable asks for every one of
## its points sixty times a second. So heights are asked for once at the corners
## of a 25 cm grid and kept (the island does not change), and a height anywhere
## is taken between the four corners round it.
const GRID := 0.25
var _heights := {}
var _rough := {}


func _corner(x: int, z: int) -> float:
	var key := Vector2i(x, z)
	var h: Variant = _heights.get(key)
	if h == null:
		if _heights.size() > 60000:
			_heights.clear()
		h = float(_world.call(&"height_at", Vector3(float(x) * GRID, 0.0, float(z) * GRID), -1e9))
		_heights[key] = h
	return h


func _ground(at: Vector3) -> float:
	if _world == null:
		return -1e9
	var fx := at.x / GRID
	var fz := at.z / GRID
	var x := int(floor(fx))
	var z := int(floor(fz))
	var tx := fx - float(x)
	var tz := fz - float(z)
	return lerpf(lerpf(_corner(x, z), _corner(x + 1, z), tx), lerpf(_corner(x, z + 1), _corner(x + 1, z + 1), tx), tz)


## The same, to the nearest 3 metres: for a hill between a panel and the sun.
func _ground_rough(at: Vector3) -> float:
	var key := Vector2i(int(round(at.x / 3.0)), int(round(at.z / 3.0)))
	var h: Variant = _rough.get(key)
	if h == null:
		if _rough.size() > 20000:
			_rough.clear()
		h = float(_world.call(&"height_at", Vector3(float(key.x) * 3.0, 0.0, float(key.y) * 3.0), -1e9))
		_rough[key] = h
	return h


## What a cable can lie on, hang over and be pulled round: everything solid there
## is (every layer: the ground's own collision, what is built, the parts, the
## truck, trunks and rocks where they have bodies), but not you.
func _solid(from: Vector3, to: Vector3) -> Dictionary:
	if _query == null:
		_query = PhysicsRayQueryParameters3D.new()
		_query.collision_mask = 0xFFFFFFFF
		_query.collide_with_areas = false
		_query.hit_back_faces = false
		_query.hit_from_inside = false
	_query.from = from
	_query.to = to
	_query.exclude = [(_explorer as CollisionObject3D).get_rid()] if _explorer is CollisionObject3D else []
	return get_world_3d().direct_space_state.intersect_ray(_query)


const CELL := 0.6


## THE OTHER CABLES, as a cable being worked out meets them: every length of every
## cable that has set, filed by the 60 cm cells it passes through. Made again only
## when a cable sets, wakes or goes.
func _others(but: Line) -> Dictionary:
	if _other_of == but and _other_stamp == _stamp:
		return _other
	_other = {}
	_other_of = but
	_other_stamp = _stamp
	# (Each filed a little wider than it is: it is asked for by the middle of a
	# length of the other cable, whose ends reach half a length further.)
	var reach := Vector3.ONE * (THICK * 2.0 + SEG * 0.5)
	for cable: Line in cables:
		if cable == but or cable.live:
			continue
		var pts := cable.pts
		for i in pts.size() - 1:
			var lo := ((pts[i].min(pts[i + 1]) - reach) / CELL).floor()
			var hi := ((pts[i].max(pts[i + 1]) + reach) / CELL).floor()
			for x in range(int(lo.x), int(hi.x) + 1):
				for y in range(int(lo.y), int(hi.y) + 1):
					for z in range(int(lo.z), int(hi.z) + 1):
						var key := Vector3i(x, y, z)
						var filed: PackedVector3Array = _other.get(key, PackedVector3Array())
						filed.append(pts[i])
						filed.append(pts[i + 1])
						_other[key] = filed
	return _other


## A length of cable (from `p` to `q`) kept off the other cables: how its two ends
## must move to be out of any it is in, and that mostly upward, so the one that
## comes later lies over the one that was there.
func _off_cables(p: Vector3, q: Vector3, others: Dictionary) -> Vector3:
	var lengths: Variant = others.get(Vector3i(((p + q) * 0.5 / CELL).floor()))
	if lengths == null:
		return Vector3.ZERO
	var list: PackedVector3Array = lengths
	var move := Vector3.ZERO
	for k in range(0, list.size(), 2):
		var near := Geometry3D.get_closest_points_between_segments(p + move, q + move, list[k], list[k + 1])
		var away := near[0] - near[1]
		var d := away.length()
		if d < THICK * 2.0:
			away = (away / d if d > 1e-4 else Vector3.UP) + Vector3.UP * 0.6
			move += away.normalized() * (THICK * 2.0 - d)
	return move


## The cable worked out for one step: a string of points each a fixed way from the
## next, falling; lying on the ground and on whatever is solid, bent round what is
## in its way, over the cables already there; its two ends where its plugs are.
func _step_cable(cable: Line, dt: float) -> float:
	var pts: PackedVector3Array = cable["pts"]
	var old: PackedVector3Array = cable["old"]
	var a := _end_point(cable, 0)
	var b := _end_point(cable, 1)
	var held := cable == _carry
	var n := pts.size()
	# PAID OUT AND TAKEN IN at the end in hand, by how the cable itself is doing and
	# not by how far apart its ends are (it may be round a corner): more when it is
	# pulled tight, less when what is nearest the hand has gone slack.
	if held:
		var total := 0.0
		for i in n - 1:
			total += pts[i].distance_to(pts[i + 1])
		var at_end := _carry_end == 1
		var tight := total > float(n - 1) * SEG * 1.025
		if n < 5 or (tight and float(n) * SEG < cable_most):
			for k in (3 if n >= 5 else 5 - n):
				if at_end:
					pts.append(b)
					old.append(b)
				else:
					pts.insert(0, a)
					old.insert(0, a)
		elif tight and total > float(n - 1) * SEG * 1.1:
			# No more cable, and it is being pulled: the plug comes out of the hand.
			cable["pts"] = pts
			cable["old"] = old
			drop()
			return 1.0
		elif n > 12:
			var near := pts[n - 1].distance_to(pts[n - 8]) if at_end else pts[0].distance_to(pts[7])
			if near < 7.0 * SEG * 0.72:
				if at_end:
					pts.remove_at(n - 1)
					old.remove_at(n - 1)
				else:
					pts.remove_at(0)
					old.remove_at(0)
		n = pts.size()
	if n < 2:
		return 0.0
	var was := pts.duplicate()
	var start := pts.duplicate()
	for i in range(1, n - 1):
		var p := pts[i]
		# (Out of the hand it is let come to rest quickly.)
		var v := (p - old[i]) * (0.985 if held else 0.94)
		old[i] = p
		p += v + Vector3(0, -9.8 * dt * dt, 0)
		pts[i] = p
	# Where each end leaves its plug it goes straight out a little way first.
	var fa := _end_frame(cable, 0).basis.x
	var fb := _end_frame(cable, 1).basis.x
	var stiff := n > 5
	var others := _others(cable)
	var floor_at := PackedFloat32Array()
	floor_at.resize(n)
	var touching := PackedInt32Array()
	# (What lies on something drags on it; less while the cable is taking itself in.)
	var drag := 0.2 if cable.reel > 0.0 and not held else 0.55
	for round_i in 2:
		for pass_i in (8 if round_i == 0 else 3):
			pts[0] = a
			pts[n - 1] = b
			if stiff:
				pts[1] = a + fa * SEG
				pts[n - 2] = b + fb * SEG
			for i in n - 1:
				var d := pts[i + 1] - pts[i]
				var l := d.length()
				if l < 1e-5:
					continue
				var fix := d * ((l - SEG) / l * 0.5)
				pts[i] += fix
				pts[i + 1] -= fix
		pts[0] = a
		pts[n - 1] = b
		var first := 2 if stiff else 1
		var last := n - 3 if stiff else n - 2
		if round_i == 0:
			# WHAT IS SOLID. A point that has gone into something on its way from where
			# it was is put back on its face...
			for i in range(1, n - 1):
				floor_at[i] = _ground(pts[i]) + THICK
			for i in range(first, last + 1):
				# (What is going under the ground anyway is the ground's to deal with.)
				if pts[i].y < floor_at[i] or was[i].distance_squared_to(pts[i]) < 1e-7:
					continue
				var hit := _solid(was[i], pts[i])
				if not hit.is_empty():
					var on: Vector3 = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * THICK
					pts[i] = on
					old[i] = old[i].lerp(on, drag)
					touching.append(i)
					was[i] = on
		else:
			# (What was put back on a face and has been pulled into it again by its
			# neighbours since: back on the face.)
			for i in touching:
				var hit := _solid(was[i], pts[i])
				if not hit.is_empty():
					pts[i] = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * THICK
		# The other cables, and the ground: nothing of it goes under, and what lies
		# on it drags (and what is barely moving on it does not move at all).
		if not others.is_empty():
			for i in range(first - 1, last + 1):
				var move := _off_cables(pts[i], pts[i + 1], others)
				if move != Vector3.ZERO:
					if i >= first:
						pts[i] += move
					if i + 1 <= last:
						pts[i + 1] += move
		for i in range(1, n - 1):
			var p := pts[i]
			var g := floor_at[i]
			if p.y < g:
				p.y = g
				if round_i == 1 and cable.reel <= 0.0 and Vector2(p.x - was[i].x, p.z - was[i].z).length_squared() < 0.000012:
					p.x = was[i].x
					p.z = was[i].z
				var before := old[i]
				old[i] = Vector3(lerpf(before.x, p.x, drag), p.y, lerpf(before.z, p.z, drag))
			pts[i] = p
	# NO LENGTH OF IT MAY HAVE SOMETHING BETWEEN ITS TWO ENDS (a corner, an edge, a
	# post: its points either side and the thing in the middle). A length that
	# would is held where it was a step ago, both ends, stopped. That is what makes
	# a cable catch on an edge and pull tight round it instead of cutting through.
	# (Twice over, since holding one length back can put its neighbour across.)
	var lo := 1 if stiff else 0
	var hi := n - 2 if stiff else n - 1
	for sweep in 2:
		var held_back := false
		for i in range(lo, hi):
			var hit := _solid(pts[i], pts[i + 1])
			if hit.is_empty():
				continue
			# (Not the ground: a cable lying on it is kept up by the island's own
			# height, which the ground's coarser collision can stand a little proud of.)
			if _world != null and hit["collider"] is Node and _world.is_ancestor_of(hit["collider"] as Node):
				continue
			held_back = true
			for k: int in [i, i + 1]:
				if k > lo and k < hi:
					pts[k] = start[k]
					old[k] = start[k]
		if not held_back:
			break
	cable["pts"] = pts
	cable["old"] = old
	return 0.0


## The cable's mesh from its points: a tube.
func _draw_cable(cable: Line) -> void:
	var pts: PackedVector3Array = cable["pts"]
	var mesh := (cable["node"] as MeshInstance3D).mesh as ArrayMesh
	mesh.clear_surfaces()
	var n := pts.size()
	if n < 2:
		return
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	verts.resize(n * SIDES)
	normals.resize(n * SIDES)
	var side := Vector3.UP
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)])
		t = t.normalized() if t.length() > 1e-5 else Vector3.RIGHT
		# (The ring's frame carried along from the last one, so the tube does not twist.)
		side = (side - t * side.dot(t))
		side = side.normalized() if side.length() > 1e-3 else t.cross(Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.FORWARD).normalized()
		var other := t.cross(side)
		for s in SIDES:
			var ang := TAU * float(s) / float(SIDES)
			var out := side * cos(ang) + other * sin(ang)
			verts[i * SIDES + s] = pts[i] + out * THICK
			normals[i * SIDES + s] = out
	for i in n - 1:
		for s in SIDES:
			var a0 := i * SIDES + s
			var a1 := i * SIDES + (s + 1) % SIDES
			var b0 := a0 + SIDES
			var b1 := a1 + SIDES
			indices.append_array([a0, b0, a1, a1, b0, b1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for e in 2:
		(cable["plugs"][e] as Node3D).global_transform = _end_frame(cable, e).scaled_local(Vector3.ONE * SCALE)
	var box := AABB(pts[0], Vector3.ZERO)
	for p: Vector3 in pts:
		box = box.expand(p)
	cable.box = box


func _run_cables(delta: float) -> void:
	_step_left = minf(_step_left + delta, 0.1)
	var steps := 0
	while _step_left >= 1.0 / 60.0:
		_step_left -= 1.0 / 60.0
		steps += 1
	for cable: Line in cables.duplicate():
		if not bool(cable["live"]):
			continue
		for s in steps:
			_step_cable(cable, 1.0 / 60.0)
			if not cables.has(cable):
				break
		if not cables.has(cable):
			continue
		if cable != _carry and steps > 0 and cable.reel > 0.0:
			_take_in(cable, steps)
		_draw_cable(cable)
		if cable == _carry or steps == 0:
			continue
		# OUT OF THE HAND: once it has lain still a moment (or been long enough about
		# it), it SETS: no more working out, the mesh as it is.
		var dt := float(steps) / 60.0
		# (Still: nowhere has it gone four centimetres from where it was when last
		# marked. A cable lying on things is never quite at rest step to step.)
		if cable.reel > 0.0:
			continue                      # (still taking its slack in: not yet to be set)
		cable["age"] = float(cable["age"]) + dt
		cable["still"] = float(cable["still"]) + dt
		var far := cable.mark.size() != cable.pts.size()
		if not far:
			for i in cable.pts.size():
				if cable.pts[i].distance_squared_to(cable.mark[i]) > 0.0016:
					far = true
					break
		if far:
			cable.mark = cable.pts.duplicate()
			cable["still"] = 0.0
		if float(cable["still"]) > 0.7 or float(cable["age"]) > 6.0:
			cable["live"] = false
			_stamp += 1
			cable["old"] = (cable["pts"] as PackedVector3Array).duplicate()


## A CABLE OUT OF THE HAND TAKES ITS OWN SLACK IN. What was paid out walking about
## is more than the run needs: loops on the ground, a long way round. So while it
## settles it is shortened, a point at a time (the most folded place first), and
## the rest pulls up after it; when taking one more out leaves it pulled tight
## (round whatever it lies against) and it stays tight, that is the length it
## needs, and a little is given back so that it lies easy and not like a wire.
func _take_in(cable: Line, steps: int) -> void:
	cable.reel -= float(steps) / 60.0
	cable.reel_wait -= steps
	var n := cable.pts.size()
	if n <= 7:
		cable.reel = 0.0
	if cable.reel <= 0.0 or cable.reel_wait > 0:
		return
	var total := 0.0
	for i in n - 1:
		total += cable.pts[i].distance_to(cable.pts[i + 1])
	# (One point out of a taut cable leaves it a whole length short: half of that
	# is the line between slack that has been taken up and a cable with none.)
	if total > float(n - 1) * SEG * (1.0 + 0.5 / float(n - 1)):
		cable.tight += steps
		if cable.tight > 80:
			var give := 2 + int(float(n) * 0.05)
			var mid := n / 2
			for k in give:
				cable.pts.insert(mid, cable.pts[mid])
				cable.old.insert(mid, cable.old[mid])
			cable.reel = 0.0
			cable.age = 0.0
		return
	cable.tight = 0
	var at := -1
	var least := 1e9
	for i in range(3, n - 3):
		var d := cable.pts[i - 1].distance_squared_to(cable.pts[i + 1])
		if d < least:
			least = d
			at = i
	if at < 0:
		cable.reel = 0.0
		return
	cable.pts.remove_at(at)
	cable.old.remove_at(at)
	cable.reel_wait = 3


## The cable under the eye (some length of it within a hand's breadth of where
## the eye is pointed, in reach), or null.
func cable_at(from: Vector3, dir: Vector3) -> Line:
	var to := from + dir.normalized() * (plug_reach + 1.5)
	var best: Line = null
	var nearest := 0.2
	for cable: Line in cables:
		if cable == _carry or not cable.box.grow(0.3).intersects_segment(from, to):
			continue
		for i in cable.pts.size() - 1:
			var near := Geometry3D.get_closest_points_between_segments(from, to, cable.pts[i], cable.pts[i + 1])
			var d := near[0].distance_to(near[1])
			if d < nearest:
				nearest = d
				best = cable
	return best


# ------------------------------------------------------------------ the circuits

func _daylight() -> float:
	return float(_enviro.call(&"daylight")) if _enviro != null else 1.0


func _night_seconds() -> float:
	var day_minutes := float(_enviro.get("day_minutes")) if _enviro != null else 36.0
	return maxf(day_minutes, 1.0) * 60.0 * 0.45


func capacity() -> float:
	return lamp_draw * _night_seconds() * battery_nights


func _circuits(dt: float) -> void:
	# Which parts are joined: each cable with both ends in sockets joins two.
	for i in devices.size():
		(devices[i] as Dev).net = i
	var changed := true
	while changed:
		changed = false
		for cable: Line in cables:
			var d0 := cable.ends[0].get("dev") as Dev
			var d1 := cable.ends[1].get("dev") as Dev
			if d0 == null or d1 == null or d0.net == d1.net:
				continue
			var low := mini(d0.net, d1.net)
			d0.net = low
			d1.net = low
			changed = true
	var nets := {}
	_nets.clear()
	for dev: Dev in devices:
		if not nets.has(dev["net"]):
			nets[dev["net"]] = []
		(nets[dev["net"]] as Array).append(dev)
	var sun := _daylight()
	var dark := sun < 0.35
	var full := capacity()
	for key in nets:
		var made := 0.0
		var wanted := 0.0
		var stored := 0.0
		var batteries: Array = []
		var lamps: Array = []
		var turrets: Array = []
		var panels := 0
		for dev: Dev in nets[key]:
			match String(dev["kind"]):
				"solar_panel":
					panels += 1
					made += solar_power * sun * dev.sun
					dev.flow = solar_power * sun * dev.sun
					dev["state"] = "no sun" if sun <= 0.02 else ("%.1f kW%s" % [solar_power * sun * dev.sun,
							"" if dev.sun > 0.99 else ("   ·   all in shade" if dev.sun < 0.01 else "   ·   %d%% in shade" % int(round((1.0 - dev.sun) * 100.0)))])
				"battery":
					dev["charge"] = clampf(float(dev["charge"]), 0.0, full)
					batteries.append(dev)
					stored += float(dev["charge"])
				"light_pole":
					lamps.append(dev)
					if dark:
						wanted += lamp_draw
				"laser_ciws":
					turrets.append(dev)
					wanted += ciws_draw
				"junction":
					dev["state"] = "%d of %d in use" % [_in_use(dev), dev.sockets.size()]
		var can := made + stored / maxf(dt, 1e-4)
		var share := clampf(can / wanted, 0.0, 1.0) if wanted > 0.0 else 0.0
		var flow := (made - wanted * share) * dt          # into the batteries (out of them, if under 0)
		for b: Dev in batteries:
			b.flow = 0.0
		_nets[key] = {"made": made, "made_max": solar_power * float(panels), "wanted": wanted, "served": wanted * share,
			"stored": stored, "room": full * float(batteries.size()), "parts": (nets[key] as Array).size()}
		if not batteries.is_empty():
			# Shared between them, as each has room (or has any).
			for round_i in 3:
				var open: Array = []
				for b: Dev in batteries:
					if (flow > 0.0 and float(b["charge"]) < full) or (flow < 0.0 and float(b["charge"]) > 0.0):
						open.append(b)
				if open.is_empty() or absf(flow) < 1e-6:
					break
				var each := flow / float(open.size())
				for b: Dev in open:
					var to := clampf(float(b["charge"]) + each, 0.0, full)
					flow -= to - float(b["charge"])
					b.flow -= (to - b.charge) / maxf(dt, 1e-4)
					b["charge"] = to
			for b: Dev in batteries:
				var rate := made - wanted * share
				b["state"] = "%d%%%s" % [int(round(float(b["charge"]) / full * 100.0)),
						"  charging" if rate > 0.01 and float(b["charge"]) < full else ("  in use" if rate < -0.01 else "")]
		for turret: Dev in turrets:
			turret.flow = -ciws_draw * share
			turret.lit = share
			turret.state = "armed" if share > 0.99 else ("short of power" if share > 0.01 else "no power")
		for lamp: Dev in lamps:
			lamp.flow = -lamp_draw * share if dark else 0.0
			lamp["lit"] = share if dark else 0.0
			lamp["state"] = ("lit" if share > 0.99 else ("dim: short of power" if share > 0.01 else "no power")) if dark \
					else ("waiting for dark" if (made > 0.0 or stored > 0.0) else "no power")


func _in_use(dev: Dev) -> int:
	var n := 0
	for s: Dictionary in dev["sockets"]:
		if s["cable"] != null:
			n += 1
	return n


func _show_power(delta: float) -> void:
	var sun_dir: Vector3 = _enviro.get("sun_dir") if _enviro != null else Vector3.UP
	var sun := _daylight()
	for dev: Dev in devices:
		if dev.lamp != null:
			var lamp := dev["lamp"] as OmniLight3D
			var to := float(dev["lit"]) * 10.0
			lamp.light_energy = move_toward(lamp.light_energy, to, delta * 20.0)
			lamp.visible = lamp.light_energy > 0.01
			_set_glow(dev, lamp.light_energy > 0.5)
		elif dev.turn != null:
			# Armed, the head sweeps slowly round, looking; without power it stops.
			if dev.lit > 0.99:
				dev.turn.rotation.y = wrapf(dev.turn.rotation.y + delta * 0.35, -PI, PI)
		elif dev.tilt != null:
			# The shaft turned to where the sun stands round the sky, the panel tilted
			# over toward it (as far as the actuator goes); flat by night, the shaft
			# left where it was.
			var lean := 0.0
			if sun > 0.05:
				var local := (dev.node.global_basis.inverse() * sun_dir).normalized()
				if Vector2(local.x, local.z).length() > 0.05:
					dev.shaft.rotation.y = lerp_angle(dev.shaft.rotation.y, atan2(-local.z, local.x), clampf(delta * 0.5, 0.0, 1.0))
				lean = minf(acos(clampf(local.y, -1.0, 1.0)), deg_to_rad(58.0))
			# (The panel pitches ABOUT THE ACTUATOR'S OWN AXLE: the actuator is a
			# cylinder lying along the part's Z, and that is the hinge. Pitched about
			# Z, the panel's face leans toward the shaft's +X, which is what the shaft
			# turns to the sun.)
			dev.tilt.rotation.z = lerp_angle(dev.tilt.rotation.z, -lean, clampf(delta * 0.5, 0.0, 1.0))


## HOW MUCH OF A PANEL THE SUN REACHES, 0..1, for one standing at `frame` (its
## foot): five places on the panel (its middle and toward its four corners), and
## from each a line to the sun, cut off by a hill (the island's own height, looked
## at nine places along the line, from heights kept to the nearest three metres), by anything solid (one ray), or by a tree's crown
## (Flora.tree_shade). Fifteen-odd lookups a panel, asked once every few seconds.
func sun_share(frame: Transform3D) -> float:
	var sun_dir: Vector3 = _enviro.get("sun_dir") if _enviro != null else Vector3.UP
	if sun_dir.y <= 0.02:
		return 0.0
	var flora := get_node_or_null(^"../Flora")
	var lit := 0
	for off: Vector3 in [Vector3.ZERO, Vector3(2.2, 0, 1.4), Vector3(-2.2, 0, 1.4), Vector3(2.2, 0, -1.4), Vector3(-2.2, 0, -1.4)]:
		var from := frame * ((Vector3(0, 3.6, 0) + off) * SCALE)
		var dark := false
		if _world != null:
			for far: float in [5.0, 10.0, 16.0, 24.0, 34.0, 48.0, 66.0, 90.0, 120.0]:
				var p := from + sun_dir * far
				# (A metre's grace: the heights are to the nearest three metres along.)
				if _ground_rough(p) > p.y + 1.0:
					dark = true
					break
		if not dark:
			var hit := _solid(from, from + sun_dir * 60.0)
			# (The ground has been looked at already; its collision is not everywhere.)
			dark = not hit.is_empty() and not (_world != null and hit["collider"] is Node and _world.is_ancestor_of(hit["collider"] as Node))
		if not dark and flora != null and flora.has_method(&"tree_shade"):
			dark = bool(flora.call(&"tree_shade", from, sun_dir))
		if not dark:
			lit += 1
	return float(lit) / 5.0


## One panel's share of sun looked at again, in turn: each every few seconds.
func _look_at_sun(delta: float) -> void:
	_sun_wait -= delta
	if _sun_wait > 0.0 or devices.is_empty():
		return
	_sun_wait = 0.35
	for tries in devices.size():
		_sun_turn = (_sun_turn + 1) % devices.size()
		var dev: Dev = devices[_sun_turn]
		if dev.kind == "solar_panel":
			dev.sun = sun_share(dev.node.global_transform)
			return


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	if UniTruck.driving and carrying():
		drop()
	_run_cables(delta)
	_tick -= delta
	if _tick <= 0.0:
		_circuits(0.5)
		_tick = 0.5
	_show_power(delta)
	_look_at_sun(delta)
	_place()
	_say()
	var metered := _metered()
	if metered != _meter_dev or metered != null:
		_meter_dev = metered
		_meters.queue_redraw()


## The part in hand: shown where it would go, and set down on the use button.
func _place() -> void:
	var item := holding()
	var cam := get_viewport().get_camera_3d()
	if item == "" or cam == null or _menus():
		if _ghost != null:
			_ghost.visible = false
		_plan = {}
		return
	if _ghost == null or _ghost_of != item:
		if _ghost != null:
			_ghost.queue_free()
		_ghost = model(item, true)
		_ghost_of = item
		add_child(_ghost)
	_plan = aim(item, cam.global_position, -cam.global_basis.z)
	_ghost.visible = not _plan.is_empty()
	if _plan.is_empty():
		return
	_ghost.global_transform = _plan["at"]
	for mi in _ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _ghost_ok if bool(_plan["free"]) else _ghost_no
	if not Input.is_action_just_pressed(&"wv_attack") or not bool(_plan["free"]):
		return
	var hand := get_node_or_null(^"../SwordPlay")
	if hand != null and not bool(hand.call(&"_mouse_ready")):
		return
	if Vitals.debug or _bag.take_selected():
		set_down(item, _plan["at"])


## Where a part would go: {} if nowhere, else "at" and "free".
func aim(kind: String, from: Vector3, dir: Vector3) -> Dictionary:
	var hit := _ray(from, dir, reach)
	if hit.is_empty():
		return {}
	var at: Vector3 = hit["position"]
	var level: bool = (hit["normal"] as Vector3).y > 0.8
	var clear := _device_of(hit["collider"]) == null
	var wide := maxf((KINDS[kind]["box"][0] as Vector3).x, (KINDS[kind]["box"][0] as Vector3).z)
	for dev: Dev in devices:
		var other: Vector3 = (KINDS[dev["kind"]]["box"][0] as Vector3)
		if ((dev["node"] as Node3D).global_position - at).length() < (wide + maxf(other.x, other.z)) * 0.5 + 0.3:
			clear = false
	var facing := atan2(-dir.x, -dir.z) + float(_turns) * deg_to_rad(15.0)
	return {"at": Transform3D(Basis(Vector3.UP, facing), at), "free": level and clear}


func _say() -> void:
	var cam := get_viewport().get_camera_3d()
	var text := ""
	if cam != null and not _menus():
		var from := cam.global_position
		var dir := -cam.global_basis.z
		var plan := _aim(from, dir)
		match String(plan.get("do", "")):
			"start", "plug":
				text = "PLUG INTO THE %s" % String(KINDS[plan["dev"]["kind"]]["name"])
			"take":
				text = "TAKE THE PLUG   ·   RIGHT CLICK: TAKE THE CABLE UP"
			"drop":
				text = "PUT THE PLUG DOWN   ·   TURN: COIL THE CABLE UP"
		# THE GHOST OF THE PLUG, where using would put it: in the socket looked at,
		# or on the ground.
		match String(plan.get("do", "")):
			"start", "plug":
				_show_ghost_plug(_socket_world(plan["dev"] as Dev, int(plan["socket"])))
			"drop":
				_show_ghost_plug(_drop_pose())
			_:
				_show_ghost_plug(Transform3D.IDENTITY, false)
		if text == "" or String(plan.get("do", "")) in ["start", "plug"]:
			var hit := _ray(from, dir, plug_reach + 4.0)
			var dev: Dev = _device_of(hit["collider"]) if not hit.is_empty() else null
			if dev != null and String(dev["state"]) != "":
				var about := "%s: %s" % [String(KINDS[dev["kind"]]["name"]), String(dev["state"])]
				text = about if text == "" else "%s   ·   %s" % [text, about]
	if text == "" and cam != null and not _menus() and not carrying() and holding() == "" \
			and cable_at(cam.global_position, -cam.global_basis.z) != null:
		text = "RIGHT CLICK: TAKE THE CABLE UP"
	# A panel in hand: how much sun there is where it would stand.
	if text == "" and holding() == "solar_panel" and not _plan.is_empty() and bool(_plan["free"]):
		_ghost_sun_wait -= get_process_delta_time()
		if _ghost_sun_wait <= 0.0:
			_ghost_sun_wait = 0.3
			_ghost_sun = sun_share(_plan["at"])
		text = "NO SUN NOW" if _daylight() <= 0.02 else "SOLAR EFFICIENCY: %d%%" % int(round(_ghost_sun * 100.0))
	if cam == null or _menus():
		_show_ghost_plug(Transform3D.IDENTITY, false)
	_hint.text = text
	_hint.visible = text != ""


func _show_ghost_plug(at: Transform3D, shown := true) -> void:
	if not shown:
		if _plug_ghost != null:
			_plug_ghost.visible = false
		return
	if _plug_ghost == null:
		_plug_ghost = MeshInstance3D.new()
		_plug_ghost.mesh = PowerKit.lods("plug_end")[0]
		_plug_ghost.material_override = _ghost_ok
		_plug_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_plug_ghost)
	_plug_ghost.visible = true
	_plug_ghost.global_transform = at.scaled_local(Vector3.ONE * SCALE)


# ------------------------------------------------------------------ the meters

## THE METERS: within a few steps of a part (the one looked at, else the nearest),
## a small panel at the side of the screen. What THIS PART is doing (a panel's
## supply against the most it can make, a light's or a turret's load against what
## it wants, a battery's charge and whether it is filling or emptying) and what
## its whole CIRCUIT is doing: supply, load (what is served of what is wanted)
## and what is stored.
func _metered() -> Dev:
	if _explorer == null or _menus() or devices.is_empty():
		return null
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var hit := _ray(cam.global_position, -cam.global_basis.z, meter_reach + 3.0)
		if not hit.is_empty():
			var looked := _device_of(hit["collider"])
			if looked != null:
				return looked
	var best: Dev = null
	var nearest := meter_reach
	for dev: Dev in devices:
		var d := Vector2(dev.node.global_position.x - _explorer.global_position.x, dev.node.global_position.z - _explorer.global_position.z).length()
		if d < nearest and absf(dev.node.global_position.y - _explorer.global_position.y) < 6.0:
			nearest = d
			best = dev
	return best


func _draw_meters() -> void:
	var dev := _meter_dev
	if dev == null or not devices.has(dev):
		return
	var k := UiFit.scale(_meters.size)
	var font := _hint.get_theme_font(&"font")
	var info: Dictionary = _nets.get(dev.net, {})
	var w := 330.0 * k
	var rows: Array = []         # [label, text, share 0..1 or -1 for none, colour]
	var green := Color(0.45, 0.85, 0.5)
	var amber := Color(1.0, 0.72, 0.3)
	var blue := Color(0.45, 0.75, 1.0)
	var red := Color(1.0, 0.42, 0.38)
	match dev.kind:
		"solar_panel":
			rows.append(["SUPPLY", "%.1f of %.1f kW" % [dev.flow, solar_power], dev.flow / solar_power, green])
			rows.append(["IN SUN", "%d%%" % int(round(dev.sun * 100.0)), dev.sun, green])
		"battery":
			rows.append(["CHARGE", "%d%%" % int(round(dev.charge / capacity() * 100.0)), dev.charge / capacity(), blue])
			rows.append(["GIVING" if dev.flow > 0.005 else ("TAKING" if dev.flow < -0.005 else "IDLE"), "%.1f kW" % absf(dev.flow), -1.0, blue])
		"light_pole", "laser_ciws":
			var want := lamp_draw if dev.kind == "light_pole" else ciws_draw
			rows.append(["LOAD", "%.1f of %.1f kW" % [-dev.flow, want], -dev.flow / want, amber if -dev.flow > want * 0.99 or dev.flow == 0.0 else red])
			rows.append(["STATE", dev.state.to_upper(), -1.0, amber])
		"junction":
			rows.append(["PORTS", "%d of %d in use" % [_in_use(dev), dev.sockets.size()], float(_in_use(dev)) / float(dev.sockets.size()), blue])
	var system: Array = []
	if not info.is_empty():
		system.append(["SUPPLY", "%.1f of %.1f kW" % [info["made"], info["made_max"]], float(info["made"]) / maxf(float(info["made_max"]), 0.001) if float(info["made_max"]) > 0.0 else 0.0, green])
		var short: bool = float(info["served"]) < float(info["wanted"]) - 0.01
		system.append(["LOAD", "%.1f of %.1f kW" % [info["served"], info["wanted"]], float(info["served"]) / maxf(float(info["wanted"]), 0.001) if float(info["wanted"]) > 0.0 else 0.0, red if short else amber])
		if float(info["room"]) > 0.0:
			system.append(["STORED", "%d%%" % int(round(float(info["stored"]) / float(info["room"]) * 100.0)), float(info["stored"]) / float(info["room"]), blue])
		else:
			system.append(["STORED", "NO BATTERY", -1.0, blue])
	var row_h := 40.0 * k
	var tall := (58.0 + float(rows.size()) * 40.0 + 44.0 + float(system.size()) * 40.0 + 14.0) * k
	var edge := UiFit.insets(_meters.size)
	var at := Vector2(_meters.size.x - edge.z - 24.0 * k - w, (_meters.size.y - tall) * 0.5)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.075, 0.085, 0.1, 0.86)
	back.set_corner_radius_all(int(18.0 * k))
	back.set_border_width_all(maxi(1, int(1.5 * k)))
	back.border_color = Color(1, 1, 1, 0.14)
	back.anti_aliasing = true
	_meters.draw_style_box(back, Rect2(at, Vector2(w, tall)))
	var ink := Color(0.93, 0.95, 0.97)
	_meters.draw_string(font, at + Vector2(18.0, 36.0) * k, String(KINDS[dev.kind]["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * k), ink)
	var y := at.y + 58.0 * k
	for group: Array in [rows, system]:
		if group == system:
			_meters.draw_string(font, Vector2(at.x + 18.0 * k, y + 26.0 * k), "CIRCUIT   ·   %d PARTS" % int(info.get("parts", 1)),
					HORIZONTAL_ALIGNMENT_LEFT, -1, int(17.0 * k), Color(ink.r, ink.g, ink.b, 0.55))
			y += 44.0 * k
		for row: Array in group:
			_meters.draw_string(font, Vector2(at.x + 18.0 * k, y + 15.0 * k), String(row[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(ink.r, ink.g, ink.b, 0.6))
			var text := String(row[1])
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17.0 * k)).x
			_meters.draw_string(font, Vector2(at.x + w - 18.0 * k - tw, y + 15.0 * k), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17.0 * k), ink)
			if float(row[2]) >= 0.0:
				var bar := Rect2(Vector2(at.x + 18.0 * k, y + 22.0 * k), Vector2(w - 36.0 * k, 9.0 * k))
				var track := StyleBoxFlat.new()
				track.bg_color = Color(1, 1, 1, 0.1)
				track.set_corner_radius_all(int(4.5 * k))
				track.anti_aliasing = true
				_meters.draw_style_box(track, bar)
				var share := clampf(float(row[2]), 0.0, 1.0)
				if share > 0.01:
					var fill := StyleBoxFlat.new()
					fill.bg_color = row[3]
					fill.set_corner_radius_all(int(4.5 * k))
					fill.anti_aliasing = true
					_meters.draw_style_box(fill, Rect2(bar.position, Vector2(maxf(bar.size.x * share, 9.0 * k), bar.size.y)))
			y += row_h


# ------------------------------------------------------------------ saving

func saved() -> Dictionary:
	var parts: Array = []
	for dev: Dev in devices:
		parts.append({"kind": dev["kind"], "at": (dev["node"] as Node3D).global_transform, "charge": dev["charge"]})
	var lines: Array = []
	for cable: Line in cables:
		var ends: Array = []
		for e in 2:
			var end: Dictionary = cable["ends"][e]
			if end.get("dev") != null:
				ends.append({"dev": devices.find(end["dev"]), "socket": end["socket"]})
			else:
				# (An end in hand is saved lying where it is.)
				ends.append({"at": _end_frame(cable, e)})
		lines.append({"ends": ends, "pts": (cable["pts"] as PackedVector3Array).duplicate()})
	return {"parts": parts, "cables": lines}


func restore(data: Dictionary) -> void:
	_carry = null
	_carry_end = -1
	for cable: Line in cables:
		(cable["node"] as Node).queue_free()
		for plug: Node in cable["plugs"]:
			plug.queue_free()
	cables.clear()
	for dev: Dev in devices:
		(dev["node"] as Node).queue_free()
	devices.clear()
	for p: Dictionary in data.get("parts", []):
		set_down(String(p["kind"]), p["at"], float(p.get("charge", 0.0)))
	for line: Dictionary in data.get("cables", []):
		var cable := _new_cable()
		for e in 2:
			var end: Dictionary = line["ends"][e]
			if end.has("dev") and int(end["dev"]) >= 0 and int(end["dev"]) < devices.size():
				_plug(cable, e, devices[int(end["dev"])], int(end["socket"]))
			else:
				cable["ends"][e] = {"at": end.get("at", Transform3D.IDENTITY)}
		cable["pts"] = (line["pts"] as PackedVector3Array).duplicate()
		cable["old"] = (line["pts"] as PackedVector3Array).duplicate()
		# (As it lay: drawn once, and set.)
		_draw_cable(cable)
		cable["live"] = false
	_stamp += 1
	_tick = 0.0
