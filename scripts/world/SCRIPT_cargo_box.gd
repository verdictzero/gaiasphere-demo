class_name CargoBox
extends StaticBody3D

# THE CARGO BOX THE SHUTTLE DROPPED (the user: "drop one of these boxes in the
# trail the shuttle crash left, make it openable and lootable, have the
# multitool in it instead of the player already having it"). A crate lying in
# the gouge the shuttle ploughed, on the shore above the water, a lamp on it
# blinking so it is found. LOOKED AT AND USED, ITS LID OPENS AND THE LOOT
# TRANSFER SCREEN COMES UP (the user: "the multi tool / loot should be in a n
# inventory loot transfer screen, it should never be shown in the box"): the
# box's own slots over the bag's (Inventory.open_loot), THE MULTITOOL in the
# first of them. Nothing of what it holds is shown in the box itself. It stays
# a box: things can be put in it as well as taken out.
#
# AND IT CAN BE TAKEN AWAY (the user: "make the found cargo containers
# 'mine-able' / re-usable by the player, takeing up one inventory slot"): struck
# with the other button, once it has been emptied (only an empty chest is
# moved), the box itself goes to the bag, as ONE THING IN ONE SLOT (the power
# kit's "univ_cargo": set down again anywhere, it is a box to keep things in).
# If the bag has not the room for all of that, the box stays where it lies with
# what is left. Once taken it is gone from where it fell, and stays gone
# (`taken`, kept with the game).
#
# SCRIPT_sword_play.gd gives no tool at the start while there is a box
# (`GROUP`) to get it from. What it holds is saved with the game
# (SCRIPT_title_menu.gd: `saved`, `restore`); a save from before it, which has
# the tool already, finds it empty.

const GROUP := &"tool_box"
const MODEL := "res://assets/univ/cargo_box.glb"
## How many slots it has (one row of the loot screen).
const HOLDS := 9
## What it is in the bag once taken up (SCRIPT_power.gd's kind of the same name).
const AS_ITEM := "univ_cargo"
## The crate as it was modelled, metres: its size, and how far its foot is under its middle.
const MADE := Vector3(2.6, 2.1, 4.05)
const FOOT := 1.1

@export var bag_path: NodePath = ^"../Inventory"
## Its size against how it was made.
## (The user: "make the cargo crate 1/2 as large": a quarter, from a half.)
@export var size := 0.25
## How far off it can be worked, metres.
@export var reach := 3.6
## Where it lies (its foot), and which way it is turned.
var place := Vector3.ZERO
var yaw := 0.0
var open := false
## It has been opened once (its lamp no longer calls to be found).
var found := false
var _up := false             # its loot screen is up
## Knocked loose and carried off: nothing lies here any more.
var taken := false
## What it holds: slots as the bag's are, each null or [id, count].
var slots: Array = []

var _bag: Inventory
var _lid: Node3D
var _lamp: OmniLight3D
var _prompt: Label
var _t := 0.0


func _ready() -> void:
	add_to_group(&"usable")
	add_to_group(GROUP)
	_fill()
	_bag = get_node_or_null(bag_path) as Inventory
	global_transform = Transform3D(Basis(Vector3.UP, yaw), place)
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	model.scale = Vector3.ONE * size
	model.position = Vector3(0, FOOT * size, 0)
	add_child(model)
	_lid = model.find_child("box_lid", true, false) as Node3D
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = MADE * size
	shape.shape = box
	shape.position = Vector3(0, MADE.y * size * 0.5, 0)
	add_child(shape)
	# A lamp on it, blinking: it is found by that.
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(0.55, 1.0, 0.3)
	_lamp.omni_range = 9.0
	_lamp.position = Vector3(0, MADE.y * size + 0.5, 0)
	_lamp.distance_fade_enabled = true
	_lamp.distance_fade_begin = 140.0
	_lamp.distance_fade_length = 30.0
	add_child(_lamp)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_prompt = Label.new()
	_prompt.anchor_left = 0.0
	_prompt.anchor_right = 1.0
	_prompt.anchor_top = 0.7
	_prompt.anchor_bottom = 0.74
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_prompt.add_theme_font_size_override(&"font_size", 24)
	_prompt.add_theme_color_override(&"font_color", Color(0.8, 0.95, 1.0))
	_prompt.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	_prompt.add_theme_constant_override(&"outline_size", 6)
	_prompt.visible = false
	layer.add_child(_prompt)


## As it fell from the shuttle: the multitool, and nothing else.
func _fill() -> void:
	slots = []
	slots.resize(HOLDS)
	slots[0] = ["multitool", 1]


## Is there anything in it?
func has_loot() -> bool:
	for stack: Variant in slots:
		if stack != null:
			return true
	return false


