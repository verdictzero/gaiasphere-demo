extends SceneTree

# THE TOUCH CONTROLS, LOOKED AT (by themselves, no island): to renders/touch.png.
#   godot --path . --resolution 1280x720 --script res://tests/RENDER_touch.gd

var _n := 0


func _initialize() -> void:
	var back := ColorRect.new()
	back.color = Color(0.25, 0.4, 0.3)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var touch: Control = (load("res://scripts/SCRIPT_touch_controls.gd") as GDScript).new()
	touch.set("force", true)
	touch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(touch)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 20:
		root.get_viewport().get_texture().get_image().save_png("res://renders/touch.png")
		return true
	return false
