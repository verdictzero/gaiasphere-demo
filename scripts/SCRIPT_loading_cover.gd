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
## here. EVERY LINE ENDS WITH THE PERCENTAGE (the user: "make sure all has
## percent"): the same as the big LOADING one, all of the loading from PLAY to
## in the game (`PART`), added after the words. (%d in "building" is where its
## two counts go: keep both.) The title says the first two; this cover the rest.
const SAYS := {
	"loading": "LOADING",
	"loading_percent": "LOADING %d%%",
	"reading_game": "Reading game data",
	"setting_up": "Building ontological framework",
	"reading_island": "Reading world data",
	"surveying": "Building world [-1-]",
	"building": "Building world [-2-]  %d / %d",
	"planting": "Spawning vegetation [-1-]",
	"planting_more": "Spawning vegetation [-2-]",
	"ground": "Reticulating splines",
	"warming": "Finalizing ontological state",
	"cave": "Generating cave system",
}

## VERBOSE LOADING IN THE TERMINAL (the user: "give me extra verbose loading
## info in the command line"): a line, timed from PLAY, at every change of what
## the screen says; a line every `LOG_EVERY` seconds with how far along, the
## frame time, memory, and what is being waited on; and a warning, with what
## the world is doing inside, when nothing has moved for `STUCK_AFTER` seconds.
## (It goes to standard output: the terminal on a PC, `adb logcat` on Android.)
const VERBOSE := true
## WHERE EACH STEP TAKES THE PERCENTAGE TO (one count for all of the loading):
## reading the game to 10, the island's survey to 12, building it to 85,
## planting to 98, the ground to 100.
const PART := {"read": 0.10, "survey": 0.12, "build": 0.85, "plant": 0.98}


## A loading line: the words, then the percentage.
static func with_percent(words: String, whole: int) -> String:
	return "%s  %d%%" % [words, whole]
const LOG_EVERY := 1.0
const STUCK_AFTER := 10.0
const PHASE_NAMES := ["WORLD", "SCATTER", "GROUND", "WARM", "FADE", "DONE"]
## When PLAY was pressed (the title sets it), for the times in the log.
static var started_ms := -1

var _log_left := 0.0
var _log_said := ""
var _log_moved_ms := 0
var _log_last_key := ""
var _world_node: Node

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
var _cave_from := -1          # when the wait for the cave's walls began, ms
var _cave_said := false
var _cave_wait := 300.0      # the longest the cover is held for the cave's walls, seconds
var _detail: String = SAYS["reading_island"]
var _since := 0.0


## One line of the loading log: "[loading +12.3s] ...".
static func log_line(text: String) -> void:
	if not VERBOSE:
		return
	if started_ms < 0:
		started_ms = Time.get_ticks_msec()
	_last_said = text
	_say("[loading +%.1fs] %s" % [float(Time.get_ticks_msec() - started_ms) / 1000.0, text])


## THE SAME LOG, KEPT IN A FILE BESIDE THE GAME (the user: on Linux it "always
## crashes during loading UNLESS i run it in the console ... how am i supposed
## to know what the crash is"): `VES27_loading.log` next to the executable (in
## the game's own data folder where that cannot be written), begun afresh each
## launch and written through to the disk line by line, so what it ends on is
## where the game died. It opens with how the game was started. Not kept when
## run from the editor or the tests.
const LOG_NAME := "VES27_loading.log"
static var _file: FileAccess
static var _file_tried := false
static var _file_lock := Mutex.new()


