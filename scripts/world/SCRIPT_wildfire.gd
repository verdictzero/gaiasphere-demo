class_name Wildfire
extends Node3D

# FIRE THAT SPREADS, AND CAN BE PUT OUT.
#
# The island is laid out in squares of CELL metres. A square of it has FUEL (how
# much there is to burn there: none on rock, sand, water, a path or built-on
# ground; some on grass; the most deep in the wood) and may be BURNING. A burning
# square uses its fuel up, hotter as it gets going, and all the while may set
# light to the squares round it: more likely the hotter it is, the more fuel the
# neighbour has, and the more the WIND blows that way (a fire runs downwind and
# creeps upwind). When its fuel is gone it is out, and BURNT: nothing there to
# burn again.
#
# WHAT IT LOOKS LIKE is the effects alone (`_draw_flames`: fires, smoke, embers
# on the burning squares). What follows describes shading that trees and ground
# once had and no longer do (SHADERINC_burn is kept, unused).
# This keeps a small picture of the ground round the player, a texel to a square
# (red: how hot it burns now; green: how far it is charred), and hands it to
# every shader as `wildfire_map`. From that one picture the grass, the ferns, the
# bushes, the trees (needles, bark and their far-off stand-ins) and the ground
# itself each show their own burning (their own orange light, climbing them,
# flickering, coming and going in gusts) and their own burnt state (charcoal;
# the leaves thinned away; the ground scorched). Nothing is taken down or put
# up as a fire passes, and nothing is asked of the fire per plant: a burning
# wood costs one small texture and a texel read per plant.
#
# A FIRE BURNS ITSELF OUT BEFORE IT GOES FAR. Each square remembers how many
# squares the fire had come to reach it, from where it was lit; the further a
# fire has come, the less readily it passes on, and at `burn_reach` metres from
# where it started it passes on not at all. So a fire is a patch of burnt wood
# some tens of metres across (longer downwind), not the island; and one lit at
# its edge is a new fire, with its own reach.
#
# AND A BIG FIRE BRINGS RAIN. A small fire is left to burn itself out. Once a
# fire has taken `rain_at` squares (counted from when the first of them was lit
# to when the last is out), and it is still burning and not raining already, the
# weather is turned to rain: it comes over as weather does (a front, from
# upwind) and puts out what is left.
#
# WHAT STARTS ONE: a Fire Starter (made in the bag: in hand, use it on the
# ground), and LIGHTNING in a storm, now and then, somewhere in the wood.
#
# WHAT PUTS ONE OUT:
#   RAIN      wets every square: a wet square burns down and will not catch
#   WATER     thrown on it: every jet of water there is (SCRIPT_power.gd's `jets`:
#             a pump with no hose on it, a hose pouring from its loose end, and
#             the hose in your hand, which is how you fight one) is followed to
#             where it comes down, and the squares there are soaked
#   ITSELF    when it has burnt everything it can reach
#
# WHAT IT COSTS, and how that is kept down:
#   the squares    only those alight are worked on, and those not all at once: a
#                  share of them each frame, so that each is seen to four times a
#                  second and no frame does the lot. A square with nothing left
#                  round it to set light to (the inside of a big fire) is not
#                  asked about its neighbours again.
#   the wet        is not kept up square by square: each remembers when it was
#                  last wetted and works out how dry it has got when asked; rain
#                  is one number for the whole island.
#   the ground     is asked what it is (a dear question) once a square, ever, and
#                  where a jet of water comes down is worked out from heights
#                  already kept (SCRIPT_power.gd's), not asked afresh.
#   the records    of squares the fire only looked at and never touched are
#                  thrown away when there get to be many.
#   what is drawn  is a few small pools of effects (fewer on a phone), and the
#                  one small picture every shader reads, sent only when it has
#                  changed and at most four times a second.
#
# Standing in it hurts. Only the squares that matter are kept: the ones burning,
# the ones burnt, and their neighbours as they are asked about; and only the
# fires nearest the eye are drawn (a pool of flames, moved to wherever they are
# needed).

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
@export var inventory_path: NodePath = ^"../Inventory"
@export var enviro_path: NodePath = ^"../Enviro"
## Seconds a square of grass burns for; one deep in the wood burns this many times longer.
@export var burn_seconds := 30.0
@export var wood_burns := 2.6
## How readily a fire takes the next square (a second, at its hottest, to a
## square full of fuel, in still air).
@export var spread := 0.024
## How much the wind bends that: 0 none.
@export var wind_drive := 1.5
## How far from where it was lit a fire can get, metres, however the wind blows:
## it weakens all the way out and at this distance sets light to nothing more.
@export var burn_reach := 60.0
## How many squares a fire must have taken before the rain is sent for (each is
## four metres square: 180 of them is a patch some fifty-five metres across).
@export var rain_at := 180
## Harm a second to someone standing in it.
@export var burn_harm := 9.0
## The share of a storm's bolts that light the wood.
@export_range(0.0, 1.0) var bolt_lights := 0.2
## The most squares burning at once, and the most fires drawn.
@export var most_burning := 500
@export var most_flames := 26

