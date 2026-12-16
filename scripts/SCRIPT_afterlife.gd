class_name Afterlife
extends Node

# DYING, AND COMING BACK (the user: "i want the player to respawn in the
# center of the island in the obelisk ring. i want this to be rogue light.
# like, you keep your inventory or something, you keep your R&D tree, but
# stuff gets blown up"). Death costs the island's memory of you being safe,
# not what you know. Vitals calls `died` as it brings the player back.
#
#   YOU WAKE IN THE RING   in the middle of the henge (SCRIPT_obelisks.gd), at
#                          first light: a whole day to put things right.
#   WHAT YOU HELD, YOU KEEP   the hotbar (the bag's first row). What is known
#                          is kept: recipes, and research when there is any.
#   THE REST LIES WHERE YOU FELL   the bag's other rows, in a heap (REMAINS, a
#                          placeholder octahedron: look at it and use it for
#                          the loot screen). The spot is hot: you were seen there.
#   WHAT GOT YOU KILLED IS BLOWN UP   the site the Watcher is most concerned
#                          about (SCRIPT_watchers.gd's `concern`), or with no
#                          concern anywhere, the one nearest where you fell:
#                          most of its pieces and all of its machines are
#                          gone, `ruin_share` of the pieces left standing as
#                          a ruin. Other sites are untouched.
#   THE WATCHER REMEMBERS  its grudge is the greater by `death_grudge`, and
#                          its heat and concern are as they were.
#   AND SO DO YOU          psychosis comes back at a floor that rises with
#                          every death (`haunt_per_death`, up to `haunt_most`).
#
# THE RING IS SAFE, AND NOT TO BE LIVED IN: within `sanctuary_radius` of its
# middle the Watcher does not see the player (SCRIPT_watcher.gd's `_sees`), and
# nothing can be built and no one can sleep (SCRIPT_building.gd, SCRIPT_sleep.gd).

const GROUP := &"usable"

@export var explorer_path: NodePath = ^"../Explorer"
@export var vitals_path: NodePath = ^"../Vitals"
@export var bag_path: NodePath = ^"../Inventory"
@export var world_path: NodePath = ^"../GaiaSphere"
@export var enviro_path: NodePath = ^"../Enviro"
@export var building_path: NodePath = ^"../Building"
@export var power_path: NodePath = ^"../Power"
## How far from the ring's middle is safe, metres (the stones stand at 15.5).
@export var sanctuary_radius := 20.0
## How far from the middle the player wakes (the sword's stone is in the middle).
@export var wakes_off := 5.0
## The hour they wake at: first light.
@export var wakes_at := 6.5
## How far round a site's middle is blown up, and the share of its pieces left standing.
@export var blast := 60.0
@export_range(0.0, 1.0) var ruin_share := 0.3
@export var death_grudge := 1.0
@export var haunt_per_death := 5.0
@export var haunt_most := 40.0
## How far off the remains can be worked, metres.
@export var reach := 4.0

signal came_back(deaths: int)

var deaths := 0
## What lies where the player fell: each {"node", "slots"}.
var remains: Array = []
## What the last death blew up, for the screen and a test: pieces, machines.
var last_wreck := Vector2i.ZERO
var _explorer: Node3D
var _vitals: Node
var _bag: Node
var _world: Node
var _tidy_in := 0.0
var _rng := RandomNumberGenerator.new()
static var _the: Afterlife


func _ready() -> void:
	_the = self
	add_to_group(GROUP)
	_rng.randomize()
	if _explorer == null:
		_explorer = get_node_or_null(explorer_path)
	if _vitals == null:
		_vitals = get_node_or_null(vitals_path)
	if _bag == null:
		_bag = get_node_or_null(bag_path)
	if _world == null:
		_world = get_node_or_null(world_path)


func _exit_tree() -> void:
	if _the == self:
		_the = null


