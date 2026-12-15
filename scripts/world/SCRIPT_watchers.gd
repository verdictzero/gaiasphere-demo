class_name Watchers
extends Node

# THE WATCHER'S ROUND. There is ONE Watcher (SCRIPT_watcher.gd, `patrol`: the
# user, "i only want a single watcher, but i want it to cover the entire
# island in the span of a night, scanning up and down, and i want it to start
# randomly at different extremes of the island, sometimes the player will have
# more time to prepare / react than others").
#
# The island is divided into LANES `spacing` metres apart. Each night it goes
# down one, from shore to shore, searching the ground either side with its
# light; then up the next; and so on across the whole island, AND IT IS DONE BY
# DAWN: its pace is worked out from the length of all the lanes and the length
# of the night (`pace`, set by `begin`).
#
# EACH NIGHT IT BEGINS AT ONE OF THE ISLAND'S FOUR EXTREMES, by chance: the
# first lane or the last, at one end of it or the other. So some nights it is
# on the player in a minute, and some nights not until near dawn.
#
# IT IS NEVER IN THE WATER: where its place is over the mere or a river (or off
# the island's edge) it is gone, and is there again when its place is on dry
# ground (Watcher.under_water).
#
# IT PAYS MORE ATTENTION WHERE THE ISLAND HAS BEEN CHANGED (the user: "have
# the watcher pay more attention to areas of the map that have changed through
# construction and tree felling, making the player have to strategically
# decide where and when to fell trees, build stuff etc, building attracting
# more attention than felling trees and mining rocks"). See ATTENTION, below.
#
# WHILE IT HAS SEEN THE PLAYER IT STANDS: it does not go on past what it has
# found. (A night spent hunting is a night it does not finish its round.)

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
@export var water_path: NodePath = ^"../RiverWater"
@export var enviro_path: NodePath = ^"../Enviro"
@export var count := 1
## Metres between one lane and the next, and how far out to either side its
## light searches as it goes (least, most): a little over half the spacing, so
## that no ground between two lanes is left unlooked at.
@export var spacing := 180.0
@export var scan_reach := Vector2(15.0, 100.0)
## The share of the night the whole round takes (the rest is to spare), and the
## pace it goes at if there is no sky to ask how long a night is, metres a second.
@export_range(0.3, 1.0) var takes := 0.94
@export var pace := 20.0
## How far in from the island's rim it keeps, as a share of its radius.
@export_range(0.0, 0.5) var keeps_in := 0.06

## Seconds it takes to be gone (its `presence` falls a quarter a second).
const SINKS := 4.5

var watchers: Array[Watcher] = []
var band := 0                    # the lane it is on
var front := 0.0                 # metres along the lane, from the island's middle
var heading := 1.0               # which way along the lane
var across := 1                  # which way over the lanes: to the next, or the one before
var _world: Node
var _water: Node
var _enviro: Node
var _middle := Vector2.ZERO      # the island's, in the field's frame
var _reach := 0.0
var _bands := 1
var _ready_to_go := false
var _tick := 0
var _was_night := false


func _ready() -> void:
	_the = self
	_world = get_node_or_null(world_path)
	_water = get_node_or_null(water_path)
	_enviro = get_node_or_null(enviro_path)
	for i in count:
		var w := Watcher.new()
		w.name = "Watcher%d" % (i + 1)
		w.patrol = true
		w.scan_reach = scan_reach
		w.draws = hot_spot
		w.saw_player.connect(_on_saw)
		w.explorer_path = explorer_path
		w.world_path = world_path
		w.water_path = water_path
		watchers.append(w)
		# (Beside this, not under it: it finds the rest of the world as it always did.)
		get_parent().add_child.call_deferred(w)
	if _world == null or not _world.has_method(&"get_field"):
		return
	var field: IslandField = _world.call(&"get_field")
	if field == null:
		return
	var isl: IslandField.Island = field.island_in_cell(field.hub_cell())
	if isl == null:
		return
	_middle = isl.center
	_reach = isl.radius * (1.0 - keeps_in)
	_bands = maxi(int(ceil(_reach * 2.0 / (spacing * float(count)))), 1)
	_ready_to_go = true
	begin()
	print("[watchers] %d, over %d lanes %d m apart: %.1f km of them in a night of %.1f minutes, at %.1f m/s" % [
			count, _bands, int(spacing), round_length() / 1000.0, night_seconds() / 60.0, pace])


