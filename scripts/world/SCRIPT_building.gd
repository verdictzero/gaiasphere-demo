class_name Building
extends Node3D

# BUILDING: the crafted pieces (SCRIPT_inventory.gd's crafting list) set down
# in the world, snapping to each other.
#
# Take a piece in hand from the hotbar and a ghost of it stands where you are
# looking: pale blue where it can go, red where it cannot. The use button sets
# it down and takes one from the stack; the turn key (X, the mouse wheel, the
# pad's right shoulder, TURN on a touchscreen) turns it. A swing of the axe at
# a piece takes it down again and gives it back.
#
# EVERYTHING SNAPS TO A GRID, and each building has its own. The first piece
# set down somewhere new goes exactly where you point, facing the way you face
# (the turn key swings it 15 degrees at a time), and lays out a grid of two-metre
# squares round itself; every piece put down near it after that belongs to the
# same grid. On that grid:
#
#   stairs               fill a square as a roof does: a flight from a floor to the
#                        storey above, climbing the way you face
#   foundation, steps    fill a square, sunk into the ground; a foundation's top
#                        is the building's ground floor, steps climb to it
#   floor, roof          fill a square at the foot of a storey (every 2 m up); a
#                        roof rises 45 degrees from the edge nearest you
#   wall, doorway, gable stand on the edge of a square nearest where you point,
#                        facing out of it; aim high on a wall to build on top
#   truss frame          (the user: "truss frames ... that you can attach walls to
#                        so players can arbitrarily place walls everywhere /
#                        anywhere") an open cube of beams filling a square and a
#                        storey: on any ground, flat or not, on top of another,
#                        or out sideways from one into the air. It carries the
#                        grid with it: walls, floors and roofs go on its edges
#                        and faces as they do anywhere else on the grid.
#
# Nothing has to rest on anything: there are no rules of support yet. What is
# built lasts as long as the run does. The ground under a foundation or steps
# is cleared of whatever grew there (Flora.clear_ground).

@export var explorer_path: NodePath = ^"../Explorer"
@export var inventory_path: NodePath = ^"../Inventory"
@export var hand_path: NodePath = ^"../SwordPlay"
## How far away a piece can be set down, metres.
@export var reach := 7.0
## A piece within this of where you point pulls the new one onto its grid.
@export var snap_range := 7.0
## How much of a new building's first foundation shows above the ground.
@export var proud := 0.35

const CELL := 2.0
const STOREY := 2.0
## How far the ground under a foundation may rise or fall across it, metres.
const FLAT_WITHIN := 0.55
## The least a surface's normal may point up for a part or a fire to stand on it
## (about fifteen degrees of slope).
const FLAT_NORMAL := 0.965
const KIT := "res://assets/build/"
## Each thing that can be built: how it sits on the grid, and the models it is drawn from.
const PIECES := {
	"foundation": {"sits": "square", "files": ["foundation/foundation_a", "foundation/foundation_b", "foundation/foundation_c"]},
	"steps": {"sits": "square", "files": ["foundation/steps_a", "foundation/steps_b"]},
	"floor": {"sits": "square", "files": ["plank_kit/floor_a", "plank_kit/floor_b", "plank_kit/floor_c"]},
	"roof": {"sits": "square", "files": ["plank_kit/roof_a", "plank_kit/roof_b", "plank_kit/roof_c", "plank_kit/roof_d"]},
	"stairs": {"sits": "square", "files": ["plank_kit/stairs_a", "plank_kit/stairs_b"]},
	# (No model of its own in the kit: beams made here, `_frame_mesh`.)
	"frame": {"sits": "square", "files": []},
	"wall": {"sits": "edge", "files": ["plank_kit/wall_a", "plank_kit/wall_b", "plank_kit/wall_c", "plank_kit/wall_d",
		"plank_kit/wall_e", "plank_kit/wall_f", "plank_kit/wall_g", "plank_kit/wall_h"]},
	"doorway": {"sits": "edge", "files": ["plank_kit/doorway_a", "plank_kit/doorway_b"]},
	"gable": {"sits": "edge", "files": ["plank_kit/gable_right_a", "plank_kit/gable_right_b"],
		"other_hand": ["plank_kit/gable_left_a", "plank_kit/gable_left_b"]},
}
## The four ways along the grid, in the order the turn key steps through them.
const WAYS := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]

