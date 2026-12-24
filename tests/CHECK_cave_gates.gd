extends SceneTree

# THE GATES OF THE CAVE SYSTEM ARE NEVER SEEN, AND ASK AT THE MOUTH (the user:
# "make sure the cave entrance isnt visible and his hidden around corners the
# player cant see, they should be prompted to enter the cave system much
# sooner"). Of every way in, with the cave's own rock stood up solid and a
# stand-in for the player:
#   - the black wall is in sight from nowhere the player can stand: not from any
#     point of the passage where they are stopped (all that is seen from further
#     out is seen through there), nor from anywhere on the way down to it;
#   - the question comes before the mouth, is there all the way to the stop, and
#     is not asked looking out, from beside the hollow or from over the tunnel;
#   - who walks past the stop is stood back at it;
#   - yes goes in; from where that puts them no wall is in sight and nothing is
#     asked; and coming back up it is all the same again, and they are let out;
#   - who is stood in the cave with the island about them (a save loaded there)
#     is taken to be in the cave, and the other way about.
#
#   godot --headless --path . --script res://tests/CHECK_cave_gates.gd

const WORLD := "extends Node3D\nvar field\nfunc get_field(): return field\n"
const BODY := "extends CharacterBody3D\nvar flying := false\nvar driving = null\n"

var _fails := 0
var _cave: Cave
var _who: CharacterBody3D
var _cam: Camera3D
var _g := -1
var _step := 0
var _wait := 0
var _space: PhysicsDirectSpaceState3D


func _check(what: String, ok: bool, detail := "") -> void:
	print("cave gates: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _made(source: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = source
	s.reload()
	return s


func _initialize() -> void:
	var field: IslandField = (load("res://data/ISLANDFIELD_forest_003_r2.tres") as IslandField).duplicate(true)
	field.prepare()
	var scene := Node3D.new()
	var world := Node3D.new()
	world.set_script(_made(WORLD))
	world.name = "World"
	world.set("field", field)
	scene.add_child(world)
	_who = CharacterBody3D.new()
	_who.set_script(_made(BODY))
	_who.name = "Explorer"
	_cam = Camera3D.new()
	_cam.position.y = 1.65
	_who.add_child(_cam)
	_who.position = Vector3(0, 500, 0)
	scene.add_child(_who)
	_cave = Cave.new()
	_cave.name = "Cave"
	_cave.world_path = ^"../World"
	scene.add_child(_cave)
	root.add_child(scene)
	_cam.make_current()


## The points of the air across the passage at step `i`: a grid over it and past
## its walls' line, less what is in the rock.
func _across(gate: Dictionary, i: int, rows: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var foot: Vector3 = gate["at"][i]
	var f: Vector2 = gate["ahead"][i]
	var r := Vector3(-f.y, 0.0, f.x)
	var mid := foot + Vector3.UP * 1.5
	for a in rows:
		for b in rows:
			var q := foot + r * float(gate["wide"][i]) * lerpf(-1.2, 1.2, float(a) / float(rows - 1)) \
					+ Vector3.UP * lerpf(0.1, float(gate["tall"][i]) * 1.15, float(b) / float(rows - 1))
			if _space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, q)).is_empty():
				out.append(q)
	return out


## How many of the lines from the air at `from` to all over the wall get to it:
## ALL of it, to its very edges, which stand in the rock: a corner of one came
## out through the rock of the passage it doubles back under, and was seen.
func _seen(gate: Dictionary, wall: String, from: PackedVector3Array) -> int:
	var body: StaticBody3D = gate[wall]
	var size := ((body.get_child(1) as CollisionShape3D).shape as BoxShape3D).size
	var n := 0
	for eye in from:
		for a in 15:
			for b in 11:
				var on := body.global_transform * Vector3(size.x * lerpf(-0.49, 0.49, float(a) / 14.0), size.y * lerpf(-0.49, 0.49, float(b) / 10.0), 0.0)
				var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, on))
				if hit.is_empty() or hit["collider"] == body:
					n += 1
	return n


