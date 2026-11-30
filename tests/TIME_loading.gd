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


var _held: Array[Resource] = []


func _initialize() -> void:
	_t0 = _ms()
	# --ahead: what the title does, the preload list read on other threads first
	# (asked for here, waited for frame by frame in _process, as the title does).
	if "--ahead" in OS.get_cmdline_user_args():
		_ahead = FileAccess.get_file_as_string(TitleMenu.PRELOAD_LIST).split("\n", false)
		for p in _ahead:
			ResourceLoader.load_threaded_request(p, "", true)
		return
	_start()


var _ahead := PackedStringArray()


func _start() -> void:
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
	if "--quick" in OS.get_cmdline_user_args():
		quit()
	_last = _ms()


func _on_ready(who: StringName) -> void:
	var now := _ms()
	if now - _last > 40:
		print("[time]   _ready %s: %d ms" % [who, now - _last])
	_last = now


var _taken: Array[Node] = []
var _blamed := 0


# Once a frame in the planting is slow, every top-level node's own _process is
# run from here with a stopwatch on it, to say whose it is.
func _blame(dt: float) -> void:
	if _taken.is_empty():
		for c in _scene.get_children():
			if c.is_processing() and c.has_method(&"_process"):
				c.set_process(false)
				_taken.append(c)
	var times := []
	for c in _taken:
		if not is_instance_valid(c):
			continue
		var t := Time.get_ticks_usec()
		c.call(&"_process", dt)
		times.append([(Time.get_ticks_usec() - t) / 1000.0, c.name])
	times.sort_custom(func(a, b): return a[0] > b[0])
	if _blamed < 30 and _ms() - _last > 200:
		_blamed += 1
		print("[time]     ", times.slice(0, 4))


func _process(_dt: float) -> bool:
	if not _ahead.is_empty():
		for p in _ahead:
			if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return false
		for p in _ahead:
			var r := ResourceLoader.load_threaded_get(p)
			if r != null:
				_held.append(r)
		print("[time] read ahead %d: %d ms" % [_held.size(), _ms() - _t0])
		_ahead.clear()
		_start()
		return false
	if _scene == null:
		return false
	_frame += 1
	if not _taken.is_empty():
		_blame(_dt)
	var now := _ms()
	if now - _last > 250:
		var cover := _scene.get_node_or_null("LoadingCover")
		if cover and int(cover.get("_phase")) == 1 and _taken.is_empty() and now - _last > 200:
			_blame(_dt)
		print("[time] frame %d took %d ms (cover phase %s)" % [_frame, now - _last, str(cover.get("_phase")) if cover else "-"])
	_last = now
	if _scene.has_node("LoadingCover"):
		_cover_seen = true
	elif _cover_seen or _frame > 20:
		print("[time] cover gone after %d frames, %.1f s from the start" % [_frame, (now - _t0) / 1000.0])
		return true
	return false
