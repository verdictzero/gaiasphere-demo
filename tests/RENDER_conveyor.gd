extends SceneTree

# THE CONVEYOR TEST, drawn: the yard run on for a while (so the belts are
# loaded and consumer B's has begun to back up), then pictures from a few
# places. Pictures to --out=DIR.
#
#   xvfb-run ... godot --path . --rendering-method mobile --script res://tests/RENDER_conveyor.gd -- --out=DIR

var _out := "user://"
var _f := 0
var _yard: Node3D
var _cam: Camera3D
var _views := [
	[Vector3(-22, 24, 52), Vector3(30, 1.5, 0), "conveyor_yard"],
	[Vector3(35, 70, 40), Vector3(35, 0, 0), "conveyor_above"],
	[Vector3(22, 6, -6), Vector3(8, 4, 0), "conveyor_bridge"],
	[Vector3(22, 9, 30), Vector3(31, 2, 14), "conveyor_splitter"],
	[Vector3(16, 4, 12), Vector3(6, 1.6, 0), "conveyor_producer"],
	[Vector3(-4, 6, 20), Vector3(8, 2.0, 32), "conveyor_backed_up"],
	[Vector3(58, 8, -2), Vector3(44, 4, -6), "conveyor_ramp"],
	[Vector3(26, 5, -22), Vector3(8, 3.5, -12), "conveyor_legs"],
	[Vector3(20, 14, -60), Vector3(40, 2, -34), "conveyor_stores"],
]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6) + "/"
	_yard = (load("res://scenes/SCENE_conveyor_test.tscn") as PackedScene).instantiate()
	root.add_child(_yard)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 2:
		_yard.set_process(false)
		_cam = _yard.get(&"_cam")
		var c: Conveyor = _yard.get(&"conveyor")
		for i in 60 * 150:
			c.advance(1.0 / 60.0)
		# (Someone the player's size, 1.8 m, standing by the first belt and by the storage.)
		for at: Vector3 in [Vector3(9, 0, 3), Vector3(20, 0, -29)]:
			var who := MeshInstance3D.new()
			var body := CapsuleMesh.new()
			body.radius = 0.35
			body.height = Conveyor.PLAYER_TALL
			var paint := StandardMaterial3D.new()
			paint.albedo_color = Color(1.0, 0.85, 0.1)
			body.material = paint
			who.mesh = body
			who.position = at * Conveyor.SCALE + Vector3(0, Conveyor.PLAYER_TALL * 0.5, 0)
			_yard.add_child(who)
		print("conveyor: made %d, riding %d, A %d, B %d" % [c.made, c.riding(), (_yard.get(&"taker_a") as Conveyor.Part).count, (_yard.get(&"taker_b") as Conveyor.Part).count])
	if _f < 4:
		return false
	var i := (_f - 4) / 4
	if i >= _views.size():
		quit()
		return true
	if (_f - 4) % 4 == 0:
		_cam.look_at_from_position((_views[i][0] as Vector3) * Conveyor.SCALE, (_views[i][1] as Vector3) * Conveyor.SCALE)
	if (_f - 4) % 4 == 3:
		root.get_texture().get_image().save_png(_out + _views[i][2] + ".png")
	return false
