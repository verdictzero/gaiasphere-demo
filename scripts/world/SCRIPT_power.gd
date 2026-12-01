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
#   fusion reactor  makes a great deal of power when it is SWITCHED ON (look at
#                 it and use it; the switch is shown at the left of the screen).
#                 It must be COOLED: water must reach it by hose, from a pump
#                 that is running or from a tank with water in it (which it
#                 uses up). Switched on without, it heats: it glows from its
#                 foot up, dull red to white, and when it is hot enough IT
#                 EXPLODES (SCRIPT_blast.gd): a mushroom cloud, parts thrown,
#                 the wood round it set alight, anything built near it gone.
#
# AND WATER, which is plumbed the same way with its own parts and its own lines:
#
#   water pump     stood HALF UNDER WATER and given power, pushes water out of
#                  its outlet. With no hose on the outlet it just shoots it out.
#   water filter   water that passes through one that HAS POWER is filtered;
#                  without power it passes as it came
#   water junction four ports: where hoses meet
#   water tank     holds what reaches it, and remembers how much of what it
#                  holds was filtered. YOU CAN DRINK FROM A TANK (use it):
#                  filtered water does far more for thirst than unfiltered
#                  (SCRIPT_vitals.gd's `hydration`).
#
# A HOSE is to water what a cable is to power: orange where a cable is black, with
# a brass plug at each end that fits a WATER PORT (the brass fitting on a side of
# each water part) and nothing else, as a cable's plug fits only a socket. It is
# run, put down, taken up and coiled exactly as a cable is. The pump and the
# filter have sockets as well as ports: they want power too. A hose with a loose
# end, on a pump that is running, pours out of that end.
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
## A battery unit: how much of itself it takes on a second with power coming
## in, and gives up a second feeding a line with none.
@export var unit_charges := 0.02
@export var unit_spends := 0.008
## A tank unit: how much of itself it takes on a second with water coming in,
## and gives up a second feeding a line with none.
@export var tank_unit_fills := 0.03
@export var tank_unit_drains := 0.012
## How far off a laser CIWS will shoot at the Watcher, metres.
@export var ciws_range := 130.0
## How near a part its meters come up.
@export var meter_reach := 5.0
## WATER. What a pump and a filter draw; what a running pump moves a second; what
## a tank holds; what a drink takes out of one, and what it does for thirst when
## the water is unfiltered and when it is filtered.
@export var pump_draw := 1.5
@export var filter_draw := 0.5
@export var pump_flow := 2.0
@export var tank_holds := 100.0
@export var drink_takes := 5.0
@export var drink_gives := Vector2(10.0, 32.0)
## THE REACTOR. What it makes switched on; the water it wants a second to stay
## cool; the temperature it runs at cooled, and the one it goes up at; how fast it
## heats uncooled and cools again, degrees a second; how far its blast sets the
## wood alight and how far it wrecks what is built.
@export var reactor_power := 40.0
@export var reactor_drinks := 1.0
@export var reactor_runs_at := 320.0
@export var reactor_melts_at := 2400.0
@export var reactor_heats := 55.0
@export var reactor_cools := 90.0
@export var blast_fire := 40.0
@export var blast_wrecks := 28.0
## Nights of one light that a full battery holds.
@export var battery_nights := 2.0