var _explorer: Node3D
var _bag: Inventory
var _hand: Node
var _buildings: Array = []      # each {"frame": Transform3D, "slots": {key: the piece's node}}
var _turns := 0
var _ghost: Node3D
var _ghost_of := ""
var _ghost_ok: StandardMaterial3D
var _ghost_no: StandardMaterial3D
var _plan := {}
var _hint: Label


func _ready() -> void:
	_explorer = get_node_or_null(explorer_path)
	_bag = get_node_or_null(inventory_path) as Inventory
	_hand = get_node_or_null(hand_path)
	if not InputMap.has_action(&"wv_turn"):
		InputMap.add_action(&"wv_turn")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_X
		InputMap.action_add_event(&"wv_turn", key)
		for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = button
			InputMap.action_add_event(&"wv_turn", wheel)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_RIGHT_SHOULDER
		InputMap.action_add_event(&"wv_turn", pad)
	# (And the other way: the left shoulder, as the wheel turned down is.)
	if not InputMap.has_action(&"wv_turn_back"):
		InputMap.add_action(&"wv_turn_back")
		var back := InputEventJoypadButton.new()
		back.button_index = JOY_BUTTON_LEFT_SHOULDER
		InputMap.action_add_event(&"wv_turn_back", back)
	_ghost_ok = _ghost_material(Color(0.5, 0.85, 1.0, 0.42))
	_ghost_no = _ghost_material(Color(1.0, 0.25, 0.2, 0.42))
	add_to_group(Prewarm.GROUP)
	var layer := CanvasLayer.new()
	layer.layer = 29
	add_child(layer)
	_hint = Label.new()
	_hint.add_theme_font_override(&"font", load("res://branding/fonts/RobotoCondensed-Regular.ttf"))
	_hint.add_theme_font_size_override(&"font_size", 20)
	_hint.add_theme_color_override(&"font_color", Color(0.93, 0.95, 0.97, 0.85))
	_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_hint.add_theme_constant_override(&"outline_size", 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top = -182.0
	_hint.offset_bottom = -156.0
	_hint.offset_left = -400.0
	_hint.offset_right = 400.0
	_hint.visible = false
	layer.add_child(_hint)


## The first model of every piece, and the door, kept loaded from the start.
var _kept: Array = []


## FIRST TIMES (SCRIPT_prewarm.gd): one of every piece there is to build, read
## in from disk and drawn, small, and one of them as a ghost.
func warm(stage: Node3D) -> void:
	var files: Array = []
	for item in PIECES:
		if not (PIECES[item]["files"] as Array).is_empty():
			files.append(KIT + String(PIECES[item]["files"][0]) + "_lod0.glb")
	var truss := MeshInstance3D.new()
	truss.mesh = _frame_mesh()
	stage.add_child(truss)
	truss.global_transform = Transform3D(stage.global_basis.scaled(Vector3.ONE * 0.1), stage.global_position - stage.global_basis.y * 0.9)
	files.append(KIT + "plank_kit/door_a_lod0.glb")
	var i := 0
	for path in files:
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		_kept.append(scene)
		var piece: Node3D = scene.instantiate()
		stage.add_child(piece)
		piece.global_transform = Transform3D(stage.global_basis.scaled(Vector3.ONE * 0.1),
				stage.global_position + stage.global_basis.x * (float(i % 5) - 2.0) * 0.3 + stage.global_basis.y * (float(i / 5) * 0.3 - 0.6))
		if i == 0:
			_tint(piece, _ghost_ok)
		i += 1


static func _ghost_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# (Drawn after the water, which paints what is behind it over anything see-
	# through drawn before it: so a ghost under the water is still seen.)
	# (And after the screen-wide veil of being under water, MAT_underwater's 110,
	# which does the same: so a ghost is seen with the eye under the water too.)
	m.render_priority = 120
	return m


## The piece in hand, or "" if what is in hand is not for building.
func holding() -> String:
	if _bag == null or _bag.slots[_bag.selected] == null:
		return ""
	var id := String(_bag.slots[_bag.selected][0])
	return id if PIECES.has(id) else ""


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"wv_turn_back") and holding() != "" and not _menus():
		_turns -= 1
	elif event.is_action_pressed(&"wv_turn") and holding() != "" and not _menus():
		_turns += -1 if (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN) else 1


func _menus() -> bool:
	return Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open or UniTruck.driving


