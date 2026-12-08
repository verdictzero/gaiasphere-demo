extends SceneTree

# THE SKY'S LIGHT IS THERE OUT OF THE CAVE, AND GONE DEEP IN IT. (The user:
# "the sky is black ... it seems like there's no ambient light either": the
# darkness under the ground, `Enviro.gloom`, was read where a local of the same
# name stood, which is 1 on a clear day: so the sky's light, the fog's and the
# sky itself were put out everywhere, in clear weather.) With no gloom, on a
# clear morning, the sky's light, the sky and the sun are all there; with all of
# it, none of them is.
#
#   godot --headless --path . --script res://tests/CHECK_gloom.gd

var _enviro: Enviro
var _frames := 0
var _fails := 0
var _out := []


func _check(what: String, ok: bool, detail := "") -> void:
	print("gloom: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_enviro = Enviro.new()
	root.add_child(_enviro)
	_enviro.advance = false
	_enviro.hour = 10.5
	_enviro.set_weather("clear", 0.0)


func _read() -> Array:
	var env: Environment = _enviro.get(&"_env")
	var sun: Light3D = _enviro.get(&"_light")
	return [env.ambient_light_energy, env.background_energy_multiplier, sun.light_energy]


func _process(_d: float) -> bool:
	_frames += 1
	if _frames == 10:
		_out = _read()
		_check("out under the sky on a clear morning: the sky's light, the sky and the sun are there", float(_out[0]) > 0.7 and float(_out[1]) > 0.99 and float(_out[2]) > 0.3,
				"(sky's light %.2f, sky %.2f, sun %.2f)" % _out)
		Enviro.gloom = 1.0
	if _frames == 20:
		var deep := _read()
		_check("deep in the cave: none of them", float(deep[0]) < 0.01 and float(deep[1]) < 0.01 and float(deep[2]) < 0.01, "(sky's light %.2f, sky %.2f, sun %.2f)" % deep)
		Enviro.gloom = 0.0
	if _frames == 30:
		var back := _read()
		_check("and out again: all back", absf(float(back[0]) - float(_out[0])) < 0.01 and float(back[1]) > 0.99)
		# Just under the roof: the sky's glow mostly there, but no sun at all
		# (it would shine through the rock where its shadow map ends, and stand
		# hard shadows on the walls: "the shadows were static").
		Enviro.gloom = 0.3
		Enviro.buried = 1.0
	if _frames == 40:
		var under := _read()
		_check("just under the roof: the sky's glow, no sun", float(under[0]) > 0.4 and float(under[2]) < 0.001, "(sky's light %.2f, sky %.2f, sun %.2f)" % under)
		Enviro.gloom = 0.0
		Enviro.buried = 0.0
		print("gloom: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	return false
