class_name Power
extends Node3D

# POWER AND WATER: THE UNIVERSAL KIT. Parts (made in the bag, set down where you
# point with one in hand, the turn key turning it) joined by LINES you run by hand.
#
# (The first kit, of solar panels, batteries, junction boxes, light poles,
# cables, the old reactor, water pumps, filters, tanks and hoses, and the laser
# turret, is gone, meshes and all: the user, "deprecate the old system of
# pumps wires etc" and then "delete laser turret ... delete legacy meshes and
# textures". A save that has them comes back without them.)
#
# A PART HAS PLATES: a plate has four ports in it, each its own shape and
# colour, one for each of FOUR things that can be carried:
#
#     POWER   the red triangle        STEAM   the white pentagon
#     WASTE   the yellow octagon      WATER   the blue hexagon
#
# and a connector for each, which goes in its own port and no other, on a line
# of its own look (UNIV: how thick, and THE COLOUR OF ITS CONNECTOR). A part has
# INPUT plates (green) or OUTPUT plates (red) or both. What each part does, and
# how what is made reaches what: KINDS, and `_univ`.
#
# A LINE has a connector at each end. With a line in hand, look at a port of its
# kind and use it: one end goes in and the other is in your hand, the line
# running out behind you as you walk (up to `cable_most` metres). It is a real
# hanging line while this goes on: it sags, drags after you, lies along the
# ground AND ON WHATEVER IS SOLID (a roof, a wall's top, a part, the truck: every
# collision layer), goes round a corner and pulls tight against it, and lies
# over the lines already there. Use another port to plug the second end in; use
# anything else to put the end down where you stand (it can be picked up
# again); the turn key coils the whole line back into the bag. An end that is in
# a port, or lying loose, is taken in hand again by using it.
# WHEN BOTH ENDS ARE OUT OF YOUR HAND the line settles for a moment and then
# SETS: it stops being worked out every frame and stays as it lies, one fixed
# mesh, until an end is taken up again.

@export var explorer_path: NodePath = ^"../Explorer"
@export var inventory_path: NodePath = ^"../Inventory"
@export var world_path: NodePath = ^"../GaiaSphere"
## How far off a part can be set down.
@export var reach := 11.0
## How far off a port or a connector can be worked.
@export var plug_reach := 6.0
## The most line there is on one, metres.
@export var cable_most := 70.0
## A battery unit: how much of itself it takes on a second with power coming
## in, and gives up a second feeding a line with none.
@export var unit_charges := 0.02
@export var unit_spends := 0.008
## A tank unit: how much of itself it takes on a second with water coming in,
## and gives up a second feeding a line with none.
@export var tank_unit_fills := 0.03
@export var tank_unit_drains := 0.012
## THE FIGURES (what the meters show; the flow itself is worked out by what
## reaches what): a pump unit moves `pump_litres` a second while it pumps and
## draws `pump_kw` doing it; a tank unit holds `tank_litres` (so its fill rate
## above is a pump's worth).
@export var pump_litres := 15.0
@export var pump_kw := 1.5
@export var tank_litres := 500.0
## SUPPLY AND DEMAND, a second, by kind (the systems screen's chart): what each
## part puts out while it is doing so, and what each wants while it wants it.
## The flow itself is only whether a thing reaches a part; these are the rates
## the parts are rated at, so a network can be seen to be short or over.
@export var magic_gives := {"u_power": 100.0, "u_water": 25.0, "u_steam": 10.0, "u_waste": 1.0}
@export var fusion_gives := {"u_power": 40.0, "u_steam": 12.0, "u_waste": 0.5}
@export var fusion_coolant := 4.0       # litres a second a running fusion reactor wants
@export var battery_kw := 5.0           # what a battery unit gives, and takes charging
@export var tank_gives := 6.0           # litres a second a tank unit gives, emptying
## THE COOLING UNIT (the user: "steam goes to this, and water is returned from
## this, you have to hook one of these up to a reactor to actually have it cool,
## it uses water up, only returns a small amount, you can chain them together to
## increase cooling efficiency"). Each one condensing gives back `cooler_returns`
## litres a second of the reactor's `fusion_coolant` (so it still needs water
## from outside), takes `cooler_takes` of steam, and each in a reactor's steam
## line brings what it runs at down by `cooler_keeps` of what is left above
## `reactor_runs_at`: one alone runs it hot (`reactor_one_cooler`), more cooler.
@export var cooler_returns := 0.6
## THE MULTI COOKER (the user: "make this a thing, takes power as an input, cooks
## food"). Looked at and used, the raw beef in the bag goes into it (up to
## `cooker_holds` cuts); with POWER reaching it, it cooks one every
## `cooker_seconds`, drawing `cooker_kw`; used again, what is cooked is taken
## out. What is in it stays in it without power, and over a save.
@export var cooker_holds := 6
## THE CIWS TURRET (the user: "it'll do a power gather particle effect then shoot
## a beam at nearby obelisk enemies, which will make them disappear"; "takes
## power and water as coolant, and outputs steam, needs cooling otherwise it'll
## explode during use"; "not immediately though, it'll explode after multiple
## volleys and heat builds up"; "same heat build effect as reactor, but
## dependent on firing time and frequency"). With POWER reaching it, it turns
## its ball to a Watcher within `ciws_range`, GATHERS for `ciws_gathers` seconds
## (motes drawn in to its lens), FIRES for `ciws_fires` (the beam held on it,
## and at the end of that the Watcher is driven off: SCRIPT_watcher.gd's
## `scare`), RESTS `ciws_rests`, and again when there is anything there. HEAT: it
## heats by `ciws_heats` degrees a second firing (a third of that gathering);
## with WATER reaching it it sheds `ciws_cools` a second and gives STEAM while
## it is hot, with none only `ciws_cools_dry`; it glows as the fusion reactor
## does, and at the reactor's `reactor_melts_at` IT BLOWS UP.
@export var ciws_range := 170.0
@export var ciws_gathers := 2.2
@export var ciws_fires := 1.6
@export var ciws_rests := 1.2
@export var ciws_turns := 2.2            # radians a second its ball turns
@export var ciws_kw := 30.0             # gathering and firing
@export var ciws_idle_kw := 1.0         # watching
@export var ciws_coolant := 2.0         # litres a second, while it is hot
@export var ciws_steam := 3.0
@export var ciws_heats := 230.0
@export var ciws_cools := 140.0
@export var ciws_cools_dry := 1.5
@export var cooker_seconds := 5.0
## THE LIGHT POLE: what it draws lit, kW; how bright its lamps' glow (the
## emission's strength) and its light (energy, metres) at full; how quickly they
## come up and go down (a second: 1 / this).
@export var pole_kw := 0.4
@export var pole_glow := 3.0
@export var pole_energy := 2.6
@export var pole_range := 17.0
@export var pole_rate := 2.5
## Where its light hangs, in the model's own frame (just under the head, the
## four lamps round it at 1.27 m), and its colour (the lamps' emission's own).
const POLE_LIGHT_AT := Vector3(0, 9.55, 0)
const POLE_COLOR := Color(1.0, 0.94, 0.93)
@export var cooker_kw := 8.0
## What it cooks: raw -> cooked.
const COOKS := {"beef": "steak"}
@export var cooler_takes := 4.0
@export var cooler_keeps := 0.55
@export var reactor_one_cooler := 1200.0
const UNITS := {"u_power": "kW", "u_water": "L/s", "u_steam": "kg/s", "u_waste": "kg/s"}


## What `parts` (all of them, if empty) supply and demand of `key`, a second:
## Vector2(supply, demand).
func budget(key: String, parts: Array = []) -> Vector2:
	var supply := 0.0
	var demand := 0.0
	for dev: Dev in (parts if not parts.is_empty() else devices):
		match dev.kind:
			"univ_magic":
				supply += float(magic_gives.get(key, 0.0))
			"univ_reactor":
				if dev.on:
					if key == "u_power":
						supply += float(fusion_gives["u_power"])
					elif dev.has.has("u_water"):
						supply += float(fusion_gives.get(key, 0.0))
					if key == "u_water":
						demand += fusion_coolant
			"univ_pump":
				if key == "u_water" and dev.state == "pumping":
					supply += pump_litres
				if key == "u_power" and dev.on and dev.wet:
					demand += pump_kw
			"univ_battery":
				if key == "u_power" and dev.on:
					if dev.state == "giving":
						supply += battery_kw
					if dev.fill < 1.0:
						demand += battery_kw
			"univ_cooker":
				if key == "u_power" and dev.state == "cooking":
					demand += cooker_kw
			"univ_pole":
				if key == "u_power" and dev.state == "lit":
					demand += pole_kw
			"univ_ciws":
				if key == "u_power" and dev.has.has("u_power"):
					demand += ciws_kw if dev.state == "gathering" or dev.state == "firing" else ciws_idle_kw
				if dev.temp > CIWS_STEAMS_AT and dev.has.has("u_water"):
					if key == "u_water":
						demand += ciws_coolant
					if key == "u_steam":
						supply += ciws_steam
			"univ_cooler":
				if dev.state == "condensing":
					if key == "u_water":
						supply += cooler_returns
					if key == "u_steam":
						demand += cooler_takes
			"univ_tank":
				if key == "u_water":
					if dev.state == "draining":
						supply += tank_gives
					if dev.fill < 1.0:
						demand += tank_litres * tank_unit_fills
	return Vector2(supply, demand)
## How near a part its meters come up.
@export var meter_reach := 5.0
## THE FUSION REACTOR'S HEAT (the user: "make sure new fusion reactor can
## overheat and explode without coolant"). Switched on with WATER reaching it
## it is cooled to `reactor_runs_at`; switched on without, it heats toward
## more than `reactor_melts_at`, by `reactor_heats` degrees a second, and when
## it gets there IT EXPLODES. It cools by `reactor_cools` (and slower, off).
## The blast wrecks every part within `blast_wrecks` metres and every part on
## its lines, leaves FIRE where it stood (`_blaze_at`: flames out to `blast_fire`
## metres that spread no further, die slowly down over `blast_fire_lasts`
## seconds and burn whoever stands in them, up to `blast_fire_harm` a second),
## and throws whoever is near.
@export var reactor_runs_at := 320.0
@export var reactor_melts_at := 2400.0
@export var reactor_heats := 55.0
@export var reactor_cools := 90.0
@export var blast_wrecks := 28.0
@export var blast_fire := 9.0
@export var blast_fire_lasts := 150.0
@export var blast_fire_harm := 14.0

