extends SceneTree

# THE WEATHER AND THE OPEN, ON THE MIND (Vitals._comfort_now). Rained on with
# no roof is a discomfort, a thunderstorm a worse one, and under a roof only the
# thunder is left. At night with no light, bare ground is worse than the wood;
# a light ends that. And under a storm psychosis climbs where on a fine day it
# does not.
#
#   godot --headless --path . --script res://tests/CHECK_weather_mind.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("weather mind: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _process(_dt: float) -> bool:
	var sky := Node.new()
	sky.set_script(load("res://tests/STUB_weather.gd"))
	sky.name = "Enviro"
	root.add_child(sky)
	var wood := Node.new()
	wood.set_script(load("res://tests/STUB_weather.gd"))
	wood.name = "Flora"
	root.add_child(wood)
	var v := Vitals.new()
	v.name = "Vitals"
	root.add_child(v)
	v.set_process(false)
	v.set("_cover_in", 1e9)        # (no looking for a roof or at the wood: the test says)
	var day := float(v.call(&"_comfort_now"))
	sky.rain = 0.6
	var rain := float(v.call(&"_comfort_now"))
	sky.rain = 1.0
	sky.storm = 1.0
	var storm := float(v.call(&"_comfort_now"))
	v.set("_cover", true)
	var roofed := float(v.call(&"_comfort_now"))
	v.set("_cover", false)
	_check("a fine day is a comfort", day > 0.0, "(%.2f)" % day)
	_check("rained on in the open is a discomfort", rain < day - 0.2, "(%.2f)" % rain)
	_check("out in a thunderstorm is a worse one, and under nought", storm < rain - 0.2 and storm < 0.0, "(%.2f)" % storm)
	_check("under a roof only the thunder is left", roofed > storm + 0.5 and roofed < day, "(%.2f)" % roofed)
	# Psychosis over ten minutes of each.
	sky.storm = 0.0
	sky.rain = 0.0
	v.psychosis = 20.0
	for i in 600:
		v.call(&"_mind", 1.0, false)
	var fine := v.psychosis
	sky.storm = 1.0
	sky.rain = 1.0
	v.psychosis = 20.0
	v.fatigue = 0.0
	for i in 600:
		v.call(&"_mind", 1.0, false)
	_check("ten minutes out in a storm: psychosis climbs, where on a fine day it falls", v.psychosis > 21.0 and fine < 20.0, "(%.1f against %.1f)" % [v.psychosis, fine])
	# NIGHT: the open field against the wood, and a light.
	sky.storm = 0.0
	sky.rain = 0.0
	sky.sun_dir = Vector3(0, -1, 0)
	sky.hour = 1.0
	v.fatigue = 0.0
	_check("(it is night)", v.is_night())
	v.wooded = 1.0
	var in_wood := float(v.call(&"_comfort_now"))
	v.wooded = 0.0
	var in_field := float(v.call(&"_comfort_now"))
	v.set_comfort(&"light", 0.2)
	var lit := float(v.call(&"_comfort_now"))
	v.set_comfort(&"light", 0.0)
	_check("at night with no light, a bare field is worse than the wood", in_field < in_wood - 0.25, "(%.2f against %.2f)" % [in_field, in_wood])
	_check("a light ends that, and is a comfort besides", lit > in_field + 0.4, "(%.2f)" % lit)
	v.set("_cover", true)
	_check("nor does it count under a roof", float(v.call(&"_comfort_now")) > in_wood)
	print("weather mind: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
