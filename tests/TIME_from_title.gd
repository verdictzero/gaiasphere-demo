extends SceneTree

# THE GAME STARTED AS A PLAYER STARTS IT: the title scene, PLAY pressed, and
# then every few seconds what the loading screen says (the title's while the
# game is read in, then the loading cover's), until the cover has gone; and if
# it says the same thing for too long, that it is stuck there.
#
#   godot --path . --script res://tests/TIME_from_title.gd

var _t0 := 0
var _next := 0
var _was := ""
var _same_since := 0
var _pressed := false


func _initialize() -> void:
	_t0 = Time.get_ticks_msec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _said() -> String:
	var cover := root.find_child("LoadingCover", true, false)
	if cover != null:
		return "cover: %s  ·  %s" % [String((cover.get("_label") as Label).text), String(cover.get("_detail"))]
	var title := root.find_child("TitleMenu", true, false)
	if title != null and bool(title.get("_going")):
		return "title: LOADING  ·  %s" % String(title.get("_going_detail"))
	return "title"


func _process(_d: float) -> bool:
	var now := Time.get_ticks_msec()
	var title := root.find_child("TitleMenu", true, false)
	if not _pressed and title != null and now - _t0 > 3000:
		_pressed = true
		print("[title] PLAY at %.1f s" % ((now - _t0) / 1000.0))
		title.call(&"_enter", false)
	if now >= _next:
		_next = now + 5000
		var said := _said()
		if said != _was:
			_was = said
			_same_since = now
		print("[title] %6.1f s  %s%s" % [(now - _t0) / 1000.0, said, "" if now - _same_since < 60000 else "   (the same for %d s)" % ((now - _same_since) / 1000)])
	var explorer := root.find_child("Explorer", true, false)
	if _pressed and explorer != null and bool(explorer.get("arrived")) and root.find_child("LoadingCover", true, false) == null:
		print("[title] in the game at %.1f s" % ((now - _t0) / 1000.0))
		return true
	return false
