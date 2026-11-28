extends SceneTree

# WHAT A BIG FIRE COSTS (no island): a wind-driven fire grown until it is at its
# most squares alight, then timed: the whole of it worked on at once (what the
# test does, and what the game used to do four times a second), and one frame's
# share of it at sixty frames a second (what the game does now).
#
#   godot --headless --path . --script res://tests/TIME_wildfire.gd

class FakeEnviro extends Node:
	var _now := {"rain": 0.0}
	func wind_vector() -> Vector3:
		return Vector3(0.6, 0, 0.2)


func _initialize() -> void:
	var enviro := FakeEnviro.new()
	root.add_child(enviro)
	var fire := Wildfire.new()
	root.add_child(fire)
	fire.set("_enviro", enviro)
	fire.set_process(false)
	(fire.get("_rng") as RandomNumberGenerator).seed = 7
	for k in 40:
		fire.ignite(Vector3(k * 9.0, 0, (k % 5) * 11.0))
	var grown := 0
	while fire.burning.size() < 450 and grown < 4000:
		fire.call(&"_burn", 0.25)
		grown += 1
	var alight := fire.burning.size()
	var shut := 0
	for sq: Vector2i in fire.burning:
		if bool(fire.cells[sq].shut):
			shut += 1
	var t0 := Time.get_ticks_usec()
	for k in 40:
		fire.call(&"_burn", 0.25)
	var whole := float(Time.get_ticks_usec() - t0) / 40.0 / 1000.0
	# A frame's share: a sixtieth of a second's worth of the list.
	t0 = Time.get_ticks_usec()
	var frames := 240
	for k in frames:
		var n := fire.burning.size()
		var share := clampi(int(ceil(float(n) / 60.0 / 0.5)), 1, n)
		var cursor := int(fire.get("_cursor"))
		for i in share:
			cursor = cursor % fire.burning.size()
			if bool(fire.call(&"_burn_square", fire.burning[cursor], 0.5)):
				cursor += 1
		fire.set("_cursor", cursor)
	var slice := float(Time.get_ticks_usec() - t0) / float(frames) / 1000.0
	print("time: %d squares alight (%d of them inside the fire, not asked about their neighbours), %d records kept" % [alight, shut, fire.cells.size()])
	print("time: all of them at once: %.2f ms; one frame's share: %.3f ms" % [whole, slice])
	quit(0)
