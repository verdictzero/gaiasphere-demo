extends SceneTree

# FIRE, by itself (no island: every square burns as grass does): lit at one place
# and left; then with a wind; then in the rain; then with water thrown on it.
#
#   godot --headless --path . --script res://tests/CHECK_wildfire.gd

class FakeEnviro extends Node:
	var _now := {"rain": 0.0}
	var wind := Vector3.ZERO
	var asked := ""
	func set_weather(to: String, _seconds := 12.0) -> void:
		asked = to
		_now["rain"] = 0.6
	func wind_vector() -> Vector3:
		return wind

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("fire: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _fresh(enviro: FakeEnviro) -> Wildfire:
	var fire := Wildfire.new()
	fire.enviro_path = NodePath("../Enviro")
	root.add_child(fire)
	fire.set("_enviro", enviro)
	fire.set_process(false)
	(fire.get("_rng") as RandomNumberGenerator).seed = 2027
	# (No rain sent for, but in the test of that: the others are of the fire alone.)
	fire.rain_at = 1 << 30
	enviro._now["rain"] = 0.0
	return fire


func _burnt(fire: Wildfire) -> Array:
	var out: Array = []
	for sq in fire.cells:
		if bool(fire.cells[sq]["burnt"]):
			out.append(sq)
	return out


func _initialize() -> void:
	Wildfire.spreads = true          # (off in the game for now: this is how it spreads when on)
	var enviro := FakeEnviro.new()
	enviro.name = "Enviro"
	root.add_child(enviro)
	# 1. Still air: it spreads, every way about alike, and each square burns out.
	var fire := _fresh(enviro)
	fire.ignite(Vector3.ZERO)
	for step in 4 * 240:
		fire.call(&"_burn", 0.25)
	var burnt := _burnt(fire)
	var east := 0
	var west := 0
	for sq: Vector2i in burnt:
		east += 1 if sq.x > 0 else 0
		west += 1 if sq.x < 0 else 0
	_check("still air, 240 s: it has spread and burnt out behind", burnt.size() > 12 and fire.burning.size() > 0,
			"(%d squares burnt, %d burning, %d east and %d west of where it was lit)" % [burnt.size(), fire.burning.size(), east, west])
	_check("... about evenly", east > 0 and west > 0 and float(maxi(east, west)) / float(mini(east, west)) < 2.6)
	fire.free()
	# 2. A wind out of the west: it runs east.
	enviro.wind = Vector3(1.0, 0, 0)
	fire = _fresh(enviro)
	fire.ignite(Vector3.ZERO)
	for step in 4 * 240:
		fire.call(&"_burn", 0.25)
	east = 0
	west = 0
	var far_east := 0
	for sq in fire.cells:
		if bool(fire.cells[sq]["burnt"]) or float(fire.cells[sq]["heat"]) > 0.0:
			east += 1 if sq.x > 0 else 0
			west += 1 if sq.x < 0 else 0
			far_east = maxi(far_east, sq.x)
	_check("a wind blowing east: it runs east", east > west * 2, "(%d east, %d west, as far as %d m)" % [east, west, far_east * 4])
	# 2b. Left to itself for a long while, it goes no further than its reach and is out.
	for step in 4 * 900:
		fire.call(&"_burn", 0.25)
	var furthest := 0.0
	var total := 0
	for sq in fire.cells:
		if bool(fire.cells[sq]["burnt"]):
			total += 1
			furthest = maxf(furthest, Wildfire.middle_of(sq).length())
	_check("left to burn: it burns itself out within its reach", fire.burning.is_empty() and furthest <= fire.burn_reach + 6.0 and total > 30,
			"(%d squares burnt, the furthest %.0f m from where it was lit, %d still burning; its reach is %.0f m)" % [total, furthest, fire.burning.size(), fire.burn_reach])
	fire.ignite(Vector3(4.0, 0, 300.0))
	# 3. Rain: it goes out, and wet ground will not light.
	enviro._now["rain"] = 1.0
	for step in 4 * 40:
		fire.call(&"_burn", 0.25)
	_check("heavy rain, 40 s: out", fire.burning.is_empty(), "(%d still burning)" % fire.burning.size())
	_check("... and soaked ground will not light", not fire.ignite(Vector3(far_east * 4.0 + 6.0, 0, 0)))
	fire.free()
	# 3b. A small fire brings no rain; a big one does, and it puts it out.
	enviro._now["rain"] = 0.0
	enviro.asked = ""
	fire = _fresh(enviro)
	fire.rain_at = 70
	fire.burn_reach = 14.0
	fire.ignite(Vector3.ZERO)
	for step in 4 * 400:
		fire.call(&"_burn", 0.25)
	var small := int(_burnt(fire).size())
	_check("a small fire burns out and no rain is sent for", enviro.asked == "" and fire.burning.is_empty() and small > 0 and small < 70,
			"(%d squares burnt)" % small)
	fire.free()
	fire = _fresh(enviro)
	fire.rain_at = 70
	fire.burn_reach = 400.0
	fire.ignite(Vector3.ZERO)
	var size_at := -1
	for step in 4 * 500:
		fire.call(&"_burn", 0.25)
		if size_at < 0 and enviro.asked != "":
			size_at = int(fire.get("_taken"))
	_check("a big one: rain is sent for when it has taken 70 squares, and it is out", enviro.asked == "rain" and size_at >= 70 and size_at < 90 and fire.burning.is_empty(),
			"(asked for \"%s\" at %d squares; %d still burning)" % [enviro.asked, size_at, fire.burning.size()])
	fire.free()
	# 4. Water thrown on it.
	enviro._now["rain"] = 0.0
	enviro.wind = Vector3.ZERO
	fire = _fresh(enviro)
	fire.ignite(Vector3.ZERO)
	for step in 4 * 80:
		fire.call(&"_burn", 0.25)
	var was := fire.burning.size()
	for sq: Vector2i in fire.burning.duplicate():
		var m := Wildfire.middle_of(sq)
		for k in 6:
			fire.douse(Vector3(m.x, 0, m.y), 2.6, 0.5)
	_check("water on every square alight: out", was > 0 and fire.burning.is_empty(), "(%d were burning, %d are)" % [was, fire.burning.size()])
	print("fire: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0)
