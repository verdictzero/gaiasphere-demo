extends SceneTree

# THE RINGS round a meadow (Flora.meadow_edge): the meadow's grass, the band of
# ferns round it, and the wood of trees and bushes beyond. At the meadow by the
# wreck, along the bearing where the wood behind it is thickest: from out in the
# meadow looking at the wood, stood in the ferns, stood in the wood looking back
# out, and from above across all three.
#
#   godot --path . --script res://tests/RENDER_rings.gd -- --out=/some/folder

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
			var glade := Flora.glade()
			var mid2 := Vector2(glade.x, glade.y)
			var dir := Vector2.RIGHT
			var best_wood := -1.0
			for i in 16:
				var d := Vector2.from_angle(TAU * float(i) / 16.0)
				var wood := 0.0
				for r: float in [glade.z + 15.0, glade.z + 35.0, glade.z + 60.0]:
					var p: Vector2 = mid2 + d * r
					var sm: Dictionary = field.sample(p.x, p.y)
					if bool(sm.get("on_land", false)) and Flora.meadow_edge(p.x, p.y) > 5.0 and flows.dune(p.x, p.y) <= 0.0:
						wood += float(sm.get("forest", 0.0))
				if wood > best_wood:
					best_wood = wood
					dir = d
			# Where the meadow's edge is along that bearing.
			var r0 := 0.0
			while r0 < glade.z * 2.0 and Flora.meadow_edge(mid2.x + dir.x * r0, mid2.y + dir.y * r0) < 0.0:
				r0 += 1.0
			var rim := mid2 + dir * r0
			var side := Vector2(-dir.y, dir.x)
			print("rings: the meadow's edge %d m out (reach %d), wood behind %.2f" % [r0, glade.z, best_wood / 3.0])
			explorer.flying = true
			_shots = [
				["0_from_the_meadow", at.call(rim - dir * 22.0, 1.7), at.call(rim + dir * 15.0, 1.5)],
				["1_in_the_ferns", at.call(rim + dir * 9.0 - side * 12.0, 1.7), at.call(rim + dir * 11.0 + side * 15.0, 0.8)],
				["2_from_the_wood", at.call(rim + dir * 45.0, 1.7), at.call(rim - dir * 5.0, 1.0)],
				["3_from_above", at.call(rim - dir * 30.0, 22.0), at.call(rim + dir * 25.0, 0.0)],
				["4_straight_down", at.call(rim + dir * 10.0, 38.0), at.call(rim + dir * 10.5, 0.0)],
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
		print("rings: ", shot[0])
		if _step / 2 == _shots.size() - 1:
			quit(0)
			return true
	_step += 1
	return false
