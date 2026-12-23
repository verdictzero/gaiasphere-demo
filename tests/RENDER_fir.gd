extends SceneTree

# THE FIRS, LOOKED AT: the meshes tools/build_fir.py makes, in the game's own
# materials, under a sun that casts shadows.
#
#   sheet_*    every tree, and every young one, side by side, the nearest level
#              (a post as tall as the player among the young ones)
#   cards      the same, as their far cards: one mesh, one sheet of pictures
#   near_*     standing by a small fir, under a middling one, among saplings
#   whole_*    some of them whole, from the ground
#   levels_*   every level of a few firs in a row, nearest on the left, the far
#              card on the right: to see that they are the same tree
#   wood       a stand of them at the levels they would be drawn at by distance,
#              with thickets of young ones
#
#   godot --path . --script res://tests/RENDER_fir.gd -- --out=/some/folder [--only=near]

var _out := "."
var _only := ""
var _n := 0
var _shot := 0
var _cam: Camera3D
var _sun: DirectionalLight3D
var _firs := {}           # name -> {"lods", "cards": the layer's far cards, "kind": its place in the layer}
var _made: Array = []
var _shots: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		if a.begins_with("--only="):
			_only = a.trim_prefix("--only=")
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42, 65, 0)
	_sun.light_energy = 1.35
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 120.0
	root.add_child(_sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.74, 0.88)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.7, 0.85)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.2, 0.24, 0.13)
	soil.roughness = 1.0
	ground.material_override = soil
	root.add_child(ground)
	var flora := Flora.new()
	flora._build_layers()
	for layer in flora._layers:
		var names: Array = Flora.FIRS if String(layer["name"]) == "trees" else (Flora.YOUNG_FIRS if String(layer["name"]) == "young" else [])
		for k in names.size():
			_firs[names[k]] = {"lods": layer["kinds"][k]["lods"], "cards": layer["far_cards"], "kind": k}
	flora.free()
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 1200.0
	root.add_child(_cam)
	_cam.make_current()
	_shots = [
		["sheet_trees", _sheet.bind(Flora.FIRS, 15.0, false)],
		["sheet_young", _sheet.bind(Flora.YOUNG_FIRS, 5.2, false)],
		["cards_trees", _sheet.bind(Flora.FIRS, 15.0, true)],
		["cards_young", _sheet.bind(Flora.YOUNG_FIRS, 5.2, true)],
		["near_small", _near.bind("fir_small_a", Vector3(2.6, 1.7, 3.4), Vector3(0.2, 2.3, 0))],
		["near_under", _near.bind("fir_medium_a", Vector3(1.4, 1.7, 2.6), Vector3(-0.6, 6.5, -0.8))],
		["near_sapling", _near.bind("fir_sapling_b", Vector3(1.3, 1.5, 1.9), Vector3(0, 0.9, 0))],
		["near_young", _near.bind("fir_young_c", Vector3(3.6, 1.7, 4.4), Vector3(0, 2.8, 0))],
		["whole_small", _near.bind("fir_small_d", Vector3(11.5, 1.7, 11.0), Vector3(0, 6.2, 0))],
		["whole_medium", _near.bind("fir_medium_c", Vector3(17, 1.7, 15), Vector3(0, 9.5, 0))],
		["whole_fork", _near.bind("fir_medium_d", Vector3(19, 1.7, 17), Vector3(0, 12.0, 0))],
		["whole_snag", _near.bind("fir_giant_c", Vector3(30, 1.7, 27), Vector3(0, 19.0, 0))],
		["levels_small", _levels.bind(["fir_small_a", "fir_medium_c"], 14.0, 46.0)],
		["levels_tall", _levels.bind(["fir_tall_a", "fir_giant_c"], 14.0, 46.0)],
		["levels_young", _levels.bind(["fir_sapling_d", "fir_young_d"], 7.0, 10.0)],
		["match_tall", _match.bind("fir_tall_a", 65.0)],
		["match_small", _match.bind("fir_small_b", 65.0)],
		["match_front", _match.bind("fir_tall_a", -160.0)],
		["match_side", _match.bind("fir_medium_a", -80.0)],
		["wood", _wood],
		["thicket", _thicket],
	]


func _clear() -> void:
	for n: Node in _made:
		n.queue_free()
	_made.clear()


