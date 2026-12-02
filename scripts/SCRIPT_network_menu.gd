class_name NetworkMenu
extends CanvasLayer

# THE SYSTEMS INTERCONNECTIVITY SCREEN (the user: "make me a systems
# interconnectivity status screen for everything hooked up to everything with
# layers per network type (water power steam waste)"). N (or NET on a touch
# screen) opens and shuts it.
#
# A MAP of every part of the universal kit (SCRIPT_power.gd) where it stands,
# seen from above, and every line between them in the colour of what it
# carries, each kind a little to the side of the others where several run
# between the same two parts: bright where what it carries is getting through,
# dim where it is not, and a cross at a loose end. Each part is a disc in the
# colour of how it is doing, with its name and its figure (charge, fill, heat).
# You are the white arrow.
#
# LAYERS, along the top: ALL, or one of POWER, WATER, STEAM, WASTE (click, or
# 1 to 5): only that kind's lines are drawn, and the list at the side is of
# that kind's NETWORKS (the parts joined by that kind of line): how many parts,
# what feeds it, how many of them it reaches. With ALL, every kind's.

static var menu_open := false

const LAYERS := ["ALL", "u_power", "u_water", "u_steam", "u_waste"]
const PANEL := Color(0.06, 0.07, 0.085, 0.94)
const INK := Color(0.93, 0.95, 0.97)
const DIM := Color(0.93, 0.95, 0.97, 0.45)
const SHORT := {"univ_reactor": "FUSION", "univ_magic": "MAGIC", "univ_pump": "PUMP", "univ_battery": "BATTERY",
	"univ_tank": "TANK", "univ_junction": "JUNCTION"}

var power: Power
var _view: Control
var _font: Font
var _layer := 0
var _was_captured := false
# THE MAP ZOOMS AND PANS (the user: "make map zoomable panable"): the wheel (at
# the pointer), pinching, + and -; dragging (a mouse or a finger), two-finger
# scrolling on a trackpad, the arrow keys; 0 puts it back to show everything.
# It is drawn in a control of its own that clips it to its frame.
const ZOOM_MOST := 12.0
var _zoom := 1.0
var _pan := Vector2.ZERO
var _map_view: Control
var _canvas: Control                 # what the drawing helpers draw on now
var _dragging := false
var _drag_from := Vector2.ZERO
var _fingers := {}                   # finger index -> where it is
var _pinch_was := 0.0


func _ready() -> void:
	layer = 31
	_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.visible = false
	_view.draw.connect(_draw)
	_view.gui_input.connect(_on_gui_input)
	add_child(_view)
	_map_view = Control.new()
	_map_view.clip_contents = true
	_map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_view.draw.connect(_draw_map_view)
	_view.add_child(_map_view)
	_canvas = _view
	if not InputMap.has_action(&"wv_network"):
		InputMap.add_action(&"wv_network")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_N
		InputMap.action_add_event(&"wv_network", key)


func set_open(open: bool) -> void:
	if open == menu_open:
		return
	_dragging = false
	_fingers.clear()
	if open:
		for other_name in ["GraphicsMenu", "EnvironmentMenu", "OptionsMenu", "Inventory", "CrtMenu", "MapMenu"]:
			var other := get_tree().current_scene.get_node_or_null(other_name) if get_tree().current_scene != null else null
			if other != null and other.has_method(&"set_open"):
				other.call(&"set_open", false)
	menu_open = open
	_view.visible = open
	_view.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	if open:
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _was_captured and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	menu_open = false


func _input(event: InputEvent) -> void:
	if TitleMenu.menu_open:
		return
	if event.is_action_pressed(&"wv_network"):
		set_open(not menu_open)
		get_viewport().set_input_as_handled()
	elif menu_open and event.is_action_pressed(&"ui_cancel"):
		set_open(false)
		get_viewport().set_input_as_handled()
	elif menu_open and event is InputEventKey and (event as InputEventKey).pressed:
		var k := (event as InputEventKey).physical_keycode
		if k >= KEY_1 and k < KEY_1 + LAYERS.size():
			_layer = k - KEY_1
			get_viewport().set_input_as_handled()
		elif k == KEY_EQUAL or k == KEY_KP_ADD:
			_zoom_at(_map_view.size * 0.5, 1.25)
			get_viewport().set_input_as_handled()
		elif k == KEY_MINUS or k == KEY_KP_SUBTRACT:
			_zoom_at(_map_view.size * 0.5, 0.8)
			get_viewport().set_input_as_handled()
		elif k == KEY_0 or k == KEY_KP_0:
			_zoom = 1.0
			_pan = Vector2.ZERO
			get_viewport().set_input_as_handled()
		elif k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			var step := 60.0 * _k()
			_pan += {KEY_LEFT: Vector2(step, 0), KEY_RIGHT: Vector2(-step, 0), KEY_UP: Vector2(0, step), KEY_DOWN: Vector2(0, -step)}[k]
			get_viewport().set_input_as_handled()


