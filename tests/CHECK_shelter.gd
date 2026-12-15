extends SceneTree

# IS THE BED IN A BUILDING (Sleep.shelter_at)? Boxes stood up as a Building's
# pieces are: nothing round the bed is the open; a roof alone is half; four
# walls and a roof is a room; and the same boxes NOT a Building's count for
# nothing as walls (a roof of them is only a cave's worth).
#
#   godot --headless --path . --script res://tests/CHECK_shelter.gd

var _n := 0
var _fails := 0
var _sleep: Sleep
var _house: Node3D
var _rocks: Node3D


func _check(what: String, ok: bool, detail := "") -> void:
	print("shelter: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _slab(under: Node3D, at: Vector3, size: Vector3) -> void:
	var piece := Node3D.new()
	under.add_child(piece)
	var body := StaticBody3D.new()
	piece.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	piece.position = at


func _room(under: Node3D, mid: Vector3, walls: bool, roof: bool) -> void:
	if roof:
		_slab(under, mid + Vector3(0, 3.0, 0), Vector3(5, 0.2, 5))
	if walls:
		for side: Vector3 in [Vector3(2.5, 1.5, 0), Vector3(-2.5, 1.5, 0), Vector3(0, 1.5, 2.5), Vector3(0, 1.5, -2.5)]:
			_slab(under, mid + side, Vector3(0.2, 3, 5.2) if side.x != 0.0 else Vector3(5.2, 3, 0.2))


func _initialize() -> void:
	var body := CharacterBody3D.new()
	body.set_script(load("res://tests/STUB_body.gd"))
	root.add_child(body)
	body.global_position = Vector3(500, 0, 0)
	_sleep = Sleep.new()
	_sleep._explorer = body
	_sleep._vitals = Vitals.new()
	_house = Building.new()
	_house.set_script(load("res://scripts/world/SCRIPT_building.gd"))
	root.add_child(_house)
	_rocks = Node3D.new()
	root.add_child(_rocks)
	_room(_house, Vector3(0, 0, 0), true, true)         # a room
	_room(_house, Vector3(40, 0, 0), false, true)       # a roof on nothing
	_room(_house, Vector3(80, 0, 0), true, false)       # walls and sky
	_room(_rocks, Vector3(120, 0, 0), true, true)       # the same, not built: a cave


func _process(_d: float) -> bool:
	_n += 1
	if _n < 6:
		return false
	var room := _sleep.shelter_at(Vector3(0, 0, 0))
	var roof := _sleep.shelter_at(Vector3(40, 0, 0))
	var walls := _sleep.shelter_at(Vector3(80, 0, 0))
	var cave := _sleep.shelter_at(Vector3(120, 0, 0))
	var open := _sleep.shelter_at(Vector3(200, 0, 0))
	_check("a room is all of it", room > 0.95, "(%.2f, %s)" % [room, Sleep.shelter_words(room)])
	_check("a roof alone is half", absf(roof - 0.5) < 0.01, "(%.2f, %s)" % [roof, Sleep.shelter_words(roof)])
	_check("walls and sky is half", absf(walls - 0.5) < 0.01, "(%.2f)" % walls)
	_check("rock overhead, nothing built, is a cave's worth", absf(cave - _sleep.cave_shelter) < 0.01, "(%.2f)" % cave)
	_check("the open is none", open == 0.0, "(%.2f, %s)" % [open, Sleep.shelter_words(open)])
	print("shelter: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
	return true
