extends SceneTree

# THE FUSION REACTOR GETTING HOT, by itself (no island): its glow from the foot
# up and its jets of steam at three heats, and the screen going white as it goes
# up. To renders/reactor_heat_*.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_reactor_heat.gd

var _power: Power
var _cam: Camera3D
var _r: Power.Dev
var _n := 0
const HEATS := [900.0, 1700.0, 2350.0]


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.55, 0.7)
	env.environment.ambient_light_color = Color(0.5, 0.55, 0.6)
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.8
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	world.add_child(ground)
	_power = Power.new()
	world.add_child(_power)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	world.add_child(_cam)
	_cam.look_at_from_position(Vector3(6.5, 3.2, 7.5), Vector3(0, 2.8, 0))
	_cam.current = true


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		_r = _power.set_down("univ_reactor", Transform3D(Basis(), Vector3.ZERO))
		_r.on = true
	if _r != null and _n < 400:
		# (Held at the heat to be shown: the flow would otherwise move it.)
		_r.temp = HEATS[mini((_n - 3) / 120, HEATS.size() - 1)]
	for i in HEATS.size():
		if _n == 3 + 120 * (i + 1) - 1:
			root.get_texture().get_image().save_png("res://renders/reactor_heat_%d.png" % i)
	if _n == 400:
		_power.call(&"_white_out", Vector3.ZERO)
	if _n == 400 + 9:
		root.get_texture().get_image().save_png("res://renders/reactor_heat_white.png")
		return true
	return false
