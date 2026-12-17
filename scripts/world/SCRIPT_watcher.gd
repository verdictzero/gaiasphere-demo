class_name Watcher
extends Node3D

# THE WATCHER. Something that stands on the island at night and looks for you.
# The first of the island's enemies.
#
# WHAT IT IS cannot be made out, and that is the point of it: a MONOLITH (the
# user: "obelisk = 2001 obelisk, not washington monument"), an upright slab one
# deep to four wide and some fourteen tall (17 m: the user, "2x bigger"), BUILT OF
# CUBES THAT BEND THE LIGHT: each a block of something clear, the world seen
# through it coarse and thrown a long way off true and swimming
# (SHADER_watcher_mass). Its shape is STILL (the user: "stabilize obelisk
# outline"): the slab, with cubes standing a little out of its faces, and ONE
# GLOWING LINE ROUND THE WHOLE OF IT ("use combined outline shader on all
# shapes": SHADER_watcher_outline), not one round each cube. In it, flat, AN
# EYE: drawn, black, in a pale line: an almond with a ring and a dot
# (SHADER_watcher_eye), on a plane on the front of it; the slab turns to look.
#
# AT NIGHT IT IS THERE, all at once out of the noise of its own cubes (it does
# not rise out of the ground: the user, "don't make them sink into the
# ground"), somewhere `stands_off` metres from the
# player, and from its eye it throws A SEARCHLIGHT, a hard narrow beam, which it
# sweeps over the ground round where it thinks you are. It does not know where
# you are: the beam wanders, and comes nearer the longer it has looked. If the
# beam falls on you and nothing stands between you and the eye (a trunk, a
# rock, a wall: it can be hidden from), IT HAS SEEN YOU: the beam turns red and
# stays on you, the eye opens on you, the body comes apart faster. Get out of
# the light, or behind something, for `forgets` seconds and it goes back to
# looking. IT IS AN ENEMY (the island's first): held in its light, it gathers
# and FIRES A BEAM OF DEATH from its eye at you (`_death_ray`), again and again
# for as long as it holds you; break its sight, or be elsewhere when it fires.
#
# IT IS NOT TO BE WALKED UP TO: come within `shy` metres and it is not there,
# and is somewhere else. Now and then it moves of itself. With the first light
# it is gone, as it came.

## How far up it the eye is: a little under the middle of its upper third.
const EYE_UP := 0.79
## How far its foot is set into the ground, metres: enough that no gap shows
## under it on a slope, and no more.
const IN_GROUND := 0.25

## Every one of them there is (the turrets ask: SCRIPT_power.gd).
const GROUP := &"watchers"

signal scared
signal fired
signal saw_player
signal lost_player