## Its lid, thrown back (over a moment, or at once).
func _swing(at_once := false) -> void:
	if _lid == null:
		return
	# (Modelled shut, a quarter turn about its hinge: thrown back past upright.)
	var to := deg_to_rad(14.0) if open else deg_to_rad(-90.0)
	if at_once:
		_lid.rotation.z = to
	elif open:
		create_tween().tween_property(_lid, "rotation:z", to, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		create_tween().tween_property(_lid, "rotation:z", to, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _process(delta: float) -> void:
	if taken:
		return
	_t += delta
	# (Two quick blinks and a rest until it has been opened; a dim glow after.)
	var beat := fmod(_t, 1.6)
	# SHUT AGAIN WHEN ITS SCREEN IS (the user: "animate chests open and closed").
	if _up and not Inventory.looting:
		_up = false
		open = false
		_swing()
	_lamp.light_energy = 0.1 if found else (2.2 if beat < 0.12 or (beat > 0.28 and beat < 0.4) else 0.15)
	var cam := get_viewport().get_camera_3d()
	var shown := cam != null and can_use(cam.global_position, -cam.global_basis.z) and not Inventory.menu_open and not TitleMenu.menu_open
	_prompt.visible = shown
	if shown:
		_prompt.text = use_label() if has_loot() else "%s   ·   %s: PICK UP" % [use_label(), Power.other_button()]


## Looked at from near enough.
func can_use(from: Vector3, dir: Vector3) -> bool:
	if taken:
		return false
	var mid := global_position + Vector3(0, MADE.y * size * 0.6, 0)
	var to := mid - from
	var far := to.length()
	if far > reach + MADE.z * size * 0.5:
		return false
	# (The ray passes within the crate's own girth of its middle.)
	var along := to.dot(dir)
	return along > 0.0 and (to - dir * along).length() < MADE.z * size * 0.55


func use_label() -> String:
	return "OPEN THE CARGO BOX"


## Used: the lid goes back (the first time), and the loot screen comes up. (A
## moment later, and not within this click: the click that opened it is not
## also a click on the screen.)
func try_use(from: Vector3, dir: Vector3) -> bool:
	if not can_use(from, dir) or _bag == null or Inventory.menu_open:
		return false
	var wait := 0.05
	if not open:
		open = true
		found = true
		_swing()
		wait = 0.45
	get_tree().create_timer(wait).timeout.connect(show_loot)
	return true


## The loot transfer screen, with what this holds over the bag.
func show_loot() -> void:
	if _bag != null and not Inventory.menu_open and not TitleMenu.menu_open:
		_bag.open_loot("CARGO BOX", slots)
		_up = true
	elif open:
		open = false
		_swing()


## STRUCK WITH THE HAMMER (or the other button on it: Power.take_chest): taken
## up, IF IT IS EMPTY (the user: "chests should only be able to be moved when
## empty") and the bag has a slot for it. True if the blow was on it, whether
## or not it was taken.
func strike(from: Vector3, dir: Vector3) -> bool:
	if taken or _bag == null or not can_use(from, dir):
		return false
	if has_loot() or int(_bag.add(AS_ITEM, 1)) > 0:
		return true
	MechDebris.burst(get_parent(), global_position + Vector3(0, MADE.y * size * 0.5, 0), 10, 4.0)
	Fx.spawn(get_parent(), "dust_cloud", global_position + Vector3(0, 0.2, 0), 1.6)
	_take_away()
	return true


## Gone from where it lay: not seen, not solid, not to be used.
func _take_away() -> void:
	taken = true
	visible = false
	_lamp.visible = false
	_prompt.visible = false
	remove_from_group(&"usable")
	for shape: CollisionShape3D in find_children("*", "CollisionShape3D", true, false):
		shape.set_deferred(&"disabled", true)


# ------------------------------------------------------------------ kept with the game

func saved() -> Dictionary:
	return {"slots": slots.duplicate(true), "open": found, "taken": taken}


## As it was saved. A save from before it kept anything (`data` empty): the
## multitool is in it unless the bag already has one, and then it is empty and open.
func restore(data: Dictionary) -> void:
	if bool(data.get("taken", false)):
		slots = []
		slots.resize(HOLDS)
		_take_away()
		return
	if data.has("slots"):
		slots = (data["slots"] as Array).duplicate(true)
		slots.resize(HOLDS)
		for i in HOLDS:
			if slots[i] != null and not Inventory.ITEMS.has(String(slots[i][0])):
				slots[i] = null
		found = bool(data.get("open", false))
	else:
		_fill()
		found = _bag != null and _bag.count_of("multitool") > 0
		if found:
			slots[0] = null
	# (Found or not, it lies shut: its lid is back only while its screen is up.)
	open = false
	_up = false
	_swing(true)
