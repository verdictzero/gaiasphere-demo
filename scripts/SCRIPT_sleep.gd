class_name Sleep
extends CanvasLayer

# SLEEP (the user: "more psychosis equals less sleep quality equals you wake up
# more during the night. The watcher can only detect you when you're awake. So
# sleeping through the night is important").
#
# A BEDROLL (crafted: SCRIPT_inventory.gd) in the hand, and the use button
# sets it down in front of you (THE BEDROLL, below: a placeholder for now).
# The use button on a bedroll, and you LIE DOWN. Then:
#
#   LYING     awake, on your back, looking about. You are falling asleep: it
#             takes `nods_off` seconds (least, most: the more psychosis the
#             longer; half as long again in the open). THE WATCHER CAN STILL
#             SEE YOU, and while it has you in its light you do not sleep at
#             all. Move, and you get up.
#   ASLEEP    the night goes by `speed` times as fast, the eyes all but shut.
#             Fatigue goes (all of it in one whole night), and the mind is
#             eased under a roof or troubled in the open (Vitals.sleep). THE
#             WATCHER DOES NOT SEE A SLEEPER (SCRIPT_watcher.gd asks Vitals'
#             `asleep`): its light goes over you and on.
#
# AND YOU WAKE. A sound mind under a roof sleeps through; a disturbed one
# wakes, `wakes_worst` times a night at the worst of it, and the open adds
# `wakes_open` more: by chance, at any moment of the night. Woken, you are
# LYING again, the night at its own pace, the Watcher wherever its round has
# brought it, and must fall asleep again.
#
# It ends at first light. By day there is no sleeping unless you are tired
# (fatigue past Vitals' `tired_at`), and then only until you are rested.
#
# A BED IN A BUILDING IS A BETTER BED (SHELTER, below).
#
# TO BUILD ON THIS: a bed is a thing that calls `lie_down(where)` (and a real
# bedroll is a model in `set_down`); `woke` and
# `slept` are there to hang sounds and sights on; `state` says which it is.

enum { UP, LYING, ASLEEP }

signal lay_down
signal slept            # fell asleep
signal woke(in_the_night: bool)
signal got_up

@export var explorer_path: NodePath = ^"../Explorer"
@export var vitals_path: NodePath = ^"../Vitals"
@export var inventory_path: NodePath = ^"../Inventory"
@export var enviro_path: NodePath = ^"../Enviro"
## The thing in the hand that is lain down on.
@export var bed_item := "bedroll"
## How many times as fast the night goes by asleep.
@export var speed := 10.0
## Seconds lying before sleep comes: with a sound mind, and at the worst.
@export var nods_off := Vector2(6.0, 45.0)
## Wakings in a whole night at the worst of psychosis, and what sleeping in the
## open adds to that.
@export var wakes_worst := 5.0
@export var wakes_open := 0.7
## Wakings to a night's length of the Watcher prying at your walls at its most concerned.
@export var wakes_pried := 9.0
## The least a sleep lasts before a waking, seconds of the night.
@export var least_sleep := 25.0
## How long a whole night is, seconds (asked of the sky at the start, if there is one).
@export var night_length := 975.0
## How high the eyes are lying down, metres.
@export var lying_eyes := 0.35

