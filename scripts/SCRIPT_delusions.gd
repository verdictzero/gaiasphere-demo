class_name Delusions
extends Node

# WHAT A DISTURBED MIND IS SHOWN THAT IS NOT SO (the user: "stealth puzzle
# with psychological horror"). Psychosis (SCRIPT_vitals.gd) has STAGES: 0
# sound, 1 uneasy, 2 disturbed, 3 unhinged. From DISTURBED on, THE GAME LIES TO
# THE PLAYER, and the worse the mind the more it lies (`lying()`: 0, 0, 0.3, 0.7).
# What lies so far:
#
#   THE BARS      health, hunger, stamina, fatigue, psychosis are drawn off
#                 true, drifting (`warp`): Vitals draws what this gives it.
#   THE WORDS     a tooltip or an instrument says something else that it might
#                 have said (`say`): the bedroll's "indoors", the needle's
#                 reading. The lie holds a few seconds; it does not flicker.
#   PHANTOMS      at night, a Watcher that is not there: it stands some way
#                 off with its light going, for a few seconds, and is gone. It
#                 sees nothing and harms nothing (Watcher's `phantom`).
#
# NOTHING HERE CHANGES WHAT IS TRUE: only what is shown. The Watcher, the
# heat, the bars' real values are as they were.
#
# TO ADD A DELUSION: anything shown can ask `lying()` (how much to lie),
# `warp(value, id)` (a number, off true), `say(truth, others, id)` (words,
# maybe others), or listen for `deluded(kind)`; anything that happens by
# itself goes in `_process` beside the phantoms, with its own least stage.

signal deluded(kind: StringName)

@export var vitals_path: NodePath = ^"../Vitals"
@export var explorer_path: NodePath = ^"../Explorer"
@export var world_path: NodePath = ^"../GaiaSphere"
## How much is lied at each stage of psychosis.
@export var lies := PackedFloat32Array([0.0, 0.0, 0.3, 0.7])
## The most a bar is drawn off true, of its hundred, at the worst.
@export var bars_off := 30.0
## Seconds a lie in words holds.
@export var holds := 5.0
## Seconds between phantoms at the worst of it, more or less (twice as long,
## disturbed), how far off they stand (least, most), and how long (least, most).
@export var phantom_every := 50.0
@export var phantom_off := Vector2(60.0, 130.0)
@export var phantom_stays := Vector2(5.0, 12.0)

## For a test: a stage, whatever the mind's is.
var stage_override := -1
var _vitals: Node
var _next := 30.0
var _phantom: Watcher
var _gone_in := 0.0
static var _the: Delusions


func _ready() -> void:
	_the = self
	_vitals = get_node_or_null(vitals_path)


func _exit_tree() -> void:
	if _the == self:
		_the = null


func stage() -> int:
	if stage_override >= 0:
		return stage_override
	return int(_vitals.call(&"stage")) if _vitals != null and _vitals.has_method(&"stage") else 0


## HOW MUCH IS LIED NOW, 0 to 1.
static func lying() -> float:
	if _the == null or not is_instance_valid(_the):
		return 0.0
	return _the.lies[clampi(_the.stage(), 0, _the.lies.size() - 1)]


## A number shown (0 to 100), off true by what the mind is lying: `id` keeps
## one bar's drift apart from another's.
static func warp(value: float, id: int) -> float:
	var much := lying()
	if much <= 0.0:
		return value
	var t := Time.get_ticks_msec() * 0.001
	var drift := sin(t * 0.21 + float(id) * 1.7) * 0.6 + sin(t * 0.53 + float(id) * 4.1) * 0.4
	return clampf(value + drift * _the.bars_off * much, 0.0, 100.0)


## Words shown: the truth, or (the likelier the more is lied) one of the
## `others` it might have been. The same answer for `holds` seconds.
static func say(truth: String, others: Array, id: int) -> String:
	var much := lying()
	if much <= 0.0 or others.is_empty():
		return truth
	var span := int(Time.get_ticks_msec() * 0.001 / maxf(_the.holds, 0.1))
	var roll := float(absi(hash([span, id])) % 1000) / 1000.0
	if roll > much:
		return truth
	return String(others[absi(hash([span, id, 7])) % others.size()])


func _process(delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(delta)
	Hitch.add(&"Delusions", hitch_from)


func _frame_job(delta: float) -> void:
	# PHANTOMS: at night, disturbed or worse.
	if _phantom != null:
		_gone_in -= delta
		if _gone_in <= 0.0 or not is_instance_valid(_phantom):
			if is_instance_valid(_phantom):
				_phantom.queue_free()
			_phantom = null
		return
	if stage() < 2 or _vitals == null or not bool(_vitals.call(&"is_night")) or _vitals.get("asleep") == true:
		return
	_next -= delta * (1.0 if stage() >= 3 else 0.5)
	if _next <= 0.0:
		_next = phantom_every * randf_range(0.5, 1.5)
		phantom()


## A Watcher that is not there, now, some way off. (Returns it, or nothing.)
func phantom() -> Watcher:
	var explorer := get_node_or_null(explorer_path) as Node3D
	var world := get_node_or_null(world_path)
	if explorer == null or _phantom != null:
		return null
	var a := randf() * TAU
	var at := explorer.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(phantom_off.x, phantom_off.y)
	if world != null and world.has_method(&"height_at"):
		at.y = float(world.call(&"height_at", at, -1e9))
		if at.y < -1e8:
			return null
	var w := Watcher.new()
	w.name = "Phantom"
	w.phantom = true
	w.patrol = true
	w.always = true
	w.explorer_path = explorer_path
	w.world_path = world_path
	w.post = at
	w.post_dry = true
	get_parent().add_child(w)
	_phantom = w
	_gone_in = randf_range(phantom_stays.x, phantom_stays.y)
	deluded.emit(&"phantom")
	return w