# ------------------------------------------------------------------ THE UNIVERSAL CONNECTORS
# The keys of what a line carries. Each: its item, what it is called, its
# radius, its colour, and the piece of the connector set that is its plug.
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
## THE KIT IS DRAWN AT HALF THE SIZE IT WAS MADE: a junction unit a metre and a quarter across.
const SCALE := 0.5
const SEG := 0.3                  # metres of line between two of its points
const THICK := 0.03               # what a line keeps clear of what it lies on
const SIDES := 6
## Each kind: what it is called, how far its model stands up ("stand"), the box
## that is its body ([size, middle], in metres as it stands, at SCALE), and its
## PLATES: each plate's face (its middle, as the model has it), the way it
## faces, and "in" or "out".
const KINDS := {
	#   THE MAGIC REACTOR   a source of all four, without end and without a
	#                     switch, from every output plate (the user: "use the
	#                     new magic reactor as the source box"); on the fusion
	#                     reactor's stand and plates, with a LIGHTNING GLOBE on
	#                     top (SHADER_lightning_globe).
	"univ_magic": {"name": "MAGIC REACTOR", "stand": 0.0, "box": [Vector3(3.0, 6.4, 4.78), Vector3(0, 3.2, 0)],
		"plates": [[Vector3(-3.25, 2.506, 2.0), Vector3(-1, 0, 0), "in"], [Vector3(3.25, 2.506, -2.0), Vector3(1, 0, 0), "in"],
			[Vector3(2.0, 2.506, 3.25), Vector3(0, 0, 1), "in"], [Vector3(-2.0, 2.506, -3.25), Vector3(0, 0, -1), "in"],
			[Vector3(-3.25, 2.506, -2.0), Vector3(-1, 0, 0), "out"], [Vector3(3.25, 2.506, 2.0), Vector3(1, 0, 0), "out"],
			[Vector3(-2.0, 2.506, 3.25), Vector3(0, 0, 1), "out"], [Vector3(2.0, 2.506, -3.25), Vector3(0, 0, -1), "out"]]},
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
	#   THE COOLING UNIT  STEAM reaching its input is condensed: it gives back a
	#                     little WATER from its output (`cooler_returns`), and
	#                     passes the steam on, so a second one after it in the
	#                     steam line cools as well. A FUSION REACTOR IS ONLY
	#                     COOLED when its steam reaches at least one (`_coolers_of`);
	#                     each more in the line cools it further.
	"univ_cooler": {"name": "COOLING UNIT", "stand": 0.0, "box": [Vector3(2.0, 3.0, 3.0), Vector3(0, 1.5, 0)],
		"plates": [[Vector3(-2.25, 3.006, 0), Vector3(-1, 0, 0), "in"], [Vector3(2.25, 3.006, 0), Vector3(1, 0, 0), "out"]]},
	#   THE MULTI COOKER  raw food put in it (looked at and used) is cooked, a
	#                     cut at a time, while POWER reaches its one input.
	"univ_cooker": {"name": "MULTI COOKER", "stand": 0.0, "box": [Vector3(1.0, 2.0, 1.0), Vector3(0, 2.0, 0)],
		"plates": [[Vector3(0, 3.006, -1.3), Vector3(0, 0, -1), "in"]]},
	#   THE CIWS TURRET   POWER in, and WATER to cool it; STEAM out while it is
	#                     hot. It shoots Watchers (see `ciws_range`).
	"univ_ciws": {"name": "CIWS TURRET", "stand": 0.0, "box": [Vector3(2.5, 8.6, 2.5), Vector3(0, 4.3, 0)],
		"plates": [[Vector3(0, 3.006, -1.3), Vector3(0, 0, -1), "in"], [Vector3(0, 3.006, 1.3), Vector3(0, 0, 1), "out"]]},
	#   THE LIGHT POLE    POWER reaching its input lights its four lamps (the
	#                     user: "set up linked omni light no shadow coordinated
	#                     with the emission channel"): the lamps' glow (the
	#                     pole's emission) and one omni light under its head,
	#                     no shadows, come up and go down together (`_pole`).
	#                     Power passes on from its output: poles in a row.
	"univ_pole": {"name": "LIGHT POLE", "stand": 0.0, "box": [Vector3(2.0, 12.0, 2.0), Vector3(0, 6.0, 0)],
		"plates": [[Vector3(0, 3.006, -1.3), Vector3(0, 0, -1), "in"], [Vector3(0, 3.006, 1.3), Vector3(0, 0, 1), "out"]]},
	#   THE STORAGE BOX   (the user: "add this, player can make it, can use it to
	#                     store stuff".) No plates: nothing is plugged into it.
	#                     Looked at and used, its lid goes back and the loot
	#                     screen comes up with its `BOX_HOLDS` slots over the
	#                     bag's (Inventory.open_loot); shut again when the
	#                     screen is. What is in it is kept with the game, goes
	#                     with it when it is moved, and comes back to the bag
	#                     (or stays lying in a box set down again where it
	#                     stood, if the bag has no room) when it is taken down.
	# (Half the size it was modelled at, as the cargo box is: the user: "make
	# the player crafted crates the same size".)
	"univ_box": {"name": "STORAGE BOX", "stand": 0.275, "box": [Vector3(0.65, 0.525, 1.015), Vector3(0, -0.0125, 0)], "plates": [], "scale": 0.5},
	#   THE CARGO BOX     (the user: "make the found cargo containers 'mine-able'
	#                     / re-usable by the player, takeing up one inventory
	#                     slot".) The crate the shuttle dropped, once it has
	#                     been knocked loose with the hammer (SCRIPT_cargo_box.gd)
	#                     and set down again: a storage box of its own size
	#                     (`BOXES`). Found, not made.
	#                     HALF THE SIZE IT WAS MODELLED AT ("scale"), as the found
	#                     one is: the user: "make the cargo crate 1/2 as large".
	"univ_cargo": {"name": "CARGO BOX", "stand": 0.275, "box": [Vector3(0.65, 0.525, 1.015), Vector3(0, -0.0125, 0)], "plates": [], "glb": "cargo_box", "scale": 0.5},
	"univ_junction": {"name": "JUNCTION UNIT", "stand": 0.0, "box": [Vector3(1.25, 2.5, 1.25), Vector3(0, 1.25, 0)],
		"plates": [[Vector3(0, 3.006, 1.25), Vector3(0, 0, 1), "in"], [Vector3(-1.25, 3.006, 0), Vector3(-1, 0, 0), "out"],
			[Vector3(0, 3.006, -1.25), Vector3(0, 0, -1), "out"], [Vector3(1.25, 3.006, 0), Vector3(1, 0, 0), "out"]]},
}
## THE PARTS WITH A SWITCH: looked at and used (with nothing in hand to plumb
## with), each is switched off or on, and its switch is shown at the left of the
## screen. All but the fusion reactor are ON when set down.
## THE CIWS TURRET: over this it gives steam (cooled) and wants its water; where
## its lens is on its ball (the ball's own frame: it looks along +Z).
const CIWS_STEAMS_AT := 100.0
const CIWS_LENS := Vector3(0, 0, 1.12)
## How many slots a storage box has (three rows of the loot screen).
const BOX_HOLDS := 27
## The kinds that are boxes to keep things in, and how many slots each has.
const BOXES := {"univ_box": BOX_HOLDS, "univ_cargo": 9}
const SWITCHED := ["univ_pump", "univ_battery", "univ_reactor"]

## A part standing in the world.
class Dev extends RefCounted:
	var kind := ""
	var node: StaticBody3D
	var sockets: Array = []       # each {"at", "way" (its own frame), "cable": the Line in it or null, "medium", "role"}
	var state := ""
	var fill := 0.0               # a tank or battery unit: how full it is, 0 to 1
	var has := {}                 # what is reaching it now (the UNIV keys)
	var wet := false              # a pump unit: it stands in the water
	var depth := NAN              # ... how deep the water is at it, metres (NAN: none there)
	var pumped := 0.0             # ... litres it has moved since it was set down
	var pours := 0.0              # a tank unit: water it is taking in now, a second (or giving, under 0)
	var note := ""                # what it is doing, said
	var on := true                # its switch (see SWITCHED; the fusion reactor is set down off)
	var temp := 20.0              # the fusion reactor: its temperature, degrees
	var steam: Array = []         # ... the jets of steam it lets off, near its limit
	var hot: Array = []           # ... its meshes, that glow with its heat
	var cooling := 0              # ... the cooling units its steam reaches
	var raw := 0                  # a multi cooker: the raw cuts in it,
	var ready := 0                # ... the cooked ones waiting to be taken out,
	var cook := 0.0               # ... and how far the one cooking is (0..1)
	var vapor: Node3D             # a cooling unit: the vapour off its top, condensing
	var slots: Array = []         # a storage box: what is in it, as the bag's slots are
	var lid: Node3D               # ... its lid, and whether it stands open
	var open := false
	var gun := {}                 # a CIWS turret: its ball, motes, beam and lights, and its timers (a light pole: its glow, light and level)


## A line: its two ends (each {"dev", "socket"}, or {"hand"}, or {"at"} lying
## loose), its points, its mesh and its two connectors.
class Line extends RefCounted:
	var ends: Array = [{"at": Transform3D.IDENTITY}, {"at": Transform3D.IDENTITY}]
	var pts := PackedVector3Array()
	var old := PackedVector3Array()
	var mark := PackedVector3Array()      # where it was when last looked at for stillness
	var reel := 0.0                       # seconds it may still go on taking its slack in
	var reel_wait := 0                    # steps to the next look at its slack
	var tight := 0                        # steps on end it has been found pulled tight
	var box := AABB()                     # what holds all of it (for finding it under the eye)
	var kind := ""                        # its key in UNIV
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
var _carry: Line                  # the line an end of which is in hand, and which end
var _carry_end := -1
var _turns := 0
var _box_shown: Dev               # the storage box whose lid is back for the loot screen
var _box_up := false              # ... and the screen has come up
var _ghost: Node3D
var _ghost_of := ""
var _ghost_ok: StandardMaterial3D
var _ghost_no: StandardMaterial3D
var _plan := {}
var _hint: Label
var _step_left := 0.0
var _plug_ghost: MeshInstance3D
var _marked: Line                 # the line outlined now (`_mark_line`)
var _mark_mat: StandardMaterial3D
var _univ_mats := {}              # a UNIV key -> its line's material
static var _univ_glass: ShaderMaterial
static var _univ_water: ShaderMaterial
static var _univ_globe: ShaderMaterial
static var _univ_core: ShaderMaterial
static var _heat_mat: ShaderMaterial    # the fusion reactor's glow from the foot up (SHADER_reactor_heat)
static var _univ_meshes := {}     # a UNIV key -> its connector's mesh
var _switch_pane: Control
var _tick := 0.0
var _meters: Control
var _meter_dev: Dev
var _flare: LensFlare
var _white: ColorRect             # the screen gone white in a fusion reactor's blast
var _blaze: Array = []            # the fires a blast left: each {"node", "at", "reach", "age", "lasts"}
var _moving: Dev                  # the part being moved (`_start_move`), or null
var _moving_from: Transform3D     # ... where it stood, to go back to
var _moving_yaw := 0.0            # ... which way it faced
var _moving_turns := 0            # ... turned since, 15 degrees at a time
var _moving_ok := false           # ... it can be set down where it is now
var _moving_why := ""             # ... and if not, why not
var _moving_layer := 0            # ... its body's collision layer, off while it moves
var _moving_over := {}            # ... each of its meshes -> its overlay before the ghost's
## How near the eye a magic reactor's core light still throws shadows, metres.
const SHADOW_NEAR := 30.0
var _query: PhysicsRayQueryParameters3D
var _other := {}                  # the lines that have set, by cell: see `_others`
var _other_of: Line
var _other_stamp := -1
var _other_age := 0
var _stamp := 0                   # goes up whenever a line sets, wakes or goes


func _ready() -> void:
	_explorer = get_node_or_null(explorer_path)
	_bag = get_node_or_null(inventory_path) as Inventory
	_world = get_node_or_null(world_path)
	_ghost_ok = Building._ghost_material(Color(0.5, 0.85, 1.0, 0.42))
	_ghost_no = Building._ghost_material(Color(1.0, 0.25, 0.2, 0.42))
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
	# MOVE (H, the right stick pressed in, MOVE on a touch screen): see `_start_move`.
	if not InputMap.has_action(&"wv_move"):
		InputMap.add_action(&"wv_move")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_H
		InputMap.action_add_event(&"wv_move", key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_RIGHT_STICK
		InputMap.action_add_event(&"wv_move", pad)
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
	# THE SYSTEMS INTERCONNECTIVITY SCREEN (N): SCRIPT_network_menu.gd.
	var net := NetworkMenu.new()
	net.name = "NetworkMenu"
	net.power = self
	add_child(net)
	# (Its own layer, over the world and under everything else on the screen.)
	var flares := CanvasLayer.new()
	flares.layer = 1
	add_child(flares)
	_flare = LensFlare.new()
	flares.add_child(_flare)


func _menus() -> bool:
	return Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open or UniTruck.driving


## The part in hand to be set down, or "".
func holding() -> String:
	if _bag == null or _bag.slots[_bag.selected] == null or _carry != null or _moving != null:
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
	return ""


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
	# MOVING A PART: the move button again sets it down (where it can go), the
	# other button (right click, the left trigger) puts it back where it was.
	if _moving != null:
		if event.is_action_pressed(&"wv_move"):
			if _moving_ok:
				_end_move(true)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"wv_charge"):
			_end_move(false)
			alt_frame = Engine.get_process_frames()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"wv_turn_back"):
			_moving_turns -= 1
		elif event.is_action_pressed(&"wv_turn"):
			_moving_turns += -1 if (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN) else 1
		return
	if event.is_action_pressed(&"wv_move") and not carrying():
		var eye := get_viewport().get_camera_3d()
		if eye != null and move_at(eye.global_position, -eye.global_basis.z):
			get_viewport().set_input_as_handled()
		return
	# THE REMOVE BUTTON (Delete, Backspace, d-pad down, DEL on a touch screen) takes
	# away what is looked at, no tool in hand needed (the user: "a button to
	# delete a selected object or cable, instead of using a tool"): the line
	# outlined, else the part, else the piece of building; each goes back in the
	# bag, in a puff of dust and a scatter of broken fittings.
	if event.is_action_pressed(&"wv_delete") and not carrying():
		var eye := get_viewport().get_camera_3d()
		if eye != null and (take_chest(eye.global_position, -eye.global_basis.z) or remove_at(eye.global_position, -eye.global_basis.z)):
			# (The multitool's hammer brought down for it: SCRIPT_sword_play.gd.)
			var hand := get_node_or_null(^"../SwordPlay")
			if hand != null and hand.has_method(&"knock"):
				hand.call(&"knock", removed_what)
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
	# AND ON A CHEST (a storage box set down, the crate the shuttle dropped) THE
	# OTHER BUTTON TAKES THE CHEST ITSELF UP (the user: "figure out a way for the
	# player to 'farm harvest mine' the chests, turn them into items, without
	# accessing their inventories, cuz right now clicking on them just goes to
	# their inventories"): the use button opens it, as it did, and comes first
	# (SCRIPT_sword_play.gd), so the hammer never reached it. The hammer is
	# brought down for it, as for the remove button.
	if event.is_action_pressed(&"wv_charge") and not carrying() and holding() == "":
		var cam := get_viewport().get_camera_3d()
		if cam != null and chest_at(cam.global_position, -cam.global_basis.z):
			take_chest(cam.global_position, -cam.global_basis.z)
			var hand := get_node_or_null(^"../SwordPlay")
			if hand != null and hand.has_method(&"knock"):
				hand.call(&"knock", "metal")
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

