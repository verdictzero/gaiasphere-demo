extends SceneTree

# ARE THE CLIFFS' ROCKS SOLID? In the world: the rocks nearest the wreck (the
# terraces') and a few by the river are each gone up to, and a ray sent from a
# few metres off to the rock's middle. It should strike the rocks' own body
# (CliffRocks/Solid), not pass through to the ground behind.
#
#   godot --headless --path . --script res://tests/CHECK_cliff_solid.gd

var _scene: Node
var _step := -1
var _waited := 0
var _wait := 0
var _picks: Array = []
var _fails := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _process(_d: float) -> bool:
	var ex: Node3D = _scene.get_node("Explorer")
	var cliffs := _scene.get_node("CliffRocks")
	if _step < 0:
		if not (ex.arrived and not _scene.has_node("LoadingCover")) or cliffs._rocks.is_empty():
			return false
		ex.flying = true
		var wreck: Vector3 = _scene.get_node("CrashedShuttle").global_position
		# The eight nearest the wreck, and every 400th of the rest.
		var order: Array = range(cliffs._rocks.size())
		order.sort_custom(func(a: int, b: int) -> bool:
			return (cliffs._rocks[a][1] as Transform3D).origin.distance_to(wreck) < (cliffs._rocks[b][1] as Transform3D).origin.distance_to(wreck))
		_picks = order.slice(0, 8)
		var k := 200
		while k < order.size() and _picks.size() < 20:
			_picks.append(order[k])
			k += maxi(order.size() / 12, 1)
		print("solid: processing %s, explorer %s, body %s, solid_at %s, cells %d, explorer at %s" % [cliffs.is_processing(), cliffs._explorer, cliffs._solid, cliffs._solid_at, cliffs._cells.size(), ex.global_position])
		print("solid: %d rocks; the nearest is %.0f m from the wreck" % [order.size(), (cliffs._rocks[order[0]][1] as Transform3D).origin.distance_to(wreck)])
		_step = 0
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var rock: Array = cliffs._rocks[_picks[_step / 2]]
	var t: Transform3D = rock[1]
	var box: AABB = (cliffs._meshes[int(rock[0])][0] as Mesh).get_aabb()
	var mid := t * box.get_center()
	var from := mid + Vector3(7.0, 5.0, 0.0)
	if _step % 2 == 0:
		ex.global_position = from
		_wait = 30
	elif int(cliffs.get("_solid_task")) >= 0 or (cliffs._solid_at as Vector3).distance_to(from) > 12.0:
		# (The hulls are made on a worker: not yet.)
		_waited += 1
		if _waited < 600:
			return false
	if _step % 2 == 1:
		_waited = 0
		print("solid: the explorer is at %s (put at %s), the rocks' solid_at %s" % [ex.global_position.round(), from.round(), (cliffs._solid_at as Vector3).round()])
		var hit := ex.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, mid))
		var what := "NOTHING" if hit.is_empty() else String((hit["collider"] as Node).get_path())
		var ok := what.contains("CliffRocks")
		if not ok:
			_fails += 1
		print("solid: %s kind %d, %.1f m tall, at %s: the ray strikes %s%s (%d hulls up)" % ["ok  " if ok else "FAIL", int(rock[0]), (t.basis.get_scale() * box.size).y, t.origin.round(), what,
				"" if hit.is_empty() else " %.1f m short of its middle" % (hit["position"] as Vector3).distance_to(mid),
				cliffs._solid.get_child_count() if cliffs._solid != null else 0])
		if _step / 2 == _picks.size() - 1:
			print("solid: %s" % ("ALL OK" if _fails == 0 else "%d NOT SOLID" % _fails))
			quit(0)
			return true
	_step += 1
	return false
