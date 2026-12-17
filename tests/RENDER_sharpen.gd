extends SceneTree

# UPSCALE SHARPENING: a view drawn at half size, with and without it. The edges
# come back (more contrast between neighbouring pixels), the picture stays the
# same picture (its mean hardly moves), and at 0 the pass is not there at all.
#
#   godot --path . --rendering-method mobile --script res://tests/RENDER_sharpen.gd -- --out=/some/folder

var _menu: GraphicsMenu
var _out := "user://"
var _n := 0
var _soft: Image
var _fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 0.6, 2.2)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(sun)
	var m := MeshInstance3D.new()
	m.mesh = TorusMesh.new()
	var mat := StandardMaterial3D.new()
	var n := NoiseTexture2D.new()
	n.noise = FastNoiseLite.new()
	n.noise.frequency = 0.08
	n.generate_mipmaps = true
	mat.albedo_texture = n
	mat.uv1_scale = Vector3(6, 6, 6)
	m.material_override = mat
	m.rotation_degrees = Vector3(60, 20, 0)
	root.add_child(m)
	_menu = GraphicsMenu.new()
	root.add_child(_menu)


func _check(what: String, ok: bool, detail := "") -> void:
	print("sharpen: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


## [mean brightness, mean difference between a pixel and the one to its right]
func _measure(img: Image) -> Vector2:
	var sum := 0.0
	var edge := 0.0
	var count := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width() - 1, 2):
			var a := img.get_pixel(x, y).get_luminance()
			sum += a
			edge += absf(a - img.get_pixel(x + 1, y).get_luminance())
			count += 1
	return Vector2(sum, edge) / float(count)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 10:
		_menu.values["render_scale"] = 0.5
		_menu.values["upscale_sharpen"] = 0.0
		_menu.apply()
	if _n == 40:
		_soft = root.get_texture().get_image()
		_soft.save_png(_out.path_join("sharpen_off.png"))
		_check("at 0 the pass is not drawn, and textures are read as usual",
				not (_menu.get("_sharp") as ColorRect).visible and root.texture_mipmap_bias == 0.0)
		_menu.values["upscale_sharpen"] = 0.8
		_menu.apply()
	if _n < 70:
		return false
	var sharp := root.get_texture().get_image()
	sharp.save_png(_out.path_join("sharpen_on.png"))
	var a := _measure(_soft)
	var b := _measure(sharp)
	_check("the view is drawn at half size", is_equal_approx(root.scaling_3d_scale, 0.5))
	_check("sharpened, neighbouring pixels differ more", b.y > a.y * 1.15, "(%.4f against %.4f)" % [b.y, a.y])
	_check("and it is the same picture, no brighter or darker", absf(b.x - a.x) < 0.01, "(%.4f against %.4f)" % [b.x, a.x])
	_check("textures are read finer", root.texture_mipmap_bias < -0.4, "(bias %.2f)" % root.texture_mipmap_bias)
	print("sharpen: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
