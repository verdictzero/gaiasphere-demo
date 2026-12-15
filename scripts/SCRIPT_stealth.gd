class_name Stealth
extends CanvasLayer

# THE STEALTH GAME'S THINGS (the user: "stealth puzzle with psychological
# horror, let's make it happen or at least set up the framework for such
# things"). The Watcher's side of it is SCRIPT_watchers.gd (heat, lures,
# covers, grudge, bearing); this is what the player has to play it with.
# Everything set down here is A PLACEHOLDER (an eight-sided stone, its own
# colour, with a tooltip), as the bedroll is.
#
#   DECOY          set down, it is HOT (a lure, Watchers.DECOY) for
#                  `decoy_days` days and then spent: the Watcher lingers by
#                  it and looks at it, and so not at you. Put it where you
#                  are not.
#   BOUGH SCREEN   set down, the heat within thirty metres of it shows for
#                  `screen_share` of itself (a cover): hide a building, or a
#                  clearing you have cut. More than one, more hidden.
#   DOWSING NEEDLE in the hand, it says where the Watcher is: how far, which
#                  way, how many lanes over. (A disturbed mind's needle lies:
#                  SCRIPT_delusions.gd.)
#
# AND LIGHT IS A LIABILITY. At night a light is a comfort (Vitals'
# `set_comfort(&"light")`: the torch a little, a lit pole near you more) and
# IS SEEN: the torch is a lure where you stand, and every lit pole is one
# where it stands. What keeps you sane is what gets you found.
#
# TO ADD A THING TO SET DOWN: a row in THINGS (and an item and a recipe in
# SCRIPT_inventory.gd), and in `_tend` what it does while it stands.

const THINGS := {
	"decoy": {"name": "DECOY", "color": Color(0.95, 0.5, 0.25), "does": "the watcher looks here"},
	"screen": {"name": "BOUGH SCREEN", "color": Color(0.3, 0.5, 0.28), "does": "hides what is done near it"},
}

@export var explorer_path: NodePath = ^"../Explorer"
@export var vitals_path: NodePath = ^"../Vitals"
@export var inventory_path: NodePath = ^"../Inventory"
@export var power_path: NodePath = ^"../Power"
@export var enviro_path: NodePath = ^"../Enviro"
@export var reach := 4.0
## Days a decoy burns, and what a screen leaves showing of the heat round it.
@export var decoy_days := 2.0
@export_range(0.0, 1.0) var screen_share := 0.5
## What a light at night is worth in comfort: the torch, and a lit pole
## within `pole_near` metres.
@export var torch_comfort := 0.2
@export var pole_comfort := 0.35
@export var pole_near := 25.0

## Each thing set down: {"kind", "node", "age" (seconds of the game)}.
var things: Array = []
var _explorer: Node3D
var _vitals: Node
var _bag: Inventory
var _words: Label
var _tend_in := 0.0
var _poles := 0
var _ids := 0
var _used_at := -1
static var _meshes := {}


func _ready() -> void:
	layer = 28
	add_to_group(&"usable")
	if _explorer == null:
		_explorer = get_node_or_null(explorer_path)
	if _vitals == null:
		_vitals = get_node_or_null(vitals_path)
	if _bag == null:
		_bag = get_node_or_null(inventory_path) as Inventory
	_words = Label.new()
	_words.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_words.add_theme_font_size_override(&"font_size", 22)
	_words.add_theme_color_override(&"font_color", Color(0.93, 0.95, 0.97, 0.85))
	_words.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_words.add_theme_constant_override(&"outline_size", 5)
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_words.offset_left = -500.0
	_words.offset_right = 500.0
	_words.offset_top = 124.0
	_words.offset_bottom = 154.0
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.visible = false
	add_child(_words)


## An eight-sided stone of `color`: the placeholder for anything not yet modelled.
static func stone(color: Color) -> Mesh:
	if _meshes.has(color):
		return _meshes[color]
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
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.25
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	_meshes[color] = st.commit()
	return _meshes[color]


## A thing of `kind` (THINGS) set down at `at`, a place on the ground.
func set_down(kind: String, at: Vector3) -> Node3D:
	var node := MeshInstance3D.new()
	node.name = kind.capitalize()
	node.mesh = stone(THINGS[kind]["color"])
	var stage := get_parent() if get_parent() != null else self
	stage.add_child(node)
	node.global_position = at + Vector3(0, 0.36, 0)
	_ids += 1
	things.append({"kind": kind, "node": node, "age": 0.0, "id": _ids})
	_tend_in = 0.0
	return node


## Taken up again (or spent): gone, and what it did undone.
func take_up(thing: Dictionary) -> void:
	things.erase(thing)
	var line := Watchers.the()
	if line != null:
		line.set_lure([&"thing", thing["id"]], null)
		line.set_cover([&"thing", thing["id"]], null)
	if is_instance_valid(thing["node"]):
		(thing["node"] as Node).queue_free()