# ------------------------------------------------------------ ATTENTION
#
# Everything the player does to the island leaves A MARK where they did it:
#
#   a piece built, a machine or a belt set down    BUILT   (3)
#   a tree felled                                  FELLED  (1)
#   a rock quarried, a crystal mined               MINED   (1)
#
# Marks are kept as HEAT on a grid of `CELL`-metre squares, and COOL: half of
# what is there is gone every `cools_days` days of the game's clock. So a
# cabin put up yesterday is hot, and one put up a fortnight ago is not; a few
# trees taken here and there are nothing, and a clearing cut in an afternoon
# is something.
#
# WHAT HEAT DOES, as the Watcher's round brings it near:
#   IT LINGERS: it goes slower past hot ground (`lingering`: down to
#     `slowest` of its pace), and so is longer where the work was done.
#   ITS LIGHT IS DRAWN THERE: of the places it looks, the more are on the hot
#     squares within `drawn_within` metres the hotter they are (`hot_spot`).
#
# (Going slower, it may not finish its round by dawn: it has found something
# to look at.)

const BUILT := 3.0
const FELLED := 1.0
const MINED := 1.0
const CELL := 40.0

## Days for half the heat to go.
@export var cools_days := 3.0
## From how far its light is drawn to hot ground, and how near it lingers, metres.
@export var drawn_within := 170.0
@export var lingers_within := 110.0
## How much heat near it halves its pace, and the slowest it goes, as a share.
@export var heat_to_halve := 12.0
@export_range(0.05, 1.0) var slowest := 0.3
## How much heat in reach makes half its looks go to it.
@export var heat_to_draw := 6.0

## Heat by square of the island (the field's frame, CELL metres a square).
var heat := {}

# ------------------------------------------------------------ THE STEALTH GAME
#
# (The user: "stealth puzzle with psychological horror, let's make it happen
# or at least set up the framework".) What the player can do about heat, and
# what it can do back. All of it is here to be called; SCRIPT_stealth.gd does
# the calling for the things there are so far.
#
#   LURES     things that are hot for as long as they are there, and do not
#             cool: a light burning at night, a decoy. `set_lure(id, where,
#             how hot)`; nothing for `where` puts it out.
#   COVERS    things that hide the heat round them: a screen of boughs.
#             `set_cover(id, where, share)`: heat within `screens_within`
#             metres counts for `share` of itself.
#   CONCEAL   heat taken away on the spot: `conceal(weight)`, a piece taken
#             down again, ground tidied.
#   UNDER COVER  work done under a roof or in a cave leaves `cover_share` of
#             the heat it would in the open (`disturb` asks the player's Vitals).
#   HABIT     a night slept somewhere is a mark there (SLEPT): the same bed
#             every night gets hot (SCRIPT_sleep.gd).
#   GRUDGE    each time it sees the player and loses them it remembers: the
#             place is marked (SEEN), and `grudge` goes up by one. At nightfall
#             the more grudge the likelier its round begins at the extreme
#             NEAREST the player and not at one by chance. It fades as heat does.
#   BEARING   where it is, for an instrument to tell: `bearing(from)`.

const SLEPT := 2.0
const SEEN := 4.0
## How hot a light at night and a decoy are (lures).
const TORCH := 5.0
const LAMP := 6.0
const DECOY := 10.0

@export_range(0.0, 1.0) var cover_share := 0.4
@export var screens_within := 30.0
## How much grudge makes it even odds that its round begins by the player.
@export var grudge_to_even := 2.0

## id -> [where (the field's frame), how hot].
var lures := {}
## id -> [where, the share of the heat round it that still shows].
var covers := {}
var grudge := 0.0