## A part of the universal kit as it was modelled (assets/univ, made by
## tools/build_univ_kit.py): its nodes as they are, and, on the tank unit, the tube made GLASS with
## the WATER in it: the tube's own shape again, a little smaller, cut off at the
## water's height (SHADER_tube_water; `_univ` sets the height).
static func _univ_model(kind: String, plain := false) -> Node3D:
	var made: Node3D = (load(UNIV_FOLDER + String((KINDS.get(kind, {}) as Dictionary).get("glb", kind)) + ".glb") as PackedScene).instantiate()
	made.name = "Univ"
	# (A kind can be shown smaller than it was modelled: the cargo box.)
	made.scale = Vector3.ONE * float((KINDS.get(kind, {}) as Dictionary).get("scale", 1.0))
	# (The storage box's lid is modelled standing open: shut, it is a quarter turn down.)
	var lid := made.find_child("box_lid", true, false) as Node3D
	if lid != null:
		lid.rotation.z = deg_to_rad(-90.0)
	for mi: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 320.0
		# THE MAGIC REACTOR'S LIGHTNING GLOBE: the little orb in the middle, and the
		# glass with the lightning in it (SHADER_lightning_globe), and a violet
		# light from it on what is round about.
		# (`plain`, for a ghost or an icon: as modelled. The globe's glass reads
		# the screen behind it, which an icon's own small viewport did not take.)
		if plain and String(mi.name).begins_with("lightning_orb"):
			continue
		if String(mi.name).begins_with("lightning_orb_center"):
			if _univ_core == null:
				_univ_core = ShaderMaterial.new()
				_univ_core.shader = load("res://shaders/SHADER_lightning_core.gdshader")
			mi.material_override = _univ_core
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		if String(mi.name).begins_with("lightning_orb"):
			if _univ_globe == null:
				_univ_globe = ShaderMaterial.new()
				_univ_globe.shader = load("res://shaders/SHADER_lightning_globe.gdshader")
				_univ_globe.render_priority = 3
			mi.material_override = _univ_globe
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# A BRIGHT LIGHT FROM THE CORE (the user: "the glowing core of the
			# reactor have a lens flare and a bright omni light"), throwing
			# shadows, so the housing round the globe holds most of it in and
			# what gets out lights the ground through its openings.
			var glow := OmniLight3D.new()
			glow.name = "GlobeLight"
			glow.light_color = Color(0.82, 0.55, 1.0)
			glow.light_energy = 6.0
			glow.omni_range = 18.0
			glow.omni_attenuation = 1.4
			glow.shadow_enabled = true
			glow.distance_fade_enabled = true
			glow.distance_fade_begin = 90.0
			glow.distance_fade_length = 30.0
			made.add_child(glow)
			glow.position = mi.position
			continue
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
	return line.kind


static func thick_of(line: Line) -> float:
	return float(UNIV[line.kind]["thick"])


static func item_of(line: Line) -> String:
	return String(UNIV[line.kind]["item"])


static func name_of(line: Line) -> String:
	return String(UNIV[line.kind]["name"])


## What a kind looks like, standing on its own lowest point. `plain`: the finest
## level only (a ghost, an icon).
static func model(kind: String, plain := false) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	body.position = Vector3(0, float(KINDS[kind]["stand"]), 0)
	body.scale = Vector3.ONE * SCALE
	root.add_child(body)
	body.add_child(_univ_model(kind, plain))
	return root

func _socket_list(kind: String) -> Array:
	# Four ports to a plate, each where the plate has it (PLATE_PORTS): left and
	# up from the plate's middle as it is seen from in front.
	var out: Array = []
	for plate: Array in KINDS[kind]["plates"]:
		var face: Vector3 = plate[0]
		var way: Vector3 = plate[1]
		var left := way.cross(Vector3.UP)
		for key: String in PLATE_PORTS:
			var where: Vector2 = PLATE_PORTS[key]
			out.append({"at": Vector3(0, float(KINDS[kind]["stand"]), 0) + (face + left * where.x + Vector3.UP * where.y - way * PLATE_IN) * SCALE,
				"way": way, "cable": null, "medium": key, "role": String(plate[2])})
	return out


## Stand a part at `at` (its foot). Returns its record.
func set_down(kind: String, at: Transform3D) -> Dev:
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
	dev.on = kind != "univ_reactor"
	dev.node = body
	dev.sockets = _socket_list(kind)
	if kind == "univ_pump":
		dev.wet = _half_under(at.origin, kind)
		dev.depth = _water_depth(at.origin)
	if kind == "univ_ciws":
		_ciws_fit(dev)
	if kind == "univ_pole":
		_pole_fit(dev)
	if BOXES.has(kind):
		dev.slots.resize(int(BOXES[kind]))
		dev.lid = body.find_child("box_lid", true, false) as Node3D
	if kind == "univ_reactor" or kind == "univ_ciws":
		# THE GLOW OF ITS HEAT laid over every part of it, from its foot up.
		if _heat_mat == null:
			_heat_mat = ShaderMaterial.new()
			_heat_mat.shader = load("res://shaders/SHADER_reactor_heat.gdshader")
		for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			mi.material_overlay = _heat_mat
			dev.hot.append(mi)
	add_child(body)
	body.global_transform = at
	body.set_meta(&"power_device", true)
	devices.append(dev)
	for grower in [get_node_or_null(^"../Flora"), get_node_or_null(^"../BerryBushes"), get_node_or_null(^"../Understory")]:
		if grower != null:
			# (Nothing grows under a part or within a good step of it: the grass and
			# ferns would stand up through it and hide its sockets and its cables.)
			var bare := Vector2((box[0] as Vector3).x, (box[0] as Vector3).z) * 0.5 + Vector2(1.1, 1.1)
			grower.call(&"clear_ground", at, bare)
	_tick = 0.0
	return dev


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
	if dev == _moving:
		_moving = null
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


## THE UNIVERSAL KIT'S FLOW, twice a second (with the water). WHAT REACHES WHAT:
## a part GIVES, from every OUTPUT plate, whatever reaches its INPUT plate
## (everything passes through every part, so they can be strung in a row) and
## whatever it makes itself (`_univ_makes`: the magic reactor all four, a pump unit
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
	var gone_up: Array = []
	for dev: Dev in reached:
		dev.has = reached[dev]
		var passing: Array = []
		for key: String in UNIV:
			if dev.has.has(key):
				passing.append(String(UNIV[key]["name"]).trim_suffix(" LINE"))
		var reaching := "nothing reaching it" if passing.is_empty() else "passing " + ", ".join(passing).to_lower()
		match dev.kind:
			"univ_reactor":
				# (Cooled only with water reaching it AND a cooling unit taking its steam.)
				dev.cooling = _coolers_of(dev) if dev.has.has("u_water") else 0
				var cooled := dev.cooling > 0
				if dev.on:
					var target := reactor_runs_at + (reactor_one_cooler - reactor_runs_at) * pow(cooler_keeps, dev.cooling - 1) if cooled else reactor_melts_at * 1.25
					dev.temp = move_toward(dev.temp, target, (reactor_heats if target > dev.temp else reactor_cools) * dt)
				else:
					dev.temp = move_toward(dev.temp, 20.0, reactor_cools * 0.4 * dt)
				dev.state = "off" if not dev.on else ("running" if cooled else ("about to go" if dev.temp > reactor_melts_at * 0.75 else "overheating"))
				dev.note = {"off": "off" if dev.temp < 60.0 else "off   ·   cooling down, %d°" % int(dev.temp),
					"running": "giving power, steam and waste   ·   %d°" % int(dev.temp),
					"overheating": ("OVERHEATING: %d°, no coolant water" if not dev.has.has("u_water")
						else "OVERHEATING: %d°, no cooling unit on its steam") % int(dev.temp),
					"about to go": "ABOUT TO GO: %d°" % int(dev.temp)}[dev.state]
				if dev.temp >= reactor_melts_at:
					gone_up.append(dev)
			"univ_pump":
				dev.state = "off" if not dev.on else ("dry" if not dev.wet else ("pumping" if dev.has.has("u_power") else "no power"))
				dev.note = {"off": "off", "dry": "not in the water", "pumping": "pumping water", "no power": "no power reaching it"}[dev.state]
				dev.pours = 1.0 if dev.state == "pumping" else 0.0
				dev.pumped += pump_litres * dt * dev.pours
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
			"univ_cooker":
				var powered := dev.has.has("u_power")
				if dev.raw > 0 and powered:
					dev.cook += dt / maxf(cooker_seconds, 0.1)
					while dev.cook >= 1.0 and dev.raw > 0:
						dev.cook -= 1.0
						dev.raw -= 1
						dev.ready += 1
					if dev.raw == 0:
						dev.cook = 0.0
				dev.state = ("cooking" if powered else "no power") if dev.raw > 0 else ("ready" if dev.ready > 0 else ("idle" if powered else "no power"))
				dev.note = {"cooking": "cooking   ·   %d raw in it, %d cooked" % [dev.raw, dev.ready],
					"no power": "no power reaching it" + ("   ·   %d raw in it waiting" % dev.raw if dev.raw > 0 else ""),
					"ready": "%d cooked, ready to take out" % dev.ready, "idle": "powered   ·   nothing in it"}[dev.state]
			"univ_ciws":
				# (Its state is its own business, every frame: `_ciws`.)
				if dev.temp >= reactor_melts_at:
					gone_up.append(dev)
			"univ_pole":
				dev.state = "lit" if dev.has.has("u_power") else "no power"
				dev.note = "lit" if dev.state == "lit" else "no power reaching it"
			"univ_cooler":
				dev.state = "condensing" if dev.has.has("u_steam") else "idle"
				dev.note = "condensing steam   ·   giving back %.1f L/s of water" % cooler_returns if dev.state == "condensing" else "no steam reaching it"
			"univ_magic":
				dev.note = "a source of power, steam, waste and water"
				dev.state = "on"
	for dev: Dev in gone_up:
		if dev.kind == "univ_ciws":
			# (A turret is not a reactor: it blows itself up, and that is all.)
			Fx.spawn(self, "explosion_large", dev.node.global_position + Vector3(0, 5.0, 0), 1.6)
			_destroy(dev, true)
		else:
			detonate(dev)


## What a universal part makes itself, given what is `reaching` its input.
func _univ_makes(dev: Dev, reaching: Dictionary) -> Dictionary:
	match dev.kind:
		"univ_magic":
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
		"univ_cooler":
			if reaching.has("u_steam"):
				return {"u_water": true}
		"univ_ciws":
			if reaching.has("u_water") and dev.temp > CIWS_STEAMS_AT:
				return {"u_steam": true}
	return {}