## Zoom by `by` about `at` (a place on the map, in the map's own frame): what is
## under it stays under it.
func _zoom_at(at: Vector2, by: float) -> void:
	var was := _zoom
	_zoom = clampf(_zoom * by, 1.0, ZOOM_MOST)
	var centre := _map_view.size * 0.5
	_pan = at - centre - (at - centre - _pan) * (_zoom / was)
	if is_equal_approx(_zoom, 1.0):
		_pan = _pan.limit_length(_map_view.size.length() * 0.5)


func _in_map(screen: Vector2) -> bool:
	return Rect2(_map_view.position, _map_view.size).has_point(screen)


func _on_gui_input(event: InputEvent) -> void:
	# ZOOM AND PAN on the map.
	var mb := event as InputEventMouseButton
	if mb != null and _in_map(mb.position):
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			_zoom_at(mb.position - _map_view.position, 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
			return
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			_drag_from = mb.position
			if mb.double_click:
				_zoom = 1.0
				_pan = Vector2.ZERO
			return
	if mb != null and not mb.pressed:
		_dragging = false
	if event is InputEventMouseMotion and _dragging:
		_pan += (event as InputEventMouseMotion).relative
		return
	if event is InputEventMagnifyGesture:
		var g := event as InputEventMagnifyGesture
		_zoom_at(g.position - _map_view.position, g.factor)
		return
	if event is InputEventPanGesture:
		_pan -= (event as InputEventPanGesture).delta * 8.0
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _in_map(t.position):
			_fingers[t.index] = t.position
			_pinch_was = 0.0
			return
		_fingers.erase(t.index)
		_pinch_was = 0.0
	if event is InputEventScreenDrag and _fingers.has((event as InputEventScreenDrag).index):
		var d := event as InputEventScreenDrag
		_fingers[d.index] = d.position
		if _fingers.size() == 1:
			_pan += d.relative
		elif _fingers.size() >= 2:
			var two: Array = _fingers.values()
			var apart := (two[0] as Vector2).distance_to(two[1])
			var mid := ((two[0] as Vector2) + (two[1] as Vector2)) * 0.5 - _map_view.position
			if _pinch_was > 0.0:
				_zoom_at(mid, apart / _pinch_was)
			_pinch_was = apart
			_pan += d.relative * 0.5
		return
	var at := Vector2.INF
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		at = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		at = (event as InputEventScreenTouch).position
	if at == Vector2.INF:
		return
	for i in LAYERS.size():
		if _tab_rect(i).has_point(at):
			_layer = i
			return
	if not _panel().has_point(at):
		set_open(false)


func _process(_dt: float) -> void:
	if menu_open:
		_view.queue_redraw()
		_map_view.queue_redraw()


## Where the map is, on the screen.
func _map_rect() -> Rect2:
	var k := _k()
	var p := _panel()
	var side_w := minf(420.0 * k, p.size.x * 0.36)
	return Rect2(p.position + Vector2(20.0 * k, 122.0 * k), Vector2(p.size.x - side_w - 50.0 * k, p.size.y - 142.0 * k))


# ------------------------------------------------------------------ layout

func _k() -> float:
	return UiFit.scale(_view.size)


func _panel() -> Rect2:
	var edge := UiFit.insets(_view.size)
	var k := _k()
	var column := 136.0 * k if DisplayServer.is_touchscreen_available() else 0.0
	var at := Vector2(edge.x + 24.0 * k + column, edge.y + 24.0 * k)
	return Rect2(at, Vector2(_view.size.x - edge.z - 24.0 * k, _view.size.y - edge.w - 24.0 * k) - at)


func _tab_rect(i: int) -> Rect2:
	var p := _panel()
	var k := _k()
	var w := 128.0 * k
	return Rect2(p.position + Vector2(20.0 * k + float(i) * (w + 10.0 * k), 62.0 * k), Vector2(w, 42.0 * k))


func _colour(key: String) -> Color:
	return Power.UNIV[key]["color"] if Power.UNIV.has(key) else INK


static func _name_of(key: String) -> String:
	return "ALL" if key == "ALL" else String(Power.UNIV[key]["name"]).trim_suffix(" LINE")


# ------------------------------------------------------------------ what is joined to what

## The networks of `key`: each an array of the parts joined by lines of that kind.
func _networks(key: String) -> Array:
	var group := {}
	for dev: Power.Dev in power.devices:
		group[dev] = dev
	var find := func(d: Power.Dev) -> Power.Dev:
		while group[d] != d:
			d = group[d]
		return d
	for line: Power.Line in power.cables:
		if line.kind != key:
			continue
		var a: Variant = line.ends[0].get("dev")
		var b: Variant = line.ends[1].get("dev")
		if a != null and b != null and group.has(a) and group.has(b):
			group[find.call(a)] = find.call(b)
	var by := {}
	for dev: Power.Dev in power.devices:
		var top: Power.Dev = find.call(dev)
		if not by.has(top):
			by[top] = []
		(by[top] as Array).append(dev)
	var out: Array = []
	for parts: Array in by.values():
		# (A part on no line of this kind is no network of it.)
		var joined := parts.size() > 1
		if not joined:
			for sock: Dictionary in (parts[0] as Power.Dev).sockets:
				if sock["cable"] != null and (sock["cable"] as Power.Line).kind == key:
					joined = true
		if joined:
			out.append(parts)
	return out


## Is what a line carries getting through it? (Its input end has it.)
func _live(line: Power.Line) -> bool:
	for end: Dictionary in line.ends:
		var dev: Variant = end.get("dev")
		if dev != null and String((dev as Power.Dev).sockets[int(end["socket"])].get("role", "")) == "in":
			return (dev as Power.Dev).has.has(line.kind)
	return false


func _state_colour(dev: Power.Dev) -> Color:
	match dev.state:
		"running", "pumping", "charging", "filling", "full", "on", "giving":
			return Color(0.45, 0.85, 0.5)
		"off", "empty":
			return Color(0.6, 0.62, 0.66)
		"overheating", "about to go", "dry", "no power":
			return Color(1.0, 0.42, 0.38)
	return Color(1.0, 0.72, 0.3)


func _figure(dev: Power.Dev) -> String:
	match dev.kind:
		"univ_battery":
			return "%d%%" % int(round(dev.fill * 100.0))
		"univ_tank":
			return "%d%%" % int(round(dev.fill * 100.0))
		"univ_reactor":
			return "%d°" % int(dev.temp)
		"univ_pump":
			return "%.0f L/s" % (power.pump_litres * dev.pours)
	return dev.state


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if not menu_open or power == null:
		return
	var k := _k()
	var p := _panel()
	var back := StyleBoxFlat.new()
	back.bg_color = PANEL
	back.set_corner_radius_all(int(18.0 * k))
	back.set_border_width_all(maxi(1, int(1.5 * k)))
	back.border_color = Color(1, 1, 1, 0.14)
	_canvas.draw_style_box(back, p)
	_text(p.position + Vector2(20, 40) * k, "SYSTEMS INTERCONNECTIVITY", 26.0, INK)
	_text(Vector2(p.end.x - 20.0 * k, p.position.y + 40.0 * k), "N or ESC to close   ·   1-5 layers", 16.0, DIM, 2)
	for i in LAYERS.size():
		var r := _tab_rect(i)
		var key: String = LAYERS[i]
		var tab := StyleBoxFlat.new()
		var c := _colour(key)
		tab.bg_color = Color(c.r, c.g, c.b, 0.85) if i == _layer else Color(1, 1, 1, 0.06)
		tab.set_corner_radius_all(int(10.0 * k))
		tab.set_border_width_all(maxi(1, int(1.5 * k)))
		tab.border_color = c
		_canvas.draw_style_box(tab, r)
		_text(r.get_center() + Vector2(0, 7.0 * k), "%d  %s" % [i + 1, _name_of(key)], 18.0, Color(0.05, 0.05, 0.06) if i == _layer else INK, 1)
	var side_w := minf(420.0 * k, p.size.x * 0.36)
	var map := _map_rect()
	var side := Rect2(Vector2(map.end.x + 20.0 * k, map.position.y), Vector2(side_w, map.size.y))
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0, 0, 0, 0.35)
	frame.set_corner_radius_all(int(12.0 * k))
	_canvas.draw_style_box(frame, map)
	if power.devices.is_empty():
		_text(map.get_center(), "NOTHING SET DOWN YET", 22.0, DIM, 1)
	# (The map itself is drawn in its own clipping control over this frame.)
	_map_view.position = map.position
	_map_view.size = map.size
	_map_view.visible = not power.devices.is_empty()
	_draw_side(side)