func _process(_delta: float) -> void:
	var item := holding()
	var cam := get_viewport().get_camera_3d()
	if item == "" or cam == null or _menus() or _explorer == null:
		if _ghost != null:
			_ghost.visible = false
		_hint.visible = false
		_plan = {}
		return
	if item != _ghost_of:
		_new_ghost(item)
	_plan = aim(item, cam.global_position, -cam.global_basis.z, _turns)
	# (NOTHING IS BUILT IN THE RING: SCRIPT_afterlife.gd.)
	if not _plan.is_empty() and Afterlife.sanctuary((_plan["at"] as Transform3D).origin):
		_plan["free"] = false
	_ghost.visible = not _plan.is_empty()
	_hint.visible = true
	_hint.text = "USE  set down      %s  turn      AXE  take down" % ("TURN" if DisplayServer.is_touchscreen_available() else "X / WHEEL")
	if _plan.is_empty():
		return
	_ghost.global_transform = _plan["at"]
	_tint(_ghost, _ghost_ok if bool(_plan["free"]) else _ghost_no)
	if item == "gable":
		_ghost.get_child(0).visible = not bool(_plan.get("other_hand", false))
		_ghost.get_child(1).visible = bool(_plan.get("other_hand", false))
	if not Input.is_action_just_pressed(&"wv_attack") or not bool(_plan["free"]):
		return
	if _hand != null and not bool(_hand.call(&"_mouse_ready")):
		return
	# A door in front of you is worked, not built over (SCRIPT_sword_play.gd).
	for thing in get_tree().get_nodes_in_group(&"usable"):
		if bool(thing.call(&"can_use", cam.global_position, -cam.global_basis.z)):
			return
	if Vitals.debug or _bag.take_selected():          # (in debug mode a piece is not used up)
		build(_plan)
		Watchers.disturb(Watchers.BUILT)
		Watchers.raise((_plan["at"] as Transform3D).origin)


func _new_ghost(item: String) -> void:
	if _ghost != null:
		_ghost.queue_free()
	_ghost_of = item
	_ghost = Node3D.new()
	_ghost.name = "Ghost"
	add_child(_ghost)
	if item == "frame":
		var truss := MeshInstance3D.new()
		truss.mesh = _frame_mesh()
		truss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ghost.add_child(truss)
		return
	var files: Array = [PIECES[item]["files"][0]]
	if PIECES[item].has("other_hand"):
		files.append(PIECES[item]["other_hand"][0])
	for file in files:
		_ghost.add_child((load(KIT + String(file) + "_lod0.glb") as PackedScene).instantiate())
	for mi in _ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _tint(node: Node, mat: Material) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat


# ------------------------------------------------------------------ where a piece would go

