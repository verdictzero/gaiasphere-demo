extends SceneTree

# SLEEP (SCRIPT_sleep.gd): no sleeping by day unless tired; lying, sleep comes
# sooner to a sound mind than a disturbed one; asleep, fatigue goes and Vitals
# says so (which is what hides a sleeper from the Watcher); a sound mind sleeps
# the night through and a disturbed one is woken again and again; and morning
# gets you up.
#
#   godot --headless --path . --script res://tests/CHECK_sleep.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("sleep: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _kit() -> Array:
	var body := CharacterBody3D.new()
	body.set_script(load("res://tests/STUB_body.gd"))
	root.add_child(body)
	var v := Vitals.new()
	v._explorer = body
	v._view = Control.new()
	var s := Sleep.new()
	s._explorer = body
	s._vitals = v
	return [body, v, s]


## A night of `s.night_length` seconds lain through: how many times woken, and
## how long was spent awake in it.
func _night(v: Vitals, s: Sleep) -> Array:
	s.night_override = true
	s.lie_down()
	var wakes := [0]
	var count := func(in_night: bool) -> void:
		if in_night:
			wakes[0] += 1
	s.woke.connect(count)
	var gone := 0.0
	var awake := 0.0
	while gone < s.night_length:
		var dt := 0.5 if s.state == Sleep.ASLEEP else 0.1
		if s.state != Sleep.ASLEEP:
			awake += dt
		s.step(dt)
		gone += dt
	s.woke.disconnect(count)
	s.night_override = false
	s.step(0.5)
	Engine.time_scale = 1.0
	return [wakes[0], awake]


func _process(_dt: float) -> bool:
	var kit := _kit()
	var v: Vitals = kit[1]
	var s: Sleep = kit[2]
	s.night_override = false
	_check("no sleep by day, rested", not s.lie_down() and s.state == Sleep.UP, "(%s)" % s.cannot())
	v.fatigue = 80.0
	_check("sleep by day, tired", s.lie_down() and s.state == Sleep.LYING)
	_check("  and the body is told it lies", kit[0].get("asleep") == true)
	var t := 0.0
	while s.state == Sleep.LYING and t < 200.0:
		s.step(0.1)
		t += 0.1
	_check("  sleep comes", s.state == Sleep.ASLEEP and v.asleep and is_equal_approx(Engine.time_scale, s.speed), "(after %.1f s)" % t)
	var sound_nod := t
	# (Woken or not on the way: until it is over.)
	while s.state != Sleep.UP and t < 9000.0:
		s.step(0.5)
		t += 0.5
	_check("  and ends rested, and up", s.state == Sleep.UP and v.fatigue <= 0.0 and not v.asleep and is_equal_approx(Engine.time_scale, 1.0), "(fatigue %.1f)" % v.fatigue)
	# A disturbed mind is longer about it.
	v.psychosis = 90.0
	v.fatigue = 80.0
	_check("sleep is longer coming to a disturbed mind", s.nod_time() > sound_nod * 3.0, "(%.1f s against %.1f)" % [s.nod_time(), sound_nod])
	# Whole nights, in the open (the test has no roof): sound, and disturbed.
	var sound := 0
	var sound_awake := 0.0
	var ill := 0
	var ill_awake := 0.0
	for n in 30:
		v.psychosis = 0.0
		v.fatigue = 50.0
		var a := _night(v, s)
		sound += int(a[0])
		sound_awake += float(a[1])
		v.psychosis = 90.0
		v.fatigue = 50.0
		var b := _night(v, s)
		ill += int(b[0])
		ill_awake += float(b[1])
	_check("a sound mind in the open is woken now and then", sound < 45, "(%.1f wakings a night, %.0f s awake)" % [sound / 30.0, sound_awake / 30.0])
	_check("a disturbed mind is woken again and again", ill > sound * 2 and ill >= 45, "(%.1f wakings a night, %.0f s awake)" % [ill / 30.0, ill_awake / 30.0])
	_check("  and is awake far more of the night", ill_awake > sound_awake * 3.0)
	_check("morning gets you up", s.state == Sleep.UP and not v.asleep)
	# A night in the open troubles the mind.
	v.psychosis = 10.0
	_night(v, s)
	_check("a night in the open adds psychosis", v.psychosis > 15.0, "(10 -> %.1f)" % v.psychosis)
	# SHELTER: a bed in a building is slept in sooner, broken less, eases the
	# mind, and hides the one lying in it.
	v.psychosis = 60.0
	s.shelter_override = 0.0
	s.night_override = true
	s.lie_down()
	var open_nod := s.nod_time()
	var open_wakes := s.wakes_a_night()
	_check("in the open, lying, nothing hides you", v.hidden == 0.0)
	s.get_up()
	s.shelter_override = 1.0
	s.lie_down()
	_check("indoors sleep comes sooner", s.nod_time() < open_nod * 0.5, "(%.1f s against %.1f)" % [s.nod_time(), open_nod])
	_check("  and is broken less", s.wakes_a_night() < open_wakes * 0.5, "(%.1f wakings a night against %.1f)" % [s.wakes_a_night(), open_wakes])
	_check("  and lying there you are hidden", v.hidden > 0.7, "(%.2f)" % v.hidden)
	s.get_up()
	_check("  up, you are not", v.hidden == 0.0)
	v.psychosis = 40.0
	v.fatigue = 50.0
	_night(v, s)
	_check("a night indoors eases the mind", v.psychosis < 20.0, "(40 -> %.1f)" % v.psychosis)
	s.shelter_override = null
	_check("words for it", Sleep.shelter_words(1.0) == "indoors" and Sleep.shelter_words(0.5) == "sheltered" and Sleep.shelter_words(0.0) == "in the open")
	# THE BEDROLL: set down, it is there to be looked at and used; not from
	# too far, and not looking away.
	root.add_child(s)
	var bed := s.set_down(Vector3(0, 0, -2))
	_check("a bedroll set down is an eight-sided thing in the world", bed.is_inside_tree() and (bed as MeshInstance3D).mesh.get_faces().size() == 24, "(%d corners of faces)" % (bed as MeshInstance3D).mesh.get_faces().size())
	_check("  looked at, it is found", s.bed_on(Vector3(0, 0.4, 0), Vector3(0, 0, -1)) == bed)
	_check("  looked away from, it is not", s.bed_on(Vector3(0, 0.4, 0), Vector3(1, 0, 0)) == null)
	_check("  nor from too far", s.bed_on(Vector3(0, 0.4, 9), Vector3(0, 0, -1)) == null)
	s.night_override = true
	_check("  the use button on it lies you down", s.try_use(Vector3(0, 0.4, 0), Vector3(0, 0, -1)) and s.state == Sleep.LYING)
	_check("  and on nothing does nothing", not s.try_use(Vector3(0, 0.4, 0), Vector3(1, 0, 0)))
	s.get_up()
	print("sleep: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