## The thing looked at along `dir` from `from`, within reach; or {}.
func thing_on(from: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var nearest := reach
	for thing: Dictionary in things:
		if not is_instance_valid(thing["node"]):
			continue
		var to: Vector3 = (thing["node"] as Node3D).global_position - from
		var along := to.dot(dir)
		if along > 0.0 and along < nearest and (to - dir * along).length() < 0.5:
			nearest = along
			best = thing
	return best


## (The use button does nothing to these; but nothing is built over them.)
func can_use(from: Vector3, dir: Vector3) -> bool:
	return not thing_on(from, dir).is_empty()


func try_use(_from: Vector3, _dir: Vector3) -> bool:
	return false


func is_night() -> bool:
	return _vitals != null and _vitals.has_method(&"is_night") and bool(_vitals.call(&"is_night"))


## What the needle says of `b` (a Watchers.bearing), facing along `facing`.
static func needle_words(b: Dictionary, facing: Vector3) -> String:
	if b.is_empty() or not bool(b["out"]):
		return "THE NEEDLE HANGS STILL"
	var way: Vector3 = b["way"]
	var flat := Vector3(facing.x, 0.0, facing.z).normalized()
	var side := flat.cross(way).y
	var front := flat.dot(way)
	var where := "AHEAD" if front > 0.7 else ("BEHIND" if front < -0.7 else ("TO THE LEFT" if side > 0.0 else "TO THE RIGHT"))
	var lanes := absi(int(b["lanes"]))
	return "IT IS %d M %s   ·   %s" % [int(round(float(b["metres"]) / 10.0)) * 10, where, "ON YOUR LANE" if lanes == 0 else "%d LANE%s OVER" % [lanes, "" if lanes == 1 else "S"]]


## WHAT EVERYTHING DOES WHILE IT STANDS, and the lights: twice a second.
func _tend(delta: float) -> void:
	var line := Watchers.the()
	var enviro := get_node_or_null(enviro_path)
	var day := float(enviro.get("day_minutes")) * 60.0 if enviro != null and enviro.get("day_minutes") != null else 2160.0
	for thing: Dictionary in things.duplicate():
		thing["age"] = float(thing["age"]) + delta
		var at: Vector3 = (thing["node"] as Node3D).global_position
		match String(thing["kind"]):
			"decoy":
				if float(thing["age"]) > decoy_days * day:
					take_up(thing)           # (burnt out)
				elif line != null:
					line.set_lure([&"thing", thing["id"]], at, Watchers.DECOY)
			"screen":
				if line != null:
					line.set_cover([&"thing", thing["id"]], at, screen_share)
	# LIGHT: a comfort, and seen.
	var night := is_night()
	var comfort := 0.0
	var torch := night and _explorer != null and _explorer.has_method(&"torch_on") and bool(_explorer.call(&"torch_on"))
	if torch:
		comfort = torch_comfort
	var lit: Array = []
	var power := get_node_or_null(power_path)
	if night and power != null and power.has_method(&"lit_poles"):
		lit = power.call(&"lit_poles")
	for at: Vector3 in lit:
		if _explorer != null and at.distance_to(_explorer.global_position) < pole_near:
			comfort = maxf(comfort, pole_comfort)
	if _vitals != null and _vitals.has_method(&"set_comfort"):
		_vitals.call(&"set_comfort", &"light", comfort)
	if line != null:
		line.set_lure(&"torch", _explorer.global_position if torch else null, Watchers.TORCH)
		for i in maxi(_poles, lit.size()):
			line.set_lure([&"pole", i], lit[i] if i < lit.size() else null, Watchers.LAMP)
	_poles = lit.size()


func _process(delta: float) -> void:
	_tend_in -= delta
	if _tend_in <= 0.0:
		_tend(0.5 - _tend_in)
		_tend_in = 0.5
	_words.visible = false
	if _explorer == null or _bag == null:
		return
	if Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open:
		return
	if _explorer.get("asleep") == true:
		return
	var cam := _explorer.get("_cam") as Camera3D
	if cam == null:
		return
	# A thing looked at: what it is; the other button takes it up.
	var thing := thing_on(cam.global_position, -cam.global_basis.z)
	if not thing.is_empty():
		var row: Dictionary = THINGS[thing["kind"]]
		_words.text = "%s   ·   %s   ·   right click: take it up" % [row["name"], row["does"]]
		_words.visible = true
		if InputMap.has_action(&"wv_charge") and Input.is_action_just_pressed(&"wv_charge"):
			_bag.add(String(thing["kind"]), 1)
			take_up(thing)
		return
	var item := String(_bag.slots[_bag.selected][0]) if _bag.slots[_bag.selected] != null else ""
	if item == "needle":
		var line := Watchers.the()
		var truth := needle_words(line.bearing(_explorer.global_position) if line != null else {}, -cam.global_basis.z)
		_words.text = Delusions.say(truth, ["IT IS 40 M BEHIND   ·   ON YOUR LANE", "THE NEEDLE HANGS STILL", "IT IS 900 M AHEAD   ·   6 LANES OVER", "IT IS HERE"], 23)
		_words.visible = true
	elif THINGS.has(item):
		_words.text = "click: set the %s down" % String(THINGS[item]["name"]).to_lower()
		_words.visible = true
		if InputMap.has_action(&"wv_attack") and Input.is_action_just_pressed(&"wv_attack"):
			var ahead := -cam.global_basis.z
			ahead.y = 0.0
			var from := _explorer.global_position + ahead.normalized() * 1.6 + Vector3(0, 1.5, 0)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -5.0, 0))
			if _explorer is CollisionObject3D:
				q.exclude = [(_explorer as CollisionObject3D).get_rid()]
			var hit := _explorer.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and _bag.take_selected():
				set_down(item, hit["position"])