## Is it asked at step `i`, looking along the passage (`way` 1: in, -1: back out)?
func _asked(gate: Dictionary, i: int, way: int) -> bool:
	var here: Vector3 = gate["at"][i]
	var d := (gate["at"][clampi(i + way * 4, 0, (gate["at"] as PackedVector3Array).size() - 1)] as Vector3) - here
	return _cave.can_use(here + Vector3.UP * 1.65, d.normalized())


## Whether the wall at step `i` goes into the rock all round.
func _shut(gate: Dictionary, wall: String, i: int) -> bool:
	var body: StaticBody3D = gate[wall]
	var size := ((body.get_child(1) as CollisionShape3D).shape as BoxShape3D).size
	var mid: Vector3 = (gate["at"][i] as Vector3) + Vector3.UP * float(gate["tall"][i]) * 0.5
	for k in 48:
		var a := TAU * float(k) / 48.0
		var out := Vector2(cos(a), sin(a))
		var far := minf(size.x * 0.5 / maxf(absf(out.x), 1e-3), size.y * 0.5 / maxf(absf(out.y), 1e-3))
		var q := PhysicsRayQueryParameters3D.create(mid, mid + (body.global_basis.x * out.x + Vector3.UP * out.y) * far)
		q.exclude = [body.get_rid()]
		if _space.intersect_ray(q).is_empty():
			return false
	return true


func _stand(gate: Dictionary, i: int) -> void:
	_who.global_position = (gate["at"][i] as Vector3) + Vector3.UP * 0.2
	_who.velocity = Vector3(5, 0, 5)


