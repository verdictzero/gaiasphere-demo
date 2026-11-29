extends SceneTree

# THE WATCHER IN THE WORLD: the island at night under a full moon, and it, from
# where the player stands, from nearer, and with its beam on the player.
# To the folder given.
#
#   godot --path . --script res://tests/RENDER_watcher_world.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _shots: Array = []
var _home := Vector3.ZERO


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
	var watcher: Watcher = _scene.get_node("Watcher")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover"):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.moon_phase = 0.5
			enviro.hour = 23.5
			enviro.set_weather("clear", 0.0)
			Vitals.debug = true
			# Up on the meadow, where there is room to see it.
			var glade := Flora.glade()
			var world := _scene.get_node("GaiaSphere")
			_home = Vector3(glade.x, 0.0, glade.y)
			_home.y = float(world.call(&"height_at", _home, 0.0)) + 1.7
			explorer.global_position = _home
			_step = 0
			_wait = 420               # (for night to be known, and for it to come up)
		return false
	# It is held where it came up, and does not move off.
	watcher.set("_move_in", 9999.0)
	_wait -= 1
	if _wait > 0:
		return false
	if _shots.is_empty():
		var at := watcher.global_position
		var eye := watcher.eye_at()
		var to_me := (_home - at)
		to_me.y = 0.0
		to_me = to_me.normalized()
		print("watcher: presence %.2f, %.0f m from the player" % [watcher.presence, at.distance_to(_home)])
		_shots = [
			["watcher_world_0_from_the_player", _home, eye - Vector3(0, 2.0, 0)],
			["watcher_world_1_nearer", at + to_me * 19.0 + to_me.cross(Vector3.UP) * 6.0 + Vector3(0, 2.2, 0), eye - Vector3(0, 2.5, 0)],
			["watcher_world_2_from_its_side", at + to_me.cross(Vector3.UP) * 22.0 + to_me * 9.0 + Vector3(0, 3.0, 0), eye - Vector3(0, 3.0, 0)],
		]
	var shot: Array = _shots[_step / 2]
	if _step % 2 == 0:
		_look(explorer, shot[1], shot[2])
		# (Kept from seeing or shying: the pictures are of it searching.)
		watcher.shy = 0.0
		_wait = 160
	else:
		root.get_texture().get_image().save_png(_out.path_join(String(shot[0]) + ".png"))
		print("watcher: ", shot[0], " seeing ", watcher.seeing)
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
