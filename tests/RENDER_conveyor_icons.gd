extends SceneTree

# THE BAG'S PICTURES OF THE CONVEYOR'S THINGS: the five machines and a length of
# belt, each from above one corner, on nothing.
#
#   godot --path . --script res://tests/RENDER_conveyor_icons.gd
# Writes assets/ui/item_conv_<thing>.png (256 square).

const ITEMS := ["conv_producer", "conv_consumer", "conv_splitter", "conv_storage", "conv_refiner", "conv_belt", "conv_can"]

var _i := 0
var _port: SubViewport
var _cam: Camera3D
var _conveyor: Conveyor
var _model: Node3D
var _wait := 0


func _initialize() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.transparent_bg = true
	_port.size = Vector2i(512, 512)
	_port.msaa_3d = Viewport.MSAA_4X
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_port)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	_port.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 0.9
	key.rotation_degrees = Vector3(-40, 35, 0)
	_port.add_child(key)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_port.add_child(_cam)
	_conveyor = Conveyor.new()
	_port.add_child(_conveyor)
	_conveyor.set_process(false)
	_next()


func _next() -> void:
	if _model != null:
		_model.free()
	var item: String = ITEMS[_i]
	# (The machines with their mouths toward the eye.)
	if item == Conveyor.CAN_ITEM:
		_model = _conveyor.can_model()
	else:
		_model = _conveyor.belt_model(3.0) if item == Conveyor.BELT_ITEM else _conveyor.part_model(Conveyor.PART_ITEMS[item])
	_port.add_child(_model)
	var box: AABB = _model.transform * (_model as MeshInstance3D).mesh.get_aabb()
	var mid := box.get_center()
	var away := Vector3(-0.75, 0.5, 1.0).normalized()
	_cam.size = box.size.length() * 0.92
	_cam.look_at_from_position(mid + away * 60.0, mid)
	_wait = 4


func _process(_d: float) -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	var image := _port.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	var side := maxi(used.size.x, used.size.y) + 24
	var square := Image.create(side, side, false, Image.FORMAT_RGBA8)
	square.blit_rect(image, used, Vector2i((side - used.size.x) / 2, (side - used.size.y) / 2))
	square.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	square.save_png("res://assets/ui/item_%s.png" % ITEMS[_i])
	print("icon: %s" % ITEMS[_i])
	_i += 1
	if _i >= ITEMS.size():
		return true
	_next()
	return false
