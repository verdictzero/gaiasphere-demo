extends SceneTree

# WALKING INTO THE CAVE AND OUT AGAIN, in the game itself: at each way in (or
# --ways=1,3) the player walks down the hollow with the forward key held, looking
# along the passage; where the question first comes up is noted, they are walked
# on till they get no further, say yes, and walk back up inside the same way.
# Pictures at each: the mouth as the question comes, the stop (the torch off and
# on), where they are put down, and the cave's own stop. (With no window it is the
# walk alone, no pictures: a minute or two for all five.)
#
#   godot --path . --script res://tests/RENDER_cave_gates.gd -- --out=/some/folder [--ways=1,3]

var _scene: Node
var _out := "user://"
var _ways := PackedStringArray()
var _todo: Array = []
var _step := -1
var _wait := 0
var _cave: Cave
var _who: CharacterBody3D
var _asked_at := -1.0
var _still := 0
var _was := Vector3.ZERO
var _t := 0
var _picture := ""
var _held := 0
var _ready_at := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--ways="):
			_ways = a.trim_prefix("--ways=").split(",")
	SwordPlay.tool_at_start = false
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


## (Walked at a quarter of the size, or it is an hour of software rendering.)
func _sharp(on: bool) -> void:
	root.scaling_3d_scale = 1.0 if on else 0.25


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(_out.path_join("gates_%d_%s.png" % [int(_todo[0]) + 1, name]))


func _torch(on: bool) -> void:
	(root.get_camera_3d().get_node("Flashlight") as Light3D).visible = on


## Looked along the passage from where they are, and walked on (`way` 1: in, -1:
## back up). True once they get no further; where the question came up is kept.
func _walk(gate: Dictionary, way: int) -> bool:
	var at: PackedVector3Array = gate["at"]
	var p := _who.global_position - _cave.global_position
	var near := 0
	for i in at.size():
		if at[i].distance_to(p) < at[near].distance_to(p):
			near = i
	var d := at[clampi(near + way * 4, 0, at.size() - 1)] - p
	_who.rotation.y = atan2(-d.x, -d.z)
	var asked := bool((_cave.get(&"_ask") as Label).visible)
	if asked and _asked_at < 0.0:
		_asked_at = 0.0
		print("cave gates: way in %d, %s: the question comes up at step %d (the mouth is at %d, the stop at %d)" % [int(_todo[0]) + 1,
				"going in" if way > 0 else "coming out", near, at.find(gate["mouth"]), gate["stop" if way > 0 else "back"]])
		_picture = "asked_in" if way > 0 else "asked_out"
	Input.action_press(&"wv_forward")
	_still = _still + 1 if _who.global_position.distance_to(_was) < 0.01 else 0
	_was = _who.global_position
	_t += 1
	if _still < 20 and _t < 1500:
		return false
	Input.action_release(&"wv_forward")
	print("cave gates: way in %d: no further than step %d (%.2f m past the stop's line), asked there: %s" % [int(_todo[0]) + 1, near,
			(p - at[int(gate["stop" if way > 0 else "back"])]).dot(Vector3(d.x, 0, d.z).normalized()), asked])
	return true


func _process(_dt: float) -> bool:
	if _step < 0:
		if _cave == null:
			_cave = _scene.get_node("Cave") as Cave
			_who = _scene.get_node("Explorer")
		if not bool(_who.get("arrived")) or _scene.has_node("LoadingCover") or not _cave.built or PadNav.menu_up():
			return false
		var enviro := _scene.get_node("Enviro")
		enviro.advance = false
		enviro.auto_weather = false
		enviro.hour = 11.0
		enviro.set_weather("clear", 0.0)
		Vitals.debug = true
		for k in _cave._gates.size():
			if _ways.is_empty() or _ways.has(str(k + 1)):
				_todo.append(k)
		_sharp(false)
		_step = 0
		return false
	if _todo.is_empty():
		quit()
		return true
	# (A picture asked for: stood still and sharp for a few frames, then on.)
	if _picture != "":
		Input.action_release(&"wv_forward")
		_sharp(true)
		_held += 1
		if _held >= 8:
			_shot(_picture)
			_sharp(false)
			_picture = ""
			_held = 0
			_still = -20
		return false
	_wait -= 1
	if _wait > 0 or Time.get_ticks_msec() < _ready_at:
		return false
	var gate: Dictionary = _cave._gates[_todo[0]]
	var at: PackedVector3Array = gate["at"]
	match _step:
		0:
			# Up the hollow from the mouth, eight metres before the roof closes over.
			var f: Vector2 = gate["ahead"][0]
			var from := at[at.find(gate["mouth"])] - Vector3(f.x, 0, f.y) * 8.0
			var field: IslandField = _cave._field
			from.y = field.height_at(from.x, from.z, from.y) + 0.4
			_torch(false)
			_who.flying = false
			_who.velocity = Vector3.ZERO
			_who.global_position = from + _cave.global_position
			_who.rotation.y = atan2(-f.x, -f.y)
			root.get_camera_3d().rotation.x = -0.08
			# (Till the ground there is the fine one: walked on too soon, the coarse
			# ground still stands across the mouth.)
			_wait = 90
			_ready_at = Time.get_ticks_msec() + 9000
		1:
			_picture = "0_from_the_grass"
			_asked_at = -1.0
			_still = -20
			_t = 0
		2:
			if not _walk(gate, 1):
				return false
			_wait = 12
		3:
			_picture = "1_stopped_no_torch"
		4:
			_torch(true)
			_picture = "2_stopped_torch"
		5:
			var cam := root.get_camera_3d()
			print("cave gates: way in %d: yes: %s" % [int(_todo[0]) + 1, _cave.try_use(cam.global_position, -cam.global_basis.z)])
			_wait = 60
			_t = 0
		6:
			_t += 1
			if (_cave.get(&"_going") as int) >= 0 and _t < 600:
				return false
			_wait = 20
		7:
			_picture = "3_put_down"
			print("cave gates: way in %d: in the cave: %s, %.1f m from where they are put down" % [int(_todo[0]) + 1, Cave.in_cave,
					(_who.global_position - _cave.global_position).distance_to(gate["arrive"])])
			_asked_at = -1.0
			_still = -20
			_t = 0
		8:
			if not _walk(gate, -1):
				return false
			_wait = 12
		9:
			_picture = "4_inner_stop"
		10:
			var cam := root.get_camera_3d()
			print("cave gates: way in %d: yes, out: %s" % [int(_todo[0]) + 1, _cave.try_use(cam.global_position, -cam.global_basis.z)])
			_wait = 60
			_t = 0
		11:
			_t += 1
			if (_cave.get(&"_going") as int) >= 0 and _t < 600:
				return false
			_wait = 20
		12:
			_picture = "5_out"
			print("cave gates: way in %d: out of the cave: %s" % [int(_todo[0]) + 1, not Cave.in_cave])
		13:
			_todo.pop_front()
			_step = 0
			return false
	_step += 1
	return false
