class_name SignalEdge
extends Node

# THE EDGE OF THE WORLD IS THE EDGE OF THE SIGNAL (the user: "as the player gets
# toward the edge of the island, reduce the CRT quality like you're slowly
# de-tuning the channel to the point it is impossible to see, if you keep going
# you get the message ... YOU STOPPED EXISTING").
#
# How far past the island's shore the eye is, along its own bearing from the
# island's middle. The shore here is where the ground goes down under the
# cloud deck (the coast wobbles, so it is found for each bearing, once, by
# walking out along it), in the thick of the wood at the edge (Flora's RIM):
# from `from` metres inside the shore the
# channel starts to drift (CrtMenu.detune; the set comes on for it if it was
# switched off), and by `lost` metres out there is nothing but snow. Held there
# for `hold` seconds, the words come up over the snow, and a little after, the
# player is back at the start, and the picture comes back.
#
# DOWN INTO THE CLOUD, out at the edge (walked down through the wood and into
# it): the same, only quicker. (SCRIPT_explorer.gd's own "fell into the cloud
# sea" leaves it to this, `watching`.)

@export var world_path: NodePath = ^"../GaiaSphere"
@export var explorer_path: NodePath = ^"../Explorer"
@export var sea_path: NodePath = ^"../CloudSea"
## Metres from the shore (minus: inland) where the picture starts to go, and
## where it is gone.
@export var from := -30.0
@export var lost := 280.0
## Seconds with no picture before the words, and the words before the start.
@export var hold := 0.6
@export var said_for := 3.5
const WORDS := "YOU STOPPED EXISTING"
## There is an edge to the world here: the fall into the cloud is this one's.
static var watching := false

var _field: IslandField
var _sea_y := -30.0
var _world: Node
var _explorer: Node3D
var _shore := {}            # whole degrees of bearing -> metres from the middle to the shore
var _to := 0.0              # how far off the channel it should be
var _gone := 0.0            # seconds with no picture
var _saying := -1.0         # seconds the words have been up (-1: not up)
var _label: Label
var _layer: CanvasLayer
## (For tests.) How far past the shore the eye last was, metres.
var past := 0.0


func _ready() -> void:
	_world = get_node_or_null(world_path)
	_explorer = get_node_or_null(explorer_path) as Node3D
	if _world != null and _world.has_method(&"get_field"):
		_field = _world.call(&"get_field")
	var sea := get_node_or_null(sea_path)
	if sea != null and sea.has_method(&"surface_y"):
		_sea_y = float(sea.call(&"surface_y"))
	watching = _field != null
	_layer = CanvasLayer.new()
	_layer.layer = 240
	add_child(_layer)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text = WORDS
	_label.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_label.add_theme_font_size_override(&"font_size", 72)
	_label.add_theme_color_override(&"font_color", Color(1, 1, 1))
	_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override(&"outline_size", 10)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	_layer.add_child(_label)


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
	if _saying >= 0.0:
		_saying += dt
		CrtMenu.detune = 1.0
		# (The words flicker in the snow.)
		_label.modulate.a = 0.75 + 0.25 * sin(_saying * 40.0) if _saying > 0.2 else _saying / 0.2
		if _saying >= said_for:
			_saying = -1.0
			_label.visible = false
			_gone = 0.0
			_explorer.call(&"arrive")
		return
	var off: Vector3 = _world.call(&"origin_offset") if _world.has_method(&"origin_offset") else Vector3.ZERO
	past = past_shore(_explorer.global_position + off)
	_to = smoothstep(from, lost, past)
	# Down in the cloud (not in the cave, which goes under its level inside):
	# gone, the quicker.
	var sunk := _explorer.global_position.y < _sea_y - 4.0 and not Cave.inside
	if sunk:
		_to = 1.0
	# (Toward the edge at the rate it is gone; back the quicker.)
	CrtMenu.detune = move_toward(CrtMenu.detune, _to, dt * (1.6 if sunk else (0.8 if _to > CrtMenu.detune else 1.5)))
	_gone = _gone + dt if CrtMenu.detune >= 0.999 else 0.0
	if _gone >= hold:
		_saying = 0.0
		_label.visible = true
		_label.modulate.a = 0.0