const CELL := 4.0
const ITEM := "fire_starter"
const NEAR := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

## One square's record. (An object with its own fields, not a dictionary: the
## fire reads these thousands of times a second, and a field is far quicker to
## get at than a named entry.)
class Sq extends RefCounted:
	var fuel := 0.0              # what is left to burn
	var full := 0.0              # what there was
	var heat := 0.0              # how hot it burns now, 0 not alight
	var wet := 0.0               # how wet it was last made ...
	var wet_at := 0.0            # ... and when
	var y := 0.0                 # the ground's height there
	var burnt := false
	var shut := false            # alight, with nothing round it left to light
	var keen := false            # lit by hand or by a bolt: readier to pass it on
	var came := 0                # how many squares the fire had come, from where it was lit, to reach this one


var cells := {}                  # square -> its Sq
var burning: Array = []          # the squares alight
var _field: IslandField
var _world: Node
var _explorer: Node3D
var _bag: Inventory
var _enviro: Node
var _rng := RandomNumberGenerator.new()
var _tick := 0.0
var _flames: Array = []          # [the effect, the square it stands on (or null)]
var _show := 0.0
var _cleared: Array = []
var _soak := 0.0                 # how wet the whole island is from rain
var _clock := 0.0                # seconds the fire has been running: what a square's last wetting is timed by
var _cursor := 0                 # where in `burning` this frame's share begins
var _rain := 0.0
var _wind := Vector2.ZERO
var _cold: Array = []            # [square, when it burnt out]: lately burnt, for the smoulder
var _water: Node
var _sent := 0.0                 # seconds since the picture was last sent
var _taken := 0                  # squares lit since there was last no fire at all
var _rain_sent := false          # the rain has been sent for, for this fire
const DRIES := 0.012             # how much of its wet a square loses a second
const EVERY := 0.5               # seconds between one look at a burning square and the next
var _push := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1])     # the wind's hand in each of the eight ways (NEAR)
## THE PICTURE (see the head of this file): MAP squares each way, its corner at
## square `_corner`, moved when the player has gone a good way from its middle.
const MAP := 256
var _image: Image
var _texture: ImageTexture
var _corner := Vector2i(1 << 30, 0)
var _stale := false
var _any := false


func _ready() -> void:
	_world = get_node_or_null(world_path)
	_explorer = get_node_or_null(explorer_path)
	_bag = get_node_or_null(inventory_path) as Inventory
	_enviro = get_node_or_null(enviro_path)
	if _world != null and _world.has_method(&"get_field"):
		_field = _world.call(&"get_field")
	_rng.randomize()
	_water = get_node_or_null(^"../RiverWater")
	if OS.has_feature("mobile"):
		most_flames = mini(most_flames, 14)
		most_burning = mini(most_burning, 320)
	if _enviro != null and _enviro.has_signal(&"bolt_struck"):
		_enviro.connect(&"bolt_struck", _on_bolt)
	add_to_group(&"usable")
	_image = Image.create(MAP, MAP, false, Image.FORMAT_RG8)
	_texture = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set(&"wildfire_map", _texture)
	RenderingServer.global_shader_parameter_set(&"wildfire_frame", Vector4.ZERO)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"wildfire_frame", Vector4.ZERO)