const CABLE := "cable"
const HOSE := "hose"
# ------------------------------------------------------------------ THE UNIVERSAL CONNECTORS
# A SECOND KIT, BESIDE THE FIRST (the user: "don't replace our existing system
# yet. I want these to exist side by side as I build new assets for the new
# system"). The first kit has two kinds of line, each with one plug and one kind
# of port: cable and socket, hose and fitting. The new kit has PLATES: a plate
# has four ports in it, each its own shape and colour, one for each of FOUR
# things that can be carried:
#
#     POWER   the red triangle        STEAM   the white pentagon
#     WASTE   the yellow octagon      WATER   the blue hexagon
#
# and a connector for each, which goes in its own port and no other, on a line
# of its own look (UNIV: how thick, and THE COLOUR OF ITS CONNECTOR). A part has an INPUT plate
# (green) or OUTPUT plates (red) or both. Two parts so far:
#
#   THE SOURCE BOX   three output plates: a source of all four, without end, to
#                    whatever is plugged into any of them. (A test piece: it
#                    stands in for whatever will make these things.)
#   (THE TEST ARTICLE, a pass-through with a glass tube, is gone: the user,
#   "you can also remove the test article". The tank unit has its glass.)
#
# The two kits do not join: an old cable does not go in a plate, nor a new
# connector in an old socket. Everything else about a line (carrying it,
# plugging, the cable's own hang and set, coiling it up) is the one code.
#
# The keys of what a line carries: "power" and "water" are the first kit's;
# these are the new kit's. Each: its item, what it is called, its radius, its
# colour, and the piece of the connector set that is its plug.
const UNIV := {
	"u_power": {"item": "uc_power", "name": "POWER LINE", "thick": 0.026, "color": Color(0.8, 0.07, 0.04), "plug": "power_connector"},
	"u_steam": {"item": "uc_steam", "name": "STEAM LINE", "thick": 0.042, "color": Color(0.9, 0.9, 0.88), "plug": "steam_connector"},
	"u_waste": {"item": "uc_waste", "name": "WASTE LINE", "thick": 0.048, "color": Color(0.95, 0.62, 0.04), "plug": "waste_connector"},
	"u_water": {"item": "uc_water", "name": "WATER LINE", "thick": 0.036, "color": Color(0.1, 0.47, 0.92), "plug": "water_connector"},
}
## Where on a plate each port is: how far to the LEFT of the plate's middle
## (seen from in front of it) and how far UP, as the plate was made; and how far
## in from the plate's face a connector's nose goes.
## (Measured off the plate with each connector laid over its port: the middle
## of the port's outline, less how far the connector's own middle is from the
## point it is held by, which for the pentagon and the triangle is not nothing.)
const PLATE_PORTS := {"u_water": Vector2(0.392, 0.068), "u_steam": Vector2(0.024, 0.153), "u_waste": Vector2(-0.378, 0.068), "u_power": Vector2(0.026, -0.23)}
const PLATE_IN := 0.04
## The connectors against the plates they go in: as made they are far bigger.
## And how far behind its nose the line leaves a connector, metres.
const CONN_SCALE := 0.076
const UNIV_PLUG_OUT := 0.213
const UNIV_FOLDER := "res://assets/univ/"
## HOW A CONNECTOR SITS IN ITS PORT. As modelled a connector stands on its
## MATING END: that is its foot (some 5.6 down from its origin), and its origin,
## at its top, is where the line goes into it. (It was first put in the other
## way up, nose out: the user, "looks like you've got the connector
## orientations off".) So in a plug's frame, whose +X is out of the socket:
## its length is laid along +X with the foot at the port (a little way in),
## and it is turned about its length so that its shape is the way up the
## port's is: the triangle and the pentagon point down, as the plates have
## them.
const CONN_SEAT := Transform3D(Basis(Vector3(0, 0, -CONN_SCALE), Vector3(CONN_SCALE, 0, 0), Vector3(0, -CONN_SCALE, 0)), Vector3(5.35 * CONN_SCALE, 0, 0))
const HOSE_THICK := 0.045         # a hose's radius (a cable's is THICK)
## A water port's fitting stands out of its face: its rim is this far from the
## part's middle (as made), and a water plug's shoulder sits just outside it, its
## nose in the fitting. And where the hose leaves a water plug.
const PORT_OUT := 1.4
const WATER_PLUG_OUT := 0.236 * SCALE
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
	# THE WATER PARTS. Each is a box 2.67 across (as made; half that here) with its
	# sockets and ports 1.5 up from its foot: "ports" lists them, each the way it
	# faces and "power" (a socket, 1.04 out to its floor) or "water" (a brass
	# fitting, PORT_OUT out to where a plug's shoulder sits).
	# (Its sockets and ports are two a side, 1.0 either way of the side's middle as
	# made, in faces 2.4 out: "ports" has that as a third number.)
	"fusion_reactor": {"name": "FUSION REACTOR", "stand": 0.0, "box": [Vector3(2.4, 2.4, 2.4), Vector3(0, 1.2, 0)], "port_y": 0.6,
		"port_out": {"water": 2.4, "power": 2.04},
		"ports": [[Vector3(1, 0, 0), "water", 1.0], [Vector3(1, 0, 0), "water", -1.0], [Vector3(-1, 0, 0), "water", 1.0], [Vector3(-1, 0, 0), "water", -1.0],
			[Vector3(0, 0, 1), "power", 1.0], [Vector3(0, 0, 1), "power", -1.0], [Vector3(0, 0, -1), "power", 1.0], [Vector3(0, 0, -1), "power", -1.0]]},
	"water_pump": {"name": "WATER PUMP", "stand": 0.903, "box": [Vector3(1.34, 2.14, 1.25), Vector3(0, 0.168, 0)], "port_y": 0.75,
		"ports": [[Vector3(1, 0, 0), "water"], [Vector3(0, 0, 1), "power"], [Vector3(0, 0, -1), "power"]]},
	"water_filter": {"name": "WATER FILTER", "stand": 0.9075, "box": [Vector3(1.34, 2.23, 1.25), Vector3(0, 0.207, 0)], "port_y": 0.75,
		"ports": [[Vector3(1, 0, 0), "water"], [Vector3(-1, 0, 0), "water"], [Vector3(0, 0, 1), "power"], [Vector3(0, 0, -1), "power"]]},
	"water_junction": {"name": "WATER JUNCTION", "stand": 0.75, "box": [Vector3(1.34, 1.5, 1.34), Vector3.ZERO], "port_y": 0.75,
		"ports": [[Vector3(1, 0, 0), "water"], [Vector3(-1, 0, 0), "water"], [Vector3(0, 0, 1), "water"], [Vector3(0, 0, -1), "water"]]},
	"water_tank": {"name": "WATER TANK", "stand": 2.6985, "box": [Vector3(1.66, 5.08, 1.66), Vector3(0, -0.16, 0)], "port_y": 0.75,
		"ports": [[Vector3(1, 0, 0), "water"], [Vector3(-1, 0, 0), "water"], [Vector3(0, 0, 1), "power"], [Vector3(0, 0, -1), "power"]]},
	# THE UNIVERSAL KIT'S (see UNIV above). "plates": each plate's face (its
	# middle, as the model has it), the way it faces, and "in" or "out".
	"univ_box": {"name": "SOURCE BOX", "stand": 0.5, "box": [Vector3(1.3, 1.0, 1.3), Vector3(0, 0, 0.073)],
		"plates": [[Vector3(-1.25, 0, 0.146), Vector3(-1, 0, 0), "in"], [Vector3(1.25, 0, 0.146), Vector3(1, 0, 0), "out"],
			[Vector3(0, 0, -1.104), Vector3(0, 0, -1), "out"], [Vector3(0, 0, 1.396), Vector3(0, 0, 1), "out"]]},
	# THE NEW EQUIPMENT on the same plates, each on the stand it was modelled on
	# (its foot is the ground: no "stand" to lift it by).
	#   THE PUMP UNIT     POWER reaching its input, and standing in water ("sunk":
	#                     how deep, metres), it gives WATER from its output.
	#   THE BATTERY UNIT  POWER reaching its input charges it; charged, it gives
	#                     POWER from its output, with or without any coming in.
	#   THE JUNCTION BOX  one input, three outputs: what reaches it goes on from all three.
	# And each passes on whatever else reaches its input, as the test article does.
	"univ_pump": {"name": "PUMP UNIT", "stand": 0.0, "sunk": 1.05, "box": [Vector3(1.5, 2.38, 1.64), Vector3(-0.13, 1.19, -0.2)],
		"plates": [[Vector3(0, 3.006, 1.25), Vector3(0, 0, 1), "in"], [Vector3(1.25, 3.006, 0), Vector3(1, 0, 0), "out"]]},
	"univ_battery": {"name": "BATTERY UNIT", "stand": 0.0, "box": [Vector3(2.12, 3.51, 2.12), Vector3(0, 1.755, 0)],
		"plates": [[Vector3(-1, 3.006, 2.25), Vector3(0, 0, 1), "in"], [Vector3(-2.25, 3.006, 1), Vector3(-1, 0, 0), "out"]]},
	#   THE TANK UNIT     WATER reaching its input fills it, seen in its glass;
	#                     holding any, it gives WATER from its output.
	"univ_tank": {"name": "TANK UNIT", "stand": 0.0, "box": [Vector3(1.5, 4.45, 1.5), Vector3(-0.13, 2.225, -0.13)],
		"plates": [[Vector3(0, 3.006, 1.25), Vector3(0, 0, 1), "in"], [Vector3(1.25, 3.006, 0), Vector3(1, 0, 0), "out"]]},
	#   THE FUSION REACTOR  switched on, it gives POWER from all four of its
	#                     outputs; with WATER reaching it as well (its coolant)
	#                     it gives STEAM and WASTE too. A plate in and a plate
	#                     out on each side, a metre either way of the middle.
	"univ_reactor": {"name": "FUSION REACTOR", "stand": 0.0, "box": [Vector3(3.0, 5.12, 4.78), Vector3(0, 2.56, 0)],
		"plates": [[Vector3(-3.25, 2.506, 2.0), Vector3(-1, 0, 0), "in"], [Vector3(3.25, 2.506, -2.0), Vector3(1, 0, 0), "in"],
			[Vector3(2.0, 2.506, 3.25), Vector3(0, 0, 1), "in"], [Vector3(-2.0, 2.506, -3.25), Vector3(0, 0, -1), "in"],
			[Vector3(-3.25, 2.506, -2.0), Vector3(-1, 0, 0), "out"], [Vector3(3.25, 2.506, 2.0), Vector3(1, 0, 0), "out"],
			[Vector3(-2.0, 2.506, 3.25), Vector3(0, 0, 1), "out"], [Vector3(2.0, 2.506, -3.25), Vector3(0, 0, -1), "out"]]},
	"univ_junction": {"name": "JUNCTION UNIT", "stand": 0.0, "box": [Vector3(1.25, 2.5, 1.25), Vector3(0, 1.25, 0)],
		"plates": [[Vector3(0, 3.006, 1.25), Vector3(0, 0, 1), "in"], [Vector3(-1.25, 3.006, 0), Vector3(-1, 0, 0), "out"],
			[Vector3(0, 3.006, -1.25), Vector3(0, 0, -1), "out"], [Vector3(1.25, 3.006, 0), Vector3(1, 0, 0), "out"]]},
}
## What each piece of the kit a kind is drawn from is called.
## THE PARTS WITH A SWITCH: looked at and used (with nothing in hand to plumb or
## build with), each is switched off or on, and its switch is shown at the left of
## the screen. All but the reactor are ON when set down. Off: a panel gives
## nothing, a battery neither takes nor gives, a light is dark, a turret stands
## down, a pump does not pump and a filter does not filter (water still passes).
const SWITCHED := ["fusion_reactor", "solar_panel", "battery", "light_pole", "laser_ciws", "water_pump", "water_filter", "univ_pump", "univ_battery", "univ_reactor"]
const PIECE_OF := {"fusion_reactor": "fusion_reactor", "water_pump": "water_pump", "water_filter": "water_filter", "water_junction": "water_junction", "water_tank": "water_tank"}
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
	var fill := 0.0               # a tank or battery unit: how full it is, 0 to 1
	var has := {}                 # a universal part: what is reaching it now (the UNIV keys)
	var sun := 1.0                # how much of the panel the sun reaches, 0..1
	var flow := 0.0               # what it is giving the circuit now (taking from it, if under 0)
	var water := 0.0              # a tank: what is in it
	var clean := 0.0              # ... and how much of that was filtered
	var wet := false              # a pump: it stands at least half under water
	var pours := 0.0              # water it is moving now, a second
	var spray: GPUParticles3D     # a pump with nothing on its outlet: the water it throws
	var note := ""                # what it is doing about water, said
	var on := true                # its switch (see SWITCHED; a reactor is set down off)
	var temp := 20.0              # ... its temperature, degrees
	var cooled := 0.0             # ... how much of the water it wants it is getting, 0..1
	var hot: Array = []           # ... its mesh instances that glow with it
	var steam: Array = []         # ... the jets of steam it is letting off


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
	var water := false                    # a hose, not a cable
	var spray: GPUParticles3D             # a hose pouring out of a loose end
	var kind := ""                        # "" the first kit's (a cable, or a hose if `water`); else its key in UNIV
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
var _marked: Line                 # the line outlined now (`_mark_line`)
var _mark_mat: StandardMaterial3D
var _hose_mat: StandardMaterial3D
var _univ_mats := {}              # a UNIV key -> its line's material
static var _univ_glass: ShaderMaterial
static var _univ_water: ShaderMaterial
static var _univ_meshes := {}     # a UNIV key -> its connector's mesh
var _hot_mat: ShaderMaterial
var _switch_pane: Control
var _drop_tex: Texture2D
var _water_tick := 0.0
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
var _other_age := 0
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
	if not InputMap.has_action(&"wv_delete"):
		InputMap.add_action(&"wv_delete")
		for code in [KEY_DELETE, KEY_BACKSPACE]:
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(&"wv_delete", key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_DPAD_DOWN
		InputMap.action_add_event(&"wv_delete", pad)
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
	# THE SWITCH: at the left of the screen while a reactor is the part the meters
	# are for. Worked by using the reactor (look at it); and, where there is a
	# pointer or a finger, by pressing the switch itself.
	_switch_pane = Control.new()
	_switch_pane.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_switch_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_switch_pane.draw.connect(_draw_switch)
	layer.add_child(_switch_pane)
	_meters = Control.new()
	_meters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meters.draw.connect(_draw_meters)
	layer.add_child(_meters)


func _menus() -> bool:
	return Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or TitleMenu.menu_open or UniTruck.driving


## The part in hand to be set down, or "".
func holding() -> String:
	if _bag == null or _bag.slots[_bag.selected] == null or _carry != null:
		return ""
	var id := String(_bag.slots[_bag.selected][0])
	return id if KINDS.has(id) else ""


func _holding_cable() -> bool:
	return _holding_line() != ""


## The line in hand to be run: "power" (a cable), "water" (a hose), or "".
func _holding_line() -> String:
	if _bag == null or _bag.slots[_bag.selected] == null:
		return ""
	var id := String(_bag.slots[_bag.selected][0])
	for key: String in UNIV:
		if id == String(UNIV[key]["item"]):
			return key
	return "power" if id == CABLE else ("water" if id == HOSE else "")


## A plug is in hand.
func carrying() -> bool:
	return _carry != null


## The frame in which the other button (right click) last took a cable up: the
## hand's own use of that button stands aside for it (SCRIPT_sword_play.gd).
static var alt_frame := -10
var _switched_at := 0


func _input(event: InputEvent) -> void:
	if _menus():
		return
	# A press on the switch itself, where there is a pointer on the screen or a finger.
	if _meter_dev != null and SWITCHED.has(_meter_dev.kind) and devices.has(_meter_dev):
		var at := Vector2.INF
		if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			at = (event as InputEventScreenTouch).position
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
				and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			at = (event as InputEventMouseButton).position
		if at != Vector2.INF and _switch_track().grow(14.0).has_point(at) and Time.get_ticks_msec() - _switched_at > 300:
			_switched_at = Time.get_ticks_msec()
			_meter_dev.on = not _meter_dev.on
			_tick = 0.0
			get_viewport().set_input_as_handled()
			return
	# THE REMOVE BUTTON (Delete, Backspace, d-pad down, DEL on a touch screen) takes
	# away what is looked at, no tool in hand needed (the user: "a button to
	# delete a selected object or cable, instead of using a tool"): the line
	# outlined, else the part, else the piece of building; each goes back in the
	# bag, in a puff of dust and a scatter of broken fittings.
	if event.is_action_pressed(&"wv_delete") and not carrying():
		var eye := get_viewport().get_camera_3d()
		if eye != null and remove_at(eye.global_position, -eye.global_basis.z):
			get_viewport().set_input_as_handled()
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
	if event.is_action_pressed(&"wv_turn_back") and not carrying() and holding() != "":
		_turns -= 1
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


## A part of the universal kit as it was modelled (assets/univ, made by
## tools/build_univ_kit.py): its nodes as they are, and, on the tank unit, the tube made GLASS with
## the WATER in it: the tube's own shape again, a little smaller, cut off at the
## water's height (SHADER_tube_water; `_univ` sets the height).
static func _univ_model(kind: String) -> Node3D:
	var made: Node3D = (load(UNIV_FOLDER + kind + ".glb") as PackedScene).instantiate()
	made.name = "Univ"
	for mi: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 320.0
		if String(mi.name).contains("glass_tube"):
			if _univ_glass == null:
				_univ_glass = ShaderMaterial.new()
				_univ_glass.shader = load("res://shaders/SHADER_tube_glass.gdshader")
				_univ_glass.render_priority = 3
				_univ_water = ShaderMaterial.new()
				_univ_water.shader = load("res://shaders/SHADER_tube_water.gdshader")
				_univ_water.render_priority = 2
			mi.material_override = _univ_glass
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var water := MeshInstance3D.new()
			water.name = "Water"
			water.mesh = mi.mesh
			water.material_override = _univ_water
			water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# (Inside the glass: narrower, and a little short of its top and bottom.)
			water.scale = Vector3(0.9, 0.985, 0.9)
			water.position = Vector3(0, 0.02, 0)
			water.set_instance_shader_parameter(&"level", -1000.0)
			mi.add_child(water)
	return made


## One of the four connectors as a plug, seated (CONN_SEAT): its mating end in
## the port, its shape the way up the port's is, the line leaving its back.
static func _univ_plug(key: String) -> Node3D:
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _univ_plug_mesh(key)
	mi.transform = CONN_SEAT
	mi.visibility_range_end = 120.0
	holder.add_child(mi)
	return holder


static func _univ_plug_mesh(key: String) -> Mesh:
	if not _univ_meshes.has(key):
		var set_of: Node3D = (load(UNIV_FOLDER + "univ_connectors.glb") as PackedScene).instantiate()
		for mi: MeshInstance3D in set_of.find_children("*", "MeshInstance3D", true, false):
			for k: String in UNIV:
				if String(mi.name) == String(UNIV[k]["plug"]):
					_univ_meshes[k] = mi.mesh
		set_of.free()
	return _univ_meshes.get(key)


## What a line is, as a port knows it: "power" (a cable), "water" (a hose), or
## its key in UNIV. A plug goes in a port of the same and no other.
static func key_of(line: Line) -> String:
	return line.kind if line.kind != "" else ("water" if line.water else "power")


static func thick_of(line: Line) -> float:
	return float(UNIV[line.kind]["thick"]) if line.kind != "" else (HOSE_THICK if line.water else THICK)


static func item_of(line: Line) -> String:
	return String(UNIV[line.kind]["item"]) if line.kind != "" else (HOSE if line.water else CABLE)


static func name_of(line: Line) -> String:
	return String(UNIV[line.kind]["name"]) if line.kind != "" else ("HOSE" if line.water else "CABLE")


## What a kind looks like, standing on its own lowest point. `plain`: the finest
## level only (a ghost, an icon).
static func model(kind: String, plain := false) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	body.position = Vector3(0, float(KINDS[kind]["stand"]), 0)
	body.scale = Vector3.ONE * SCALE
	root.add_child(body)
	if KINDS[kind].has("plates"):
		body.add_child(_univ_model(kind))
		return root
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
		_:
			if PIECE_OF.has(kind):
				pieces = [[PIECE_OF[kind], Vector3.ZERO, true]]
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
	if KINDS[kind].has("plates"):
		# Four ports to a plate, each where the plate has it (PLATE_PORTS): left
		# and up from the plate's middle as it is seen from in front.
		for plate: Array in KINDS[kind]["plates"]:
			var face: Vector3 = plate[0]
			var way: Vector3 = plate[1]
			var left := way.cross(Vector3.UP)
			for key: String in PLATE_PORTS:
				var where: Vector2 = PLATE_PORTS[key]
				out.append({"at": Vector3(0, float(KINDS[kind]["stand"]), 0) + (face + left * where.x + Vector3.UP * where.y - way * PLATE_IN) * SCALE,
					"way": way, "cable": null, "medium": key, "role": String(plate[2])})
		return out
	if KINDS[kind].has("ports"):
		var far: Dictionary = KINDS[kind].get("port_out", {"water": PORT_OUT, "power": 1.04})
		for port: Array in KINDS[kind]["ports"]:
			var way: Vector3 = port[0]
			var along := float(port[2]) if port.size() > 2 else 0.0
			out.append({"at": Vector3(0, float(KINDS[kind]["port_y"]), 0) + (way * float(far[String(port[1])]) + way.cross(Vector3.UP) * along) * SCALE,
				"way": way, "cable": null, "medium": String(port[1])})
		return out
	if kind == "laser_ciws":
		# Two a side, a metre (as made) either way of the side's middle; the wells
		# as deep as a box's, in a face twice as far out.
		for way: Vector3 in SOCKET_WAYS:
			for along: float in [-1.0, 1.0]:
				out.append({"at": Vector3(0, float(KINDS[kind]["stand"]), 0) + (way * 1.8 + way.cross(Vector3.UP) * along) * SCALE,
					"way": way, "cable": null, "medium": "power"})
		return out
	for i in int(KINDS[kind]["sockets"]):
		var way: Vector3 = SOCKET_WAYS[i]
		out.append({"at": Vector3(0, float(KINDS[kind]["stand"]), 0) + way * SOCKET_IN, "way": way, "cable": null, "medium": "power"})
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
	dev.on = kind != "fusion_reactor" and kind != "univ_reactor"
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
	elif kind == "water_pump" or kind == "univ_pump":
		dev.wet = _half_under(at.origin, kind)
	elif kind == "fusion_reactor":
		# Its near levels in the shader that glows with its heat.
		if _hot_mat == null:
			_hot_mat = ShaderMaterial.new()
			_hot_mat.shader = load("res://shaders/SHADER_hot_metal.gdshader")
			_hot_mat.set_shader_parameter("albedo_tex", load(PowerKit.FOLDER + "power_reactor_basecolor.jpg"))
			_hot_mat.set_shader_parameter("orm_tex", load(PowerKit.FOLDER + "power_reactor_orm.jpg"))
			_hot_mat.set_shader_parameter("height", 4.8 * SCALE)
		var levels := body.find_children("*", "MeshInstance3D", true, false)
		for k in mini(int(PowerKit.about("fusion_reactor").get("textured", 2)), levels.size()):
			(levels[k] as MeshInstance3D).material_override = _hot_mat
			dev.hot.append(levels[k])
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


## A REACTOR NEAR ITS LIMIT SHOWS IT. From a little over half way to going up it
## SHAKES: a small shake (a couple of centimetres at the very end) but a hard one,
## thrown about anew every frame, not swaying; and it LETS OFF STEAM, one jet from
## its top to begin with and three by the end, bigger as it gets worse ("steam_jet"
## from the effects there are). Both stop as it cools.
func _strain(dev: Dev, _delta: float) -> void:
	var danger := clampf((dev.temp - reactor_melts_at * 0.55) / (reactor_melts_at * 0.45), 0.0, 1.0)
	var model := dev.node.get_child(0) as Node3D
	if danger <= 0.0:
		if model.position != Vector3.ZERO:
			model.position = Vector3.ZERO
			model.rotation = Vector3.ZERO
		for jet: Node3D in dev.steam:
			if is_instance_valid(jet):
				Fx.stop(jet)
		dev.steam.clear()
		return
	var hard := danger * danger
	model.position = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * 0.024 * hard
	model.rotation = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * deg_to_rad(0.7) * hard
	var wanted := 1 if danger < 0.4 else (2 if danger < 0.7 else 3)
	while dev.steam.size() < wanted:
		var a := TAU * float(dev.steam.size()) / 3.0 + 0.6
		var jet := Fx.spawn(dev.node, "steam_jet", Vector3(cos(a) * 0.7, 2.3, sin(a) * 0.7), 1.0)
		if jet == null:
			break
		jet.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)          # (leaning outward)
		dev.steam.append(jet)
	for jet: Node3D in dev.steam:
		if is_instance_valid(jet):
			jet.scale = Vector3.ONE * lerpf(0.7, 1.5, danger)