func _draw_map_view() -> void:
	if not menu_open or power == null or power.devices.is_empty():
		return
	var k := _k()
	_canvas = _map_view
	var size := _map_view.size
	_draw_map(Rect2(Vector2.ZERO, size).grow(-30.0 * k))
	_legend(Vector2(16.0 * k, size.y - 16.0 * k))
	_text(Vector2(size.x - 14.0 * k, size.y - 14.0 * k), "x%.1f   ·   WHEEL / PINCH ZOOM   ·   DRAG PAN   ·   0 RESET" % _zoom, 12.0, DIM, 2)
	_canvas = _view


## Where a point of the world is on the map (seen from above, north up).
func _fit(map: Rect2) -> Callable:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var pts: Array = []
	for dev: Power.Dev in power.devices:
		pts.append(dev.node.global_position)
	for line: Power.Line in power.cables:
		for e in 2:
			if line.ends[e].get("dev") == null and line.pts.size() > 0:
				pts.append(line.pts[0 if e == 0 else line.pts.size() - 1])
	var me := power.get_node_or_null(power.explorer_path) as Node3D
	if me != null:
		pts.append(me.global_position)
	for q: Vector3 in pts:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.z))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.z))
	var span := (hi - lo).max(Vector2(12.0, 12.0))
	var mid := (lo + hi) * 0.5
	var scale := minf(map.size.x / span.x, map.size.y / span.y) * _zoom
	var centre := map.get_center() + _pan
	return func(q: Vector3) -> Vector2:
		return centre + (Vector2(q.x, q.z) - mid) * scale