## Where `item` would go for someone at `from` looking along `dir`, having turned
## it `turns` times: {} if nowhere, else what `build` needs, with "at" (where the
## piece stands in the world) and "free" (whether it may be put there).
func aim(item: String, from: Vector3, dir: Vector3, turns := 0) -> Dictionary:
	dir = dir.normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	var point: Vector3 = hit["position"]
	# Which building's grid: that of the nearest piece standing near the point.
	var home := -1
	var nearest := snap_range
	for b in _buildings.size():
		for piece in (_buildings[b]["slots"] as Dictionary).values():
			var away := ((piece as Node3D).global_position - point).length()
			if away < nearest:
				nearest = away
				home = b
	var frame: Transform3D
	var quarter := turns
	if home >= 0:
		frame = _buildings[home]["frame"]
	else:
		# NEW GROUND: the piece goes where you point, facing as you face, and the
		# grid is laid out from it. (Here the turn key swings the whole grid.)
		var facing := snappedf(atan2(-dir.x, -dir.z), deg_to_rad(15.0)) + deg_to_rad(15.0) * float(turns)
		var basis := Basis(Vector3.UP, facing)
		var sunk: bool = item == "foundation" or item == "steps"
		# (A square is centred on the point; a wall stands on it, across your way.)
		var spot := Vector3(CELL * 0.5, 0, CELL - 0.01 if PIECES[item]["sits"] == "edge" else CELL * 0.5)
		frame = Transform3D(basis, point + Vector3(0, proud if sunk else 0.0, 0) - basis * spot)
		quarter = 0
	var inv := frame.affine_inverse()
	var plan := place(item, inv * point, inv.basis * dir, quarter)
	plan["building"] = home
	plan["frame"] = frame
	plan["at"] = frame * (plan["stands"] as Transform3D)
	plan["free"] = home < 0 or not (_buildings[home]["slots"] as Dictionary).has(plan["key"])
	# Not on top of whoever is building it.
	if plan["free"] and (item == "foundation" or item == "steps"):
		var me: Vector3 = (plan["at"] as Transform3D).affine_inverse() * _explorer.global_position
		if absf(me.x) < 1.35 and absf(me.z) < 1.35 and me.y > -0.5 and me.y < 3.0:
			plan["free"] = false
	# A FOUNDATION WANTS FLAT GROUND, or nearly: the ground under its four
	# corners and its middle within `FLAT_WITHIN` of one height. (One laid on
	# another, or well clear of the ground, is not asked.)
	if plan["free"] and item == "foundation":
		var world := get_node_or_null(^"../GaiaSphere")
		if world != null and world.has_method(&"height_at"):
			var stands: Transform3D = plan["at"]
			var low := INF
			var high := -INF
			for corner: Vector3 in [Vector3.ZERO, Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
				var h := float(world.call(&"height_at", stands * (corner * CELL * 0.5), stands.origin.y))
				low = minf(low, h)
				high = maxf(high, h)
			if high - low > FLAT_WITHIN and stands.origin.y - low < STOREY * 1.5:
				plan["free"] = false
				plan["steep"] = true
	return plan


## The grid's answer, in a building's own frame: where `item` goes when pointed
## at `p` (a point in that frame) by someone looking along `look`.
func place(item: String, p: Vector3, look: Vector3, turns: int) -> Dictionary:
	var flat := Vector3(look.x, 0, look.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3(0, 0, -1)
	# The way you face, to the nearest of the grid's four, and turned from there.
	var ahead := 0
	for w in 4:
		if (WAYS[w] as Vector3).dot(flat) > (WAYS[ahead] as Vector3).dot(flat):
			ahead = w
	var way: Vector3 = WAYS[posmod(ahead + turns, 4)]
	var facing := atan2(-way.x, -way.z)                    # the turn that takes a model's -z to `way`
	match item:
		"frame":
			# The square and the storey on YOUR SIDE of what you point at: on the
			# ground it stands there; pointed at the side of another it goes on
			# beside it, at its top on top of it. (It takes ground as it finds it:
			# its posts go into a slope, by up to half a storey.)
			var q := p - look * 0.08
			var cell := Vector2i(int(floor(q.x / CELL)), int(floor(q.z / CELL)))
			var level := int(floor((q.y + 0.5) / STOREY)) * int(STOREY)
			return {"item": item, "key": "X:%d:%d:%d" % [cell.x, cell.y, level],
				"stands": Transform3D(Basis.IDENTITY, Vector3((float(cell.x) + 0.5) * CELL, level, (float(cell.y) + 0.5) * CELL))}
		"foundation", "steps":
			# The square on your side of what you point at; its top level with the
			# floor above the ground there.
			var q := p - look * 0.06
			var cell := Vector2i(int(floor(q.x / CELL)), int(floor(q.z / CELL)))
			var top := int(ceil(p.y - 0.05))
			var mid := Vector3((float(cell.x) + 0.5) * CELL, 0, (float(cell.y) + 0.5) * CELL)
			if item == "foundation":
				return {"item": item, "key": "F:%d:%d:%d" % [cell.x, cell.y, top],
					"stands": Transform3D(Basis(Vector3.UP, facing), mid + Vector3(0, top - 1, 0))}
			return {"item": item, "key": "S:%d:%d:%d" % [cell.x, cell.y, top],
				"stands": Transform3D(Basis(Vector3.UP, facing), mid + Vector3(0, top - 1, 0))}
		"floor", "roof", "stairs":
			# The square beyond what you point at, at the foot of the nearest storey.
			var q := p + look * 0.12
			var cell := Vector2i(int(floor(q.x / CELL)), int(floor(q.z / CELL)))
			var level := int(round(p.y / STOREY)) * int(STOREY)
			var mid := Vector3((float(cell.x) + 0.5) * CELL, level, (float(cell.y) + 0.5) * CELL)
			if item == "floor":
				# (The model's foot is one edge of it, and it lies back from there.)
				return {"item": item, "key": "L:%d:%d:%d" % [cell.x, cell.y, level],
					"stands": Transform3D(Basis(Vector3.UP, facing), mid + Vector3(0, 0.02, 0) - way * (CELL * 0.5))}
			if item == "stairs":
				# (Its foot on the near edge, climbing the way you face to the next storey.)
				return {"item": item, "key": "T:%d:%d:%d" % [cell.x, cell.y, level],
					"stands": Transform3D(Basis(Vector3.UP, facing), mid - way * (CELL * 0.5))}
			return {"item": item, "key": "R:%d:%d:%d" % [cell.x, cell.y, level],
				"stands": Transform3D(Basis(Vector3.UP, facing), mid - way * (CELL * 0.5))}
	# A WALL, A DOORWAY, A GABLE: on the nearest edge of the square pointed into,
	# facing out of it. An odd turn faces it in; for a gable, turns also swap
	# which side its slope climbs to.
	var cell := Vector2i(int(floor(p.x / CELL)), int(floor(p.z / CELL)))
	var fx := p.x - float(cell.x) * CELL
	var fz := p.z - float(cell.y) * CELL
	var out := Vector3(-1, 0, 0)
	var least := fx
	if CELL - fx < least:
		least = CELL - fx
		out = Vector3(1, 0, 0)
	if fz < least:
		least = fz
		out = Vector3(0, 0, -1)
	if CELL - fz < least:
		out = Vector3(0, 0, 1)
	var level := int(floor((p.y + 0.9) / STOREY)) * int(STOREY)
	var mid := Vector3((float(cell.x) + 0.5) * CELL, level, (float(cell.y) + 0.5) * CELL) + out * (CELL * 0.5)
	# One piece to an edge, whichever way it faces: the edge is named by where it is.
	var key := "E:%d:%d:%d:%d" % [int(round(mid.x * 2.0)), int(round(mid.z * 2.0)), level, 0]
	var face := out if posmod(turns, 2) == 0 else -out
	return {"item": item, "key": key, "other_hand": posmod(turns, 4) >= 2,
		"stands": Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), mid)}