static func _say(line: String) -> void:
	print(line)
	_file_lock.lock()
	if not _file_tried:
		_file_tried = true
		if not OS.has_feature("editor"):
			_file = FileAccess.open(OS.get_executable_path().get_base_dir().path_join(LOG_NAME), FileAccess.WRITE)
			if _file == null:
				_file = FileAccess.open("user://" + LOG_NAME, FileAccess.WRITE)
			if _file != null:
				_file.store_line("%s %s  ·  %s  ·  %s %s  ·  %d threads  ·  %s  ·  %s" % [
					ProjectSettings.get_setting("application/config/name"), ProjectSettings.get_setting("application/config/version"),
					Time.get_datetime_string_from_system(), OS.get_distribution_name(), OS.get_version(),
					OS.get_processor_count(), RenderingServer.get_video_adapter_name(), DisplayServer.get_name()])
				_file.store_line("started as: %s %s  ·  from %s  ·  desktop %s  ·  session %s  ·  terminal %s" % [
					OS.get_executable_path(), " ".join(OS.get_cmdline_args()), OS.get_environment("PWD"),
					OS.get_environment("XDG_CURRENT_DESKTOP"), OS.get_environment("XDG_SESSION_TYPE"), OS.get_environment("TERM")])
	if _file != null:
		_file.store_line(line)
		_file.flush()
	_file_lock.unlock()


## THE WATCHDOG: a thread of its own that, every two seconds, looks whether the
## game's own loop has gone round since (the title and this cover call `alive`
## every frame). If it has not for five seconds, it says so in the log, with the
## last thing that was said: so a loading that stops dead (2027.56 on an
## eight-thread PC) says where, where the heartbeat itself has stopped. It ends
## when the loading does.
static var _alive_ms := 0
static var _last_said := ""
static var _watch: Thread
static var _watching := false


static func alive() -> void:
	_alive_ms = Time.get_ticks_msec()


static func start_watchdog() -> void:
	if not VERBOSE or _watching:
		return
	_watching = true
	_alive_ms = Time.get_ticks_msec()
	_watch = Thread.new()
	_watch.start(_watchdog)


static func stop_watchdog() -> void:
	_watching = false


static func _watchdog() -> void:
	var warned_at := 0
	while _watching:
		OS.delay_msec(2000)
		var still := Time.get_ticks_msec() - _alive_ms
		if still > 5000 and still - warned_at > 4000:
			warned_at = still
			_say("[loading +%.1fs] WATCHDOG: the game has not gone round a frame for %d s. The last thing said: %s" % [
				float(Time.get_ticks_msec() - started_ms) / 1000.0, still / 1000, _last_said])
		elif still <= 5000:
			warned_at = 0


func _ready() -> void:
	layer = 200
	log_line("the game's scene is in; the loading cover is up (the world's parts have set themselves up)")
	_log_moved_ms = Time.get_ticks_msec()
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
	_face.draw.connect(func() -> void: draw_screen(_face, _font, _logo, _label.text, false, with_percent(_detail, int(round(_shown * 100.0)))))
	add_child(_face)
	# (The title has read the game in by now: its share is done.)
	_show(PART["read"])
	_explorer = get_node_or_null(explorer_path) as Node3D
	for p in scatter_paths:
		var n := get_node_or_null(p)
		if n != null and n.has_method(&"prefill_step"):
			_scatters.append(n)
	var world := get_node_or_null(world_path)
	_world_node = world
	log_line("scatters to plant: %s" % ", ".join(_scatters.map(func(n: Node) -> String: return String(n.name))))
	if world == null or not world.has_signal(&"pregen_finished") \
			or not (world.get(&"prewarm") == true or world.get(&"pregenerate") == true):
		_to_scatter()
		return
	world.connect(&"pregen_progress", _on_progress)
	world.connect(&"pregen_finished", _to_scatter)


func _on_progress(stage: String, done: int, total: int) -> void:
	if stage == "survey":
		_detail = SAYS["surveying"]
		_show(PART["survey"])
	elif total > 0:
		_detail = String(SAYS["building"]) % [done, total]
		# The terrain is most of the wait.
		_show(lerpf(PART["survey"], PART["build"], float(done) / float(total)))