## How many cooling units a fusion reactor's steam reaches: along steam lines
## from its outputs, into parts by their inputs and on out of theirs (a chain of
## them, or through junctions), each counted once.
func _coolers_of(reactor: Dev) -> int:
	var seen := {reactor: true}
	var edge: Array = [reactor]
	var n := 0
	while not edge.is_empty():
		var from: Dev = edge.pop_back()
		for socket: Dictionary in from.sockets:
			var line: Variant = socket["cable"]
			if line == null or String(socket.get("role", "")) != "out" or String(socket["medium"]) != "u_steam":
				continue
			for end: Dictionary in (line as Line).ends:
				var to: Variant = end.get("dev")
				if to == null or seen.has(to) or String((to as Dev).sockets[int(end["socket"])].get("role", "")) != "in":
					continue
				seen[to] = true
				edge.append(to)
				n += 1 if (to as Dev).kind == "univ_cooler" else 0
	return n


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
## THE MAGIC REACTOR'S CORE, SEEN, FLARES (LensFlare): when it is on the screen,
## in front, and not hidden. Hidden by anything solid between (its own body
## left out: its box holds the core), and by its own housing, which is a ring
## standing across its X: the core is seen through the ring's opening, square
## on to it, and less and less as the eye goes round to its side. Fainter far
## off; eased in and out so it does not blink.
func _flare_for(dev: Dev, delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var core := dev.node.find_child("lightning_orb_center", true, false) as Node3D
	if cam == null or core == null or _flare == null:
		return
	var at := core.global_position
	var want := 0.0
	if not cam.is_position_behind(at) and not _menus():
		var to := at - cam.global_position
		var far := to.length()
		var through := absf(to.normalized().dot(dev.node.global_basis.x.normalized()))
		want = smoothstep(0.55, 0.9, through) * (1.0 - smoothstep(45.0, 140.0, far))
		if want > 0.0:
			var q := PhysicsRayQueryParameters3D.create(cam.global_position, at)
			var skip: Array[RID] = [dev.node.get_rid()]
			if _explorer is CollisionObject3D:
				skip.append((_explorer as CollisionObject3D).get_rid())
			q.exclude = skip
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				want = 0.0
	var shown := move_toward(float(dev.node.get_meta(&"flare", 0.0)), want, delta * 4.0)
	dev.node.set_meta(&"flare", shown)
	if shown > 0.0:
		var flicker := 0.85 + 0.15 * randf()
		_flare.shine(cam.unproject_position(at), shown * flicker, Color(0.8, 0.5, 1.0))


## A LIGHT POLE MADE READY: its pole's material its own (so its glow is its
## own to turn up and down), out to start with, and its light under the head:
## an omni light, no shadows, of the lamps' colour, faded out far off.
func _pole_fit(dev: Dev) -> void:
	var pole := dev.node.find_child("light_pole", true, false) as MeshInstance3D
	if pole != null and pole.mesh != null:
		var mat := pole.get_active_material(0)
		if mat is BaseMaterial3D:
			var own := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			own.emission_enabled = true
			own.emission_energy_multiplier = 0.0
			pole.material_override = own
			dev.gun["glow"] = own
	var lamp := OmniLight3D.new()
	lamp.name = "PoleLight"
	lamp.light_color = POLE_COLOR
	lamp.light_energy = 0.0
	lamp.omni_range = pole_range
	lamp.omni_attenuation = 1.1
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 110.0
	lamp.distance_fade_length = 30.0
	lamp.visible = false
	var body := dev.node.find_child("Body", true, false) as Node3D
	(body if body != null else dev.node).add_child(lamp)
	lamp.position = POLE_LIGHT_AT
	dev.gun["light"] = lamp
	dev.gun["level"] = 0.0
	dev.gun["strike"] = 0.0


## THE LAMPS' GLOW AND THE LIGHT, AS ONE (the user: "linked omni light no
## shadow coordinated with the emission channel"): one level, 0..1, toward lit
## while power reaches it, and both read off it. Coming on, it catches with a
## flicker or two, as a lamp does.
## Where every light pole that is lit stands (SCRIPT_stealth.gd: a light at
## night is a comfort, and is seen).
func lit_poles() -> Array:
	var out := []
	for dev: Dev in devices:
		if dev.kind == "univ_pole" and dev.state == "lit" and is_instance_valid(dev.node):
			out.append(dev.node.global_position)
	return out


func _pole(dev: Dev, delta: float) -> void:
	var want := 1.0 if dev.state == "lit" else 0.0
	var level := float(dev.gun.get("level", 0.0))
	if want > level and level < 0.01:
		dev.gun["strike"] = 0.45
	level = move_toward(level, want, delta * pole_rate)
	dev.gun["level"] = level
	var shown := level
	var strike := float(dev.gun.get("strike", 0.0))
	if strike > 0.0:
		dev.gun["strike"] = strike - delta
		shown *= 0.25 if fmod(strike, 0.15) < 0.05 else 1.0
	var glow: BaseMaterial3D = dev.gun.get("glow")
	if glow != null:
		glow.emission_energy_multiplier = pole_glow * shown
	var lamp: OmniLight3D = dev.gun.get("light")
	if lamp != null:
		lamp.light_energy = pole_energy * shown
		lamp.visible = shown > 0.005


func _univ_show(delta: float) -> void:
	for dev: Dev in devices:
		if dev.kind == "univ_reactor":
			_strain(dev)
			continue
		if dev.kind == "univ_ciws":
			_ciws(dev, delta)
			_strain(dev)
			continue
		if dev.kind == "univ_pole":
			_pole(dev, delta)
			continue
		if dev.kind == "univ_cooker":
			# (Steam off its top while it cooks.)
			var cooking := dev.state == "cooking"
			if cooking and not is_instance_valid(dev.vapor):
				dev.vapor = Fx.spawn(dev.node, "steam_vent", Vector3(0, 4.05, 0), 0.6)
			elif not cooking and is_instance_valid(dev.vapor):
				Fx.stop(dev.vapor)
				dev.vapor = null
			continue
		if dev.kind == "univ_cooler":
			# (Vapour off its top while it condenses; let die away, not cut, when it stops.)
			var on := dev.state == "condensing"
			if on and not is_instance_valid(dev.vapor):
				dev.vapor = Fx.spawn(dev.node, "steam_vent", Vector3(0, 3.1, 0), 1.2)
			elif not on and is_instance_valid(dev.vapor):
				Fx.stop(dev.vapor)
				dev.vapor = null
			continue
		if dev.kind == "univ_magic":
			# (The globe's light flickers with the lightning in it.)
			var glow := dev.node.find_child("GlobeLight", true, false) as OmniLight3D
			if glow != null:
				glow.light_energy = lerpf(glow.light_energy, randf_range(4.0, 8.0), clampf(delta * 18.0, 0.0, 1.0))
				# (Its shadows only near: past the first stretch of distance, where
				# the models' own finest levels hand over, it lights without them.)
				var eye := get_viewport().get_camera_3d()
				glow.shadow_enabled = eye != null and eye.global_position.distance_to(glow.global_position) < SHADOW_NEAR
			_flare_for(dev, delta)
			continue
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


## A part broken up: bits of machine thrown and a cloud of dust, where it stood.
func _wreckage(dev: Dev, pieces := 16, speed := 5.5) -> void:
	var at := dev.node.global_position + Vector3(0, float((KINDS[dev.kind]["box"][0] as Vector3).y) * 0.5, 0)
	MechDebris.burst(self, at, pieces, speed)
	Fx.spawn(self, "dust_cloud", dev.node.global_position + Vector3(0, 0.2, 0), 1.6)


## A FUSION REACTOR NEAR ITS LIMIT SHOWS IT. From a little over half way to going
## up: it SHAKES (a small hard shake, thrown about anew every frame), it LETS
## OFF STEAM (one jet from its top, three by the end, bigger as it gets worse),
## and it GLOWS, a light in it dull red to white-hot. All stop as it cools.
func _strain(dev: Dev) -> void:
	var danger := clampf((dev.temp - reactor_melts_at * 0.55) / (reactor_melts_at * 0.45), 0.0, 1.0)
	var model := dev.node.get_child(0) as Node3D
	var heat := clampf((dev.temp - 420.0) / (reactor_melts_at - 420.0), 0.0, 1.0)
	if absf(heat - float(dev.node.get_meta(&"heat", -1.0))) > 0.003:
		dev.node.set_meta(&"heat", heat)
		var foot := dev.node.global_position.y
		var tall := float((KINDS[dev.kind]["box"][0] as Vector3).y)
		for mi: MeshInstance3D in dev.hot:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter(&"heat", heat)
				mi.set_instance_shader_parameter(&"foot", foot)
				mi.set_instance_shader_parameter(&"tall", tall)
	var lamp := dev.node.get_node_or_null(^"HeatGlow") as OmniLight3D
	if heat > 0.03 and lamp == null:
		lamp = OmniLight3D.new()
		lamp.name = "HeatGlow"
		lamp.position = Vector3(0, 2.6, 0)
		lamp.shadow_enabled = false
		lamp.omni_attenuation = 1.3
		dev.node.add_child(lamp)
	if lamp != null:
		lamp.visible = heat > 0.03
		var run := [Color(0.55, 0.05, 0.0), Color(1.0, 0.24, 0.02), Color(1.0, 0.62, 0.12), Color(1.0, 0.92, 0.62), Color(1.0, 1.0, 0.96)]
		var along := heat * float(run.size() - 1)
		var i := mini(int(along), run.size() - 2)
		lamp.light_color = (run[i] as Color).lerp(run[i + 1], along - float(i))
		lamp.light_energy = lerpf(0.4, 9.0, heat * heat)
		lamp.omni_range = lerpf(5.0, 26.0, heat)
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
	model.position = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * 0.03 * hard
	model.rotation = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * deg_to_rad(0.6) * hard
	# (One jet to begin with, SEVEN by the end: round its top and out of its sides.)
	var wanted := 1 + mini(int(danger * 7.0), 6)
	while dev.steam.size() < wanted:
		var k := dev.steam.size()
		var a := TAU * float(k) * 0.381966 + 0.6          # (each a golden turn round from the last)
		var wide := 0.6 + 0.25 * float(k % 3)
		var jet := Fx.spawn(dev.node, "steam_jet", Vector3(cos(a) * wide, 4.2 + 0.35 * float(k % 3), sin(a) * wide), 1.3)
		if jet == null:
			break
		jet.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)          # (leaning outward)
		dev.steam.append(jet)
	for jet: Node3D in dev.steam:
		if is_instance_valid(jet):
			jet.scale = Vector3.ONE * lerpf(0.8, 1.8, danger)


# ------------------------------------------------------------ the CIWS turret

static var _ciws_dot: Texture2D


## A soft round dot, for the motes.
static func _soft_dot() -> Texture2D:
	if _ciws_dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 32
		t.height = 32
		_ciws_dot = t
	return _ciws_dot


## A rod of light (a cylinder a metre long, stretched between two points).
func _ciws_rod(colour: Color, energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 10
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(colour.r * energy, colour.g * energy, colour.b * energy, colour.a)
	mat.disable_fog = true
	cyl.material = mat
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = false
	return mi


## What a turret has besides its model: its ball found, the motes that gather at
## its lens ("purple/white particles gather at aperture before firing like a
## charging sequence"), the light there, and THE BEAM ("make the beam purple
## with a white core"): a white rod in a wider violet one.
func _ciws_fit(dev: Dev) -> void:
	var ball := dev.node.find_child("ciws_turret", true, false) as Node3D
	if ball == null:
		return
	var motes := GPUParticles3D.new()
	motes.name = "Gather"
	motes.amount = 140
	motes.lifetime = 0.75
	motes.emitting = false
	motes.local_coords = true
	motes.position = CIWS_LENS
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 1.7
	pm.gravity = Vector3.ZERO
	pm.radial_velocity_min = -2.4
	pm.radial_velocity_max = -2.1
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.5, 0.1, 1.0))
	ramp.add_point(0.65, Color(0.72, 0.3, 1.0))
	ramp.set_color(2, Color(1.0, 0.95, 1.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_initial_ramp = ramp_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.35, Color(1, 1, 1, 1))
	fade.set_color(2, Color(1, 1, 1, 1))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	motes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.2, 0.2)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = _soft_dot()
	qm.albedo_color = Color(1.5, 1.5, 1.5, 1.0)
	qm.disable_fog = true
	quad.material = qm
	motes.draw_pass_1 = quad
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.add_child(motes)
	var lamp := OmniLight3D.new()
	lamp.name = "LensLight"
	lamp.light_color = Color(0.7, 0.35, 1.0)
	lamp.light_energy = 0.0
	lamp.omni_range = 12.0
	lamp.position = CIWS_LENS + Vector3(0, 0, 0.5)
	ball.add_child(lamp)
	var core := _ciws_rod(Color(1.0, 1.0, 1.0, 1.0), 3.0)
	core.name = "BeamCore"
	var sheath := _ciws_rod(Color(0.6, 0.15, 1.0, 0.55), 2.2)
	sheath.name = "BeamSheath"
	var struck := OmniLight3D.new()
	struck.name = "BeamEnd"
	struck.light_color = Color(0.75, 0.45, 1.0)
	struck.omni_range = 16.0
	struck.top_level = true
	struck.visible = false
	for n: Node in [core, sheath, struck]:
		dev.node.add_child(n)
	dev.gun = {"ball": ball, "motes": motes, "lamp": lamp, "core": core, "sheath": sheath, "struck": struck,
		"gather": 0.0, "fire": 0.0, "rest": 0.0, "aimed": false, "volleys": 0}


