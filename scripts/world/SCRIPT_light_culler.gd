class_name LightCuller
extends Node3D

# NO LIGHT IS PAID FOR THAT CANNOT BE SEEN (the user: "optimize the lighting so
# it isnt taking up cycles off screen / when occluded").
#
# The renderer leaves out a light whose reach is off the screen, but not one
# behind rock: a lamp in the next passage over still shades every wall on the
# screen within its range (and leaks through the rock onto them, with no
# shadows to stop it). And a light with no fade is kept however far off it is.
#
# So, a few times a second, each omni and spot light in the world (not the
# ones carried on the camera: the flashlight, the hand's) is put out, in the
# renderer only, where
#   - its reach is wholly off the screen,
#   - it is past where its distance fade ends (or `far` for one with none),
#   - or it is behind something solid: the line from the eye to it is broken,
#     and has been for `hold` seconds (a light round a corner still lights the
#     wall in view, so it is only put out once it is well round), and the eye is
#     not inside its reach.
# It is put out with RenderingServer.instance_set_visible, under the node:
# whatever owns a light turns it on and off as before, and the node's own
# `visible` is left alone. (A light the node itself hides stays hidden.)
#
# Lights in the group `FADE` (the cave's lamps) go out and come back over a
# moment, by their energy, not at a step.

const FADE := &"light_fade"

## Seconds between looks at every light's reach and distance.
@export var every := 0.15
## How far off a light with no distance fade is still drawn, metres.
@export var far := 220.0
## Lights whose line is looked at, at most, per look (round the lights in
## view, in turn; up to four rays each).
@export var rays := 12
## How long the line to a light is broken before it is put out, seconds.
@export var hold := 0.5
## Seconds for a fading light to go out or come back.
@export var fade_time := 0.35

var _lights: Array[Light3D] = []
var _state := {}          # Light3D -> {"on": bool (in the renderer), "hid": float (seconds the line has been broken), "base": float (energy, FADE lights)}
var _wait := 0.0
var _turn := 0
var _seen: Array[Light3D] = []
var _cast := false        # a look has been taken: rays to cast at the next physics step
## (For tests and the overlay.) How many lights were drawn at the last look, and of how many.
var drawn := 0
var counted := 0


func _ready() -> void:
	get_tree().node_added.connect(_added)
	_walk(get_tree().root)


func _walk(n: Node) -> void:
	_added(n)
	for c in n.get_children():
		_walk(c)


func _added(n: Node) -> void:
	if not (n is OmniLight3D or n is SpotLight3D) or _state.has(n):
		return
	var light := n as Light3D
	_lights.append(light)
	_state[light] = {"on": true, "hid": 0.0, "base": light.light_energy}
	light.tree_exiting.connect(_gone.bind(light), CONNECT_ONE_SHOT)


func _gone(light: Light3D) -> void:
	_lights.erase(light)
	_seen.erase(light)
	_state.erase(light)


func _carried(light: Light3D, cam: Camera3D) -> bool:
	return cam.is_ancestor_of(light)


func _reach(light: Light3D) -> float:
	if light is OmniLight3D:
		return (light as OmniLight3D).omni_range
	return (light as SpotLight3D).spot_range


## (Out is put again at every look, not only when it changes: the node turned
## on by its owner shows itself in the renderer again.)
func _put(light: Light3D, on: bool) -> void:
	var st: Dictionary = _state[light]
	if on and bool(st["on"]):
		return
	st["on"] = on
	RenderingServer.instance_set_visible(light.get_instance(), on and light.is_visible_in_tree())


func _process(dt: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(dt)
	Hitch.add(&"Lights", hitch_from)


func _frame_job(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# The fading lights, every frame: their energy toward on or off.
	for light: Light3D in _lights:
		if not light.is_in_group(FADE):
			continue
		var st: Dictionary = _state[light]
		var want := float(st["base"]) if bool(st.get("want", true)) else 0.0
		if light.light_energy != want:
			light.light_energy = move_toward(light.light_energy, want, float(st["base"]) * dt / fade_time)
			_put(light, light.light_energy > 0.0)
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = every
	var eye := cam.global_position
	var planes := cam.get_frustum()
	_seen.clear()
	_cast = true
	drawn = 0
	counted = 0
	for light: Light3D in _lights:
		if _carried(light, cam):
			continue
		counted += 1
		var at := light.global_position
		var reach := _reach(light)
		var d := eye.distance_to(at)
		var shown := light.is_visible_in_tree()
		var limit := far + reach
		if light.distance_fade_enabled:
			limit = light.distance_fade_begin + light.distance_fade_length
		shown = shown and d < limit
		if shown:
			for p: Plane in planes:
				if p.distance_to(at) > reach:
					shown = false
					break
		var st: Dictionary = _state[light]
		if shown and d > reach:
			# (The line to it is looked at below, a few lights a look.)
			_seen.append(light)
			shown = float(st["hid"]) < hold
		else:
			st["hid"] = 0.0
		_switch(light, shown)
		if shown:
			drawn += 1


## A light on or off, as the looks have it: faded, or at once.
func _switch(light: Light3D, on: bool) -> void:
	if light.is_in_group(FADE):
		_state[light]["want"] = on
		if not on and light.light_energy <= 0.0:
			_put(light, false)
	else:
		_put(light, on)


## THE LINE TO EACH LIGHT IN VIEW, a few a look, in turn (rays are cast in the
## physics step, where the space may be read). Something solid on the line,
## further than a reach from the eye (not the eye's own body, a vehicle round
## it) and short of the light, breaks it.
func _physics_process(_dt: float) -> void:
	if not _cast:
		return
	_cast = false
	var cam := get_viewport().get_camera_3d()
	if cam == null or _seen.is_empty():
		return
	var space := cam.get_world_3d().direct_space_state
	var eye := cam.global_position
	var skip: Array[RID] = []
	var up := cam.get_parent()
	while up != null:
		if up is CollisionObject3D:
			skip.append((up as CollisionObject3D).get_rid())
		up = up.get_parent()
	var n := mini(rays, _seen.size())
	# (Each light in view is looked at once every so many looks: the time its
	# line has been broken grows by as much.)
	var step := every * ceilf(float(_seen.size()) / float(n))
	for k in n:
		_turn = (_turn + 1) % _seen.size()
		var light := _seen[_turn]
		if not _state.has(light):
			continue
		# (To the light and to three points round it, across the view: a trunk
		# or a beast in the way of one leaves the others clear. It is behind
		# something only where all four are broken.)
		var at := light.global_position
		var r := minf(_reach(light) * 0.5, 4.0)
		var side := (at - eye).cross(Vector3.UP).normalized() * r
		var st: Dictionary = _state[light]
		var broken := true
		for to: Vector3 in [at, at + side, at - side, at + Vector3.UP * r * 0.5]:
			var q := PhysicsRayQueryParameters3D.create(eye, to)
			q.exclude = skip
			q.collide_with_areas = false
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				broken = false
				break
			var p := hit["position"] as Vector3
			if p.distance_to(eye) <= 1.5 or p.distance_to(to) <= 0.75:
				broken = false
				break
		if broken:
			st["hid"] = float(st["hid"]) + step
			if float(st["hid"]) >= hold:
				_switch(light, false)
		else:
			st["hid"] = 0.0
			_switch(light, true)
