extends SceneTree

# THE ANGLER BASS, in the game itself: the first swim is spared; out of one's
# depth for `patience` seconds and it kills, having shown itself first; it does
# in the river as in the mere; the shore saves you, up to the bite; a straight
# swim across the mere is just possible; and it leaves alone whoever it should.
# All the while it stays in the water. (About a minute.)
#
#   godot --headless --path . --fixed-fps 60 --script res://tests/CHECK_angler_bass.gd

const DT := 1.0 / 60.0

var _scene: Node
var _bass: AnglerBass
var _who: CharacterBody3D
var _vitals: Vitals
var _water: RiverWater
var _flows: FlowTerrain
var _steps: Array[Callable] = []
var _t := 0.0
var _new := true
var _bad := 0
var _log := {}


func _initialize() -> void:
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _ok(good: bool, what: String) -> void:
	print("angler bass: %s %s" % ["ok  " if good else "FAIL", what])
	_bad += 0 if good else 1


## A place on the mere, `into` metres in from its outer shore on bearing `th`.
func _mere(th: float, into: float) -> Vector3:
	var r := _flows.lagoon_shores(th).y - into
	var mid := _flows.lagoon_center()
	var p := Vector3(mid.x + cos(th) * r, 0.0, mid.y + sin(th) * r) + _water.global_position
	p.y = _water.global_position.y + _water.lagoon_level() - 1.35
	return p


func _put(at: Vector3) -> void:
	_who.global_position = at
	_who.velocity = Vector3.ZERO


func _ashore() -> void:
	var p := _mere(2.0, -6.0)
	p.y = float(_scene.get_node("GaiaSphere").call(&"height_at", p, 0.0)) + 0.1
	_put(p)


## What it is seen to do, tick by tick.
func _watch() -> void:
	var s := _bass.state
	if not _log.has(s):
		_log[s] = {"from": _t, "soaked": _bass.soaked, "far": _bass.global_position.distance_to(_who.global_position)}
	_log[s]["to"] = _t
	if s == AnglerBass.AWAY:
		return
	var at := _bass.global_position
	var level := _water.world_level_at(at)
	var bed := float(_scene.get_node("GaiaSphere").call(&"height_at", at, 0.0))
	if is_nan(level) or level - bed < 1.0 or (at.y > level + 0.3 and s != AnglerBass.BITE and s != AnglerBass.RUSH):
		_log["dry"] = int(_log.get("dry", 0)) + 1
	if s == AnglerBass.STALK:
		_log["near"] = minf(float(_log.get("near", INF)), at.distance_to(_who.global_position))
		_log["lure"] = maxf(float(_log.get("lure", -INF)), _bass._light.global_position.y - level)
		_log["lit"] = maxf(float(_log.get("lit", 0.0)), _bass._light.light_energy)


func _killed(where: String) -> bool:
	if _new:
		_log = {}
	_watch()
	if _bass.eaten == 0 and _t < 85.0:
		return false
	_ok(_bass.eaten == 1, "%s: eaten, %.1f s in the water" % [where, _log.get("soaked_at", 0.0) + _t])
	var st: Dictionary = _log.get(AnglerBass.STALK, {})
	_ok(not st.is_empty() and float(st["to"]) - float(st["from"]) > 10.0, "%s: seen for %.1f s first, from %.0f m off to %.0f m, lit (%.1f), the lure up to %.1f m over the water" % [where,
			float(st.get("to", 0.0)) - float(st.get("from", 0.0)), float(st.get("far", 0.0)), float(_log.get("near", 0.0)), float(_log.get("lit", 0.0)), float(_log.get("lure", 0.0))])
	var ru: Dictionary = _log.get(AnglerBass.RUSH, {"from": 0.0, "to": 0.0, "far": 0.0})
	_ok(_log.has(AnglerBass.RUSH) and _t - float(ru["from"]) < 2.0, "%s: from the rush (%.0f m off) to the end %.2f s" % [where, ru["far"], _t - float(ru["from"])])
	_ok(int(_log.get("dry", 0)) == 0, "%s: always in the water (%d ticks not)" % [where, int(_log.get("dry", 0))])
	_ok(_vitals._epitaph.text == "YOU WERE EATEN", "%s: the screen says %s %s" % [where, _vitals._epitaph.text, _vitals._epitaph_note.text])
	return true


