class_name Drops
extends Node3D

# THINGS PUT DOWN (the user: "give the player the ability to drop items"). What
# is in the hand is dropped with DROP (Z, DROP on a touch screen): one of it, or
# the whole stack with run held. It lies on the ground a pace in front of you as
# its own picture, turned to the eye; more of the same dropped on it joins it.
# WITH THE BAG OPEN it is done from the bag (SCRIPT_inventory.gd: a stack's
# little menu, Z or Y on a slot, a stack dragged or clicked out of the bag),
# which calls `drop` here.
# LOOKED AT FROM NEAR AND USED, it is back in the bag (as much as there is room
# for). What lies about is kept in a save (`saved`, `restore`).

@export var world_path: NodePath
@export var explorer_path: NodePath
@export var inventory_path: NodePath
## How far in front it lands, how big its picture is, from how far it is picked
## up, and how near the look must pass it: metres.
@export var ahead := 1.2
@export var size := 0.4
@export var reach := 3.5
@export var near := 0.35
## Dropped this near a pile of the same, it joins the pile.
@export var join := 0.7

## Each pile: {"id", "count", "at" (in the world), "shown" (its Sprite3D)}.
var piles: Array[Dictionary] = []

var _world: Node
var _explorer: Node3D
var _bag: Inventory
var _looked := -1


func _ready() -> void:
	_world = get_node_or_null(world_path)
	_explorer = get_node_or_null(explorer_path) as Node3D
	_bag = get_node_or_null(inventory_path) as Inventory
	add_to_group(&"usable")
	if not InputMap.has_action(&"wv_drop"):
		InputMap.add_action(&"wv_drop")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_Z
		InputMap.action_add_event(&"wv_drop", key)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"wv_drop") or event.is_echo():
		return
	if Inventory.menu_open or TitleMenu.menu_open or UniTruck.driving or _explorer == null:
		return
	drop_selected(in_front(), Input.is_action_pressed(&"wv_run"))


## A pace in front of the player, the way they look.
func in_front() -> Vector3:
	if _explorer == null:
		return global_position
	var cam := get_viewport().get_camera_3d()
	var forward := -(cam.global_basis.z if cam != null else _explorer.global_basis.z)
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = -_explorer.global_basis.z
	return _explorer.global_position + forward.normalized() * ahead


## `count` of a thing, out of the bag's own hands, lies in front of the player.
func drop(id: String, count: int) -> void:
	put(id, count, in_front())


## What is in the hand is put down at `at` (one, or all of the stack): how many were.
func drop_selected(at: Vector3, all := false) -> int:
	if _bag == null or _bag.slots[_bag.selected] == null:
		return 0
	var id := String(_bag.slots[_bag.selected][0])
	var n := int(_bag.slots[_bag.selected][1]) if all else 1
	var done := 0
	for i in n:
		if _bag.take_selected():
			done += 1
	if done > 0:
		put(id, done, at)
	return done


## `count` of a thing lies at `at` (set on the ground there).
func put(id: String, count: int, at: Vector3) -> void:
	if count <= 0 or not Inventory.ITEMS.has(id):
		return
	if _world != null and _world.has_method(&"height_at"):
		at.y = float(_world.call(&"height_at", at, at.y))
	for pile in piles:
		if pile["id"] == id and (pile["at"] as Vector3).distance_to(at) < join:
			pile["count"] = int(pile["count"]) + count
			return
	var shown := Sprite3D.new()
	shown.texture = load(Inventory.ITEMS[id]["icon"])
	shown.pixel_size = size / float(maxi(shown.texture.get_width(), 1))
	shown.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	shown.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	shown.shaded = false
	add_child(shown)
	shown.global_position = at + Vector3.UP * size * 0.5
	piles.append({"id": id, "count": count, "at": at, "shown": shown})


## Which pile is looked at from near enough (its place in `piles`), or -1.
func pile_at(from: Vector3, dir: Vector3) -> int:
	dir = dir.normalized()
	var best := -1
	var best_d := near
	for i in piles.size():
		var at: Vector3 = piles[i]["at"] + Vector3.UP * size * 0.5
		var t := (at - from).dot(dir)
		if t < 0.0 or t > reach:
			continue
		var d := at.distance_to(from + dir * t)
		if d < best_d:
			best_d = d
			best = i
	return best


func can_use(from: Vector3, dir: Vector3) -> bool:
	_looked = pile_at(from, dir)
	return _looked >= 0


func use_label() -> String:
	if _looked < 0 or _looked >= piles.size():
		return "PICK UP"
	var pile := piles[_looked]
	var name := String(Inventory.ITEMS[pile["id"]]["name"]).to_upper()
	return "PICK UP %s" % name if int(pile["count"]) == 1 else "PICK UP %d %s" % [int(pile["count"]), name]


func try_use(from: Vector3, dir: Vector3) -> bool:
	if _bag == null or Inventory.menu_open:
		return false
	var i := pile_at(from, dir)
	if i < 0:
		return false
	var pile := piles[i]
	var left := int(_bag.add(String(pile["id"]), int(pile["count"])))
	if left >= int(pile["count"]):
		return false
	if left <= 0:
		(pile["shown"] as Node).queue_free()
		piles.remove_at(i)
	else:
		pile["count"] = left
	return true


func saved() -> Array:
	var rows := []
	for pile in piles:
		rows.append([pile["id"], pile["count"], pile["at"]])
	return rows


func restore(rows: Variant) -> void:
	for pile in piles:
		(pile["shown"] as Node).queue_free()
	piles.clear()
	if not (rows is Array):
		return
	for row: Variant in rows:
		if row is Array and (row as Array).size() >= 3 and row[2] is Vector3:
			var at: Vector3 = row[2]
			var y := at.y
			put(String(row[0]), int(row[1]), at)
			# (Where it was, not where the ground is thought to be before it is made.)
			if not piles.is_empty() and piles[-1]["id"] == String(row[0]):
				piles[-1]["at"] = Vector3(at.x, y, at.z)
				(piles[-1]["shown"] as Node3D).global_position = Vector3(at.x, y + size * 0.5, at.z)
