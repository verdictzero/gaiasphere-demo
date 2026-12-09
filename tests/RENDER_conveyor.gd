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
	[Vector3(-9, 11, 24), Vector3(12, 1.5, 2), "conveyor_yard"],
	[Vector3(20, 22, 30), Vector3(14, 0, 0), "conveyor_above"],
	[Vector3(9.5, 3.2, -4.5), Vector3(3, 2.6, 1.5), "conveyor_bridge"],
	[Vector3(11, 4.2, 11.5), Vector3(17, 1.8, 6), "conveyor_splitter"],
	[Vector3(4.5, 2.9, 3.5), Vector3(0, 2.0, 0), "conveyor_producer"],
	[Vector3(9.5, 3.4, -12.5), Vector3(14, 2.0, -16), "conveyor_backed_up"],
	[Vector3(30, 5.5, 22), Vector3(24, 3.5, 13), "conveyor_ramp"],
	[Vector3(26, 9, 0.01), Vector3(26, 0, 0), "conveyor_down"],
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
		print("conveyor: made %d, riding %d, A %d, B %d" % [c.made, c.riding(), (_yard.get(&"taker_a") as Conveyor.Part).count, (_yard.get(&"taker_b") as Conveyor.Part).count])
	if _f < 4:
		return false
	var i := (_f - 4) / 4
	if i >= _views.size():
		quit()
		return true
	if (_f - 4) % 4 == 0:
		_cam.look_at_from_position(_views[i][0], _views[i][1])
	if (_f - 4) % 4 == 3:
		root.get_texture().get_image().save_png(_out + _views[i][2] + ".png")
	return false
