extends SceneTree

# GAZEBOTANIUM IN THE CAVE: stood in the Cathedral, 80 m down, how many clusters
# stand in reach and that none stands out of the cave;
# one mined with the pickaxe's blows, all of it gone (rock and all) and its
# chunks gathered; and it standing there again three days on.
#
#   godot --headless --path . --script res://tests/CHECK_gazebotanium.gd

var _scene: Node
var _step := 0
var _key := Vector3i.ZERO
var _had := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	Engine.max_fps = 60


func _clusters(crystals: Gazebotanium) -> Array:
	var out: Array = []
	for sq in crystals.get("_live"):
		for entry: Dictionary in crystals.get("_live")[sq]:
			out.append(entry)
	return out


func _process(_d: float) -> bool:
	var ex: CharacterBody3D = _scene.get_node("Explorer")
	if not ex.arrived or _scene.has_node("LoadingCover"):
		return false
	var crystals: Gazebotanium = _scene.get_node("Gazebotanium")
	var bag: Inventory = _scene.get_node("Inventory")
	var enviro := _scene.get_node("Enviro")
	var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
	var off: Vector3 = (_scene.get_node("Cave") as Node3D).position
	_step += 1
	if _step == 5:
		enviro.set("advance", false)
		enviro.set("hour", 10.0)
		ex.set("flying", true)
		ex.global_position = field.cave_point(310, -30, 78) + off
	if _step == 400:
		var all := _clusters(crystals)
		var dry := 0
		for entry: Dictionary in all:
			var bed: Vector3 = entry["at"]
			if not field.cave_inside(bed.x - off.x, bed.y - off.y, bed.z - off.z, 1.0):
				dry += 1
		print("gazebotanium: %s  %d clusters in the cave within %.0f m of the Cathedral; %d of them out of it" % ["ok" if all.size() > 3 and dry == 0 else "FAIL", all.size(), crystals.view_range, dry])
		if all.is_empty():
			return true
		var nearest: Dictionary = all[0]
		for entry: Dictionary in all:
			if (entry["at"] as Vector3).distance_to(ex.global_position) < (nearest["at"] as Vector3).distance_to(ex.global_position):
				nearest = entry
		_key = nearest["key"]
		_had = bag.count_of("gazebotanium")
		var at: Vector3 = nearest["at"]
		var node: Node = nearest["node"]
		var hits := 0
		for i in crystals.blows:
			hits += int(crystals.strike(at + Vector3(1.5, 0.4, 0), Vector3(-1.5, -0.4, 0)))
		print("gazebotanium: %s  %d blows met it; all of it is gone: %s; chunks left: %d" % ["ok" if hits == crystals.blows and node.is_queued_for_deletion() and crystals.mined.has(_key) else "FAIL",
				hits, node.is_queued_for_deletion(), (crystals.get("_chunks") as Array).size()])
		ex.global_position = at + Vector3(0.3, 0.2, 0)
	if _step > 400 and _step < 520:
		var chunks: Array = crystals.get("_chunks")
		if not chunks.is_empty():
			ex.global_position = (chunks[0][1] as Vector3) + Vector3(0.2, 0.1, 0)
	if _step == 520:
		print("gazebotanium: %s  its chunks come up to: %d in the bag" % ["ok" if bag.count_of("gazebotanium") - _had >= crystals.gives.x else "FAIL", bag.count_of("gazebotanium") - _had])
		ex.global_position += Vector3(0, 30, 0)
	# Three days: the clock run round three times (and a little).
	if _step > 520 and _step < 520 + 3 * 48 + 8:
		enviro.set("hour", fposmod(10.0 + float(_step - 520) * 0.5, 24.0))
	if _step == 520 + 3 * 48 + 140:
		var back := false
		for entry: Dictionary in _clusters(crystals):
			back = back or entry["key"] == _key
		print("gazebotanium: %s  three days on (day %.1f): it stands there again" % ["ok" if back and not crystals.mined.has(_key) else "FAIL", crystals.today()])
		return true
	return false
