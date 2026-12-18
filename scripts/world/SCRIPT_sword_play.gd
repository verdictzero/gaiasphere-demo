class_name SwordPlay
extends Node3D

# WHAT IS IN THE HAND: THE MULTITOOL, AND WHAT ITS BLADE THROWS.
#
# One tool for everything (the user: "replace all tools with this multitool with
# modes"): a sword's blade with an axe's bit and a hammer's head at the guard
# and a screwdriver in the pommel (assets/multitool). The player finds it in the
# shuttle's cargo box (SCRIPT_cargo_box.gd);
# while its hotbar slot is the one selected it is in the hand, and it takes the
# mode for what is looked at:
#
#   BLADE    (the sword and the axe, the same: "axe and sword modes identical")
#            the rest of the time. Swung a different cut each time; cuts trees
#            (SCRIPT_woodcutting.gd), cows (SCRIPT_cow_slicing.gd) and bushes;
#            hold right mouse (left trigger) to charge: motes of light gather
#            into the blade; release to swing and throw a crescent of light
#            along the cut. With one button only (touch, E, pad X): tap to
#            swing, hold to charge.
#   HAMMER   looking at rock, crystals, something built or a power part within
#            reach: turned over so THE HAMMER FACES OUT, and brought straight
#            down: breaks rock (SCRIPT_mining.gd, SCRIPT_gazebotanium.gd) and
#            takes down what is built. The remove button (SCRIPT_power.gd's
#            `remove_at`) brings the hammer down too, whatever is in hand (`knock`).
#   DRIVER   while a piece of building, a part or a line is in hand (or a part
#            is being moved): HELD UPSIDE DOWN, THE SCREWDRIVER OUT, and driven
#            forward as each thing is set down.
#
# The crescent flies straight, lights what it passes, and bursts on the first
# solid thing it meets. (The sword in the stone is the stone's own, and stays in
# it.)

@export var stone_path: NodePath = ^"../SwordStone"
@export var explorer_path: NodePath = ^"../Explorer"
## Metres from the stone within which the sword can be taken.
@export var reach := 3.4
## Seconds of holding before a swing throws a crescent.
@export var charge_time := 0.7
## THE CHARGED SHOT IS OUT OF THE GAME FOR NOW (the user: "remove the charged
## sword shot from the game for now"): nothing charges, every swing is a plain
## cut. All of it is still here: set this true and it is back.
@export var charged_shot := false
@export var blast_speed := 42.0
@export var blast_life := 2.4
@export var blast_color := Color(0.55, 0.85, 1.0)

# Where the grip is on the model (metres up the stone's frame), and how the blade
# is held: at rest, drawn back to charge, and at the end of the cut.
const GRIP := Vector3(0.0, 2.12, 0.0)
const HAND := Vector3(0.36, -0.42, -0.62)
const REST := Vector3(-24.0, 0.0, -14.0)
const DRAWN := Vector3(38.0, 0.0, -34.0)
const CUT := Vector3(-118.0, 0.0, 38.0)
# THE MULTITOOL: metres per unit (the model is 13.75 units long: a metre), and
# how far up it (its own units) the hand closes on the grip.
const MULTI_SCALE := 0.073
const MULTI_GRIP := -3.4
# How it is turned in the hand for each mode (degrees, about the grip): the
# blade up and its edge leading, turned so some of its flat shows; over, so the
# hammer's face leads; and upside down, the screwdriver up out of the fist and
# pointing ahead.
const POSES := {
	"blade": [Vector3(-12.0, -64.0, 22.0), Vector3(-0.03, 0.0, 0.12)],
	"hammer": [Vector3(-6.0, 140.0, -8.0), Vector3(-0.05, 0.02, 0.18)],
	"driver": [Vector3(150.0, 20.0, 0.0), Vector3(-0.06, 0.06, 0.16)],
}
# THE SWORD'S CUTS: where the blade starts, where it ends, and how the crescent it throws
# is canted (degrees about the look). One is picked each swing, never the one
# before, and every angle is nudged, so no two swings are the same.
# The hammer's one blow: straight up over the head, straight down.
const HAMMER_BLOW := [Vector3(62.0, -4.0, -10.0), Vector3(-92.0, 4.0, 10.0)]
## What can be eaten out of the hand: the vitals' name for what it is worth, and its picture.
const FOOD := {
	"berry": ["berry_food", "res://assets/berry_bush/berry_cluster.png"],
	"beef": ["beef_food", "res://assets/ui/item_beef.png"],
	"steak": ["steak_food", "res://assets/ui/item_steak.png"],
	# (Wolf Cola: not food, a heal-all for trying things out. `Vitals.heal_all`.)
	"conv_can": ["", "res://assets/ui/item_conv_can.png"],
}
const CUTS := [
	[Vector3(38.0, 0.0, -34.0), Vector3(-118.0, 0.0, 38.0), -62.0],     # down, right to left
	[Vector3(42.0, 8.0, 44.0), Vector3(-112.0, -6.0, -52.0), 62.0],     # down, left to right
	[Vector3(-74.0, -62.0, -18.0), Vector3(-80.0, 68.0, 14.0), -6.0],   # flat sweep to the left
	[Vector3(-80.0, 64.0, 16.0), Vector3(-72.0, -66.0, -16.0), 8.0],    # flat sweep back
	[Vector3(58.0, 0.0, -4.0), Vector3(-126.0, 0.0, 6.0), 90.0],        # overhead chop
	[Vector3(-128.0, 10.0, 34.0), Vector3(34.0, -8.0, -28.0), -48.0],   # rising cut
]