## What a turret would shoot at now: the Watcher, there and near enough. Null if nothing.
func _ciws_target(dev: Dev) -> Node3D:
	# (There are several, SCRIPT_watchers.gd: the nearest that is there.)
	var best: Node3D = null
	var best_far := ciws_range
	for w: Node in get_tree().get_nodes_in_group(Watcher.GROUP):
		if not (w is Node3D) or float(w.get("presence")) < 0.6 or not w.has_method(&"eye_at"):
			continue
		var far := (w.call(&"eye_at") as Vector3).distance_to(dev.node.global_position)
		if far <= best_far:
			best_far = far
			best = w as Node3D
	return best


## A turret, every frame: it turns to what it shoots at, gathers, fires, rests;
## it heats doing it, and cools (see `ciws_range` above).
func _ciws(dev: Dev, delta: float) -> void:
	var gun := dev.gun
	if gun.is_empty() or not is_instance_valid(gun["ball"]):
		return
	var ball: Node3D = gun["ball"]
	var powered := dev.has.has("u_power")
	var cooled := dev.has.has("u_water")
	var target: Node3D = _ciws_target(dev) if powered else null
	var lens := ball.global_transform * CIWS_LENS
	var at := Vector3.ZERO
	gun["aimed"] = false
	if target != null:
		at = target.call(&"eye_at")
		var want := Basis.looking_at(at - ball.global_position, Vector3.UP, true)
		var now := ball.global_basis.orthonormalized()
		var off := now.z.angle_to(want.z)
		ball.global_basis = now.slerp(want, minf(ciws_turns * delta / maxf(off, 0.001), 1.0))
		gun["aimed"] = off < 0.06
	var firing := float(gun["fire"]) > 0.0
	if target == null:
		# (Nothing there, or no power: what it had gathered is let go.)
		gun["gather"] = 0.0
		gun["fire"] = 0.0
		firing = false
	elif firing:
		gun["fire"] = float(gun["fire"]) - delta
		target.call(&"shot", delta)
		if float(gun["fire"]) <= 0.0:
			gun["rest"] = ciws_rests
			# (A whole volley on it and it is gone, whatever it had had before.)
			if target.has_method(&"scare"):
				target.call(&"scare")
	elif float(gun["rest"]) > 0.0:
		gun["rest"] = float(gun["rest"]) - delta
	elif bool(gun["aimed"]):
		gun["gather"] = float(gun["gather"]) + delta
		if float(gun["gather"]) >= ciws_gathers:
			gun["gather"] = 0.0
			gun["fire"] = ciws_fires
			gun["volleys"] = int(gun["volleys"]) + 1
			firing = true
	var gathering := float(gun["gather"]) > 0.0
	# HEAT: by how long it fires and how often; shed to its water, or hardly.
	if firing:
		dev.temp += ciws_heats * delta
	elif gathering:
		dev.temp += ciws_heats * 0.33 * delta
	dev.temp = maxf(dev.temp - (ciws_cools if cooled else ciws_cools_dry) * delta, 20.0)
	dev.state = "no power" if not powered else ("firing" if firing else ("gathering" if gathering else ("tracking" if target != null else "watching")))
	var heat := "   ·   %d°%s" % [int(dev.temp), "" if cooled else ", NO COOLANT WATER"] if dev.temp > 60.0 or not cooled else ""
	dev.note = {"no power": "no power reaching it", "firing": "FIRING", "gathering": "gathering to fire", "tracking": "turning to it",
		"watching": "armed   ·   watching"}[dev.state] + heat
	# What shows of it.
	var motes: GPUParticles3D = gun["motes"]
	var share := clampf(float(gun["gather"]) / maxf(ciws_gathers, 0.01), 0.0, 1.0)
	motes.emitting = gathering
	motes.amount_ratio = clampf(0.2 + share * 0.8, 0.0, 1.0)
	motes.speed_scale = 0.8 + share * 1.2
	var lamp: OmniLight3D = gun["lamp"]
	lamp.light_energy = move_toward(lamp.light_energy, 9.0 if firing else share * share * 5.0, delta * 30.0)
	var core: MeshInstance3D = gun["core"]
	var sheath: MeshInstance3D = gun["sheath"]
	var struck: OmniLight3D = gun["struck"]
	core.visible = firing
	sheath.visible = firing
	struck.visible = firing
	if firing:
		var along := at - lens
		var length := along.length()
		if length > 0.01:
			var up := along / length
			var side := up.cross(Vector3.RIGHT if absf(up.y) > 0.9 else Vector3.UP).normalized()
			var turn := Basis(side, up, side.cross(up))
			var beat := 1.0 + 0.18 * sin(Time.get_ticks_msec() * 0.06) + randf_range(-0.08, 0.08)
			core.global_transform = Transform3D(turn * Basis.from_scale(Vector3(0.07 * beat, length, 0.07 * beat)), lens + along * 0.5)
			sheath.global_transform = Transform3D(turn * Basis.from_scale(Vector3(0.3 * beat, length, 0.3 * beat)), lens + along * 0.5)
		struck.global_position = at
		struck.light_energy = randf_range(5.0, 9.0)


## A FUSION REACTOR GOES UP: the blast and its mushroom cloud (Blast), and IT
## TAKES THE EQUIPMENT WITH IT: every part within `blast_wrecks` of it, and
## every part on its lines however far the run (the surge goes down the line),
## blows up, the nearest first and the rest as the blast reaches them, the lines
## on them burnt away, nothing given back. Another fusion reactor caught in it
## goes up in its turn. Fire is left burning where it stood (`_blaze_at`), and
## whoever is near is thrown high, and then hurt by how near: YOU WERE VAPORIZED.
func detonate(reactor: Dev) -> void:
	if reactor.node.has_meta(&"gone_up"):
		return
	reactor.node.set_meta(&"gone_up", true)
	var at := reactor.node.global_position
	Blast.detonate(self, at)
	_white_out(at)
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
		var wait := minf(dev.node.global_position.distance_to(at) / 45.0, 1.6) + randf() * 0.25
		get_tree().create_timer(wait).timeout.connect(func() -> void:
			if not devices.has(dev):
				return
			if dev.kind == "univ_reactor":
				detonate(dev)
			else:
				_destroy(dev, true))
	_blaze_at(at)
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


static func _thousands(litres: float) -> String:
	var whole := str(int(litres))
	var out := ""
	for i in whole.length():
		if i > 0 and (whole.length() - i) % 3 == 0:
			out += ","
		out += whole[i]
	return out


## The parts joined to `dev` by lines, however far along (itself left out).
func _network_of(dev: Dev) -> Array:
	var seen := {dev: true}
	var edge: Array = [dev]
	var out: Array = []
	while not edge.is_empty():
		var from: Dev = edge.pop_back()
		for sock: Dictionary in from.sockets:
			var line: Variant = sock["cable"]
			if line == null:
				continue
			for end: Dictionary in (line as Line).ends:
				var other: Variant = end.get("dev")
				if other != null and not seen.has(other):
					seen[other] = true
					out.append(other)
					edge.append(other)
	return out


