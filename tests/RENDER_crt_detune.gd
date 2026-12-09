extends SceneTree

# THE CHANNEL GOING (SHADER_crt.gdshader's `detune`), drawn: a test card under the
# set at 0, 0.15, 0.35, 0.55, 0.72, 0.85 and 1 off the channel (one stage of
# failure after another), and with the set switched off
# (`strength` 0) and coming in. Pictures to --out=DIR. A shader that does not
# compile shows as SHADER ERROR in the log.
#
#   xvfb-run ... godot --path . --script res://tests/RENDER_crt_detune.gd -- --out=DIR

var _mat: ShaderMaterial
var _f := 0
var _k := 0
var _out := "user://"
const SHOTS := [[0.0, 1.0], [0.15, 1.0], [0.35, 1.0], [0.55, 1.0], [0.72, 1.0], [0.85, 1.0], [1.0, 1.0], [0.0, 0.0], [0.15, 0.37]]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6) + "/"
	var card := Control.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(card)
	var cols := [Color(1, 1, 1), Color(1, 1, 0), Color(0, 1, 1), Color(0, 1, 0), Color(1, 0, 1), Color(1, 0, 0), Color(0, 0, 1), Color(0.1, 0.1, 0.1)]
	for i in cols.size():
		var bar := ColorRect.new()
		bar.color = cols[i]
		bar.anchor_left = float(i) / cols.size()
		bar.anchor_right = float(i + 1) / cols.size()
		bar.anchor_bottom = 0.7
		card.add_child(bar)
	var words := Label.new()
	words.text = "CHANNEL 3"
	words.add_theme_font_size_override(&"font_size", 96)
	words.position = Vector2(420, 520)
	card.add_child(words)
	var layer := CanvasLayer.new()
	layer.layer = 5
	root.add_child(layer)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/SHADER_crt.gdshader")
	var pass_rect := ColorRect.new()
	pass_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass_rect.material = _mat
	layer.add_child(pass_rect)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 2:
		_mat.set_shader_parameter(&"detune", float(SHOTS[_k][0]))
		_mat.set_shader_parameter(&"strength", float(SHOTS[_k][1]))
	if _f == 8:
		var img := root.get_texture().get_image()
		img.save_png(_out + "crt_%d_detune%.2f_strength%.2f.png" % [_k, SHOTS[_k][0], SHOTS[_k][1]])
		print("crt: shot %d" % _k)
		_k += 1
		_f = 0
		if _k >= SHOTS.size():
			quit()
			return true
	return false
