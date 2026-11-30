extends SceneTree

# WHERE THE LOADING GOES: the game's scene read in, put in the tree (every
# node's _ready, one after another, with the screen standing still), then frame
# by frame until the loading cover is gone, printing each top-level node's
# _ready time and every frame longer than a quarter second.
#
#   godot --headless --path . --script res://tests/TIME_loading.gd

var _scene: Node
var _t0 := 0
var _last := 0
var _frame := 0
var _cover_seen := false


func _ms() -> int:
	return Time.get_ticks_msec()


func _initialize() -> void:
	_t0 = _ms()
	var packed := load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene
	print("[time] read the scene: %d ms" % (_ms() - _t0))
	var t := _ms()
	_scene = packed.instantiate()
	print("[time] instantiate: %d ms" % (_ms() - t))
	_last = _ms()
	for c in _scene.get_children():
		c.ready.connect(_on_ready.bind(c.name))
	t = _ms()
	root.add_child(_scene)
	print("[time] in the tree (all _ready): %d ms" % (_ms() - t))
	_last = _ms()


func _on_ready(who: StringName) -> void:
	var now := _ms()
	if now - _last > 40:
		print("[time]   _ready %s: %d ms" % [who, now - _last])
	_last = now


func _process(_dt: float) -> bool:
	_frame += 1
	var now := _ms()
	if now - _last > 250:
		var cover := _scene.get_node_or_null("LoadingCover")
		print("[time] frame %d took %d ms (cover phase %s)" % [_frame, now - _last, str(cover.get("_phase")) if cover else "-"])
	_last = now
	if _scene.has_node("LoadingCover"):
		_cover_seen = true
	elif _cover_seen or _frame > 20:
		print("[time] cover gone after %d frames, %.1f s from the start" % [_frame, (now - _t0) / 1000.0])
		return true
	return false
