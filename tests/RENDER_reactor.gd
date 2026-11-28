extends SceneTree

# THE REACTOR, LOOKED AT (no island: a floor, dusk): three of them held cold, hot
# and nearly at their limit, the eye on the middle one, so its switch and its
# meters are up. To renders/reactor.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_reactor.gd

var _power: Power
var _n := 0
var _three: Array = []


func _initialize() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.26, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.35
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 0.7
	root.add_child(sun)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(80, 1, 80)
	shape.shape = bs
	body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.36, 0.26)
	bm.material = mat
	floor_mesh.mesh = bm
	body.add_child(floor_mesh)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	var me := Node3D.new()
	me.name = "Explorer"
	root.add_child(me)
	me.global_position = Vector3(0, 0, 7)
	_power = Power.new()
	_power.explorer_path = NodePath("../Explorer")
	root.add_child(_power)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0, 2.2, 8.5)
	cam.look_at(Vector3(0, 1.2, 0))
	cam.make_current()


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		for x: float in [-3.6, 0.0, 3.6]:
			_three.append(_power.set_down("fusion_reactor", Transform3D(Basis(Vector3.UP, 0.5), Vector3(x, 0, 0))))
	if _n >= 3:
		var temps := [20.0, 1300.0, 2250.0]
		for i in 3:
			(_three[i] as Power.Dev).temp = temps[i]
			(_three[i] as Power.Dev).on = i > 0
	if _n == 60:
		root.get_viewport().get_texture().get_image().save_png("res://renders/reactor.png")
		return true
	return false