@export var explorer_path: NodePath = ^"../Explorer"
@export var enviro_path: NodePath = ^"../Enviro"
@export var world_path: NodePath = ^"../GaiaSphere"
@export var water_path: NodePath = ^"../RiverWater"
## ON ITS ROUND (SCRIPT_watchers.gd): it does not come up by the player and
## jump about, it goes over the whole island lane by lane in a night: `post` is that place (set every frame by the line), `post_dry`
## whether it is ground it can stand on (not water, not off the island). Its
## light then searches the ground round ITSELF, `scan_reach` metres out (least,
## most): it does not know where you are.
@export var patrol := false
## A THING SEEN THAT IS NOT THERE (SCRIPT_delusions.gd): it looks as the
## Watcher does and stands where it is put, and sees nothing, harms nothing,
## and is not one of the Watchers to anything that counts them.
var phantom := false
@export var shadows_within := 170.0
@export var scan_reach := Vector2(12.0, 62.0)
## From how far off its light is drawn to a player at the worst of their
## psychosis, metres (`scrutiny`).
@export var drawn_from := 260.0
var post := Vector3.ZERO
## Asked, with where it stands, for a place its light is drawn to (a Vector3)
## or nothing: its round's `hot_spot` (SCRIPT_watchers.gd).
var draws := Callable()
var post_dry := false
## How tall it stands, how wide and how deep, metres. (Taller than the nine to
## four to one it began as: the user, "taller". And then three times that every
## way, 51 m: the user, "the watcher needs to 3x as big". Its cubes with it.)
@export var tall := 51.0
@export var wide := 14.4
@export var deep := 3.6
## How many cubes its body is made of (a little over half as many on a phone).
@export var cubes := 3200
## ITS SHAPE IS NEVER STILL (the user: "i need the watcher's geometry to be
## violently animated, random cubes spawning in and out of existence making up
## the outline of the obelisk"; and then "smaller blocks ... block change
## frequency increased like 7x, a wall of noise"). Every cube is somewhere
## else, another size (`block` metres: least, most), `changes` times a second,
## and `gone` of the time is not there at all. Twice as fast while it has seen
## you. All of it is done on the card (SHADER_watcher_cubes.gdshaderinc): the
## script only says how many cubes there are.
@export var changes := 28.0
@export var block := Vector2(0.15, 0.9)
@export_range(0.0, 0.9) var gone := 0.3
## How far from the player it comes up (least, most), and how near it lets them.
@export var stands_off := Vector2(45.0, 85.0)
@export var shy := 14.0
## IT IS ABOUT ONLY AT NIGHT: while the sun stands lower than this (the height
## of its direction, -1 straight down to 1 overhead; -0.12 is some seven degrees
## under the horizon, past dusk). `always` is for a test with no sky.
@export var night_sun := -0.12
@export var always := false
## The beam: half its angle in degrees, how fast its spot crosses the ground
## (metres a second), and how far from the player the spot may wander to begin
## with (it closes in to a quarter of that over `closes_in` seconds).
@export var beam_angle := 7.0
@export var sweep_speed := 9.0
@export var sweep_reach := 55.0
@export var closes_in := 150.0
## Seconds out of the light before it loses you, and harm a second while held in it.
@export var forgets := 3.5
@export var gaze_harm := 0.0
## THE BEAM OF DEATH (`_death_ray`): seconds it gathers before it fires, how
## long before firing it fixes its aim, the harm of being in it, how near its
## line that is (metres), seconds before it can gather again, and how long the
## bar of it hangs in the air.
@export var ray_charge := 2.6
@export var ray_lead := 0.45
@export var ray_harm := 75.0
@export var ray_width := 1.1
@export var ray_rest := 2.4
@export var ray_shows := 0.38
## The slab turns its face (the eye's side) toward where its beam falls, this
## fast, radians a second. (Off, it stands as it was set.)
@export var faces_spot := true
@export var turn_speed := 0.7
## Seconds of laser fire (all the turrets' together) that drive it off, and how
## long it then stays away, seconds.
@export var scared_after := 3.0
@export var stays_away := 150.0
## Seconds between its moving of itself (least, most).
@export var moves_every := Vector2(40.0, 95.0)

