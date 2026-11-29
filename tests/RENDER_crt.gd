extends SceneTree

# THE CRT (no island: a few bright things on a floor, and a line of HUD text
# that must NOT be behind the glass): the pass on, and then its panel open over
# it. To renders/crt_0.png and crt_1.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_crt.gd

var _n := 0
var _menu: CrtMenu


func _initialize() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.55, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.25, 0.5, 0.2)
	plane.material = fm
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	for i in 5:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.from_hsv(float(i) / 5.0, 0.85, 1.0)
		box.material_override = m
		box.position = Vector3(-4.0 + 2.0 * i, 0.5, 0)
		root.add_child(box)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.2, 7.0), Vector3(0, 0.6, 0))
	var hud := CanvasLayer.new()
	root.add_child(hud)
	var text := Label.new()
	text.text = "HUD TEXT: NOT BEHIND THE GLASS"
	text.position = Vector2(30, 30)
	text.add_theme_font_size_override(&"font_size", 28)
	hud.add_child(text)
	_menu = CrtMenu.new()
	root.add_child(_menu)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 3:
		_menu.on = true
		_menu.call(&"_push")
	if _n == 20:
		root.get_texture().get_image().save_png("res://renders/crt_0.png")
		_menu.set_open(true)
	if _n == 30:
		root.get_texture().get_image().save_png("res://renders/crt_1.png")
		_menu.set_open(false)
		return true
	return false