func _put(mesh: Mesh, at: Vector3, turn := 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation.y = turn
	root.add_child(mi)
	_made.append(mi)


## A fir's far card, as the game draws it: the layer's one card mesh, told which
## kind it is by its instance's custom data.
func _card(fir: String, at: Vector3, size := 1.0, turned := false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _firs[fir]["cards"][0]
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	mm.set_instance_custom_data(0, Color(float(_firs[fir]["kind"]), -1.0 if turned else 1.0, 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.custom_aabb = AABB(at - Vector3(20, 5, 20), Vector3(40, 70, 40))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	_made.append(mmi)


func _post(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.45, 1.8, 0.25)
	mi.mesh = box
	mi.position = at + Vector3(0, 0.9, 0)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.8, 0.25, 0.2)
	mi.material_override = red
	root.add_child(mi)
	_made.append(mi)


func _near(fir: String, eye: Vector3, at: Vector3) -> void:
	_put(_firs[fir]["lods"][0], Vector3.ZERO)
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 70.0
	_cam.look_at_from_position(eye, at)


## Every fir of a list, side by side, two rows of them: the nearest level, or
## (`far`) its far card.
func _sheet(names: Array, apart: float, far: bool) -> void:
	var per := (names.size() + 1) / 2
	var tall := 0.0
	for fir: String in names:
		tall = maxf(tall, float(Flora.FirData.HEIGHTS[fir]))
	for i in names.size():
		var fir: String = names[i]
		var at := Vector3((float(i % per) - float(per - 1) * 0.5) * apart, 0.0 if i < per else tall * 1.12, 0.0)
		if far:
			_card(fir, at, 1.0, i % 2 == 1)
		else:
			_put(_firs[fir]["lods"][0], at)
		if tall < 10.0 and i % per == 0:
			_post(at + Vector3(-apart * 0.6, 0, 0))
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = tall * 2.3
	_cam.look_at_from_position(Vector3(0, tall * 1.1, 60), Vector3(0, tall * 1.1, 0))


func _levels(which: Array, apart: float, rise: float) -> void:
	var row := 0
	for fir: String in which:
		var meshes: Array = _firs[fir]["lods"]
		var x := -float(meshes.size()) * apart * 0.5
		for mesh: ArrayMesh in meshes:
			_put(mesh, Vector3(x, float(row) * rise, 0))
			x += apart
		_card(fir, Vector3(x, float(row) * rise, 0))
		row += 1
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = rise * 2.0
	# (From where the card takes over: the leaves are as full as they are there.)
	_cam.look_at_from_position(Vector3(0, rise * 0.96, 60), Vector3(0, rise * 0.96, 0))


## The last mesh of a fir on the left and its far card on the right, from where
## the one gives way to the other: they are to be the same tree.
func _match(fir: String, sun: float) -> void:
	_sun.rotation_degrees = Vector3(-42, sun, 0)
	var lods: Array = _firs[fir]["lods"]
	var tall := float(Flora.FirData.HEIGHTS[fir])
	_put(lods[lods.size() - 1], Vector3(-tall * 0.3, 0, 0))
	_card(fir, Vector3(tall * 0.3, 0, 0))
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 2.0 * rad_to_deg(atan(tall * 0.58 / Flora.TREE_MESH_REACH))
	_cam.look_at_from_position(Vector3(0, tall * 0.5, Flora.TREE_MESH_REACH), Vector3(0, tall * 0.5, 0))


func _wood() -> void:
	# A stand, each tree at the level its distance from the eye would give it,
	# and its young at theirs.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var eye := Vector3(0, 1.7, 0)
	for i in 300:
		var at := Vector3(rng.randf_range(-80, 80), 0, rng.randf_range(-170, -4))
		var fir: String = Flora.FIRS[rng.randi_range(0, Flora.FIRS.size() - 1)]
		var d := Vector2(at.x, at.z).length()
		if d < 60.0:
			_put(_firs[fir]["lods"][0 if d < 9.0 else (1 if d < 18.0 else (2 if d < 32.0 else 3))], at, rng.randf_range(0, TAU))
		else:
			_card(fir, at, rng.randf_range(0.85, 1.15), rng.randf() < 0.5)
	for i in 240:
		var at := Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-120, -3))
		var fir: String = Flora.YOUNG_FIRS[rng.randi_range(0, Flora.YOUNG_FIRS.size() - 1)]
		var d := Vector2(at.x, at.z).length()
		var lods: Array = _firs[fir]["lods"]
		if d < 44.0:
			_put(lods[mini(0 if d < 10.0 else (1 if d < 22.0 else 2), lods.size() - 1)], at, rng.randf_range(0, TAU))
		else:
			_card(fir, at, rng.randf_range(0.75, 1.2), rng.randf() < 0.5)
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 70.0
	_cam.look_at_from_position(eye, Vector3(0, 9, -40))


func _thicket() -> void:
	# Young firs about the feet of a few grown ones, as a walker sees them.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for at: Vector3 in [Vector3(-7, 0, -9), Vector3(6, 0, -13), Vector3(-1, 0, -22)]:
		_put(_firs[Flora.FIRS[rng.randi_range(4, 11)]]["lods"][1], at, rng.randf_range(0, TAU))
	for i in 46:
		var at := Vector3(rng.randf_range(-11, 11), 0, rng.randf_range(-20, -2.5))
		var fir: String = Flora.YOUNG_FIRS[rng.randi_range(0, Flora.YOUNG_FIRS.size() - 1) if rng.randf() < 0.4 else rng.randi_range(0, 3)]
		var lods: Array = _firs[fir]["lods"]
		var d := Vector2(at.x, at.z).length()
		var mi_at := _made.size()
		_put(lods[mini(0 if d < 10.0 else 1, lods.size() - 1)], at, rng.randf_range(0, TAU))
		(_made[mi_at] as Node3D).scale = Vector3.ONE * rng.randf_range(0.72, 1.22)
	_post(Vector3(1.5, 0, -6))
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 70.0
	_cam.look_at_from_position(Vector3(0, 1.7, 0), Vector3(0, 2.2, -10))


func _process(_d: float) -> bool:
	_n += 1
	if _n % 14 == 1:
		while _shot < _shots.size() and _only != "" and not String(_shots[_shot][0]).begins_with(_only):
			_shot += 1
		if _shot >= _shots.size():
			quit(0)
			return true
		_clear()
		_sun.rotation_degrees = Vector3(-42, 65, 0)
		(_shots[_shot][1] as Callable).call()
	if _n % 14 == 13:
		root.get_texture().get_image().save_png(_out.path_join("fir_%s.png" % String(_shots[_shot][0])))
		print("fir: ", _shots[_shot][0])
		_shot += 1
	return false