static func the() -> Watchers:
	return _the if _the != null and is_instance_valid(_the) else null


func set_lure(id: Variant, where: Variant, hot := 0.0) -> void:
	if where is Vector3 and hot > 0.0:
		lures[id] = [field_of(where), hot]
	else:
		lures.erase(id)


func set_cover(id: Variant, where: Variant, share := 0.5) -> void:
	if where is Vector3:
		covers[id] = [field_of(where), clampf(share, 0.0, 1.0)]
	else:
		covers.erase(id)


## Heat taken away where the player stands (or at `at`): so much of it.
static func conceal(weight: float, at: Variant = null) -> void:
	disturb(-weight, at)


## It saw the player (each Watcher's `saw_player`).
func _on_saw() -> void:
	grudge += 1.0
	disturb(SEEN)


## WHERE IT IS, from `from` (in the world): {"out": is it about, "metres",
## "lanes" (how many lanes over, signed), "way" (a flat unit vector toward it)}.
func bearing(from: Vector3) -> Dictionary:
	var out := false
	for w in watchers:
		out = out or w.presence > 0.0
	var to := _where() - field_of(from)
	var mine := (field_of(from).x - _middle.x + spacing * float(_bands * maxi(count, 1)) * 0.5) / maxf(spacing, 1.0)
	return {"out": out or _was_night, "metres": to.length(), "lanes": band - int(floor(mine)),
			"way": Vector3(to.x, 0.0, to.y).normalized() if to.length() > 0.01 else Vector3.ZERO}
var _cool_in := 0.0
static var _the: Watchers


## SOMETHING DONE TO THE ISLAND, `weight` of it (BUILT, FELLED, MINED), at
## `at` in the world, or where the player stands. Anything may call this.
static func disturb(weight: float, at: Variant = null) -> void:
	if _the == null or not is_instance_valid(_the):
		return
	var where: Variant = at
	if not (where is Vector3):
		var explorer := _the.get_node_or_null(_the.explorer_path) as Node3D
		if explorer == null:
			return
		where = explorer.global_position
	# (Under a roof or in a cave, less of it shows.)
	if at == null and weight > 0.0:
		var vitals := _the.get_node_or_null(^"../Vitals")
		if vitals != null and vitals.has_method(&"under_cover") and bool(vitals.call(&"under_cover")):
			weight *= _the.cover_share
	_the.mark(_the.field_of(where), weight)


## A place in the world, in the field's frame (flat).
func field_of(at: Vector3) -> Vector2:
	var off: Vector3 = _world.call(&"origin_offset") if _world != null and _world.has_method(&"origin_offset") else Vector3.ZERO
	return Vector2(at.x + off.x, at.z + off.z)


func mark(at: Vector2, weight: float) -> void:
	var sq := Vector2i(int(floor(at.x / CELL)), int(floor(at.y / CELL)))
	heat[sq] = maxf(float(heat.get(sq, 0.0)) + weight, 0.0)
	if float(heat[sq]) <= 0.0:
		heat.erase(sq)


## EVERYTHING HOT NOW: each [where (the field's frame), how hot]: the heat's
## squares (less what screens them: `covers`) and the lures.
func hot() -> Array:
	var out := []
	for sq: Vector2i in heat:
		var mid := (Vector2(sq) + Vector2(0.5, 0.5)) * CELL
		var much := float(heat[sq])
		for id: Variant in covers:
			if (covers[id][0] as Vector2).distance_to(mid) < screens_within:
				much *= float(covers[id][1])
		out.append([mid, much])
	for id: Variant in lures:
		out.append(lures[id])
	return out


## The heat within `reach` metres of `at` (the field's frame), nearer counting more.
func heat_near(at: Vector2, reach: float) -> float:
	var total := 0.0
	for entry: Array in hot():
		var far := (entry[0] as Vector2).distance_to(at)
		if far < reach:
			total += float(entry[1]) * (1.0 - far / reach)
	return total


## Where the Watcher is on its round, in the field's frame.
func _where() -> Vector2:
	return _middle + Vector2(_lane(band, 0), front)