## A square's texel written from its record.
func _mark(sq: Vector2i, c: Sq) -> void:
	var at := sq - _corner
	if at.x < 0 or at.y < 0 or at.x >= MAP or at.y >= MAP:
		return
	var charred := 1.0 if bool(c.burnt) else (clampf(1.0 - float(c.fuel) / maxf(float(c.full), 0.01), 0.0, 1.0) * 0.9 if float(c.full) > 0.0 else 0.0)
	_image.set_pixel(at.x, at.y, Color(clampf(float(c.heat), 0.0, 1.0), charred, 0.0))
	_stale = true
	_any = true


## The picture kept round the player: moved (and drawn again from the records)
## when they have gone a quarter of its width from its middle; sent when changed.
func _keep_map() -> void:
	# (NOTHING READS THE PICTURE NOW: the trees and the ground no longer show
	# burning or burnt in their shaders, only the fires, smoke and embers do.)
	if _explorer == null or true:
		return
	var here := square_of(_explorer.global_position)
	var mid := _corner + Vector2i(MAP / 2, MAP / 2)
	if absi(here.x - mid.x) > MAP / 4 or absi(here.y - mid.y) > MAP / 4:
		_corner = Vector2i(int(floor(float(here.x) / 32.0)) * 32, int(floor(float(here.y) / 32.0)) * 32) - Vector2i(MAP / 2, MAP / 2)
		_image.fill(Color(0, 0, 0))
		_any = false
		for sq in cells:
			var c: Sq = cells[sq]
			if bool(c.burnt) or float(c.heat) > 0.0 or float(c.fuel) < float(c.full):
				_mark(sq, c)
		_stale = true
		_sent = 1.0
	if _stale and _sent >= 0.25:
		_stale = false
		_sent = 0.0
		_texture.update(_image)
		RenderingServer.global_shader_parameter_set(&"wildfire_frame",
				Vector4(float(_corner.x) * CELL, float(_corner.y) * CELL, 1.0 / (float(MAP) * CELL), 1.0 if _any else 0.0))


func _menus() -> bool:
	return Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or TitleMenu.menu_open or UniTruck.driving


static func square_of(at: Vector3) -> Vector2i:
	return Vector2i(int(floor(at.x / CELL)), int(floor(at.z / CELL)))


static func middle_of(sq: Vector2i) -> Vector2:
	return Vector2((float(sq.x) + 0.5) * CELL, (float(sq.y) + 0.5) * CELL)


## A square's record, made (by asking the ground what is there) when first wanted.
func cell(sq: Vector2i) -> Sq:
	var c: Sq = cells.get(sq)
	if c != null:
		return c
	var made := Sq.new()
	var m := middle_of(sq)
	if _field != null:
		var s := _field.sample(m.x, m.y)
		if bool(s.get("on_land", false)):
			made.y = float(s["height"])
			var surface := String(s.get("surface", ""))
			var bare: bool = surface == "rock" or surface == "sand" or float(s.get("flatten", 0.0)) > 0.3 or float(s.get("flow_weight", 0.0)) > 0.25
			var under := false
			if _water != null and _water.has_method(&"world_level_at"):
				var level := float(_water.call(&"world_level_at", Vector3(m.x, 0, m.y)))
				under = not is_nan(level) and level > float(made.y) + 0.05
			if not bare and not under:
				made.fuel = 0.35 + 0.65 * clampf(float(s.get("forest", 0.0)), 0.0, 1.0)
	else:
		made.fuel = 0.5          # (no island: a test's bare floor burns as grass does)
	for zone: Array in _cleared:
		var at: Vector3 = (zone[0] as Transform3D) * Vector3(m.x, (zone[2] as Vector3).y, m.y)
		if absf(at.x) <= (zone[1] as Vector2).x and absf(at.z) <= (zone[1] as Vector2).y:
			made.fuel = 0.0
	made.full = made.fuel
	cells[sq] = made
	return made