## The middle of the ring, in the world, on the ground; or nothing with no island.
func ring() -> Variant:
	if _world == null or not _world.has_method(&"get_field"):
		return null
	var field: IslandField = _world.call(&"get_field")
	if field == null:
		return null
	var mid := SwordStone.site(field)
	var off: Vector3 = _world.call(&"origin_offset") if _world.has_method(&"origin_offset") else Vector3.ZERO
	var at := Vector3(mid.x - off.x, 0.0, mid.y - off.z)
	if _world.has_method(&"height_at"):
		at.y = float(_world.call(&"height_at", at, 0.0))
	return at


## Is `at` (in the world) inside the ring's safety?
static func sanctuary(at: Vector3) -> bool:
	if _the == null or not is_instance_valid(_the):
		return false
	var mid: Variant = _the.ring()
	return mid is Vector3 and Vector2(at.x - mid.x, at.z - mid.z).length() < _the.sanctuary_radius


## THE PLAYER HAS DIED at `at`, and is being brought back: all of the above.
func died(at: Vector3) -> void:
	deaths += 1
	_drop(at)
	_wreck(at)
	var line := Watchers.the()
	if line != null:
		line.grudge += death_grudge
	if _vitals != null:
		_vitals.set("psychosis", minf(float(deaths) * haunt_per_death, haunt_most))
		_vitals.set("fatigue", minf(float(_vitals.get("fatigue")) if _vitals.get("fatigue") != null else 0.0, 20.0))
	var enviro := get_node_or_null(enviro_path) if is_inside_tree() else null
	if enviro != null and enviro.get("hour") != null:
		enviro.set("hour", wakes_at)
	var mid: Variant = ring()
	if mid is Vector3 and _explorer != null:
		var a := _rng.randf() * TAU
		var stand := (mid as Vector3) + Vector3(cos(a), 0.0, sin(a)) * wakes_off
		if _world.has_method(&"height_at"):
			stand.y = float(_world.call(&"height_at", stand, stand.y))
		_explorer.global_position = stand + Vector3.UP * 0.3
		if _explorer.get("velocity") != null:
			_explorer.set("velocity", Vector3.ZERO)
		if _explorer.has_method(&"_face"):
			_explorer.call(&"_face", (mid as Vector3) - stand)
	came_back.emit(deaths)


## The bag's rows below the hotbar, left in a heap at `at`.
func _drop(at: Vector3) -> void:
	if _bag == null or not (_bag.get("slots") is Array):
		return
	var slots: Array = _bag.get("slots")
	var heap := []
	for i in range(Inventory.HOTBAR, slots.size()):
		if slots[i] != null:
			heap.append(slots[i])
			slots[i] = null
	if heap.is_empty():
		return
	# (A whole number of rows for the loot screen.)
	while heap.size() % 9 != 0:
		heap.append(null)
	lay(at, heap)


## A heap of `slots` at `at`.
func lay(at: Vector3, slots: Array) -> Node3D:
	var node := MeshInstance3D.new()
	node.name = "Remains"
	node.mesh = Stealth.stone(Color(0.85, 0.82, 0.74))
	var stage := get_parent() if get_parent() != null else self
	stage.add_child(node)
	node.global_position = at + Vector3(0, 0.45, 0)
	remains.append({"node": node, "slots": slots})
	return node


