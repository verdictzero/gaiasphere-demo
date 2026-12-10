extends SceneTree

# THE FOG THAT NEVER LIFTS (Enviro.haunt): one view over the meadow at the
# hours and weathers there are (morning clear, noon cloudy, golden hour, night
# clear), each as it was (`haunt` 0) and haunted (its default). Pictures to
# --out=DIR: haunt_<k>_<0|1>.png.
#
#   xvfb-run ... godot --path . --rendering-method mobile --script res://tests/RENDER_haunt.gd -- --out=DIR

const SHOTS := [[9.5, "clear"], [12.5, "cloudy"], [17.6, "golden_fog"], [22.5, "clear"]]

var _scene: Node
var _out := "user://"
var _step := -1
var _wait := 0
var _haunt := 0.85


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=") + "/"
	_scene = (load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _shoot_as(k: int, haunted: bool) -> void:
	var enviro: Enviro = _scene.get_node("Enviro")
	enviro.hour = float(SHOTS[k][0])
	enviro.set_weather(String(SHOTS[k][1]), 0.0)
	enviro.haunt = _haunt if haunted else 0.0
	enviro.apply_look()


func _process(_dt: float) -> bool:
	var explorer := _scene.get_node("Explorer")
	var cam := root.get_camera_3d()
	if _step < 0:
		if explorer.arrived and not _scene.has_node("LoadingCover"):
			var enviro: Enviro = _scene.get_node("Enviro")
			_haunt = enviro.haunt
			enviro.advance = false
			enviro.auto_weather = false
			var glade := Flora.glade()
			var world := _scene.get_node("GaiaSphere")
			var spot := Vector3(glade.x, 0.0, glade.y)
			spot.y = float(world.call(&"height_at", spot, 0.0)) + 0.4
			explorer.flying = true
			explorer.global_position = spot + Vector3(0, 3.0, 0)
			explorer.process_mode = Node.PROCESS_MODE_DISABLED
			cam.rotation.x = -0.06
			_step = 0
			_shoot_as(0, false)
			_wait = 50
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var k := _step / 2
	var haunted := _step % 2 == 1
	root.get_texture().get_image().save_png(_out + "haunt_%d_%d.png" % [k, 1 if haunted else 0])
	print("haunt: %d %s %s" % [k, SHOTS[k], "haunted" if haunted else "as it was"])
	_step += 1
	if _step >= SHOTS.size() * 2:
		quit()
		return true
	_shoot_as(_step / 2, _step % 2 == 1)
	_wait = 40
	return false
