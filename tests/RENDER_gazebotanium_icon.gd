extends SceneTree

# THE BAG'S PICTURE OF GAZEBOTANIUM: the crystal cluster, on nothing.
#   godot --path . --script res://tests/RENDER_gazebotanium_icon.gd
# Writes assets/ui/item_gazebotanium.png (256 square) and renders/gazebotanium.png (a look at it).

var _port: SubViewport
var _wait := 6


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
	key.rotation_degrees = Vector3(-40, 35, 0)
	_port.add_child(key)
	var model: Node3D = (load(Gazebotanium.MODEL) as PackedScene).instantiate()
	_port.add_child(model)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.15
	_port.add_child(cam)
	cam.look_at_from_position(Vector3(-2.0, 1.6, 2.6) + Vector3(0, 0.28, 0), Vector3(0, 0.28, 0))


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
	square.save_png("res://assets/ui/item_gazebotanium.png")
	print("icon: gazebotanium, %s used" % used)
	return true