# ------------------------------------------------------------------ setting it down

## Set down what `aim` planned. Returns the piece.
func build(plan: Dictionary) -> Node3D:
	var b := int(plan["building"])
	if b < 0:
		_buildings.append({"frame": plan["frame"], "slots": {}})
		b = _buildings.size() - 1
	var item := String(plan["item"])
	var key := String(plan["key"])
	var at: Transform3D = plan["at"]
	var files: Array = PIECES[item]["other_hand"] if bool(plan.get("other_hand", false)) else PIECES[item]["files"]
	var file := String(files[absi(hash(key)) % files.size()]) if not files.is_empty() else ""        # the same piece in the same place, every time
	var piece: Node3D
	if item == "frame":
		piece = Node3D.new()
		var truss := MeshInstance3D.new()
		truss.mesh = _frame_mesh()
		piece.add_child(truss)
		var frame_body := StaticBody3D.new()
		piece.add_child(frame_body)
		_solid(item, frame_body, false)
	elif item == "doorway":
		var door := Door.new()
		door.variant = file.right(1)
		piece = door
	else:
		piece = Node3D.new()
		piece.add_child((load(KIT + file + "_lod0.glb") as PackedScene).instantiate())
		var body := StaticBody3D.new()
		piece.add_child(body)
		_solid(item, body, bool(plan.get("other_hand", false)))
	piece.name = "%s_%s" % [item, key.replace(":", "_")]
	piece.set_meta(&"build_item", item)
	piece.set_meta(&"build_key", key)
	piece.set_meta(&"build_in", b)
	piece.set_meta(&"build_other", bool(plan.get("other_hand", false)))
	add_child(piece)
	piece.global_transform = at
	(_buildings[b]["slots"] as Dictionary)[key] = piece
	if item == "foundation" or item == "steps":
		for grower in [get_node_or_null(^"../Flora"), get_node_or_null(^"../BerryBushes"), get_node_or_null(^"../Understory")]:
			if grower != null:
				grower.call(&"clear_ground", at, Vector2(1.3, 1.3))
	# It drops into place.
	var model := piece.get_child(0) as Node3D
	if model != null and item != "doorway":
		model.position.y = 0.12
		create_tween().tween_property(model, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return piece


## What stops you, for each kind of piece (in the piece's own frame).
func _solid(item: String, body: StaticBody3D, other_hand: bool) -> void:
	match item:
		"frame":
			# Its beams, and nothing between them: it is walked through.
			for beam: Array in FRAME_BEAMS:
				_box(body, beam[0], beam[1])
		"foundation":
			_box(body, Vector3(0, 0.5, 0), Vector3(2.0, 1.0, 2.0))
		"steps":
			# Climbed as a slope laid along the noses of the steps (a foot does not
			# take a 20 cm step), with the top one flat.
			_box(body, Vector3(0, 0.411, 0.355), Vector3(2.0, 0.2, 2.236), Vector3(0.4636, 0, 0))
			_box(body, Vector3(0, 0.5, -0.8), Vector3(2.0, 1.0, 0.4))
		"floor":
			_box(body, Vector3(0, 0.0, -1.0), Vector3(2.0, 0.1, 2.0))
		"roof":
			_box(body, Vector3(0, 1.0, -1.0), Vector3(2.0, 0.1, 2.83), Vector3(PI * 0.25, 0, 0))
		"stairs":
			# Climbed as a slope through the middle of the treads, the top one flat.
			_box(body, Vector3(0, 0.965, -0.895), Vector3(2.0, 0.1, 2.83), Vector3(PI * 0.25, 0, 0))
			# (The flat begins where the slope reaches its height: a lip there, even
			# of a hand's breadth, stops a foot coming up the slope dead.)
			_box(body, Vector3(0, 1.95, -1.93), Vector3(2.0, 0.1, 0.14))
		"wall":
			_box(body, Vector3(0, 1.0, 0.03), Vector3(2.0, 2.0, 0.12))
		"gable":
			# A wedge: the wall's thickness, under the slope.
			var high := -1.0 if other_hand else 1.0
			var shape := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for z in [-0.03, 0.09]:
				points.append(Vector3(-1, 0, z))
				points.append(Vector3(1, 0, z))
				points.append(Vector3(high, 2, z))
			shape.points = points
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)


