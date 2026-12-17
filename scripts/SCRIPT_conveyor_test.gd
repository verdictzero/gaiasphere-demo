extends Node3D

# THE CONVEYOR TEST: a flat yard with the conveyor kit laid out on it
# (scripts/world/SCRIPT_conveyor.gd), and a camera to fly round it.
#
#   (A second line stands beside it: a producer, a STORAGE, a REFINER and a
#   consumer in a row: `lay_out_stores`.)
#
#     a PRODUCER makes cola cans onto a belt that turns twice into
#     a SPLITTER, which sends them turn about down two belts:
#       one short, to CONSUMER A, which takes all it is given;
#       one long: up a ramp, back along a raised run, over the first belt on
#       a bridge and down again to CONSUMER B, which takes only so many a
#       second. That belt fills up from its far end, and once it is full back
#       to the splitter everything B cannot take goes to A.
#
#   godot --path . res://scenes/SCENE_conveyor_test.tscn
#
# W A S D and the mouse fly (Shift faster, Space up, Ctrl or C down); Esc frees
# the mouse and a click takes it again. [ and ] slow and quicken the belts,
# - and = the producer. B jams consumer B (and unjams it), P stops everything,
# R starts over.

var conveyor: Conveyor
var producer: Conveyor.Part
var splitter: Conveyor.Part
var taker_a: Conveyor.Part
var taker_b: Conveyor.Part
var store: Conveyor.Part
var refiner: Conveyor.Part

var _cam: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _label: Label


func _ready() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.38, 0.35)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)
	conveyor = Conveyor.new()
	conveyor.name = "Conveyor"
	add_child(conveyor)
	lay_out()
	lay_out_stores()
	_cam = Camera3D.new()
	_cam.fov = 65.0
	_cam.far = 600.0
	add_child(_cam)
	_cam.look_at_from_position(Vector3(-22, 24, 52) * Conveyor.SCALE, Vector3(30, 1.5, 0) * Conveyor.SCALE)
	_yaw = _cam.rotation.y
	_pitch = _cam.rotation.x
	_cam.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override(&"font_size", 15)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 5)
	layer.add_child(_label)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The yard: see the top of this file. Every mouth opens along its machine's
## own x (one that gives toward -x, one that takes toward +x), so each is turned
## about here to send its cans off toward +x.
func lay_out() -> void:
	var c := conveyor
	var k := Conveyor.SCALE
	var top := 1.75 * k
	var about := Basis(Vector3.UP, PI)
	producer = c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3(0, 0, 0) * k))
	splitter = c.add_part(Conveyor.SPLITTER, Transform3D(about, Vector3(30, 0, 14) * k))
	taker_a = c.add_part(Conveyor.CONSUMER, Transform3D(about, Vector3(60, 0, 17.1) * k))
	taker_b = c.add_part(Conveyor.CONSUMER, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(8, 0, 34) * k))
	taker_b.rate = 0.4
	c.add_belt(producer.outs[0], splitter.ins[0], PackedVector3Array([
		Vector3(14 * k, top, 0 * k), Vector3(14 * k, top, 14 * k)]))
	c.add_belt(splitter.outs[0], taker_a.ins[0])
	var high := top + 4.0 * k
	c.add_belt(splitter.outs[1], taker_b.ins[0], PackedVector3Array([
		Vector3(44 * k, top, 10.9 * k), Vector3(44 * k, high, -12 * k), Vector3(8 * k, high, -12 * k),
		Vector3(8 * k, high, 9 * k), Vector3(8 * k, top, 22 * k)]))


## A second line, beside the first: a producer, a STORAGE, a REFINER and a
## consumer, one after another.
func lay_out_stores() -> void:
	var c := conveyor
	var k := Conveyor.SCALE
	var about := Basis(Vector3.UP, PI)
	var maker := c.add_part(Conveyor.PRODUCER, Transform3D(about, Vector3(0, 0, -34) * k))
	store = c.add_part(Conveyor.STORAGE, Transform3D(about, Vector3(24, 0, -34) * k))
	refiner = c.add_part(Conveyor.REFINER, Transform3D(about, Vector3(58, 0, -34) * k))
	var taker := c.add_part(Conveyor.CONSUMER, Transform3D(about, Vector3(80, 0, -34) * k))
	c.add_belt(maker.outs[0], store.ins[0])
	c.add_belt(store.outs[0], refiner.ins[0])
	c.add_belt(refiner.outs[0], taker.ins[0])


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= motion.relative.x * 0.0025
		_pitch = clampf(_pitch - motion.relative.y * 0.0025, -1.5, 1.5)
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		KEY_BRACKETLEFT:
			conveyor.belt_speed = maxf(conveyor.belt_speed - 0.5, 0.5)
		KEY_BRACKETRIGHT:
			conveyor.belt_speed = minf(conveyor.belt_speed + 0.5, 12.0)
		KEY_MINUS:
			producer.rate = maxf(producer.rate - 0.25, 0.25)
		KEY_EQUAL:
			producer.rate = minf(producer.rate + 0.25, 8.0)
		KEY_B:
			taker_b.jammed = not taker_b.jammed
		KEY_P:
			conveyor.paused = not conveyor.paused
		KEY_R:
			conveyor.clear()
			lay_out()
			lay_out_stores()
		KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _process(delta: float) -> void:
	_cam.rotation = Vector3(_pitch, _yaw, 0)
	var move := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		0,
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var lift := float(Input.is_physical_key_pressed(KEY_SPACE)) \
			- float(Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C))
	var pace := 28.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 9.0
	_cam.position += (_cam.basis * move + Vector3.UP * lift) * pace * delta
	_label.text = "CONVEYOR TEST%s\nmade %d    on the belts %d    split %d\nA took %d    B took %d%s (at most %.1f a second)\nbelts %.1f m/s  [ ]     producer %.2f a second  - =\nB jam B    P stop    R start over    Esc mouse" % [
		"   (stopped)" if conveyor.paused else "",
		producer.count, conveyor.riding(), splitter.count, taker_a.count, taker_b.count,
		"  JAMMED" if taker_b.jammed else "", taker_b.rate,
		conveyor.belt_speed, producer.rate]