var held := false
var _stone: Node3D
var _explorer: Node3D
var _cam: Camera3D
var _sword: MeshInstance3D
var _pivot: Node3D
var _glow: StandardMaterial3D
var _light: OmniLight3D
var _prompt: Label
var _charge := 0.0
var _charging := false
var _motes: GPUParticles3D
var _last_cut := -1
var _cant := -62.0
var _rng := RandomNumberGenerator.new()
var _swing: Tween
var _multi: Node3D
var _turning: Tween           # the multitool turning over from one mode to the next
var _knock := 0.0            # seconds the hammer is still out after the remove button
## A MENU'S CLICK IS THE MENU'S. While a menu is up, and after, until the button
## that may have shut it is let go, nothing in the world is used, swung at or
## set down (`_mouse_ready`). (The user: "the first chest you encounter wont
## close long enough to let you take it, keeps reopening": a click outside the
## loot screen shuts it, and the same click, the box still in view, opened it
## again.)
var _eaten := false
var _hand_light: OmniLight3D
var _berries: MeshInstance3D
var _munch := 0.0
var _bob: Node3D
var _stride := 0.0           # where in the step the walk is, radians
var _gait := 0.0             # 0 standing .. 1 at a run, eased
var _lag := Vector2.ZERO     # how far the hand trails a turn of the head
var _drop := 0.0             # the hand left behind by a jump or a fall
var _look_was := Basis()
var _bag: Inventory
## What is in the hand now: "blade", "hammer", "driver", a food, or "".
var tool := ""
var _blasts: Array = []        # [node, velocity, seconds left]


func _ready() -> void:
	add_to_group(Prewarm.GROUP)
	_stone = get_node_or_null(stone_path)
	_explorer = get_node_or_null(explorer_path)
	if not InputMap.has_action(&"wv_attack"):
		InputMap.add_action(&"wv_attack", 0.3)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event(&"wv_attack", click)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event(&"wv_attack", key)
		var trigger := InputEventJoypadMotion.new()
		trigger.axis = JOY_AXIS_TRIGGER_RIGHT
		trigger.axis_value = 1.0
		InputMap.action_add_event(&"wv_attack", trigger)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_X
		InputMap.action_add_event(&"wv_attack", pad)
		# INTERACT, a button of its own on the controller: Y uses whatever is looked at.
		var interact := InputEventJoypadButton.new()
		interact.button_index = JOY_BUTTON_Y
		InputMap.action_add_event(&"wv_attack", interact)
	if not InputMap.has_action(&"wv_charge"):
		InputMap.add_action(&"wv_charge", 0.3)
		var rmb := InputEventMouseButton.new()
		rmb.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event(&"wv_charge", rmb)
		var lt := InputEventJoypadMotion.new()
		lt.axis = JOY_AXIS_TRIGGER_LEFT
		lt.axis_value = 1.0
		InputMap.action_add_event(&"wv_charge", lt)
	_rng.randomize()
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_prompt = Label.new()
	_prompt.anchor_left = 0.0
	_prompt.anchor_right = 1.0
	_prompt.anchor_top = 0.68
	_prompt.anchor_bottom = 0.74
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_prompt.add_theme_font_size_override(&"font_size", 24)
	_prompt.add_theme_color_override(&"font_color", Color(0.8, 0.95, 1.0))
	_prompt.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	_prompt.add_theme_constant_override(&"outline_size", 6)
	_prompt.text = "TAKE THE SWORD"
	_prompt.visible = false
	layer.add_child(_prompt)


func _find_parts() -> bool:
	# (The sword is there only where there is a stone with one in it: the hand,
	# the multitool and the rest do not wait on it.)
	if _explorer == null:
		return false
	if _sword == null and _stone != null:
		_sword = _stone.find_child("sword", true, false) as MeshInstance3D
	if _cam == null:
		_cam = get_viewport().get_camera_3d()
	return _cam != null


