extends SceneTree

# A TURRET AGAINST THE WATCHER (no island: quick). The Watcher stood 40 m from an
# unpowered turret is left alone; with the turret cabled to a battery, the head
# comes round to it, the beam is on it, and after its seconds of that the
# Watcher goes and stays away. And the odds of dying asleep (for later: nothing
# calls them yet) go by the defences near.
#
#   godot --headless --path . --script res://tests/CHECK_defence.gd

var _power: Power
var _watcher: Watcher
var _turret: Power.Dev
var _battery: Power.Dev
var _step := 0
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("defence: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	Engine.max_fps = 60
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	shape.shape = bs
	body.add_child(shape)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	var me := CharacterBody3D.new()
	me.name = "Explorer"
	root.add_child(me)
	me.global_position = Vector3(0, 0, 20)
	_power = Power.new()
	_power.name = "Power"
	root.add_child(_power)
	_watcher = Watcher.new()
	_watcher.name = "Watcher"
	_watcher.always = true
	_watcher.enviro_path = ^""
	_watcher.world_path = ^""
	_watcher.shy = 0.0
	_watcher.stands_off = Vector2(60, 60)
	root.add_child(_watcher)


func _hold() -> void:
	_watcher.global_position = Vector3(0, 0, -40)
	_watcher.set("_placed", true)
	_watcher.set("_move_in", 9999.0)


func _process(_d: float) -> bool:
	_step += 1
	if _step == 3:
		_turret = _power.set_down("laser_ciws", Transform3D(Basis(), Vector3.ZERO))
		_battery = _power.set_down("battery", Transform3D(Basis(), Vector3(4, 0, 0)), _power.capacity() * 0.5)
	if _step > 3 and _step < 400:
		_hold()
	if _step == 330:
		var beam := _turret.node.get_node_or_null("Laser") as MeshInstance3D
		_check("no power: the Watcher is up and is not shot at", _watcher.presence >= 1.0 and (beam == null or not beam.visible) and float(_watcher.get("_away")) <= 0.0,
				"(presence %.2f)" % _watcher.presence)
		_check("asleep by an unarmed turret: the full odds", is_equal_approx(_watcher.sleeping_odds(Vector3.ZERO), _watcher.sleep_odds),
				"(%.2f)" % _watcher.sleeping_odds(Vector3.ZERO))
		var cable: Power.Line = _power.call(&"_new_cable")
		_power.call(&"_plug", cable, 0, _turret, 0)
		_power.call(&"_plug", cable, 1, _battery, 1)
		var p0: Vector3 = _power.call(&"_end_point", cable, 0)
		var p1: Vector3 = _power.call(&"_end_point", cable, 1)
		cable.pts = PackedVector3Array([p0, p0.lerp(p1, 0.5), p1])
		cable.old = cable.pts.duplicate()
	if _step == 480:
		var beam := _turret.node.get_node_or_null("Laser") as MeshInstance3D
		_check("armed: its head is round on the Watcher and its beam is on it", beam != null and beam.visible and float(_watcher.get("_shot")) > 0.0,
				"(%s; shot for %.2f s)" % [_turret.state, float(_watcher.get("_shot"))])
		_check("asleep by an armed turret: less than half the odds", _watcher.sleeping_odds(Vector3.ZERO) < _watcher.sleep_odds * 0.5,
				"(%.2f)" % _watcher.sleeping_odds(Vector3.ZERO))
	if _step == 700:
		var beam := _turret.node.get_node_or_null("Laser") as MeshInstance3D
		_check("after its seconds of that the Watcher is gone, and stays away", _watcher.presence <= 0.0 and float(_watcher.get("_away")) > 60.0 and not beam.visible,
				"(presence %.2f, away for %.0f s more)" % [_watcher.presence, float(_watcher.get("_away"))])
		_check("driven off: no odds of dying asleep", _watcher.sleeping_odds(Vector3.ZERO) == 0.0)
		print("defence: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
		return true
	return false