func _process(_dt: float) -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	if _g < 0:
		if Time.get_ticks_msec() > 120000:
			_check("the cave is built", false)
			quit(1)
			return true
		if not _cave.built:
			return false
		_space = root.get_world_3d().direct_space_state
		var gates: Array = _cave._gates
		_check("every way in has its gates", gates.size() == _cave._field.cave_ways().size() and gates.size() == Cave.GATES.size(), "(%d)" % gates.size())
		_g = 0
		_wait = 4
		return false
	if _g >= _cave._gates.size():
		# STOOD IN THE CAVE WITH THE ISLAND ABOUT THEM, and out of it without.
		match _step:
			0:
				var pat: PackedVector3Array = _cave._field.cave_system()[6]["at"]
				_who.global_position = pat[pat.size() / 2] + Vector3.UP * 0.2
				_wait = 200
			1:
				_check("stood deep in the cave (a save loaded there), it is the cave that is about them", Cave.in_cave)
				_who.global_position = Vector3(0, 500, 0)
				_wait = 200
			2:
				_check("and stood out of it, the island", not Cave.in_cave)
				print("cave gates: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
				quit(1 if _fails > 0 else 0)
				return true
		_step += 1
		return false
	var gate: Dictionary = _cave._gates[_g]
	var name := "way in %d" % (_g + 1)
	var stop: int = gate["stop"]
	var back: int = gate["back"]
	var at: PackedVector3Array = gate["at"]
	var mouth := 0
	while at[mouth] != gate["mouth"]:
		mouth += 1
	match _step:
		0:
			# (A metre and a half past where they are stopped, to be sure of it.)
			var all := _across(gate, stop + 1, 9)
			var seen := _seen(gate, "shut_out", all)
			var on_way := 0
			for i in range(mouth, stop, 3):
				on_way += _seen(gate, "shut_out", _across(gate, i, 4))
			_check("%s: its wall is in sight from nowhere the player gets to" % name, seen == 0 and on_way == 0 and all.size() > 30,
					"(%d points where they are stopped, %d m past the mouth: %d lines get to it, %d from further out; it is %d m on)" % [
					all.size(), stop - mouth, seen, on_way, int(gate["out"]) - stop])
			_check("%s: both its walls go into the rock all round" % name, _shut(gate, "shut_out", gate["out"]) and _shut(gate, "shut_in", gate["in"]))
			_check("%s: they get in under the roof before they are stopped" % name, stop - mouth >= 6)
			var first := -1
			var held := true
			for i in range(1, stop + 1):
				var asked := _asked(gate, i, 1)
				if asked and first < 0:
					first = i
				elif first >= 0 and not asked:
					held = false
			_check("%s: it asks before the mouth and all the way to the stop" % name, first >= 0 and first <= mouth - 5 and held,
					"(from %d m before the roof closes over)" % (mouth - first))
			var f: Vector2 = gate["ahead"][first]
			var beside := at[first] + Vector3(-f.y, 0, f.x) * 9.0 + Vector3.UP * 2.0
			var over := at[stop - 2] + Vector3.UP * (float(gate["tall"][stop - 2]) + 2.0 + 1.65)
			_check("%s: not looking out, nor from beside the hollow or over the tunnel" % name,
					not _asked(gate, mouth, -1) and not _asked(gate, stop, -1) and not _cave.can_use(beside, Vector3(f.x, 0, f.y)) and not _cave.can_use(over, Vector3(f.x, 0, f.y)))
			_stand(gate, stop - 1)
			_wait = 8
		1:
			_check("%s: short of the stop they are left alone" % name, _who.global_position.distance_to(at[stop - 1] + Vector3.UP * 0.2) < 0.01)
			_stand(gate, stop + 2)
			_wait = 8
		2:
			var d1 := (_who.global_position - at[stop]).dot(Vector3(gate["ahead"][stop].x, 0, gate["ahead"][stop].y))
			_stand(gate, stop + 15)
			_wait = 8
			_check("%s: past it they are stood back at it" % name, absf(d1) < 0.05, "(%.2f m past it)" % d1)
		3:
			_check("%s: and from well past it" % name, _who.global_position.distance_to(at[stop]) < 0.5)
			_stand(gate, mouth - 3)
			var f: Vector2 = gate["ahead"][mouth - 3]
			_check("%s: yes, said before the mouth, goes in" % name, _cave.try_use(_who.global_position + Vector3.UP * 1.65, Vector3(f.x, 0, f.y)) and not Cave.in_cave)
			_wait = 150
		4:
			var p := _who.global_position
			var floor_at := _space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 2.0))
			_check("%s: and they are in the cave, on its floor" % name, Cave.in_cave and p.distance_to(gate["arrive"]) < 0.1 and not floor_at.is_empty())
			var ia := IslandField.cave_step(PackedFloat32Array(range(at.size())), 0.0)
			for i in at.size():
				if at[i].distance_to(p) < at[ia].distance_to(p):
					ia = i
			var all := _across(gate, back - 1, 9)
			var seen := _seen(gate, "shut_in", all)
			var on_way := 0
			for i in range(back, ia + 40, 4):
				on_way += _seen(gate, "shut_in", _across(gate, mini(i, at.size() - 1), 4))
			_check("%s: the cave's wall is in sight from nowhere they get to" % name, seen == 0 and on_way == 0 and all.size() > 30,
					"(%d points: %d lines get to it, %d from further in; it is %d m on)" % [all.size(), seen, on_way, back - int(gate["in"])])
			_check("%s: nothing is asked where they are put down" % name, not _asked(gate, ia, 1) and not _asked(gate, ia, -1), "(%d m from the stop)" % (ia - back))
			var held := true
			for i in range(back, back + 6):
				held = held and _asked(gate, i, -1) and not _asked(gate, i, 1)
			_check("%s: it asks on the way back up, and not looking in" % name, held and _cave.use_label().begins_with("LEAVE"))
			_stand(gate, back - 2)
			_wait = 8
		5:
			var d1 := (_who.global_position - at[back]).dot(-Vector3(gate["ahead"][back].x, 0, gate["ahead"][back].y))
			_check("%s: past the cave's stop they are stood back at it" % name, absf(d1) < 0.05, "(%.2f m past it)" % d1)
			_stand(gate, back + 1)
			_check("%s: yes there goes out" % name, _cave.try_use(_who.global_position + Vector3.UP * 1.65, (at[back - 3] - at[back + 1]).normalized()))
			_wait = 150
		6:
			_check("%s: and they are out before its mouth, asked nothing" % name, not Cave.in_cave and _who.global_position.distance_to(gate["leave"]) < 0.1
					and not _cave.can_use(_cam.global_position, -_cam.global_basis.z))
			_g += 1
			_step = -1
	_step += 1
	return false
