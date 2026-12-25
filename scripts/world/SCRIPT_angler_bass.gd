class_name AnglerBass
extends Node3D

# THE ANGLER BASS (the user: "the angler bass will hunt players that stay in
# water too long, quick rapid insta kill penalty"). There is one, and it is
# wherever the water is: the mere, the ring river.
#
# HOW LONG IS TOO LONG. Out of your depth (`depth`, afloat or under), the time
# adds up; standing in the shallows or ashore it runs off again, `dries` times
# as fast. The allowance is `patience`: a straight swim across the mere takes
# some 60 seconds, and the stamina lasts about as long, so a crossing makes it,
# seen off by the light at the end of it, and dawdling does not. THE FIRST SWIM IS SPARED:
# the game begins on the bed of the mere, in the wreck, so until they have once
# stood ashore the allowance is `first_patience`.
#
#   AWAY    nothing is there, nothing is drawn, nothing is worked out.
#   STALK   the last `warns` seconds of the allowance. It comes up out of the
#           deep somewhere ahead and goes round them, drawing in, its back just
#           cutting the surface and the lure's eye standing out of the water,
#           lit. This is all the warning there is.
#   SINK    the light goes out and it goes down, for `sinks` seconds.
#   RUSH    up from below at `rush_speed`: under a second.
#   BITE    the head is dragged round to look, the jaws shut, and that is that,
#           whatever health there was (Vitals.die).
#   LEAVE   they got out of the water in time (any time before the bite): it
#           turns away and goes down.
#
# It is not after anyone flying, driving, in the cave, or in god mode. It wants
# a clear line for the rush (past the ground, the rocks, the wreck's hull), and
# goes round for one if there is none.
#
# THE MODEL (assets/angler_bass, its NOTES.md) stands on a lake bed facing +Z;
# here it hangs from its own middle facing -Z, so that this node is where the
# fish is and looks where it is going.

enum {AWAY, STALK, SINK, RUSH, BITE, LEAVE}

@export var world_path: NodePath = ^"../GaiaSphere"
@export var water_path: NodePath = ^"../RiverWater"
@export var explorer_path: NodePath = ^"../Explorer"
@export var vitals_path: NodePath = ^"../Vitals"
## Seconds out of their depth before it kills, and on the first swim of all.
@export var patience := 70.0
@export var first_patience := 180.0
## The last of those seconds, in which it is seen; and the last of these, in
## which it is not.
@export var warns := 18.0
@export var sinks := 1.6
## How many times faster the time runs off out of the water than it adds up in it.
@export var dries := 3.0
## Water over the feet that counts as out of one's depth, and as safe, metres.
@export var depth := 1.3
@export var shallows := 1.0
## Metres a second: going round them, and coming for them.
@export var swim_speed := 5.5
@export var rush_speed := 17.0
## How far off it goes round them, when it is first seen and at the last.
@export var circles := Vector2(15.0, 8.0)
## Its size against the model's own (3.5 m from jaw to tail).
@export var size := 1.25
## How fast the bite goes against the clip.
@export var bite_rate := 1.25

const MODEL := "res://assets/angler_bass/anglerbass.glb"
## In the model's metres: its middle over its origin; from the middle, forward of
## it, where a thing is between the jaws; how far down its middle is kept (its
## fin is 0.85 up: it stands out of the water), and how far its belly is.
const MIDDLE := 1.35
const MOUTH := Vector3(0.0, -0.12, -1.0)
const BACK := 0.46
const BELLY := 0.86
## The Gulp clip: the jaws are widest, shut on what is in them, and closed.
const WIDEST := 0.42
const SHUT := 0.62
const LURE := Color(0.72, 1.0, 0.28)

## Seconds in the water so far, and what it is doing. (For the console and tests.)
var soaked := 0.0
var state := AWAY
## Players it has had.
var eaten := 0

var _world: Node
var _water: Node
var _explorer: Node3D
var _vitals: Node
var _anim: AnimationPlayer
var _model: Node3D
var _light: OmniLight3D
var _glow: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _spared := true            # not yet stood ashore: the first swim
var _t := 0.0                  # seconds in this state
var _vel := Vector3.ZERO
var _to := Vector3.ZERO        # where it is making for
var _think := 0.0
var _side := 1.0               # which way round it goes
var _lit := 0.0                # the lure, 0..1
var _held := Vector3.ZERO
var _ring := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_world = get_node_or_null(world_path)
	_water = get_node_or_null(water_path)
	_explorer = get_node_or_null(explorer_path) as Node3D
	_vitals = get_node_or_null(vitals_path)
	# (After the player has moved: what it has hold of stays held.)
	process_physics_priority = 60
	visible = false
	if not ResourceLoader.exists(MODEL):
		set_physics_process(false)
		return
	_model = (load(MODEL) as PackedScene).instantiate() as Node3D
	_model.scale = Vector3.ONE * size
	_model.rotation.y = PI
	_model.position.y = -MIDDLE * size
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lure()
	_anim.play(&"Swim")
	_anim.active = false
	add_to_group(Prewarm.GROUP)