func _draw_map(map: Rect2) -> void:
	var k := _k()
	var at: Callable = _fit(map)
	var key: String = LAYERS[_layer]
	# THE LINES: each kind a little to the side of the others between the same two parts.
	# SEVERAL LINES BETWEEN THE SAME TWO PARTS are drawn side by side, each in
	# its own lane (power, water, steam, waste, and a second of a kind beside
	# the first), the bundle centred on the straight way between them.
	var order := ["u_power", "u_water", "u_steam", "u_waste"]
	var bundles := {}
	for line: Power.Line in power.cables:
		if key != "ALL" and line.kind != key:
			continue
		var pair := _pair_of(line)
		if not bundles.has(pair):
			bundles[pair] = []
		(bundles[pair] as Array).append(line)
	var lane := {}
	for pair: String in bundles:
		var lines: Array = bundles[pair]
		lines.sort_custom(func(x: Power.Line, y: Power.Line) -> bool: return order.find(x.kind) < order.find(y.kind))
		for i in lines.size():
			lane[lines[i]] = float(i) - float(lines.size() - 1) * 0.5
	for line: Power.Line in power.cables:
		if key != "ALL" and line.kind != key:
			continue
		var ends: Array = []
		for e in 2:
			var dev: Variant = line.ends[e].get("dev")
			ends.append(at.call((dev as Power.Dev).node.global_position if dev != null else line.pts[0 if e == 0 else line.pts.size() - 1]))
		var a: Vector2 = ends[0]
		var b: Vector2 = ends[1]
		# A LINE FROM A PART BACK INTO ITSELF (its output to its own input):
		# it carries nothing (Power._univ does not send a part what it gives
		# to itself), and drawn as a line it would be a point under the dot, so
		# it is drawn as a small loop off the part, dim, marked LOOP.
		var a_dev: Variant = line.ends[0].get("dev")
		if a_dev != null and a_dev == line.ends[1].get("dev"):
			_self_loop(a, line, float(lane.get(line, 0.0)))
			continue
		# (Each lane's way across taken from the pair in a fixed order, so the
		# lines of a bundle keep their places whichever way each was run.)
		var across := (b - a).orthogonal().normalized()
		if _pair_flipped(line):
			across = -across
		var side := across * float(lane.get(line, 0.0)) * 6.0 * k
		var c := _colour(line.kind)
		var live := _live(line)
		_canvas.draw_line(a + side, b + side, Color(c.r, c.g, c.b, 1.0 if live else 0.35), (4.0 if live else 2.5) * k, true)
		# INPUT, OUTPUT AND FLOW (the user: "give me input output and flow
		# markings"): which way the line goes, from the part's output plate to
		# the other's input; chevrons running along it that way while it carries,
		# one still arrow mid-way while it does not; and at its ends, out of the
		# part a dot, into the part an arrowhead.
		var from_e := _out_end(line)
		var src: Vector2 = (a if from_e == 0 else b) + side
		var dst: Vector2 = (b if from_e == 0 else a) + side
		_flow(src, dst, c, live)
		for e in 2:
			if line.ends[e].get("dev") == null:
				continue
			var mine: Vector2 = (a if e == 0 else b) + side
			var other: Vector2 = (b if e == 0 else a) + side
			if (mine - other).length() < 50.0 * k:
				continue
			var way := (other - mine).normalized()
			var mark := mine + way * 27.0 * k
			if e == from_e:
				_canvas.draw_circle(mark, 5.0 * k, Color(0.02, 0.025, 0.03))
				_canvas.draw_circle(mark, 3.6 * k, c)
			else:
				var r := 7.5 * k
				var tip := mine + way * 23.0 * k
				var pts := PackedVector2Array([tip, tip + way * r * 1.4 + way.orthogonal() * r * 0.8, tip + way * r * 1.4 - way.orthogonal() * r * 0.8])
				_canvas.draw_colored_polygon(pts, c)
				_canvas.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0.02, 0.025, 0.03), 1.2 * k, true)
		for e in 2:
			if line.ends[e].get("dev") == null:
				var q: Vector2 = ends[e] + side
				var s := 7.0 * k
				_canvas.draw_line(q - Vector2(s, s), q + Vector2(s, s), c, 2.5 * k, true)
				_canvas.draw_line(q - Vector2(s, -s), q + Vector2(s, -s), c, 2.5 * k, true)
	# THE PARTS.
	for dev: Power.Dev in power.devices:
		var q: Vector2 = at.call(dev.node.global_position)
		var on_layer := key == "ALL" or dev.has.has(key) or _touches(dev, key)
		var c := _state_colour(dev)
		if not on_layer:
			c = Color(c.r, c.g, c.b, 0.25)
		# The dot in a ring of its own colour, darker, with a dark edge outside it.
		var ring := c.darkened(0.55)
		_canvas.draw_circle(q, 21.0 * k, Color(0.02, 0.025, 0.03, 0.95 * c.a))
		_canvas.draw_circle(q, 18.5 * k, Color(ring.r, ring.g, ring.b, c.a))
		_canvas.draw_circle(q, 11.0 * k, c)
		_text(q + Vector2(0, -28.0 * k), String(SHORT.get(dev.kind, dev.kind)), 15.0, INK if on_layer else DIM, 1)
		_text(q + Vector2(0, 40.0 * k), _figure(dev), 14.0, DIM, 1)
		var ins := 0
		var outs := 0
		for sock: Dictionary in dev.sockets:
			var used: Variant = sock["cable"]
			if used == null or (key != "ALL" and (used as Power.Line).kind != key):
				continue
			if String(sock["role"]) == "in":
				ins += 1
			else:
				outs += 1
		if ins + outs > 0:
			_text(q + Vector2(0, 56.0 * k), "%d IN  ·  %d OUT" % [ins, outs], 12.0, Color(INK.r, INK.g, INK.b, 0.6), 1)
	# YOU.
	var me := power.get_node_or_null(power.explorer_path) as Node3D
	if me != null:
		var q: Vector2 = at.call(me.global_position)
		var f := -me.global_basis.z
		var dir := Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > 0.01 else Vector2.UP
		var r := 11.0 * k
		_canvas.draw_colored_polygon(PackedVector2Array([q + dir * r, q + dir.rotated(2.5) * r * 0.8, q + dir.rotated(-2.5) * r * 0.8]), Color.WHITE)