## HOT METAL LIGHTS WHAT IS ROUND IT: a light in the reactor the colour its metal
## has got to (the hot-metal shader's own run: dull red, orange, yellow, white)
## and as strong as it is hot, from nothing when it is cold.
func _glow(dev: Dev, heat: float) -> void:
	var lamp := dev.node.get_node_or_null(^"HeatGlow") as OmniLight3D
	if heat <= 0.03:
		if lamp != null:
			lamp.visible = false
		return
	if lamp == null:
		lamp = OmniLight3D.new()
		lamp.name = "HeatGlow"
		lamp.position = Vector3(0, 1.3, 0)
		lamp.shadow_enabled = false
		lamp.omni_attenuation = 1.3
		dev.node.add_child(lamp)
	lamp.visible = true
	var run := [Color(0.55, 0.05, 0.0), Color(1.0, 0.24, 0.02), Color(1.0, 0.62, 0.12), Color(1.0, 0.92, 0.62), Color(1.0, 1.0, 0.96)]
	var along := clampf(heat, 0.0, 1.0) * float(run.size() - 1)
	var i := mini(int(along), run.size() - 2)
	lamp.light_color = (run[i] as Color).lerp(run[i + 1], along - float(i))
	lamp.light_energy = lerpf(0.4, 9.0, heat * heat)
	lamp.omni_range = lerpf(5.0, 26.0, heat)


## THE UNIVERSAL KIT'S FLOW, twice a second (with the water). WHAT REACHES WHAT:
## a part GIVES, from every OUTPUT plate, whatever reaches its INPUT plate
## (everything passes through every part, so they can be strung in a row) and
## whatever it makes itself (`_univ_makes`: a source box all four, a pump unit
## water, a charged battery unit power, a running reactor power, and steam and
## waste with water reaching it); a line carries its one thing from the
## port at one end to the port at the other. Worked outward until nothing more
## is reached (a part that comes to have power may then make something, and is
## gone over again). A line with a loose end carries nothing on.
##
## THE TANK UNIT's glass shows how full it is (`_univ_show`). THE BATTERY UNIT: charges with
## power reaching it (`unit_charges`), and with none is run down by whatever
## power line is on its output and goes somewhere (`unit_spends`).
func _univ(dt: float) -> void:
	var reached := {}                # a part -> {key: true}: what reaches its input
	var edge: Array = []
	for dev: Dev in devices:
		if not KINDS[dev.kind].has("plates"):
			continue
		reached[dev] = {}
		edge.append(dev)
	while not edge.is_empty():
		var from: Dev = edge.pop_back()
		var gives: Dictionary = (reached[from] as Dictionary).duplicate()
		gives.merge(_univ_makes(from, reached[from]))
		for socket: Dictionary in from.sockets:
			var line: Variant = socket["cable"]
			if line == null or String(socket.get("role", "")) != "out":
				continue
			var key := String(socket["medium"])
			if not gives.has(key):
				continue
			for end: Dictionary in (line as Line).ends:
				var to: Variant = end.get("dev")
				if to == null or to == from or not reached.has(to):
					continue
				# (Into an input plate only: nothing is pushed back up an output.)
				if String((to as Dev).sockets[int(end["socket"])].get("role", "")) != "in":
					continue
				if not (reached[to] as Dictionary).has(key):
					reached[to][key] = true
					edge.append(to)
	for dev: Dev in reached:
		dev.has = reached[dev]
		var passing: Array = []
		for key: String in UNIV:
			if dev.has.has(key):
				passing.append(String(UNIV[key]["name"]).trim_suffix(" LINE"))
		var reaching := "nothing reaching it" if passing.is_empty() else "passing " + ", ".join(passing).to_lower()
		match dev.kind:
			"univ_reactor":
				dev.state = "off" if not dev.on else ("running" if dev.has.has("u_water") else "running dry")
				dev.note = {"off": "off", "running": "giving power, steam and waste", "running dry": "giving power   ·   no coolant water: no steam"}[dev.state]
			"univ_pump":
				dev.state = "off" if not dev.on else ("dry" if not dev.wet else ("pumping" if dev.has.has("u_power") else "no power"))
				dev.note = {"off": "off", "dry": "not in the water", "pumping": "pumping water", "no power": "no power reaching it"}[dev.state]
				dev.pours = 1.0 if dev.state == "pumping" else 0.0
			"univ_battery":
				var was := dev.fill
				if dev.on and dev.has.has("u_power"):
					dev.fill = minf(dev.fill + unit_charges * dt, 1.0)
				elif dev.on and _univ_feeds(dev, "u_power"):
					dev.fill = maxf(dev.fill - unit_spends * dt, 0.0)
				dev.state = "off" if not dev.on else ("charging" if dev.fill > was else ("giving" if dev.fill < was else ("full" if dev.fill >= 1.0 else ("empty" if dev.fill <= 0.0 else "holding"))))
				dev.note = "%d%% charged   ·   %s" % [int(round(dev.fill * 100.0)), dev.state]
			"univ_tank":
				var was := dev.fill
				if dev.has.has("u_water"):
					dev.fill = minf(dev.fill + tank_unit_fills * dt, 1.0)
				elif _univ_feeds(dev, "u_water"):
					dev.fill = maxf(dev.fill - tank_unit_drains * dt, 0.0)
				dev.pours = (dev.fill - was) / dt
				dev.state = "filling" if dev.pours > 0.0001 else ("draining" if dev.pours < -0.0001 else ("full" if dev.fill >= 1.0 else ("empty" if dev.fill <= 0.0 else "holding")))
				dev.note = "%d%% full   ·   %s" % [int(round(dev.fill * 100.0)), dev.state]
			"univ_junction":
				dev.state = "on"
				dev.note = reaching
			_:
				dev.note = "a source of power, steam, waste and water"
				dev.state = "on"