var presence := 0.0              # 0 not there, 1 all there
var seeing := false
var _explorer: Node3D
var _enviro: Node
var _world: Node
var _water: Node
var _body: MultiMeshInstance3D
var _cubes: MultiMesh
var _mass: ShaderMaterial
var _line: ShaderMaterial
var _eye: MeshInstance3D
var _eye_mat: ShaderMaterial
var _lamp: SpotLight3D
var _beam: Node3D
var _beam_mat: ShaderMaterial
var _spot := Vector3.ZERO        # where the beam falls
var _goal := Vector3.ZERO        # where it is being swept to
var _looked := 0.0               # seconds it has been looking this time
var _unseen := 0.0
var _move_in := 60.0
var _blink := 0.0
var _placed := false
var _yaw := 0.0
var _shot := 0.0                 # seconds of laser fire it has taken
var _shot_lately := 0.0
var _away := 0.0                 # seconds more it stays away, driven off
var _ray_charge := 0.0           # seconds it has been gathering
var _ray_fixed := false          # its aim is set: it will fire at `_ray_at`
var _ray_at := Vector3.ZERO
var _ray_cool := 0.0
var _ray_shown := 0.0            # seconds the fired bar still hangs there
var _ray_from := Vector3.ZERO
var _ray_to := Vector3.ZERO
var _ray_core: MeshInstance3D
var _ray_glow: MeshInstance3D
var _ray_thread: MeshInstance3D
var _ray_flash: OmniLight3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_explorer = get_node_or_null(explorer_path)
	_enviro = get_node_or_null(enviro_path)
	_world = get_node_or_null(world_path)
	_water = get_node_or_null(water_path)
	_rng.randomize()
	add_to_group(Prewarm.GROUP)
	if not phantom:
		add_to_group(GROUP)
	_mass = ShaderMaterial.new()
	_mass.shader = load("res://shaders/SHADER_watcher_mass.gdshader")
	# THE BODY: a cloud of cubes on a grid, thrown about (`_throw`).
	_cubes = MultiMesh.new()
	_cubes.transform_format = MultiMesh.TRANSFORM_3D
	_cubes.use_custom_data = true
	_cubes.mesh = BoxMesh.new()
	if OS.has_feature("mobile"):
		cubes = int(float(cubes) * 0.55)
	_cubes.instance_count = cubes
	_cubes.custom_aabb = AABB(Vector3(-wide * 3.0, -1.0, -wide * 3.0), Vector3(wide * 6.0, tall + 2.0, wide * 6.0))
	_body = MultiMeshInstance3D.new()
	_body.multimesh = _cubes
	_body.material_override = _mass
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	# ONE OUTLINE ROUND ALL OF IT: the same cubes again, a little bigger, inside
	# out and bright, drawn after the cubes proper (SHADER_watcher_outline).
	_line = ShaderMaterial.new()
	_line.shader = load("res://shaders/SHADER_watcher_outline.gdshader")
	_line.render_priority = 4
	var around := MultiMeshInstance3D.new()
	around.multimesh = _cubes
	around.material_override = _line
	around.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(around)
	# (Each cube's four numbers, its own for good: the card does the rest. The
	# first is the slab inside, marked by a number over 1.)
	for i in cubes:
		_cubes.set_instance_transform(i, Transform3D.IDENTITY)
		_cubes.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()) if i > 0 else Color(2.0, 0.5, _rng.randf(), 1.0))
	for mat: ShaderMaterial in [_mass, _line]:
		mat.set_shader_parameter(&"slab", Vector3(wide, tall, deep))
		mat.set_shader_parameter(&"rate", changes)
		mat.set_shader_parameter(&"gone", gone)
		mat.set_shader_parameter(&"block", block)
	_eye_mat = ShaderMaterial.new()
	_eye_mat.shader = load("res://shaders/SHADER_watcher_eye.gdshader")
	_eye_mat.render_priority = 8
	var quad := QuadMesh.new()
	quad.size = Vector2(wide * 1.0, wide * 0.5)
	_eye = MeshInstance3D.new()
	_eye.mesh = quad
	_eye.material_override = _eye_mat
	_eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_eye)
	_lamp = SpotLight3D.new()
	_lamp.spot_angle = beam_angle
	_lamp.spot_angle_attenuation = 0.35
	_lamp.spot_attenuation = 0.25
	_lamp.shadow_enabled = true
	_lamp.light_projector = _cookie()
	add_child(_lamp)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	# (Smoke for the beam to show in: SHADER_watcher_beam. Three cones, one
	# inside another, so that its middle is brighter than its edge.)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var smoke := NoiseTexture2D.new()
	smoke.noise = noise
	smoke.width = 256
	smoke.height = 256
	smoke.seamless = true
	smoke.generate_mipmaps = true
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = load("res://shaders/SHADER_watcher_beam.gdshader")
	_beam_mat.set_shader_parameter(&"smoke", smoke)
	_beam_mat.render_priority = 2
	_beam = Node3D.new()
	add_child(_beam)
	for shell: float in [1.0, 0.62, 0.3]:
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = _beam_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(shell, 1.0, shell)
		_beam.add_child(mi)
	# The beam of death: a thread while it gathers, a bar (a white core in a red
	# glow) when it fires, and the flash where it lands.
	var rod := CylinderMesh.new()
	rod.top_radius = 1.0
	rod.bottom_radius = 1.0
	rod.height = 1.0
	rod.radial_segments = 10
	rod.rings = 1
	for part in 3:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.render_priority = 6
		mat.albedo_color = [Color(1.0, 0.96, 0.9, 1.0), Color(1.0, 0.08, 0.04, 0.5), Color(1.0, 0.1, 0.06, 0.8)][part]
		var mi := MeshInstance3D.new()
		mi.mesh = rod
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		if part == 0:
			_ray_core = mi
		elif part == 1:
			_ray_glow = mi
		else:
			_ray_thread = mi
	_ray_flash = OmniLight3D.new()
	_ray_flash.light_color = Color(1.0, 0.3, 0.2)
	_ray_flash.omni_range = 30.0
	_ray_flash.visible = false
	add_child(_ray_flash)
	_show()


