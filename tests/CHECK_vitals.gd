extends SceneTree

# HUNGER AND STAMINA: running spends stamina until there is none and running
# stops; rest brings it back and costs food; an empty stomach lowers the ceiling
# and slows the return; a berry puts food back.
#
#   godot --headless --path . --script res://tests/CHECK_vitals.gd

func _process(_dt: float) -> bool:
	var body := CharacterBody3D.new()
	body.set_script(load("res://tests/STUB_body.gd"))
	root.add_child(body)
	var v := Vitals.new()
	v._explorer = body
	v._view = Control.new()
	v._epitaph = Label.new()
	v._epitaph_note = Label.new()
	v._shroud = ColorRect.new()
	var ok := true
	# Run flat out.
	body.running = true
	var seconds := 0.0
	while not v.spent and seconds < 60.0:
		v._process(0.1)
		seconds += 0.1
	print("vitals: ran for %.1f s before stopping; can run: %s; food left %.1f" % [seconds, body.run_allowed, v.hunger])
	ok = ok and v.spent and not body.run_allowed and seconds > 8.0 and seconds < 30.0
	# Stand and breathe.
	body.running = false
	var food_before := v.hunger
	seconds = 0.0
	while v.stamina < 99.0 and seconds < 60.0:
		v._process(0.1)
		seconds += 0.1
	print("vitals: back to full in %.1f s, for %.2f food; can run: %s" % [seconds, food_before - v.hunger, body.run_allowed])
	ok = ok and body.run_allowed and v.stamina >= 99.0 and food_before - v.hunger > 1.0
	var fed_time := seconds
	# The same on an empty stomach.
	v.hunger = 0.0
	for i in 100:
		v._process(0.1)
	print("vitals: starving, stamina settles at %.0f of a ceiling of %.0f" % [v.stamina, v.ceiling()])
	ok = ok and v.stamina <= v.ceiling() + 0.5 and v.ceiling() < 40.0
	v.stamina = 0.0
	v.spent = true
	seconds = 0.0
	while v.stamina < v.ceiling() - 0.5 and seconds < 120.0:
		v._process(0.1)
		seconds += 0.1
	print("vitals: starving, a third as much comes back in %.1f s (fed: all of it in %.1f s)" % [seconds, fed_time])
	ok = ok and seconds > fed_time * 0.9
	# Eat.
	v.eat(v.berry_food)
	v.eat(v.berry_food)
	v.eat(v.berry_food)
	print("vitals: three berries on, food %.0f, ceiling %.0f" % [v.hunger, v.ceiling()])
	ok = ok and v.hunger > 40.0 and v.ceiling() > 99.0
	# THE MIND. Psychosis starts at nothing and stays there in comfort; a
	# discomfort told to it makes it climb, a comfort eases it; fatigue climbs
	# awake, tells on stamina's ceiling, and sleep takes it away.
	var m := Vitals.new()
	m._explorer = body
	m._view = Control.new()
	ok = ok and m.psychosis == 0.0 and m.fatigue == 0.0 and m.scrutiny() == 0.0
	for i in 600:
		m._process(0.1)
	print("vitals: a minute at ease: psychosis %.1f, fatigue %.1f, comfort %.2f" % [m.psychosis, m.fatigue, m.comfort])
	ok = ok and m.psychosis == 0.0 and m.fatigue > 1.0 and m.fatigue < 5.0
	m.set_comfort(&"test", -1.0)
	var stages := []
	m.mind_changed.connect(func(st: int) -> void: stages.append(st))
	for i in 3600:
		m._process(0.1)
		m.hunger = 100.0
		m.hydration = 100.0
	print("vitals: six minutes wretched: psychosis %.1f (scrutiny %.2f, stage %d, stages passed %s)" % [m.psychosis, m.scrutiny(), m.stage(), stages])
	ok = ok and absf(m.psychosis - 50.0) < 3.0 and stages.has(1) and not stages.has(3)
	m.set_comfort(&"test", 1.0)
	var was := m.psychosis
	for i in 600:
		m._process(0.1)
	ok = ok and m.psychosis < was - 2.0
	m.set_comfort(&"test", 0.0)
	m.fatigue = 100.0
	m.hunger = 100.0
	print("vitals: exhausted, stamina's ceiling is %.0f; comfort %.2f" % [m.ceiling(), m.comfort])
	ok = ok and m.ceiling() < 65.0
	m.sleep(8.0, true)
	ok = ok and m.fatigue == 0.0 and m.ceiling() > 99.0
	print("vitals: after the mind, psychosis %.1f, fatigue %.1f" % [m.psychosis, m.fatigue])
	# A swing.
	var before := v.stamina
	v.spend(v.swing_cost)
	ok = ok and absf(before - v.stamina - v.swing_cost) < 0.01
	# A short drop costs nothing; a long one hurts; a very long one is the end.
	v.health = 100.0
	var after: Array = []
	for drop in [[8.0, "3 m"], [18.0, "16 m"], [40.0, "80 m"]]:
		body.velocity = Vector3(0, -float(drop[0]), 0)
		body.grounded = false
		v._process(0.1)
		body.grounded = true
		body.velocity = Vector3.ZERO
		v._process(0.1)
		after.append(v.health)
		print("vitals: a %s drop (landing at %d m/s): health %.0f, put back at the start %d time(s)" % [drop[1], int(drop[0]), v.health, body.arrivals])
	ok = ok and after[0] == 100.0 and after[1] < 70.0 and after[1] > 50.0 and body.arrivals == 1 and after[2] == 100.0
	# Starving wears it down; fed, it mends, for food.
	v.health = 60.0
	v.hunger = 0.0
	for i in 100:
		v._process(0.1)
	var starved := v.health
	v.hunger = 90.0
	for i in 200:
		v._process(0.1)
	print("vitals: 10 s starving took health 60 -> %.1f; 20 s fed brought it to %.1f, food 90 -> %.1f" % [starved, v.health, v.hunger])
	ok = ok and starved < 56.0 and v.health > starved + 10.0 and v.hunger < 90.0
	print("vitals: %s" % ("ok" if ok else "FAILED"))
	quit(0 if ok else 1)
	return true
