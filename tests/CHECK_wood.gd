extends SceneTree

# THE WOOD, AS IT STANDS ROUND SOMEONE IN IT (SCRIPT_flora.gd's trees): a tree is found
# by `tree_on`, stops a body, and gives shade under its crown and none beyond it;
# every tree on the island is drawn far off as itself, once; and one felled is gone from
# all of that, and nothing else is.
#
#   godot --headless --path . --script res://tests/CHECK_wood.gd

var _scene: Node
var _fails := 0
var _step := 0
var _wait := 0
var _tree := {}
var _other := {}
var _drawn := 0


# The forest's pines by name, where they are the island's trees (Flora.PINES).
var _pines: Array = []


func _initialize() -> void:
	# THIS IS A CHECK OF THE PINES' WOOD (their crowns' shade, their billboards). On a
	# branch where the island's trees are the firs, the forest has no list of pines and
	# measures shade its own way: there is nothing here to check, and it says so.
	_pines = (Flora as Script).get_script_constant_map().get("PINES", [])
	if _pines.is_empty():
		print("wood: the island's trees here are not the pines: not checked")
		quit(0)
		return
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("wood: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _middle(tree: Dictionary, up: float) -> Vector3:
	return (tree["origin"] as Vector3) + (tree["basis"] as Basis).orthonormalized().y * up


## How many of 16 rays sent at the trunk from round it meet one of the trees' own shapes.
func _stopped(flora: Flora, tree: Dictionary, up: float) -> int:
	var hits := 0
	var to := _middle(tree, up)
	for i in 16:
		var from := to + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 1.6
		var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
		if not hit.is_empty() and String((hit["collider"] as Node).name).begins_with("Colliders_"):
			hits += 1
	return hits


## The billboards on show, all told, and how many there are of each kind.
func _far(flora: Flora) -> Array:
	var n := 0
	var kinds := {}
	for mmi: MultiMeshInstance3D in (flora._tree_layer()["far"]["mms"] as Dictionary).values():
		var buf := mmi.multimesh.buffer
		for i in range(0, buf.size(), Flora.STRIDE_CUSTOM):
			n += 1
			kinds[int(buf[i + 12])] = int(kinds.get(int(buf[i + 12]), 0)) + 1
	return [n, kinds]


func _process(_dt: float) -> bool:
	if _scene == null:
		return true
	var explorer: Node3D = _scene.get_node("Explorer")
	var flora: Flora = _scene.get_node("Flora")
	if not explorer.arrived or _scene.has_node("LoadingCover") or not flora._prefilled:
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var layer := flora._tree_layer()
	match _step:
		0:
			# The middle of the most wooded square within half a kilometre of the island's.
			var world := _scene.get_node("GaiaSphere")
			var best := Vector2i.ZERO
			var most := 0
			for key: Vector2i in layer["cache"]:
				var n := 0
				for buf: PackedFloat32Array in layer["cache"][key]:
					n += buf.size() / Flora.STRIDE
				if n > most and Vector2(key).length() * 32.0 < 500.0:
					most = n
					best = key
			var at := Vector3(best.x * 32.0 + 16.0, 0, best.y * 32.0 + 16.0)
			at.y = float(world.call(&"height_at", at, 0.0)) + 0.2
			explorer.flying = true
			explorer.global_position = at
			_wait = 240          # (the shapes, and the billboards a slice a frame)
		1:
			var here := explorer.global_position + Vector3.UP
			_tree = flora.tree_on(here, Vector3.ZERO, 0.0, 30.0)
			_check("there is a tree to hand", not _tree.is_empty())
			if _tree.is_empty():
				quit(1)
				return true
			var kind: Dictionary = layer["kinds"][int(_tree["kind"])]
			print("wood: it is a %s, %.1f m tall, %.2f m thick" % [_pines[int(_tree["kind"])], _tree["height"], float(_tree["radius"]) * 2.0])
			var hits := _stopped(flora, _tree, 1.2)
			_check("its trunk stops whoever walks into it, from every side", hits >= 15, "(%d of 16)" % hits)
			var under: Vector3 = Transform3D((_tree["basis"] as Basis).orthonormalized().scaled(Vector3.ONE * float(_tree["size"])), _tree["origin"]) * Vector3(kind["crown"])
			_check("there is shade under its crown at noon", flora.tree_shade(Vector3(under.x, here.y, under.z), Vector3.UP))
			_check("and at a low sun, a crown's height down its shadow", flora.tree_shade(under - Vector3(1, 0.7, 0).normalized() * 9.0, Vector3(1, 0.7, 0)))
			_check("and none over it", not flora.tree_shade(Vector3(under.x, here.y + 80.0, under.z), Vector3(0.1, 1, 0).normalized()))
			var all := 0
			var near := 0
			for key: Vector2i in layer["cache"]:
				var span := flora._tile_span(layer, key, explorer.global_position)
				for buf: PackedFloat32Array in layer["cache"][key]:
					all += buf.size() / Flora.STRIDE
					if span.y < float(layer["radius"]) * (1.0 - Flora.LOD_BAND) - 32.0:
						near += buf.size() / Flora.STRIDE
			var far := _far(flora)
			_drawn = far[0]
			_check("every tree that is not near is there as a billboard, once", _drawn <= all and _drawn >= all - near - 40,
					"(%d of %d; %d are near)" % [_drawn, all, near])
			_check("all sixteen kinds of them", (far[1] as Dictionary).size() == _pines.size())
			flora.fell(_tree)
			_wait = 5
		2:
			_check("felled, it stops no one", _stopped(flora, _tree, 1.2) == 0)
			_other = flora.tree_on(_middle(_tree, 1.0), Vector3.ZERO, 0.0, 0.5)
			_check("and is not found again", _other.is_empty() or (_other["origin"] as Vector3).distance_to(_tree["origin"]) > 0.3)
			_other = flora.tree_on(_middle(_tree, 1.0), Vector3.ZERO, 0.0, 40.0)
			_check("the next tree still stands", not _other.is_empty() and _stopped(flora, _other, 1.2) >= 15)
			# A kilometre off, where its square is billboards.
			explorer.global_position += Vector3(-signf(explorer.global_position.x) * 900.0, 60.0, 0)
			_wait = 240
		3:
			var gone := true
			for mmi: MultiMeshInstance3D in (layer["far"]["mms"] as Dictionary).values():
				var buf := mmi.multimesh.buffer
				for i in range(0, buf.size(), Flora.STRIDE_CUSTOM):
					var o: Vector3 = _tree["origin"]
					if absf(buf[i + 3] - o.x) < 0.05 and absf(buf[i + 11] - o.z) < 0.05:
						gone = false
			_check("nor is it there from far off", gone)
			print("wood: ", "ALL OK" if _fails == 0 else "%d FAILED" % _fails)
			quit(1 if _fails > 0 else 0)
			return true
	_step += 1
	return false