## THE TRUSS FRAME'S BEAMS, in its own frame (its middle at the foot of its
## storey): [where the middle of each is, its size]. Four posts, the four beams
## round its foot and the four round its head, all inside the square by half
## their own thickness, so that a wall on its edge lies against them.
const BEAM := 0.14
static var FRAME_BEAMS: Array = _frame_beams()
static var _frame: ArrayMesh


static func _frame_beams() -> Array:
	var out: Array = []
	var edge := CELL * 0.5 - BEAM * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			out.append([Vector3(sx * edge, STOREY * 0.5, sz * edge), Vector3(BEAM, STOREY, BEAM)])
	for y: float in [BEAM * 0.5, STOREY - BEAM * 0.5]:
		for s: float in [-1.0, 1.0]:
			out.append([Vector3(0, y, s * edge), Vector3(CELL - BEAM * 2.0, BEAM, BEAM)])
			out.append([Vector3(s * edge, y, 0), Vector3(BEAM, BEAM, CELL - BEAM * 2.0)])
	return out


## WHERE THE KIT'S THREE LONG TIMBERS LIE ON ITS SHEET (plank_kit_basecolor):
## [u from, v from, u long, v deep], the grain running along u.
const TIMBER_STRIPS := [[0.012, 0.624, 0.468, 0.074], [0.012, 0.730, 0.468, 0.074], [0.498, 0.626, 0.452, 0.072]]
## How long a timber a whole strip is, metres.
const STRIP_LONG := 2.3

## The beams as one mesh, and a short brace across each top corner. EVERY ONE
## IS A TIMBER (the user: "make sure the textures on the frame timbers make
## sense / have ends where appropriate / grain follows long axes"): its four
## long faces wear a length of one of the kit's own timbers, the grain along
## it, and its two ends are end grain (rings and checks: `timber_end.png`).
static func _frame_mesh() -> ArrayMesh:
	if _frame != null:
		return _frame
	var sides := SurfaceTool.new()
	sides.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ends := SurfaceTool.new()
	ends.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts: Array = []
	for beam: Array in FRAME_BEAMS:
		parts.append([Transform3D(Basis.IDENTITY, beam[0]), beam[1]])
	# (The braces: from each post, a little down from its head, up to each beam it carries.)
	var edge := CELL * 0.5 - BEAM * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for along_x: bool in [true, false]:
				var inward := Vector3(-sx, 0, 0) if along_x else Vector3(0, 0, -sz)
				var mid := Vector3(sx * edge, STOREY - 0.3, sz * edge) + inward * 0.22
				var basis := Basis(Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0), (PI * 0.25) * (sx if along_x else -sz))
				parts.append([Transform3D(basis, mid), Vector3(BEAM * 0.7, 0.5, BEAM * 0.7)])
	for i in parts.size():
		_timber(sides, ends, parts[i][0], parts[i][1], i)
	var wood := StandardMaterial3D.new()
	var kit := load(KIT + "plank_kit/wall_a_lod0.glb") as PackedScene
	var from: Material = null
	if kit != null:
		var scene := kit.instantiate()
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			from = (mi as MeshInstance3D).get_active_material(0)
			break
		scene.free()
	if from is BaseMaterial3D:
		wood = (from as BaseMaterial3D).duplicate()
	else:
		wood.albedo_color = Color(0.5, 0.36, 0.22)
	var grain := StandardMaterial3D.new()
	grain.albedo_texture = load(KIT + "plank_kit/timber_end.png")
	grain.roughness = 0.95
	sides.generate_tangents()
	sides.set_material(wood)
	ends.set_material(grain)
	_frame = sides.commit()
	_frame = ends.commit(_frame)
	return _frame