func _plan() -> void:
	# The start: on the bed of the mere, in the wreck.
	_steps.append(func() -> bool:
		if _t < 3.0:
			return false
		_ok(_bass.soaked > 2.0 and _bass.allowance() == _bass.first_patience and _bass.state == AnglerBass.AWAY, "the first swim: %.0f s allowed" % _bass.allowance())
		_ashore()
		return true)
	_steps.append(func() -> bool:
		if _t < 3.0:
			return false
		_ok(_bass.allowance() == _bass.patience and _bass.soaked < 0.1, "once ashore: %.0f s from now on" % _bass.allowance())
		_put(_mere(2.0, 80.0))
		return true)
	# The whole of it, treading water out in the middle.
	_steps.append(_killed.bind("the mere"))
	_steps.append(func() -> bool:
		if _t < 4.0:
			return false
		var ring: Variant = _scene.get_node("Afterlife").call(&"ring")
		_ok(ring is Vector3 and _who.global_position.distance_to(ring) < 12.0 and _bass.state == AnglerBass.AWAY and _bass.soaked < 0.1 and not _bass.visible, "back in the ring, and it is gone")
		_bass.eaten = 0
		var r: FlowTerrain.River = _flows.rivers[0]
		var p := r.points[200]
		_put(Vector3(p.x, 0.0, p.y) + _water.global_position)
		_who.global_position.y = _water.world_level_at(_who.global_position) - 1.35
		return true)
	_steps.append(_killed.bind("the river"))
	# Out of the water in time: as it goes round, and in the rush.
	for late in [false, true]:
		_steps.append(func() -> bool:
			if _t < 4.0:
				return false
			_bass.eaten = 0
			_put(_mere(2.0, 60.0))
			return true)
		_steps.append(func() -> bool:
			if _new:
				_bass.soaked = _bass.patience - (5.0 if late else 15.0)
			var there := _bass.state == AnglerBass.RUSH if late else (_bass.state == AnglerBass.STALK and _bass._t > 3.0)
			if not there and _t < 20.0:
				return false
			_ok(there, "it is %s" % ["in the rush" if late else "going round them"])
			_ashore()
			return true)
		_steps.append(func() -> bool:
			if _t < 9.0:
				return false
			_ok(_bass.eaten == 0 and _bass.state == AnglerBass.AWAY, "ashore in time%s: it goes" % [", in the rush itself" if late else ""])
			return true)
	# Whom it leaves alone.
	for who in ["god mode", "flying"]:
		_steps.append(func() -> bool:
			if _new:
				Vitals.debug = who == "god mode"
				_who.set("flying", who == "flying")
				_put(_mere(2.0, 60.0))
				_bass.soaked = 100.0
			if _t < 2.0:
				return false
			_ok(_bass.state == AnglerBass.AWAY and _bass.eaten == 0, "%s: left alone" % who)
			Vitals.debug = false
			_who.set("flying", false)
			_bass.soaked = 0.0
			return true)
	# Straight across, from the shore to the islet's.
	_steps.append(func() -> bool:
		if _new:
			_put(_mere(2.0, 2.0))
			var to := _flows.lagoon_center()
			_who.rotation.y = atan2(-(to.x - _who.global_position.x), -(to.y - _who.global_position.z))
			_bass.soaked = 0.0
			_log = {}
		_watch()
		Input.action_press(&"wv_forward")
		var off := Vector2(_who.global_position.x, _who.global_position.z).distance_to(_flows.lagoon_center())
		_log["most"] = maxf(float(_log.get("most", 0.0)), _bass.soaked)
		if _bass.eaten == 0 and off > _flows.lagoon_shores(2.0).x + 2.0 and _t < 90.0:
			return false
		Input.action_release(&"wv_forward")
		_ok(_bass.eaten == 0 and _t < 90.0, "straight across the mere in %.0f s, not eaten (%.0f s of the %.0f used)" % [_t, _log["most"], _bass.patience])
		return true)


func _process(_dt: float) -> bool:
	if _bass == null:
		_bass = _scene.get_node("AnglerBass")
		_who = _scene.get_node("Explorer")
		_vitals = _scene.get_node("Vitals")
		_water = _scene.get_node("RiverWater")
	if _steps.is_empty():
		if not bool(_who.get("arrived")) or _scene.has_node("LoadingCover") or PadNav.menu_up():
			return false
		_flows = _water._flows
		var enviro := _scene.get_node("Enviro")
		enviro.advance = false
		enviro.hour = 11.0
		_plan()
		return false
	if _steps[0].call():
		_steps.pop_front()
		_t = 0.0
		_new = true
	else:
		_t += DT
		_new = false
	if _steps.is_empty():
		print("angler bass: %s" % ("ALL OK" if _bad == 0 else "%d FAILED" % _bad))
		quit(0 if _bad == 0 else 1)
		return true
	return false
