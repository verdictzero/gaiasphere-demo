extends SceneTree

# THE EDGE OF THE WORLD IS THE EDGE OF THE SIGNAL (the user: "as the player gets
# toward the edge of the island, reduce the CRT quality like you're slowly
# de-tuning the channel to the point it is impossible to see, if you keep going
# you get the message ... YOU STOPPED EXISTING"). The eye moved out from the
# island's middle due east, 60 m a step:
#   - well inland: the channel is clear;
#   - from near the shore, it drifts, more the further out (never less);
#   - far out: gone (CrtMenu.detune 1), and with the set switched off it is on
#     for it, fading in;
#   - it builds no faster than SignalEdge.builds, however fast the edge is come at;
#   - in nothing but snow, a while: still alive (a warning); backed out of it,
#     the picture comes back and nothing happens;
#   - out there again, and stayed: they die (Vitals' screen, YOU STOPPED
#     EXISTING), are back at the start, and the picture comes back;
#   - walked down into the cloud just past the shore: the same, the quicker
#     (but not at once), and the explorer's own "fell into the cloud sea" leaves
#     it to this.
#
#   godot --headless --path . --script res://tests/CHECK_signal_edge.gd

var _scene: Node
var _edge: SignalEdge
var _ex: Node3D
var _crt: CrtMenu
var _fails := 0
var _step := 0
var _t := 0.0
var _r := 0.0
var _read: Array = []        # [past shore, detune]
var _off := Vector3.ZERO


func _init() -> void:
	Vitals.debug = false


func _check(what: String, ok: bool, detail := "") -> void:
	print("signal edge: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _put(r: float) -> void:
	var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
	_ex.global_position = Vector3(field.hub_center.x + r, 60.0, field.hub_center.y) - _off


func _process(dt: float) -> bool:
	_t += dt
	match _step:
		0:
			if Time.get_ticks_msec() < 30000:
				return false
			_edge = _scene.get_node("SignalEdge") as SignalEdge
			_ex = _scene.get_node("Explorer") as Node3D
			_crt = _scene.get_node("CrtMenu") as CrtMenu
			_off = _scene.get_node("GaiaSphere").call(&"origin_offset")
			_ex.process_mode = Node.PROCESS_MODE_DISABLED
			_ex.set(&"flying", true)
			_crt.set(&"on", false)
			_crt.call(&"_push")
			_r = 300.0
			_put(_r)
			_step = 1
			_t = 0.0
		1:
			# (Each step held long enough for the channel to catch up.)
			if _t < 2.2:
				return false
			_read.append([_edge.past, CrtMenu.detune])
			# (Out until the picture is gone, and no further: held there, the
			# words come.)
			if CrtMenu.detune < 0.999 and _r < 1900.0:
				_r += 60.0
				_put(_r)
				_t = 0.0
				return false
			var line := ""
			var worse := 0
			for i in _read.size():
				line += " %.0f:%.2f" % _read[i]
				if i > 0 and float(_read[i][1]) < float(_read[i - 1][1]) - 0.01:
					worse += 1
			print("signal edge: past shore:detune%s" % line)
			_check("well inland, the channel is clear", float(_read[0][1]) < 0.01, "(%.0f m inside the shore)" % -float(_read[0][0]))
			var near := 0.0
			for r: Array in _read:
				if absf(float(r[0]) - 60.0) < 35.0:
					near = float(r[1])
			_check("past the shore, it drifts", near > 0.05 and near < 0.6, "(%.2f about 60 m out)" % near)
			_check("the further out, the more (never less)", worse == 0)
			var pass_rect := _crt.get(&"_pass") as ColorRect
			var mat := _crt.get(&"_mat") as ShaderMaterial
			_check("far out, gone", float(_read[-1][1]) > 0.99 and float(_read[-1][0]) > 150.0, "(%.2f at %.0f m out)" % [_read[-1][1], _read[-1][0]])
			_check("with the set switched off, it is on for it", pass_rect.visible and float(mat.get_shader_parameter(&"strength")) > 0.99)
			_step = 2
			_t = 0.0
		2:
			# In nothing but snow a while: a warning, not yet the end.
			if _t < 2.5:
				return false
			var vitals := _scene.get_node("Vitals")
			_check("in nothing but snow a while, still there", not bool(vitals.get(&"_dead")) and CrtMenu.detune > 0.99, "(%.2f)" % CrtMenu.detune)
			# Backed out of it.
			_r -= 420.0
			_put(_r)
			_step = 3
			_t = 0.0
		3:
			if _t < 1.0:
				return false
			var mid := CrtMenu.detune
			_check("backing out, it comes back slowly", mid > 0.3 and mid < 0.9, "(%.2f a second after)" % mid)
			_step = 31
			_t = 0.0
		31:
			if _t < 3.0:
				return false
			var vitals := _scene.get_node("Vitals")
			_check("backed out, the picture is back and nothing happened", CrtMenu.detune < 0.05 and not bool(vitals.get(&"_dead")), "(%.2f)" % CrtMenu.detune)
			# Straight out to where it is gone, and stayed there.
			_r += 900.0
			_put(_r)
			_step = 32
			_t = 0.0
		32:
			if _t < 2.0:
				return false
			_check("come at all at once, it still builds slowly", CrtMenu.detune < 0.3, "(%.2f after 2 s)" % CrtMenu.detune)
			_step = 33
			_t = 0.0
		33:
			var vitals := _scene.get_node("Vitals")
			if not bool(vitals.get(&"_dead")) and _t < 20.0:
				return false
			_check("stayed in the snow, they stop existing", bool(vitals.get(&"_dead")) and (vitals.get(&"_epitaph") as Label).text == "YOU STOPPED EXISTING", "(after %.1f s more)" % _t)
			_step = 34
			_t = 0.0
		34:
			if _t < 4.5:
				return false
			var field: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			var home := Vector2(_ex.global_position.x + _off.x, _ex.global_position.z + _off.z).distance_to(field.hub_center)
			_check("and then the player is back on the island", home < 1000.0, "(%.0f m from the middle)" % home)
			_check("and the picture comes back", CrtMenu.detune < 0.05, "(%.2f)" % CrtMenu.detune)
			var pass_rect := _crt.get(&"_pass") as ColorRect
			_check("and the set switched off is off again", not pass_rect.visible)
			# Down into the cloud, just past the shore.
			var field2: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			var shore := float(_edge.call(&"_shore_at", 0))
			_ex.global_position = Vector3(field2.hub_center.x + shore + 15.0, -40.0, field2.hub_center.y) - _off
			_step = 4
			_t = 0.0
		4:
			if _t < 2.0:
				return false
			var vitals := _scene.get_node("Vitals")
			_check("down in the cloud, it goes quicker, but not at once", CrtMenu.detune > 0.3 and not bool(vitals.get(&"_dead")), "(%.2f after 2 s)" % CrtMenu.detune)
			_step = 5
			_t = 0.0
		5:
			var vitals := _scene.get_node("Vitals")
			if not bool(vitals.get(&"_dead")) and _t < 15.0:
				return false
			_check("and in the end they stop existing", bool(vitals.get(&"_dead")), "(after %.1f s more)" % _t)
			_step = 6
			_t = 0.0
		6:
			if _t < 4.5:
				return false
			var field3: IslandField = _scene.get_node("GaiaSphere").call(&"get_field")
			var home2 := Vector2(_ex.global_position.x + _off.x, _ex.global_position.z + _off.z).distance_to(field3.hub_center)
			_check("and back at the start", home2 < 1000.0, "(%.0f m from the middle)" % home2)
			print("signal edge: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false