## How wet a square is now: what it was last wetted to, less what has dried off
## since, or what the rain has made the whole island, whichever is more.
func wetness(c: Sq) -> float:
	var own := float(c.wet)
	if own > 0.0:
		own = maxf(own - DRIES * (_clock - c.wet_at), 0.0)
	return maxf(own, _soak)


## Built-on ground does not burn (and is told to everything that grows: this is
## one of them, so that a fire stops at a foundation).
func clear_ground(frame: Transform3D, half: Vector2, _spare := PackedStringArray()) -> void:
	_cleared.append([frame.affine_inverse(), half, frame.origin])


## Set light to the ground at `at`. False if nothing there will burn.
func ignite(at: Vector3) -> bool:
	var sq := square_of(at)
	if not _light(sq):
		return false
	# (A fire that is LIT, by hand or by a bolt, takes: the square it is lit on is
	# three times as ready to pass it on as one the fire has merely reached, so a
	# fire started is not a fire that fizzles more often than not.)
	cells[sq].keen = true
	cells[sq].came = 0
	return true


func _light(sq: Vector2i) -> bool:
	var c := cell(sq)
	if bool(c.burnt) or float(c.fuel) <= 0.02 or wetness(c) > 0.6:
		return false
	if float(c.heat) > 0.0:
		return true
	if burning.size() >= most_burning:
		return false
	c.heat = 0.12
	_taken += 1
	burning.append(sq)
	_mark(sq, c)
	_once("ignite", sq, 1.6, 70.0)
	return true


## Water on the ground round `at`: the squares within `radius` soaked by `amount`
## (0..1), and whatever was burning there knocked down by it.
func douse(at: Vector3, radius: float, amount: float) -> void:
	var reach := int(ceil(radius / CELL))
	var mid := square_of(at)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var sq := mid + Vector2i(dx, dz)
			if middle_of(sq).distance_to(Vector2(at.x, at.z)) > radius + CELL * 0.5:
				continue
			if not cells.has(sq) and amount < 0.2:
				continue
			var c := cell(sq)
			c.wet = minf(wetness(c) + amount, 1.0)
			c.wet_at = _clock
			if float(c.heat) > 0.0:
				c.heat = float(c.heat) - amount * 1.6
				if float(c.heat) <= 0.0:
					_out(sq, c, false)


func _out(sq: Vector2i, c: Sq, used_up: bool) -> void:
	c.heat = 0.0
	burning.erase(sq)
	if used_up:
		c.burnt = true
		c.fuel = 0.0
		_cold.append([sq, _clock])
	else:
		_once("smoke_puff", sq, 2.2, 90.0)
		# (It may be lit again: its neighbours have something to set light to after all.)
		for way: Vector2i in NEAR:
			var n: Sq = cells.get(sq + way)
			if n != null:
				n.shut = false
	_mark(sq, c)


func _on_bolt() -> void:
	if _explorer == null or _rng.randf() > bolt_lights:
		return
	# Somewhere in the wood, a way off.
	for tries in 6:
		var a := _rng.randf() * TAU
		var at := _explorer.global_position + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(70.0, 260.0)
		if cell(square_of(at)).full > 0.7 and ignite(at):
			return


# ------------------------------------------------------------------ the fire starter

func holding() -> bool:
	return _bag != null and _bag.slots[_bag.selected] != null and String(_bag.slots[_bag.selected][0]) == ITEM


