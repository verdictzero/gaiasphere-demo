extends SceneTree

# THE TITLE SCREEN'S PHOTOGRAPH: the forest from among its trees, looking toward
# a low sun so its light comes through the firs in shafts, at the highest
# settings, with nothing of the game's own drawn over it. Several places and
# hours, to renders/title_bg_<n>.png: the best is made branding/title_bg.jpg.
#
#   godot --path . --resolution 1920x1080 --script res://tests/RENDER_title_bg.gd

# (The first, which is the title's: late enough in the morning that the sun stands
# above the nearer crowns, where there are gaps for it.)
const HOURS := [8.9, 8.4, 17.2, 7.9, 16.6, 8.8]

var _scene: Node
var _cam: Camera3D
var _n := -1
var _shot := 0
var _spots: Array = []
var _base := 0             # (ONLY=n in the environment: that one picture alone)


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	# (The picture is 1920 x 1080 whatever the window was opened at.)
	DisplayServer.window_set_size(Vector2i(1920, 1080))


func _ground(x: float, z: float) -> float:
	return float(_scene.get_node("GaiaSphere").call(&"height_at", Vector3(x, 0, z), 0.0))


func _place() -> void:
	var enviro := _scene.get_node("Enviro")
	enviro.set("hour", HOURS[(_shot + _base) % HOURS.size()])
	var at: Vector2 = _spots[_shot]
	var eye := Vector3(at.x, _ground(at.x, at.y) + 1.75, at.y)
	_cam.global_position = eye
	(_scene.get_node("Explorer") as Node3D).global_position = eye
	_n = 0