## What a universal part makes itself, given what is `reaching` its input.
func _univ_makes(dev: Dev, reaching: Dictionary) -> Dictionary:
	match dev.kind:
		"univ_box":
			return {"u_power": true, "u_steam": true, "u_waste": true, "u_water": true}
		"univ_reactor":
			if dev.on:
				return {"u_power": true, "u_steam": true, "u_waste": true} if reaching.has("u_water") else {"u_power": true}
		"univ_pump":
			if dev.on and dev.wet and reaching.has("u_power"):
				return {"u_water": true}
		"univ_battery":
			# (Off, it gives nothing of its own: what comes in still passes.)
			if dev.on and dev.fill > 0.0:
				return {"u_power": true}
		"univ_tank":
			if dev.fill > 0.0:
				return {"u_water": true}
	return {}


## Is there a `key` line on one of the part's outputs that goes into another part?
func _univ_feeds(dev: Dev, key: String) -> bool:
	for socket: Dictionary in dev.sockets:
		var line: Variant = socket["cable"]
		if line == null or String(socket.get("role", "")) != "out" or String(socket["medium"]) != key:
			continue
		for end: Dictionary in (line as Line).ends:
			if end.get("dev") != null and end.get("dev") != dev:
				return true
	return false


## The water in every glass tube, at its height (every frame: it rises smoothly
## between the half seconds the flow is worked out in).
func _univ_show(delta: float) -> void:
	for dev: Dev in devices:
		if dev.kind != "univ_tank":
			continue
		var water := dev.node.find_child("Water", true, false) as MeshInstance3D
		if water == null:
			continue
		var shown := float(water.get_meta(&"shown", dev.fill))
		shown = move_toward(shown, dev.fill, maxf(tank_unit_fills, tank_unit_drains) * delta * 1.2)
		water.set_meta(&"shown", shown)
		water.visible = shown > 0.002
		# The tube as it stands in the world: from its foot to its top.
		var box := water.global_transform * water.mesh.get_aabb()
		water.set_instance_shader_parameter(&"level", lerpf(box.position.y, box.end.y, shown))
		water.set_instance_shader_parameter(&"stir", clampf(absf(dev.pours) * 8.0, 0.0, 1.0))


## A TURRET DEFENDS. Armed (switched on, with its power), and the Watcher up out
## of the ground within `ciws_range` of it, a laser CIWS turns its head to the
## thing (as fast as its head turns) and, once it bears, FIRES: a beam from its
## muzzle to the Watcher for as long as it is there, every second of which
## counts against it (SCRIPT_watcher.gd's `shot`), until it has had enough and
## goes. Several turrets count together. True while it has a target (so that
## the head is not also swept round).
func _defend(dev: Dev, delta: float) -> bool:
	var watcher := get_node_or_null(^"../Watcher")
	if watcher == null or not watcher.has_method(&"shot") or float(watcher.get("presence")) < 0.35:
		_laser(dev, Vector3.ZERO, false)
		return false
	var mark: Vector3 = watcher.call(&"eye_at") - Vector3(0, 1.2, 0)
	if mark.distance_to(dev.node.global_position) > ciws_range:
		_laser(dev, Vector3.ZERO, false)
		return false
	# The head brought round: its beam leaves along its own -X.
	var local := dev.node.global_transform.affine_inverse() * mark
	var want := atan2(local.z, -local.x)
	dev.turn.rotation.y = rotate_toward(dev.turn.rotation.y, want, delta * 1.6)
	var bears := absf(angle_difference(dev.turn.rotation.y, want)) < deg_to_rad(5.0)
	_laser(dev, mark, bears)
	if bears:
		watcher.call(&"shot", delta)
	return true


## A turret's beam: shown from its muzzle to `to`, or put away.
func _laser(dev: Dev, to: Vector3, on: bool) -> void:
	var beam := dev.node.get_node_or_null(^"Laser") as MeshInstance3D
	if not on:
		if beam != null:
			beam.visible = false
		return
	if beam == null:
		beam = MeshInstance3D.new()
		beam.name = "Laser"
		var rod := CylinderMesh.new()
		rod.top_radius = 1.0
		rod.bottom_radius = 1.0
		rod.height = 1.0
		rod.radial_segments = 8
		rod.rings = 1
		beam.mesh = rod
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(0.45, 1.0, 0.75, 0.9)
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.top_level = true
		dev.node.add_child(beam)
	var from := muzzle(dev).origin
	var run := to - from
	var far := run.length()
	if far < 0.1:
		beam.visible = false
		return
	var up := run / far
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var thick := 0.045 + 0.02 * sin(float(Time.get_ticks_msec()) * 0.05)
	beam.global_transform = Transform3D(Basis(side * thick, up * far, side.cross(up).normalized() * thick), from + run * 0.5)
	beam.visible = true


## HOW WELL DEFENDED A PLACE IS: the armed turrets (switched on, powered) within
## `reach` metres of it. (What the Watcher's `sleeping_odds` goes by.)
func defences_near(at: Vector3, reach := 70.0) -> int:
	var armed := 0
	for dev: Dev in devices:
		if dev.kind == "laser_ciws" and dev.on and dev.lit > 0.99 and dev.node.global_position.distance_to(at) <= reach:
			armed += 1
	return armed


## HOW FAR A PANEL MAY PITCH BEFORE IT GOES INTO ITS OWN BOX, radians, with its
## shaft turned `yaw`. As the part stands (its own measure): the hinge is 0.48
## over the box's top, the panel's underside 0.06 under the hinge, and the box
## reaches 0.5 out from the shaft square on and 0.71 at its corners, so the
## panel may lean about 38 degrees square to the box and 28 across a corner.
## (It was let go to 58, and its low edge went through the box.)
func _panel_may_lean(yaw: float) -> float:
	var reach := 0.5 * (absf(cos(yaw)) + absf(sin(yaw))) + 0.04
	var low := 0.0
	var high := deg_to_rad(58.0)
	for i in 10:
		var mid := (low + high) * 0.5
		# How far under the hinge the underside is where it passes over the box's edge.
		if (reach - 0.06 * sin(mid)) * tan(mid) + 0.06 * cos(mid) < 0.48 - 0.04:
			low = mid
		else:
			high = mid
	return low


## A part broken up: bits of machine thrown and a cloud of dust, where it stood.
func _wreckage(dev: Dev, pieces := 16, speed := 5.5) -> void:
	var at := dev.node.global_position + Vector3(0, float((KINDS[dev.kind]["box"][0] as Vector3).y) * 0.5, 0)
	MechDebris.burst(self, at, pieces, speed)
	Fx.spawn(self, "dust_cloud", dev.node.global_position + Vector3(0, 0.2, 0), 1.6)


## A REACTOR GOES UP: the blast and its cloud; and IT TAKES THE EQUIPMENT WITH IT.
## Every part within `blast_wrecks` of it, and every part wired or piped to it
## however far the run (the surge goes down the line), BLOWS UP: each with its own
## explosion and its pieces thrown, the nearest first and the rest as the blast
## reaches them; the cables and hoses on them burnt away; nothing given back.
## Another reactor caught in it goes up in its turn, with all that that means.
## The wood is set alight out to `blast_fire`, and whoever is near is hurt by
## how near.
func detonate(reactor: Dev) -> void:
	if reactor.node.has_meta(&"gone_up"):
		return
	reactor.node.set_meta(&"gone_up", true)
	var at := reactor.node.global_position
	Blast.detonate(self, at)
	# What it takes: all that is near, and all that is on its lines.
	var doomed := {}
	for dev: Dev in devices:
		if dev != reactor and dev.node.global_position.distance_to(at) <= blast_wrecks:
			doomed[dev] = true
	var edge: Array = [reactor]
	var seen := {reactor: true}
	while not edge.is_empty():
		var from: Dev = edge.pop_back()
		for socket: Dictionary in from.sockets:
			var line: Variant = socket["cable"]
			if line == null:
				continue
			for end: Dictionary in (line as Line).ends:
				var other: Variant = end.get("dev")
				if other != null and not seen.has(other):
					seen[other] = true
					doomed[other] = true
					edge.append(other)
	_destroy(reactor, false)
	for dev: Dev in doomed:
		# (As the blast gets to it; down a line, the surge is quicker than that.)
		var wait := minf(dev.node.global_position.distance_to(at) / 45.0, 1.6) + randf() * 0.25
		get_tree().create_timer(wait).timeout.connect(func() -> void:
			if not devices.has(dev):
				return
			if dev.kind == "fusion_reactor":
				detonate(dev)
			else:
				_destroy(dev, true))
	var fire := get_node_or_null(^"../Wildfire")
	if fire != null and fire.has_method(&"ignite"):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for k in 22:
			var a := rng.randf() * TAU
			fire.call(&"ignite", at + Vector3(cos(a), 0, sin(a)) * sqrt(rng.randf()) * blast_fire)
	# WHOEVER IS NEAR IS THROWN: away from it and high into the air, harder the
	# nearer (at its foot, some thirty metres up and a long way off), and only
	# then, in the air, does the harm come: YOU WERE VAPORIZED, if it was enough.
	if _explorer != null:
		var d := _explorer.global_position.distance_to(at)
		var near := 1.0 - d / (blast_fire * 1.4)
		if near > 0.0:
			var away := _explorer.global_position - at
			away.y = 0.0
			away = away.normalized() if away.length() > 0.05 else Vector3(1, 0, 0)
			if _explorer.has_method(&"throw"):
				_explorer.call(&"throw", (away * 42.0 + Vector3.UP * 36.0) * lerpf(0.45, 1.0, near), 2.4)
			var vitals := get_node_or_null(^"../Vitals")
			if vitals != null and not Vitals.debug:
				get_tree().create_timer(2.2).timeout.connect(func() -> void:
					vitals.call(&"hurt", 170.0 * near, "YOU WERE VAPORIZED"))


## A part blown to bits: its own explosion (if `bang`), its pieces, the cables and
## hoses on it burnt away (not coiled back into the bag), and it gone.
func _destroy(dev: Dev, bang: bool) -> void:
	if bang:
		var size := float((KINDS[dev.kind]["box"][0] as Vector3).length())
		var at := dev.node.global_position
		Fx.spawn(self, "explosion_fiery" if randf() < 0.5 else "explosion_medium", at + Vector3(0, size * 0.3, 0), clampf(size * 1.1, 1.6, 4.5))
		Fx.spawn(self, "explosion_sparks", at + Vector3(0, size * 0.3, 0), 2.0)
		_wreckage(dev, 28, 17.0)
	for socket: Dictionary in dev.sockets:
		var line: Variant = socket["cable"]
		if line != null and cables.has(line):
			var c: Line = line
			if c == _carry:
				_carry = null
				_carry_end = -1
			(c.node as Node).queue_free()
			for plug: Node in c.plugs:
				plug.queue_free()
			# (Its other end let go of what it was in.)
			for end: Dictionary in c.ends:
				var other: Variant = end.get("dev")
				if other != null and other != dev:
					(other as Dev).sockets[int(end["socket"])]["cable"] = null
			cables.erase(c)
			_stamp += 1
		socket["cable"] = null
	remove(dev)


