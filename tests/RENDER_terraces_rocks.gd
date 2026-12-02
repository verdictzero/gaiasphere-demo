extends SceneTree

# THE TERRACES AND THE CLIFFS' ROCKS: the tiers up from the beach by the wreck
# and the shuttle's path through them; and rocks on the river's cliffs, near
# and nearer, each tried for whether it is SOLID (a ray from the eye to it).
#
#   godot --path . --script res://tests/RENDER_terraces_rocks.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _shots: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _look(explorer: Node3D, from: Vector3, target: Vector3) -> void:
	var cam := root.get_camera_3d()
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := target - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover"):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			# (--hour=17.6: a sun low in the west, the user's video.)
			enviro.hour = 11.0
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--hour="):
					enviro.hour = float(arg.trim_prefix("--hour="))
			enviro.set_weather("clear", 0.0)
			var glade := Flora.glade()
			var world := _scene.get_node("GaiaSphere")
			var mid := Vector3(glade.x, 0.0, glade.y)
			mid.y = world.call(&"height_at", mid, 0.0)
			var wreck: Vector3 = _scene.get_node("CrashedShuttle").global_position
			var up := (mid - wreck)
			up.y = 0.0
			var far := up.length()
			up = up.normalized()
			var cows := 0
			for herd in _scene.get_node("CowHerds")._herds:
				if (herd["home"] as Vector2).distance_to(Vector2(glade.x, glade.y)) < 1.0:
					cows = (herd["cows"] as Array).size()
			print("glade: %.0f m up the shore from the wreck, %.0f m across, ground at %.2f, %d cows in it" % [far, glade.z * 2.0, mid.y, cows])
			explorer.flying = true
			var side := up.cross(Vector3.UP)
			var eye := func(at: Vector3, over: float) -> Vector3:
				return Vector3(at.x, float(world.call(&"height_at", at, 0.0)) + over, at.z)
			_shots = [
				["0_terraces_from_over_the_water", wreck - up * 25.0 + Vector3(0, 38.0, 0), wreck + up * 95.0 + Vector3(0, 8.0, 0)],
				["1_terraces_from_the_air_beside", wreck + up * 70.0 + side * 110.0 + Vector3(0, 45.0, 0), wreck + up * 85.0 + Vector3(0, 8.0, 0)],
				["2_up_the_path_from_the_beach", eye.call(wreck + up * 30.0, 2.0), eye.call(wreck + up * 75.0, 2.0)],
				["3_a_wall_where_the_path_crosses_it", eye.call(wreck + up * 48.0 + side * 16.0, 2.2), eye.call(wreck + up * 62.0 - side * 4.0, 2.0)],
				["4_a_terrace_wall_from_its_foot", eye.call(wreck + up * 50.0 + side * 45.0, 1.8), eye.call(wreck + up * 70.0 + side * 55.0, 4.0)],
			]
			# THE CLIFFS' ROCKS BY THE RIVER: the rock nearest each of two places
			# on it, from 30 m, 14 m and 6 m. And is it SOLID: see `_solid`.
			var field: IslandField = world.call(&"get_field")
			var river: FlowTerrain.River = null
			for isl in field.islands_at(0.0, 0.0):
				river = field.flows_for(isl).rivers[0]
			var cliffs := _scene.get_node("CliffRocks")
			var n := 0
			for part in ([] if "--terraces" in OS.get_cmdline_user_args() else [0.08, 0.3, 0.55]):
				var i := int(float(river.points.size()) * part)
				var on := Vector3(river.points[i].x, river.bed[i], river.points[i].y)
				var best := -1
				for k in cliffs._rocks.size():
					var t: Transform3D = cliffs._rocks[k][1]
					if best < 0 or t.origin.distance_to(on) < (cliffs._rocks[best][1] as Transform3D).origin.distance_to(on):
						best = k
				if best < 0:
					continue
				var rock: Transform3D = cliffs._rocks[best][1]
				var away := on - rock.origin
				away.y = 0.0
				away = away.normalized()
				var heart := rock.origin + Vector3.UP * 2.0
				print("rocks: the rock by the river at %.2f of its way is kind %d, %.0f m from the water" % [part, int(cliffs._rocks[best][0]), rock.origin.distance_to(on)])
				for back in [30.0, 14.0, 6.0]:
					_shots.append(["rock_%d_from_%d_m" % [n, int(back)], eye.call(rock.origin + away * back, 2.5), heart, heart])
				n += 1
			# (--only=2,3: those shots alone; --compare: each with the low-light
			# shadow fix off, then on, Enviro.low_light_fix.)
			var args := OS.get_cmdline_user_args()
			for arg in args:
				if arg.begins_with("--only="):
					var keep: Array = []
					for n_s in arg.trim_prefix("--only=").split(","):
						keep.append(_shots[int(n_s)])
					_shots = keep
			if "--compare" in args:
				var both: Array = []
				for sh: Array in _shots:
					var off := sh.duplicate()
					off[0] = String(sh[0]) + "_before"
					var on := sh.duplicate()
					on[0] = String(sh[0]) + "_after"
					both.append(off)
					both.append(on)
				_shots = both
			_step = 0
			_wait = 2
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var shot: Array = _shots[_step / 2]
	if _step % 2 == 0:
		_look(explorer, shot[1], shot[2])
		Enviro.low_light_fix = not String(shot[0]).ends_with("_before")
		_wait = 300
	else:
		root.get_texture().get_image().save_png(_out.path_join(String(shot[0]) + ".png"))
		if shot.size() > 3:
			var space: PhysicsDirectSpaceState3D = (explorer as Node3D).get_world_3d().direct_space_state
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(shot[1], shot[3]))
			print("rocks: %s: the ray to it strikes %s" % [shot[0], (hit["collider"] as Node).get_path() if not hit.is_empty() else "NOTHING"])
		print("glade: ", shot[0])
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
