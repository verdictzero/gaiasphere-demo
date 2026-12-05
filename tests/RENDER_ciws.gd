extends SceneTree

# THE CIWS TURRET (the user: "it'll do a power gather particle effect then shoot
# a beam at nearby obelisk enemies, which will make them disappear"; "takes
# power and water as coolant, and outputs steam, needs cooling otherwise it'll
# explode"; "not immediately though"). A floor at night, a magic reactor, a
# turret, a Watcher held 60 m off:
#   no power            it does nothing
#   power, no water     it turns to the Watcher, gathers, fires; the Watcher is
#                       driven off (a flash, motes left hanging); brought back
#                       again and again, the turret heats and in the end BLOWS UP,
#                       but not on its first volleys
#   power and water     the same volleys and more: it stays cool, and gives steam
# Shots to --out: ciws_gather, ciws_beam, ciws_flash, ciws_motes, ciws_hot.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_ciws.gd -- --out=/some/folder

const DT := 1.0 / 60.0
const STOOD := Vector3(0, -0.1, -60)

var _out := "user://"
var _power: Power
var _watcher: Watcher
var _cam: Camera3D
var _box: Power.Dev
var _gun: Power.Dev
var _n := 0
var _fails := 0
var _phase := 0
var _since := 0
var _scares := 0
var _scared_at := -1
var _shots := {}
var _volleys_at_end := 0
var _hottest := 0.0
var _steamed := false


func _check(what: String, ok: bool, detail := "") -> void:
	print("ciws: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _port(dev: Power.Dev, key: String, role: String) -> int:
	for i in dev.sockets.size():
		if String(dev.sockets[i]["medium"]) == key and String(dev.sockets[i]["role"]) == role and dev.sockets[i]["cable"] == null:
			return i
	return -1


func _line(key: String, a: Power.Dev, b: Power.Dev) -> void:
	var line: Power.Line = _power.call(&"_new_cable", key)
	_power.call(&"_plug", line, 0, a, _port(a, key, "out"))
	_power.call(&"_plug", line, 1, b, _port(b, key, "in"))
	var p0: Vector3 = _power.call(&"_end_point", line, 0)
	var p1: Vector3 = _power.call(&"_end_point", line, 1)
	line.pts = PackedVector3Array([p0, p0.lerp(p1, 0.5), p1])
	line.old = line.pts.duplicate()


func _shot(name: String) -> void:
	if _shots.has(name):
		return
	_shots[name] = true
	root.get_texture().get_image().save_png(_out.path_join("ciws_" + name + ".png"))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.012, 0.016, 0.03)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.3, 0.36, 0.5)
	env.environment.ambient_light_energy = 0.35
	env.environment.glow_enabled = true
	root.add_child(env)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-40, 60, 0)
	moon.light_energy = 0.3
	moon.light_color = Color(0.55, 0.68, 1.0)
	root.add_child(moon)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(600, 1, 600)
	shape.shape = bs
	body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.3, 0.2)
	bm.material = mat
	floor_mesh.mesh = bm
	body.add_child(floor_mesh)
	root.add_child(body)
	body.global_position = Vector3(0, -0.5, 0)
	var me := CharacterBody3D.new()
	me.name = "Explorer"
	root.add_child(me)
	me.global_position = Vector3(40, 0, 40)
	_cam = Camera3D.new()
	_cam.fov = 58.0
	root.add_child(_cam)
	_watcher = Watcher.new()
	_watcher.name = "Watcher"
	_watcher.explorer_path = ^"../Explorer"
	_watcher.enviro_path = ^""
	_watcher.world_path = ^""
	_watcher.always = true
	_watcher.stands_off = Vector2(60.0, 60.0)
	root.add_child(_watcher)
	_watcher.scared.connect(func() -> void:
		_scares += 1
		_scared_at = _n
		if _scares == 1:
			_cam.look_at_from_position(STOOD + Vector3(9, 3.5, 15), STOOD + Vector3(0, 4.5, 0)))
	_power = Power.new()
	_power.name = "Power"
	root.add_child(_power)


## The Watcher held where it is wanted, all there (or let be, driven off).
func _hold() -> void:
	_watcher.set("_away", 0.0)
	_watcher.set("_placed", true)
	_watcher.set("_move_in", 9999.0)
	_watcher.global_position = STOOD
	_watcher.presence = 1.0


