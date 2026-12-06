class_name CargoBox
extends StaticBody3D

# THE CARGO BOX THE SHUTTLE DROPPED (the user: "drop one of these boxes in the
# trail the shuttle crash left, make it openable and lootable, have the
# multitool in it instead of the player already having it"). A crate lying in
# the gouge the shuttle ploughed, on the shore above the water, a lamp on it
# blinking so it is found. LOOKED AT AND USED, ITS LID OPENS; used again, THE
# MULTITOOL that lies in it on the cargo unit is in the bag.
#
# What is in it is not kept by itself: it holds the multitool for as long as
# the bag has none (so a saved game that has the tool finds the box empty).
# SCRIPT_sword_play.gd gives no tool at the start while there is a box
# (`GROUP`) to get it from.

const GROUP := &"tool_box"
const MODEL := "res://assets/univ/cargo_box.glb"
const TOOL := "res://assets/multitool/multitool.glb"
## The crate as it was modelled, metres: its size, and how far its foot is under its middle.
const MADE := Vector3(2.6, 2.1, 4.05)
const FOOT := 1.1

@export var bag_path: NodePath = ^"../Inventory"
## Its size against how it was made.
@export var size := 0.5
## How far off it can be worked, metres.
@export var reach := 3.6
## Where it lies (its foot), and which way it is turned.
var place := Vector3.ZERO
var yaw := 0.0
var open := false

var _bag: Inventory
var _lid: Node3D
var _tool: Node3D
var _lamp: OmniLight3D
var _prompt: Label
var _t := 0.0


func _ready() -> void:
	add_to_group(&"usable")
	add_to_group(GROUP)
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
	# THE MULTITOOL, lying along the cargo unit's top.
	_tool = Node3D.new()
	_tool.name = "Tool"
	var tool: Node3D = (load(TOOL) as PackedScene).instantiate()
	tool.scale = Vector3.ONE * SwordPlay.MULTI_SCALE
	_tool.add_child(tool)
	_tool.rotation = Vector3(deg_to_rad(90.0), 0.0, deg_to_rad(8.0))
	_tool.position = Vector3(0.0, (FOOT + 0.98) * size + 0.02, -0.35)
	add_child(_tool)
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


## Is the multitool still in it? (For as long as the bag has none.)
func holds_tool() -> bool:
	return _bag != null and _bag.count_of("multitool") == 0


func _process(delta: float) -> void:
	_t += delta
	var full := holds_tool()
	_tool.visible = full
	# (Two quick blinks and a rest while there is something in it; a dim glow after.)
	var beat := fmod(_t, 1.6)
	_lamp.light_energy = (2.2 if beat < 0.12 or (beat > 0.28 and beat < 0.4) else 0.15) if full else 0.1
	var cam := get_viewport().get_camera_3d()
	var shown := cam != null and can_use(cam.global_position, -cam.global_basis.z) and not Inventory.menu_open and not TitleMenu.menu_open
	_prompt.visible = shown
	if shown:
		_prompt.text = use_label()


## Looked at from near enough, with something to do to it.
func can_use(from: Vector3, dir: Vector3) -> bool:
	if open and not holds_tool():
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
	return "TAKE THE MULTITOOL" if open else "OPEN THE CARGO BOX"


func try_use(from: Vector3, dir: Vector3) -> bool:
	if not can_use(from, dir):
		return false
	if not open:
		open = true
		if _lid != null:
			# (Its lid is modelled shut, a quarter turn about its hinge: thrown back past upright.)
			var swing := create_tween()
			swing.tween_property(_lid, "rotation:z", deg_to_rad(14.0), 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return true
	if _bag.add("multitool", 1) > 0:
		return false
	return true
