extends SceneTree

# The plants' and the ground's shaders compiled for real (a window, not headless,
# which compiles nothing): each on a quad, drawn a few frames. Errors are printed
# by the engine ("SHADER ERROR").
#
#   godot --path . --script res://tests/CHECK_shaders_compile.gd

var _n := 0


func _initialize() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 0, 6)
	var i := 0
	for name in ["foliage", "bark", "impostor", "pine_bark", "pine_needles", "pine_billboard", "berry_bush", "terrain", "part_impostor", "fog_patch"]:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/SHADER_%s.gdshader" % name)
		var quad := MeshInstance3D.new()
		quad.mesh = QuadMesh.new()
		quad.material_override = mat
		root.add_child(quad)
		quad.position = Vector3(float(i) - 4.5, 0, 0)
		i += 1


func _process(_d: float) -> bool:
	_n += 1
	if _n > 6:
		print("shaders: drawn")
		return true
	return false
