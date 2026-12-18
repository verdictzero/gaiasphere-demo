extends SceneTree

# A STACK'S LITTLE MENU IN THE BAG (SCRIPT_inventory.gd), for a look.
#
#   godot --path . --script res://tests/RENDER_bag_menu.gd -- --out=/some/folder

var _bag: Inventory
var _out := "."
var _frames := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_bag = Inventory.new()
	root.add_child(_bag)


func _process(_d: float) -> bool:
	_frames += 1
	if _frames == 5:
		_bag.add("conv_can", 12)
		_bag.add("gaz_fragment", 30)
		_bag.slots[20] = ["conv_can", 7]
		_bag.set_open(true)
	if _frames == 25:
		_bag._open_menu(20)
		_bag._menu_row = 2
		_bag._view.queue_redraw()
	if _frames == 35:
		root.get_texture().get_image().save_png(_out.path_join("bag_menu.png"))
		quit(0)
		return true
	return false
