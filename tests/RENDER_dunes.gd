extends SceneTree

# THE MERE'S SHORE: the new beach sand, the dunes of beach grass behind it up to
# the wood, and under the water the bed: rippled sand where it lies flat,
# pebbles down its slopes, rock on its cliffs. On the outer shore, on a bearing
# well away from the causeway and the wreck.
#
#   godot --path . --script res://tests/RENDER_dunes.gd -- --out=/some/folder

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
		if explorer.arrived and not _scene.has_node("LoadingCover") and bool(_scene.get_node("Flora").get("_prefilled")):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 11.0
			enviro.set_weather("clear", 0.0)
			var world := _scene.get_node("GaiaSphere")
			var field: IslandField = world.call(&"get_field")
			var isl = field.island_in_cell(field.hub_cell())
			var flows: FlowTerrain = field.flows_for(isl)
			var mid: Vector2 = flows.lagoon_center()
			var level := float(isl.base_y) + flows.lagoon_level()
			# The bearing furthest from both the causeway and the wreck.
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
			var flora := _scene.get_node("Flora")
			var n_grass := 0
			for layer in flora.get("_layers"):
				if String(layer["name"]) == "beach_grass":
					for bufs in (layer["cache"] as Dictionary).values():
						n_grass += (bufs[0] as PackedFloat32Array).size() / 16
			print("dunes: shore at bearing %.2f, %d clumps of beach grass on the island, dune at 15 m back %.2f" % [
					th, n_grass, flows.dune(shore.x + out_dir.x * 15.0, shore.y + out_dir.y * 15.0)])
			explorer.flying = true
			var s3 := Vector3(shore.x, level, shore.y)
			var o3 := Vector3(out_dir.x, 0, out_dir.y)
			var a3 := Vector3(along.x, 0, along.y)
			_shots = [
				["0_along_the_shore", at.call(shore + out_dir * 4.0 - along * 30.0, 3.0), at.call(shore + out_dir * 12.0 + along * 25.0, 1.0)],
				["1_from_over_the_water", s3 - o3 * 45.0 + Vector3(0, 9.0, 0), s3 + o3 * 25.0 + Vector3(0, 2.0, 0)],
				["2_in_the_beach_grass", at.call(shore + out_dir * 9.0, 1.7), at.call(shore + out_dir * 30.0 + along * 6.0, 1.5)],
				["3_down_the_shelf", s3 - o3 * 8.0 + Vector3(0, 6.0, 0), s3 - o3 * 34.0 + Vector3(0, -11.0, 0)],
				["4_from_the_air", s3 + o3 * 5.0 - o3 * 60.0 + Vector3(0, 70.0, 0), s3 + o3 * 5.0],
				# The wood in the middle distance (150 to 480 m: the camera-plane cards).
				["5_the_wood_beyond", s3 + o3 * 20.0 + Vector3(0, 30.0, 0), s3 + o3 * 400.0 + Vector3(0, 10.0, 0)],
				["6_the_wood_beyond_turned", s3 + o3 * 20.0 + Vector3(0, 30.0, 0), s3 + o3 * 380.0 + a3 * 220.0 + Vector3(0, 10.0, 0)],
			]
			_step = 0
			_wait = 2
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var shot: Array = _shots[_step / 2]
	if _step % 2 == 0:
		_look(explorer, shot[1], shot[2])
		_wait = 220
	else:
		root.get_texture().get_image().save_png(_out.path_join(String(shot[0]) + ".png"))
		print("dunes: ", shot[0])
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
