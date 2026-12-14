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
	_world = get_node_or_null(world_path)
	_water = get_node_or_null(water_path)
	_enviro = get_node_or_null(enviro_path)
	for i in count:
		var w := Watcher.new()
		w.name = "Watcher%d" % (i + 1)
		w.patrol = true
		w.scan_reach = scan_reach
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
	band = 0 if across > 0 else _bands - 1
	heading = 1.0 if randf() < 0.5 else -1.0
	front = -heading * _span(band)


## On along its lane for `delta` seconds; and at the lane's end, onto the next.
func advance(delta: float) -> void:
	front += heading * pace * delta
	if absf(front) > _span(band) and front * heading > 0.0:
		# (The last lane done before dawn: back over them the other way.)
		if band + across < 0 or band + across >= _bands:
			across = -across
		band = clampi(band + across, 0, _bands - 1)
		heading = -heading
		front = -heading * _span(band)


## How far across the lanes (from the island's middle) lane `i` of band `b` lies.
func _lane(b: int, i: int) -> float:
	return -_reach + spacing * (0.5 + float(b * count + i))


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
		return
	# Its place: on the ground under its lane, if that is ground it can stand
	# on. (Asked of the island every few frames: the ground does not change
	# under it much in that time.)
	_tick += 1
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