func _process(delta: float) -> void:
	_fly_blasts(delta)
	if not _find_parts():
		return
	_ensure_hand()
	# Driving (SCRIPT_uni_truck.gd): nothing in the hand, and the hand not drawn.
	_bob.visible = not UniTruck.driving
	if UniTruck.driving:
		_prompt.visible = false
		_light.light_energy = 0.0
		_motes.emitting = false
		return
	_sway(delta)
	if Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open:
		_eaten = true
		return
	if _eaten and not Input.is_action_pressed(&"wv_attack") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_eaten = false
	# Something to be worked comes first: a door in front of you is opened, not hit.
	if Input.is_action_just_pressed(&"wv_attack") and _mouse_ready():
		for thing in get_tree().get_nodes_in_group(&"usable"):
			if bool(thing.call(&"try_use", _cam.global_position, -_cam.global_basis.z)):
				return
	# The hand follows the hotbar (and the multitool what is looked at).
	_knock = maxf(_knock - delta, 0.0)
	var item := ""
	if _bag != null and _bag.slots[_bag.selected] != null:
		item = String(_bag.slots[_bag.selected][0])
	var now := ""
	if _knock > 0.0:
		now = "hammer"
	elif item == "multitool":
		now = _aimed_mode()
		# (Not turned over in the middle of a swing, or of a charge.)
		if (_swinging() or _charging) and (tool == "blade" or tool == "hammer"):
			now = tool
	elif FOOD.has(item):
		now = item
	elif _building():
		now = "driver"
	if now != tool:
		var was := tool
		tool = now
		_charging = false
		_charge = 0.0
		var multi_both := POSES.has(was) and POSES.has(now)
		if POSES.has(now):
			_pose(now, multi_both)
		if not multi_both:
			if _swing != null:
				_swing.kill()
			_pivot.rotation_degrees = REST
			# The new one comes up into the hand from below.
			_pivot.position = HAND + Vector3(0, -0.5, 0.15)
			create_tween().tween_property(_pivot, "position", HAND, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var torch := _cam.get_node_or_null(^"Flashlight") as Light3D
	_hand_light.light_energy = 0.55 if (torch != null and torch.visible) else 0.0
	_multi.visible = POSES.has(tool)
	_berries.visible = FOOD.has(tool)
	if FOOD.has(tool) and _berries.get_meta(&"shows", "") != tool:
		# What is held up to eat is its own picture: berries, or a cut of beef.
		_berries.set_meta(&"shows", tool)
		((_berries.mesh as QuadMesh).material as StandardMaterial3D).albedo_texture = load(FOOD[tool][1])
	if FOOD.has(tool):
		# Berries in the hand are for eating: one to a click.
		_light.light_energy = 0.0
		_motes.emitting = false
		_munch = maxf(_munch - delta, 0.0)
		var asked := Input.is_action_just_pressed(&"wv_attack") or Input.is_action_just_pressed(&"wv_charge")
		if asked and _munch <= 0.0 and _mouse_ready() and _bag.take_selected():
			_munch = 0.38
			var vitals := get_node_or_null(^"../Vitals")
			if vitals != null and FOOD[tool][0] == "":
				vitals.call(&"heal_all")
			elif vitals != null:
				vitals.call(&"eat", float(vitals.get(FOOD[tool][0])))
			# Up to the mouth and back.
			var bite := create_tween()
			bite.tween_property(_pivot, "position", HAND + Vector3(-0.2, 0.2, 0.3), 0.14).set_trans(Tween.TRANS_SINE)
			bite.tween_property(_pivot, "position", HAND, 0.22).set_trans(Tween.TRANS_SINE)
		return
	if tool == "" or tool == "driver" or _knock > 0.0:
		_light.light_energy = 0.0
		_motes.emitting = false
		_glow.albedo_color.a = 0.0
		# THE SCREWDRIVER is driven forward as each thing is set down.
		if tool == "driver" and Input.is_action_just_pressed(&"wv_attack") and _mouse_ready() and not _swinging():
			_drive()
		return
	var hold := charged_shot and Input.is_action_pressed(&"wv_charge") and _bladed()
	if not _swinging() and not _charging:
		# (A right click that has just taken a cable up is not a blow begun.)
		if hold and Input.is_action_just_pressed(&"wv_charge") and Engine.get_process_frames() - Power.alt_frame > 2:
			_charging = true
			_charge = 0.0
		elif Input.is_action_just_pressed(&"wv_attack") and _mouse_ready():
			if not charged_shot or tool == "hammer" or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not DisplayServer.is_touchscreen_available()):
				_cut(false)          # the mouse has a button of its own for charging
			else:
				_charging = true
				_charge = 0.0
	if _charging:
		hold = hold or Input.is_action_pressed(&"wv_attack")
		_charge = minf(_charge + delta / charge_time, 1.0)
		# Drawn back as it charges, with a tremble when it is full.
		var pose := REST.lerp(DRAWN, smoothstep(0.0, 1.0, _charge))
		if _charge >= 1.0:
			pose += Vector3(sin(Time.get_ticks_msec() * 0.05), 0.0, cos(Time.get_ticks_msec() * 0.043)) * 1.2
		_pivot.rotation_degrees = pose
		if not hold:
			_charging = false
			_cut(_charge >= 1.0)
	var lit := _charge if _charging else move_toward(_glow.albedo_color.a, 0.0, delta * 3.0)
	_glow.albedo_color = Color(blast_color.r, blast_color.g, blast_color.b, lit)
	_light.light_energy = lit * 3.0
	# Motes are drawn in from all round while it charges, thicker as it fills.
	_motes.emitting = _charging
	_motes.amount_ratio = clampf(0.25 + _charge * 0.75, 0.0, 1.0)
	_motes.speed_scale = 0.8 + _charge * 0.9


## The multitool's mode for what is looked at: "hammer" for rock, crystals,
## something built or a power part within reach; else "blade".
func _aimed_mode() -> String:
	var from := _cam.global_position
	var dir := -_cam.global_basis.z
	var mine := get_node_or_null(^"../Mining")
	if mine != null and bool(mine.call(&"aimed", from, dir)):
		return "hammer"
	var crystals := get_node_or_null(^"../Gazebotanium")
	if crystals != null and crystals.call(&"_aimed", from, dir) != null:
		return "hammer"
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 4.5)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var near := from.distance_to(hit["position"])
		var node := hit["collider"] as Node
		while node != null and node != get_parent():
			if node.has_meta(&"power_device") or (node.has_meta(&"build_item") and near < 3.2):
				return "hammer"
			node = node.get_parent()
	return "blade"


