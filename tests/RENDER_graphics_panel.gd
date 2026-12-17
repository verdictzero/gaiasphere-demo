extends SceneTree

# THE GRAPHICS MENU'S PANEL ALONE (no island): every row on it, inside it.
#
#   godot --path . --script res://tests/RENDER_graphics_panel.gd -- --out=/some/folder

var _menu: GraphicsMenu
var _out := "user://"
var _n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_menu = GraphicsMenu.new()
	root.add_child(_menu)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 5:
		_menu.set_open(true)
	if _n < 20:
		return false
	var panel: Rect2 = _menu.call(&"_panel_rect")
	var out := 0
	for i in GraphicsMenu.ROWS.size():
		if not panel.encloses(_menu.call(&"_row_rect", i)):
			out += 1
	print("panel: %s %d rows, %d outside the panel" % ["ok  " if out == 0 else "FAIL", GraphicsMenu.ROWS.size(), out])
	root.get_texture().get_image().save_png(_out.path_join("graphics_panel.png"))
	quit(1 if out > 0 else 0)
	return true