## What is looked at, taken away: true if anything was.
func remove_at(from: Vector3, dir: Vector3) -> bool:
	var line := cable_at(from, dir)
	if line != null:
		var mid := line.pts[line.pts.size() / 2]
		MechDebris.burst(self, mid + Vector3(0, 0.1, 0), 7, 3.5)
		Fx.spawn(self, "dust_cloud", mid + Vector3(0, 0.15, 0), 0.9)
		coil(line)
		return true
	if _strike(from, dir, reach):
		return true
	var building := get_node_or_null(^"../Building")
	if building != null and building.has_method(&"strike"):
		var hit := _ray(from, dir, reach)
		if building.call(&"strike", from, dir, reach):
			var at: Vector3 = hit["position"] if not hit.is_empty() else from + dir.normalized() * 2.0
			MechDebris.burst(self, at, 10, 4.0)
			Fx.spawn(self, "dust_cloud", at, 1.3)
			return true
	return false


## The axe on a part: true if one was hit.
func strike(from: Vector3, dir: Vector3) -> bool:
	return _strike(from, dir, 4.5)


func _strike(from: Vector3, dir: Vector3, far: float) -> bool:
	var hit := _ray(from, dir, far)
	if hit.is_empty():
		return false
	var dev := _device_of(hit["collider"])
	if dev == null:
		return false
	if _bag != null:
		_bag.add(String(dev["kind"]), 1)
	_wreckage(dev)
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
	# (A cable's plug goes in a socket and a hose's in a water port: only those of
	# the kind in hand are looked at.)
	var medium := key_of(_carry) if carrying() else _holding_line()
	if dev != null and medium != "":
		# (The port LOOKED AT, of the plug's own kind: one within reach of where the
		# eye falls on the part. It was any within a metre and a half, and a hose
		# aimed at a socket went into a water port round the corner.)
		var nearest := 0.75
		for i in (dev["sockets"] as Array).size():
			if dev["sockets"][i]["cable"] != null or String(dev["sockets"][i]["medium"]) != medium:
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
	# A part with a switch, and nothing in hand to plumb or build with: its switch.
	if dev != null and SWITCHED.has(dev.kind) and holding() == "" and not _holding_cable():
		return {"do": "switch", "dev": dev}
	# A tank with water in it, and nothing in hand to plumb with: a drink.
	if dev != null and dev.kind == "water_tank" and dev.water >= drink_takes * 0.5 and holding() == "" and not _holding_cable():
		return {"do": "drink", "dev": dev}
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
		"drink":
			return "DRINK"
		"switch":
			var looked := _metered()
			return "SWITCH OFF" if looked != null and looked.on else "SWITCH ON"
	return "USE"


func try_use(from: Vector3, dir: Vector3) -> bool:
	var plan := _aim(from, dir)
	match String(plan.get("do", "")):
		"start":
			if not Vitals.debug and not _bag.take_selected():
				return false
			var cable := _new_cable(false, _holding_line())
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
		"drink":
			return drink(plan["dev"] as Dev)
		"switch":
			(plan["dev"] as Dev).on = not (plan["dev"] as Dev).on
			_tick = 0.0
			return true
	return false


## A drink out of a tank: some of its water gone (filtered and unfiltered alike,
## as they are mixed in it), and thirst eased by how much of it was filtered.
func drink(tank: Dev) -> bool:
	var took := minf(drink_takes, tank.water)
	if took <= 0.0:
		return false
	var pure := clampf(tank.clean / maxf(tank.water, 1e-4), 0.0, 1.0)
	tank.clean = maxf(tank.clean - took * pure, 0.0)
	tank.water -= took
	var vitals := get_node_or_null(^"../Vitals")
	if vitals != null and vitals.has_method(&"drink"):
		vitals.call(&"drink", lerpf(drink_gives.x, drink_gives.y, pure) * took / drink_takes)
	_water_tick = 0.0
	return true


# ------------------------------------------------------------------ cables

func _new_cable(water := false, kind := "") -> Line:
	if kind == "water":
		water = true
		kind = ""
	elif kind == "power":
		kind = ""
	var node := MeshInstance3D.new()
	node.mesh = ArrayMesh.new()
	if kind != "" and not _univ_mats.has(kind):
		var look := StandardMaterial3D.new()
		look.albedo_color = UNIV[kind]["color"]
		look.roughness = 0.45 if kind != "u_steam" else 0.3
		look.metallic = 0.5 if kind == "u_steam" else 0.0
		_univ_mats[kind] = look
	if water and _hose_mat == null:
		_hose_mat = StandardMaterial3D.new()
		_hose_mat.albedo_color = Color(0.95, 0.42, 0.06)
		_hose_mat.roughness = 0.5
	node.material_override = _univ_mats[kind] if kind != "" else (_hose_mat if water else _rubber)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D.IDENTITY
	var plugs: Array = []
	for e in 2:
		var plug: Node3D = _univ_plug(kind) if kind != "" else part("water_plug" if water else "plug_end")
		add_child(plug)
		plugs.append(plug)
	var cable := Line.new()
	cable.water = water
	cable.kind = kind
	cable.node = node
	cable.plugs = plugs
	cables.append(cable)
	return cable


func _plug(cable: Line, e: int, dev: Dev, socket: int) -> void:
	# (A cable goes in a socket and a hose in a water port, and never the other
	# way about, however this was come to: a water junction takes no power.)
	if String(dev.sockets[socket]["medium"]) != key_of(cable):
		return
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
	var exit := out_frame.origin + out_frame.basis.x * (UNIV_PLUG_OUT if cable.kind != "" else (WATER_PLUG_OUT if cable.water else PLUG_OUT))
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
		_bag.add(item_of(cable), 1)


func _wake(cable: Line) -> void:
	_stamp += 1
	cable["live"] = true
	cable["still"] = 0.0
	cable["age"] = 0.0
	# (Long enough to take in all it has: a long one has a lot.)
	cable.reel = 15.0 + float(cable.pts.size()) * 0.12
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
	return f.origin + f.basis.x * (UNIV_PLUG_OUT if cable.kind != "" else (WATER_PLUG_OUT if cable.water else PLUG_OUT))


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


## THE OTHER LINES, as a line being worked out meets them: every length of every
## other line, filed by the 60 cm cells it passes through, WITH HOW THICK IT IS
## (a waste line is nearly twice a power line). Every line that has SET is one;
## and so is every line still being worked out that was LAID BEFORE this one
## (earlier in `cables`), as it lies this step: so of several let go together
## each keeps off those before it, and none of them is kept off by one that is
## itself trying to keep off it. Lines neither cross through each other nor lie
## in each other: the later lies over the earlier.
##
## Made again when a line sets, wakes or goes; and, while any other line is
## still moving, every few steps.
func _others(but: Line) -> Dictionary:
	var moving := false
	var mine := cables.find(but)
	for i in mine:
		if (cables[i] as Line).live:
			moving = true
			break
	_other_age += 1
	if _other_of == but and _other_stamp == _stamp and not (moving and _other_age >= 3):
		return _other
	_other = {}
	_other_of = but
	_other_stamp = _stamp
	_other_age = 0
	for index in cables.size():
		var cable: Line = cables[index]
		if cable == but or (cable.live and index > mine):
			continue
		var pts := cable.pts
		var radius := thick_of(cable)
		# (Each filed a little wider than it is: it is asked for by the middle of a
		# length of the other line, whose ends reach half a length further.)
		var reach := Vector3.ONE * (radius + 0.05 + SEG * 0.5)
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
						filed.append(Vector3(radius, 0.0, 0.0))
						_other[key] = filed
	return _other


## A length of line (from `p` to `q`, `own` its radius) kept off the other lines:
## how its two ends must move to be clear of any it is in (by both their
## thicknesses and a hair between), and that mostly upward, so the one that
## comes later lies over the one that was there.
func _off_cables(p: Vector3, q: Vector3, others: Dictionary, own := THICK) -> Vector3:
	var lengths: Variant = others.get(Vector3i(((p + q) * 0.5 / CELL).floor()))
	if lengths == null:
		return Vector3.ZERO
	var list: PackedVector3Array = lengths
	var move := Vector3.ZERO
	for k in range(0, list.size(), 3):
		var near := Geometry3D.get_closest_points_between_segments(p + move, q + move, list[k], list[k + 1])
		var away := near[0] - near[1]
		var d := away.length()
		var clear := own + list[k + 2].x + 0.006
		if d < clear:
			away = (away / d if d > 1e-4 else Vector3.UP) + Vector3.UP * 0.6
			move += away.normalized() * (clear - d)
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
	var own_thick := thick_of(cable)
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
				var move := _off_cables(pts[i], pts[i + 1], others, own_thick)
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
## THE LINE A CABLE IS DRAWN ALONG: not the points it is worked out at (a point
## every SEG, joined straight, which shows as a row of corners wherever it bends)
## but a curve through them. The points are first eased toward their neighbours,
## twice over (which takes out the small zigzags a cable is left with where it
## has been pulled tight over things), and then a smooth curve is run through
## what is left, three lengths drawn for each one worked out. The two points at
## each end are left exactly where they are: that is the plug, and the cable's
## straight run out of it.
func _smoothed(raw: PackedVector3Array) -> PackedVector3Array:
	var n := raw.size()
	if n < 5:
		return raw
	var eased := raw.duplicate()
	for pass_i in 2:
		var from := eased.duplicate()
		for i in range(2, n - 2):
			eased[i] = from[i - 1] * 0.25 + from[i] * 0.5 + from[i + 1] * 0.25
	var out := PackedVector3Array()
	for i in n - 1:
		var p0 := eased[maxi(i - 1, 0)]
		var p1 := eased[i]
		var p2 := eased[i + 1]
		var p3 := eased[mini(i + 2, n - 1)]
		for k in 3:
			var t := float(k) / 3.0
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(eased[n - 1])
	return out


func _draw_cable(cable: Line) -> void:
	var pts := _smoothed(cable.pts)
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
			verts[i * SIDES + s] = pts[i] + out * thick_of(cable)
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
		# (A long one is given longer to come to rest before it is set as it is.)
		if float(cable["still"]) > 0.7 or float(cable["age"]) > 6.0 + float(cable.pts.size()) * 0.04:
			_ease(cable)
			cable["live"] = false
			_stamp += 1
			cable["old"] = (cable["pts"] as PackedVector3Array).duplicate()


# ------------------------------------------------------------------ the water

## Does a pump standing at `foot` have the water at least half way up it?
func _half_under(foot: Vector3, kind := "water_pump") -> bool:
	var water := get_node_or_null(^"../RiverWater")
	if water == null or not water.has_method(&"world_level_at"):
		return false
	var level := float(water.call(&"world_level_at", foot))
	var body: Vector3 = KINDS[kind]["box"][0]
	return not is_nan(level) and level >= foot.y + float(KINDS[kind].get("sunk", body.y * 0.5))