func _to_scatter() -> void:
	if _phase != WORLD:
		return
	_phase = SCATTER
	_left = scatter_timeout
	_detail = SAYS["planting"]
	_show(PART["build"])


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
	alive()
	_face.queue_redraw()
	if VERBOSE:
		_log(delta)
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
			_show(lerpf(PART["build"], PART["plant"], planted))
			_detail = SAYS["planting_more"]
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
			# AND UNTIL THE CAVE'S WALLS ARE IN. They are made on a thread, most of
			# a minute the first time now that it goes 165 m down (kept on disk
			# after), and a mouth is a short walk from where the game starts: come
			# to before they were in, it was a hole with nothing in it.
			var cave := get_parent().get_node_or_null(^"Cave") if get_parent() != null else null
			if cave != null and cave.get(&"_thread") != null and not bool(cave.get(&"built")) and _cave_wait > 0.0:
				# (Said in the terminal too, the user: "add a verbose step to the world
				# loading language that says generating cave system".)
				if _cave_from < 0:
					_cave_from = Time.get_ticks_msec()
					log_line("generating cave system: its walls are being made (the first time only: they are kept on disk after)")
				_cave_wait -= delta
				_detail = SAYS["cave"]
				return
			if cave != null and not _cave_said:
				_cave_said = true
				if _cave_from >= 0:
					log_line("generating cave system: done, %.1f s" % (float(Time.get_ticks_msec() - _cave_from) / 1000.0))
				else:
					log_line("generating cave system: nothing to wait for (its walls were read from disk)")
			if (_warm_frames >= 12 and _quiet >= 10) or _left <= 0.0:
				_say("[loading] first times got over in %d frames, %.1f s" % [_warm_frames, warm_timeout - _left])
				_stage.queue_free()
				log_line("loaded: the cover fades (first-time draws took %d frames)" % _warm_frames)
				stop_watchdog()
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


func _log(delta: float) -> void:
	var now := Time.get_ticks_msec()
	var said := "%s  ·  %s" % [_label.text, with_percent(_detail, int(round(_shown * 100.0)))]
	if said != _log_said:
		# (Every change of the line on the screen; the counters too.)
		var key := "%s|%s" % [PHASE_NAMES[_phase], _detail.get_slice("  ", 0)]
		if key != _log_last_key:
			log_line("STAGE %s: %s" % [PHASE_NAMES[_phase], said])
			_log_last_key = key
		_log_said = said
		_log_moved_ms = now
	# (By the clock: a frame's delta is held short when frames are long.)
	if float(now) < _log_left:
		return
	_log_left = float(now) + LOG_EVERY * 1000.0
	var mem := float(OS.get_static_memory_usage()) / 1048576.0
	var vram := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0
	var line := "%s  ·  phase %s  ·  frame %.0f ms  ·  memory %.0f MB, video %.0f MB" % [said, PHASE_NAMES[_phase], delta * 1000.0, mem, vram]
	match _phase:
		WORLD:
			line += "  ·  " + _world_state()
		SCATTER:
			var parts: Array = []
			for sc in _scatters:
				parts.append("%s %d%%" % [sc.name, int(float(sc.call(&"prefill_ratio")) * 100.0) if sc.has_method(&"prefill_ratio") else -1])
			line += "  ·  planting: " + ", ".join(parts) + "  ·  %.0f s before it lifts anyway" % _left
		GROUND:
			line += "  ·  waiting for collision under the explorer at %s, %.1f s more" % [str(_explorer.global_position) if _explorer != null else "?", _left]
		WARM:
			line += "  ·  first-time draws built: %d, %d quiet frames, %d frames" % [Prewarm.built(), _quiet, _warm_frames]
	log_line(line)
	var still := float(now - _log_moved_ms) / 1000.0
	if still >= STUCK_AFTER and int(still) % int(STUCK_AFTER) == 0:
		log_line("WARNING: nothing on the loading screen has changed for %d s (phase %s). World: %s" % [int(still), PHASE_NAMES[_phase], _world_state()])


## What the island's builder is doing, for the log.
func _world_state() -> String:
	var w := _world_node
	if w == null:
		return "no world"
	var pg: Variant = w.get(&"_pg")
	var pending: Variant = w.get(&"_pending")
	return "world builder step %s (0 off, 1 start, 2 survey, 3 build, 4 done), %s chunks installed, %s building now, bake still reading from disk: %s, worker threads %d" % [
		str(pg), str(w.get(&"_pg_installed")), str((pending as Dictionary).size()) if pending is Dictionary else "?",
		str(w.get(&"_bake_loading")), OS.get_processor_count()]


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