## Which two parts (or loose places) a line joins, the same whichever way round.
func _pair_of(line: Power.Line) -> String:
	var ids: Array = []
	for e in 2:
		var dev: Variant = line.ends[e].get("dev")
		ids.append(str((dev as Power.Dev).node.get_instance_id()) if dev != null else "loose%d" % line.get_instance_id())
	ids.sort()
	return "|".join(ids)


func _pair_flipped(line: Power.Line) -> bool:
	var a: Variant = line.ends[0].get("dev")
	var b: Variant = line.ends[1].get("dev")
	var ia := (a as Power.Dev).node.get_instance_id() if a != null else 0
	var ib := (b as Power.Dev).node.get_instance_id() if b != null else 0
	return ia > ib


## Which end of a line is at a part's OUTPUT (0 or 1); a line with one end
## loose goes from the end that is in a part if that is an output, else to it.
func _out_end(line: Power.Line) -> int:
	for e in 2:
		var dev: Variant = line.ends[e].get("dev")
		if dev != null:
			var role := String((dev as Power.Dev).sockets[int(line.ends[e]["socket"])].get("role", ""))
			return e if role == "out" else 1 - e
	return 0


## A line from a part into itself: a ring off the part (up and to the side,
## each such line of that part a little further round), dim, with an
## arrowhead and LOOP by it.
func _self_loop(at: Vector2, line: Power.Line, lane: float) -> void:
	var k := _k()
	var c := _colour(line.kind)
	var turn := -PI * 0.25 + lane * 0.6
	var out := Vector2(cos(turn), sin(turn))
	var mid := at + out * 30.0 * k
	var r := 12.0 * k
	_canvas.draw_arc(mid, r, 0.0, TAU, 28, Color(c.r, c.g, c.b, 0.55), 2.5 * k, true)
	var tip := mid + out.orthogonal() * r
	var way := out
	_canvas.draw_colored_polygon(PackedVector2Array([tip + way * 5.0 * k, tip - way * 4.0 * k + out.orthogonal() * 5.0 * k, tip - way * 4.0 * k - out.orthogonal() * 5.0 * k]), c)
	_text(mid + out * (r + 14.0 * k) + Vector2(0, 5.0 * k), "LOOP", 12.0, Color(1.0, 0.72, 0.3), 1)


