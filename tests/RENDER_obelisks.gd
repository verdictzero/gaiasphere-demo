extends SceneTree

# THE OBELISKS IN THE WORLD: the henge on the islet, the spires along the land
# bridge to it, and a few of the ruins.
#
#   godot --path . --script res://tests/RENDER_obelisks.gd -- --out=/some/folder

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
			var stones: Array = _scene.get_node("Obelisks").stones
			var world := _scene.get_node("GaiaSphere")
			var field: IslandField = world.call(&"get_field")
			var middle := SwordStone.site(field)
			var mid := Vector3(middle.x, 0.0, middle.y)
			mid.y = world.call(&"height_at", mid, 0.0)
			explorer.flying = true
			Vitals.debug = true
			var flows: FlowTerrain = null
			for isl in field.islands_at(0.0, 0.0):
				flows = field.flows_for(isl)
			var ends := flows.causeway_ends()
			var a := Vector3(ends[0].x, mid.y, ends[0].y)
			var b := Vector3(ends[1].x, mid.y, ends[1].y)
			var along := (b - a).normalized()
			# Two ruins: the nearest standing one to the middle outside the mere, and a fallen one.
			var ruins: Array = []
			for stone: Dictionary in stones:
				if String(stone["of"]) == "ruin":
					ruins.append(stone)
			ruins.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return (p["where"] as Vector2).length() < (q["where"] as Vector2).length())
			_shots = [
				["obelisks_0_henge_from_above", mid + Vector3(26, 30, 26), mid + Vector3(0, 5, 0)],
				["obelisks_1_henge_from_inside", mid + Vector3(3, 2.0, 2), mid + Vector3(-16, 7.5, -2)],
				["obelisks_2_the_way_from_the_shore", b + along * 6.0 + Vector3(0, 4.5, 0), a + Vector3(0, 3, 0)],
				["obelisks_3_the_way_from_the_air", (a + b) * 0.5 + along.cross(Vector3.UP) * 55.0 + Vector3(0, 38, 0), (a + b) * 0.5],
			]
			for k in mini(3, ruins.size()):
				var at: Vector3 = (ruins[k]["at"] as Transform3D).origin
				var off := Vector3(cos(float(k) * 2.1), 0, sin(float(k) * 2.1))
				_shots.append(["obelisks_%d_a_ruin" % (4 + k), at + off * 14.0 + Vector3(0, 5.0, 0), at + Vector3(0, 2.5, 0)])
			_step = 0
			_wait = 2
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var shot: Array = _shots[_step / 2]
	if _step % 2 == 0:
		_look(explorer, shot[1], shot[2])
		_wait = 260
	else:
		root.get_texture().get_image().save_png(_out.path_join(String(shot[0]) + ".png"))
		print("glade: ", shot[0])
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
