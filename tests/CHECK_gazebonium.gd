extends SceneTree

# GAZEBONIUM, counted and mined: by the truck, how many clusters stand on the
# boulders in reach; and the pickaxe on the nearest until it gives.
#
#   godot --headless --path . --script res://tests/CHECK_gazebonium.gd

var _scene: Node
var _step := 0
var _had := 0
var _dropped := 0
var _swings := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	Engine.max_fps = 60


func _process(_d: float) -> bool:
	var ex: CharacterBody3D = _scene.get_node("Explorer")
	if not ex.arrived or _scene.has_node("LoadingCover"):
		return false
	var crystals: Gazebonium = _scene.get_node("Gazebonium")
	var bag: Inventory = _scene.get_node("Inventory")
	_step += 1
	if _step == 5:
		ex.set("flying", true)
		ex.global_position = (_scene.get_node("UniTruck").get("body") as Node3D).global_position + Vector3(40, 3, 30)
	if _step == 300:
		var live: Dictionary = crystals.get("_live")
		var boulders := 0
		var layer: Dictionary = _scene.get_node("Flora").call(&"_rock_layer")
		for key in layer["cache"]:
			for buf: PackedFloat32Array in layer["cache"][key]:
				boulders += buf.size() / Flora.STRIDE
		print("gazebonium: %d clusters within %.0f m (the island has %d boulders in all)" % [live.size(), crystals.view_range, boulders])
		if live.is_empty():
			print("gazebonium: FAIL none to mine")
			return true
		var nearest: Variant = null
		var best := 1e9
		for key in live:
			var d := (live[key]["at"] as Vector3).distance_to(ex.global_position)
			if d < best:
				best = d
				nearest = key
		var at: Vector3 = live[nearest]["at"]
		var from := at + Vector3(1.6, 0.4, 0)
		var had := bag.count_of("gazebonium")
		var swings := 0
		while not crystals.mined.has(nearest) and swings < 12:
			crystals.strike(from, at - from)
			swings += 1
		var chunks: Array = crystals.get("_chunks")
		var dropped := chunks.size()
		print("gazebonium: the nearest (%.0f m off, %.1f m across) broke after %d blows and dropped %d chunks; a further swing lands on it: %s" % [
				best, float(live[nearest]["radius"]) * 2.0, swings, dropped, crystals.strike(from, at - from)])
		ex.set("flying", false)
		ex.global_position = (chunks[0][1] as Vector3) + Vector3(0.3, 0.2, 0) if dropped > 0 else ex.global_position
		_had = had
		_dropped = dropped
		_swings = swings
	if _step == 420:
		var got := bag.count_of("gazebonium") - _had
		print("gazebonium: %s  walked up to them: %d of %d chunks in the bag" % ["ok" if _dropped >= 2 and got >= 1 and _swings == crystals.blows else "FAIL", got, _dropped])
		return true
	return false
