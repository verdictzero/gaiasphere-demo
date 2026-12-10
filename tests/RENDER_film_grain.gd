extends SceneTree

# THE FILM GRAIN (SHADER_lens's `grain`): a grey ramp, black to white, under
# the lens pass, with no grain and with the default; and the CRT over it, as
# in the game. Pictures to --out=DIR. A shader that does not compile shows as
# SHADER ERROR in the log.
#
#   xvfb-run ... godot --path . --rendering-method mobile --script res://tests/RENDER_film_grain.gd -- --out=DIR

var _out := "user://"
var _f := 0
var _lens: ShaderMaterial
var _crt_layer: CanvasLayer


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6) + "/"
	var ramp := Gradient.new()
	ramp.set_color(0, Color.BLACK)
	ramp.set_color(1, Color.WHITE)
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.width = 1280
	tex.height = 8
	var back := TextureRect.new()
	back.texture = tex
	back.stretch_mode = TextureRect.STRETCH_SCALE
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var layer := CanvasLayer.new()
	layer.layer = 5
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens = ShaderMaterial.new()
	_lens.shader = load("res://shaders/SHADER_lens.gdshader")
	_lens.set_shader_parameter("grain", 0.0)
	_lens.set_shader_parameter("vignette", 0.0)
	_lens.set_shader_parameter("grade", 0.0)
	rect.material = _lens
	layer.add_child(rect)
	root.add_child(layer)
	_crt_layer = CanvasLayer.new()
	_crt_layer.layer = 36
	var crt := ColorRect.new()
	crt.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/SHADER_crt.gdshader")
	crt.material = m
	_crt_layer.add_child(crt)
	_crt_layer.visible = false
	root.add_child(_crt_layer)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 6:
		root.get_texture().get_image().save_png(_out + "grain_none.png")
		_lens.set_shader_parameter("grain", 0.09)
	if _f == 12:
		root.get_texture().get_image().save_png(_out + "grain_on.png")
		_crt_layer.visible = true
	if _f == 18:
		root.get_texture().get_image().save_png(_out + "grain_crt.png")
		quit()
		return true
	return false