## The flow along a line from `src` to `dst`: chevrons running that way while
## it carries; one still arrow half way along while it does not.
func _flow(src: Vector2, dst: Vector2, c: Color, live: bool) -> void:
	var k := _k()
	var run := dst - src
	var far := run.length()
	if far < 60.0 * k:
		return
	var way := run / far
	var across := way.orthogonal()
	var r := 5.5 * k
	var bright := c.lightened(0.45)
	var chevron := func(at: Vector2, colour: Color) -> void:
		_canvas.draw_polyline(PackedVector2Array([at - way * r + across * r, at, at - way * r - across * r]), colour, 2.2 * k, true)
	if not live:
		chevron.call(src + run * 0.5, Color(c.r, c.g, c.b, 0.7))
		return
	var gap := 30.0 * k
	var shift := fmod(float(Time.get_ticks_msec()) * 0.001 * 55.0 * k, gap)
	var d := 34.0 * k + shift
	while d < far - 34.0 * k:
		chevron.call(src + way * d, bright)
		d += gap


## The key, at the map's foot: what the marks mean.
func _legend(at: Vector2) -> void:
	var k := _k()
	var c := Color(0.75, 0.78, 0.82)
	var x := at.x
	var y := at.y - 4.0 * k
	_canvas.draw_circle(Vector2(x + 5.0 * k, y), 5.0 * k, Color(0.02, 0.025, 0.03))
	_canvas.draw_circle(Vector2(x + 5.0 * k, y), 3.6 * k, c)
	_text(Vector2(x + 16.0 * k, y + 5.0 * k), "OUT", 13.0, DIM)
	x += 64.0 * k
	_canvas.draw_colored_polygon(PackedVector2Array([Vector2(x + 10.0 * k, y), Vector2(x, y - 6.0 * k), Vector2(x, y + 6.0 * k)]), c)
	_text(Vector2(x + 16.0 * k, y + 5.0 * k), "IN", 13.0, DIM)
	x += 52.0 * k
	for i in 3:
		var p := Vector2(x + float(i) * 10.0 * k + 5.0 * k, y)
		_canvas.draw_polyline(PackedVector2Array([p + Vector2(-5, -5) * k, p, p + Vector2(-5, 5) * k]), c, 2.0 * k, true)
	_text(Vector2(x + 36.0 * k, y + 5.0 * k), "FLOWING", 13.0, DIM)
	x += 110.0 * k
	_canvas.draw_line(Vector2(x, y), Vector2(x + 26.0 * k, y), Color(c.r, c.g, c.b, 0.35), 2.5 * k)
	_text(Vector2(x + 34.0 * k, y + 5.0 * k), "NOTHING GETTING THROUGH", 13.0, DIM)


