class_name LoadingCover
extends CanvasLayer

# THE BLACK OVER THE FIRST HALF MINUTE. The island is generated when the program
# starts, not shipped as meshes: `GaiaSphere` builds every terrain chunk at every
# level of detail before the first frame anyone sees (`prewarm`), and the
# vegetation scatters plant the ground round the start. This covers the screen
# while they do, says how far along they are, puts the explorer down once there
# is ground under the start, and fades away. It is the project's only 2D.
#
# The second launch is much quicker: the built terrain is kept on disk
# (`TerrainBake`, under the user data folder) and read back.

@export var world_path: NodePath
@export var explorer_path: NodePath
@export var scatter_paths: Array[NodePath] = []
## Seconds the scatters are given to plant the start before the cover lifts anyway.
@export var scatter_timeout := 900.0
## Seconds to wait for collision under the start before arriving regardless.
@export var ground_timeout := 20.0
@export var fade := 1.2
## Seconds at most that the first times are held in front of the eye (Prewarm).
@export var warm_timeout := 8.0

enum { WORLD, SCATTER, GROUND, WARM, FADE, DONE }

## EVERYTHING THE LOADING SCREENS SAY, in the order it is said: edit the words
## here. (%d is where a number goes: keep each one, and the %% after one that
## is a percentage.) The title says the first two, from PLAY until the game is
## in; this cover the rest. LOADING itself is the big word, with its percentage.
const SAYS := {
	"loading": "LOADING",
	"loading_percent": "LOADING %d%%",
	"reading_game": "Reading game data  %d%%",
	"setting_up": "Building ontological framework",
	"reading_island": "Reading world data",
	"surveying": "Building world [-1-]",
	"building": "Building world [-2]  %d / %d",
	"planting": "Spawning vegetation [-1-]",
	"planting_percent": "Spawning vegetation [-2-]  %d%%",
	"ground": "Reticulating splines",
	"warming": "Getting everything ready to draw",
}

var _phase := WORLD
var _left := 0.0
var _black: ColorRect
var _label: Label
var _face: Control
var _font: Font
var _logo: Texture2D
var _shown := 0.0
var _scatters: Array[Node] = []
var _explorer: Node3D
var _stage: Node3D
var _warm_frames := 0
var _quiet := 0
var _built_was := 0
var _detail: String = SAYS["reading_island"]
var _since := 0.0


func _ready() -> void:
	layer = 200
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	# One small line in the middle of a black screen: LOADING n%, in Roboto Condensed
	# (branding/fonts, SIL Open Font License), let out a little between the letters.
	var narrow := FontVariation.new()
	narrow.base_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	narrow.spacing_glyph = 2
	# (What it says is kept on a label that is not shown: the screen is drawn,
	# `draw_screen`, the game's name at the bottom left and LOADING with its
	# spinner at the bottom right.)
	_label = Label.new()
	_font = narrow
	_logo = load("res://branding/logo.png")
	_face = Control.new()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(func() -> void: draw_screen(_face, _font, _logo, _label.text, false, _detail))
	add_child(_face)
	_show(0.0)
	_explorer = get_node_or_null(explorer_path) as Node3D
	for p in scatter_paths:
		var n := get_node_or_null(p)
		if n != null and n.has_method(&"prefill_step"):
			_scatters.append(n)
	var world := get_node_or_null(world_path)
	if world == null or not world.has_signal(&"pregen_finished") \
			or not (world.get(&"prewarm") == true or world.get(&"pregenerate") == true):
		_to_scatter()
		return
	world.connect(&"pregen_progress", _on_progress)
	world.connect(&"pregen_finished", _to_scatter)


func _on_progress(stage: String, done: int, total: int) -> void:
	if stage == "survey":
		_detail = SAYS["surveying"]
	elif total > 0:
		_detail = String(SAYS["building"]) % [done, total]
	if total > 0:
		# The terrain is most of the wait: it fills the first 85%.
		_show(0.85 * float(done) / float(total))


func _to_scatter() -> void:
	if _phase != WORLD:
		return
	_phase = SCATTER
	_left = scatter_timeout
	_detail = SAYS["planting"]
	_show(0.85)


