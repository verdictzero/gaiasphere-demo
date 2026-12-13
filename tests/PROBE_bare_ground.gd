extends SceneTree

# THE GRASS: at a walker's eye height where the player starts, out on open ground
# inland of the mere's beach, in the wood beyond, and from a few metres up across
# the land to see how it thins with distance.
#
#   godot --path . --script res://tests/RENDER_grass.gd -- --out=/some/folder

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
			var from := shore + out_dir * 40.0
			var to := shore + out_dir * 120.0 + along * 30.0
			var dir := (to - from).normalized()
			var gl: Dictionary
			for layer in flora.get("_layers"):
				if String(layer["name"]) == "grass":
					gl = layer
			for k in range(1, 16):
				var p := from + dir * float(k)
				var s: Dictionary = field.sample(p.x, p.y)
				var near := 0
				var key := Vector2i(floori(p.x / 10.0), floori(p.y / 10.0))
				var have := (gl["cache"] as Dictionary).has(key)
				if have:
					var bufs = gl["cache"][key]
					var buf: PackedFloat32Array = bufs[0] if bufs[0] is PackedFloat32Array else Flora._unpack_grass(bufs[0], key, 10.0)
					for i in range(0, buf.size(), 16):
						if Vector2(buf[i + 3], buf[i + 11]).distance_to(p) < 1.0:
							near += 1
				print("probe %2d m: w=%s forest=%.2f flow=%.2f flat=%.2f slope=%.2f mask=%.2f path=%s dune=%.2f cached=%s near=%d" % [k,
						str(s.get("weights")), float(s.get("forest", 0)), float(s.get("flow_weight", 0)), float(s.get("flatten", 0)),
						float(s.get("slope", 0)), float(s.get("mask", 1)), str(flora.call("_on_path", p.x, p.y, 0.3)), float(flora.call("dune", p.x, p.y)), str(have), near])
			quit(0)
			return true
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
		print("grass: ", shot[0])
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
