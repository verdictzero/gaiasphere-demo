extends SceneTree

# THE UNDERSTORY, counted: by the truck (meadow and wood), how many bushes stand
# within reach, of which kinds, at which levels, and that built-on ground loses
# its bush.
#
#   godot --headless --path . --script res://tests/CHECK_understory.gd

var _scene: Node
var _step := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	Engine.max_fps = 60


func _process(_d: float) -> bool:
	var ex: CharacterBody3D = _scene.get_node("Explorer")
	if not ex.arrived or _scene.has_node("LoadingCover"):
		return false
	var under: Understory = _scene.get_node("Understory")
	_step += 1
	if _step == 5:
		ex.set("flying", true)
		ex.global_position = (_scene.get_node("UniTruck").get("body") as Node3D).global_position + Vector3(60, 3, 40)
	if _step == 900:
		var kinds := [0, 0, 0, 0, 0]
		var nearest := 1e9
		var near := Vector3.ZERO
		for b: Array in under.bushes():
			kinds[int(b[0])] += 1
			var d := ((b[1] as Vector3) - ex.global_position).length()
			if d < nearest:
				nearest = d
				near = b[1]
		var levels: Array = []
		for per: Array in under.get("_kinds"):
			var row: Array = []
			for mm: MultiMesh in per:
				row.append(mm.instance_count)
			levels.append(row)
		print("understory: %d blocks looked at, bushes of each kind %s, still to look at %d" % [(under.get("_blocks") as Dictionary).size(), kinds, under.pending()])
		print("understory: at each level (finest first, the impostor last): %s" % [levels])
		var total := 0
		for k: int in kinds:
			total += k
		var drawn := 0
		for row: Array in levels:
			for n: int in row:
				drawn += n
		under.clear_ground(Transform3D(Basis(), near), Vector2(1, 1))
		var still := false
		for b: Array in under.bushes():
			still = still or (b[1] as Vector3).distance_to(near) < 0.01
		print("understory: %s  %d bushes, %d drawn; the nearest (%.0f m off) %s when its ground is built on" % [
				"ok" if total > 60 and drawn >= total and not still and under.pending() == 0 else "FAIL", total, drawn, nearest,
				"goes" if not still else "STAYS"])
		return true
	return false