## Something to be built is in hand: a piece of building, a part, a line (to be
## run, or its end), or a part being moved.
func _building() -> bool:
	var built := get_node_or_null(^"../Building")
	if built != null and String(built.call(&"holding")) != "":
		return true
	var power := get_node_or_null(^"../Power")
	if power != null and (String(power.call(&"holding")) != "" or bool(power.call(&"_holding_cable")) \
			or bool(power.call(&"carrying")) or bool(power.call(&"moving"))):
		return true
	return false


## The multitool turned in the hand for a mode (POSES), at once or over a moment.
func _pose(mode: String, turn_over: bool) -> void:
	if _turning != null:
		_turning.kill()
	var to: Array = POSES[mode]
	if not turn_over:
		_multi.rotation_degrees = to[0]
		_multi.position = to[1]
		return
	_turning = create_tween().set_parallel()
	_turning.tween_property(_multi, "rotation_degrees", to[0], 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turning.tween_property(_multi, "position", to[1], 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## THE REMOVE BUTTON'S BLOW (SCRIPT_power.gd's `remove_at`, when it took something
## away): the multitool comes out hammer first and is brought down, whatever is
## in the hand, with the sound of what it met (`what`: "metal" or "wood").
func knock(what := "metal") -> void:
	if _pivot == null:
		return
	# (Its sound where it lands: a clank on a part or a line, a knock on wood.)
	var ahead := _cam.global_position - _cam.global_basis.z * 2.0
	get_tree().create_timer(0.25).timeout.connect(func() -> void:
		Sfx.play(self, "knock" if what == "wood" else "clank", ahead))
	_knock = 0.75
	tool = "hammer"
	_charging = false
	_charge = 0.0
	_pose("hammer", false)
	_multi.visible = true
	_berries.visible = false
	if _swing != null:
		_swing.kill()
	_swing = create_tween()
	_swing.tween_property(_pivot, "rotation_degrees", HAMMER_BLOW[0], 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_swing.parallel().tween_property(_pivot, "position", HAND + Vector3(0.04, 0.05, 0.08), 0.14)
	_swing.tween_property(_pivot, "rotation_degrees", HAMMER_BLOW[1], 0.11).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	_swing.parallel().tween_property(_pivot, "position", HAND + Vector3(-0.12, 0.02, -0.22), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_swing.tween_property(_pivot, "rotation_degrees", REST, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_swing.parallel().tween_property(_pivot, "position", HAND, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## The screwdriver driven in: forward a hand's breadth, a quarter turn, and back.
func _drive() -> void:
	_swing = create_tween()
	_swing.tween_property(_pivot, "position", HAND + Vector3(-0.04, 0.03, -0.16), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_swing.parallel().tween_property(_pivot, "rotation_degrees", REST + Vector3(14.0, 0.0, -40.0), 0.08)
	_swing.tween_property(_pivot, "rotation_degrees", REST + Vector3(14.0, 0.0, 40.0), 0.12).set_trans(Tween.TRANS_SINE)
	_swing.tween_property(_pivot, "position", HAND, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_swing.parallel().tween_property(_pivot, "rotation_degrees", REST, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## WHAT IS HELD MOVES WITH WHOEVER HOLDS IT. Walking rocks it side to side and
## dips it twice a stride; turning the head leaves it a little behind; a jump or
## a drop leaves it behind too; and standing still it rises and falls with a
## breath. All of it small: felt more than seen.
func _sway(delta: float) -> void:
	var body := _explorer as CharacterBody3D
	var flat := Vector2.ZERO
	var rising := 0.0
	var afoot := false
	if body != null:
		flat = Vector2(body.velocity.x, body.velocity.z)
		rising = body.velocity.y
		afoot = body.is_on_floor() and not bool(body.get("flying"))
	var pace := flat.length()
	_gait = lerpf(_gait, clampf(pace / 6.0, 0.0, 1.0) if afoot else 0.0, 1.0 - exp(-delta * 8.0))
	_stride = fposmod(_stride + delta * (5.5 + pace * 0.9) * (1.0 if afoot else 0.0), TAU)
	# How far the view has turned since the last frame, in the camera's own frame.
	var turn := _look_was.inverse() * _cam.global_basis
	_look_was = _cam.global_basis
	var yaw := atan2(turn.z.x, turn.z.z)
	var pitch := -asin(clampf(turn.z.y, -1.0, 1.0))
	_lag = (_lag + Vector2(yaw, pitch) * 0.9).limit_length(0.12)
	_lag = _lag.lerp(Vector2.ZERO, 1.0 - exp(-delta * 9.0))
	_drop = lerpf(_drop, clampf(-rising * 0.006, -0.05, 0.05) if not afoot else 0.0, 1.0 - exp(-delta * 7.0))
	var breath := sin(Time.get_ticks_msec() * 0.0016)
	_bob.position = Vector3(
			sin(_stride) * 0.014 * _gait + _lag.x * 0.22,
			-absf(cos(_stride)) * 0.02 * _gait + breath * 0.0035 + _drop + _lag.y * 0.2,
			_gait * 0.012)
	_bob.rotation = Vector3(
			-_lag.y * 0.7 + cos(_stride * 2.0) * 0.012 * _gait,
			-_lag.x * 0.8,
			sin(_stride) * 0.03 * _gait + _lag.x * 0.5)


## A click that is only capturing the mouse is not a swing.
func _mouse_ready() -> bool:
	if _eaten:
		return false
	return DisplayServer.is_touchscreen_available() or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


## The blade: swung a different way each time, and charged.
func _bladed() -> bool:
	return tool == "blade"


func _swinging() -> bool:
	return _swing != null and _swing.is_running()


## The hand itself, the multitool in it, and the multitool in the bag: made once, as soon
## as there is a camera to hang them on.
func _ensure_hand() -> void:
	if _pivot != null:
		return
	_bag = get_node_or_null(^"../Inventory") as Inventory
	_pivot = Node3D.new()
	_pivot.name = "Hand"
	_pivot.position = HAND
	_pivot.rotation_degrees = REST
	# The hand hangs from a node of its own that carries the sway of walking, so
	# the swings (which move the hand itself) and the bob never fight over it.
	_bob = Node3D.new()
	_bob.name = "HandBob"
	_cam.add_child(_bob)
	_bob.add_child(_pivot)
	_look_was = _cam.global_basis
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_color = Color(blast_color.r, blast_color.g, blast_color.b, 0.0)
	_light = OmniLight3D.new()
	_light.light_color = blast_color
	_light.light_energy = 0.0
	_light.omni_range = 7.0
	_light.position = Vector3(0, 0.8, 0)
	_pivot.add_child(_light)
	_motes = _gather_motes()
	_motes.position = Vector3(0, 0.75, 0)
	_pivot.add_child(_motes)
	# THE MULTITOOL (assets/multitool): the model stands along its own length,
	# the blade up, the pommel's screwdriver down, the hammer and the axe's bit
	# out either side at the guard. Brought to a metre and held on the grip; each
	# mode turns it (POSES). Its glow (the charge) is laid over all of it.
	_multi = Node3D.new()
	_multi.name = "Multitool"
	var model: Node3D = (load("res://assets/multitool/multitool.glb") as PackedScene).instantiate()
	model.transform = Transform3D(Basis().scaled(Vector3.ONE * MULTI_SCALE), Vector3(0, -MULTI_GRIP * MULTI_SCALE, 0))
	_multi.add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).layers = 1 << (WorldReflection.MIRROR_LAYER - 1)
		(mi as MeshInstance3D).material_overlay = _glow
		# (And over the glow, what the steel mirrors: SHADER_steel_sky.)
		var base := (mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
		if base != null and base.metallic_texture != null:
			_glow.next_pass = WorldReflection.steel_material(base.metallic_texture)
	_multi.visible = false
	_pose("blade", false)
	_pivot.add_child(_multi)
	_give_tool()
	# Berries, held up in the fingers when their slot is the one selected.
	_berries = MeshInstance3D.new()
	_berries.name = "Berries"
	var card := QuadMesh.new()
	card.size = Vector2(0.13, 0.13)
	var berry_mat := StandardMaterial3D.new()
	berry_mat.albedo_texture = load("res://assets/berry_bush/berry_cluster.png")
	berry_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	berry_mat.alpha_scissor_threshold = 0.45
	berry_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	berry_mat.roughness = 1.0
	berry_mat.metallic = 0.0
	berry_mat.metallic_specular = 0.0
	berry_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	card.material = berry_mat
	_berries.mesh = card
	_berries.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_berries.layers = 1 << (WorldReflection.MIRROR_LAYER - 1)          # (hand-held: the torch's beam leaves it alone)
	# (The hand leans back at rest: the card is stood up square to the eye again.)
	_berries.position = Vector3(-0.12, 0.18, 0.1)
	_berries.rotation_degrees = -REST
	_berries.visible = false
	_pivot.add_child(_berries)
	_no_bloom()


func _no_bloom() -> void:
	# WHAT IS IN THE HAND DOES NOT BLOOM. Steel this near the eye catches the sun
	# (and used to catch the torch) hard enough to glow white. Each tool's own
	# materials are taken down: less mirror, less highlight; and in place of the
	# torch's beam, which no longer falls on them, a small soft light that only
	# they see, on while the torch is.
	for tool_node in [_multi]:
		for mi in tool_node.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := mi as MeshInstance3D
			for surface in mesh_node.mesh.get_surface_count():
				var made := mesh_node.mesh.surface_get_material(surface) as BaseMaterial3D
				if made == null:
					continue
				var dull := made.duplicate() as BaseMaterial3D
				# (Its metal is left as it is: taking that down turned the wood of the
				# handle grey, the whole of the model being marked as metal.) Only the
				# sharpest of the highlight is taken off, by a floor under its roughness.
				dull.roughness = maxf(dull.roughness, 1.0)
				dull.metallic_specular = 0.35
				dull.emission_enabled = false
				mesh_node.set_surface_override_material(surface, dull)
	_hand_light = OmniLight3D.new()
	_hand_light.name = "HandLight"
	_hand_light.light_color = Color(1.0, 0.96, 0.9)
	_hand_light.light_energy = 0.0
	_hand_light.omni_range = 2.5
	_hand_light.shadow_enabled = false
	_hand_light.light_specular = 0.0
	_hand_light.light_cull_mask = 1 << (WorldReflection.MIRROR_LAYER - 1)
	_hand_light.position = Vector3(-0.25, 0.2, 0.35)
	_cam.add_child(_hand_light)


## The multitool in the bag, if it is not there (the start; a save from before
## it, whose tools are gone).
## NOT WHILE THERE IS A CARGO BOX TO GET IT FROM (the user: "have the multitool
## in it instead of the player already having it"; SCRIPT_cargo_box.gd), unless
## `tool_at_start` says so (the tests that begin with it in hand).
static var tool_at_start := false


func _give_tool() -> void:
	if not tool_at_start and not get_tree().get_nodes_in_group(CargoBox.GROUP).is_empty():
		return
	if _bag != null and _bag.count_of("multitool") == 0:
		_bag.add("multitool", 1)


## Sparks born on a shell round the blade and pulled into it, shrinking as they
## arrive. They live in the hand's space, so they stay with the sword.
func _gather_motes() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 140
	p.lifetime = 0.62
	p.emitting = false
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	m.emission_sphere_radius = 0.62
	m.gravity = Vector3.ZERO
	m.radial_velocity_min = -1.05
	m.radial_velocity_max = -0.85
	m.orbit_velocity_min = -0.6
	m.orbit_velocity_max = 0.6
	m.scale_min = 0.5
	m.scale_max = 1.3
	var size := Curve.new()
	size.add_point(Vector2(0.0, 0.0))
	size.add_point(Vector2(0.18, 1.0))
	size.add_point(Vector2(1.0, 0.15))
	var size_tex := CurveTexture.new()
	size_tex.curve = size
	m.scale_curve = size_tex
	p.process_material = m
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = g
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = dot
	mat.albedo_color = Color(blast_color.r * 1.6, blast_color.g * 1.6, blast_color.b * 1.6, 1.0)
	mat.disable_fog = true
	mat.no_depth_test = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.028, 0.028)
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func _cut(charged: bool) -> void:
	# A swing is an effort (SCRIPT_vitals.gd), and a charged one a greater.
	var vitals := get_node_or_null(^"../Vitals")
	if vitals != null:
		vitals.call(&"spend", float(vitals.get("swing_cost")) * (3.0 if charged else 1.0))
	var nudge := func(v: Vector3, by: float) -> Vector3:
		return v + Vector3(_rng.randf_range(-by, by), _rng.randf_range(-by, by), _rng.randf_range(-by, by))
	var from: Vector3
	var to: Vector3
	var wind: float
	var fall: float
	var back: float
	var reach_to: Vector3
	var settle := 0.0
	if tool == "hammer":
		# THE HAMMER IS SWUNG THE SAME WAY EVERY TIME: one blow, straight down. No
		# picking among cuts, no nudging, the same timing: the blow you learn is
		# the blow you get.
		from = HAMMER_BLOW[0]
		to = HAMMER_BLOW[1]
		wind = 0.17
		fall = 0.12
		back = 0.4
		reach_to = HAND + Vector3(-0.12, 0.02, -0.22)
	else:
		var pick := _rng.randi_range(0, CUTS.size() - 1)
		if pick == _last_cut:
			pick = (pick + 1 + _rng.randi_range(0, CUTS.size() - 2)) % CUTS.size()
		_last_cut = pick
		from = nudge.call(CUTS[pick][0], 7.0)
		to = nudge.call(CUTS[pick][1], 9.0)
		_cant = float(CUTS[pick][2]) + _rng.randf_range(-9.0, 9.0)
		wind = _rng.randf_range(0.07, 0.11) if not charged else 0.06
		fall = _rng.randf_range(0.095, 0.14)
		back = _rng.randf_range(0.28, 0.42)
		settle = 2.0
		# The arm goes with the blade: reaching along the cut, then settling back.
		reach_to = HAND + Vector3(_rng.randf_range(-0.12, 0.06), _rng.randf_range(-0.06, 0.08), _rng.randf_range(-0.26, -0.12))
	# THE HAMMER STOPS WHERE THE ROCK IS. If there is a boulder under the swing
	# the stroke is cut short on it (the nearer the rock, the sooner in the arc)
	# and the tool is thrown back off the stone, instead of carrying on through.
	var meets := -1.0
	if tool == "hammer":
		var mine := get_node_or_null(^"../Mining")
		if mine != null:
			meets = float(mine.call(&"rock_at", _cam.global_position, -_cam.global_basis.z))
	if meets >= 0.0:
		var share := lerpf(0.66, 1.0, clampf(meets / float(get_node(^"../Mining").get("reach")), 0.0, 1.0))
		to = from.lerp(to, share)
		reach_to = HAND.lerp(reach_to, share)
		fall *= lerpf(0.8, 1.0, share)
	_swing = create_tween()
	_swing.tween_property(_pivot, "rotation_degrees", from, wind).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_swing.parallel().tween_property(_pivot, "position", HAND + Vector3(0.04, 0.05, 0.08), wind)
	_swing.tween_property(_pivot, "rotation_degrees", to, fall).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	_swing.parallel().tween_property(_pivot, "position", reach_to, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_swing.tween_callback(_bite)
	if charged:
		_swing.tween_callback(_throw)
	if meets >= 0.0:
		# Thrown back the way it came, a second smaller knock, then home.
		var up := (from - to).normalized()
		_swing.tween_property(_pivot, "rotation_degrees", to + up * 38.0 + Vector3(0.0, _rng.randf_range(-5.0, 5.0), _rng.randf_range(-7.0, 7.0)), 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_swing.parallel().tween_property(_pivot, "position", HAND + Vector3(0.02, 0.07, 0.07), 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_swing.tween_property(_pivot, "rotation_degrees", to + up * 20.0, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_swing.tween_property(_pivot, "rotation_degrees", REST, back).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_swing.parallel().tween_property(_pivot, "position", HAND, back).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		return
	# Carried a little past the end of the cut before it comes home.
	_swing.tween_property(_pivot, "rotation_degrees", to + (to - from).normalized() * (8.0 if _bladed() else 4.0), 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_swing.tween_property(_pivot, "rotation_degrees", REST + nudge.call(Vector3.ZERO, settle), back).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_swing.parallel().tween_property(_pivot, "position", HAND, back).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## The cut lands: a tree in reach takes a bite (SCRIPT_woodcutting.gd).
func _bite() -> void:
	var from := _cam.global_position
	var dir := -_cam.global_basis.z
	# (Where the blow lands, for its sound and what flies off it.)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 4.5)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var at: Vector3 = hit.get("position", from + dir * 2.0)
	var out: Vector3 = hit.get("normal", -dir)
	# THE HAMMER: something built, a part, crystals, rock.
	if tool == "hammer":
		var built := get_node_or_null(^"../Building")
		if built != null and bool(built.call(&"strike", from, dir)):
			_hit_wood(at, out, "knock")
			return
		# (The crate the shuttle dropped: knocked loose and taken up.)
		for crate: Node in get_tree().get_nodes_in_group(CargoBox.GROUP):
			if bool(crate.call(&"strike", from, dir)):
				_hit_metal(at, out)
				return
		var power := get_node_or_null(^"../Power")
		if power != null and bool(power.call(&"strike", from, dir)):
			_hit_metal(at, out)
			return
		# (The crystals on a boulder before the boulder under them: SCRIPT_gazebotanium.gd.)
		var crystals := get_node_or_null(^"../Gazebotanium")
		var mine := get_node_or_null(^"../Mining")
		if (crystals != null and bool(crystals.call(&"strike", from, dir))) \
				or (mine != null and bool(mine.call(&"strike", from, dir))):
			# (Its sparks and grit are the rock's own: SCRIPT_mining.gd.)
			Sfx.play(self, "clank", at)
			# Felt in the hand, where there is a hand to feel it.
			for pad in Input.get_connected_joypads():
				Input.start_joy_vibration(pad, 0.35, 0.7, 0.12)
		return
	# THE BLADE: a tree in reach takes a bite.
	var wood := get_node_or_null(^"../Woodcutting")
	if wood != null and bool(wood.call(&"strike", from, dir)):
		# (Its chips are the tree's own: SCRIPT_woodcutting.gd.)
		Sfx.play(self, "chop", at)
		Fx.spawn(self, "footfall_dust", at + out * 0.05, 0.6)
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, 0.25, 0.4, 0.08)
		return
	# A cow, or a piece of one: cut in two along the line of this swing
	# (SCRIPT_cow_slicing.gd). The line is the one the blade was drawn across the
	# view on: the cut's own cant.
	var slicing := get_node_or_null(^"../CowSlicing")
	if slicing != null:
		var across := _cam.global_basis * Basis(Vector3.FORWARD, deg_to_rad(_cant if _bladed() else -64.0)) * Vector3.RIGHT
		if bool(slicing.call(&"slice", from, dir, across)):
			return
	# No tree in the way: a berry bush, perhaps (SCRIPT_berry_bushes.gd).
	var bushes := get_node_or_null(^"../BerryBushes")
	if bushes != null:
		bushes.call(&"strike", from, dir)


## THE HAMMER ON METAL (a power part): a clank, a spray of sparks and their
## flash (SCRIPT_mining.gd's), and a jolt in the hand.
func _hit_metal(at: Vector3, out: Vector3) -> void:
	Sfx.play(self, "clank", at)
	var mine := get_node_or_null(^"../Mining")
	if mine != null:
		mine.call(&"_sparks", at, out)
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, 0.4, 0.8, 0.12)


## THE HAMMER ON WOOD (a piece of building): a knock, splinters of the plank
## (SCRIPT_woodcutting.gd's chips) and a puff of sawdust.
func _hit_wood(at: Vector3, out: Vector3, sound: String) -> void:
	Sfx.play(self, sound, at)
	var wood := get_node_or_null(^"../Woodcutting")
	if wood != null:
		wood.call(&"_chips", at + out * 0.05, 16, Woodcutting.CHIP, Vector3(0.15, 0.15, 0.15), 0.9)
	Fx.spawn(self, "footfall_dust", at + out * 0.05, 0.8)
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, 0.3, 0.5, 0.1)


# ------------------------------------------------------------------ the crescent

## A crescent: an arc bulging forward, standing up as a band so it is seen from
## behind as well as from the side (a flat arc would be edge-on to whoever threw
## it). Widest in the middle, pointed at the horns, bright along its middle line
## and fading to both edges; drawn additively, unlit.
func _crescent_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 28
	var rows: Array = []
	for i in steps + 1:
		var f := float(i) / float(steps)
		var a := lerpf(-1.2, 1.2, f)                          # along the arc, radians
		var half := 0.34 * pow(sin(f * PI), 0.75)             # half the band's height here
		var p := Vector3(sin(a) * 1.5, 0.0, 1.5 - cos(a) * 1.5)   # the leading point at the origin
		rows.append([p + Vector3.UP * half, p, p - Vector3.UP * half])
	for i in steps:
		for band in [[0, 1, 0.0, 1.0], [1, 2, 1.0, 0.0]]:
			var a0: Vector3 = rows[i][band[0]]
			var a1: Vector3 = rows[i + 1][band[0]]
			var b0: Vector3 = rows[i][band[1]]
			var b1: Vector3 = rows[i + 1][band[1]]
			for v in [[a0, band[2]], [a1, band[2]], [b1, band[3]], [a0, band[2]], [b1, band[3]], [b0, band[3]]]:
				st.set_color(Color(1, 1, 1, v[1]))
				st.add_vertex(v[0])
	return st.commit()


## FIRST TIMES (SCRIPT_prewarm.gd): the crescent and its light, the flash where
## it lands, the charge's motes and glow, and every tool there is to hold (each
## first drawn the first time it is taken in hand), and the pictures of food.
func warm(stage: Node3D) -> void:
	if not _find_parts():
		return
	_ensure_hand()
	var at := stage.global_position
	var blast := _crescent()
	stage.add_child(blast)
	blast.global_transform = Transform3D(stage.global_basis.scaled(Vector3.ONE * 0.4), at + stage.global_basis.y * 0.4)
	var flash := OmniLight3D.new()
	flash.light_color = blast_color
	flash.light_energy = 2.0
	flash.omni_range = 6.0
	stage.add_child(flash)
	flash.global_position = at
	var i := 0
	for held_thing in [_multi, _berries, _motes]:
		var copy := (held_thing as Node3D).duplicate(0) as Node3D          # (as made, overrides and all)
		copy.visible = true
		stage.add_child(copy)
		copy.global_position = at + stage.global_basis.x * (float(i) - 2.0) * 0.35
		if copy is GPUParticles3D:
			(copy as GPUParticles3D).emitting = true
		i += 1
	for food in FOOD:
		_food_pictures.append(load(FOOD[food][1]))


## The pictures of what can be eaten, kept loaded (they are put in the hand by name).
var _food_pictures: Array = []


## The crescent the charged blade throws, not yet anywhere.
func _crescent() -> MeshInstance3D:
	var blast := MeshInstance3D.new()
	blast.mesh = _crescent_mesh()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(blast_color.r * 1.3, blast_color.g * 1.3, blast_color.b * 1.3, 1.0)
	mat.disable_fog = true
	blast.material_override = mat
	blast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp := OmniLight3D.new()
	lamp.light_color = blast_color
	lamp.light_energy = 2.5
	lamp.omni_range = 16.0
	blast.add_child(lamp)
	return blast


func _throw() -> void:
	var blast := _crescent()
	add_child(blast)
	# Along the look, canted with the cut (down and across).
	var forward := -_cam.global_basis.z
	blast.global_basis = _cam.global_basis * Basis(Vector3.FORWARD, deg_to_rad(_cant))
	blast.global_position = _cam.global_position + forward * 1.4 - _cam.global_basis.y * 0.15
	_blasts.append([blast, forward * blast_speed, blast_life])


func _fly_blasts(delta: float) -> void:
	if _blasts.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for i in range(_blasts.size() - 1, -1, -1):
		var b: Array = _blasts[i]
		var node: MeshInstance3D = b[0]
		var from := node.global_position
		var to: Vector3 = from + (b[1] as Vector3) * delta
		var q := PhysicsRayQueryParameters3D.create(from, to)
		if _explorer is CollisionObject3D:
			q.exclude = [(_explorer as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q) if space != null else {}
		b[2] = float(b[2]) - delta
		if not hit.is_empty() or float(b[2]) <= 0.0:
			# A cow in the beam's way is burst (SCRIPT_cow_slicing.gd).
			var slicing := get_node_or_null(^"../CowSlicing")
			if not hit.is_empty() and slicing != null:
				slicing.call(&"burst", hit["collider"], hit["position"], (b[1] as Vector3).normalized())
			_burst(hit.get("position", to), not hit.is_empty(), (b[1] as Vector3).normalized())
			node.queue_free()
			_blasts.remove_at(i)
			continue
		node.global_position = to
		# It widens as it goes and thins out at the end of its life.
		node.scale = Vector3.ONE * (1.0 + (blast_life - float(b[2])) * 0.55)
		(node.material_override as StandardMaterial3D).albedo_color.a = clampf(float(b[2]) / 0.5, 0.0, 1.0)


func _burst(at: Vector3, solid: bool, heading := Vector3.ZERO) -> void:
	if not solid:
		return
	var wood := get_node_or_null(^"../Woodcutting")
	if wood != null:
		wood.call(&"blast", at, heading)
	var flash := OmniLight3D.new()
	flash.light_color = blast_color
	flash.light_energy = 14.0
	flash.omni_range = 22.0
	add_child(flash)
	flash.global_position = at
	var out := create_tween()
	out.tween_property(flash, "light_energy", 0.0, 0.45)
	out.tween_callback(flash.queue_free)
