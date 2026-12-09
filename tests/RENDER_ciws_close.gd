extends SceneTree

# THE CIWS, close, in a low sun: its edges (hard past 30.03 degrees,
# tools/build_univ_kit.py's HARDEN). A picture to --out=DIR/ciws_close.png.
#
#   xvfb-run ... godot --path . --rendering-method mobile --script res://tests/RENDER_ciws_close.gd -- --out=DIR

var _out := "user://"
var _f := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6) + "/"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.62, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.65)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, 55, 0)
	sun.light_energy = 1.6
	root.add_child(sun)
	var model := Power.model("univ_ciws", true)
	root.add_child(model)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 35.0
	var mid := box.get_center() + Vector3(0, box.size.y * 0.2, 0)
	print("ciws box ", box)
	cam.look_at_from_position(mid + Vector3(-0.8, 0.25, 1.0).normalized() * box.size.y * 1.6, mid)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 20:
		root.get_texture().get_image().save_png(_out + "ciws_close.png")
		quit()
		return true
	return false