## One timber, `size` in the frame of `at`: its longest side is its length.
static func _timber(sides: SurfaceTool, ends: SurfaceTool, at: Transform3D, size: Vector3, n: int) -> void:
	var axis := 0 if size.x >= size.y and size.x >= size.z else (1 if size.y >= size.z else 2)
	var along := Vector3.ZERO
	along[axis] = 1.0
	var a := Vector3.ZERO
	a[(axis + 1) % 3] = 1.0
	var b := Vector3.ZERO
	b[(axis + 2) % 3] = 1.0
	var long := size[axis]
	var half_a := size[(axis + 1) % 3] * 0.5
	var half_b := size[(axis + 2) % 3] * 0.5
	# THE FOUR LONG FACES: each a length of a strip, begun somewhere of its own
	# along it, so no two timbers (nor two faces of one) show the same knots.
	var faces := [[a, b, half_a, half_b], [-a, b, half_a, half_b], [b, a, half_b, half_a], [-b, a, half_b, half_a]]
	for k in 4:
		var out: Vector3 = faces[k][0]
		var across: Vector3 = faces[k][1]
		var strip: Array = TIMBER_STRIPS[(n + k) % TIMBER_STRIPS.size()]
		var u_long := float(strip[2]) * minf(long / STRIP_LONG, 1.0)
		var u_from := float(strip[0]) + (float(strip[2]) - u_long) * fposmod(float(n * 7 + k * 3) * 0.381966, 1.0)
		var quad: Array = []
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			quad.append([out * float(faces[k][2]) + along * (corner.x * long * 0.5) + across * (corner.y * float(faces[k][3])),
					Vector2(u_from + (corner.x * 0.5 + 0.5) * u_long, float(strip[1]) + (corner.y * 0.5 + 0.5) * float(strip[3]))])
		_quad(sides, at, quad, out)
	# ITS TWO ENDS: end grain, each a different turn of the picture.
	for side: float in [-1.0, 1.0]:
		var quad: Array = []
		var turn := float((n + int(side)) % 4) * PI * 0.5
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			quad.append([along * (side * long * 0.5) + a * (corner.x * half_a) + b * (corner.y * half_b),
					Vector2(0.5, 0.5) + (corner * 0.42).rotated(turn)])
		_quad(ends, at, quad, along * side)


## Four corners ([where, uv] each, in order round the face) as two triangles
## facing `out`.
static func _quad(st: SurfaceTool, at: Transform3D, quad: Array, out: Vector3) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	var p0: Vector3 = quad[0][0]
	# (The engine's front is clockwise: turned about if these come the other way.)
	if ((quad[1][0] as Vector3) - p0).cross((quad[2][0] as Vector3) - p0).dot(out) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i: int in order:
		st.set_normal((at.basis * out).normalized())
		st.set_uv(quad[i][1])
		st.add_vertex(at * (quad[i][0] as Vector3))