func _touches(dev: Power.Dev, key: String) -> bool:
	for sock: Dictionary in dev.sockets:
		if sock["cable"] != null and (sock["cable"] as Power.Line).kind == key:
			return true
	return false


func _draw_side(side: Rect2) -> void:
	var k := _k()
	var y := side.position.y + 20.0 * k
	var keys: Array = [LAYERS[_layer]] if _layer > 0 else LAYERS.slice(1)
	# Totals first.
	var loose := 0
	for line: Power.Line in power.cables:
		for e in 2:
			loose += 1 if line.ends[e].get("dev") == null else 0
	_text(Vector2(side.position.x, y), "%d PARTS   ·   %d LINES   ·   %d LOOSE END%s" % [power.devices.size(), power.cables.size(), loose, "" if loose == 1 else "S"], 17.0, DIM)
	y += 26.0 * k
	var loops := 0
	for line: Power.Line in power.cables:
		var d0: Variant = line.ends[0].get("dev")
		loops += 1 if d0 != null and d0 == line.ends[1].get("dev") else 0
	if loops > 0:
		_text(Vector2(side.position.x, y), "%d LOOP BACK" % loops, 15.0, Color(1.0, 0.72, 0.3))
		y += 24.0 * k
	y += 10.0 * k
	y = _draw_budget(side, y, keys)
	for key: String in keys:
		var c := _colour(key)
		var nets := _networks(key)
		_canvas.draw_rect(Rect2(Vector2(side.position.x, y - 15.0 * k), Vector2(6.0 * k, 20.0 * k)), c)
		_text(Vector2(side.position.x + 14.0 * k, y), "%s   ·   %d NETWORK%s" % [_name_of(key), nets.size(), "" if nets.size() == 1 else "S"], 20.0, INK)
		y += 28.0 * k
		if nets.is_empty():
			_text(Vector2(side.position.x + 14.0 * k, y), "nothing joined by it", 16.0, DIM)
			y += 26.0 * k
		for i in nets.size():
			if y > side.end.y - 30.0 * k:
				_text(Vector2(side.position.x + 14.0 * k, y), "...", 16.0, DIM)
				return
			var parts: Array = nets[i]
			var feeds: Array = []
			var reached := 0
			for dev: Power.Dev in parts:
				if bool((power.call(&"_univ_makes", dev, dev.has) as Dictionary).get(key, false)):
					feeds.append(String(SHORT.get(dev.kind, dev.kind)))
				reached += 1 if dev.has.has(key) else 0
			var lit := reached > 0 or not feeds.is_empty()
			_text(Vector2(side.position.x + 14.0 * k, y), "#%d   %d parts   ·   reaching %d of %d" % [i + 1, parts.size(), reached, parts.size()], 16.0,
					INK if lit else DIM)
			y += 22.0 * k
			_text(Vector2(side.position.x + 34.0 * k, y), "fed by: " + (", ".join(feeds) if not feeds.is_empty() else "NOTHING"), 15.0,
					c if not feeds.is_empty() else Color(1.0, 0.42, 0.38))
			y += 28.0 * k
		y += 10.0 * k


