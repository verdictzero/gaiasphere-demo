extends SceneTree

# THE DEEP CAVE in the whole world (the user: "lets make caves MUCH more
# complex, multiple enterances, going WAY deep, deeper you go the darker it is,
# also move the gazebotanium crystals to the cave, more crystals the deeper you
# go, i want the player to have to use the flashlight"). Two of the further
# ways in from out in front; then down in it, each place seen WITHOUT the torch
# and WITH it: the Cathedral, a passage far down, the Heart at the bottom. Each
# frame's brightness is measured: without the torch the deep is all but black
# (what shows is the crystals' own glow), with it the rock is seen. And the
# player, set down in the Heart, stands on its floor.
#
#   godot --path . --script res://tests/RENDER_cave_deep.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _fails := 0
var _off := Vector3.ZERO
var _field: IslandField
var _lit := {}               # shot -> its mean brightness
var _from := Vector3.ZERO

# [name, from, to (each along, aside, drop, up), torch]
const TOUR := [
	["cathedral", [296, -24, 80, 2.0], [318, -34, 80, 5.0]],
	["run_down", [352, -72, 95, 1.6], [372, -92, 102, 1.4]],
	["crystal_vaults", [283, -196, 134, 2.0], [296, -204, 134, 2.5]],
	["heart", [358, -112, 165, 2.0], [378, -126, 165, 5.0]],
]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _check(what: String, ok: bool, detail := "") -> void:
	print("cave deep: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _sys(p: Array) -> Vector3:
	return _field.cave_point(p[0], p[1], p[2]) + _off + Vector3.UP * float(p[3])


func _view(from: Vector3, to: Vector3) -> void:
	var explorer := _scene.get_node("Explorer")
	var cam := root.get_camera_3d()
	explorer.flying = true
	explorer.velocity = Vector3.ZERO
	explorer.global_position = from - Vector3.UP * cam.position.y
	var d := to - from
	explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _torch(on: bool) -> void:
	(root.get_camera_3d().get_node("Flashlight") as Light3D).visible = on


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(_out.path_join("deep_" + name + ".png"))
	# (The view itself, not the bars and the hotbar at the foot of it.)
	var small := img.get_region(Rect2i(0, 0, img.get_width(), int(img.get_height() * 0.7)))
	small.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in small.get_height():
		for x in small.get_width():
			sum += small.get_pixel(x, y).get_luminance()
	_lit[name] = sum / float(small.get_width() * small.get_height())
	print("cave deep: %s   (brightness %.3f, gloom %.2f)" % [name, _lit[name], Enviro.gloom])


## Out in front of way in `k`, looking in.
func _door(k: int) -> void:
	var way: Dictionary = _field.cave_ways()[k]
	var at: PackedVector3Array = way["at"]
	var ahead: Vector2 = (way["ahead"] as PackedVector2Array)[0]
	_view(at[0] + _off + Vector3.UP * 2.2 - Vector3(ahead.x, 0, ahead.y) * 10.0, at[12] + _off + Vector3.UP * 1.5)


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover") and (_scene.get_node("Cave") as Cave).built:
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 10.5
			enviro.set_weather("clear", 0.0)
			_field = _scene.get_node("GaiaSphere").call(&"get_field")
			_off = (_scene.get_node("Cave") as Node3D).position
			_door(2)
			_step = 0
			_wait = 260
		return false
	_wait -= 1
	if _wait > 0:
		return false
	match _step:
		0:
			_shot("way_in_3")
			_door(4)
			_wait = 200
		1:
			_shot("way_in_5")
			_view(_sys(TOUR[0][1]), _sys(TOUR[0][2]))
			_wait = 240
		_:
			var k := (_step - 2) / 2
			var lit := (_step - 2) % 2 == 1
			if k < TOUR.size():
				_shot("%s_%s" % [TOUR[k][0], "torch" if lit else "dark"])
				if not lit:
					_torch(true)
					_wait = 40
				else:
					_torch(false)
					if k + 1 < TOUR.size():
						_view(_sys(TOUR[k + 1][1]), _sys(TOUR[k + 1][2]))
						_wait = 200
					else:
						explorer.flying = false
						_from = _sys([370, -120, 165, 0.0])
						explorer.global_position = _from + Vector3.UP * 1.0
						explorer.velocity = Vector3.ZERO
						_wait = 150
			else:
				var y: float = explorer.global_position.y
				_check("in the Heart, 165 m down, the player stands on its floor", absf(y - _from.y) < 0.8, "(%.2f over the floor)" % (y - _from.y))
				_check("out at a way in it is day", float(_lit["way_in_3"]) > 0.06, "(%.3f)" % float(_lit["way_in_3"]))
				for spot: Array in TOUR:
					var dark := float(_lit["%s_dark" % spot[0]])
					var torch := float(_lit["%s_torch" % spot[0]])
					_check("%s: all but black without the torch, seen with it" % spot[0], dark < 0.03 and torch > maxf(dark * 3.0, 0.03), "(%.3f without, %.3f with)" % [dark, torch])
				_check("deep down the sky's light is all gone", Enviro.gloom > 0.98, "(gloom %.2f)" % Enviro.gloom)
				print("cave deep: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
				return true
	_step += 1
	return false
