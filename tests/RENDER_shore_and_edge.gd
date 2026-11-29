extends SceneTree

# THE SHORE AND THE EDGE: the flat beach by the wreck and the terraces up to the
# meadow, and the island's edge, sloping away under the clouds.
#
#   godot --path . --script res://tests/RENDER_shore_and_edge.gd -- --out=/some/folder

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
			enviro.hour = 11.0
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
			var shore := wreck + up * 12.0
			var side := up.cross(Vector3.UP)
			var out_way := Vector3(cos(1.3), 0.0, sin(1.3))
			var lip := out_way * 1040.0
			lip.y = world.call(&"height_at", lip, 0.0)
			var down := out_way * 1120.0
			down.y = world.call(&"height_at", down, 0.0)
			# The one river round the island: two places on it, from the air and from its bank.
			var field: IslandField = world.call(&"get_field")
			var river: FlowTerrain.River = null
			for isl in field.islands_at(0.0, 0.0):
				river = field.flows_for(isl).rivers[0]
			var shots_river: Array = []
			for part in [0.08, 0.55]:
				var i := int(float(river.points.size()) * part)
				var on := Vector3(river.points[i].x, river.bed[i], river.points[i].y)
				var along := Vector3(river.points[i + 12].x - river.points[i].x, 0.0, river.points[i + 12].y - river.points[i].y).normalized()
				shots_river.append(["river_%d_from_the_air" % shots_river.size(), on - along * 70.0 + Vector3(0, 55.0, 0), on + along * 40.0])
				shots_river.append(["river_%d_from_its_bank" % shots_river.size(), on - along * 26.0 + along.cross(Vector3.UP) * 6.0 + Vector3(0, 3.0, 0), on + along * 30.0])
			_shots = [
				["0_terraces_from_over_the_water", wreck - up * 25.0 + Vector3(0, 38.0, 0), wreck + up * 95.0 + Vector3(0, 8.0, 0)],
				["1_terraces_from_the_air_beside", wreck + up * 70.0 + side * 110.0 + Vector3(0, 45.0, 0), wreck + up * 85.0 + Vector3(0, 8.0, 0)],
				["5_the_slope_from_the_air", out_way * 960.0 + out_way.cross(Vector3.UP) * 260.0 + Vector3(0, 60.0, 0), out_way * 1150.0 + Vector3(0, -50.0, 0)],
			] + shots_river
			_step = 0
			_wait = 2
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var shot: Array = _shots[_step / 2]
	if _step % 2 == 0:
		_look(explorer, shot[1], shot[2])
		_wait = 300
	else:
		root.get_texture().get_image().save_png(_out.path_join(String(shot[0]) + ".png"))
		print("glade: ", shot[0])
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