var state := UP
## For a test with no sky: true or false says whether it is night.
var night_override: Variant = null
var _explorer: Node3D
var _vitals: Vitals
var _bag: Inventory
var _lids: ColorRect
var _words: Label
var _nod := 0.0             # seconds lain toward sleep
var _slept := 0.0           # seconds of this sleep
var _told := 0.0            # seconds the words stay up
var _by_day := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 28
	add_to_group(&"usable")
	_rng.randomize()
	# (A test gives it these itself.)
	if _explorer == null:
		_explorer = get_node_or_null(explorer_path)
	if _vitals == null:
		_vitals = get_node_or_null(vitals_path) as Vitals
	if _bag == null:
		_bag = get_node_or_null(inventory_path) as Inventory
	var enviro := get_node_or_null(enviro_path)
	if enviro != null and enviro.get("day_minutes") != null:
		var tilt := deg_to_rad(float(enviro.get("latitude"))) if enviro.get("latitude") != null else 0.0
		night_length = float(enviro.get("day_minutes")) * 60.0 * (PI - 2.0 * asin(clampf(0.05 / maxf(cos(tilt), 0.01), 0.0, 1.0))) / TAU
	_lids = ColorRect.new()
	_lids.color = Color(0, 0, 0, 0)
	_lids.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lids.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lids)
	_words = Label.new()
	_words.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_words.add_theme_font_size_override(&"font_size", 22)
	_words.add_theme_color_override(&"font_color", Color(0.93, 0.95, 0.97, 0.85))
	_words.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_words.add_theme_constant_override(&"outline_size", 5)
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_words.offset_left = -400.0
	_words.offset_right = 400.0
	_words.offset_top = 90.0
	_words.offset_bottom = 120.0
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_words)


# ------------------------------------------------------------ THE BEDROLL
#
# SET DOWN IN THE WORLD, and for now A PLACEHOLDER (the user: "have bedroll be
# a placeholder octahedron with a tooltip"): an eight-sided stone of a thing,
# half a metre through, pale green, standing on the ground. Looked at from
# within `bed_reach` metres it says what it is; the use button on it lies you
# down by it; the other button rolls it up into the bag again.

@export var bed_reach := 4.0
## Every bedroll that is set down.
var beds: Array[Node3D] = []
var _used_at := -1
var _bed_mesh: Mesh


## A bedroll, set down at `at` (a place on the ground).
func set_down(at: Vector3) -> Node3D:
	if _bed_mesh == null:
		# (Six corners, eight faces.)
		var tips := [Vector3(0, 0.36, 0), Vector3(0, -0.36, 0)]
		var belt := [Vector3(0.32, 0, 0), Vector3(0, 0, 0.32), Vector3(-0.32, 0, 0), Vector3(0, 0, -0.32)]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 4:
			var a: Vector3 = belt[k]
			var b: Vector3 = belt[(k + 1) % 4]
			for face: Array in [[tips[0], a, b], [tips[1], b, a]]:
				st.set_normal(-(face[1] - face[0]).cross(face[2] - face[0]).normalized())
				for corner: Vector3 in face:
					st.add_vertex(corner)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.5, 0.72, 0.5)
		mat.emission_enabled = true
		mat.emission = Color(0.5, 0.72, 0.5)
		mat.emission_energy_multiplier = 0.25
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(mat)
		_bed_mesh = st.commit()
	var bed := MeshInstance3D.new()
	bed.name = "Bedroll"
	bed.mesh = _bed_mesh
	var stage := get_parent() if get_parent() != null else self
	stage.add_child(bed)
	bed.global_position = at + Vector3(0, 0.36, 0)
	beds.append(bed)
	return bed


## The ground a stride in front of the player, or nothing if there is none.
func _spot_ahead() -> Variant:
	var cam := _explorer.get("_cam") as Camera3D
	if cam == null:
		return null
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	var from := _explorer.global_position + ahead.normalized() * 1.6 + Vector3(0, 1.5, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -5.0, 0))
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := _explorer.get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else null


## The bedroll looked at along `dir` from `from`, within reach; or nothing.
func bed_on(from: Vector3, dir: Vector3) -> Node3D:
	var best: Node3D = null
	var nearest := bed_reach
	for bed in beds:
		if not is_instance_valid(bed):
			continue
		var to := bed.global_position - from
		var along := to.dot(dir)
		if along > 0.0 and along < nearest and (to - dir * along).length() < 0.5:
			nearest = along
			best = bed
	return best


func _aimed() -> Node3D:
	if beds.is_empty():
		return null
	var cam := _explorer.get("_cam") as Camera3D
	return bed_on(cam.global_position, -cam.global_basis.z) if cam != null else null


