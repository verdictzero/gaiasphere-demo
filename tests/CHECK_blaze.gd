extends SceneTree

# THE FIRE A FUSION REACTOR'S BLAST LEAVES (Power._blaze_at): there after the
# blast, burning whoever stands in it, dying down (fewer flames) and out in
# `blast_fire_lasts` (made short here); and a fire lit on the wood
# (Wildfire.spreads off) burning where it was lit and nowhere else.
#
#   godot --headless --path . --script res://tests/CHECK_blaze.gd

var _power: Power
var _me: Node3D
var _vitals: Node
var _n := 0
var _fails := 0
var _ratio_then := 1.0


func _check(what: String, ok: bool, detail := "") -> void:
	print("blaze: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	Engine.max_fps = 60
	var world := Node3D.new()
	root.add_child(world)
	_me = Node3D.new()
	_me.name = "Explorer"
	world.add_child(_me)
	_me.position = Vector3(40, 0, 0)
	var hurts := GDScript.new()
	hurts.source_code = "extends Node\nvar taken := 0.0\nfunc hurt(amount: float, _how: Variant = null) -> void:\n\ttaken += amount\n"
	hurts.reload()
	_vitals = Node.new()
	_vitals.set_script(hurts)
	_vitals.name = "Vitals"
	world.add_child(_vitals)
	_power = Power.new()
	_power.name = "Power"
	_power.blast_fire_lasts = 4.0
	world.add_child(_power)


func _ratio() -> float:
	var most := 0.0
	for fire: Dictionary in _power.get("_blaze"):
		for p: GPUParticles3D in (fire["node"] as Node3D).find_children("*", "GPUParticles3D", true, false):
			most = maxf(most, p.amount_ratio)
	return most


func _process(_d: float) -> bool:
	_n += 1
	match _n:
		3:
			_power.call(&"_blaze_at", Vector3.ZERO)
			_check("the blast leaves fires", (_power.get("_blaze") as Array).size() >= 8, "(%d)" % (_power.get("_blaze") as Array).size())
		30:
			_check("far off, they don't hurt", float(_vitals.get("taken")) == 0.0)
			_me.position = Vector3(0, 0, 0)
		60:
			var t := float(_vitals.get("taken"))
			_check("standing in one, it burns", t > 0.0, "(%.2f in half a second)" % t)
			_ratio_then = _ratio()
		150:
			_check("they die down", _ratio() < _ratio_then * 0.85, "(%.2f -> %.2f)" % [_ratio_then, _ratio()])
		330:
			_check("and go out", (_power.get("_blaze") as Array).is_empty())
			_check("Wildfire doesn't spread", not Wildfire.spreads)
			print("blaze: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			return true
	return false