## THE WATER, twice a second. From each pump that is running (powered, and half
## under water) the water goes out along the hoses to every tank it can reach,
## shared between those with room. On the way it is FILTERED if every way it
## can take to that tank passes through a filter that has power; a tank it can
## also reach without one gets it unfiltered. A pump with no hose on its outlet
## throws its water away, and so does a hose on it with a loose end: nothing
## reaches a tank while water is pouring out somewhere.
func _water(dt: float) -> void:
	var joined := {}             # a part -> the parts a hose joins it to
	var loose := {}              # a part -> the hoses on it whose other end is in no port
	for hose: Line in cables:
		if not hose.water:
			continue
		var d0 := hose.ends[0].get("dev") as Dev
		var d1 := hose.ends[1].get("dev") as Dev
		if d0 != null and d1 != null:
			if not joined.has(d0):
				joined[d0] = []
			if not joined.has(d1):
				joined[d1] = []
			(joined[d0] as Array).append(d1)
			(joined[d1] as Array).append(d0)
		elif d0 != null or d1 != null:
			var on: Dev = d0 if d0 != null else d1
			if not loose.has(on):
				loose[on] = []
			(loose[on] as Array).append(hose)
	var pouring := {}            # hoses pouring out of a loose end
	for dev: Dev in devices:
		dev.pours = 0.0
		match dev.kind:
			"water_filter":
				dev.note = "off: water passes unfiltered" if not dev.on else ("filtering what passes" if dev.lit > 0.5 else "no power: water passes unfiltered")
			"water_junction":
				dev.note = "%d of %d ports in use" % [_in_use(dev), dev.sockets.size()]
			"water_tank":
				var pure := clampf(dev.clean / maxf(dev.water, 1e-4), 0.0, 1.0)
				dev.note = "empty" if dev.water < 0.05 else "%d%% full   ·   %s" % [int(round(dev.water / tank_holds * 100.0)),
						"filtered" if pure > 0.97 else ("unfiltered" if pure < 0.03 else "%d%% filtered" % int(round(pure * 100.0)))]
	for pump: Dev in devices:
		if pump.kind != "water_pump":
			continue
		var throws := false
		if not pump.on:
			pump.note = "off"
		elif not pump.wet:
			pump.note = "not in the water: it must stand half under"
		elif pump.lit < 0.05:
			pump.note = "no power"
		else:
			# Everywhere the water can get to: [a part, filtered on the way there?].
			var seen := {}
			var todo: Array = [[pump, false]]
			var tanks := {}          # a tank -> whether the water reaches it filtered (false wins)
			var open_ends: Array = []
			while not todo.is_empty():
				var here: Array = todo.pop_back()
				var at: Dev = here[0]
				var filtered: bool = here[1]
				var key := [at.get_instance_id(), filtered]
				if seen.has(key):
					continue
				seen[key] = true
				if at.kind == "water_tank":
					tanks[at] = bool(tanks.get(at, true)) and filtered
				for hose: Line in loose.get(at, []):
					open_ends.append(hose)
				var onward := filtered or (at.kind == "water_filter" and at.lit > 0.5)
				for next: Dev in joined.get(at, []):
					todo.append([next, onward])
			var moves := pump_flow * pump.lit
			pump.pours = moves
			if pump.sockets[0]["cable"] == null:
				throws = true
				pump.note = "no hose on it: shooting water out"
			elif not open_ends.is_empty():
				for hose: Line in open_ends:
					pouring[hose] = true
				pump.note = "pumping out of a loose hose"
			else:
				var room: Array = []
				for tank: Dev in tanks:
					if tank.water < tank_holds - 0.001:
						room.append(tank)
				if tanks.is_empty():
					pump.note = "pumping, but no tank on the line"
					pump.pours = 0.0
				elif room.is_empty():
					pump.note = "every tank is full"
					pump.pours = 0.0
				else:
					for tank: Dev in room:
						var got := minf(moves * dt / float(room.size()), tank_holds - tank.water)
						tank.water += got
						tank.pours += got / maxf(dt, 1e-4)
						if bool(tanks[tank]):
							tank.clean += got
					pump.note = "pumping %.1f a second" % moves
		_set_spray(pump, throws)
	# THE REACTORS: cooled by whatever water reaches them, and hotter or cooler for it.
	for reactor: Dev in devices.duplicate():
		if reactor.kind != "fusion_reactor":
			continue
		reactor.cooled = 0.0
		if reactor.on:
			var seen := {}
			var todo: Array = [reactor]
			var tanks: Array = []
			var pumped := false
			while not todo.is_empty():
				var at: Dev = todo.pop_back()
				if seen.has(at):
					continue
				seen[at] = true
				if at.kind == "water_tank" and at.water > 0.0:
					tanks.append(at)
				elif at.kind == "water_pump" and at.wet and at.lit > 0.05:
					pumped = true
				for next: Dev in joined.get(at, []):
					todo.append(next)
			if pumped:
				reactor.cooled = 1.0
			elif not tanks.is_empty():
				var want := reactor_drinks * dt
				var have := 0.0
				for tank: Dev in tanks:
					have += tank.water
				var take := minf(want, have)
				for tank: Dev in tanks:
					var mine := take * tank.water / maxf(have, 1e-4)
					tank.clean = maxf(tank.clean - mine * tank.clean / maxf(tank.water, 1e-4), 0.0)
					tank.water = maxf(tank.water - mine, 0.0)
				reactor.cooled = take / maxf(want, 1e-4)
			var target := lerpf(reactor_melts_at * 1.25, reactor_runs_at, reactor.cooled)
			reactor.temp = move_toward(reactor.temp, target, (reactor_heats if target > reactor.temp else reactor_cools) * dt)
		else:
			reactor.temp = move_toward(reactor.temp, 20.0, reactor_cools * 0.4 * dt)
		if not reactor.on:
			reactor.note = "off" if reactor.temp < 60.0 else "off   ·   cooling down, %d°" % int(reactor.temp)
		elif reactor.temp > reactor_melts_at * 0.75:
			reactor.note = "ABOUT TO GO: %d°" % int(reactor.temp)
		elif reactor.cooled < 0.99:
			reactor.note = "OVERHEATING: %d°, %s" % [int(reactor.temp), "no cooling water" if reactor.cooled < 0.01 else "short of cooling water"]
		else:
			reactor.note = "running, %d kW   ·   %d°" % [int(reactor_power), int(reactor.temp)]
		if reactor.temp >= reactor_melts_at:
			detonate(reactor)
	for hose: Line in cables:
		if hose.water:
			# (A hose with a loose end still wastes the water, but shows no jet of
			# it: the user, "remove spraying water from hose".)
			_set_hose_spray(hose, false)
	for dev: Dev in devices:
		if dev.note != "":
			dev.state = dev.note


const JET_SPEED := 8.5


## EVERY JET OF WATER THERE IS NOW (a pump with no hose, a hose pouring from a
## loose end, the one in your hand included): where each leaves and which way,
## in the world. What a fire is put out by (SCRIPT_wildfire.gd).
func jets() -> Array:
	var out: Array = []
	for dev: Dev in devices:
		if dev.spray != null and dev.spray.emitting:
			out.append([dev.spray.global_position, (dev.spray.global_basis * ((dev.spray.process_material as ParticleProcessMaterial).direction)).normalized()])
	for hose: Line in cables:
		if hose.spray != null and hose.spray.emitting:
			out.append([hose.spray.global_position, (hose.spray.global_basis * ((hose.spray.process_material as ParticleProcessMaterial).direction)).normalized()])
	return out


## Water thrown out: a jet of drops from `on`, out along its own +X.
func _jet(on: Node3D, at: Vector3, out: Vector3) -> GPUParticles3D:
	if _drop_tex == null:
		var soft := GradientTexture2D.new()
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(0.5, 0.0)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0.9))
		ramp.set_color(1, Color(1, 1, 1, 0.0))
		soft.gradient = ramp
		soft.width = 32
		soft.height = 32
		_drop_tex = soft
	var jet := GPUParticles3D.new()
	jet.amount = 90
	jet.lifetime = 1.15
	jet.local_coords = false
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var how := ParticleProcessMaterial.new()
	how.direction = out
	how.spread = 9.0
	how.initial_velocity_min = JET_SPEED * 0.9
	how.initial_velocity_max = JET_SPEED * 1.1
	how.gravity = Vector3(0, -9.8, 0)
	how.scale_min = 0.5
	how.scale_max = 1.3
	how.color = Color(0.78, 0.9, 1.0, 0.8)
	jet.process_material = how
	var drop := QuadMesh.new()
	drop.size = Vector2(0.16, 0.16)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_texture = _drop_tex
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.render_priority = 4
	drop.material = look
	jet.draw_pass_1 = drop
	on.add_child(jet)
	jet.position = at
	return jet


func _set_spray(pump: Dev, on: bool) -> void:
	if on and pump.spray == null:
		var port: Dictionary = pump.sockets[0]
		pump.spray = _jet(pump.node, port["at"], (port["way"] as Vector3 + Vector3(0, 0.25, 0)).normalized())
	if pump.spray != null:
		pump.spray.emitting = on


func _set_hose_spray(hose: Line, on: bool) -> void:
	if not on:
		if hose.spray != null:
			hose.spray.emitting = false
		return
	# Out of whichever end is in no port (its plug's nose is its -X).
	var e := 0 if hose.ends[0].get("dev") == null else 1
	var plug := hose.plugs[e] as Node3D
	if hose.spray == null or hose.spray.get_parent() != plug:
		if hose.spray != null:
			hose.spray.queue_free()
		hose.spray = _jet(plug, Vector3(-0.3, 0, 0), Vector3(-1, 0.15, 0).normalized())
	hose.spray.emitting = true