## Would the use button do something here? (SCRIPT_building.gd asks, so as not
## to build over what is being used.)
func can_use(from: Vector3, dir: Vector3) -> bool:
	return state == UP and bed_on(from, dir) != null


## THE USE BUTTON (SCRIPT_sword_play.gd asks everything in "usable"): on a
## bedroll, lie down by it.
func try_use(from: Vector3, dir: Vector3) -> bool:
	if state != UP or bed_on(from, dir) == null:
		return false
	_used_at = Engine.get_process_frames()
	lie_down(bed_on(from, dir).global_position - Vector3(0, 0.36, 0))
	return true


func _exit_tree() -> void:
	if state == ASLEEP:
		Engine.time_scale = 1.0


func is_night() -> bool:
	if night_override != null:
		return bool(night_override)
	return _vitals != null and _vitals.is_night()


# ------------------------------------------------------------ SHELTER
#
# IS THE BED IN A BUILDING? (The user: "identify if bedroll is inside a
# structure or not, affecting sleep quality positively, lessening detection
# chance".) `shelter_at` looks up from the bed and eight ways round it for
# WHAT HAS BEEN BUILT (SCRIPT_building.gd's pieces: walls, roofs, floors):
#
#   a roof overhead           half of it
#   walls round (of eight)    the other half, by how many ways are shut
#
# so 0 is the open, 0.5 a roof on posts or four walls and sky, 1 a shut room.
# Rock overhead with no building (a cave, an overhang) is worth `cave_shelter`.
#
# WHAT IT DOES: sleep comes sooner (`nod_time`), is broken less (`wakes_a_night`:
# the open's own wakings go, and the mind's are up to halved), eases the mind
# instead of troubling it (Vitals.sleep); and LYING in it you are HIDDEN from
# the Watcher by so much (Vitals' `hidden`, which SCRIPT_watcher.gd asks).

@export var cave_shelter := 0.4
## How far up a roof is looked for, and how far out a wall, metres.
@export var roof_within := 8.0
@export var wall_within := 6.0
## The most a building hides a body lying in it from the Watcher.
@export var hides := 0.8
## For a test: a number says how sheltered everywhere is.
var shelter_override: Variant = null
## The shelter of where the player lies now (measured lying down, and again
## every second: walls can be built and taken down).
var shelter := 0.0
var _bed_at := Vector3.ZERO
var _measure_in := 0.0
var _slept_here := false


static func _built(thing: Variant) -> bool:
	var n := thing as Node
	for up in 4:
		if n == null:
			return false
		if n is Building:
			return true
		n = n.get_parent()
	return false


## How shut in the place `at` is (a place on the ground), 0 to 1.
func shelter_at(at: Vector3) -> float:
	if shelter_override != null:
		return float(shelter_override)
	if _explorer == null or not _explorer.is_inside_tree():
		return 0.0
	var space := _explorer.get_world_3d().direct_space_state
	var from := at + Vector3(0, 0.9, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, roof_within, 0))
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var over := space.intersect_ray(q)
	var roof := 1.0 if not over.is_empty() and _built(over["collider"]) else 0.0
	var shut := 0
	for k in 8:
		q.to = from + Vector3(cos(float(k) * TAU / 8.0), 0.0, sin(float(k) * TAU / 8.0)) * wall_within
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and _built(hit["collider"]):
			shut += 1
	var built := roof * 0.5 + float(shut) / 8.0 * 0.5
	return maxf(built, cave_shelter if not over.is_empty() and roof == 0.0 else 0.0)


## In words, for the bedroll's tooltip.
static func shelter_words(much: float) -> String:
	return "indoors" if much >= 0.75 else ("sheltered" if much >= 0.35 else "in the open")


## Can sleep be had now? "" if so; if not, why not, in words for the screen.
func cannot() -> String:
	if _explorer == null or _vitals == null:
		return "NO"
	if _explorer.get("flying") == true or _explorer.get("swimming") == true or _explorer.get("driving") != null:
		return "NOT HERE"
	if Afterlife.sanctuary(_explorer.global_position):
		return "NOT IN THE RING"
	if not is_night() and _vitals.fatigue < _vitals.tired_at:
		return "YOU ARE NOT TIRED"
	return ""