## THE SCREEN GOES WHITE (the user: "make screen turn bright white during fusion
## explosion (fast fade to white)"): from wherever it is seen, a quick rise to
## white, held a moment, then let go slowly. Full white within 150 metres of it,
## less the further off, none past 600.
func _white_out(at: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	var far := cam.global_position.distance_to(at) if cam != null else 0.0
	var peak := clampf(1.0 - (far - 150.0) / 450.0, 0.0, 1.0)
	if peak <= 0.0:
		return
	if _white == null:
		var top := CanvasLayer.new()
		top.layer = 120
		add_child(top)
		_white = ColorRect.new()
		_white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_white.color = Color(1, 1, 1, 0)
		top.add_child(_white)
	var fade := create_tween()
	fade.tween_property(_white, ^"color:a", peak, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_interval(0.45)
	fade.tween_property(_white, ^"color:a", 0.0, 2.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## A part blown to bits: its own explosion (if `bang`), its pieces, the lines on
## it burnt away (not coiled back into the bag), and it gone.
func _destroy(dev: Dev, bang: bool) -> void:
	if bang:
		var size := float((KINDS[dev.kind]["box"][0] as Vector3).length())
		var at := dev.node.global_position
		Fx.spawn(self, "explosion_fiery" if randf() < 0.5 else "explosion_medium", at + Vector3(0, size * 0.3, 0), clampf(size * 1.1, 1.6, 4.5))
		Fx.spawn(self, "explosion_sparks", at + Vector3(0, size * 0.3, 0), 2.0)
		_wreckage(dev, 28, 17.0)
	for jet: Node3D in dev.steam:
		if is_instance_valid(jet):
			Fx.stop(jet)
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
			for end: Dictionary in c.ends:
				var other: Variant = end.get("dev")
				if other != null and other != dev:
					(other as Dev).sockets[int(end["socket"])]["cable"] = null
			cables.erase(c)
			_stamp += 1
		socket["cable"] = null
	remove(dev)


## THE FIRE A BLAST LEAVES (the user: "have the explosion from the reactor make a
## localized fire that doesnt spread ... slowly dissipate over time ... and hurt
## the player"): a big fire where the reactor stood and a ring of low fires
## round it out to `blast_fire`, on the ground whatever is there to burn (it is
## the reactor's own wreck burning, not the wood: SCRIPT_wildfire.gd is not
## asked). Each dies slowly down over `blast_fire_lasts` (give or take) and
## goes out.
func _blaze_at(at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var spots: Array = [[at, "bonfire", 2.2, 3.2]]
	for k in 9:
		var a := rng.randf() * TAU
		var far := lerpf(0.35, 1.0, sqrt(rng.randf())) * blast_fire
		var p := at + Vector3(cos(a), 0, sin(a)) * far
		spots.append([p, "ground_fire" if k % 3 != 0 else "bonfire", rng.randf_range(1.2, 2.0), 2.2])
	for spot: Array in spots:
		var p: Vector3 = spot[0]
		var g := _ground(p)
		p.y = g if g > -1e8 else at.y
		var node := Fx.spawn(self, String(spot[1]), p, float(spot[2]))
		if node == null:
			continue
		for light: OmniLight3D in node.find_children("*", "OmniLight3D", true, false):
			light.set_meta(&"full", light.light_energy)
		_blaze.append({"node": node, "at": p, "reach": float(spot[3]), "age": 0.0,
				"lasts": blast_fire_lasts * rng.randf_range(0.75, 1.15)})


## The blast's fires dying down (fewer flames, less light) and going out; and
## whoever stands in one burnt, by how near its middle and how much is left of it.
func _blazing(delta: float) -> void:
	if _blaze.is_empty():
		return
	var worst := 0.0
	for i in range(_blaze.size() - 1, -1, -1):
		var fire: Dictionary = _blaze[i]
		fire["age"] = float(fire["age"]) + delta
		var left := 1.0 - float(fire["age"]) / float(fire["lasts"])
		var node: Node3D = fire["node"]
		if left <= 0.0 or not is_instance_valid(node):
			Fx.stop(node)
			_blaze.remove_at(i)
			continue
		# (Slow at first, the last of it quicker: a fire burning down.)
		var strength := sqrt(left)
		for child in node.find_children("*", "", true, false):
			if child is GPUParticles3D:
				(child as GPUParticles3D).amount_ratio = clampf(strength, 0.05, 1.0)
			elif child is OmniLight3D:
				(child as OmniLight3D).light_energy = float(child.get_meta(&"full", 1.0)) * strength
		if _explorer != null:
			var to := _explorer.global_position - (fire["at"] as Vector3)
			var reach := float(fire["reach"]) * lerpf(0.5, 1.0, strength)
			if absf(to.y) < 3.0:
				var d := Vector2(to.x, to.z).length()
				# (In it, its full; within as far again, the heat off it, under half.)
				var heat := 1.0 if d < reach else clampf(1.0 - (d - reach) / reach, 0.0, 1.0) * 0.4
				worst = maxf(worst, heat * strength)
	if worst > 0.0 and not Vitals.debug and not UniTruck.driving:
		var vitals := get_node_or_null(^"../Vitals")
		if vitals != null:
			vitals.call(&"hurt", blast_fire_harm * worst * delta, "YOU BURNED")


## IS A CHEST LOOKED AT (within reach)? A storage box set down, or the crate the
## shuttle dropped where it fell.
func chest_at(from: Vector3, dir: Vector3) -> bool:
	for crate: Node in get_tree().get_nodes_in_group(CargoBox.GROUP):
		if bool(crate.call(&"can_use", from, dir)):
			return true
	var hit := _ray(from, dir, reach)
	var dev: Dev = _device_of(hit["collider"]) if not hit.is_empty() else null
	return dev != null and BOXES.has(dev.kind)


## THE CHEST LOOKED AT, TAKEN UP, IF IT IS EMPTY: one thing in one slot of the
## bag. With anything in it, it stays (`not_empty_until`: that is said), and so
## it does without a slot in the bag for it (`no_room_until`). True if it was
## taken.
var no_room_until := 0
var not_empty_until := 0


## Is this a box with anything in it?
func box_holds(dev: Dev) -> bool:
	if dev == null or not BOXES.has(dev.kind):
		return false
	for stack: Variant in dev.slots:
		if stack != null:
			return true
	return false


func take_chest(from: Vector3, dir: Vector3) -> bool:
	if not chest_at(from, dir):
		return false
	for crate: Node in get_tree().get_nodes_in_group(CargoBox.GROUP):
		if bool(crate.call(&"can_use", from, dir)):
			if bool(crate.call(&"has_loot")):
				not_empty_until = Time.get_ticks_msec() + 2500
				return false
			crate.call(&"strike", from, dir)
			if not bool(crate.get(&"taken")):
				no_room_until = Time.get_ticks_msec() + 2500
			return bool(crate.get(&"taken"))
	var before := devices.size()
	_strike(from, dir, reach)
	return devices.size() < before


## The other button's name, for a hint: by what is being played with.
static func other_button() -> String:
	return "LT" if PadNav.present() else ("DEL" if DisplayServer.is_touchscreen_available() else "RIGHT CLICK")


## What is looked at, taken away: true if anything was.
var removed_what := "metal"      # what `remove_at` last took away: "metal" or "wood"


func remove_at(from: Vector3, dir: Vector3) -> bool:
	removed_what = "metal"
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
			removed_what = "wood"
			var at: Vector3 = hit["position"] if not hit.is_empty() else from + dir.normalized() * 2.0
			MechDebris.burst(self, at, 10, 4.0)
			Fx.spawn(self, "dust_cloud", at, 1.3)
			return true
	return false


# ------------------------------------------------------------------ moving a part

## MOVE (the user: "make 'move' happen"): the part looked at lifts and follows
## where you look, a see-through ghost of itself (blue where it can go, red where
## it cannot), facing the way it did (the turn key turns it); every line plugged
## into it STAYS PLUGGED, paying out behind it or taking its slack in as it goes
## (as an end in hand does: `_step_cable`), up to `cable_most`, past which the
## plug is pulled out and lies where it was. The use button or the move button
## sets it down; the other button (right click, the left trigger) puts it back.
## A PIECE OF BUILDING looked at is taken into the hand instead, its ghost
## where you look, to be set down again (Building.lift).
## True if there was something to move.
func move_at(from: Vector3, dir: Vector3) -> bool:
	if _menus() or carrying() or _moving != null:
		return false
	var hit := _ray(from, dir, reach)
	if not hit.is_empty():
		var dev := _device_of(hit["collider"])
		if dev != null:
			# (Nor is a box with anything in it moved.)
			if box_holds(dev):
				not_empty_until = Time.get_ticks_msec() + 2500
				return true
			_start_move(dev)
			return true
	var building := get_node_or_null(^"../Building")
	if building != null and building.has_method(&"lift"):
		return bool(building.call(&"lift", from, dir, reach))
	return false


func _start_move(dev: Dev) -> void:
	_moving = dev
	_moving_from = dev.node.global_transform
	_moving_yaw = dev.node.global_basis.get_euler().y
	_moving_turns = 0
	_moving_ok = true
	_moving_why = ""
	_moving_layer = dev.node.collision_layer
	dev.node.collision_layer = 0
	_moving_over = {}
	for mi: MeshInstance3D in dev.node.find_children("*", "MeshInstance3D", true, false):
		_moving_over[mi] = mi.material_overlay
	_tint_moving()
	for socket: Dictionary in dev.sockets:
		if socket["cable"] != null:
			_wake(socket["cable"] as Line)
	_tick = 0.0


## Where the part being moved goes this frame, and whether it can stay there.
func _move_step() -> void:
	if _moving == null:
		return
	if not devices.has(_moving) or not is_instance_valid(_moving.node):
		_moving = null
		return
	if _menus():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var plan := aim_move(_moving.kind, cam.global_position, -cam.global_basis.z)
	var was_ok := _moving_ok
	if plan.is_empty():
		_moving_ok = false
		_moving_why = "NOTHING TO STAND ON"
	else:
		_moving.node.global_transform = plan["at"]
		_moving_ok = bool(plan["free"])
		_moving_why = String(plan["why"])
	if was_ok != _moving_ok:
		_tint_moving()
	# (Its lines kept awake while it moves, so they follow it.)
	for socket: Dictionary in _moving.sockets:
		var line: Variant = socket["cable"]
		if line != null:
			var c: Line = line
			if not c.live:
				_wake(c)
			c.still = 0.0
			c.age = 0.0


## Where the part being moved would go for someone at `from` looking along
## `dir`: as `aim`, but facing as it did (and turned), and clear of everything
## but itself. {} if nowhere; else "at", "free" and "why" (why it cannot).
func aim_move(kind: String, from: Vector3, dir: Vector3) -> Dictionary:
	var hit := _ray(from, dir, reach)
	if hit.is_empty():
		return {}
	var at: Vector3 = hit["position"]
	var why := ""
	if (hit["normal"] as Vector3).y <= Building.FLAT_NORMAL:
		why = "GROUND TOO STEEP"
	var wide := maxf((KINDS[kind]["box"][0] as Vector3).x, (KINDS[kind]["box"][0] as Vector3).z)
	if _device_of(hit["collider"]) != null:
		why = "IN THE WAY OF ANOTHER PART"
	for dev: Dev in devices:
		if dev == _moving:
			continue
		var other: Vector3 = (KINDS[dev["kind"]]["box"][0] as Vector3)
		if ((dev["node"] as Node3D).global_position - at).length() < (wide + maxf(other.x, other.z)) * 0.5 + 0.3:
			why = "TOO CLOSE TO ANOTHER PART"
	if kind == "univ_pump" and not _half_under(at, kind):
		why = "PUMP MUST BE SUBMERGED"
	var facing := _moving_yaw + float(_moving_turns) * deg_to_rad(15.0)
	return {"at": Transform3D(Basis(Vector3.UP, facing), at), "free": why == "", "why": why}


## The part being moved drawn as a ghost of itself: blue where it can go, red
## where it cannot.
func _tint_moving() -> void:
	if _moving == null:
		return
	for mi: MeshInstance3D in _moving_over:
		if is_instance_valid(mi):
			mi.material_overlay = _ghost_ok if _moving_ok else _ghost_no


## Done moving: set down where it is (`keep`), or put back where it was.
func _end_move(keep: bool) -> void:
	var dev := _moving
	_moving = null
	if dev == null or not is_instance_valid(dev.node):
		return
	if not keep:
		dev.node.global_transform = _moving_from
	for mi: MeshInstance3D in _moving_over:
		if is_instance_valid(mi):
			mi.material_overlay = _moving_over[mi]
	_moving_over = {}
	dev.node.collision_layer = _moving_layer
	var at := dev.node.global_transform
	if dev.kind == "univ_pump":
		dev.wet = _half_under(at.origin, dev.kind)
		dev.depth = _water_depth(at.origin)
	if keep:
		var box: Array = KINDS[dev.kind]["box"]
		for grower in [get_node_or_null(^"../Flora"), get_node_or_null(^"../BerryBushes"), get_node_or_null(^"../Understory")]:
			if grower != null:
				var bare := Vector2((box[0] as Vector3).x, (box[0] as Vector3).z) * 0.5 + Vector2(1.1, 1.1)
				grower.call(&"clear_ground", at, bare)
		Fx.spawn(self, "dust_cloud", at.origin + Vector3(0, 0.15, 0), 0.9)
	for socket: Dictionary in dev.sockets:
		if socket["cable"] != null:
			_wake(socket["cable"] as Line)
	_tick = 0.0


## Is a part being moved.
func moving() -> bool:
	return _moving != null


## Which end of `cable` is plugged into the part being moved, to pay out and
## take in as it goes: 0 or 1, or -1 (neither, or both: a line from the part
## back into itself goes with it as it is).
func _moved_end(cable: Line) -> int:
	if _moving == null:
		return -1
	var a: bool = cable.ends[0].get("dev") == _moving
	var b: bool = cable.ends[1].get("dev") == _moving
	if a == b:
		return -1
	return 0 if a else 1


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
	# A STORAGE BOX IS TAKEN DOWN ONLY EMPTY (the user: "chests should only be
	# able to be moved when empty"): with anything in it, it stays, and that is
	# said. Nor is it taken down if there is no slot for the box itself.
	if BOXES.has(dev.kind) and _bag != null:
		if box_holds(dev):
			not_empty_until = Time.get_ticks_msec() + 2500
			return true
		if int(_bag.add(String(dev["kind"]), 1)) > 0:
			no_room_until = Time.get_ticks_msec() + 2500
			return true
	elif _bag != null:
		_bag.add(String(dev["kind"]), 1)
	_wreckage(dev)
	remove(dev)
	return true


func _ray(from: Vector3, dir: Vector3, far: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * far)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


# ------------------------------------------------------------------ what the use button would do

## What using would do for someone at `from` looking along `dir`: {} for nothing,
## else "do" (plug / start / take / drop) and what it needs.
func _aim(from: Vector3, dir: Vector3) -> Dictionary:
	if _menus():
		return {}
	if _moving != null:
		return {"do": "set_moved"}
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
	# THE MULTI COOKER, with nothing in hand to plumb with: what is cooked comes
	# out of it, what is raw in the bag goes in.
	if dev != null and dev.kind == "univ_cooker" and not _holding_cable() and (dev.ready > 0 or _cooker_takes(dev) > 0):
		return {"do": "cook", "dev": dev}
	# THE STORAGE BOX: opened.
	if dev != null and BOXES.has(dev.kind) and not _holding_cable():
		return {"do": "store", "dev": dev}
	# A part with a switch, and nothing in hand to plumb or build with: its switch.
	if dev != null and SWITCHED.has(dev.kind) and holding() == "" and not _holding_cable():
		return {"do": "switch", "dev": dev}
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


## How many raw cuts from the bag a multi cooker would take now.
func _cooker_takes(dev: Dev) -> int:
	if _bag == null:
		return 0
	var room := cooker_holds - dev.raw - dev.ready
	var have := 0
	for id: String in COOKS:
		have += _bag.count_of(id)
	return clampi(have, 0, maxi(room, 0))


## A MULTI COOKER USED: what is cooked in it goes to the bag (what the bag has
## no room for stays in it), then the raw cuts in the bag go into it.
func cooker_use(dev: Dev) -> void:
	if _bag == null:
		return
	if dev.ready > 0:
		dev.ready = int(_bag.add("steak", dev.ready))
	var takes := _cooker_takes(dev)
	if takes > 0 and _bag.take("beef", takes):
		dev.raw += takes
	_tick = 0.0


func can_use(from: Vector3, dir: Vector3) -> bool:
	return not _aim(from, dir).is_empty()


## A STORAGE BOX USED: its lid goes back, and a moment later (not within this
## click, which would be a click on the screen as well) the loot screen comes
## up with its slots over the bag's.
func _box_open(dev: Dev) -> void:
	if _bag == null or Inventory.menu_open:
		return
	_box_lid(dev, true)
	_box_shown = dev
	_box_up = false
	get_tree().create_timer(0.4).timeout.connect(func() -> void:
		if _box_shown == dev and devices.has(dev) and not Inventory.menu_open and not TitleMenu.menu_open:
			_bag.open_loot(String(KINDS[dev.kind]["name"]), dev.slots)
			_box_up = true
		elif _box_shown == dev:
			_box_lid(dev, false)
			_box_shown = null)


func _box_lid(dev: Dev, open: bool) -> void:
	if dev.open == open or dev.lid == null or not is_instance_valid(dev.lid):
		return
	dev.open = open
	create_tween().tween_property(dev.lid, "rotation:z", deg_to_rad(14.0 if open else -90.0), 0.6 if open else 0.4) \
			.set_trans(Tween.TRANS_BACK if open else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)


## The box whose screen is up is shut when the screen is.
func _box_watch() -> void:
	if _box_shown == null or not _box_up or Inventory.looting:
		return
	if devices.has(_box_shown):
		_box_lid(_box_shown, false)
	_box_shown = null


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
		"set_moved":
			return "SET DOWN"
		"switch":
			var looked := _metered()
			return "SWITCH OFF" if looked != null and looked.on else "SWITCH ON"
		"store":
			var box := _metered()
			return "OPEN THE %s" % String(KINDS[box.kind]["name"]) if box != null and BOXES.has(box.kind) else "OPEN THE STORAGE BOX"
		"cook":
			var cooker := _metered()
			return "TAKE FOOD" if cooker != null and cooker.ready > 0 else "COOK"
	return "USE"


func try_use(from: Vector3, dir: Vector3) -> bool:
	var plan := _aim(from, dir)
	match String(plan.get("do", "")):
		"start":
			if not Vitals.debug and not _bag.take_selected():
				return false
			var cable := _new_cable(_holding_line())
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
		"switch":
			(plan["dev"] as Dev).on = not (plan["dev"] as Dev).on
			_tick = 0.0
			return true
		"cook":
			cooker_use(plan["dev"] as Dev)
			return true
		"store":
			_box_open(plan["dev"] as Dev)
			return true
		"set_moved":
			# (Taken even where it cannot go, so the press is not a swing as well.)
			if _moving_ok:
				_end_move(true)
			return true
	return false


# ------------------------------------------------------------------ cables

func _new_cable(kind: String) -> Line:
	var node := MeshInstance3D.new()
	node.mesh = ArrayMesh.new()
	if not _univ_mats.has(kind):
		var look := StandardMaterial3D.new()
		look.albedo_color = UNIV[kind]["color"]
		look.roughness = 0.45 if kind != "u_steam" else 0.3
		look.metallic = 0.5 if kind == "u_steam" else 0.0
		_univ_mats[kind] = look
	node.material_override = _univ_mats[kind]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D.IDENTITY
	var plugs: Array = []
	for e in 2:
		var plug: Node3D = _univ_plug(kind)
		add_child(plug)
		plugs.append(plug)
	var cable := Line.new()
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
	var exit := out_frame.origin + out_frame.basis.x * UNIV_PLUG_OUT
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
	return f.origin + f.basis.x * UNIV_PLUG_OUT


## THE GROUND'S HEIGHT, KEPT. Asking the island for a height is dear (some 0.18 ms:
## it works the whole field out at that point) and a cable asks for every one of
## its points sixty times a second. So heights are asked for once at the corners
## of a 25 cm grid and kept (the island does not change), and a height anywhere
## is taken between the four corners round it.
const GRID := 0.25
var _heights := {}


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
	# (The end that pays out and takes in: the one in hand, or the one plugged
	# into a part being moved.)
	var pay := _carry_end if held else _moved_end(cable)
	var n := pts.size()
	# PAID OUT AND TAKEN IN at the end in hand, by how the cable itself is doing and
	# not by how far apart its ends are (it may be round a corner): more when it is
	# pulled tight, less when what is nearest the hand has gone slack.
	if pay >= 0:
		var total := 0.0
		for i in n - 1:
			total += pts[i].distance_to(pts[i + 1])
		var at_end := pay == 1
		var tight := total > float(n - 1) * SEG * 1.025
		# (A part being moved can be carried off faster than its line settles, and
		# would go on paying out while it does: no more than a good deal over what
		# reaches straight across.)
		var enough := held or float(n) * SEG < a.distance_to(b) * 1.25 + 2.0
		if n < 5 or (tight and enough and float(n) * SEG < cable_most):
			for k in (3 if n >= 5 else 5 - n):
				if at_end:
					pts.append(b)
					old.append(b)
				else:
					pts.insert(0, a)
					old.insert(0, a)
		elif tight and total > float(n - 1) * SEG * 1.1:
			# No more cable, and it is being pulled: the plug comes out of the hand
			# (or out of the part being moved, and lies where it was).
			cable["pts"] = pts
			cable["old"] = old
			if held:
				drop()
			else:
				var where := _end_frame(cable, pay)
				_unplug(cable, pay)
				cable["ends"][pay] = {"at": where}
				_wake(cable)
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
				# (The bend first, the lengths after: last, the lengths are right.)
				if bend_limit and pass_i == 0:
					_ease_bend(pts, old, false)
					_ease_bend(pts, old, true)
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


## A LINE DOES NOT FOLD BACK ON ITSELF AT ITS PLUG (the user: "improve how
## cables handle tight angles at their connection point ... wrapping all the
## way around the opposite direction ... more gracefully and smoothly and not
## look kinked"). It leaves the plug straight for a length (`pts[1]`); after
## that each joint for the next BEND_JOINTS may turn only so far from the one
## before (BEND_FIRST at the first, a little more at each after), so a line
## that must go back the way its port faces sweeps round in a U half a metre
## across, not a hairpin behind the plug. Each length too sharply turned is
## swung back to the most it may turn, about its own near end. From the far
## end the same, walked backwards. Past those joints it hangs as ever.
## (`bend_limit` off puts it back as it was, for comparing.)
static var bend_limit := true
const BEND_JOINTS := 7
const BEND_FIRST := 20.0          # degrees, at the joint after the straight length
const BEND_MORE := 6.0            # ... and this much more at each joint after


func _ease_bend(pts: PackedVector3Array, old: PackedVector3Array, from_far: bool) -> void:
	var n := pts.size()
	# (Never into the other end's own: a short line gets fewer each end.)
	var joints := mini(BEND_JOINTS, (n - 4) / 2)
	for j in range(1, joints + 1):
		var i0 := j - 1 if not from_far else n - j
		var i1 := j if not from_far else n - 1 - j
		var i2 := j + 1 if not from_far else n - 2 - j
		var into := pts[i1] - pts[i0]
		var out := pts[i2] - pts[i1]
		var l := out.length()
		if into.length() < 1e-5 or l < 1e-5:
			continue
		into = into.normalized()
		var most := deg_to_rad(BEND_FIRST + BEND_MORE * float(j - 1))
		var turn := into.angle_to(out)
		if turn <= most:
			continue
		var axis := into.cross(out)
		if axis.length() < 1e-5:
			# (Straight back on itself: round by whichever way is up, or across.)
			axis = into.cross(Vector3.UP)
			if axis.length() < 1e-5:
				axis = into.cross(Vector3.RIGHT)
		# (Half way there each pass, settling over the passes; and where it was is
		# moved with it, so the move is not taken for speed: a line moved and
		# taken to be flying flung itself apart.)
		var want := pts[i1] + into.rotated(axis.normalized(), most) * l
		var move := (want - pts[i2]) * 0.35
		pts[i2] += move
		old[i2] += move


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
		# (A line on a part being moved is paid out and taken in by the move itself;
		# it takes its own slack in once the part is set down.)
		if cable != _carry and steps > 0 and cable.reel > 0.0 and _moved_end(cable) < 0:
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
## How deep the water is over `foot`, metres; NAN where there is none.
func _water_depth(foot: Vector3) -> float:
	var water := get_node_or_null(^"../RiverWater")
	if water == null or not water.has_method(&"world_level_at"):
		return NAN
	var level := float(water.call(&"world_level_at", foot))
	return NAN if is_nan(level) else level - foot.y


func _half_under(foot: Vector3, kind := "univ_pump") -> bool:
	var water := get_node_or_null(^"../RiverWater")
	if water == null or not water.has_method(&"world_level_at"):
		return false
	var level := float(water.call(&"world_level_at", foot))
	var body: Vector3 = KINDS[kind]["box"][0]
	return not is_nan(level) and level >= foot.y + float(KINDS[kind].get("sunk", body.y * 0.5))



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

func _in_use(dev: Dev) -> int:
	var n := 0
	for s: Dictionary in dev["sockets"]:
		if s["cable"] != null:
			n += 1
	return n


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(delta)
	Hitch.add(&"Power", hitch_from)


func _frame_job(delta: float) -> void:
	if UniTruck.driving and carrying():
		drop()
	_run_cables(delta)
	# (What reaches what, twice a second; at once when anything is set down,
	# plugged, unplugged or switched: `_tick` is put to nothing.)
	_tick -= delta
	if _tick <= 0.0:
		_univ(0.5)
		_tick = 0.5
	_univ_show(delta)
	_blazing(delta)
	_move_step()
	_place()
	_say()
	_box_watch()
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
		Watchers.disturb(Watchers.BUILT)
		Watchers.raise((_plan["at"] as Transform3D).origin)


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
	var dry := kind == "univ_pump" and not _half_under(at, kind)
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
			"set_moved":
				var name := String(KINDS[_moving.kind]["name"])
				var keys := "USE / H: SET DOWN   ·   RIGHT CLICK: PUT BACK   ·   X / WHEEL: TURN"
				if PadNav.present():
					keys = "RT / RIGHT STICK: SET DOWN   ·   LT: PUT BACK   ·   LB / RB: TURN"
				elif DisplayServer.is_touchscreen_available():
					keys = "USE / MOVE: SET DOWN   ·   TURN: TURN"
				text = ("MOVING THE %s   ·   " % name + keys) if _moving_ok else "THE %s CAN'T GO HERE: %s" % [name, _moving_why]
			"start", "plug":
				text = "PLUG INTO THE %s" % String(KINDS[plan["dev"]["kind"]]["name"])
			"cook":
				var cooker := plan["dev"] as Dev
				var parts: Array = []
				if cooker.ready > 0:
					parts.append("TAKE OUT %d COOKED" % cooker.ready)
				if _cooker_takes(cooker) > 0:
					parts.append("PUT IN %d RAW BEEF" % _cooker_takes(cooker))
				text = "   ·   ".join(parts)
			"switch":
				text = "SWITCH THE %s %s" % [String(KINDS[(plan["dev"] as Dev).kind]["name"]), "OFF" if (plan["dev"] as Dev).on else "ON"]
			"take":
				text = "TAKE THE PLUG   ·   RIGHT CLICK: RETRIEVE %s" % name_of(plan["cable"] as Line)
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
		text = "RIGHT CLICK: RETRIEVE %s" % name_of(picked)
	if text == "" and cam != null and not _menus() and not carrying() and holding() == "" and _moving == null:
		var hit := _ray(cam.global_position, -cam.global_basis.z, reach)
		var looked: Dev = _device_of(hit["collider"]) if not hit.is_empty() else null
		if box_holds(looked):
			text = "EMPTY IT TO PICK IT UP OR MOVE IT"
		elif looked != null and BOXES.has(looked.kind):
			text = "%s: PICK UP   ·   %s: MOVE THE %s" % [other_button(), "RIGHT STICK" if PadNav.present() else ("MOVE" if DisplayServer.is_touchscreen_available() else "H"), String(KINDS[looked.kind]["name"])]
		elif looked != null:
			text = "%s: MOVE THE %s" % ["RIGHT STICK" if PadNav.present() else ("MOVE" if DisplayServer.is_touchscreen_available() else "H"), String(KINDS[looked.kind]["name"])]
	if text == "" and holding() != "" and not _plan.is_empty() and bool(_plan.get("steep", false)):
		text = "GROUND TOO STEEP"
	if text == "" and not _plan.is_empty() and bool(_plan.get("dry", false)):
		text = "PUMP MUST BE SUBMERGED"
	if cam == null or _menus():
		_show_ghost_plug(Transform3D.IDENTITY, false)
	if Time.get_ticks_msec() < no_room_until and not _menus():
		text = "NO ROOM IN THE BAG FOR IT"
	if Time.get_ticks_msec() < not_empty_until and not _menus():
		text = "EMPTY IT FIRST: A CHEST IS ONLY MOVED EMPTY"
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
		_plug_ghost.mesh = _univ_plug_mesh(key)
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
	var w := 330.0 * k
	var rows: Array = []         # [label, text, share 0..1 or -1 for none, colour]
	var green := Color(0.45, 0.85, 0.5)
	var amber := Color(1.0, 0.72, 0.3)
	var blue := Color(0.45, 0.75, 1.0)
	var red := Color(1.0, 0.42, 0.38)
	match dev.kind:
		"univ_magic":
			rows.append(["GIVING", "POWER  STEAM  WASTE  WATER", -1.0, green])
			rows.append(["PORTS", "%d of %d in use" % [_in_use(dev), dev.sockets.size()], float(_in_use(dev)) / float(dev.sockets.size()), blue])
		"univ_pump":
			# THE PUMP'S FIGURES (the user: "for pump water statistics, give me
			# flow rate, load, etc").
			var pumping := dev.state == "pumping"
			rows.append(["STATE", dev.state.to_upper(), -1.0, green if pumping else amber])
			rows.append(["FLOW", "%.1f of %.1f L/s" % [pump_litres * dev.pours, pump_litres], dev.pours, blue])
			rows.append(["LOAD", "%.1f of %.1f kW" % [pump_kw if pumping else 0.0, pump_kw], 1.0 if pumping else 0.0, amber])
			rows.append(["POWER IN", "REACHING IT" if dev.has.has("u_power") else "NONE", -1.0, green if dev.has.has("u_power") else red])
			var need := float(KINDS["univ_pump"]["sunk"])
			rows.append(["WATER DEPTH", ("NONE HERE" if is_nan(dev.depth) else "%.2f m   (needs %.2f)" % [maxf(dev.depth, 0.0), need]),
					clampf(dev.depth / (need * 2.0), 0.0, 1.0) if not is_nan(dev.depth) else -1.0, blue if dev.wet else red])
			var fed := _network_of(dev)
			var tanks := 0
			var filling := 0
			for part: Dev in fed:
				if part.kind == "univ_tank":
					tanks += 1
					filling += 1 if part.state == "filling" else 0
			rows.append(["FEEDING", "%d PARTS · %d/%d TANKS FILLING" % [fed.size(), filling, tanks], -1.0, blue])
			rows.append(["PUMPED", "%s L in all" % _thousands(dev.pumped), -1.0, blue])
		"univ_battery":
			rows.append(["CHARGE", "%d%%   %s" % [int(round(dev.fill * 100.0)), dev.state.to_upper()], dev.fill, green])
			rows.append(["POWER IN", "REACHING IT" if dev.has.has("u_power") else "NONE", -1.0, green if dev.has.has("u_power") else Color(1, 1, 1, 0.4)])
		"univ_tank":
			rows.append(["WATER", "%d%%   ·   %d of %d L   %s" % [int(round(dev.fill * 100.0)), int(dev.fill * tank_litres), int(tank_litres), dev.state.to_upper()], dev.fill, blue])
			rows.append(["WATER IN", "REACHING IT" if dev.has.has("u_water") else "NONE", -1.0, blue if dev.has.has("u_water") else Color(1, 1, 1, 0.4)])
		"univ_pole":
			var lit := dev.state == "lit"
			rows.append(["STATE", dev.state.to_upper(), -1.0, green if lit else red])
			rows.append(["POWER", "%.1f kW" % pole_kw if lit else "NONE REACHING IT", 1.0 if lit else 0.0, amber])
		"univ_cooker":
			var cooking := dev.state == "cooking"
			rows.append(["STATE", dev.state.to_upper(), -1.0, green if cooking or dev.state == "ready" else (red if dev.state == "no power" else amber)])
			rows.append(["POWER", "%.0f kW" % cooker_kw if cooking else ("REACHING IT" if dev.has.has("u_power") else "NONE"), 1.0 if dev.has.has("u_power") else 0.0, amber])
			rows.append(["RAW IN IT", "%d OF %d" % [dev.raw, cooker_holds], float(dev.raw) / float(maxi(cooker_holds, 1)), red])
			rows.append(["COOKING", "%d%%" % int(dev.cook * 100.0) if dev.raw > 0 else "NOTHING", dev.cook if dev.raw > 0 else 0.0, amber])
			rows.append(["COOKED", "%d   ·   USE TO TAKE OUT" % dev.ready if dev.ready > 0 else "NONE YET", -1.0, green if dev.ready > 0 else Color(0.6, 0.63, 0.67)])
		"univ_ciws":
			var busy := dev.state == "firing" or dev.state == "gathering"
			var cooled := dev.has.has("u_water")
			var share := clampf(dev.temp / reactor_melts_at, 0.0, 1.0)
			rows.append(["STATE", dev.state.to_upper(), -1.0, red if dev.state == "no power" else (amber if busy else green)])
			rows.append(["POWER", "%.0f kW" % (ciws_kw if busy else ciws_idle_kw) if dev.has.has("u_power") else "NONE", 1.0 if dev.has.has("u_power") else 0.0, amber])
			rows.append(["COOLANT", "WATER REACHING IT" if cooled else "NONE: IT WILL OVERHEAT", 1.0 if cooled else 0.0, blue if cooled else red])
			rows.append(["HEAT", "%d° OF %d°" % [int(dev.temp), int(reactor_melts_at)], share, red if share > 0.6 else (amber if share > 0.25 else green)])
			rows.append(["VOLLEYS", "%d FIRED" % int(dev.gun.get("volleys", 0)), -1.0, Color(0.6, 0.63, 0.67)])
		"univ_cooler":
			var on := dev.state == "condensing"
			rows.append(["STATE", dev.state.to_upper(), -1.0, green if on else amber])
			rows.append(["STEAM IN", "%.1f kg/s" % cooler_takes if on else "NONE", 1.0 if on else 0.0, Color(0.9, 0.9, 0.88)])
			rows.append(["WATER BACK", "%.1f L/s" % (cooler_returns if on else 0.0), cooler_returns / fusion_coolant if on else 0.0, blue])
		"univ_junction":
			rows.append(["PORTS", "%d of %d in use" % [_in_use(dev), dev.sockets.size()], float(_in_use(dev)) / float(dev.sockets.size()), blue])
			for key: String in UNIV:
				var name_of_it := String(UNIV[key]["name"]).trim_suffix(" LINE")
				rows.append([name_of_it, "PASSING" if dev.has.has(key) else "NONE", -1.0, green if dev.has.has(key) else Color(1, 1, 1, 0.4)])
		"univ_reactor":
			var share := clampf(dev.temp / reactor_melts_at, 0.0, 1.0)
			rows.append(["TEMPERATURE", "%d° of %d°" % [int(dev.temp), int(reactor_melts_at)], share,
					green if dev.temp < reactor_runs_at * 1.3 else (amber if share < 0.6 else red)])
			rows.append(["STATE", dev.state.to_upper(), -1.0, green if dev.state == "running" else (red if dev.on else Color(1, 1, 1, 0.4))])
			# ITS POWER NETWORK (the user: "add power network statistics to new
			# fusion reactor"): everything joined to it by lines, and how it is doing.
			var net := _network_of(dev)
			var powered := 0
			var cells: Array = []
			var tanks: Array = []
			var pumps := 0
			var pumping := 0
			for part: Dev in net:
				powered += 1 if part.has.has("u_power") else 0
				match part.kind:
					"univ_battery":
						cells.append(part)
					"univ_tank":
						tanks.append(part)
					"univ_pump":
						pumps += 1
						pumping += 1 if part.state == "pumping" else 0
			var outs := 0
			var used := 0
			for sock: Dictionary in dev.sockets:
				if String(sock["role"]) == "out":
					outs += 1
					used += 1 if sock["cable"] != null else 0
			rows.append(["NETWORK", "%d PARTS   ·   %d LINES OUT OF %d" % [net.size(), used, outs], -1.0, blue])
			rows.append(["POWERED", "%d OF %d" % [powered, net.size()] if not net.is_empty() else "NOTHING ON IT",
					float(powered) / float(net.size()) if not net.is_empty() else -1.0, green])
			if not cells.is_empty():
				var stored := 0.0
				var charging := 0
				for cell: Dev in cells:
					stored += cell.fill
					charging += 1 if cell.state == "charging" else 0
				rows.append(["STORED", "%d%%   ·   %d OF %d CHARGING" % [int(round(stored / float(cells.size()) * 100.0)), charging, cells.size()],
						stored / float(cells.size()), green])
			if not tanks.is_empty():
				var held := 0.0
				for tank: Dev in tanks:
					held += tank.fill
				rows.append(["WATER HELD", "%d%%   ·   %d TANK%s" % [int(round(held / float(tanks.size()) * 100.0)), tanks.size(), "" if tanks.size() == 1 else "S"],
						held / float(tanks.size()), blue])
			if pumps > 0:
				rows.append(["PUMPS", "%d OF %d PUMPING" % [pumping, pumps], float(pumping) / float(pumps), blue])
			rows.append(["COOLANT", "WATER REACHING IT" if dev.has.has("u_water") else "NONE", -1.0, blue if dev.has.has("u_water") else red])
			var cools := _coolers_of(dev)
			rows.append(["COOLING", ("%d UNIT%s   ·   RUNS AT %d°" % [cools, "" if cools == 1 else "S",
					int(reactor_runs_at + (reactor_one_cooler - reactor_runs_at) * pow(cooler_keeps, cools - 1))]) if cools > 0 else "NO COOLING UNIT",
					-1.0, blue if cools > 0 else red])
			rows.append(["GIVING", ("POWER  STEAM  WASTE" if dev.has.has("u_water") else "POWER") if dev.on else "NOTHING", -1.0, green])
	var row_h := 40.0 * k
	var tall := (58.0 + float(rows.size()) * 40.0 + 14.0) * k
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
	for group: Array in [rows]:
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
	return Rect2(pane.position + Vector2(18.0, 66.0 + 24.0) * k, Vector2(150.0, 62.0) * k)


func _draw_switch() -> void:
	var dev := _meter_dev
	if dev == null or not SWITCHED.has(dev.kind) or not devices.has(dev):
		return
	var k := UiFit.scale(_switch_pane.size)
	var font := _hint.get_theme_font(&"font")
	var pane := _switch_rect()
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


# ------------------------------------------------------------------ saving

func saved() -> Dictionary:
	var parts: Array = []
	for dev: Dev in devices:
		parts.append({"kind": dev["kind"], "at": _moving_from if dev == _moving else (dev["node"] as Node3D).global_transform, "on": dev.on, "fill": dev.fill, "temp": dev.temp, "pumped": dev.pumped,
				"raw": dev.raw, "ready": dev.ready, "cook": dev.cook, "slots": dev.slots.duplicate(true)})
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
		lines.append({"ends": ends, "pts": (cable["pts"] as PackedVector3Array).duplicate(), "kind": cable.kind})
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
	# (A kind no longer made, the first kit's, the source box or the test
	# article, is left out, and so is a line of the first kit: a line's ends are
	# by where its part was in the list, so each saved part is kept a place for.)
	var by_index: Array = []
	for p: Dictionary in data.get("parts", []):
		if not KINDS.has(String(p["kind"])):
			by_index.append(null)
			continue
		var put := set_down(String(p["kind"]), p["at"])
		put.on = bool(p.get("on", String(p["kind"]) != "univ_reactor"))
		put.fill = float(p.get("fill", 0.0))
		put.temp = float(p.get("temp", 20.0))
		put.pumped = float(p.get("pumped", 0.0))
		put.raw = int(p.get("raw", 0))
		put.ready = int(p.get("ready", 0))
		put.cook = float(p.get("cook", 0.0))
		if BOXES.has(put.kind):
			var kept: Array = (p.get("slots", []) as Array).duplicate(true)
			kept.resize(int(BOXES[put.kind]))
			for i in kept.size():
				if kept[i] != null and not Inventory.ITEMS.has(String(kept[i][0])):
					kept[i] = null
			put.slots = kept
		by_index.append(put)
	for line: Dictionary in data.get("cables", []):
		if not UNIV.has(String(line.get("kind", ""))):
			continue
		var cable := _new_cable(String(line.get("kind", "")))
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