func _process(_d: float) -> bool:
	var ex: Node3D = _scene.get_node("Explorer")
	if _n < 0 and _spots.is_empty():
		if not ex.arrived or _scene.has_node("LoadingCover"):
			return false
		var enviro := _scene.get_node("Enviro")
		enviro.advance = false
		enviro.set_weather("clear", 0.0)
		var menu: GraphicsMenu = _scene.get_node("GraphicsMenu")
		menu.values.merge(GraphicsMenu.preset("DESKTOP", 5), true)
		menu.values["god_rays"] = true
		# (The picture's own size, whatever this machine's settings were left at: a
		# window of another size is what the picture comes out at.)
		menu.values["window_mode"] = 0.0
		menu.values["window_size"] = 4.0
		menu.values["dof"] = false
		menu.apply()
		# EVERYTHING AT ITS FINEST, NO HAND-OVERS IN THE PICTURE. As the game is
		# played, a tree a little way off is a coarser tree and one further off a
		# flat picture of one, the grass thins with distance, the ground coarsens.
		# For the photograph none of that: every tree, fern, bush and rock in view
		# is its full model out to 260 m (as far as can be seen through a wood),
		# the grass is at full count to the edge of where it is drawn, and the
		# ground is at its finest for a long way round.
		var flora: Flora = _scene.get_node("Flora")
		for layer: Dictionary in flora.get("_layers"):
			if String(layer["name"]) == "grass":
				var reach := float(layer["radius"]) * 1.2
				layer["radius"] = reach
				var blades := flora.get("_blades") as ShaderMaterial
				if blades != null:
					blades.set_shader_parameter("thin_start", reach * 0.93)
					blades.set_shader_parameter("thin_end", reach * 0.97)
					blades.set_shader_parameter("fade_start", reach * 0.97)
					blades.set_shader_parameter("fade_end", reach * 0.995)
					blades.set_shader_parameter("keep_share", 1.0)
			else:
				var far := 260.0 if String(layer["name"]) == "trees" else maxf(float(layer["radius"]) * 1.5, 220.0)
				var dists: Array = []
				for k in (layer["dists"] as Array).size():
					dists.append(far + float(k))
				layer["dists"] = dists
				layer["radius"] = far + float(dists.size()) + 20.0
				if layer.has("cross_reach"):
					layer["cross_reach"] = float(layer["radius"]) * 1.3
			layer["rebin"] = true
		# (The banks of fog that catch the low sun are most of this picture. In the
		# game none is drawn near the eye, where its flat sheets would show as you
		# move; in a photograph nothing moves, so here they are let stand close.)
		var banks := _scene.get_node_or_null("FogPatches")
		if banks != null and banks.get("_mat") != null:
			(banks.get("_mat") as ShaderMaterial).set_shader_parameter("near_start", 0.0)
			(banks.get("_mat") as ShaderMaterial).set_shader_parameter("near_end", 0.01)
		var world := _scene.get_node("GaiaSphere")
		var lods := PackedFloat32Array()
		for d: float in world.get("lod_distances"):
			lods.append(d * 2.5)
		world.set("lod_distances", lods)
		menu.values["cliff_lod"] = 10.0
		menu.values["cliff_far"] = 4000.0
		for hidden in ["Vitals", "Inventory", "MapMenu", "Watermark", "TouchLayer", "UniTruck"]:
			var node := _scene.get_node_or_null(hidden)
			if node != null:
				node.set("visible", false)
		ex.set("flying", true)
		# Deep wood on easy ground, well in from the edge, a way apart from each other.
		var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
		var isl: IslandField.Island = field.island_in_cell(field.hub_cell())
		var rng := RandomNumberGenerator.new()
		rng.seed = 2027
		while _spots.size() < HOURS.size():
			var a := rng.randf() * TAU
			var p := isl.center + Vector2(cos(a), sin(a)) * rng.randf_range(520.0, 900.0)
			var s := field.sample(p.x, p.y)
			if not bool(s.get("on_land", false)) or float(s.get("forest", 0.0)) < 0.97 or float(s.get("slope", 1.0)) > 0.03 \
					or float(s.get("flow_weight", 0.0)) > 0.05 or float(s.get("flatten", 0.0)) > 0.05:
				continue
			var near := false
			for q: Vector2 in _spots:
				near = near or q.distance_to(p) < 150.0
			if not near:
				_spots.append(p)
		if OS.has_environment("ONLY"):
			_base = int(OS.get_environment("ONLY"))
			_spots = [_spots[_base]]
		_cam = Camera3D.new()
		_cam.far = 6000.0
		_cam.fov = 62.0
		_scene.add_child(_cam)
		_cam.make_current()
		_place()
		return false
	_n += 1
	if _n == 6:
		# THE SUN IN THE UPPER RIGHT OF THE PICTURE, THROUGH A GAP IN THE TREES, so its
		# light comes down through the wood in shafts and flares in the lens. The eye
		# is turned so the sun stands a quarter of the way in from the right and a
		# quarter of the way down from the top; and it is moved about (a few steps
		# any way) until the line from it to the sun passes no tree's crown: a gap.
		var sun: Vector3 = _scene.get_node("Enviro").get("sun_dir")
		var flora: Flora = _scene.get_node("Flora")
		var base := _cam.global_position
		var found := false
		for ring in 26:
			for k in (1 if ring == 0 else 14):
				var a := TAU * float(k) / 14.0 + float(ring) * 0.37
				var at := base + Vector3(cos(a), 0, sin(a)) * float(ring) * 1.5
				at.y = _ground(at.x, at.z) + 1.75
				if not bool(flora.call(&"tree_shade", at, sun, 120.0)) and flora.call(&"tree_on", at, Vector3(cos(a), 0, sin(a)), 1.5).is_empty():
					_cam.global_position = at
					(_scene.get_node("Explorer") as Node3D).global_position = at
					found = true
					break
			if found:
				break
		print("title: a gap to the sun %s, %.1f m from where the picture was to be taken" % ["found" if found else "NOT found", _cam.global_position.distance_to(base)])
		var bearing := atan2(sun.x, sun.z)
		var height := asin(clampf(sun.y, -1.0, 1.0))
		# (The view is 62 degrees tall and about 94 wide: a quarter in from the right
		# is 23 degrees right of the middle, a quarter down from the top 15 above it.)
		var yaw := bearing + deg_to_rad(23.0)
		var pitch := height - deg_to_rad(15.0)
		_cam.look_at(_cam.global_position + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)))
	if _n == 150:
		var picture := root.get_viewport().get_texture().get_image()
		print("title: the picture is %d x %d" % [picture.get_width(), picture.get_height()])
		picture.save_png("res://renders/title_bg_%d_fine.png" % (_shot + _base))
		print("title: shot %d at %s, %.1f h" % [_shot, _spots[_shot], HOURS[_shot % HOURS.size()]])
		_shot += 1
		if _shot >= _spots.size():
			quit(0)
			return true
		_place()
	return false