## THE COOKIE: what the searchlight throws is not a plain disc but ITS EYE. A
## pool of light, soft at its edge, with the almond of the eye bright in it and
## the rest dimmer; the ring and the dot of the eye dark in the middle of that;
## and faint lines across it all, as across a screen. Where the beam falls, the
## eye lies on the ground looking up. (Drawn here once, 256 square.)
func _cookie() -> ImageTexture:
	const N := 256
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	const K := 0.62
	var big := sqrt(K * K + 0.85 * 0.85)
	for y in N:
		for x in N:
			var p := Vector2((float(x) + 0.5) / float(N) * 2.0 - 1.0, (float(y) + 0.5) / float(N) * 2.0 - 1.0)
			var r := p.length()
			var pool := 1.0 - smoothstep(0.7, 0.94, r)
			# The eye, as SHADER_watcher_eye draws it, filling most of the pool.
			var q := p / 0.9
			var lens := maxf((q - Vector2(0, -K)).length() - big, (q - Vector2(0, K)).length() - big)
			var inside := 1.0 - smoothstep(-0.02, 0.02, lens)
			var rim := 1.0 - smoothstep(0.02, 0.05, absf(lens))
			var d := q.length()
			var ring := 1.0 - smoothstep(0.02, 0.045, absf(d - 0.17))
			var dot := 1.0 - smoothstep(0.05, 0.075, d)
			var v := lerpf(0.1, 1.0, inside)
			v = lerpf(v, 0.04, maxf(ring, dot) * inside)
			v = lerpf(v, 0.02, rim * (1.0 - inside) * 0.9)
			v *= 0.86 + 0.14 * (1.0 if (y / 3) % 2 == 0 else 0.0)
			v *= pool
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _ground(at: Vector3) -> float:
	if _world != null and _world.has_method(&"height_at"):
		return float(_world.call(&"height_at", at, at.y))
	return 0.0


## Where its eye is, in the world.
func eye_at() -> Vector3:
	return _eye.global_position


## It is somewhere else: a place `stands_off` from the player, on the ground.
func _move() -> void:
	if _explorer == null:
		return
	var here := _explorer.global_position
	for attempt in 12:
		var a := _rng.randf() * TAU
		var at := here + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(stands_off.x, stands_off.y)
		var y := -1e9
		if _world != null and _world.has_method(&"height_at"):
			y = float(_world.call(&"height_at", at, -1e9))
		else:
			y = 0.0
		if y < -1e8:
			continue                  # (off the island)
		if under_water(_water, Vector3(at.x, y, at.z)):
			continue                  # (NOT IN THE WATER: the mere, a river)
		global_position = Vector3(at.x, y - IN_GROUND, at.z)
		_placed = true
		break
	_move_in = _rng.randf_range(moves_every.x, moves_every.y)
	_spot = global_position + (here - global_position) * 0.5
	_goal = _spot
	_yaw = atan2(here.x - global_position.x, here.z - global_position.z)


## How hidden the player is, 0 to 1 (their Vitals' `hidden`: lying down in a building).
func hidden() -> float:
	var vitals := get_node_or_null(^"../Vitals") if is_inside_tree() else null
	var much := clampf(float(vitals.get("hidden")), 0.0, 1.0) if vitals != null and vitals.get("hidden") != null else 0.0
	# (POKING AT WHERE THEY LIE, it pries: the more concerned it is about the
	# place, the less hidden they are: SCRIPT_watchers.gd's `prying`.)
	var line := Watchers.the()
	return much * (1.0 - line.pries_open * line.prying()) if line != null and not phantom else much


## Is the player asleep (SCRIPT_sleep.gd, by way of their Vitals)?
func sleeper() -> bool:
	var vitals := get_node_or_null(^"../Vitals") if is_inside_tree() else null
	return vitals != null and vitals.get("asleep") == true


## HOW HARD IT LOOKS AT THE PLAYER, 0 to 1 (the user: "the more disturbed the
## player is, the more the obelisk scrutinizes them"): the player's psychosis,
## asked of their Vitals (SCRIPT_vitals.gd's `scrutiny`). Nought with none.
func scrutiny() -> float:
	var vitals := get_node_or_null(^"../Vitals") if is_inside_tree() else null
	return float(vitals.call(&"scrutiny")) if vitals != null and vitals.has_method(&"scrutiny") else 0.0


## Is the ground at `at` (a place ON the ground, in the world) under water: the
## mere's or a river's? (`water` is the RiverWater, or nothing: then never.)
static func under_water(water: Node, at: Vector3) -> bool:
	if water == null or not water.has_method(&"world_level_at"):
		return false
	var level := float(water.call(&"world_level_at", at + Vector3(0, 0.5, 0)))
	return not is_nan(level) and level > at.y - 0.05


func _night() -> bool:
	if always:
		return true
	# ONLY AT NIGHT: the sun well under the horizon (not dusk, not dawn, and
	# never by day). With no sky to ask, it is not about at all.
	if _enviro == null:
		return false
	var sun: Variant = _enviro.get("sun_dir")
	if sun is Vector3:
		return (sun as Vector3).y < night_sun
	return _enviro.has_method(&"daylight") and float(_enviro.call(&"daylight")) <= 0.0