func _box(body: StaticBody3D, at: Vector3, size: Vector3, turn := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = at
	cs.rotation = turn
	body.add_child(cs)


## Set `item` down in building `b` by the grid's own reckoning (see `place`):
## what a hand does by pointing, done by saying where. Null if the place is taken.
func put(b: int, item: String, p: Vector3, look: Vector3, turns := 0) -> Node3D:
	var plan := place(item, p, look, turns)
	if (_buildings[b]["slots"] as Dictionary).has(plan["key"]):
		return null
	plan["building"] = b
	plan["frame"] = _buildings[b]["frame"]
	plan["at"] = (plan["frame"] as Transform3D) * (plan["stands"] as Transform3D)
	return build(plan)


# ------------------------------------------------------------------ kept and put back

## Everything built, for the save: each building's frame and its pieces (what,
## in which slot, where it stands, which hand).
## BLOWN UP (SCRIPT_afterlife.gd): the pieces within `radius` metres of `at`,
## all but `keep` of them by chance, which are left standing: a ruin. Where
## each one that went stood.
func wreck(at: Vector3, radius: float, keep := 0.3) -> Array:
	var gone := []
	for b: Dictionary in _buildings:
		var slots: Dictionary = b["slots"]
		for key: Variant in slots.keys():
			var piece := slots[key] as Node3D
			if piece == null or not is_instance_valid(piece):
				continue
			if Vector2(piece.global_position.x - at.x, piece.global_position.z - at.z).length() < radius and randf() >= keep:
				gone.append(piece.global_position)
				slots.erase(key)
				piece.queue_free()
	return gone


func saved() -> Array:
	var out: Array = []
	for b: Dictionary in _buildings:
		var pieces: Array = []
		for key: String in b["slots"]:
			var piece: Variant = b["slots"][key]
			if not is_instance_valid(piece):
				continue
			pieces.append({"item": String((piece as Node).get_meta(&"build_item")), "key": key,
				"at": (piece as Node3D).global_transform, "other_hand": bool((piece as Node).get_meta(&"build_other", false))})
		if not pieces.is_empty():
			out.append({"frame": b["frame"], "pieces": pieces})
	return out


## What stands is taken down (not into the bag) and `list` built in its place.
func restore(list: Array) -> void:
	for b: Dictionary in _buildings:
		for piece: Variant in (b["slots"] as Dictionary).values():
			if is_instance_valid(piece):
				(piece as Node).queue_free()
	_buildings.clear()
	for entry: Dictionary in list:
		_buildings.append({"frame": entry["frame"], "slots": {}})
		var b := _buildings.size() - 1
		for piece: Dictionary in entry["pieces"]:
			if not PIECES.has(String(piece["item"])):
				continue
			build({"building": b, "item": piece["item"], "key": piece["key"], "at": piece["at"],
				"other_hand": bool(piece.get("other_hand", false))})


# ------------------------------------------------------------------ taking it down

## A swing of the axe from `from` along `dir`: a built piece it lands on comes
## down and goes back in the bag. True if it met one.
func strike(from: Vector3, dir: Vector3, far := 3.2) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * far)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var node := hit["collider"] as Node
	while node != null and node != self and not node.has_meta(&"build_item"):
		node = node.get_parent()
	if node == null or node == self:
		return false
	var slots: Dictionary = _buildings[int(node.get_meta(&"build_in"))]["slots"]
	slots.erase(String(node.get_meta(&"build_key")))
	if _bag != null:
		_bag.add(String(node.get_meta(&"build_item")), 1)
	# (Taken down again, it is no longer something to look at.)
	Watchers.conceal(Watchers.BUILT)
	if node is Node3D:
		Watchers.raze((node as Node3D).global_position)
	node.queue_free()
	return true


## MOVE on a piece (SCRIPT_power.gd's `move_at`): it is taken down and put in
## the hand, its ghost where you look, to be set down again somewhere else.
## True if a piece was looked at.
func lift(from: Vector3, dir: Vector3, far := 7.0) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * far)
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var node := hit["collider"] as Node
	while node != null and node != self and not node.has_meta(&"build_item"):
		node = node.get_parent()
	if node == null or node == self or _bag == null:
		return false
	var item := String(node.get_meta(&"build_item"))
	if not strike(from, dir, far):
		return false
	# Into the hand: the hotbar slot that has it, else the one in hand swapped
	# with the bag's slot that has it.
	for i in Inventory.HOTBAR:
		if _bag.slots[i] != null and String(_bag.slots[i][0]) == item:
			_bag.selected = i
			return true
	for i in _bag.slots.size():
		if _bag.slots[i] != null and String(_bag.slots[i][0]) == item:
			var was: Variant = _bag.slots[_bag.selected]
			_bag.slots[_bag.selected] = _bag.slots[i]
			_bag.slots[i] = was
			return true
	return true