## LIE DOWN (the bedroll does; a bed will). False, and words why, if it cannot be.
func lie_down(bed: Variant = null) -> bool:
	if state != UP:
		return false
	var why := cannot()
	if why != "":
		_say(why, 2.0)
		return false
	state = LYING
	_nod = 0.0
	_slept_here = false
	# (The shelter is the bed's: where it was set down, not where you stood.)
	_bed_at = bed if bed is Vector3 else _explorer.global_position
	shelter = shelter_at(_bed_at)
	_measure_in = 1.0
	_vitals.hidden = shelter * hides
	_by_day = not is_night()
	_explorer.set("asleep", true)
	_eyes(lying_eyes)
	lay_down.emit()
	return true


## UP AGAIN, from lying or from sleep.
func get_up() -> void:
	if state == UP:
		return
	_wake_body()
	state = UP
	_vitals.hidden = 0.0
	# HABIT: where you have slept is a mark (SCRIPT_watchers.gd's SLEPT), the
	# less of one the better shut in. The same bed every night gets hot.
	if _slept_here:
		_slept_here = false
		Watchers.disturb(Watchers.SLEPT * (1.0 - 0.5 * shelter), _bed_at)
	_explorer.set("asleep", false)
	_eyes(float(_explorer.get("eye_height")) if _explorer.get("eye_height") != null else 1.6)
	got_up.emit()


func _wake_body() -> void:
	if state == ASLEEP:
		Engine.time_scale = 1.0
		_vitals.asleep = false


func _eyes(high: float) -> void:
	var cam: Variant = _explorer.get("_cam")
	if cam is Camera3D and is_inside_tree():
		create_tween().tween_property(cam, "position:y", high, 0.6).set_trans(Tween.TRANS_SINE)


func _say(what: String, seconds: float) -> void:
	if _words != null:
		_words.text = what
		_told = seconds


## How long sleep takes to come now, seconds lying.
func nod_time() -> float:
	return lerpf(nods_off.x, nods_off.y, _vitals.scrutiny()) * lerpf(1.5, 0.6, shelter)


## Wakings to a whole night, as things stand.
func wakes_a_night() -> float:
	# (THE WATCHER AT THE WALL: while it pokes at where you lie, the likelier
	# you wake, the more concerned it is: SCRIPT_watchers.gd's `prying`.)
	var line := Watchers.the()
	var pried := wakes_pried * line.prying() if line != null and _bed_at.distance_to(_at_site(line)) < 60.0 else 0.0
	return wakes_worst * _vitals.scrutiny() * lerpf(1.0, 0.5, shelter) + wakes_open * (1.0 - shelter) + pried


## Where the site the Watcher is poking at is, in the world (far off if none).
func _at_site(line: Watchers) -> Vector3:
	var site: Dictionary = line.call(&"_site", line.poking)
	if site.is_empty():
		return Vector3(1e9, 0, 1e9)
	var off: Vector2 = line.field_of(Vector3.ZERO)
	return Vector3((site["at"] as Vector2).x - off.x, _bed_at.y, (site["at"] as Vector2).y - off.y)


func _watched() -> bool:
	if not is_inside_tree():
		return false
	for w: Node in get_tree().get_nodes_in_group(&"watchers"):
		if w.get("seeing") == true:
			return true
	return false


