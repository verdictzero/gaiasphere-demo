extends SceneTree

# SCREEN SPACE REFLECTION ON THE WATER (the user: "can we get screen space water
# reflection in here?"): the crashed shuttle and the shore behind it seen low
# across the mere, with the reflection off and on, and how long a frame takes
# with each. Shots to --out: water_ssr_0_off, _1_low, _2_high.
#
#   godot --path . --script res://tests/RENDER_water_ssr.gd -- --out=/some/folder

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _took := 0.0
var _frames := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	SwordPlay.tool_at_start = true
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _process(dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	var menu := _scene.get_node("GraphicsMenu")
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover"):
			var enviro := _scene.get_node("Enviro")
			enviro.advance = false
			enviro.hour = 10.5
			enviro.set_weather("clear", 0.0)
			var water := _scene.get_node("RiverWater")
			var shuttle := (_scene.get_node("CrashedShuttle") as Node3D).global_position
			var mat := load("res://materials/MAT_water.tres") as ShaderMaterial
			var mid: Vector2 = mat.get_shader_parameter(&"mere_centre")
			var out := (Vector3(mid.x, shuttle.y, mid.y) - shuttle).normalized()
			var from := shuttle + out * 55.0
			var level := float(water.call(&"world_level_at", from))
			print("water ssr: the shuttle at %s, seen from %s, the water there %s" % [shuttle, from, level])
			from.y = (level if not is_nan(level) else shuttle.y) + 1.7
			var cam := root.get_camera_3d()
			explorer.flying = true
			explorer.velocity = Vector3.ZERO
			explorer.global_position = from - Vector3.UP * cam.position.y
			var d := shuttle + Vector3(0, 3.0, 0) - from
			explorer.rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
			cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
			menu.values["water_ssr"] = 0.0
			_step = 0
			_wait = 160
		return false
	_wait -= 1
	if _wait < 40:
		_took += dt
		_frames += 1
	if _wait > 0:
		return false
	var name: String = ["0_off", "1_low", "2_high"][_step]
	root.get_texture().get_image().save_png(_out.path_join("water_ssr_" + name + ".png"))
	print("water ssr: %s, %.0f ms a frame" % [name, _took / float(maxi(_frames, 1)) * 1000.0])
	_took = 0.0
	_frames = 0
	_step += 1
	if _step > 2:
		return true
	menu.values["water_ssr"] = float(_step)
	_wait = 60
	return false
