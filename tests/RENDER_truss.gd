extends SceneTree

# A LOOK AT THE TRUSS FRAME: a stack of them with walls, a floor and a roof hung
# on, on nothing but frames.
#
#   godot --path . --script res://tests/RENDER_truss.gd -- --out=/some/folder

var _out := "user://"
var _n := 0
var _b: Building


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.68, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.7)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.3, 0.42, 0.22)
	ground.material_override = grass
	root.add_child(ground)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(4.6, 2.6, 4.4), Vector3(1.6, 1.7, 0.6))
	var body := CharacterBody3D.new()
	body.set_script(load("res://tests/STUB_body.gd"))
	root.add_child(body)
	body.global_position = Vector3(0, 0, 30)
	_b = Building.new()
	root.add_child(_b)
	_b._explorer = body


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		_b.build({"building": -1, "frame": Transform3D.IDENTITY, "item": "frame", "key": "X:0:0:0", "at": Transform3D(Basis.IDENTITY, Vector3(1, 0, 1))})
		for cell: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(2, 1, 0), Vector3(0, 2, 0)]:
			_b.put(0, "frame", Vector3(cell.x * 2 + 1, cell.y * 2 + 0.5, cell.z * 2 + 1), Vector3(0, 0, -1))
		_b.put(0, "wall", Vector3(1.0, 2.6, 1.9), Vector3(0, 0, -1))
		_b.put(0, "wall", Vector3(3.0, 2.6, 1.9), Vector3(0, 0, -1))
		_b.put(0, "floor", Vector3(5.0, 2.0, 1.0), Vector3(0, -1, -0.01))
		_b.put(0, "roof", Vector3(3.0, 4.0, 1.0), Vector3(0, -1, -0.01))
	if _n < 30:
		return false
	root.get_texture().get_image().save_png(_out.path_join("truss.png"))
	print("truss: pictured")
	quit()
	return true
