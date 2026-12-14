class_name Watchers
extends Node

# THE LINE OF WATCHERS. Seven of them (SCRIPT_watcher.gd, each one `patrol`),
# abreast, `spacing` metres apart, going slowly over the island together and
# searching the ground round themselves with their lights as they go: A GRID.
# The island is divided into lanes `spacing` apart; the seven hold seven lanes
# side by side (a BAND) and go down them at `pace`, from one shore to the other;
# then they take the next seven lanes and come back; and after the last band
# the first again. All of the island is gone over, band by band.
#
# NONE OF THEM IS EVER IN THE WATER: where one's place in the line is over the
# mere or a river (or off the island's edge) it goes into the ground, and comes
# up again when its place is on dry ground (Watcher.under_water).
#
# WHILE ONE OF THEM HAS SEEN THE PLAYER THE LINE STANDS: they do not walk on
# past what they have found.
#
# They are about only at night, as the one was. EACH NIGHT THEY COME TO THE
# PLAYER (the user: "i havent seen any obeslisks roaming around at night in a
# while": a night lets the line go over one band of the island, so a place saw
# them one night in six). At nightfall the line takes the band the player is
# in, and comes up `comes_from` metres off along it, coming their way; past
# them it goes on over the island band by band as before.
#
# AND ONE THAT IS NOT IN THE LINE (the user: "have one spawn relatively near
# the player after dark"): `near`, a Watcher on its own, which is there some
# tens of metres from the player (its `stands_off`) as soon as it is dark,
# whatever the line is doing, and keeps near them all night as the first one did.

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
@export var water_path: NodePath = ^"../RiverWater"
@export var count := 7
## Metres between one and the next, and how fast the line goes, metres a second.
@export var spacing := 60.0
@export var pace := 2.5
## How far in from the island's rim they keep, as a share of its radius.
@export_range(0.0, 0.5) var keeps_in := 0.06
## How far from the player, along their band, the line comes up at nightfall,
## metres (some four minutes off at its pace).
@export var comes_from := 600.0

## Seconds one takes to be gone (its `presence` falls a quarter a second).
const SINKS := 4.5

var watchers: Array[Watcher] = []
var near: Watcher
var band := 0
var front := 0.0                 # metres along the lanes, from the island's middle
var heading := 1.0
var _world: Node
var _water: Node
var _middle := Vector2.ZERO      # the island's, in the field's frame
var _reach := 0.0
var _bands := 1
var _ready_to_go := false
var _tick := 0
var _was_night := false


func _ready() -> void:
	_world = get_node_or_null(world_path)
	_water = get_node_or_null(water_path)
	for i in count:
		var w := Watcher.new()
		w.name = "Watcher%d" % (i + 1)
		w.patrol = true
		w.explorer_path = explorer_path
		w.world_path = world_path
		w.water_path = water_path
		watchers.append(w)
		# (Beside this, not under it: they find the rest of the world as the one did.)
		get_parent().add_child.call_deferred(w)
	near = Watcher.new()
	near.name = "WatcherNear"
	near.explorer_path = explorer_path
	near.world_path = world_path
	near.water_path = water_path
	get_parent().add_child.call_deferred(near)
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
	front = -_span(0)
	_ready_to_go = true
	print("[watchers] %d in a line %d m apart: %d bands over an island %d m across, some %d minutes to cross it once" % [
			count, int(spacing), _bands, int(_reach * 2.0), int(_reach * 2.0 / pace / 60.0)])


## THE LINE COMES TO THE PLAYER: onto the band they are in, `comes_from`
## metres off along it (in the island, and where it is longest the way they
## are not near the end of), heading their way.
func to_player() -> void:
	var explorer := get_node_or_null(explorer_path) as Node3D
	if explorer == null or not _ready_to_go:
		return
	var off: Vector3 = _world.call(&"origin_offset")
	var at := Vector2(explorer.global_position.x + off.x, explorer.global_position.z + off.z) - _middle
	var lane := int(floor((at.x + _reach) / spacing))
	band = clampi(lane / count, 0, _bands - 1)
	var span := _span(band)
	var along := clampf(at.y, -span, span)
	# (From the side with more room, so that it comes from as far as it may.)
	heading = 1.0 if along > 0.0 else -1.0
	front = clampf(along - comes_from * heading, -span, span)


## How far across the lanes (from the island's middle) lane `i` of band `b` lies.
func _lane(b: int, i: int) -> float:
	return -_reach + spacing * (0.5 + float(b * count + i))


## How far along its lanes a band reaches either side of the middle: its
## longest lane's half length (the island is round), and a little over.
func _span(b: int) -> float:
	var nearest := INF
	for i in count:
		nearest = minf(nearest, absf(_lane(b, i)))
	nearest = minf(nearest, spacing * 0.5) if _lane(b, 0) * _lane(b, count - 1) < 0.0 else nearest
	return sqrt(maxf(_reach * _reach - nearest * nearest, 0.0)) + 10.0


func _process(delta: float) -> void:
	if not _ready_to_go:
		return
	var out := false
	var held := false
	for w in watchers:
		out = out or w.presence > 0.0
		held = held or w.seeing
	# (It goes on only while they are about: by day the line waits where it was.)
	var night := not watchers.is_empty() and watchers[0].is_inside_tree() and bool(watchers[0].call(&"_night"))
	if night and not _was_night and not out:
		to_player()
	_was_night = night
	if night and not held:
		front += heading * pace * delta
		if absf(front) > _span(band) and front * heading > 0.0:
			band = (band + 1) % _bands
			heading = -heading
			front = -heading * _span(band)
	elif not night and not out:
		return
	# Each one's place: on the ground under its lane at the front, if that is
	# ground it can stand on. (Asked of the island a few at a time: the ground
	# does not change under one much in a few frames.)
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
			# (And the ground it is coming to: it takes `SINKS` seconds to go into
			# the ground, so it starts before the water, not at it. Looked at every
			# few metres, so that no stream is stepped over.)
			var ahead := pace * SINKS
			var looks := clampi(int(ceil(ahead / 5.0)), 1, 10)
			for k in range(1, looks + 1):
				if not w.post_dry:
					break
				var p := Vector3(x, 0.0, z + heading * ahead * float(k) / float(looks))
				p.y = float(_world.call(&"height_at", p, -1e9))
				w.post_dry = p.y > -1e8 and not Watcher.under_water(_water, p)
			w.set_meta(&"post_y", y)
		var want_y := float(w.get_meta(&"post_y", w.post.y))
		w.post = Vector3(x, lerpf(w.post.y, want_y, clampf(delta * 6.0, 0.0, 1.0)) if w.post_dry and w.presence > 0.0 else want_y, z)
