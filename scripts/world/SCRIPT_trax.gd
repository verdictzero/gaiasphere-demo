class_name Trax
extends Node

# TRAX: the prints of what has walked on soft ground (after MicroSplat's module
# of the name). A picture of the ground round the player, SIDE texels of CELL
# metres, 0 untouched to 1 pressed flat; the ground's shader reads it
# (SHADERINC_ground_fx.gdshaderinc's `trax_at`) and darkens and flattens the
# sand, the snow and the mud round the grass where it is pressed.
#
# The picture is laid toroidally over the world (a texel is the world's cell
# modulo SIDE), so moving the window is not a copy: the strip the window has
# just come to cover is wiped, and that is all. Prints last until the player
# has gone half the window away from them.

@export var explorer_path: NodePath = ^"../Explorer"
## Metres between a walker's prints, and between its left and right feet.
@export var stride := 0.72
@export var stance := 0.17

const SIDE := 256
const CELL := 0.125
## The window is moved when the player is this many texels from its middle.
const SLACK := 24

var _image: Image
var _texture: ImageTexture
var _explorer: CharacterBody3D
var _mid := Vector2i(1 << 30, 0)      # the window's middle, in cells
var _last := Vector3.INF
var _left := false
var _dirty := false


func _ready() -> void:
	_image = Image.create(SIDE, SIDE, false, Image.FORMAT_R8)
	_texture = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set(&"trax_map", _texture)
	RenderingServer.global_shader_parameter_set(&"trax_window", Vector4.ZERO)
	_explorer = get_node_or_null(explorer_path) as CharacterBody3D


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"trax_window", Vector4.ZERO)


func _process(_dt: float) -> void:
	if _explorer == null:
		return
	var at := _explorer.global_position
	_follow(at)
	if _explorer.is_on_floor() and not bool(_explorer.get("swimming")):
		if _last == Vector3.INF or at.distance_to(_last) > 6.0:
			_last = at
		var gone := Vector2(at.x - _last.x, at.z - _last.z)
		if gone.length() >= stride:
			var way := gone.normalized()
			var side := Vector2(-way.y, way.x) * (stance if _left else -stance)
			press(Vector2(at.x, at.z) + side, way, Vector2(0.2, 0.36))
			_left = not _left
			_last = at
	if _dirty:
		_texture.update(_image)
		_dirty = false


## The window kept round `at`: wiped where it has newly come to.
func _follow(at: Vector3) -> void:
	var cell := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	if _mid.x == 1 << 30:
		_mid = cell
	elif absi(cell.x - _mid.x) >= SIDE or absi(cell.y - _mid.y) >= SIDE:
		_image.fill(Color.BLACK)
		_mid = cell
		_dirty = true
	elif absi(cell.x - _mid.x) > SLACK or absi(cell.y - _mid.y) > SLACK:
		# (The columns, then the rows, that were the far edge and are now the near.)
		var half := SIDE / 2
		for axis in 2:
			var moved: int = cell[axis] - _mid[axis]
			for k in absi(moved):
				var line := posmod(_mid[axis] + (half + k if moved > 0 else -half - 1 - k), SIDE)
				_image.fill_rect(Rect2i(line, 0, 1, SIDE) if axis == 0 else Rect2i(0, line, SIDE, 1), Color.BLACK)
		_mid = cell
		_dirty = true
	else:
		return
	RenderingServer.global_shader_parameter_set(&"trax_window",
			Vector4((float(_mid.x) + 0.5) * CELL, (float(_mid.y) + 0.5) * CELL, float(SIDE) * CELL, CELL))


## A print pressed into the ground at `at` (world xz), its long side along
## `way`, `size` metres across and along. Anything may call it (a wheel, a hoof).
func press(at: Vector2, way: Vector2, size: Vector2, depth := 1.0) -> void:
	if _mid.x == 1 << 30:
		return
	var across := Vector2(-way.y, way.x)
	var reach := int(ceil(maxf(size.x, size.y) * 0.5 / CELL)) + 1
	var c := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
	if absi(c.x - _mid.x) > SIDE / 2 - reach - 1 or absi(c.y - _mid.y) > SIDE / 2 - reach - 1:
		return
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var w := Vector2((float(c.x + dx) + 0.5) * CELL, (float(c.y + dz) + 0.5) * CELL) - at
			# (An oval: 1 in its middle, 0 at its rim.)
			var r := Vector2(w.dot(across) / (size.x * 0.5), w.dot(way) / (size.y * 0.5)).length()
			if r >= 1.0:
				continue
			var px := posmod(c.x + dx, SIDE)
			var pz := posmod(c.y + dz, SIDE)
			var v := maxf(_image.get_pixel(px, pz).r, depth * smoothstep(1.0, 0.45, r))
			_image.set_pixel(px, pz, Color(v, 0, 0))
	_dirty = true
