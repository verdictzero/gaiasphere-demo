extends SceneTree

# NO LIGHT IS PAID FOR THAT CANNOT BE SEEN (the user: "optimize the lighting so
# it isnt taking up cycles off screen / when occluded"). SCRIPT_light_culler.gd,
# with the cave's lamps:
#   - in a passage, looking along it, the lamp ahead in sight is drawn;
#   - the lamps behind the eye (off the screen) are not;
#   - those in view but behind the rock (in other passages) are not, once the
#     line to them has been broken a moment;
#   - up on the surface, none of the cave's lamps is drawn;
#   - and the flashlight, carried on the camera, is left alone.
#
#   godot --headless --path . --script res://tests/CHECK_light_cull.gd

var _scene: Node
var _fails := 0
var _t := 0.0
var _step := 0
var _culler: LightCuller
var _cave: Cave
var _ahead: OmniLight3D


func _check(what: String, ok: bool, detail := "") -> void:
	print("light cull: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _lamps() -> Array:
	var out := []
	for c in _cave.get_children():
		if c is OmniLight3D and c.is_in_group(LightCuller.FADE):
			out.append(c)
	return out


func _on(l: Light3D) -> bool:
	var st: Dictionary = _culler.get(&"_state")[l]
	return bool(st["on"]) and bool(st.get("want", true))


func _put_eye(at: Vector3, look: Vector3) -> void:
	var ex := _scene.get_node("Explorer") as Node3D
	var cam := root.get_camera_3d()
	ex.global_position = at - Vector3.UP * cam.position.y
	cam.global_transform = Transform3D(Basis.looking_at(look - at, Vector3.UP), at)


func _process(dt: float) -> bool:
	_t += dt
	_cave = _scene.get_node("Cave") as Cave
	_culler = _scene.get_node("LightCuller") as LightCuller
	if _step == 0:
		if Time.get_ticks_msec() > 400000:
			_check("the cave was built", false)
			quit(1)
			return true
		if not _cave.built:
			return false
		_scene.get_node("Explorer").process_mode = Node.PROCESS_MODE_DISABLED
		# A lamp in a long straight-ish stretch: the eye 12 m before it along
		# its passage, looking at it.
		var field: IslandField = _cave.get(&"_field")
		var lamps := _lamps()
		var best := 1e9
		var from := Vector3.ZERO
		for pas: Dictionary in field.cave_system():
			if pas.has("under"):
				continue
			var at: PackedVector3Array = pas["at"]
			var tall: PackedFloat32Array = pas["tall"]
			for l: OmniLight3D in lamps:
				for i in range(2, at.size()):
					var top := at[i] + Vector3.UP * tall[i] * 0.7
					if top.distance_to(l.position) > 0.01:
						continue
					for j in range(i - 1, 0, -1):
						var d := at[j].distance_to(at[i])
						if d >= 12.0:
							var eye := at[j] + Vector3.UP * minf(tall[j] * 0.5, 1.6)
							var bend := (at[i] - at[j]).normalized().dot((at[j + 1] - at[j]).normalized())
							if bend > 0.9 and -bend < best:
								best = -bend
								_ahead = l
								from = eye
							break
		_check("a lamp with a straight stretch before it", _ahead != null)
		if _ahead == null:
			quit(1)
			return true
		_put_eye(from + _cave.position, _ahead.global_position)
		_t = 0.0
		_step = 1
		return false
	if _step == 1:
		if _t < 2.5:
			return false
		var cam := root.get_camera_3d()
		var ahead_on := _on(_ahead)
		var behind_on := 0
		var behind := 0
		var hidden_on := 0
		var hidden := 0
		var space := cam.get_world_3d().direct_space_state
		for l: OmniLight3D in _lamps():
			if l == _ahead:
				continue
			var to := l.global_position - cam.global_position
			if to.length() > 85.0:
				continue
			if to.normalized().dot(-cam.global_basis.z) < -0.2 and to.length() > l.omni_range + 2.0:
				behind += 1
				behind_on += 1 if _on(l) else 0
			elif to.normalized().dot(-cam.global_basis.z) > 0.7:
				var q := PhysicsRayQueryParameters3D.create(cam.global_position, l.global_position)
				var hit := space.intersect_ray(q)
				if not hit.is_empty() and (hit["position"] as Vector3).distance_to(l.global_position) > 3.0:
					hidden += 1
					hidden_on += 1 if _on(l) else 0
		_check("the lamp ahead, in sight, is drawn", ahead_on, "(%.0f m off)" % cam.global_position.distance_to(_ahead.global_position))
		_check("the lamps behind the eye are not", behind_on == 0, "(%d of %d drawn)" % [behind_on, behind])
		_check("the lamps in view behind the rock are not", hidden_on == 0, "(%d of %d drawn)" % [hidden_on, hidden])
		var torch := cam.get_node("Flashlight") as Light3D
		_check("the flashlight is not the culler's", not (_culler.get(&"_state") as Dictionary).has(torch) or _on(torch))
		print("light cull: in the cave %d of %d lights drawn" % [_culler.drawn, _culler.counted])
		var mouth: Vector3 = ((_cave.get(&"_field") as IslandField).cave_path()["at"] as PackedVector3Array)[0]
		_put_eye(mouth + _cave.position + Vector3(0, 40, 0) + Vector3(30, 0, 30), mouth + _cave.position + Vector3(0, -20, 0))
		_t = 0.0
		_step = 2
		return false
	if _step == 2:
		if _t < 2.5:
			return false
		var on := 0
		for l: OmniLight3D in _lamps():
			on += 1 if _on(l) else 0
		_check("on the surface, none of the cave's lamps is drawn", on == 0, "(%d drawn)" % on)
		print("light cull: on the surface %d of %d lights drawn" % [_culler.drawn, _culler.counted])
		print("light cull: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	return false
