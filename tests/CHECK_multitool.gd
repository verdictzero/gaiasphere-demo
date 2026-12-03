extends SceneTree

# THE MULTITOOL'S MODES (SCRIPT_sword_play.gd), with no island: it is given at
# the start; in hand and looking at nothing it is the BLADE; looking at a power
# part, the HAMMER (turned over), and a blow takes the part down into the bag;
# with a part in hand to set down, the DRIVER; the remove button's `knock`
# brings the hammer out whatever is in hand. The blow on the part clanks.
#
#   godot --headless --path . --script res://tests/CHECK_multitool.gd

var _hand: SwordPlay
var _bag: Inventory
var _power: Power
var _cam: Camera3D
var _part: Power.Dev
var _n := 0
var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("multitool: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	Engine.max_fps = 60
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0, -0.5, 0)
	world.add_child(ground)
	var me := Node3D.new()
	me.name = "Explorer"
	world.add_child(me)
	_cam = Camera3D.new()
	_cam.position = Vector3(0, 1.6, 0)
	world.add_child(_cam)
	_cam.make_current()
	_bag = Inventory.new()
	_bag.name = "Inventory"
	world.add_child(_bag)
	_power = Power.new()
	_power.name = "Power"
	world.add_child(_power)
	_hand = SwordPlay.new()
	_hand.name = "SwordPlay"
	world.add_child(_hand)


func _select(id: String) -> void:
	for i in _bag.slots.size():
		if _bag.slots[i] != null and String(_bag.slots[i][0]) == id:
			if i >= Inventory.HOTBAR:
				var was: Variant = _bag.slots[0]
				_bag.slots[0] = _bag.slots[i]
				_bag.slots[i] = was
				i = 0
			_bag.selected = i
			return


func _process(_d: float) -> bool:
	_n += 1
	match _n:
		5:
			_check("the multitool is given at the start", _bag.count_of("multitool") == 1)
			_select("multitool")
			_cam.look_at(Vector3(0, 1.6, -10))
		10:
			_check("looking at nothing: the blade", _hand.tool == "blade", "(%s)" % _hand.tool)
			_part = _power.set_down("univ_tank", Transform3D(Basis(), Vector3(0, 0, -2.2)))
			_cam.look_at(Vector3(0, 0.6, -2.2))
		16:
			_check("looking at a part: the hammer", _hand.tool == "hammer", "(%s)" % _hand.tool)
			_hand.call(&"_cut", false)
		60:
			_check("the hammer takes the part down", not _power.devices.has(_part) and _bag.count_of("univ_tank") == 1)
			var sounds := _hand.find_children("*", "AudioStreamPlayer3D", true, false)
			_check("... with a clank", sounds.size() > 0 and String((sounds[0] as AudioStreamPlayer3D).stream.resource_path).contains("clank"),
					"(%s)" % (String((sounds[0] as AudioStreamPlayer3D).stream.resource_path) if sounds.size() > 0 else "no sound"))
			_select("univ_tank")
		66:
			_check("a part in hand to set down: the driver", _hand.tool == "driver", "(%s)" % _hand.tool)
		90:
			var multi: Node3D = _hand.get("_multi")
			_check("... upside down", multi.global_basis.y.dot(_cam.global_basis.y) < 0.0)
			_hand.knock()
		94:
			_check("the remove button's knock: the hammer, whatever is in hand", _hand.tool == "hammer")
		160:
			_check("... and then back to the driver", _hand.tool == "driver", "(%s)" % _hand.tool)
			print("multitool: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
			return true
	return false
