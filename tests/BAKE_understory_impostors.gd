extends SceneTree

# THE UNDERSTORY BUSHES' IMPOSTORS, BAKED: each bush (its finest level, in the
# bush's own material, still) pictured from EIGHT sides round the upright, square
# on, under a soft even light, on nothing; tools/build_understory_impostors.py
# packs the pictures into the bush's atlas.
#
#   godot --path . --script res://tests/BAKE_understory_impostors.gd
#   python3 tools/build_understory_impostors.py
#
# Writes renders/understory_bake/<bush>_<view>.png and sizes.json.

const VIEWS := 8
const TALLEST := 256
const OVER := 2

var _bushes: Array = []
var _i := 0
var _view := 0
var _port: SubViewport
var _cam: Camera3D
var _model: Node3D
var _wait := 0
var _sizes := {}
var _mat: ShaderMaterial


func _initialize() -> void:
	_bushes = JSON.parse_string(FileAccess.get_file_as_string("res://assets/understory/bushes.json"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders/understory_bake"))
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.transparent_bg = true
	_port.msaa_3d = Viewport.MSAA_4X
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_port)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_port.add_child(we)
	var key := DirectionalLight3D.new()
	key.name = "Key"
	key.light_energy = 0.35
	key.shadow_enabled = false
	_port.add_child(key)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_port.add_child(_cam)
	_mat = Understory.material()
	_mat.set_shader_parameter("wind_bend", 0.0)
	_mat.set_shader_parameter("wind_flutter", 0.0)
	_mat.set_shader_parameter("near_full", 0.0)
	_next()


func _next() -> void:
	if _model != null:
		_model.queue_free()
		_model = null
	if _i >= _bushes.size():
		return
	var name := String(_bushes[_i]["name"])
	var mesh := BerryBushes._model("res://assets/understory/bush_%s_lod0.glb" % name)
	# (As the game draws it: one of a MultiMesh, all of it there.)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_custom_data(0, Color(1, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	_model = mmi
	_port.add_child(_model)
	var box := mesh.get_aabb()
	var reach := maxf(maxf(absf(box.position.x), absf(box.end.x)), maxf(absf(box.position.z), absf(box.end.z))) * 1.08
	var low := box.position.y
	var high := box.end.y
	var tall := (high - low) * 1.04
	var mid := (high + low) * 0.5
	var per := float(TALLEST) / maxf(reach * 2.0, tall)
	var cell := Vector2i(maxi(int(ceil(reach * 2.0 * per)), 8), maxi(int(ceil(tall * per)), 8))
	_port.size = cell * OVER
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.size = float(cell.y) / per
	_cam.near = 0.05
	_cam.far = reach * 4.0 + 10.0
	_sizes[name] = {"cell": [cell.x, cell.y], "half_wide": float(cell.x) / per * 0.5, "tall": float(cell.y) / per, "mid": mid, "views": VIEWS}
	_model.set_meta(&"reach", reach)
	_model.set_meta(&"mid", mid)
	_view = 0
	_aim()


func _aim() -> void:
	var a := TAU * float(_view) / float(VIEWS)
	var reach := float(_model.get_meta(&"reach"))
	var mid := float(_model.get_meta(&"mid"))
	var from := Vector3(sin(a), 0.0, cos(a))
	_cam.position = Vector3(0, mid, 0) + from * (reach * 2.0 + 2.0)
	_cam.look_at(Vector3(0, mid, 0))
	(_port.get_node("Key") as DirectionalLight3D).look_at_from_position(from * 2.0 + Vector3.UP * 2.0, Vector3.ZERO)
	_wait = 4


func _process(_d: float) -> bool:
	if _i >= _bushes.size():
		var f := FileAccess.open("res://renders/understory_bake/sizes.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(_sizes, " "))
		f.close()
		print("impostors: %d bushes baked" % _bushes.size())
		quit(0)
		return true
	_wait -= 1
	if _wait > 0:
		return false
	_port.get_texture().get_image().save_png("res://renders/understory_bake/%s_%d.png" % [String(_bushes[_i]["name"]), _view])
	_view += 1
	if _view >= VIEWS:
		_i += 1
		_next()
	else:
		_aim()
	return false