## THE LURE: a light on the bulb, and a glow round it that carries through the
## water. (The water's fog takes a small bright thing in a few metres, above the
## surface and below it; this is drawn after both.)
func _lure() -> void:
	var skeleton := _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bulb := BoneAttachment3D.new()
	bulb.bone_name = "bulb"
	skeleton.add_child(bulb)
	_light = OmniLight3D.new()
	_light.light_color = LURE
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	bulb.add_child(_light)
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.12, 0.4, 1.0])
	fall.colors = PackedColorArray([Color(1, 1, 1), Color(0.5, 0.5, 0.5), Color(0.1, 0.1, 0.1), Color(0, 0, 0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fall
	disc.width = 64
	disc.height = 64
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glow_mat.disable_fog = true
	_glow_mat.albedo_texture = disc
	_glow_mat.albedo_color = Color.BLACK
	_glow_mat.render_priority = 112          # (over the underwater pass, 110)
	var card := QuadMesh.new()
	card.size = Vector2(5.0, 5.0)
	card.material = _glow_mat
	_glow = MeshInstance3D.new()
	_glow.mesh = card
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.add_child(_glow)


## FIRST TIMES (SCRIPT_prewarm.gd): it is brought up in front of the eye, lit.
func warm(stage: Node3D) -> void:
	if state != AWAY or _model == null:
		return
	visible = true
	global_position = stage.global_position
	_shine(1.0)
	stage.tree_exiting.connect(func() -> void:
		if state == AWAY:
			visible = false
			_shine(0.0))


# ------------------------------------------------------------------ the hunt

## The allowance as it stands, seconds.
func allowance() -> float:
	return first_patience if _spared else patience


## Bring it on now, if they are in the water (the console); and call it off.
func hunt() -> void:
	soaked = maxf(soaked, allowance() - warns)


func call_off() -> void:
	soaked = 0.0
	if state != AWAY and state != BITE:
		_go(LEAVE)


func _physics_process(delta: float) -> void:
	if _explorer == null or _water == null or _world == null:
		return
	var game := _fair_game()
	var over := float(_explorer.get("deep"))
	if game and over > depth:
		soaked += delta
	else:
		soaked = maxf(soaked - delta * dries, 0.0)
		if game and over < 0.3 and _explorer.has_method(&"is_on_floor") and bool(_explorer.call(&"is_on_floor")):
			_spared = false
	var left := allowance() - soaked
	if state == AWAY:
		if left > warns or not game or over <= depth:
			return
		if left > sinks:
			_come_up()
		else:
			_lurk()
		if state == AWAY:
			return
	_t += delta
	match state:
		STALK:
			_stalk(delta, left, game and over > shallows)
		SINK:
			_sink(delta, game and over > shallows)
		RUSH:
			_rush(delta, game and over > shallows)
		BITE:
			_bite(delta)
		LEAVE:
			_leave(delta, left, game and over > depth)
	_show(delta)


## Is the player anyone it could be after?
func _fair_game() -> bool:
	return _explorer.get("arrived") == true and _explorer.get("flying") != true and _explorer.get("driving") == null \
			and not Vitals.debug and not Cave.inside and not (_vitals != null and _vitals.get("_dead") == true)


func _go(to: int) -> void:
	state = to
	_t = 0.0
	_think = 0.0
	match to:
		AWAY:
			visible = false
			_vel = Vector3.ZERO
			_shine(0.0)
			_anim.active = false
		STALK, LEAVE:
			_play(&"Swim", 0.3)
		RUSH:
			_play(&"Dart", 0.1, 1.8)
		BITE:
			_play(&"Gulp", 0.08, bite_rate)


func _play(clip: StringName, blend: float, rate := 1.0) -> void:
	_anim.active = true
	_anim.play(clip, blend, rate)


func _eye() -> Vector3:
	return _explorer.global_position + Vector3.UP * float(_explorer.get("eye_height"))


## Out of the deep, somewhere ahead of them, well off.
func _come_up() -> void:
	if _think > 0.0:
		_think -= get_physics_process_delta_time()
		return
	_think = 0.1
	var ahead := -_explorer.global_basis.z
	var th := atan2(ahead.z, ahead.x) + _rng.randf_range(-0.9, 0.9)
	var at: Variant = _spot(th, _rng.randf_range(16.0, 24.0), 7.0, true)
	if at == null:
		at = _spot(_rng.randf() * TAU, _rng.randf_range(9.0, 16.0), 7.0, true)
	if at != null:
		_appear(at)
		_go(STALK)


## Too late for that: straight into the dark under them.
func _lurk() -> void:
	var at: Variant = _spot(_rng.randf() * TAU, _rng.randf_range(7.0, 11.0), 8.0, true)
	if at != null:
		_appear(at)
		_go(SINK)


func _appear(at: Vector3) -> void:
	global_position = at
	_to = at
	_vel = Vector3.ZERO
	_lit = 0.0
	_side = 1.0 if _rng.randf() < 0.5 else -1.0
	look_at(at + (_eye() - at) * Vector3(1, 0, 1) + Vector3(0.01, 0, 0))
	visible = true


## Round them, nearer all the time, up at the surface with the lure lit.
func _stalk(delta: float, left: float, wet: bool) -> void:
	if not wet:
		_go(LEAVE)
		return
	if left <= sinks:
		_go(SINK)
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.25
		var off := global_position - _explorer.global_position
		var r := lerpf(circles.y, circles.x, clampf((left - sinks) / maxf(warns - sinks, 0.1), 0.0, 1.0))
		var th := atan2(off.z, off.x)
		# (On round; or where there is no water that way, the other way about.)
		var found: Variant = null
		for lead in [0.6, 0.3, -0.6, 0.0, -1.2, 1.2, 2.2, -2.2, PI]:
			found = _spot(th + float(lead) * _side, r, 0.0, false)
			if found == null:
				found = _spot(th + float(lead) * _side, r * 0.6, 0.0, false)
			if found != null:
				if float(lead) < 0.0:
					_side = -_side
				break
		if found != null:
			_to = found
	_swim(delta, _to, swim_speed, 2.2)


## Under, and dark.
func _sink(delta: float, wet: bool) -> void:
	if not wet:
		_go(LEAVE)
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.2
		var off := global_position - _explorer.global_position
		var th := atan2(off.z, off.x)
		if _t >= sinks and _clear(global_position, _eye()):
			_vel = (_eye() - global_position).normalized() * rush_speed * 0.4
			_go(RUSH)
			return
		# (No clear line to them from here: round to where there is one.)
		for lead in ([0.0, 0.5, -0.5] if _t < sinks else [0.5, 1.0, 1.6, -0.5, -1.0, -1.6, 2.4, PI]):
			var found: Variant = _spot(th + float(lead) * _side, 8.5, 8.0, _t >= sinks)
			if found != null:
				_to = found
				break
	_swim(delta, _to, swim_speed * 1.6, 4.0)


## Up from below.
func _rush(delta: float, wet: bool) -> void:
	if not wet:
		_go(LEAVE)
		return
	if _t > 2.5:
		_go(SINK)              # (something came between)
		return
	var eye := _eye()
	var gap := eye - _mouth()
	var speed := minf(_vel.length() + 34.0 * delta, rush_speed)
	if gap.length() <= speed * WIDEST / bite_rate * 0.6:
		_held = _explorer.global_position
		_go(BITE)
		return
	_vel = gap.normalized() * speed
	_turn(delta, _vel, 9.0)
	global_position += _vel * delta


func _bite(delta: float) -> void:
	var into := _t * bite_rate
	if not _fair_game():
		_go(LEAVE)
		return
	# What it has hold of goes nowhere, and is made to look.
	_explorer.global_position = _held
	if _explorer.get("velocity") != null:
		_explorer.set("velocity", Vector3.ZERO)
	var eye := _eye()
	var gap := eye - _mouth()
	if _explorer.has_method(&"look_toward"):
		_explorer.call(&"look_toward", global_position + (global_position - _mouth()) * 0.2, 1.0 - exp(-22.0 * delta))
	_turn(delta, eye - global_position, 9.0)
	# (On the eye as the jaws are widest, and past it as they shut.)
	global_position += gap * clampf(delta / maxf((WIDEST - into) / bite_rate, delta * 3.0), 0.0, 1.0)
	_churn(delta, 1.0)
	if into >= SHUT:
		eaten += 1
		soaked = 0.0
		if _vitals != null:
			_vitals.call(&"die", DeathNote.eaten(), true)
		_go(AWAY)


## Away, and down.
func _leave(delta: float, left: float, back_in: bool) -> void:
	if back_in and left <= warns and _t > 1.0:
		_go(STALK)
		return
	var off := global_position - _explorer.global_position
	if _t > 7.0 or off.length() > 45.0:
		_go(AWAY)
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.3
		for lead in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
			var way := atan2(off.z, off.x) + float(lead)
			var at := _in_water(global_position + Vector3(cos(way), 0.0, sin(way)) * 9.0, 9.0)
			if at != Vector3.INF:
				_to = at
				break
	_swim(delta, _to, swim_speed * 1.3, 3.0)


# ------------------------------------------------------------------ the water, and moving in it

## A place in the water on bearing `th` from the player, `r` off and `down` under
## the surface (or as near as there is room for), with water all the way to it;
## or null. `clear`: and nothing solid between.
func _spot(th: float, r: float, down: float, clear: bool) -> Variant:
	var from := _explorer.global_position
	var way := Vector3(cos(th), 0.0, sin(th))
	var step := 3.0
	while step < r:
		if _depth(from + way * step) < 1.2:
			return null
		step += 3.0
	var at := _in_water(from + way * r, down)
	if at == Vector3.INF or (clear and not _clear(at, _eye())):
		return null
	return at


## How deep the water is there, metres (0 with none).
func _depth(at: Vector3) -> float:
	var level := float(_water.call(&"world_level_at", at))
	return 0.0 if is_nan(level) else maxf(level - float(_world.call(&"height_at", at, level)), 0.0)


## `at` brought to `down` metres under the surface there, its back no higher than
## just through it and its belly off the bed; Vector3.INF with no water to be in.
func _in_water(at: Vector3, down: float) -> Vector3:
	var level := float(_water.call(&"world_level_at", at))
	if is_nan(level):
		return Vector3.INF
	var bed := float(_world.call(&"height_at", at, level))
	if level - bed < 1.5:
		return Vector3.INF
	var top := level - BACK * size
	return Vector3(at.x, minf(maxf(level - down, bed + BELLY * size), top), at.z)


func _clear(a: Vector3, b: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var ask := PhysicsRayQueryParameters3D.create(a, b)
	if _explorer is CollisionObject3D:
		ask.exclude = [(_explorer as CollisionObject3D).get_rid()]
		ask.collision_mask = (_explorer as CollisionObject3D).collision_mask
	return get_world_3d().direct_space_state.intersect_ray(ask).is_empty()


func _mouth() -> Vector3:
	return global_transform * (MOUTH * size)


## A step toward `to`, never out of the water.
func _swim(delta: float, to: Vector3, speed: float, nimble: float) -> void:
	var gap := to - global_position
	var want := gap.limit_length(1.0) * speed
	_vel = _vel.lerp(want, 1.0 - exp(-nimble * delta))
	var next := global_position + _vel * delta
	var held := _in_water(next, INF if _depth(next) < 1.5 else maxf(float(_water.call(&"world_level_at", next)) - next.y, 0.0))
	if held == Vector3.INF:
		_vel *= 0.5
		_think = 0.0
	else:
		global_position = held
	_turn(delta, _vel, nimble)
	_anim.speed_scale = clampf(_vel.length() / 3.0, 0.7, 2.2) if state != BITE else 1.0
	var level := float(_water.call(&"world_level_at", global_position))
	if level - global_position.y < BACK * size + 0.4:
		_churn(delta, 0.35)


## Round toward the way it is going, banking into it.
func _turn(delta: float, way: Vector3, nimble: float) -> void:
	if way.length_squared() < 0.04:
		return
	var up := Vector3.UP if absf(way.normalized().y) < 0.98 else -global_basis.z.slide(Vector3.UP).normalized()
	var want := Basis.looking_at(way, up)
	var veer := wrapf(want.get_euler().y - global_basis.get_euler().y, -PI, PI)
	want = want * Basis(Vector3.BACK, clampf(veer * 0.5, -0.5, 0.5))
	global_basis = global_basis.orthonormalized().slerp(want, 1.0 - exp(-nimble * delta)).orthonormalized()


## Rings on the water over it.
func _churn(delta: float, strength: float) -> void:
	_ring -= delta
	if _ring <= 0.0 and _water.has_method(&"ripple"):
		_ring = 0.07 if strength > 0.5 else 0.45
		var off := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * (1.2 if strength > 0.5 else 0.3)
		_water.call(&"ripple", global_position + off, strength)


## The lure: up while it stalks, out as it goes under, and lit again in the bite.
func _show(delta: float) -> void:
	var want := 0.0
	match state:
		STALK:
			want = clampf(_t / 2.5, 0.0, 1.0) * (0.85 + 0.15 * sin(_t * 5.0))
		BITE:
			want = 1.0
	_shine(move_toward(_lit, want, delta * (12.0 if state == BITE else 2.2)))


func _shine(lit: float) -> void:
	_lit = lit
	# (In the bite it is against the teeth: a share of it, or they are only white.)
	_light.light_energy = lit * (0.35 if state == BITE else 2.4)
	_light.visible = lit > 0.01
	_glow.visible = lit > 0.01
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or not _glow.visible:
		return
	# (The water between takes it, slowly; close to, the card would be a fog of
	# its own over the picture.)
	var far := cam.global_position.distance_to(_glow.global_position)
	var g := 1.6 * lit * exp(-far / 30.0) * smoothstep(2.0, 7.0, far)
	_glow_mat.albedo_color = Color(LURE.r * g, LURE.g * g, LURE.b * g)