## WHAT GOT THEM KILLED: the site of most concern (or the nearest to `at`).
func _wreck(at: Vector3) -> void:
	last_wreck = Vector2i.ZERO
	var line := Watchers.the()
	if line == null:
		return
	var worst := {}
	var most := 0.0
	for site: Dictionary in line.sites():
		if line.concern_of(site["sq"]) > most:
			most = line.concern_of(site["sq"])
			worst = site
	if worst.is_empty():
		var nearest := INF
		for site: Dictionary in line.sites():
			var far := (site["at"] as Vector2).distance_to(line.field_of(at))
			if far < nearest:
				nearest = far
				worst = site
	if worst.is_empty():
		return
	var off := line.field_of(Vector3.ZERO)
	var mid := Vector3((worst["at"] as Vector2).x - off.x, at.y, (worst["at"] as Vector2).y - off.y)
	var sq: Vector2i = worst["sq"]
	var pieces := 0
	var machines := 0
	var building := get_node_or_null(building_path) if is_inside_tree() else null
	if building != null and building.has_method(&"wreck"):
		for where: Vector3 in building.call(&"wreck", mid, blast, ruin_share):
			Watchers.raze(where)
			pieces += 1
	var power := get_node_or_null(power_path) if is_inside_tree() else null
	if power != null and power.get("devices") is Array and power.has_method(&"remove"):
		for dev: Variant in (power.get("devices") as Array).duplicate():
			var node := dev.get("node") as Node3D
			if node != null and Vector2(node.global_position.x - mid.x, node.global_position.z - mid.z).length() < blast:
				Watchers.raze(node.global_position)
				power.call(&"remove", dev)
				machines += 1
	# (It has dealt with the place: half its concern for it is spent.)
	if line.concern.has(sq):
		line.concern[sq] = line.concern_of(sq) * 0.5
	last_wreck = Vector2i(pieces, machines)
	if pieces + machines > 0 and is_inside_tree():
		Fx.spawn(get_parent(), "explosion_sparks", mid + Vector3(0, 2.0, 0), 6.0)
		Fx.spawn(get_parent(), "smoke_puff", mid + Vector3(0, 3.0, 0), 8.0)


## The heap looked at from `from` along `dir`, or nothing.
func heap_on(from: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var nearest := reach
	for heap: Dictionary in remains:
		if not is_instance_valid(heap["node"]):
			continue
		var to: Vector3 = (heap["node"] as Node3D).global_position - from
		var along := to.dot(dir)
		if along > 0.0 and along < nearest and (to - dir * along).length() < 0.6:
			nearest = along
			best = heap
	return best


func can_use(from: Vector3, dir: Vector3) -> bool:
	return not heap_on(from, dir).is_empty()


func try_use(from: Vector3, dir: Vector3) -> bool:
	var heap := heap_on(from, dir)
	if heap.is_empty() or _bag == null or not _bag.has_method(&"open_loot"):
		return false
	_bag.call(&"open_loot", "WHAT YOU CARRIED", heap["slots"])
	return true


func _process(delta: float) -> void:
	# (A heap with nothing left in it is gone, once its screen is shut.)
	_tidy_in -= delta
	if _tidy_in > 0.0 or Inventory.looting:
		return
	_tidy_in = 1.0
	for heap: Dictionary in remains.duplicate():
		if (heap["slots"] as Array).all(func(s: Variant) -> bool: return s == null):
			if is_instance_valid(heap["node"]):
				(heap["node"] as Node).queue_free()
			remains.erase(heap)


## For the save; and put back.
func saved() -> Dictionary:
	var heaps := []
	var off: Vector3 = _world.call(&"origin_offset") if _world != null and _world.has_method(&"origin_offset") else Vector3.ZERO
	for heap: Dictionary in remains:
		if is_instance_valid(heap["node"]):
			heaps.append({"at": (heap["node"] as Node3D).global_position + off - Vector3(0, 0.45, 0), "slots": (heap["slots"] as Array).duplicate(true)})
	return {"deaths": deaths, "remains": heaps}


func restore(data: Variant) -> void:
	for heap: Dictionary in remains:
		if is_instance_valid(heap["node"]):
			(heap["node"] as Node).queue_free()
	remains.clear()
	deaths = 0
	if not (data is Dictionary):
		return
	deaths = int((data as Dictionary).get("deaths", 0))
	var off: Vector3 = _world.call(&"origin_offset") if _world != null and _world.has_method(&"origin_offset") else Vector3.ZERO
	for heap: Variant in (data as Dictionary).get("remains", []):
		if heap is Dictionary and heap.get("at") is Vector3 and heap.get("slots") is Array:
			var slots: Array = (heap["slots"] as Array).duplicate(true)
			for i in slots.size():
				if slots[i] != null and not Inventory.ITEMS.has(String(slots[i][0])):
					slots[i] = null
			lay((heap["at"] as Vector3) - off, slots)
