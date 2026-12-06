extends SceneTree
# Does a reflection probe's capture alone raise `Parameter "rt" is null`
# (render_target_set_subsampled_allowed)? A bare scene, one probe, moved every 20 frames.
var _n := 0
var _probe: ReflectionProbe
func _initialize() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.position = Vector3(0, 0, -3)
	root.add_child(box)
	_probe = ReflectionProbe.new()
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	for a in OS.get_cmdline_user_args():
		if a == "--noprobe":
			_probe.visible = false
	root.add_child(_probe)
func _process(_dt: float) -> bool:
	_n += 1
	if _n % 20 == 0:
		_probe.position.y = 0.01 * float(_n % 40)
	return _n > 90
