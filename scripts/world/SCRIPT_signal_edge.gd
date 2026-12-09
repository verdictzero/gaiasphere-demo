class_name SignalEdge
extends Node

# THE EDGE OF THE WORLD IS THE EDGE OF THE SIGNAL (the user: "as the player gets
# toward the edge of the island, reduce the CRT quality like you're slowly
# de-tuning the channel to the point it is impossible to see, if you keep going
# you get the message ... YOU STOPPED EXISTING").
#
# A WARNING, NOT A TRAP (the user: "a slow build through layers of CRT TV
# channel failure, no instant death ... the player should be able to back out
# of the static situation, meant to serve more as a warning than an instakill;
# but it will kill you").
#
# How far past the island's shore the eye is, along its own bearing from the
# island's middle. The shore here is where the ground goes down under the
# cloud deck (the coast wobbles, so it is found for each bearing, once, by
# walking out along it), in the thick of the wood at the edge (Flora's RIM).
# From `from` metres inside the shore the channel starts to go
# (CrtMenu.detune; the set comes on for it if it was switched off), failure
# after failure, evenly with the distance (SHADER_crt's stages), and by `lost`
# metres out there is nothing but snow. It goes no faster than `builds`
# a second however quickly the edge is come at, and comes back as the player
# turns back. In nothing but the snow for `grace` seconds, they stop existing:
# Vitals' death, its screen (black, the words in white) as for the Watcher's
# ray, the static going to black under it; and they are back at the start.
#
# DOWN INTO THE CLOUD, out at the edge (walked down through the wood and into
# it): the same, only quicker. (SCRIPT_explorer.gd's own "fell into the cloud
# sea" leaves it to this, `watching`.)

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
@export var vitals_path: NodePath = ^"../Vitals"
@export var sea_path: NodePath = ^"../CloudSea"
## Metres from the shore (minus: inland) where the picture starts to go, and
## where it is gone.
@export var from := -30.0
@export var lost := 280.0
## How fast the channel may go, a share a second (going out; coming back, the
## faster `recovers`), and in the cloud.
@export var builds := 0.12
@export var recovers := 0.4
@export var sinks := 0.25
## Seconds in nothing but snow before the end (to turn back in).
@export var grace := 5.0
## Seconds for the static to go under the dark, at the end.
@export var goes_black := 0.7
const WORDS := "YOU STOPPED EXISTING"
## There is an edge to the world here: the fall into the cloud is this one's.
static var watching := false

var _field: IslandField
var _sea_y := -30.0
var _world: Node
var _explorer: Node3D
var _vitals: Node
var _shore := {}            # whole degrees of bearing -> metres from the middle to the shore
var _to := 0.0              # how far off the channel it should be
var _gone := 0.0            # seconds with no picture
var _ending := -1.0         # seconds since the end came (-1: it has not)
## (For tests.) How far past the shore the eye last was, metres.
var past := 0.0


func _ready() -> void:
	_world = get_node_or_null(world_path)
	_explorer = get_node_or_null(explorer_path) as Node3D
	_vitals = get_node_or_null(vitals_path)
	if _world != null and _world.has_method(&"get_field"):
		_field = _world.call(&"get_field")
	var sea := get_node_or_null(sea_path)
	if sea != null and sea.has_method(&"surface_y"):
		_sea_y = float(sea.call(&"surface_y"))
	watching = _field != null


func _exit_tree() -> void:
	CrtMenu.detune = 0.0
	watching = false


## Metres from the island's middle to its shore along `deg` (whole degrees),
## found once: the last ground over the cloud deck walking out along it.
func _shore_at(deg: int) -> float:
	deg = posmod(deg, 360)
	if _shore.has(deg):
		return _shore[deg]
	var mid := _field.hub_center
	var dir := Vector2.from_angle(deg_to_rad(float(deg)))
	var reach := _field.hub_radius
	var last := reach * 0.5
	var r := reach * 0.5
	while r < reach * 1.5:
		var p := mid + dir * r
		var at := _field.sample(p.x, p.y)
		if bool(at.get("on_land", false)) and float(at["height"]) > _sea_y:
			last = r
		r += 6.0
	_shore[deg] = last
	return last


## Metres past the shore the point `at` (the field's frame) is (minus: inland).
func past_shore(at: Vector3) -> float:
	var rel := Vector2(at.x, at.z) - _field.hub_center
	var bearing := rad_to_deg(rel.angle())
	var lo := floori(bearing)
	var shore := lerpf(_shore_at(lo), _shore_at(lo + 1), bearing - float(lo))
	return rel.length() - shore


func _process(dt: float) -> void:
	if _field == null or _explorer == null:
		return
	# THE END: the static goes to black under Vitals' dark, and stays off
	# until they are back at the start.
	if _ending >= 0.0:
		_ending += dt
		CrtMenu.detune = move_toward(CrtMenu.detune, 0.0, dt / goes_black)
		if _ending < goes_black + 3.0:
			return
		_ending = -1.0
		_gone = 0.0
	var off: Vector3 = _world.call(&"origin_offset") if _world.has_method(&"origin_offset") else Vector3.ZERO
	past = past_shore(_explorer.global_position + off)
	_to = clampf((past - from) / (lost - from), 0.0, 1.0)
	# Down in the cloud (not in the cave, which goes under its level inside):
	# gone, the quicker.
	var sunk := _explorer.global_position.y < _sea_y - 4.0 and not Cave.inside
	if sunk:
		_to = 1.0
	var rate := sinks if sunk else (builds if _to > CrtMenu.detune else recovers)
	CrtMenu.detune = move_toward(CrtMenu.detune, _to, dt * rate)
	_gone = _gone + dt if CrtMenu.detune >= 0.999 else 0.0
	if _gone >= grace:
		_end()


## THEY STOP EXISTING: Vitals' death (its screen: black, the words in white),
## and back at the start. (Not to be killed, in debug: only put back.)
func _end() -> void:
	_ending = 0.0
	if _vitals != null and _vitals.has_method(&"die") and not Vitals.debug:
		_vitals.call(&"die", DeathNote.new(WORDS, "TURN BACK FROM THE STATIC"))
	else:
		_explorer.call(&"arrive")
