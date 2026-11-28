extends SceneTree

# FIRE, LOOKED AT: lit in the wood near the truck, and pictured as it gets going,
# as it runs, and after it has passed. To renders/wildfire_<n>.png.
#
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_wildfire.gd

var _scene: Node
var _cam: Camera3D
var _n := -1
var _shot := 0
var _spot := Vector3.ZERO
var _burnt_for := 0.0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _ground(p: Vector3) -> float:
	return float(_scene.get_node("GaiaSphere").call(&"height_at", p, 0.0))


func _process(d: float) -> bool:
	var ex: Node3D = _scene.get_node("Explorer")
	var fire: Wildfire = _scene.get_node("Wildfire")
	if _n < 0:
		if ex.arrived and not _scene.has_node("LoadingCover"):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 18.6
			enviro.set_weather("clear", 0.0)
			_spot = (_scene.get_node("UniTruck").get("body") as Node3D).global_position + Vector3(70, 0, 45)
			_spot.y = _ground(_spot)
			ex.set("flying", true)
			ex.global_position = _spot + Vector3(0, 6, 0)
			for hidden in ["Vitals", "Inventory", "TouchLayer"]:
				var node := _scene.get_node_or_null(hidden)
				if node != null:
					node.set("visible", false)
			_cam = Camera3D.new()
			_cam.far = 6000.0
			_scene.add_child(_cam)
			_cam.make_current()
			_cam.global_position = _spot + Vector3(-26, 9, 22)
			_cam.look_at(_spot + Vector3(0, 2, 0))
			_n = 0
		return false
	_n += 1
	if _n == 60:
		for off: Vector3 in [Vector3.ZERO, Vector3(5, 0, 3), Vector3(-4, 0, 6)]:
			fire.ignite(_spot + off)
	if _n > 60:
		_burnt_for += d
	# By the fire's own clock, not by frames (a frame here is long).
	var due: Array = [25.0, 70.0, 140.0]
	if _shot < due.size() and _burnt_for >= float(due[_shot]):
		var burnt := 0
		for sq in fire.cells:
			if bool(fire.cells[sq]["burnt"]):
				burnt += 1
		print("wildfire: %.0f s after lighting: %d squares burning, %d burnt" % [_burnt_for, fire.burning.size(), burnt])
		root.get_viewport().get_texture().get_image().save_png("res://renders/wildfire_%d.png" % _shot)
		_shot += 1
		if _shot >= due.size():
			return true
	return false