## A CABLE SET DOWN IS LAID FAIR. Whatever the working-out left in it (a kink
## where it was dragged round something, a zigzag where it bunched, a length
## standing off the ground), as it sets every point but those at its ends is
## drawn toward the middle of its two neighbours, a few times over, which takes
## the corners out and leaves the run where it was; a point is only moved where
## that does not put it under the ground or through anything solid. The longer
## the cable the more passes: a long one has more to come out.
func _ease(cable: Line) -> void:
	var n := cable.pts.size()
	if n < 9:
		return
	var thick := thick_of(cable)
	var near_by := _others(cable)
	for pass_n in clampi(4 + n / 25, 4, 14):
		for i in range(3, n - 3):
			var was := cable.pts[i]
			var to := was.lerp((cable.pts[i - 1] + cable.pts[i + 1]) * 0.5, 0.5)
			to.y = maxf(to.y, _ground(to) + thick)
			if was.distance_squared_to(to) < 1e-6 or not _solid(was, to).is_empty():
				continue
			# (Nor into another line: smoothing a bend must not lay it in its neighbour.)
			if not near_by.is_empty() and (_off_cables(cable.pts[i - 1], to, near_by, thick) != Vector3.ZERO
					or _off_cables(to, cable.pts[i + 1], near_by, thick) != Vector3.ZERO):
				continue
			cable.pts[i] = to
	cable.old = cable.pts.duplicate()
	_draw_cable(cable)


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
			if cable.water or cable.kind != "" or d0 == null or d1 == null or d0.net == d1.net:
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
		var plumbing: Array = []
		var panels := 0
		var other_made := 0.0
		for dev: Dev in nets[key]:
			match String(dev["kind"]):
				"fusion_reactor":
					dev.flow = reactor_power if dev.on else 0.0
					made += dev.flow
					other_made += reactor_power
				"solar_panel":
					panels += 1
					dev.flow = solar_power * sun * dev.sun if dev.on else 0.0
					made += dev.flow
					dev["state"] = "off" if not dev.on else "no sun" if sun <= 0.02 else ("%.1f kW%s" % [solar_power * sun * dev.sun,
							"" if dev.sun > 0.99 else ("   ·   all in shade" if dev.sun < 0.01 else "   ·   %d%% in shade" % int(round((1.0 - dev.sun) * 100.0)))])
				"battery":
					dev["charge"] = clampf(float(dev["charge"]), 0.0, full)
					if dev.on:
						batteries.append(dev)
						stored += float(dev["charge"])
					else:
						dev.flow = 0.0
						dev.state = "%d%%   ·   off" % int(round(dev.charge / full * 100.0))
				"light_pole":
					lamps.append(dev)
					if dark and dev.on:
						wanted += lamp_draw
				"laser_ciws":
					turrets.append(dev)
					if dev.on:
						wanted += ciws_draw
				"water_pump", "water_filter":
					# (A pump out of the water has nothing to pump and draws nothing.)
					if dev.on and (dev.kind == "water_filter" or dev.wet):
						plumbing.append(dev)
						wanted += pump_draw if dev.kind == "water_pump" else filter_draw
					else:
						dev.lit = 0.0
						dev.flow = 0.0
				"junction":
					dev["state"] = "%d of %d in use" % [_in_use(dev), dev.sockets.size()]
		var can := made + stored / maxf(dt, 1e-4)
		var share := clampf(can / wanted, 0.0, 1.0) if wanted > 0.0 else 0.0
		var flow := (made - wanted * share) * dt          # into the batteries (out of them, if under 0)
		for b: Dev in batteries:
			b.flow = 0.0
		_nets[key] = {"made": made, "made_max": solar_power * float(panels) + other_made, "wanted": wanted, "served": wanted * share,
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
		for part_w: Dev in plumbing:
			part_w.lit = share
			part_w.flow = -(pump_draw if part_w.kind == "water_pump" else filter_draw) * share
		# A TURRET WIRED TO NOTHING POWERS ITSELF: the cables and the parts that
		# fed it are no longer made (the user: "we can deprecate the old system
		# of pumps wires etc now"), and it has no plate for the new kit's lines.
		# One still wired into an old network draws on it as before.
		var alone := (nets[key] as Array).size() == 1
		for turret: Dev in turrets:
			var got := 1.0 if alone else share
			turret.flow = -ciws_draw * got if turret.on else 0.0
			turret.lit = got if turret.on else 0.0
			turret.state = "off" if not turret.on else ("armed" if got > 0.99 else ("short of power" if got > 0.01 else "no power"))
		for lamp: Dev in lamps:
			lamp.flow = -lamp_draw * share if dark and lamp.on else 0.0
			lamp["lit"] = share if dark and lamp.on else 0.0
			if not lamp.on:
				lamp.state = "off"
				continue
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
		if not dev.hot.is_empty():
			_strain(dev, delta)
			var heat := clampf((dev.temp - 420.0) / (reactor_melts_at - 420.0), 0.0, 1.0)
			if absf(heat - float(dev.node.get_meta(&"heat", -1.0))) > 0.004:
				dev.node.set_meta(&"heat", heat)
				_glow(dev, heat)
				for mi: MeshInstance3D in dev.hot:
					mi.set_instance_shader_parameter(&"heat", heat)
		if dev.lamp != null:
			var lamp := dev["lamp"] as OmniLight3D
			var to := float(dev["lit"]) * 10.0
			lamp.light_energy = move_toward(lamp.light_energy, to, delta * 20.0)
			lamp.visible = lamp.light_energy > 0.01
			_set_glow(dev, lamp.light_energy > 0.5)
		elif dev.turn != null:
			# Armed, the head sweeps slowly round, looking; without power it stops.
			# AND IT SHOOTS AT THE WATCHER (`_defend`): the thing it is there for.
			if dev.lit > 0.99 and not _defend(dev, delta):
				dev.turn.rotation.y = wrapf(dev.turn.rotation.y + delta * 0.35, -PI, PI)
			elif dev.lit <= 0.99:
				_laser(dev, Vector3.ZERO, false)
		elif dev.tilt != null:
			# The shaft turned to where the sun stands round the sky, the panel tilted
			# over toward it (as far as the actuator goes); flat by night, the shaft
			# left where it was.
			var lean := 0.0
			if sun > 0.05:
				var local := (dev.node.global_basis.inverse() * sun_dir).normalized()
				if Vector2(local.x, local.z).length() > 0.05:
					dev.shaft.rotation.y = lerp_angle(dev.shaft.rotation.y, atan2(-local.z, local.x), clampf(delta * 0.5, 0.0, 1.0))
				lean = minf(acos(clampf(local.y, -1.0, 1.0)), _panel_may_lean(dev.shaft.rotation.y))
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
	_water_tick -= delta
	if _tick <= 0.0:
		_circuits(0.5)
		_tick = 0.5
		_water_tick = 0.0
	if _water_tick <= 0.0:
		_water(0.5)
		_univ(0.5)
		_water_tick = 0.5
	_show_power(delta)
	_univ_show(delta)
	_look_at_sun(delta)
	_place()
	_say()
	var metered := _metered()
	if metered != _meter_dev or metered != null:
		_meter_dev = metered
		_meters.queue_redraw()
		_switch_pane.queue_redraw()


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
	var level: bool = (hit["normal"] as Vector3).y > Building.FLAT_NORMAL
	var clear := _device_of(hit["collider"]) == null
	var wide := maxf((KINDS[kind]["box"][0] as Vector3).x, (KINDS[kind]["box"][0] as Vector3).z)
	for dev: Dev in devices:
		var other: Vector3 = (KINDS[dev["kind"]]["box"][0] as Vector3)
		if ((dev["node"] as Node3D).global_position - at).length() < (wide + maxf(other.x, other.z)) * 0.5 + 0.3:
			clear = false
	var facing := atan2(-dir.x, -dir.z) + float(_turns) * deg_to_rad(15.0)
	# A PUMP ONLY GOES WHERE IT WOULD STAND HALF UNDER WATER: anywhere else its
	# ghost is red and it is not set down.
	var dry := (kind == "water_pump" or kind == "univ_pump") and not _half_under(at, kind)
	return {"at": Transform3D(Basis(Vector3.UP, facing), at), "free": level and clear and not dry, "dry": dry, "steep": not level}


func _say() -> void:
	var cam := get_viewport().get_camera_3d()
	var text := ""
	var picked: Line = null       # the line looked at, that using or a right click would act on
	if cam != null and not _menus():
		var from := cam.global_position
		var dir := -cam.global_basis.z
		var plan := _aim(from, dir)
		match String(plan.get("do", "")):
			"start", "plug":
				text = "PLUG INTO THE %s" % String(KINDS[plan["dev"]["kind"]]["name"])
			"drink":
				text = "DRINK"
			"switch":
				text = "SWITCH THE %s %s" % [String(KINDS[(plan["dev"] as Dev).kind]["name"]), "OFF" if (plan["dev"] as Dev).on else "ON"]
			"take":
				text = "TAKE THE PLUG   ·   RIGHT CLICK: TAKE THE %s UP" % name_of(plan["cable"] as Line)
				picked = plan["cable"] as Line
			"drop":
				text = "PUT THE PLUG DOWN   ·   TURN: COIL THE %s UP" % name_of(_carry)
		# THE GHOST OF THE PLUG, where using would put it: in the socket looked at,
		# or on the ground.
		match String(plan.get("do", "")):
			"start", "plug":
				_show_ghost_plug(_socket_world(plan["dev"] as Dev, int(plan["socket"])))
			"drop":
				_show_ghost_plug(_drop_pose())
			_:
				_show_ghost_plug(Transform3D.IDENTITY, false)
		# (What the part looked at is doing is not said here: that is what the panes
		# at the sides of the screen are for.)
	if text == "" and cam != null and not _menus() and not carrying() and holding() == "" \
			and cable_at(cam.global_position, -cam.global_basis.z) != null:
		picked = cable_at(cam.global_position, -cam.global_basis.z)
		text = "RIGHT CLICK: TAKE THE %s UP" % name_of(picked)
	# A panel in hand: how much sun there is where it would stand.
	if text == "" and holding() == "solar_panel" and not _plan.is_empty() and bool(_plan["free"]):
		_ghost_sun_wait -= get_process_delta_time()
		if _ghost_sun_wait <= 0.0:
			_ghost_sun_wait = 0.3
			_ghost_sun = sun_share(_plan["at"])
		text = "NO SUN NOW" if _daylight() <= 0.02 else "SOLAR EFFICIENCY: %d%%" % int(round(_ghost_sun * 100.0))
	if text == "" and holding() != "" and not _plan.is_empty() and bool(_plan.get("steep", false)):
		text = "GROUND TOO STEEP"
	if text == "" and not _plan.is_empty() and bool(_plan.get("dry", false)):
		text = "PUMP MUST BE SUBMERGED"
	if cam == null or _menus():
		_show_ghost_plug(Transform3D.IDENTITY, false)
	_mark_line(picked)
	_hint.text = text
	_hint.visible = text != ""


## THE LINE THAT CAN BE TAKEN HOLD OF IS OUTLINED (the user: "an orange
## hologram outline for hoses you can select / manipulate"): the hose or cable
## looked at, and its plugs, in a see-through orange shell a little bigger than
## itself, for as long as it is the one a use or a right click would act on.
func _mark_line(line: Line) -> void:
	if line == _marked:
		return
	if _mark_mat == null:
		_mark_mat = Building._ghost_material(Color(1.0, 0.55, 0.08, 0.55))
		_mark_mat.grow = true
		_mark_mat.grow_amount = 0.014
	for pair: Array in [[_marked, null], [line, _mark_mat]]:
		var of: Line = pair[0]
		if of == null or not cables.has(of) or not is_instance_valid(of.node):
			continue
		of.node.material_overlay = pair[1]
		for plug: Node in of.plugs:
			if not is_instance_valid(plug):
				continue
			if plug is GeometryInstance3D:
				(plug as GeometryInstance3D).material_overlay = pair[1]
			for part: Node in plug.find_children("*", "GeometryInstance3D", true, false):
				(part as GeometryInstance3D).material_overlay = pair[1]
	_marked = line


func _show_ghost_plug(at: Transform3D, shown := true) -> void:
	if not shown:
		if _plug_ghost != null:
			_plug_ghost.visible = false
		return
	var key := key_of(_carry) if carrying() else _holding_line()
	if _plug_ghost == null:
		_plug_ghost = MeshInstance3D.new()
		_plug_ghost.material_override = _ghost_ok
		_plug_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_plug_ghost)
	if String(_plug_ghost.get_meta(&"key", "")) != key or _plug_ghost.mesh == null:
		_plug_ghost.mesh = _univ_plug_mesh(key) if UNIV.has(key) else PowerKit.lods("water_plug" if key == "water" else "plug_end")[0]
		_plug_ghost.set_meta(&"key", key)
	_plug_ghost.visible = true
	_plug_ghost.global_transform = at.scaled_local(Vector3.ONE * SCALE)
	if UNIV.has(key):
		# (A connector was modelled nose up and far bigger: as `_univ_plug` has it.)
		_plug_ghost.global_transform = _plug_ghost.global_transform * CONN_SEAT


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
		"fusion_reactor":
			rows.append(["OUTPUT", "%d of %d kW" % [int(dev.flow), int(reactor_power)], dev.flow / reactor_power, green])
			var share := clampf(dev.temp / reactor_melts_at, 0.0, 1.0)
			rows.append(["TEMPERATURE", "%d° of %d°" % [int(dev.temp), int(reactor_melts_at)], share,
					green if dev.temp < reactor_runs_at * 1.3 else (amber if share < 0.6 else red)])
			rows.append(["COOLING", "%d%%" % int(round(dev.cooled * 100.0)), dev.cooled, blue if dev.cooled > 0.99 or not dev.on else red])
			rows.append(["STATE", "OFF" if not dev.on else ("ABOUT TO GO" if dev.temp > reactor_melts_at * 0.75 else ("OVERHEATING" if dev.cooled < 0.99 else "RUNNING")),
					-1.0, amber])
		"water_pump":
			rows.append(["LOAD", "%.1f of %.1f kW" % [-dev.flow, pump_draw], -dev.flow / pump_draw, amber if dev.lit > 0.99 else red])
			rows.append(["PUMPING", "%.1f of %.1f a second" % [dev.pours, pump_flow], dev.pours / pump_flow, blue])
			rows.append(["STATE", ("IN THE WATER" if dev.wet else "NOT IN THE WATER"), -1.0, blue])
		"water_filter":
			rows.append(["LOAD", "%.1f of %.1f kW" % [-dev.flow, filter_draw], -dev.flow / filter_draw, amber if dev.lit > 0.99 else red])
			rows.append(["STATE", ("FILTERING" if dev.lit > 0.5 else "NOT FILTERING"), -1.0, blue])
		"water_tank":
			rows.append(["WATER", "%d%%" % int(round(dev.water / tank_holds * 100.0)), dev.water / tank_holds, blue])
			var pure := clampf(dev.clean / maxf(dev.water, 1e-4), 0.0, 1.0) if dev.water > 0.05 else 0.0
			rows.append(["FILTERED", "%d%%" % int(round(pure * 100.0)), pure, green])
			rows.append(["FILLING" if dev.pours > 0.005 else "STILL", "%.1f a second" % dev.pours, -1.0, blue])
		"water_junction":
			rows.append(["PORTS", "%d of %d in use" % [_in_use(dev), dev.sockets.size()], float(_in_use(dev)) / float(dev.sockets.size()), blue])
		"junction":
			rows.append(["PORTS", "%d of %d in use" % [_in_use(dev), dev.sockets.size()], float(_in_use(dev)) / float(dev.sockets.size()), blue])
		"univ_box":
			rows.append(["SOURCE", "POWER  STEAM  WASTE  WATER", -1.0, green])
			rows.append(["PORTS", "%d of %d in use" % [_in_use(dev), dev.sockets.size()], float(_in_use(dev)) / float(dev.sockets.size()), blue])
		"univ_pump":
			rows.append(["POWER", "REACHING IT" if dev.has.has("u_power") else "NONE", -1.0, green if dev.has.has("u_power") else red])
			rows.append(["WATER", "STANDING IN IT" if dev.wet else "NOT IN THE WATER", -1.0, blue if dev.wet else red])
			rows.append(["STATE", dev.state.to_upper(), -1.0, green if dev.state == "pumping" else amber])
		"univ_battery":
			rows.append(["CHARGE", "%d%%   %s" % [int(round(dev.fill * 100.0)), dev.state.to_upper()], dev.fill, green])
			rows.append(["POWER IN", "REACHING IT" if dev.has.has("u_power") else "NONE", -1.0, green if dev.has.has("u_power") else Color(1, 1, 1, 0.4)])
		"univ_tank":
			rows.append(["WATER", "%d%%   %s" % [int(round(dev.fill * 100.0)), dev.state.to_upper()], dev.fill, blue])
			rows.append(["WATER IN", "REACHING IT" if dev.has.has("u_water") else "NONE", -1.0, blue if dev.has.has("u_water") else Color(1, 1, 1, 0.4)])
		"univ_junction":
			rows.append(["PORTS", "%d of %d in use" % [_in_use(dev), dev.sockets.size()], float(_in_use(dev)) / float(dev.sockets.size()), blue])
			for key: String in UNIV:
				var name_of_it := String(UNIV[key]["name"]).trim_suffix(" LINE")
				rows.append([name_of_it, "PASSING" if dev.has.has(key) else "NONE", -1.0, green if dev.has.has(key) else Color(1, 1, 1, 0.4)])
		"univ_reactor":
			rows.append(["STATE", dev.state.to_upper(), -1.0, green if dev.state == "running" else (amber if dev.on else Color(1, 1, 1, 0.4))])
			rows.append(["COOLANT", "WATER REACHING IT" if dev.has.has("u_water") else "NONE", -1.0, blue if dev.has.has("u_water") else red])
			rows.append(["GIVING", ("POWER  STEAM  WASTE" if dev.has.has("u_water") else "POWER") if dev.on else "NOTHING", -1.0, green])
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


