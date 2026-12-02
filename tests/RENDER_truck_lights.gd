extends SceneTree

# THE TRUCK'S HEADLIGHTS AT NIGHT, by itself (no island): the truck stood on a
# dark plain with posts ahead of it, its lights on, seen from behind and from
# the front; and with them off. To renders/truck_lights_*.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_truck_lights.gd

var _truck: UniTruck
var _cam: Camera3D
var _n := 0


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.01, 0.015, 0.03)
	env.environment.ambient_light_color = Color(0.12, 0.14, 0.22)
	env.environment.ambient_light_energy = 0.25
	world.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.35, 0.4, 0.3)
	ground.material_override = grey
	world.add_child(ground)
	for i in 6:
		var post := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 2.5, 1.0)
		post.mesh = box
		post.position = Vector3((-1.0 if i % 2 == 0 else 1.0) * 5.0, 1.25, -10.0 - float(i) * 7.0)
		world.add_child(post)
	_truck = UniTruck.new()
	world.add_child(_truck)
	_truck.call(&"_build", Transform3D(Basis(), Vector3(0, 0.75 * _truck.model_scale / 0.28 * 1.0, 0)))
	_cam = Camera3D.new()
	_cam.fov = 60.0
	world.add_child(_cam)
	_cam.look_at_from_position(Vector3(3.5, 3.5, 9.0), Vector3(0, 1.0, -12.0))
	_cam.current = true


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		_truck.call(&"_show_lights", true)
	if _n == 20:
		root.get_texture().get_image().save_png("res://renders/truck_lights_behind.png")
		_cam.look_at_from_position(Vector3(-5.0, 2.2, -14.0), Vector3(0, 1.4, 0))
	if _n == 30:
		root.get_texture().get_image().save_png("res://renders/truck_lights_front.png")
		_truck.call(&"_show_lights", false)
	if _n == 40:
		root.get_texture().get_image().save_png("res://renders/truck_lights_off.png")
		# The lenses up close, by day, and lit.
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, 150, 0)
		root.get_child(0).add_child(sun)
		_cam.fov = 35.0
		_cam.look_at_from_position(Vector3(-1.6, 1.6, -6.5), Vector3(-0.5, 0.9, -3.4))
	if _n == 50:
		root.get_texture().get_image().save_png("res://renders/truck_lens_day.png")
		_truck.call(&"_show_lights", true)
	if _n == 60:
		root.get_texture().get_image().save_png("res://renders/truck_lens_lit.png")
		return true
	return false
