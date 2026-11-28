extends SceneTree

# THE EXPLOSION AND ITS CLOUD, LOOKED AT (no island: a floor, dusk): pictured a
# moment after it goes off, and as the cloud climbs. To renders/blast_<n>.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_blast.gd

var _t := 0.0
var _shot := 0
var _world: Node3D


func _initialize() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.42, 0.58)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(600, 1, 600)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.38, 0.26)
	bm.material = mat
	floor_mesh.mesh = bm
	floor_mesh.position = Vector3(0, -0.5, 0)
	root.add_child(floor_mesh)
	# (Something for scale: a post two metres tall, ten metres off.)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.5, 2.0, 0.5)
	post.mesh = pm
	post.position = Vector3(10, 1, 0)
	root.add_child(post)
	_world = Node3D.new()
	root.add_child(_world)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.far = 2000.0
	cam.global_position = Vector3(0, 9, 105)
	cam.look_at(Vector3(0, 27, 0))
	cam.make_current()


func _process(d: float) -> bool:
	_t += minf(d, 0.1)
	if _shot == 0 and _t > 0.6:
		Blast.detonate(_world, Vector3.ZERO)
		_shot = 1
		_t = 0.0
	var due := [0.0, 0.7, 4.0, 10.0, 18.0]
	if _shot >= 1 and _shot < due.size() and _t >= float(due[_shot]):
		root.get_viewport().get_texture().get_image().save_png("res://renders/blast_%d.png" % _shot)
		_shot += 1
		if _shot >= due.size():
			return true
	return false
