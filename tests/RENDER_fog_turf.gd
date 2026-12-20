extends SceneTree

# THE PATCHES OF TURF AND THE FOG WALL: the grass standing only on the green of
# the ground (Flora.turf, SHADERINC_ground_lay's grass_patch), seen at eye height
# on open ground and in the wood and from above; and how far the eye sees in the
# clearest weather, in rain and in a storm (SCRIPT_enviro.gd's sight).
#
#   godot --path . --script res://tests/RENDER_fog_turf.gd -- --out=/some/folder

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
				if String(layer["name"]) == "grass":
					n_grass = (layer["cache"] as Dictionary).size()
			print("grass: %d tiles of grass placed" % n_grass)
			var eye: Vector3 = explorer.global_position + Vector3.UP * root.get_camera_3d().position.y
			var fwd: Vector3 = -(explorer as Node3D).global_transform.basis.z
			explorer.flying = true
			_shots = [
				["1_open_ground", at.call(shore + out_dir * 50.0, 1.7), at.call(shore + out_dir * 70.0 + along * 10.0, 0.6), "clear"],
				["2_in_the_wood", at.call(shore + out_dir * 120.0, 1.7), at.call(shore + out_dir * 140.0 + along * 8.0, 0.6), "clear"],
				["3_from_above", at.call(shore + out_dir * 40.0, 45.0), at.call(shore + out_dir * 110.0 + along * 20.0, 0.0), "clear"],
				["4_far_clear", at.call(shore + out_dir * 40.0, 12.0), at.call(shore + out_dir * 400.0 + along * 60.0, 10.0), "clear"],
				["5_far_rain", at.call(shore + out_dir * 40.0, 12.0), at.call(shore + out_dir * 400.0 + along * 60.0, 10.0), "rain"],
				["6_far_storm", at.call(shore + out_dir * 40.0, 12.0), at.call(shore + out_dir * 400.0 + along * 60.0, 10.0), "storm"],
				["7_over_the_mere", at.call(shore + out_dir * 30.0, 4.0), at.call(mid, 2.0), "clear"],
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
		_scene.get_node("Enviro").set_weather(String(shot[3]), 0.0)
		_wait = 220
	else:
		root.get_texture().get_image().save_png(_out.path_join(String(shot[0]) + ".png"))
		print("fog_turf: ", shot[0])
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
