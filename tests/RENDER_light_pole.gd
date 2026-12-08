extends SceneTree

# THE LIGHT POLE AT NIGHT, drawn: a pole on bare ground with no power, then
# with power (a magic reactor behind it, a line between), its lamps' glow and
# its light up together. Pictures to --out=DIR.
#
#   xvfb-run ... godot --path . --rendering-method mobile --script res://tests/RENDER_light_pole.gd -- --out=DIR

var _power: Power
var _out := "user://"
var _f := 0
var _src: Power.Dev
var _pole: Power.Dev


func _port(dev: Power.Dev, key: String, role: String) -> int:
	for i in dev.sockets.size():
		if String(dev.sockets[i]["medium"]) == key and String(dev.sockets[i]["role"]) == role and dev.sockets[i]["cable"] == null:
			return i
	return -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6) + "/"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.3, 0.45)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.36, 0.28)
	gm.roughness = 0.95
	ground.material_override = gm
	root.add_child(ground)
	_power = Power.new()
	root.add_child(_power)
	_power.set_process(false)
	_src = _power.set_down("univ_magic", Transform3D(Basis(), Vector3(0, 0, -9)))
	_pole = _power.set_down("univ_pole", Transform3D(Basis(), Vector3.ZERO))
	# (The reactor's own light out: only the pole's is wanted.)
	for l in _src.node.find_children("*", "Light3D", true, false):
		(l as Light3D).visible = false
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 60.0
	cam.look_at_from_position(Vector3(9.0, 3.2, 10.0), Vector3(0, 2.6, 0))


func _step() -> void:
	_power.call(&"_univ", 1.0 / 30.0)
	_power.call(&"_univ_show", 1.0 / 30.0)


func _process(_d: float) -> bool:
	_f += 1
	_step()
	if _f == 20:
		root.get_texture().get_image().save_png(_out + "pole_off.png")
		var line: Power.Line = _power.call(&"_new_cable", "u_power")
		_power.call(&"_plug", line, 0, _src, _port(_src, "u_power", "out"))
		_power.call(&"_plug", line, 1, _pole, _port(_pole, "u_power", "in"))
	if _f == 90:
		root.get_texture().get_image().save_png(_out + "pole_on.png")
		print("pole: %s, light %.2f, glow %.2f" % [_pole.state, (_pole.gun["light"] as Light3D).light_energy, (_pole.gun["glow"] as BaseMaterial3D).emission_energy_multiplier])
		quit()
		return true
	return false