## Is the player in the beam, with nothing between them and the eye?
func _sees() -> bool:
	if _explorer == null or presence < 0.9:
		return false
	# IT DOES NOT SEE A SLEEPER (the user: "the watcher can only detect you
	# when you're awake"): its light goes over them and on.
	if sleeper() or phantom:
		return false
	# NOR ANYONE IN THE RING (SCRIPT_afterlife.gd): where they come back is safe.
	if Afterlife.sanctuary(_explorer.global_position):
		return false
	var eye := eye_at()
	var chest := _explorer.global_position + Vector3(0, 1.0, 0)
	var to := chest - eye
	var along := (_spot - eye).normalized()
	# (LYING LOW INDOORS, they are harder to pick out: its light must fall the
	# more squarely on them. Walls stop it altogether, as they stop any sight.)
	if to.normalized().dot(along) < cos(deg_to_rad(beam_angle * 1.15 * (1.0 - 0.7 * hidden()))):
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, chest)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _process(delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(delta)
	Hitch.add(&"Watcher", hitch_from)


func _frame_job(delta: float) -> void:
	_away = maxf(_away - delta, 0.0)
	_shot_lately -= delta
	if _shot_lately <= 0.0:
		_shot = maxf(_shot - delta * 0.5, 0.0)
	var wanted := 1.0 if _night() and _explorer != null and _away <= 0.0 else 0.0
	var here := _explorer.global_position if _explorer != null else Vector3.ZERO
	if patrol:
		# IN THE LINE: there while its place is dry ground and the player is not
		# on top of it (it is still not to be walked up to: it is gone, and is
		# there again when they have gone, or further on). It goes with its
		# place; going, it goes where it stood.
		if not post_dry or Vector2(here.x - post.x, here.z - post.z).length() < shy:
			wanted = 0.0
		# (Its place has gone somewhere else, the line having taken its next
		# lanes: it does not fly there. It goes, and is there.)
		if presence > 0.0 and Vector2(global_position.x - post.x, global_position.z - post.z).length() > 40.0:
			wanted = 0.0
		if wanted > 0.0:
			var fresh := presence <= 0.0
			# (ITS LIGHT GOES WITH IT: it crosses the island faster than its spot
			# is swept, so what it was looking at is carried along.)
			var was := global_position
			global_position = post - Vector3(0, IN_GROUND, 0)
			if not fresh:
				_spot += Vector3(global_position.x - was.x, 0.0, global_position.z - was.z)
				_goal += Vector3(global_position.x - was.x, 0.0, global_position.z - was.z)
			_placed = true
			if fresh:
				_spot = global_position + Basis(Vector3.UP, _yaw) * Vector3(0, 0, scan_reach.x + 6.0)
				_spot.y = _ground(_spot)
				_goal = _spot
				_looked = 0.0
	elif wanted > 0.0 and presence <= 0.0:
		_move()
		_looked = 0.0
	# (Driven off, it goes four times as fast as it came.)
	presence = move_toward(presence, wanted if _placed else 0.0, delta / (1.0 if _away > 0.0 or phantom else 4.0))
	if presence <= 0.0:
		if seeing:
			seeing = false
			lost_player.emit()
		_show()
		return
	if not patrol:
		# Not to be walked up to; and it moves of itself.
		_move_in -= delta
		var away := Vector2(here.x - global_position.x, here.z - global_position.z).length()
		if away < shy or away > stands_off.y * 2.2 or (_move_in <= 0.0 and not seeing):
			_move()
			presence = minf(presence, 0.15)           # (and gathers again where it now is)
	# THE SEARCH: the spot is swept toward a place near the player (in the line:
	# a place round ITSELF, anywhere), and when it gets there another is chosen;
	# nearer, the longer it has looked.
	_looked += delta
	if seeing:
		_goal = here
	elif Vector2(_spot.x - _goal.x, _spot.z - _goal.z).length() < 3.0:
		var a := _rng.randf() * TAU
		if patrol:
			_goal = global_position + Vector3(cos(a), 0.0, sin(a)) * lerpf(scan_reach.x, scan_reach.y, sqrt(_rng.randf()))
			# WHAT HAS BEEN CHANGED DRAWS ITS LIGHT (SCRIPT_watchers.gd's
			# `hot_spot`: building, felling, quarrying near where it passes).
			if draws.is_valid():
				var hot: Variant = draws.call(global_position)
				if hot is Vector3:
					_goal = (hot as Vector3) + Vector3(cos(a), 0.0, sin(a)) * 14.0 * sqrt(_rng.randf())
			# SCRUTINY: a disturbed mind draws its light. The more so, the
			# further off it is drawn from (`drawn_from` metres at the worst),
			# the oftener, and the nearer the player it looks.
			var hard := scrutiny()
			if hard > 0.0 and not sleeper() and _rng.randf() < hard * (1.0 - hidden()) and Vector2(here.x - global_position.x, here.z - global_position.z).length() < drawn_from * hard:
				_goal = here + Vector3(cos(a), 0.0, sin(a)) * lerpf(45.0, 5.0, hard) * sqrt(_rng.randf())
		else:
			var reach := sweep_reach * lerpf(1.0, 0.25, clampf(_looked / closes_in, 0.0, 1.0))
			_goal = here + Vector3(cos(a), 0.0, sin(a)) * reach * sqrt(_rng.randf())
	var step := _goal - _spot
	step.y = 0.0
	var pace := sweep_speed * (2.2 if seeing else (2.5 if patrol else 1.0)) * delta
	_spot += step.limit_length(pace)
	_spot.y = _ground(_spot)
	# Seen, or not.
	if _sees():
		_unseen = 0.0
		if not seeing:
			seeing = true
			saw_player.emit()
		if gaze_harm > 0.0 and not Vitals.debug:
			var vitals := get_node_or_null(^"../Vitals")
			if vitals != null:
				vitals.call(&"hurt", gaze_harm * delta, "IT SAW YOU")
	elif seeing:
		_unseen += delta
		if _unseen > forgets * (1.0 + scrutiny() * 2.0):
			seeing = false
			_looked *= 0.5
			lost_player.emit()
	_death_ray(delta)
	_show()


## SHOT AT (a laser CIWS's beam on it, SCRIPT_power.gd's `_defend`), for `by`
## seconds more: all the turrets' seconds count together, and when it has had
## `scared_after` of them IT GOES: back into the ground on the spot, whatever it
## was doing, and it does not come up again for `stays_away` seconds. What it
## has had drains away when nothing is shooting at it.
func shot(by: float) -> void:
	_shot = _shot + by
	_shot_lately = 0.4
	if _shot >= scared_after and _away <= 0.0:
		scare()


## Driven off: gone at once, and for a while.
func scare() -> void:
	_away = stays_away
	_shot = 0.0
	_ray_charge = 0.0
	_ray_fixed = false
	if seeing:
		seeing = false
		lost_player.emit()
	scared.emit()
	if presence > 0.2:
		Fx.spawn(get_parent(), "explosion_sparks", eye_at(), 3.0)
		Fx.spawn(get_parent(), "smoke_puff", global_position + Vector3(0, tall * 0.5, 0), 3.0)
		_leave_behind()


## WHAT IT LEAVES WHERE IT STOOD (the user: "when obelisks disappear i want a
## flash and a lingering floating particle field that remains behind and
## dissipates"): A FLASH, a light that is gone in half a second, and A FIELD OF
## MOTES the shape of it, pale and violet, hanging in the air, drifting up and
## apart, the last of them gone in `lingers` seconds.
@export var lingers := 9.0
static var _mote_dot: Texture2D


func _leave_behind() -> void:
	var stage := get_parent()
	if stage == null:
		return
	var mid := global_position + Vector3(0, tall * 0.5, 0)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.86, 0.72, 1.0)
	flash.light_energy = 90.0
	flash.omni_range = 80.0
	flash.omni_attenuation = 1.2
	stage.add_child(flash)
	flash.global_position = mid
	var out := flash.create_tween()
	out.tween_property(flash, "light_energy", 0.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	out.tween_callback(flash.queue_free)
	# (And the flash itself, seen: a ball of light that swells and is gone.)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(4.0, 3.4, 5.0, 1.0)
	glow.disable_fog = true
	sphere.material = glow
	ball.mesh = sphere
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(ball)
	ball.global_position = mid
	ball.scale = Vector3(wide * 0.6, tall * 0.55, wide * 0.6)
	var swell := ball.create_tween()
	swell.tween_property(ball, "scale", Vector3(wide * 2.6, tall * 0.9, wide * 2.6), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	swell.parallel().tween_property(glow, "albedo_color", Color(4.0, 3.4, 5.0, 0.0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	swell.tween_callback(ball.queue_free)
	if _mote_dot == null:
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
		_mote_dot = t
	var field := GPUParticles3D.new()
	field.name = "WatcherMotes"
	field.amount = 420
	field.lifetime = lingers
	field.one_shot = true
	field.explosiveness = 1.0
	field.randomness = 0.6
	field.visibility_aabb = AABB(Vector3(-20, -6, -20), Vector3(40, tall + 30.0, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(wide * 0.5, tall * 0.5, deep * 0.5 + 0.3)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, 0.08, 0)
	pm.damping_min = 0.25
	pm.damping_max = 0.6
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.2
	pm.lifetime_randomness = 0.55
	pm.scale_min = 0.5
	pm.scale_max = 1.6
	var tint := Gradient.new()
	tint.set_color(0, Color(0.5, 0.15, 1.0))
	tint.add_point(0.7, Color(0.72, 0.4, 1.0))
	tint.set_color(2, Color(1.0, 0.97, 1.0))
	var tint_tex := GradientTexture1D.new()
	tint_tex.gradient = tint
	pm.color_initial_ramp = tint_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.add_point(0.5, Color(1, 1, 1, 0.7))
	fade.set_color(2, Color(1, 1, 1, 0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	field.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.24)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = _mote_dot
	qm.albedo_color = Color(1.25, 1.25, 1.25, 1.0)
	qm.disable_fog = true
	qm.render_priority = Fx.OVER_WATER
	quad.material = qm
	field.draw_pass_1 = quad
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(field)
	field.global_transform = Transform3D(Basis(Vector3.UP, _yaw), mid)
	field.emitting = true
	get_tree().create_timer(lingers + 1.0).timeout.connect(field.queue_free)


## THE BEAM OF DEATH. Having seen you, it does not only watch: it GATHERS (for
## `ray_charge` seconds a thin red thread runs from its eye to you, brightening,
## and the eye burns), FIXES on where you are standing `ray_lead` seconds before
## the end of that, and FIRES there: a hard white-red bar from the eye, for a
## blink, that goes on through where you were to whatever is behind. If you are
## still in it, it is `ray_harm` of harm (most of a life). Then it must gather
## again, `ray_rest` seconds. To live: be somewhere else when it fires (it fires
## at where you WERE), or put something solid between you and its eye, which
## stops the gathering and the ray both.
func _death_ray(delta: float) -> void:
	_ray_shown = maxf(_ray_shown - delta, 0.0)
	_ray_cool = maxf(_ray_cool - delta, 0.0)
	if not seeing or _unseen > 0.0 or presence < 1.0 or _explorer == null:
		_ray_charge = maxf(_ray_charge - delta * 2.0, 0.0)          # (lost sight of: it lets go)
		_ray_fixed = false
		return
	if _ray_cool > 0.0:
		return
	var chest := _explorer.global_position + Vector3(0, 1.0, 0)
	_ray_charge += delta
	if not _ray_fixed and _ray_charge >= ray_charge - ray_lead:
		_ray_fixed = true
		_ray_at = chest
	if _ray_charge < ray_charge:
		return
	# FIRED: from the eye through where you were, on to whatever stops it.
	var eye := eye_at()
	var way := (_ray_at - eye).normalized()
	var end := eye + way * 260.0
	var q := PhysicsRayQueryParameters3D.create(eye, end)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		end = hit["position"]
	_ray_from = eye
	_ray_to = end
	_ray_shown = ray_shows
	_ray_charge = 0.0
	_ray_fixed = false
	_ray_cool = ray_rest
	fired.emit()
	Fx.spawn(get_parent(), "impact_fire", end, 2.2)
	Fx.spawn(get_parent(), "explosion_sparks", end, 2.0)
	# Are you still in it?
	var along := clampf((chest - eye).dot(way), 0.0, eye.distance_to(end))
	if chest.distance_to(eye + way * along) < ray_width and not Vitals.debug:
		var vitals := get_node_or_null(^"../Vitals")
		if vitals != null:
			vitals.call(&"hurt", ray_harm, "YOU WERE ERASED")


## Everything drawn, as it stands.
func _show() -> void:
	var there := presence > 0.0
	_body.visible = there
	_eye.visible = there
	_lamp.visible = presence > 0.6
	_beam.visible = presence > 0.6
	if not there:
		return
	var fury := 1.0 if seeing else 0.0
	_show_ray()
	for mat: ShaderMaterial in [_mass, _line]:
		mat.set_shader_parameter(&"fury", fury)
		mat.set_shader_parameter(&"presence", presence)
	var dt := get_process_delta_time()
	# THE SLAB TURNS TO LOOK: its broad face, the one the eye is on, is brought
	# round toward where its beam falls, at a turning thing's pace and no faster.
	# It does not turn to face whoever looks at it: walk round it and its edge
	# and its back are there to be seen.
	var to_spot := _spot - global_position
	if faces_spot and Vector2(to_spot.x, to_spot.z).length() > 0.5:
		_yaw = rotate_toward(_yaw, atan2(to_spot.x, to_spot.z), turn_speed * dt)
	_body.global_basis = Basis(Vector3.UP, _yaw)
	# THE EYE IS ON THE FRONT OF IT, on a plane of its own just clear of the
	# cubes: fixed there, not turned to the viewer; from behind it is not seen.
	_eye.position = Vector3(0, tall * EYE_UP, deep * 0.5 + 0.36)
	var eye := _eye.global_position
	var aim := (_spot - eye).normalized()
	var flat := _eye.global_basis.inverse() * aim
	_eye_mat.set_shader_parameter(&"look", Vector2(clampf(flat.x, -1.0, 1.0) * 0.4, clampf(flat.y, -1.0, 1.0) * 0.2))
	_blink -= get_process_delta_time()
	if _blink < -0.16:
		_blink = _rng.randf_range(1.5, 7.0)
	_eye_mat.set_shader_parameter(&"open", 0.0 if _blink < 0.0 and not seeing else 1.0)
	_eye_mat.set_shader_parameter(&"seen", fury)
	_eye_mat.set_shader_parameter(&"presence", smoothstep(0.5, 1.0, presence))
	# The light, and the beam that shows where it goes.
	var run := _spot - eye
	var far := run.length()
	if far < 1.0:
		return
	var color := Color(1.0, 0.1, 0.08) if seeing else Color(0.86, 0.93, 1.0)
	_lamp.global_position = eye
	_lamp.global_basis = Basis.looking_at(run.normalized(), Vector3.UP if absf(run.normalized().y) < 0.98 else Vector3.RIGHT)
	_lamp.spot_range = far * 1.25
	_lamp.light_color = color
	_lamp.light_energy = 18.0 * smoothstep(0.6, 1.0, presence)
	# (Seven of them: only the near ones' lights cast shadows.)
	_lamp.shadow_enabled = _explorer == null or _explorer.global_position.distance_to(global_position) < shadows_within
	var up := -run.normalized()                         # the cone's point is at the eye
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var across := far * tan(deg_to_rad(beam_angle))
	_beam.global_transform = Transform3D(Basis(side * across, up * far, side.cross(up).normalized() * across), eye + run * 0.5)
	_beam_mat.set_shader_parameter(&"color", color)
	_beam_mat.set_shader_parameter(&"strength", (0.6 if seeing else 0.42) * smoothstep(0.6, 1.0, presence))


## A rod from `a` to `b`, `thick` across.
func _rod(mi: MeshInstance3D, a: Vector3, b: Vector3, thick: float) -> void:
	var run := b - a
	var far := run.length()
	if far < 0.05:
		mi.visible = false
		return
	var up := run / far
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	mi.global_transform = Transform3D(Basis(side * thick, up * far, side.cross(up).normalized() * thick), a + run * 0.5)
	mi.visible = true


## The beam of death as it stands: the thread while it gathers (thicker and
## steadier as the moment comes, and red on where it will land once its aim is
## fixed), and the bar for the blink after it fires, thinning away.
func _show_ray() -> void:
	var there := presence >= 1.0
	var fired_k := _ray_shown / maxf(ray_shows, 0.01)
	if there and _ray_shown > 0.0:
		_rod(_ray_core, _ray_from, _ray_to, 0.09 * fired_k + 0.02)
		_rod(_ray_glow, _ray_from, _ray_to, 0.34 * fired_k + 0.05)
		_ray_flash.visible = true
		_ray_flash.global_position = _ray_to - (_ray_to - _ray_from).normalized() * 0.6
		_ray_flash.light_energy = 26.0 * fired_k
	else:
		_ray_core.visible = false
		_ray_glow.visible = false
		_ray_flash.visible = false
	if there and _ray_charge > 0.0 and _explorer != null:
		var k := clampf(_ray_charge / ray_charge, 0.0, 1.0)
		var to: Vector3 = _ray_at if _ray_fixed else _explorer.global_position + Vector3(0, 1.0, 0)
		# (It flickers while it gathers, and holds once its aim is fixed.)
		var steady := 1.0 if _ray_fixed else (0.4 + 0.6 * float(int(Time.get_ticks_msec() / 45) % 2))
		_rod(_ray_thread, eye_at(), to, (0.012 + 0.03 * k * k) * steady)
	else:
		_ray_thread.visible = false


## FIRST TIMES (SCRIPT_prewarm.gd): its two shaders drawn once behind the loading screen.
func warm(stage: Node3D) -> void:
	for mat: Material in [_mass, _line, _eye_mat, _beam_mat]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.1, 0.1)
		mi.mesh = q
		mi.material_override = mat
		stage.add_child(mi)