func _aim(from: Vector3, dir: Vector3) -> Variant:
	if not holding() or _menus():
		return null
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * 6.0)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.5:
		return null
	return hit["position"]


func can_use(from: Vector3, dir: Vector3) -> bool:
	return _aim(from, dir) != null


func use_label() -> String:
	return "LIGHT"


func try_use(from: Vector3, dir: Vector3) -> bool:
	var at: Variant = _aim(from, dir)
	if at == null:
		return false
	if ignite(at) and not Vitals.debug:
		_bag.take_selected()
	return true


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	_tick += delta
	if _tick >= 0.25:
		_weather(_tick)
		_tick = 0.0
	# THIS FRAME'S SHARE of the squares alight: enough that each comes round four
	# twice a second, each worked on as half a second's burning.
	var n := burning.size()
	if n > 0:
		var share := clampi(int(ceil(float(n) * delta / EVERY)), 1, n)
		for i in share:
			if burning.is_empty():
				break
			_cursor = _cursor % burning.size()
			var sq: Vector2i = burning[_cursor]
			if _burn_square(sq, EVERY):
				_cursor += 1          # (one that went out has left the list: the next is in its place)
	_show -= delta
	if _show <= 0.0:
		_show = 0.4
		_draw_flames()
	_sent += delta
	_keep_map()
	# Standing in it.
	if _explorer != null and n > 0 and not Vitals.debug:
		# (In it burns at its full; beside it, at under half: the heat off it.)
		var on := square_of(_explorer.global_position)
		var worst := 0.0
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var c: Variant = cells.get(on + Vector2i(dx, dz))
				if c != null and float(c.heat) > 0.15 and absf(_explorer.global_position.y - float(c.y)) < 3.0:
					worst = maxf(worst, float(c.heat) * (1.0 if dx == 0 and dz == 0 else 0.4))
		if worst > 0.0:
			var vitals := get_node_or_null(^"../Vitals")
			if vitals != null:
				vitals.call(&"hurt", burn_harm * worst * delta, "YOU BURNED")


## All of it worked on at once for `dt` seconds (what a test steps the fire by;
## the game does the same a share at a time, in `_process`).
func _burn(dt: float) -> void:
	_weather(dt)
	for sq: Vector2i in burning.duplicate():
		if float(cells[sq].heat) > 0.0:
			_burn_square(sq, dt)


## What is the same for every square, four times a second: the rain and the
## wind, the water thrown, and the housekeeping.
func _weather(dt: float) -> void:
	_puffs = 0
	_clock += dt
	_rain = 0.0
	_wind = Vector2.ZERO
	if _enviro != null:
		_rain = float((_enviro.get("_now") as Dictionary).get("rain", 0.0))
		var blows: Vector3 = _enviro.call(&"wind_vector")
		_wind = Vector2(blows.x, blows.z)
	_soak = clampf(_soak + (_rain * 0.09 if _rain > 0.02 else -DRIES) * dt, 0.0, 1.0)
	for k in NEAR.size():
		_push[k] = clampf(1.0 + wind_drive * Vector2(NEAR[k]).normalized().dot(_wind), 0.12, 3.5) * (0.7 if k >= 4 else 1.0)
	# WATER: every jet followed to where it comes down (only while there is a fire,
	# or ground that has been one, for it to matter to).
	if not burning.is_empty():
		var power := get_node_or_null(^"../Power")
		if power != null:
			for jet: Array in power.call(&"jets"):
				douse(_landing(power, jet[0], jet[1], float(Power.JET_SPEED)), 2.6, 0.5 * dt / 0.25)
	# THE RAIN A BIG FIRE BRINGS: sent for once it has taken enough squares, if it
	# is still burning and not raining; and the count begun again once it is out.
	if burning.is_empty():
		_taken = 0
		_rain_sent = false
	elif not _rain_sent and _taken >= rain_at:
		_rain_sent = true
		if _rain < 0.3 and _enviro != null and _enviro.has_method(&"set_weather"):
			_enviro.call(&"set_weather", "rain", 45.0)
	# The lately burnt are lately burnt for a minute and a half.
	while not _cold.is_empty() and _clock - float(_cold[0][1]) > 90.0:
		_cold.pop_front()
	# Records of squares the fire only looked at are thrown away when there are many.
	if cells.size() > 9000 and burning.size() < 50:
		for sq in cells.keys():
			var c: Sq = cells[sq]
			if not bool(c.burnt) and float(c.heat) <= 0.0 and float(c.fuel) >= float(c.full) and wetness(c) <= _soak:
				cells.erase(sq)