## THE LOADING SCREEN, drawn on `on` (this cover's own face, and the title's
## while the game is first being read in, so the two are one screen): black if
## `black`, THE GAME'S NAME AT THE BOTTOM LEFT, and at the bottom right `text`
## (LOADING, and how far) with A SPINNER after it, a broken ring going round.
## `detail`, if any, is WHAT IS BEING DONE, in a smaller, dimmer line above it
## (the user: "loading doesnt hang for a long time with no user feedback").
static func draw_screen(on: Control, font: Font, logo: Texture2D, text: String, black: bool, detail := "") -> void:
	var size := on.size
	var k := UiFit.scale(size)
	if black:
		on.draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var pad := 46.0 * k
	if logo != null:
		var lw := minf(size.x * 0.26, 440.0 * k)
		var lh := lw * float(logo.get_height()) / float(logo.get_width())
		on.draw_texture_rect(logo, Rect2(Vector2(pad, size.y - pad - lh), Vector2(lw, lh)), false)
	var ink := Color(0.62, 0.95, 0.8)
	var radius := 15.0 * k
	var hub := Vector2(size.x - pad - radius, size.y - pad - radius)
	var turn := float(Time.get_ticks_msec()) * 0.001 * 5.5
	on.draw_arc(hub, radius, 0.0, TAU, 40, Color(ink.r, ink.g, ink.b, 0.16), 4.0 * k, true)
	on.draw_arc(hub, radius, turn, turn + TAU * 0.3, 20, ink, 4.0 * k, true)
	if font != null and text != "":
		var fs := int(26.0 * k)
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		on.draw_string(font, Vector2(hub.x - radius - 18.0 * k - tw, hub.y + float(fs) * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		if detail != "":
			var ds := int(17.0 * k)
			var dw := font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, ds).x
			on.draw_string(font, Vector2(size.x - pad - dw, hub.y - radius - 14.0 * k), detail,
					HORIZONTAL_ALIGNMENT_LEFT, -1, ds, Color(ink.r, ink.g, ink.b, 0.6))


func _process(delta: float) -> void:
	_face.queue_redraw()
	match _phase:
		SCATTER:
			_left -= delta
			var all_done := true
			for s in _scatters:
				if s.has_method(&"prefill_covered"):
					s.call(&"prefill_covered")
				if not bool(s.call(&"prefill_step")):
					all_done = false
			var planted := 1.0
			for s in _scatters:
				if s.has_method(&"prefill_ratio"):
					planted = minf(planted, float(s.call(&"prefill_ratio")))
			_show(0.85 + 0.13 * planted)
			_detail = String(SAYS["planting_percent"]) % int(planted * 100.0)
			if all_done or _left <= 0.0:
				_phase = GROUND
				_left = ground_timeout
				_detail = SAYS["ground"]
		GROUND:
			_left -= delta
			if _left <= 0.0 or _ground():
				if _explorer != null and _explorer.has_method(&"arrive"):
					_explorer.call(&"arrive")
				_show(1.0)
				_phase = WARM
				_left = warm_timeout
				_detail = SAYS["warming"]
		WARM:
			# (The stage goes up a frame after arriving, once the eye is where it will be.)
			_left -= delta
			if _stage == null:
				_set_stage()
				return
			_warm_frames += 1
			var built := Prewarm.built()
			_quiet = 0 if built != _built_was else _quiet + 1
			_built_was = built
			# Held until nothing new has been built for a while (and a dozen frames at least).
			if (_warm_frames >= 12 and _quiet >= 10) or _left <= 0.0:
				print("[loading] first times got over in %d frames, %.1f s" % [_warm_frames, warm_timeout - _left])
				_stage.queue_free()
				_phase = FADE
				_left = fade
		FADE:
			_left -= delta
			_black.color.a = clampf(_left / maxf(fade, 0.01), 0.0, 1.0)
			_face.modulate.a = _black.color.a
			if _left <= 0.0:
				_phase = DONE
				# (What the title read ahead has been taken by now by what wanted it.)
				TitleMenu.held.clear()
				queue_free()


## The stage for the first times (see SCRIPT_prewarm.gd): two and a half metres
## in front of the eye, square to it, and everything in the group set off on it.
func _set_stage() -> void:
	_stage = Node3D.new()
	_stage.name = "PrewarmStage"
	var cam := get_viewport().get_camera_3d()
	get_parent().add_child(_stage)
	if cam != null:
		_stage.global_transform = Transform3D(cam.global_basis.orthonormalized(),
				cam.global_position - cam.global_basis.z * 2.5 - cam.global_basis.y * 0.2)
	_built_was = Prewarm.built()
	for n in get_tree().get_nodes_in_group(Prewarm.GROUP):
		n.call(&"warm", _stage)


## LOADING and a whole percentage that never goes backwards.
func _show(ratio: float) -> void:
	_shown = maxf(_shown, clampf(ratio, 0.0, 1.0))
	# (Until anything has been counted it is getting ready to, and says so.)
	var whole := int(round(_shown * 100.0))
	_label.text = String(SAYS["loading_percent"]) % whole if whole > 0 else String(SAYS["loading"])


# Is the terrain's collision in under the explorer yet? One ray down.
func _ground() -> bool:
	if _explorer == null:
		return true
	var space := _explorer.get_world_3d().direct_space_state
	if space == null:
		return false
	var from := _explorer.global_position + Vector3.UP * 5.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0)
	q.collide_with_areas = false
	if _explorer is CollisionObject3D:
		q.exclude = [(_explorer as CollisionObject3D).get_rid()]
	return not space.intersect_ray(q).is_empty()
