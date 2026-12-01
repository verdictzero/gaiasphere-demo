class_name LensFlare
extends Control

# A LENS FLARE, drawn over the screen (the renderer has none of its own): for a
# bright light that is in view and not hidden, a glow where it is, a long thin
# streak through it across the screen, and GHOSTS (soft discs and a ring, each
# its own colour) strung along the line from it through the middle of the
# screen and out the other side, as a camera's lens makes. Brighter the nearer
# the light is to the middle of the screen.
#
# Whatever wants one calls `shine(at, strength, colour)` every frame it should
# show (`at` the light's place on the screen, `strength` 0..1); what is drawn
# is what was asked for since the last frame. Added to everything else drawn
# (CanvasItemMaterial, additive).

static var _glow: Texture2D
static var _ring: Texture2D

var _asked: Array = []        # [at, strength, colour] this frame
var _drawn: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	if _glow == null:
		_glow = _radial([[0.0, 1.0], [0.25, 0.45], [0.6, 0.1], [1.0, 0.0]])
		_ring = _radial([[0.0, 0.0], [0.72, 0.0], [0.84, 0.55], [0.92, 0.12], [1.0, 0.0]])


## A round soft texture, white, its brightness from the middle out as `stops` say.
static func _radial(stops: Array) -> Texture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array()
	ramp.colors = PackedColorArray()
	for stop: Array in stops:
		ramp.add_point(float(stop[0]), Color(1, 1, 1, float(stop[1])))
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	return tex


func shine(at: Vector2, strength: float, colour: Color) -> void:
	if strength > 0.003:
		_asked.append([at, strength, colour])


func _process(_dt: float) -> void:
	if not _asked.is_empty() or not _drawn.is_empty():
		_drawn = _asked
		_asked = []
		queue_redraw()


func _draw() -> void:
	var view := size
	var mid := view * 0.5
	var h := view.y
	for flare: Array in _drawn:
		var at: Vector2 = flare[0]
		var colour: Color = flare[2]
		# (Brighter nearer the middle of the screen.)
		var centred := 1.0 - clampf(at.distance_to(mid) / (view.length() * 0.5), 0.0, 1.0)
		var s := float(flare[1]) * lerpf(0.55, 1.0, centred)
		_disc(_glow, at, h * 0.36, Color(colour.r, colour.g, colour.b, 0.75 * s))
		_disc(_glow, at, h * 0.07, Color(1, 1, 1, 0.9 * s))
		# The streak: wide, thin, across the screen through the light.
		draw_texture_rect(_glow, Rect2(at - Vector2(view.x * 0.55, h * 0.011), Vector2(view.x * 1.1, h * 0.022)), false,
				Color(colour.r * 0.8 + 0.2, colour.g * 0.8 + 0.2, colour.b * 0.8 + 0.2, 0.7 * s))
		# The ghosts, along the line from the light through the middle and beyond.
		var axis := mid - at
		for ghost: Array in [[0.45, 0.05, Color(0.6, 0.4, 1.0), 0.22], [0.8, 0.025, Color(0.4, 0.85, 1.0), 0.3],
				[1.15, 0.09, Color(0.9, 0.5, 1.0), 0.14], [1.5, 0.035, Color(1.0, 0.75, 0.4), 0.25], [1.95, 0.14, Color(0.5, 0.6, 1.0), 0.1]]:
			var where := at + axis * float(ghost[0])
			var tint: Color = ghost[2]
			_disc(_glow, where, h * float(ghost[1]), Color(tint.r, tint.g, tint.b, float(ghost[3]) * s * centred))
		_disc(_ring, at + axis * 1.3, h * 0.2, Color(0.8, 0.6, 1.0, 0.18 * s * centred))


func _disc(tex: Texture2D, at: Vector2, radius: float, colour: Color) -> void:
	if colour.a <= 0.002:
		return
	draw_texture_rect(tex, Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, colour)