## SUPPLY AGAINST DEMAND (the user: "steam water power waste flow vs demand
## competing bar chart(s)"): for each kind shown, two bars on one scale, what is
## put out (solid, the kind's colour) over what is wanted (hollow, ink), with
## both figures and the difference, SURPLUS or SHORT. With one layer chosen, a
## pair for each of its networks under the whole.
func _draw_budget(side: Rect2, y: float, keys: Array) -> float:
	var k := _k()
	_text(Vector2(side.position.x, y), "SUPPLY  vs  DEMAND, A SECOND", 15.0, DIM)
	# The key: solid is supply, hollow is demand (each in its kind's colour).
	var kx := side.end.x - 190.0 * k
	_canvas.draw_rect(Rect2(Vector2(kx, y - 9.0 * k), Vector2(18.0 * k, 8.0 * k)), Color(0.75, 0.78, 0.82))
	_text(Vector2(kx + 24.0 * k, y), "SUPPLY", 13.0, DIM)
	_canvas.draw_rect(Rect2(Vector2(kx + 92.0 * k, y - 9.0 * k), Vector2(18.0 * k, 8.0 * k)), Color(0.75, 0.78, 0.82), false, 1.5 * k)
	_text(Vector2(kx + 116.0 * k, y), "DEMAND", 13.0, DIM)
	y += 14.0 * k
	# EACH KIND IN A BOX OF ITS OWN, well padded: the whole, and with one
	# layer chosen each of its networks under it.
	var pad := 14.0 * k
	var row_h := 64.0 * k
	var row_gap := 10.0 * k
	for key: String in keys:
		var rows: Array = [["", power.budget(key)]]
		if keys.size() == 1:
			var nets := _networks(key)
			for i in nets.size():
				rows.append(["NETWORK #%d" % (i + 1), power.budget(key, nets[i])])
		var c := _colour(key)
		var tall := pad * 2.0 + float(rows.size()) * row_h + float(rows.size() - 1) * row_gap
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 1, 1, 0.035)
		box.set_corner_radius_all(int(10.0 * k))
		box.set_border_width_all(maxi(1, int(1.2 * k)))
		box.border_color = Color(c.r, c.g, c.b, 0.4)
		_canvas.draw_style_box(box, Rect2(Vector2(side.position.x, y), Vector2(side.size.x, tall)))
		var inner := Rect2(Vector2(side.position.x + pad, y + pad), Vector2(side.size.x - pad * 2.0, tall - pad * 2.0))
		var ry := inner.position.y
		for row: Array in rows:
			_budget_row(Rect2(Vector2(inner.position.x, ry), Vector2(inner.size.x, row_h)), key, String(row[0]), row[1])
			ry += row_h + row_gap
		y += tall + 10.0 * k
	return y + 18.0 * k


## One pair of bars, in `r`: the name and the verdict on top, supply (solid)
## over demand (outline), both in the kind's colour on one scale, the figures under.
func _budget_row(r: Rect2, key: String, tag: String, b: Vector2) -> void:
	var k := _k()
	var c := _colour(key)
	var unit := String(Power.UNITS[key])
	var top := maxf(maxf(b.x, b.y), 0.001)
	var h := 9.0 * k
	var diff := b.x - b.y
	var verdict := "NO DEMAND" if b.y <= 0.0 else ("SURPLUS +%s" % _num(diff) if diff >= 0.0 else "SHORT %s" % _num(diff))
	var tone := DIM if b.y <= 0.0 else (Color(0.45, 0.85, 0.5) if diff >= 0.0 else Color(1.0, 0.42, 0.38))
	_text(Vector2(r.position.x, r.position.y + 13.0 * k), tag if tag != "" else _name_of(key), 15.0 if tag == "" else 13.0, INK)
	_text(Vector2(r.end.x, r.position.y + 13.0 * k), ("● " if b.y > 0.0 and diff >= 0.0 else ("▲ " if b.y > 0.0 else "")) + verdict, 13.0, tone, 2)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.06)
	track.set_corner_radius_all(int(h * 0.5))
	var supply_at := Rect2(Vector2(r.position.x, r.position.y + 22.0 * k), Vector2(r.size.x, h))
	var demand_at := Rect2(Vector2(r.position.x, r.position.y + 35.0 * k), Vector2(r.size.x, h))
	_canvas.draw_style_box(track, supply_at)
	_canvas.draw_style_box(track, demand_at)
	if b.x > 0.0:
		var fill := StyleBoxFlat.new()
		fill.bg_color = c
		fill.set_corner_radius_all(int(h * 0.5))
		_canvas.draw_style_box(fill, Rect2(supply_at.position, Vector2(maxf(r.size.x * b.x / top, h), h)))
	if b.y > 0.0:
		var want := StyleBoxFlat.new()
		want.draw_center = false
		want.set_border_width_all(maxi(1, int(1.8 * k)))
		want.border_color = c
		want.set_corner_radius_all(int(h * 0.5))
		_canvas.draw_style_box(want, Rect2(demand_at.position, Vector2(maxf(r.size.x * b.y / top, h), h)))
	_text(Vector2(r.position.x, r.position.y + 60.0 * k), "supply %s  ·  demand %s %s" % [_num(b.x), _num(b.y), unit], 13.0, DIM)


static func _num(v: float) -> String:
	return ("%.1f" % v) if absf(v) < 100.0 else ("%d" % int(round(v)))


func _text(at: Vector2, text: String, px: float, colour: Color, align := 0) -> void:
	var fs := int(px * _k())
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := at.x - (w * 0.5 if align == 1 else (w if align == 2 else 0.0))
	_canvas.draw_string(_font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, colour)