## The share of its pace it goes at here: slower past hot ground.
func lingering() -> float:
	if heat.is_empty() and lures.is_empty():
		return 1.0
	return maxf(1.0 / (1.0 + heat_near(_where(), lingers_within) / maxf(heat_to_halve, 0.01)), slowest)


## A hot place for the Watcher standing at `from` (in the world) to look at,
## or nothing: the hotter the ground in reach the oftener there is one, and
## the hotter a square the oftener it is the one.
func hot_spot(from: Vector3) -> Variant:
	if heat.is_empty() and lures.is_empty():
		return null
	var at := field_of(from)
	var near := []
	var total := 0.0
	for entry: Array in hot():
		if (entry[0] as Vector2).distance_to(at) < drawn_within:
			near.append(entry)
			total += float(entry[1])
	if total <= 0.0 or randf() > total / (total + heat_to_draw):
		return null
	var pick := randf() * total
	for entry: Array in near:
		pick -= float(entry[1])
		if pick <= 0.0:
			var mid: Vector2 = entry[0] + Vector2(randf() - 0.5, randf() - 0.5) * CELL * 0.6
			var off: Vector3 = _world.call(&"origin_offset") if _world != null and _world.has_method(&"origin_offset") else Vector3.ZERO
			var spot := Vector3(mid.x - off.x, 0.0, mid.y - off.z)
			if _world != null and _world.has_method(&"height_at"):
				spot.y = float(_world.call(&"height_at", spot, 0.0))
			return spot
	return null


## The heat going, `delta` seconds of it. (Every couple of seconds, all at once.)
func _cool(delta: float) -> void:
	_cool_in += delta
	if _cool_in < 2.0 or (heat.is_empty() and grudge <= 0.0):
		return
	var day := float(_enviro.get("day_minutes")) * 60.0 if _enviro != null and _enviro.get("day_minutes") != null else 2160.0
	var keep := pow(0.5, _cool_in / maxf(cools_days * day, 1.0))
	_cool_in = 0.0
	grudge = grudge * keep if grudge * keep > 0.05 else 0.0
	for sq: Vector2i in heat.keys():
		heat[sq] = float(heat[sq]) * keep
		if float(heat[sq]) < 0.05:
			heat.erase(sq)


## The heat, for the save; and put back.
func saved() -> Dictionary:
	var out := []
	for sq: Vector2i in heat:
		out.append([sq.x, sq.y, float(heat[sq])])
	return {"heat": out, "grudge": grudge}


func restore(data: Variant) -> void:
	heat.clear()
	grudge = 0.0
	if data is Dictionary:
		grudge = float((data as Dictionary).get("grudge", 0.0))
		for entry: Variant in (data as Dictionary).get("heat", []):
			if entry is Array and (entry as Array).size() >= 3:
				heat[Vector2i(int(entry[0]), int(entry[1]))] = float(entry[2])


## How long the night is, seconds: the time the sun is lower than the Watcher
## comes out at (`night_sun`), from the sky's day and tilt. Nought with no sky.
func night_seconds() -> float:
	if _enviro == null or _enviro.get("day_minutes") == null:
		return 0.0
	var day := float(_enviro.get("day_minutes")) * 60.0
	var tilt := deg_to_rad(float(_enviro.get("latitude"))) if _enviro.get("latitude") != null else 0.0
	var low := -0.12 if watchers.is_empty() else watchers[0].night_sun
	# (The sun's height is sin(angle) * cos(tilt): under `low` for this share of the turn.)
	var s := clampf(-low / maxf(cos(tilt), 0.01), 0.0, 1.0)
	return day * (PI - 2.0 * asin(s)) / TAU


## The length of every lane together, metres.
func round_length() -> float:
	var total := 0.0
	for b in _bands:
		total += _span(b) * 2.0
	return total


