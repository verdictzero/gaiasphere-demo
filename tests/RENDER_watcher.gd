extends SceneTree

# THE WATCHER, LOOKED AT (no island: a floor at night, some posts to hide
# behind): searching, and then with the player in its beam. To
# renders/watcher_0.png (searching), _1 (it has seen you), _2 (its eye, near),
# _3 (edge on) and _4 (from three quarters).
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_watcher.gd

var _n := 0
var _watcher: Watcher
var _me: CharacterBody3D
var _cam: Camera3D
var _fired_at := -1
var _gathered := false


func _initialize() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.012, 0.016, 0.03)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.3, 0.36, 0.5)
	env.environment.ambient_light_energy = 0.25
	env.environment.glow_enabled = true
	root.add_child(env)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-40, 60, 0)
	moon.light_energy = 0.25
	moon.light_color = Color(0.55, 0.68, 1.0)
	root.add_child(moon)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(600, 1, 600)
	shape.shape = bs
	body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.3, 0.2)
	bm.material = mat
	floor_mesh.mesh = bm
	body.add_child(floor_mesh)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	for i in 14:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.35
		cyl.bottom_radius = 0.45
		cyl.height = 14.0
		post.mesh = cyl
		root.add_child(post)
		post.global_position = Vector3(-30.0 + 9.0 * (i % 7), 7.0, 30.0 + 14.0 * (i / 7))
	_me = CharacterBody3D.new()
	_me.name = "Explorer"
	root.add_child(_me)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	root.add_child(_cam)
	_watcher = Watcher.new()
	_watcher.explorer_path = ^"../Explorer"
	_watcher.enviro_path = ^""
	_watcher.world_path = ^""
	_watcher.always = true
	_watcher.stands_off = Vector2(34.0, 34.0)
	root.add_child(_watcher)
	_watcher.fired.connect(func() -> void:
		_fired_at = _n
		print("watcher: FIRED at frame %d, at %s (the player is at %s)" % [_n, _watcher.get("_ray_to"), _me.global_position]))


func _process(_d: float) -> bool:
	_n += 1
	if _fired_at > 0 and _n == _fired_at + 3:
		root.get_texture().get_image().save_png("res://renders/watcher_6_ray.png")
	if float(_watcher.get("_ray_charge")) > 2.0 and not _gathered:
		_gathered = true
		root.get_texture().get_image().save_png("res://renders/watcher_6_gathering.png")
	if _n == 2:
		_watcher.global_position = Vector3(0, -0.1, -34)
		_watcher.set("_placed", true)
		_watcher.set("_move_in", 9999.0)
		_watcher.presence = 1.0
	if _n > 2 and _n < 200:
		_watcher.global_position = Vector3(0, -0.1, -34)
		# (Half there, to begin with: coming out of its noise, at its full height.)
		_watcher.presence = 0.5 if _n < 40 else 1.0
		# (Searching: its spot held well off to one side.)
		_watcher.set("_spot", Vector3(14, 0, -10))
		_watcher.set("_goal", Vector3(14, 0, -10))
		_cam.look_at_from_position(Vector3(-6, 2.0, 14), Vector3(2, 8.5, -34))
	if _n == 38:
		root.get_texture().get_image().save_png("res://renders/watcher_coming.png")
	if _n == 120:
		root.get_texture().get_image().save_png("res://renders/watcher_0.png")
	if _n >= 200 and _n < 420:
		_watcher.global_position = Vector3(0, -0.1, -34)
		_watcher.presence = 1.0
		_watcher.set("_move_in", 9999.0)
		if _n < 215:
			_watcher.set("_spot", _me.global_position)
		_cam.look_at_from_position(Vector3(-16, 5.0, 22), Vector3(2, 8.5, -34))
	if _n == 330:
		print("watcher: seeing %s" % _watcher.seeing)
		root.get_texture().get_image().save_png("res://renders/watcher_1.png")
	if _n == 331:
		_cam.fov = 17.0
	if _n == 350:
		root.get_texture().get_image().save_png("res://renders/watcher_2.png")
		# From the side, and from three quarters: the slab left as it stands.
		_cam.fov = 40.0
	if _n > 350:
		_watcher.global_position = Vector3(0, -0.1, -34)
		_watcher.presence = 1.0
		_watcher.set("_move_in", 9999.0)
		var from := Vector3(30, 5.0, -34) if _n < 380 else Vector3(20, 5.0, -14)
		_cam.look_at_from_position(from, Vector3(0, 8.5, -34))
	if _n == 378:
		root.get_texture().get_image().save_png("res://renders/watcher_3_side.png")
	if _n == 400:
		root.get_texture().get_image().save_png("res://renders/watcher_4_three_quarter.png")
	# What its light throws on the ground, from over it.
	if _n > 400:
		_watcher.set("_spot", Vector3(3, 0, -14))
		_watcher.set("_goal", Vector3(3, 0, -14))
		_cam.look_at_from_position(Vector3(3, 16, -5), Vector3(3, 0, -15))
	if _n == 440:
		root.get_texture().get_image().save_png("res://renders/watcher_5_cookie.png")
		return true
	return false
