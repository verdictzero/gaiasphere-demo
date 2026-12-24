extends SceneTree

# WHERE THE DRAW CALLS AND THE TRIANGLES GO. The island at the phone's default
# preset (--preset=K,L: kind and level, default MOBILE HIGH), the eye at a
# walker's height on open ground and in the wood; then everything in the scene
# is hidden one thing at a time and the frame counted again, so each thing's
# share is what the count fell by. Seen and shadow passes apart.
#
#   godot --path . --script res://tests/TIME_draws.gd

var _scene: Node
var _step := -1
var _wait := 0
var _spots: Array = []
var _things: Array = []      # [name, node]
var _spot := 0
var _thing := -1
var _base := {}
var _preset := Vector2i(1, 3)
var _weather := "cloudy"
var _out := ""
var _cave := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preset="):
			var p := a.trim_prefix("--preset=").split(",")
			_preset = Vector2i(int(p[0]), int(p[1]))
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		if a.begins_with("--weather="):
			_weather = a.trim_prefix("--weather=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _count() -> Dictionary:
	var vp := root
	return {
		"draws": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
		"tris": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
		"seen_draws": vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"seen_tris": vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_draws": vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_tris": vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
	}


func _line(name: String, c: Dictionary, less: Dictionary) -> void:
	var d := func(k: String) -> int: return int(less[k]) - int(c[k]) if not less.is_empty() else int(c[k])
	print("draws: %-28s total %6d draws %9d tris | seen %6d / %9d | shadow %6d / %9d" % [name,
			d.call("draws"), d.call("tris"), d.call("seen_draws"), d.call("seen_tris"), d.call("shadow_draws"), d.call("shadow_tris")])


func _look(explorer: Node3D, from: Vector3, target: Vector3) -> void:
	var cam := root.get_camera_3d()
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := target - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _shot(name: String) -> void:
	if _out != "":
		root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


# THE CAVE AS ITS OWN WORLD: seen from outside a mouth, gone into, looked about
# in, and come out of; counted at each.
func _cave_step(explorer: Node3D) -> bool:
	var cave := _scene.get_node_or_null("Cave")
	var gates: Array = cave.get("_gates") if cave != null else []
	if gates.is_empty() or not bool(cave.get("built")):
		print("draws: (no cave gates: %s)" % [gates.size()])
		return true
	var gate: Dictionary = gates[0]
	var off: Vector3 = cave.global_position
	var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
	var cam := root.get_camera_3d()
	match _cave:
		0:
			print("draws: cave: %d gates; first: outer %s inner %s arrive %s leave %s" % [gates.size(), gate["outer"], gate["inner"], gate["arrive"], gate["leave"]])
			for g: Dictionary in gates:
				var a: Vector3 = g["arrive"]
				var l: Vector3 = g["leave"]
				var m: Vector3 = g["mouth"]
				print("draws: cave gate: the outer wall %.1f m past the mouth and %.1f m below it, in sight from where they are stopped: %s, from outside: %s; arrive inside %s, in sight of the inner wall: %s" % [
						m.distance_to(g["outer"]), m.y - (g["outer"] as Vector3).y + 1.5,
						_clear(off + (g["by"] as Vector3), off + (g["outer"] as Vector3)),
						_clear(off + l + Vector3.UP * 1.6, off + (g["outer"] as Vector3)),
						field.cave_inside(a.x, a.y + 0.5, a.z, 0.5),
						_clear(off + a + Vector3.UP * 1.2, off + (g["inner"] as Vector3))])
			_look(explorer, off + (gate["leave"] as Vector3) + Vector3.UP * 1.7, off + (gate["mouth"] as Vector3) + Vector3.UP * 0.5)
			_wait = 60
		1:
			_line("OUTSIDE THE MOUTH", _count(), {})
			_shot("cave_0_outside")
			print("draws: cave: can_use from outside %s (wants true: it is asked at the mouth), label %s" % [cave.call(&"can_use", cam.global_position, -cam.global_basis.z), cave.call(&"use_label")])
			_look(explorer, off + (gate["mouth"] as Vector3) + Vector3.UP * 1.7, off + (gate["by"] as Vector3))
			_wait = 30
			_cave = 10
			return false
		10:
			_shot("cave_0b_from_the_mouth")
			var on: Vector3 = gate["at"][int(gate["stop"]) + 5]
			_look(explorer, off + (gate["by"] as Vector3), off + on + Vector3.UP * 1.5)
			_wait = 30
			_cave = 2
			return false
		2:
			_shot("cave_1_at_the_stop")
			print("draws: cave: at the stop can_use %s; try_use %s" % [cave.call(&"can_use", cam.global_position, -cam.global_basis.z),
					cave.call(&"try_use", cam.global_position, -cam.global_basis.z)])
			_wait = 150
		3:
			print("draws: cave: in_cave %s, the ground shown %s, at %s (arrive %s)" % [cave.get("in_cave"),
					(_scene.get_node("GaiaSphere") as Node3D).visible, explorer.global_position - off, gate["arrive"]])
			_line("IN THE CAVE", _count(), {})
			_shot("cave_2_inside_dark")
			var torch := cam.get_node_or_null(^"Flashlight") as Light3D
			if torch != null:
				torch.visible = true
			_wait = 20
		4:
			_shot("cave_3_inside_torch")
			_look(explorer, explorer.global_position + Vector3.UP * 1.7, off + (gate["inner"] as Vector3))
			_wait = 20
		5:
			_shot("cave_4_looking_back")
			print("draws: cave: the inner wall from where the player arrives: can_use %s (wants false: it is round the corner), label %s" % [
					cave.call(&"can_use", cam.global_position, -cam.global_basis.z), cave.call(&"use_label")])
			_wait = 10
		6:
			var steps: PackedVector3Array = gate["at"]
			_look(explorer, off + steps[int(gate["back"])] + Vector3.UP * 1.6, off + steps[int(gate["back"]) - 5] + Vector3.UP * 1.5)
			_wait = 20
		7:
			_shot("cave_5_at_the_inner_stop")
			print("draws: cave: leaving: try_use %s" % [cave.call(&"try_use", cam.global_position, -cam.global_basis.z)])
			_wait = 150
		8:
			print("draws: cave: in_cave %s, the ground shown %s, at %s (leave %s)" % [cave.get("in_cave"),
					(_scene.get_node("GaiaSphere") as Node3D).visible, explorer.global_position - off, gate["leave"]])
			_line("OUT AGAIN", _count(), {})
			_shot("cave_6_out_again")
			return true
	_cave += 1
	return false


func _clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(b) < 1.0


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover") and bool(_scene.get_node("Flora").get("_prefilled")):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.auto_weather = false
			enviro.hour = 11.0
			enviro.set_weather(_weather, 0.0)
			_scene.get_node("GraphicsMenu").call(&"_pick_preset", _preset.x, _preset.y)
			var world := _scene.get_node("GaiaSphere")
			var field: IslandField = world.call(&"get_field")
			var isl = field.island_in_cell(field.hub_cell())
			var flows: FlowTerrain = field.flows_for(isl)
			var mid: Vector2 = flows.lagoon_center()
			var level := float(isl.base_y) + flows.lagoon_level()
			var ends := flows.causeway_ends()
			var avoid := [(ends[1] - mid).angle(), ((flows.crash_site() as PackedVector2Array)[0] - mid).angle()]
			var th := 0.0
			var best := -1.0
			for i in 48:
				var t := TAU * float(i) / 48.0
				var gap := 1e9
				for a in avoid:
					gap = minf(gap, absf(angle_difference(t, a)))
				if gap > best:
					best = gap
					th = t
			var out_dir := Vector2.from_angle(th)
			var shore := mid + out_dir * flows.lagoon_shores(th).y
			var along := Vector2(-out_dir.y, out_dir.x)
			var at := func(p: Vector2, up: float) -> Vector3:
				return Vector3(p.x, float(world.call(&"height_at", Vector3(p.x, 0, p.y), level)) + up, p.y)
			explorer.flying = true
			_spots = [
				["open ground, looking inland", at.call(shore + out_dir * 50.0, 1.7), at.call(shore + out_dir * 150.0 + along * 30.0, 2.0)],
				["in the wood, looking along it", at.call(shore + out_dir * 130.0, 1.7), at.call(shore + out_dir * 160.0 + along * 100.0, 2.0)],
				["the shore, looking over the mere", at.call(shore + out_dir * 30.0, 1.7), at.call(mid, 2.0)],
			]
			var cave0 := _scene.get_node_or_null("Cave")
			if cave0 != null and not (cave0.get("_gates") as Array).is_empty():
				var g0: Dictionary = cave0.get("_gates")[0]
				_spots.append(["outside a cave mouth, looking in", cave0.global_position + (g0["leave"] as Vector3) + Vector3.UP * 1.7,
						cave0.global_position + (g0["mouth"] as Vector3) + Vector3.UP * 0.5])
			for c in _scene.get_children():
				if c is Node3D and not (c is Camera3D) and c.name != &"Explorer" and c.name != &"Flora":
					_things.append([String(c.name), c])
			var flora := _scene.get_node("Flora")
			for layer in flora.get("_layers"):
				_things.append(["Flora " + String(layer["name"]), layer["holder"]])
				if layer.has("far"):
					_things.append(["Flora " + String(layer["name"]) + " impostors", layer["far"]["holder"]])
			_things.append(["the sun's shadows", null])
			_step = 0
			_look(explorer, _spots[0][1], _spots[0][2])
			_wait = 90
		return false
	_wait -= 1
	if _wait > 0:
		return false
	if _cave >= 0:
		if _cave_step(explorer):
			quit(0)
			return true
		return false
	if _thing < 0:
		_base = _count()
		print("draws: ==== %s (preset %d,%d, %s)" % [_spots[_spot][0], _preset.x, _preset.y, _weather])
		_line("EVERYTHING", _base, {})
		_shot("spot_%d" % _spot)
	else:
		var c := _count()
		if int(_base["draws"]) - int(c["draws"]) != 0 or int(_base["tris"]) - int(c["tris"]) != 0:
			_line(_things[_thing][0], c, _base)
		_show(_thing, true)
	_thing += 1
	if _thing >= _things.size():
		_thing = -1
		_spot += 1
		if _spot >= _spots.size():
			_cave = 0
			return false
		_look(explorer, _spots[_spot][1], _spots[_spot][2])
		_wait = 90
		return false
	_show(_thing, false)
	_wait = 4
	return false


func _show(i: int, on: bool) -> void:
	var node: Variant = _things[i][1]
	if node == null:
		for l in _scene.get_node("Enviro").get_children():
			if l is DirectionalLight3D:
				(l as DirectionalLight3D).visible = on
		return
	if is_instance_valid(node):
		(node as Node3D).visible = on