## A NEW NIGHT'S ROUND: from one of the island's four extremes, by chance, at
## the pace that finishes it by dawn.
func begin() -> void:
	if not _ready_to_go:
		return
	var night := night_seconds()
	if night > 0.0:
		pace = round_length() / (night * takes)
	across = 1 if randf() < 0.5 else -1
	heading = 1.0 if randf() < 0.5 else -1.0
	# (A GRUDGE: the likelier, the more of it, that it begins at the extreme
	# nearest the player.)
	var explorer := get_node_or_null(explorer_path) as Node3D
	if explorer != null and grudge > 0.0 and randf() < grudge / (grudge + maxf(grudge_to_even, 0.01)):
		var me := field_of(explorer.global_position) - _middle
		across = 1 if me.x < 0.0 else -1
		heading = 1.0 if me.y < 0.0 else -1.0
	band = 0 if across > 0 else _bands - 1
	front = -heading * _span(band)


## On along its lane for `delta` seconds; and at the lane's end, onto the next.
func advance(delta: float) -> void:
	front += heading * pace * delta * lingering()
	if absf(front) > _span(band) and front * heading > 0.0:
		# (The last lane done before dawn: back over them the other way.)
		if band + across < 0 or band + across >= _bands:
			across = -across
		band = clampi(band + across, 0, _bands - 1)
		heading = -heading
		front = -heading * _span(band)


## How far across the lanes (from the island's middle) lane `i` of band `b` lies.
func _lane(b: int, i: int) -> float:
	# (The lanes are centred on the island: the outermost two are as far in from
	# its rim as each other, and none lies off it.)
	return -spacing * float(_bands * maxi(count, 1)) * 0.5 + spacing * (0.5 + float(b * count + i))


## How far along its lanes a band reaches either side of the middle: its
## longest lane's half length (the island is round), and a little over.
func _span(b: int) -> float:
	var nearest := INF
	for i in count:
		nearest = minf(nearest, absf(_lane(b, i)))
	return sqrt(maxf(_reach * _reach - nearest * nearest, 0.0)) + 10.0


func _process(delta: float) -> void:
	if not _ready_to_go:
		return
	var out := false
	var held := false
	for w in watchers:
		out = out or w.presence > 0.0
		held = held or w.seeing
	# (It goes on only while it is about: by day it waits.)
	var night := not watchers.is_empty() and watchers[0].is_inside_tree() and bool(watchers[0].call(&"_night"))
	if night and not _was_night:
		begin()
	_was_night = night
	if night and not held:
		advance(delta)
	elif not night and not out:
		_cool(delta)
		return
	# Its place: on the ground under its lane, if that is ground it can stand
	# on. (Asked of the island every few frames: the ground does not change
	# under it much in that time.)
	_tick += 1
	_cool(delta)
	var off: Vector3 = _world.call(&"origin_offset")
	for i in watchers.size():
		var w := watchers[i]
		if not w.is_inside_tree():
			continue
		var x := _middle.x + _lane(band, i) - off.x
		var z := _middle.y + front - off.z
		if (_tick + i) % 4 == 0 or w.post == Vector3.ZERO:
			var y := float(_world.call(&"height_at", Vector3(x, 0.0, z), -1e9))
			var at := Vector3(x, y, z)
			var inside := Vector2(_lane(band, i), front).length() < _reach
			w.post_dry = y > -1e8 and inside and not Watcher.under_water(_water, at)
			# (And the ground it is coming to: it takes `SINKS` seconds to be
			# gone, so it starts before the water, not at it. Looked at every few
			# metres, so that no stream is stepped over.)
			var ahead := pace * SINKS
			var looks := clampi(int(ceil(ahead / 5.0)), 1, 20)
			for k in range(1, looks + 1):
				if not w.post_dry:
					break
				var p := Vector3(x, 0.0, z + heading * ahead * float(k) / float(looks))
				p.y = float(_world.call(&"height_at", p, -1e9))
				w.post_dry = p.y > -1e8 and not Watcher.under_water(_water, p)
			w.set_meta(&"post_y", y)
		var want_y := float(w.get_meta(&"post_y", w.post.y))
		w.post = Vector3(x, lerpf(w.post.y, want_y, clampf(delta * 6.0, 0.0, 1.0)) if w.post_dry and w.presence > 0.0 else want_y, z)