## One square alight, burnt for `dt` seconds. False if it went out.
func _burn_square(sq: Vector2i, dt: float) -> bool:
	var c: Sq = cells[sq]
	# It gets going, unless it is being rained on or stands in the wet.
	c.heat = clampf(float(c.heat) + (0.12 - wetness(c) * 0.9 - _rain * 0.35) * dt, 0.0, 1.0)
	if float(c.heat) <= 0.0:
		_out(sq, c, false)
		return false
	var lasts := burn_seconds * lerpf(1.0, wood_burns, clampf((float(c.full) - 0.35) / 0.65, 0.0, 1.0))
	c.fuel = float(c.fuel) - float(c.full) * float(c.heat) * dt / lasts
	if float(c.fuel) <= 0.0:
		_out(sq, c, true)
		return false
	_mark(sq, c)
	# (The inside of a fire: nothing round it left to light. Not asked again.)
	if c.shut:
		return true
	var could := 0
	# (How much go the fire has left in it, this far from where it began.)
	var go := clampf(1.0 - float(c.came + 1) * CELL / maxf(burn_reach, CELL), 0.0, 1.0)
	if go <= 0.0:
		c.shut = true
		return true
	var base := spread * c.heat * (1.0 - _rain * 0.7) * dt * (3.0 if c.keen else 1.0) * sqrt(go)
	for k in 8:
		var next: Vector2i = sq + NEAR[k]
		var n: Sq = cells.get(next)
		if n == null:
			n = cell(next)
		if n.burnt or n.heat > 0.0 or n.fuel <= 0.02:
			continue
		could += 1
		# (The dry case, which is nearly all of them, without the working out.)
		var dry := 1.0 if (n.wet <= 0.0 and _soak <= 0.0) else 1.0 - wetness(n)
		if _rng.randf() < base * n.fuel * _push[k] * dry and _light(next):
			n.came = c.came + 1
	if could == 0:
		c.shut = true
	return true


## Where a jet of water comes down: thrown from `from` along `dir`, falling.
func _landing(power: Node, from: Vector3, dir: Vector3, speed: float) -> Vector3:
	var p := from
	var v := dir.normalized() * speed
	for step in 20:
		v.y -= 9.8 * 0.1
		p += v * 0.1
		# (The heights the cables lie on: kept, not asked of the island each time.)
		var ground := maxf(float(power.call(&"_ground", p)), -1e8) if _field != null else 0.0
		if p.y <= ground:
			return Vector3(p.x, ground, p.z)
	return p


## WHAT IS SEEN OF IT, from the effects there are (scripts/fx, assets/fx: the
## gallery), each kind a small pool moved to wherever it is wanted:
##
##   the fires    on the burning squares nearest the eye: "ground_fire" (low
##                flames over a patch of ground) on grass and on a square only
##                starting; "bonfire" (tall flames, embers, heavy smoke) on the
##                nearest squares of wood that are well alight
##   the smoke    a tall column over some of the hot squares, seen from a long
##                way off: "smoke_column" over grass, "smoke_column_black" over wood
##   what is left "smoulder" (faint smoke, a few embers) on squares that burnt
##                out in the last minute and a half, and "smoke_thin" on others
## and once each: "ignite" where a square catches near you, "smoke_puff" where
## one is put out (by water or by rain).
var _smokes: Array = []
var _embers: Array = []


