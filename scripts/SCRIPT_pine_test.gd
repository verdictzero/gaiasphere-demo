extends Node3D

# THE PINE YARD: the sixteen Scots pines of assets/pine on a bare floor, to walk among
# and into, under the game's own sky and wind.
#
#   godot --path . res://scenes/SCENE_pine_test.tscn
#
# W A S D and the mouse walk (Shift runs, Space jumps); F flies and lands (Space up,
# Ctrl or C down). C shows what can be walked into, L holds every tree at one level of
# detail in turn (then lets them go by distance again), T and G move the hour, M goes
# from a breeze to a storm. Esc frees the mouse and a click takes it again.

const TREES := ["pine_tall_a", "pine_tall_b", "pine_tall_c", "pine_tall_d", "pine_tall_e",
	"pine_crooked_a", "pine_crooked_b", "pine_crooked_c",
	"pine_wide_a", "pine_wide_b", "pine_wide_c", "pine_wide_d",
	"pine_wide_e", "pine_wide_f", "pine_wide_g", "pine_wide_h"]
const APART := 17.0
const WEATHERS := ["clear", "cloudy", "storm"]

var trees: Array[Node3D] = []
var _enviro: Enviro
var _me: CharacterBody3D
var _cam: Camera3D
var _label: Label
var _shapes: Node3D
var _flying := false
var _held := -1
var _weather := 0
# Where the levels of detail are measured from, was and is, and the way from one to the
# other, 0 to 1. On the island SCRIPT_flora.gd's `_lod_eye` keeps these.
var _eye_was := Vector3.ZERO
var _eye_now := Vector3.ZERO
var _eye_t := 1.0


func _ready() -> void:
	_enviro = Enviro.new()
	_enviro.hour = 15.5
	_enviro.advance = false
	_enviro.auto_weather = false
	_enviro.weather = "clear"
	add_child(_enviro)
	_floor()
	for i in TREES.size():
		var tree := (load("res://assets/pine/%s/%s.tscn" % [TREES[i], TREES[i]]) as PackedScene).instantiate() as Node3D
		tree.position = Vector3((i % 8 - 3.5) * APART, 0.0, -(i / 8) * APART * 1.4)
		add_child(tree)
		trees.append(tree)
		var sign := Label3D.new()
		sign.text = TREES[i]
		sign.position = tree.position + Vector3(0, 0.4, 2.2)
		sign.pixel_size = 0.006
		sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		add_child(sign)
	_walker()
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override(&"font_size", 15)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 5)
	layer.add_child(_label)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _floor() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2000, 2000)
	mi.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.13, 0.14, 0.1)
	gm.roughness = 1.0
	mi.material_override = gm
	ground.add_child(mi)
	add_child(ground)


func _walker() -> void:
	_me = CharacterBody3D.new()
	_me.position = Vector3(0, 0.1, 14)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	_me.add_child(cs)
	_cam = Camera3D.new()
	_cam.position.y = 1.65
	_cam.fov = 70.0
	_cam.far = 3000.0
	_me.add_child(_cam)
	add_child(_me)
	_cam.make_current()


## Every tree at level `lod`, whatever its distance (-1: by distance again).
func hold(lod: int) -> void:
	_held = lod
	for tree in trees:
		for i in 4:
			var mi := tree.get_node("LOD%d" % i) as MeshInstance3D
			if not mi.has_meta(&"was"):
				mi.set_meta(&"was", [mi.get_instance_shader_parameter(&"lod_in"), mi.get_instance_shader_parameter(&"lod_out"),
					mi.visibility_range_begin, mi.visibility_range_end])
			var was: Array = mi.get_meta(&"was")
			mi.visible = lod < 0 or i == lod
			mi.set_instance_shader_parameter(&"lod_in", was[0] if lod < 0 and was[0] != null else 0.0)
			mi.set_instance_shader_parameter(&"lod_out", was[1] if lod < 0 and was[1] != null else 0.0)
			mi.visibility_range_begin = float(was[2]) if lod < 0 else 0.0
			mi.visibility_range_end = float(was[3]) if lod < 0 else 0.0


