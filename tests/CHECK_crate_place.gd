extends SceneTree

# THE STARTER CRATE IS UNDER THE WATER, JUST BEHIND THE WRECK (the real scene).
#   godot --headless --path . --script res://tests/CHECK_crate_place.gd

var _scene: Node
var _n := 0


func _initialize() -> void:
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _process(_d: float) -> bool:
	_n += 1
	var box := _scene.get_node_or_null("CargoBox") as CargoBox
	var ship := _scene.get_node_or_null("CrashedShuttle") as Node3D
	if box == null or ship == null:
		if _n > 600:
			print("crate: FAIL no crate, or no wreck")
			quit(1)
			return true
		return false
	var level := float(ship.get("_level"))
	var top := box.place.y + CargoBox.MADE.y * box.size
	var flat := Vector2(box.place.x - ship.global_position.x, box.place.z - ship.global_position.z).length()
	var ok := top < level - 0.2 and flat > CrashedShuttle.HULL_HALF_LENGTH + 2.0 and flat < CrashedShuttle.HULL_HALF_LENGTH + 18.0
	print("crate: %s its top is %.2f m under the water, %.1f m from the wreck's middle (the hull reaches %.1f)" % [
			"ok  " if ok else "FAIL", level - top, flat, CrashedShuttle.HULL_HALF_LENGTH])
	print("crate: %s" % ("ALL OK" if ok else "1 FAILED"))
	quit(0 if ok else 1)
	return true