func _process(_d: float) -> bool:
	_n += 1
	_since += 1
	_power.set_process(false)
	if _n == 1:
		_box = _power.set_down("univ_magic", Transform3D(Basis(), Vector3(-14, 0, 10)))
		_gun = _power.set_down("univ_ciws", Transform3D(Basis(), Vector3.ZERO))
		_check("it has plates in and out", _port(_gun, "u_power", "in") >= 0 and _port(_gun, "u_water", "in") >= 0 and _port(_gun, "u_steam", "out") >= 0)
		_cam.look_at_from_position(Vector3(11, 6.0, 13), Vector3(-1, 5.5, -16))
		return false
	if _n % 6 == 0:
		_power.call(&"_univ", DT * 6.0)
	_power.call(&"_univ_show", DT)
	var gun: Dictionary = _gun.gun if _power.devices.has(_gun) else {}
	match _phase:
		0:
			# NO POWER.
			_hold()
			if _since == 90:
				_check("no power: it does nothing", _gun.state == "no power" and int(gun["volleys"]) == 0, "(%s)" % _gun.note)
				_line("u_power", _box, _gun)
				_phase = 1
				_since = 0
		1:
			# POWER, NO WATER: until it blows up.
			if not _power.devices.has(_gun):
				_check("with no coolant it blows up in the end, but not at once", _volleys_at_end >= 3 and _scares >= 1,
						"(after %d volleys, the Watcher driven off %d times; hottest %d°)" % [_volleys_at_end, _scares, int(_hottest)])
				_gun = _power.set_down("univ_ciws", Transform3D(Basis(), Vector3.ZERO))
				_line("u_power", _box, _gun)
				_line("u_water", _box, _gun)
				_scares = 0
				_scared_at = -1
				_phase = 2
				_since = 0
				return false
			_volleys_at_end = int(gun["volleys"])
			_hottest = maxf(_hottest, _gun.temp)
			# (Driven off, it is let go for a while: its flash, and what it leaves.)
			if _scared_at < 0 or _n - _scared_at > 200:
				_hold()
			# (Its going looked at from near: the flash, and the motes it leaves.)
			if _scares == 1 and _n - _scared_at < 190:
				_cam.look_at_from_position(STOOD + Vector3(9, 3.5, 15), STOOD + Vector3(0, 4.5, 0))
			elif _scares == 1 and _n - _scared_at == 190:
				_cam.look_at_from_position(Vector3(11, 6.0, 13), Vector3(-1, 5.5, -16))
			if _scares == 1 and _n - _scared_at == 6:
				_shot("flash")
			if _scares == 1 and _n - _scared_at == 60:
				_shot("motes_early")
			if _scares == 1 and _n - _scared_at == 150:
				_check("the Watcher is driven off by its beam", _watcher.presence < 0.2, "(after %d volleys)" % int(gun["volleys"]))
				_shot("motes")
			if float(gun["gather"]) > _power.ciws_gathers * 0.8:
				_shot("gather")
			if _gun.state == "firing" and float(gun["fire"]) < _power.ciws_fires * 0.5:
				_shot("beam")
			if _gun.temp > _power.reactor_melts_at * 0.8:
				_shot("hot")
			if _since > 60 * 240:
				_check("with no coolant it blows up in the end", false, "(still standing at %d° after %d volleys)" % [int(_gun.temp), _volleys_at_end])
				return true
		2:
			# POWER AND WATER: more volleys than blew the other up, and it stands.
			if not _power.devices.has(_gun):
				_check("cooled, it does not blow up", false)
				return true
			if _scared_at < 0 or _n - _scared_at > 200:
				_hold()
			if (_power.call(&"_univ_makes", _gun, _gun.has) as Dictionary).has("u_steam"):
				_steamed = true
			if int(gun["volleys"]) >= _volleys_at_end + 3:
				_check("cooled by water, it goes on firing and stays far from melting", _gun.temp < _power.reactor_melts_at * 0.4,
						"(%d° after %d volleys)" % [int(_gun.temp), int(gun["volleys"])])
				_check("... and gives steam while it is hot", _steamed)
				print("ciws: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
				return true
			if _since > 60 * 240:
				_check("cooled, it goes on firing", false, "(%d volleys)" % int(gun["volleys"]))
				return true
	return false
