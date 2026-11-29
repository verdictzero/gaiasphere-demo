extends SceneTree

# EFFECTS UP CLOSE: the ground fire, a steam jet and a bonfire side by side on a
# dark floor, seen from a few metres and then from right in among them (where
# they thin away rather than fill the screen). Writes renders/fx_close_<n>.png.
#
#   godot --path . --rendering-method mobile --script res://tests/RENDER_fx_close.gd

var _n := 0
var _cam: Camera3D


func _initialize() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.08)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.55, 0.6)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.2, 0.14)
	plane.material = mat
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.position = Vector3(0, 1.6, 7.5)
	_cam.look_at(Vector3(0, 1.2, 0))
	Fx.spawn(root, "ground_fire", Vector3(-3.6, 0, 0), 1.0)
	Fx.spawn(root, "steam_jet", Vector3(0, 0, 0), 1.0)
	Fx.spawn(root, "bonfire", Vector3(4.0, 0, 0), 0.7)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 150:
		root.get_texture().get_image().save_png("res://renders/fx_close_0.png")
		_cam.position = Vector3(-3.6, 0.9, 3.4)
		_cam.look_at(Vector3(-3.6, 0.5, 0))
	if _n == 200:
		root.get_texture().get_image().save_png("res://renders/fx_close_1.png")
		_cam.position = Vector3(-3.6, 1.2, 1.3)
		_cam.look_at(Vector3(-3.6, 0.6, 0))
	if _n == 250:
		root.get_texture().get_image().save_png("res://renders/fx_close_2.png")
		return true
	return false
