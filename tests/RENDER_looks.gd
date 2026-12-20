extends SceneTree

# THE FILM LOOKS (Enviro.LOOKS), each on the same few views of the island, and
# the picture with no grade at all beside them.
#
#   godot --path . --script res://tests/RENDER_looks.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _shots: Array = []
var _look_at := -2           # -1: no grade; 0..: LOOKS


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
				["shore", 11.0, at.call(shore + out_dir * 4.0 - along * 30.0, 3.0), at.call(shore + out_dir * 12.0 + along * 25.0, 1.0)],
				["dunes", 11.0, at.call(shore + out_dir * 9.0, 1.7), at.call(shore + out_dir * 30.0 + along * 6.0, 1.5)],
				["wood", 15.5, at.call(shore + out_dir * 70.0, 1.7), at.call(shore + out_dir * 110.0 + along * 20.0, 4.0)],
				["dusk", 18.9, s3 - o3 * 45.0 + Vector3(0, 9.0, 0), s3 + o3 * 25.0 + Vector3(0, 2.0, 0)],
			]
			_step = 0
			_wait = 2
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var enviro := _scene.get_node("Enviro")
	var shot: Array = _shots[_step]
	if _look_at == -2:
		enviro.hour = float(shot[1])
		_look(explorer, shot[2], shot[3])
		_look_at = -1
		enviro.cinematic_grade = 0.0
		enviro.apply_look()
		_wait = 220
		return false
	root.get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [shot[0], "none" if _look_at < 0 else "%d" % _look_at]))
	_look_at += 1
	if _look_at >= Enviro.LOOKS.size():
		print("looks: ", shot[0])
		_look_at = -2
		_step += 1
		if _step >= _shots.size():
			quit(0)
			return true
		return false
	enviro.cinematic_grade = 0.85
	enviro.grade_look = _look_at
	enviro.apply_look()
	_wait = 6
	return false