func _process(delta: float) -> void:
	# (`delta` asleep is the night's, `speed` times the clock's: the words and
	# the eyelids go by the clock.)
	var real := delta / maxf(Engine.time_scale, 0.01)
	_told = maxf(_told - real, 0.0)
	if _words != null:
		_words.visible = _told > 0.0 or state != UP
	if _explorer == null or _vitals == null:
		return
	var menu := Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open
	if state == UP:
		_shut(0.0, real)
		if menu:
			return
		# A BEDROLL LOOKED AT: what it is and what can be done with it, in
		# words under the middle of the screen; and the other button rolls it
		# up again. (The use button on it is `try_use`, from the hand.)
		var bed := _aimed()
		if bed != null:
			if _told <= 0.0:
				var why := cannot()
				_words.text = "BEDROLL  (%s)   ·   %s   ·   right click: roll it up" % [Delusions.say(shelter_words(shelter_at(bed.global_position - Vector3(0, 0.36, 0))), ["indoors", "sheltered", "in the open"], 11), "click: sleep" if why == "" else why.to_lower()]
				_words.visible = true
			if InputMap.has_action(&"wv_charge") and Input.is_action_just_pressed(&"wv_charge"):
				beds.erase(bed)
				bed.queue_free()
				if _bag != null:
					_bag.add(bed_item, 1)
			return
		# One in the hand: the use button sets it down on the ground in front.
		if _bag != null and _bag.slots[_bag.selected] != null and String(_bag.slots[_bag.selected][0]) == bed_item:
			if _told <= 0.0:
				_words.text = "click: set the bedroll down"
				_words.visible = true
			if InputMap.has_action(&"wv_attack") and Input.is_action_just_pressed(&"wv_attack") and Engine.get_process_frames() != _used_at:
				var spot: Variant = _spot_ahead()
				if spot != null and _bag.take_selected():
					set_down(spot)
		return
	# Up, by moving; or because something is wrong.
	var stirred := not menu and InputMap.has_action(&"wv_forward") and (Input.get_vector(&"wv_left", &"wv_right", &"wv_forward", &"wv_back").length() > 0.5 or Input.is_action_just_pressed(&"wv_up"))
	if stirred or _vitals.health <= 0.0 or _explorer.get("arrived") == false:
		get_up()
		return
	_measure_in -= real
	if _measure_in <= 0.0:
		_measure_in = 1.0
		shelter = shelter_at(_bed_at)
		_vitals.hidden = shelter * hides
	step(delta)
	_shut(0.94 if state == ASLEEP else 0.75 * smoothstep(0.3, 1.0, _nod / maxf(nod_time(), 0.1)), real)


## The eyelids, toward `much` shut.
func _shut(much: float, real: float) -> void:
	if _lids != null:
		_lids.color.a = move_toward(_lids.color.a, much, real * 1.2)


## What lying and sleeping do in `delta` seconds (of the night, asleep).
func step(delta: float) -> void:
	if state == LYING:
		# (In its light there is no sleeping.)
		if _watched():
			_nod = 0.0
			_say("IT SEES YOU", 1.0)
			return
		# (A sleep begun goes on, woken or not, until its end: morning, or by
		# day until rested.)
		if (not _by_day and not is_night()) or (_by_day and _vitals.fatigue <= 0.0):
			_say("MORNING" if not _by_day else "RESTED", 3.0)
			get_up()
			return
		_nod += delta
		if _told <= 0.0:
			_say("FALLING ASLEEP", 0.5)
		if _nod >= nod_time():
			state = ASLEEP
			_slept = 0.0
			_slept_here = true
			_vitals.asleep = true
			Engine.time_scale = speed
			_say("ASLEEP", 2.0)
			slept.emit()
		return
	if state != ASLEEP:
		return
	_slept += delta
	_vitals.sleep(delta / maxf(night_length, 1.0) * 8.0, shelter, is_night())
	# The end of it: first light; or, by day, rested.
	if (not _by_day and not is_night()) or (_by_day and _vitals.fatigue <= 0.0):
		_wake_body()
		_say("MORNING" if not _by_day else "RESTED", 3.0)
		woke.emit(false)
		get_up()
		return
	# Woken in the night: by chance, the likelier the worse the mind.
	if _slept >= least_sleep and _rng.randf() < wakes_a_night() / maxf(night_length, 1.0) * delta:
		_wake_body()
		state = LYING
		_nod = 0.0
		_say("YOU WAKE", 2.5)
		woke.emit(true)