## The capsules drawn over the trees, or taken away.
func show_shapes(on: bool) -> void:
	if _shapes != null:
		_shapes.queue_free()
		_shapes = null
	if not on:
		return
	_shapes = Node3D.new()
	add_child(_shapes)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.1, 0.9, 1.0, 0.4)
	mat.no_depth_test = true
	for tree in trees:
		for cs: CollisionShape3D in tree.find_children("*", "CollisionShape3D", false):
			var c := cs.shape as CapsuleShape3D
			var mi := MeshInstance3D.new()
			var m := CapsuleMesh.new()
			m.radius = c.radius
			m.height = c.height
			m.radial_segments = 16
			mi.mesh = m
			mi.material_override = mat
			_shapes.add_child(mi)
			mi.global_transform = cs.global_transform


func _process(delta: float) -> void:
	var at := get_viewport().get_camera_3d().global_position
	_eye_t = minf(_eye_t + delta / 0.6, 1.0)
	if _eye_t >= 1.0 and at.distance_to(_eye_now) > 1.0:
		_eye_was = _eye_now
		_eye_now = at
		_eye_t = 0.0
	RenderingServer.global_shader_parameter_set(&"lod_eye_was", Vector4(_eye_was.x, _eye_was.y, _eye_was.z, 0.0))
	RenderingServer.global_shader_parameter_set(&"lod_eye_now", Vector4(_eye_now.x, _eye_now.y, _eye_now.z, smoothstep(0.0, 1.0, _eye_t)))


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"lod_eye_now", Vector4(0, 0, 0, -1))        # (nobody's again)


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_me.rotation.y -= motion.relative.x * 0.0025
		_cam.rotation.x = clampf(_cam.rotation.x - motion.relative.y * 0.0025, -1.5, 1.5)
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		KEY_F:
			_flying = not _flying
		KEY_C:
			if not _flying or not Input.is_key_pressed(KEY_CTRL):
				show_shapes(_shapes == null)
		KEY_L:
			hold(_held + 1 if _held < 3 else -1)
		KEY_T:
			_enviro.hour = fposmod(_enviro.hour + 0.5, 24.0)
		KEY_G:
			_enviro.hour = fposmod(_enviro.hour - 0.5, 24.0)
		KEY_M:
			_weather = (_weather + 1) % WEATHERS.size()
			_enviro.set_weather(WEATHERS[_weather], 3.0)


func _physics_process(delta: float) -> void:
	var on := func(k: Key) -> float: return 1.0 if Input.is_physical_key_pressed(k) else 0.0
	var way: Vector3 = Vector3(on.call(KEY_D) - on.call(KEY_A), 0, on.call(KEY_S) - on.call(KEY_W))
	var quick := Input.is_physical_key_pressed(KEY_SHIFT)
	if _flying:
		way = _cam.global_basis * way
		way.y += float(on.call(KEY_SPACE)) - float(on.call(KEY_CTRL))
		_me.position += way * delta * (40.0 if quick else 10.0)
		_me.velocity = Vector3.ZERO
	else:
		way = _me.global_basis * way
		var speed := 7.0 if quick else 3.5
		_me.velocity = Vector3(way.x * speed, _me.velocity.y - 18.0 * delta, way.z * speed)
		if _me.is_on_floor() and Input.is_physical_key_pressed(KEY_SPACE):
			_me.velocity.y = 6.0
		_me.move_and_slide()
	_label.text = "%s   level of detail: %s   hour %.1f   %s   %d fps\nWASD  F fly  C shapes  L level  T/G hour  M weather" % [
		"flying" if _flying else "walking", "by distance" if _held < 0 else "LOD%d" % _held, _enviro.hour, WEATHERS[_weather], Engine.get_frames_per_second()]