static func _lot(sq: Vector2i) -> int:
	return absi(sq.x * 73856093 ^ sq.y * 19349663)


func _draw_flames() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var phone := OS.has_feature("mobile")
	var near: Array = []
	for sq: Vector2i in burning:
		var m := middle_of(sq)
		var d := Vector2(m.x - eye.x, m.y - eye.z).length()
		if d < 420.0:
			near.append([d, sq])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var fires := {}
	var smokes := {}
	var big := 0
	for entry: Array in near:
		var sq: Vector2i = entry[1]
		var c: Sq = cells[sq]
		var heat := float(c.heat)
		var wood := float(c.full) > 0.75
		if fires.size() < most_flames and float(entry[0]) < 260.0:
			if wood and heat > 0.55 and big < (3 if phone else 7):
				big += 1
				fires[sq] = ["bonfire", lerpf(1.3, 2.0, heat)]
			else:
				fires[sq] = ["ground_fire", lerpf(1.2, 2.6, heat)]
		if smokes.size() < (5 if phone else 9) and heat > 0.5 and _lot(sq) % 5 == 0:
			smokes[sq] = ["smoke_column_black" if wood else "smoke_column", 3.0 if wood else 2.2]
	var left := {}
	if not _cold.is_empty():
		var cold: Array = []
		for entry: Array in _cold:
			var m := middle_of(entry[0])
			var d := Vector2(m.x - eye.x, m.y - eye.z).length()
			if d < 160.0:
				cold.append([d, entry[0]])
		cold.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		for i in mini(cold.size(), 8 if phone else 14):
			var sq: Vector2i = cold[i][1]
			left[sq] = ["smoulder" if _lot(sq) % 2 == 0 else "smoke_thin", 1.7]
	_deal(_flames, fires, 2 if phone else 4)
	_deal(_smokes, smokes, 0)
	_deal(_embers, left, 0)


## A pool of effects ([the effect, its square, which effect it is]) dealt out to
## the squares that want one: those no longer wanted (or wanting another kind) put
## out, those wanted and without one given one. `lights`: how many may keep their
## light (a light to every fire is too many).
func _deal(pool: Array, wanted: Dictionary, lights: int) -> void:
	for i in range(pool.size() - 1, -1, -1):
		var have: Array = pool[i]
		if not is_instance_valid(have[0]) or not wanted.has(have[1]) or String(wanted[have[1]][0]) != String(have[2]):
			if is_instance_valid(have[0]):
				Fx.stop(have[0])
			pool.remove_at(i)
		else:
			(have[0] as Node3D).scale = Vector3.ONE * float(wanted[have[1]][1])
			wanted.erase(have[1])
	for sq: Vector2i in wanted:
		var c: Sq = cells[sq]
		var m := middle_of(sq)
		var at := Vector3(m.x + _rng.randf_range(-0.8, 0.8), float(c.y) + 0.05, m.y + _rng.randf_range(-0.8, 0.8))
		var made := Fx.spawn(self, String(wanted[sq][0]), at, float(wanted[sq][1]))
		if made == null:
			continue
		var lit := 0
		for have: Array in pool:
			if is_instance_valid(have[0]) and bool((have[0] as Node).get_meta(&"lit", false)):
				lit += 1
		if lit >= lights:
			for child in made.get_children():
				if child is Light3D:
					child.queue_free()
		else:
			made.set_meta(&"lit", true)
		pool.append([made, sq, String(wanted[sq][0])])


## One of the gallery's once-only effects on a square, if it is near enough to see.
func _once(effect: String, sq: Vector2i, size: float, within: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or _puffs >= 5:
		return
	var m := middle_of(sq)
	if Vector2(m.x - cam.global_position.x, m.y - cam.global_position.z).length() > within:
		return
	_puffs += 1
	Fx.spawn(self, effect, Vector3(m.x, float(cells[sq].y) + 0.1, m.y), size)


var _puffs := 0                  # once-only effects let off this tick (a few at most)
