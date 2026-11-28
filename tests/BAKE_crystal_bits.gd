extends SceneTree

# BROKEN CRYSTAL, PICTURED FROM THE MODEL: thirty-two views of the gazebonium
# cluster's own crystals (the matrix rock hidden), each turned a different way and a
# different size, laid out
# eight by four as assets/crystal/crystal_bits.png. A STAND-IN for a sheet of
# photographed shards (tools/build_debris_atlas.py makes that one, of the same
# layout, from assets/crystal/source when there is a photograph there).
#
#   godot --path . --script res://tests/BAKE_crystal_bits.gd

const COLS := 8
const ROWS := 4
const CELL := 128

var _port: SubViewport
var _model: Node3D
var _cam: Camera3D
var _i := 0
var _wait := 4
var _sheet: Image
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 27
	_sheet = Image.create(COLS * CELL, ROWS * CELL, false, Image.FORMAT_RGBA8)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.transparent_bg = true
	_port.size = Vector2i(CELL * 2, CELL * 2)
	_port.msaa_3d = Viewport.MSAA_4X
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_port)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	_port.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, 30, 0)
	_port.add_child(key)
	_model = (load(Gazebonium.MODEL) as PackedScene).instantiate()
	_port.add_child(_model)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var crystal := false
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			crystal = crystal or (mat != null and String(mat.resource_name).contains("crystal"))
		mi.visible = crystal
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_port.add_child(_cam)
	_aim()


func _aim() -> void:
	# The whole cluster each time (nothing cut off at a cell's edge), bigger or
	# smaller in its cell, from any side.
	var mid := Vector3(0, 0.36, 0)
	_cam.size = _rng.randf_range(0.95, 1.35)
	var from := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.2, 1.0), _rng.randf_range(-1, 1)).normalized() * 3.0
	_cam.look_at_from_position(mid + from, mid, Vector3.UP.rotated(Vector3.FORWARD, _rng.randf() * TAU) if absf(from.normalized().y) < 0.8 else Vector3.RIGHT)
	_wait = 3


func _process(_d: float) -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	var shot := _port.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	shot.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	_sheet.blit_rect(shot, Rect2i(0, 0, CELL, CELL), Vector2i((_i % COLS) * CELL, (_i / COLS) * CELL))
	_i += 1
	if _i >= COLS * ROWS:
		_sheet.save_png("res://assets/crystal/crystal_bits.png")
		print("crystal bits: %d views" % _i)
		return true
	_aim()
	return false