func _switch_rect() -> Rect2:
	var k := UiFit.scale(_switch_pane.size)
	var edge := UiFit.insets(_switch_pane.size)
	var size := Vector2(330.0, 190.0) * k
	# (Clear of the column of menu buttons down the left edge of a touch screen.)
	var column := 136.0 * k if DisplayServer.is_touchscreen_available() else 0.0
	return Rect2(Vector2(edge.x + 24.0 * k + column, (_switch_pane.size.y - size.y) * 0.5), size)


## The switch's own track, in the pane: what a finger or a pointer presses.
func _switch_track() -> Rect2:
	var k := UiFit.scale(_switch_pane.size)
	var pane := _switch_rect()
	var down := 0.0 if _meter_dev == null or _meter_dev.kind == "fusion_reactor" else 24.0
	return Rect2(pane.position + Vector2(18.0, 66.0 + down) * k, Vector2(150.0, 62.0) * k)


func _draw_switch() -> void:
	var dev := _meter_dev
	if dev == null or not SWITCHED.has(dev.kind) or not devices.has(dev):
		return
	var k := UiFit.scale(_switch_pane.size)
	var font := _hint.get_theme_font(&"font")
	var pane := _switch_rect()
	var reactor := dev.kind == "fusion_reactor"
	if not reactor:
		# (Only a reactor has a temperature to show: the others' pane is the switch alone.)
		pane.position.y += 24.0 * k
		pane.size.y = 142.0 * k
	var ink := Color(0.93, 0.95, 0.97)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.075, 0.085, 0.1, 0.86)
	back.set_corner_radius_all(int(18.0 * k))
	back.set_border_width_all(maxi(1, int(1.5 * k)))
	back.border_color = Color(1, 1, 1, 0.14)
	back.anti_aliasing = true
	_switch_pane.draw_style_box(back, pane)
	_switch_pane.draw_string(font, pane.position + Vector2(18.0, 36.0) * k, String(KINDS[dev.kind]["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * k), ink)
	_switch_pane.draw_string(font, pane.position + Vector2(18.0, 57.0) * k, "POWER", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(ink.r, ink.g, ink.b, 0.6))
	# The switch: a track with a knob at one end or the other.
	var track := _switch_track()
	var on_colour := Color(0.45, 0.85, 0.5)
	var body := StyleBoxFlat.new()
	body.bg_color = Color(on_colour.r, on_colour.g, on_colour.b, 0.85) if dev.on else Color(1, 1, 1, 0.1)
	body.set_corner_radius_all(int(track.size.y * 0.5))
	body.set_border_width_all(maxi(1, int(2.0 * k)))
	body.border_color = on_colour if dev.on else Color(1, 1, 1, 0.3)
	body.anti_aliasing = true
	_switch_pane.draw_style_box(body, track)
	var knob_at := Vector2(track.end.x - track.size.y * 0.5 if dev.on else track.position.x + track.size.y * 0.5, track.get_center().y)
	_switch_pane.draw_circle(knob_at, track.size.y * 0.5 - 6.0 * k, Color(0.96, 0.97, 0.98))
	_switch_pane.draw_string(font, Vector2(track.end.x + 16.0 * k, track.get_center().y + 9.0 * k), "ON" if dev.on else "OFF", HORIZONTAL_ALIGNMENT_LEFT, -1,
			int(28.0 * k), on_colour if dev.on else Color(ink.r, ink.g, ink.b, 0.7))
	if not reactor:
		return
	# How hot it is, in the colours it glows.
	var share := clampf(dev.temp / reactor_melts_at, 0.0, 1.0)
	var bar := Rect2(pane.position + Vector2(18.0, 162.0) * k, Vector2(pane.size.x - 36.0 * k, 11.0 * k))
	_switch_pane.draw_string(font, bar.position + Vector2(0, -8.0 * k), "TEMPERATURE", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(ink.r, ink.g, ink.b, 0.6))
	var reading := "%d°" % int(dev.temp)
	var rw := font.get_string_size(reading, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17.0 * k)).x
	_switch_pane.draw_string(font, Vector2(bar.end.x - rw, bar.position.y - 8.0 * k), reading, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17.0 * k), ink)
	var trough := StyleBoxFlat.new()
	trough.bg_color = Color(1, 1, 1, 0.1)
	trough.set_corner_radius_all(int(5.0 * k))
	trough.anti_aliasing = true
	_switch_pane.draw_style_box(trough, bar)
	if share > 0.01:
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.45, 0.85, 0.5).lerp(Color(1.0, 0.72, 0.3), smoothstep(0.15, 0.45, share)).lerp(Color(1.0, 0.3, 0.2), smoothstep(0.45, 0.8, share))
		fill.set_corner_radius_all(int(5.0 * k))
		fill.anti_aliasing = true
		_switch_pane.draw_style_box(fill, Rect2(bar.position, Vector2(maxf(bar.size.x * share, 10.0 * k), bar.size.y)))


# ------------------------------------------------------------------ saving

func saved() -> Dictionary:
	var parts: Array = []
	for dev: Dev in devices:
		parts.append({"kind": dev["kind"], "at": (dev["node"] as Node3D).global_transform, "charge": dev["charge"],
			"water": dev.water, "clean": dev.clean, "on": dev.on, "temp": dev.temp, "fill": dev.fill})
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
		lines.append({"ends": ends, "pts": (cable["pts"] as PackedVector3Array).duplicate(), "water": cable.water, "kind": cable.kind})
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
	# (A kind no longer made, the test article's, is left out: its lines' ends
	# are by where it was in the list, so each saved part is kept a place for.)
	var by_index: Array = []
	for p: Dictionary in data.get("parts", []):
		if not KINDS.has(String(p["kind"])):
			by_index.append(null)
			continue
		var put := set_down(String(p["kind"]), p["at"], float(p.get("charge", 0.0)))
		put.water = float(p.get("water", 0.0))
		put.clean = float(p.get("clean", 0.0))
		put.on = bool(p.get("on", String(p["kind"]) != "fusion_reactor" and String(p["kind"]) != "univ_reactor"))
		put.temp = float(p.get("temp", 20.0))
		put.fill = float(p.get("fill", 0.0))
		by_index.append(put)
	for line: Dictionary in data.get("cables", []):
		var cable := _new_cable(bool(line.get("water", false)), String(line.get("kind", "")))
		for e in 2:
			var end: Dictionary = line["ends"][e]
			if end.has("dev") and int(end["dev"]) >= 0 and int(end["dev"]) < by_index.size() and by_index[int(end["dev"])] != null:
				_plug(cable, e, by_index[int(end["dev"])], int(end["socket"]))
			else:
				cable["ends"][e] = {"at": end.get("at", Transform3D.IDENTITY)}
		cable["pts"] = (line["pts"] as PackedVector3Array).duplicate()
		cable["old"] = (line["pts"] as PackedVector3Array).duplicate()
		# (As it lay: drawn once, and set.)
		_draw_cable(cable)
		cable["live"] = false
	_stamp += 1
	_tick = 0.0
