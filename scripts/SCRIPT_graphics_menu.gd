class_name GraphicsMenu
extends CanvasLayer

# THE GRAPHICS MENU: how far things are drawn, how much of them, which of the
# camera's effects are on, the ambient occlusion, how the cliffs are drawn and
# the far ground's short cuts. O or F10 (the GFX touch button) opens it. Two
# rows of presets head it, one for desktops and one for phones, six levels each
# (`PRESET_TABLE`); a preset is lit while everything it sets is as it sets it.
#
# Every distance is a multiple of what this machine was given at start-up, so
# 1.0x on a phone is the phone's own baseline and not the desktop's. Changes
# apply as the slider moves and are kept in user://graphics.cfg. A phone begins
# at MOBILE HIGH (`MOBILE_DEFAULT`), which is also what DEFAULTS returns it to.

const FILE := "user://graphics.cfg"

# key, label, kind ("slide" | "step" | "tick"), low, high, step, how it is shown
## The sizes a window can be set to.
const SIZES := [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160)]
## The heights the 3D view can be drawn at, whatever the size of the window or
## the screen it is shown on (0: the window's own).
const VIEW_HEIGHTS := [0, 360, 540, 720, 900, 1080, 1440, 2160]
const CAPS := [30, 60, 90, 120, 0]
## Rows per column: the display and the camera on the left, the world in the
## middle, and on the right the ambient occlusion, the cliffs and the far ground.
const PER_COLUMN := 19
const ROWS := [
	["window_mode", "Window", "step", 0.0, 2.0, 1.0, "WINDOWED,BORDERLESS,FULLSCREEN"],
	["window_size", "Window size (windowed)", "step", 0.0, 6.0, 1.0,
		"960 x 540,1280 x 720,1366 x 768,1600 x 900,1920 x 1080,2560 x 1440,3840 x 2160"],
	["view_height", "Viewport resolution", "step", 0.0, 7.0, 1.0, "NATIVE,360p,540p,720p,900p,1080p,1440p,2160p"],
	["render_scale", "Rendering scale", "slide", 0.25, 1.5, 0.05, "%"],
	# (The view drawn small is stretched soft: this puts its edges back, and its
	# textures are read a little finer. Nothing at 0. `SHADER_sharpen.gdshader`.)
	["upscale_sharpen", "Upscale sharpening", "slide", 0.0, 1.0, 0.05, "%"],
	["msaa", "Anti-aliasing (MSAA)", "step", 0.0, 2.0, 1.0, "OFF,2X,4X"],
	["fxaa", "Anti-aliasing (FXAA)", "tick"],
	["vsync", "V-sync", "tick"],
	["fps_cap", "Frame rate limit", "step", 0.0, 4.0, 1.0, "30,60,90,120,UNLIMITED"],
	["fov", "Field of view", "slide", 50.0, 110.0, 1.0, "deg"],
	["dof", "Depth of field", "tick"],
	["bloom", "Bloom", "tick"],
	["god_rays", "God rays", "tick"],
	["water_ssr", "Water reflections", "step", 0.0, 2.0, 1.0, "OFF,LOW,HIGH"],
	["water_ssr_res", "Water reflection resolution", "step", 0.0, 2.0, 1.0, "FULL,HALF,QUARTER"],
	["fps", "Show frame rate", "tick"],
	# (Everything the renderer will say about the frame: `_debug_text`. F3 too.)
	["debug", "Debug overlay", "tick"],
	["veg_distance", "Vegetation draw distance", "slide", 0.5, 2.0, 0.05, "x"],
	["lod_distance", "Vegetation LOD distance", "slide", 0.5, 2.0, 0.05, "x"],
	["impostor_distance", "Tree impostor distance", "slide", 0.5, 2.0, 0.05, "x"],
	["grass_distance", "Grass distance", "slide", 0.3, 2.0, 0.05, "x"],
	["grass_density", "Grass density", "slide", 0.2, 1.0, 0.05, "%"],
	# (The share of that density still drawn at the far end of the grass: it thins
	# with distance. Low, and the grass is a thick patch round the player.)
	["grass_far", "Grass density at distance", "slide", 0.0, 1.0, 0.05, "%"],
	# (How far out, as a share of the grass distance, it stays at its full density.)
	["grass_thick", "Thick grass out to", "slide", 0.1, 0.7, 0.05, "%"],
	["shadows", "Shadows", "tick"],
	["shadow_quality", "Shadow quality", "step", 0.0, 2.0, 1.0, "LOW,MEDIUM,HIGH"],
	["veg_shadows", "Vegetation shadows", "tick"],
	["terrain_near", "Fine ground near you", "slide", 0.0, 2.0, 1.0, "NONE,SOME,ALL"],
	["terrain_shadows", "Terrain casts shadows", "tick"],
	["plain", "Colour and normal only", "tick"],
	["ground_fx", "Ground effects", "step", 0.0, 2.0, 1.0, "OFF,SOME,ALL"],
	["terrain_detail", "Terrain detail distance", "slide", 0.5, 1.5, 0.05, "x"],
	["shadow_distance", "Shadow distance", "slide", 40.0, 400.0, 10.0, "m"],
	["clouds", "Cloud quality", "step", 0.0, 2.0, 1.0, "LOW,MEDIUM,HIGH"],
	# THE FAR GROUND'S SHORT CUTS (SHADERINC_ground_lay's normal_reach and
	# stochastic_reach, on the terrain and the cliffs): each a tick, and where from.
	["far_normals", "Far ground: no normal maps", "tick"],
	["far_single", "Far ground: no stochastic", "tick"],
	["normal_reach", "No normal maps past", "slide", 20.0, 400.0, 5.0, "m"],
	["stochastic_reach", "No stochastic past", "slide", 10.0, 400.0, 5.0, "m"],
	# HOW THE CLIFFS' ROCKS ARE DRAWN BY DISTANCE (SCRIPT_cliff_rocks.gd's `view`:
	# each "cliff_" row is the setting of that name without the prefix).
	["cliff_lod", "Cliff detail distance", "slide", 0.25, 4.0, 0.05, "x"],
	# (--- the third column ---)
	["cliff_far", "Cliffs merged past", "slide", 100.0, 2000.0, 25.0, "m"],
	["cliff_reach", "Cliffs drawn out to", "slide", 200.0, 6000.0, 50.0, "reach"],
	["cliff_shadow", "Cliff shadows out to", "slide", 0.0, 800.0, 10.0, "m"],
	["cliff_occlusion", "Cliffs behind ground culled", "tick"],
	# AMBIENT OCCLUSION over the whole frame (SCRIPT_ambient_occlusion.gd): each
	# "ao_" row is the setting of that name without the prefix.
	["ao_method", "Ambient occlusion", "step", 0.0, 3.0, 1.0, "OFF,FAST,SSAO,HBAO"],
	["ao_intensity", "AO intensity", "slide", 0.0, 4.0, 0.05, "%"],
	["ao_radius", "AO radius", "slide", 0.1, 5.0, 0.05, "m2"],
	["ao_radius_growth", "AO radius grows far off", "slide", 0.0, 0.15, 0.005, "pc"],
	["ao_power", "AO contrast", "slide", 0.25, 6.0, 0.05, "x"],
	["ao_bias", "AO bias", "slide", 0.0, 0.2, 0.005, "m2"],
	["ao_falloff", "AO depth falloff", "slide", 0.1, 4.0, 0.05, "x"],
	["ao_max_distance", "AO reaches", "slide", 20.0, 600.0, 5.0, "m"],
	["ao_floor_light", "AO darkest allowed", "slide", 0.0, 1.0, 0.05, "%"],
	["ao_samples", "AO samples (Fast, SSAO)", "slide", 2.0, 32.0, 1.0, "n"],
	["ao_directions", "HBAO directions", "slide", 2.0, 12.0, 1.0, "n"],
	["ao_steps", "HBAO steps", "slide", 2.0, 10.0, 1.0, "n"],
]
# THE PRESETS: six levels, and a row of them for each kind of machine. A level
# sets the multipliers, the ticks and the quality steps below and leaves the rest
# (the window, the frame limit, the field of view) alone. Each list runs
# VERY LOW, LOW, MEDIUM, HIGH, VERY HIGH, ULTRA.
#
# The two rows are not the same six a notch apart. A phone draws far more pixels
# than it has the graphics for and has little to spare for shadows and the
# passes over the whole frame, so its row drops the rendering scale first, keeps
# shadows short and cheap, and comes to depth of field, SSAO and MSAA only at the
# top; a desktop's keeps its full resolution from MEDIUM and spends on distance.
const LEVELS := ["VERY LOW", "LOW", "MEDIUM", "HIGH", "VERY HIGH", "ULTRA"]
const KINDS := ["DESKTOP", "MOBILE"]
const PRESET_TABLE := {
	# DESKTOPS. Re-tuned for the thick vegetation (twice the grass, four times the
	# bushes): the low levels shed grass and bushes first, MEDIUM is a 1080p card
	# of a few years ago at 60, and the top two spend on distance.
	"DESKTOP": {
		"render_scale": [0.6, 0.75, 0.9, 1.0, 1.0, 1.0],
		"upscale_sharpen": [0.5, 0.4, 0.25, 0.0, 0.0, 0.0],
		"msaa": [0.0, 0.0, 0.0, 1.0, 2.0, 2.0],
		"fxaa": [true, true, true, false, false, false],
		"veg_distance": [0.5, 0.7, 0.9, 1.15, 1.5, 2.0],
		"lod_distance": [0.5, 0.7, 0.9, 1.15, 1.5, 2.0],
		"impostor_distance": [0.6, 0.8, 1.0, 1.2, 1.6, 2.0],
		"grass_distance": [0.4, 0.6, 0.85, 1.1, 1.5, 2.0],
		# (Thick near the player at every level, now that it thins by fading: the
		# low levels save on how far it runs and how much is left far off.)
		"grass_density": [0.6, 0.75, 0.9, 1.0, 1.0, 1.0],
		"grass_far": [0.08, 0.1, 0.15, 0.2, 0.3, 0.4],
		"grass_thick": [0.3, 0.3, 0.25, 0.25, 0.3, 0.35],
		"terrain_detail": [0.5, 0.7, 1.0, 1.0, 1.25, 1.5],
		"shadows": [false, true, true, true, true, true],
		"shadow_quality": [0.0, 0.0, 1.0, 1.0, 2.0, 2.0],
		"shadow_distance": [60.0, 90.0, 150.0, 220.0, 320.0, 400.0],
		"veg_shadows": [false, false, true, true, true, true],
		"terrain_shadows": [false, false, true, true, true, true],
		"terrain_near": [0.0, 1.0, 2.0, 2.0, 2.0, 2.0],
		"plain": [true, true, false, false, false, false],
		"ground_fx": [0.0, 1.0, 2.0, 2.0, 2.0, 2.0],
		"clouds": [0.0, 0.0, 1.0, 1.0, 2.0, 2.0],
		"bloom": [false, true, true, true, true, true],
		"god_rays": [false, false, true, true, true, true],
		"water_ssr": [0.0, 0.0, 1.0, 1.0, 2.0, 2.0],
		"water_ssr_res": [2.0, 2.0, 1.0, 1.0, 0.0, 0.0],
		# (Off at every preset for now, the user's: "disable depth of field by
		# default for now". The tick is still there to turn it on.)
		"dof": [false, false, false, false, false, false],
		"ao_method": [0.0, 0.0, 1.0, 2.0, 3.0, 3.0],
		"ao_samples": [4.0, 6.0, 8.0, 10.0, 12.0, 16.0],
		"ao_max_distance": [60.0, 100.0, 160.0, 200.0, 260.0, 320.0],
		"far_normals": [true, true, true, true, true, false],
		"normal_reach": [40.0, 80.0, 140.0, 200.0, 300.0, 400.0],
		"far_single": [true, true, true, true, true, false],
		"stochastic_reach": [30.0, 60.0, 90.0, 140.0, 220.0, 400.0],
		"cliff_lod": [0.4, 0.6, 1.0, 1.3, 2.0, 3.0],
		"cliff_far": [250.0, 400.0, 600.0, 800.0, 1200.0, 2000.0],
		"cliff_reach": [1200.0, 2500.0, 6000.0, 6000.0, 6000.0, 6000.0],
		"cliff_shadow": [0.0, 80.0, 250.0, 300.0, 500.0, 800.0],
	},
	# PHONES. A phone's screen has more pixels than its graphics can fill and its
	# chip throttles when it runs hot, so the row is built round three rules.
	# PIXELS FIRST: the rendering scale is the one setting that buys the most, and
	# FXAA (one cheap pass) smooths what the scale roughens; MSAA only at the top.
	# NO PASSES OVER THE WHOLE FRAME until the top levels: depth of field, water
	# reflections and the dearer ambient occlusion each cost a screen of pixels.
	# DISTANCE BEFORE DENSITY: impostors and merged cliffs are nearly free, so the
	# far wood and the skyline stay while grass, bushes and shadows are trimmed.
	#
	# VERY LOW and LOW are for phones some years old; MEDIUM a mid-range phone of
	# today; HIGH IS THE DEFAULT (`MOBILE_DEFAULT`), for a flagship of the last
	# two or three years at a steady frame rate; VERY HIGH and ULTRA for this
	# year's best and for tablets with the graphics to match.
	"MOBILE": {
		"render_scale": [0.45, 0.55, 0.65, 0.75, 0.85, 1.0],
		# (Five readings a pixel of the screen: not at VERY LOW, which has none to spare.)
		"upscale_sharpen": [0.0, 0.5, 0.5, 0.4, 0.3, 0.0],
		"msaa": [0.0, 0.0, 0.0, 0.0, 0.0, 1.0],
		"fxaa": [false, false, true, true, true, true],
		# TRIANGLES AND DRAWS (the user: "we need to get draw calls and triangles WAY
		# down way way WAY down"), measured with tests/TIME_draws.gd: the fog wall
		# hides the distance, so everything hands over to its cheaper level nearer.
		"veg_distance": [0.45, 0.55, 0.7, 0.85, 1.0, 1.3],
		"lod_distance": [0.45, 0.55, 0.7, 0.85, 1.0, 1.3],
		"impostor_distance": [0.6, 0.7, 0.9, 1.1, 1.3, 1.6],
		# GRASS: A THICK PATCH ROUND THE PLAYER (the user: "really dense patch of
		# grass close to the player is better than farther grass or sparser grass
		# or grass popping in and out on mobile"). So it does not run far, it is
		# thick where it is, and it thins hard toward its edge.
		"grass_distance": [0.3, 0.35, 0.45, 0.55, 0.75, 1.1],
		"grass_density": [0.6, 0.75, 0.9, 1.0, 1.0, 1.0],
		"grass_far": [0.05, 0.05, 0.1, 0.12, 0.18, 0.25],
		"grass_thick": [0.4, 0.4, 0.35, 0.35, 0.3, 0.25],
		"terrain_detail": [0.5, 0.5, 0.6, 0.7, 0.85, 1.0],
		"shadows": [false, false, true, true, true, true],
		"shadow_quality": [0.0, 0.0, 0.0, 0.0, 1.0, 2.0],
		"shadow_distance": [40.0, 60.0, 80.0, 110.0, 160.0, 240.0],
		"veg_shadows": [false, false, false, true, true, true],
		# (The ground under the player drawn again into every split of the shadow
		# map was over a quarter of the frame's triangles: only at the top.)
		"terrain_shadows": [false, false, false, false, false, true],
		"terrain_near": [0.0, 0.0, 0.0, 0.0, 1.0, 2.0],
		"plain": [true, true, true, true, false, false],
		"ground_fx": [0.0, 0.0, 1.0, 1.0, 2.0, 2.0],
		# (The clouds are marched, 32 steps at LOW and 80 at MEDIUM, over a quarter
		# of the sky's pixels; the god rays are a pass over every pixel of 16 or more
		# readings of the depth. Neither at the default: both from VERY HIGH.)
		"clouds": [0.0, 0.0, 0.0, 0.0, 1.0, 2.0],
		"bloom": [false, false, true, true, true, true],
		"god_rays": [false, false, false, false, true, true],
		"water_ssr": [0.0, 0.0, 0.0, 0.0, 1.0, 1.0],
		"water_ssr_res": [2.0, 2.0, 2.0, 2.0, 2.0, 1.0],
		"dof": [false, false, false, false, false, false],
		# (None at HIGH, the default: a pass over every pixel, and the thick grass
		# round the player does its work there.)
		"ao_method": [0.0, 0.0, 0.0, 0.0, 1.0, 2.0],
		"ao_samples": [4.0, 4.0, 4.0, 6.0, 8.0, 12.0],
		"ao_max_distance": [40.0, 60.0, 80.0, 100.0, 160.0, 200.0],
		"far_normals": [true, true, true, true, true, true],
		"normal_reach": [30.0, 50.0, 70.0, 110.0, 180.0, 300.0],
		"far_single": [true, true, true, true, true, true],
		"stochastic_reach": [20.0, 35.0, 50.0, 80.0, 140.0, 220.0],
		"cliff_lod": [0.35, 0.45, 0.55, 0.7, 1.0, 1.5],
		"cliff_far": [150.0, 200.0, 250.0, 300.0, 500.0, 800.0],
		"cliff_reach": [800.0, 1500.0, 2500.0, 4000.0, 6000.0, 6000.0],
		"cliff_shadow": [0.0, 0.0, 0.0, 30.0, 150.0, 300.0],
	},
}
## The level of the MOBILE row a phone starts at, and DEFAULTS goes back to.
const MOBILE_DEFAULT := 3
## The settings file's version. A phone's file from before the presets were
## re-tuned (no version, or a lower one) is set aside for the new default.
const FILE_VERSION := 7


## What level `level` of `kind` sets: key -> value.
static func preset(kind: String, level: int) -> Dictionary:
	var out := {}
	var table: Dictionary = PRESET_TABLE[kind]
	for key in table:
		out[key] = (table[key] as Array)[level]
	return out


const COLUMNS := 3
const ROW_H := 43.0

const PANEL := Color(0.075, 0.085, 0.1, 0.93)
const EDGE := Color(1, 1, 1, 0.14)
const ACCENT := Color(0.56, 0.86, 1.0)
const INK := Color(0.93, 0.95, 0.97)

## True while the menu is up: the sword stands down.
static var menu_open := false

@export var flora_path: NodePath = ^"../Flora"
@export var enviro_path: NodePath = ^"../Enviro"
@export var world_path: NodePath = ^"../GaiaSphere"

var values := {}
var _defaults := {}
var _flora: Flora
var _enviro: Node
var _world: Node
var _terrain_lods := PackedFloat32Array()
var _view: Control
var _sharp: ColorRect
var _font: Font
var _drag := -1
var _was_captured := false
var _fps: Label
## The pad: which item it is on (the DESKTOP presets, the MOBILE ones, then the
## rows), which button along a row of presets (the last is DEFAULTS), whether a
## pad was there at the last drawing, and the frame the menu opened, whose press
## is not one in it too.
var _focus := 0
var _focus_button := 0
var _pad_was := false
var _opened_at := -1


func _ready() -> void:
	layer = 35
	menu_open = false
	_flora = get_node_or_null(flora_path) as Flora
	_enviro = get_node_or_null(enviro_path)
	_world = get_node_or_null(world_path)
	_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	if _world != null:
		_terrain_lods = (_world.get("lod_distances") as PackedFloat32Array).duplicate()
	_defaults = {"veg_distance": 1.0, "lod_distance": 1.0, "impostor_distance": 1.0, "grass_distance": 1.0,
		"grass_density": 1.0, "grass_far": 0.22, "grass_thick": 0.25, "terrain_detail": 1.0, "shadow_distance": 220.0, "render_scale": 1.0, "upscale_sharpen": 0.0,
		"clouds": 1.0, "veg_shadows": true, "terrain_shadows": true, "terrain_near": 2.0, "plain": false, "ground_fx": 2.0, "dof": false, "bloom": true, "god_rays": true, "water_ssr": 1.0, "water_ssr_res": 0.0, "fps": false, "debug": false,
		"shadows": true, "shadow_quality": 1.0,
		"window_mode": 0.0, "window_size": 4.0, "view_height": 0.0, "msaa": 0.0, "fxaa": false, "vsync": true, "fps_cap": 4.0, "fov": 75.0,
		"far_normals": true, "normal_reach": 140.0, "far_single": true, "stochastic_reach": 90.0}
	# The cliffs' and the ambient occlusion's, as those begin.
	var cliffs := get_node_or_null(^"../CliffRocks") as CliffRocks
	var view: Dictionary = cliffs.view if cliffs != null else {"lod": 1.0, "far": CliffRocks.FAR_AT,
			"reach": CliffRocks.ALL_REACH, "shadow": 250.0, "occlusion": true}
	for key in view:
		_defaults["cliff_" + String(key)] = view[key]
	for key in AmbientOcclusion.DEFAULTS:
		_defaults["ao_" + String(key)] = float(AmbientOcclusion.DEFAULTS[key])
	if _enviro != null:
		_defaults.merge(_enviro.call(&"graphics_now"), true)
	# The display and the camera, as this machine started.
	var win := get_window()
	_defaults["window_mode"] = 2.0 if win.mode == Window.MODE_FULLSCREEN or win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN \
			else (1.0 if win.borderless else 0.0)
	var nearest := 0
	for i in SIZES.size():
		if absi(SIZES[i].y - win.size.y) < absi(SIZES[nearest].y - win.size.y):
			nearest = i
	_defaults["window_size"] = float(nearest)
	_defaults["msaa"] = float(clampi(int(get_viewport().msaa_3d), 0, 2))
	_defaults["fxaa"] = get_viewport().screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA
	_defaults["vsync"] = DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	_defaults["fps_cap"] = float(maxi(CAPS.find(Engine.max_fps), 0)) if Engine.max_fps > 0 else 4.0
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_defaults["fov"] = cam.fov
	# A PHONE STARTS AT ITS OWN PRESET, and 60 frames a second at most (more only
	# heats it).
	var phone := OS.has_feature("mobile")
	if phone:
		_defaults.merge(preset("MOBILE", MOBILE_DEFAULT), true)
		_defaults["fps_cap"] = 1.0
	values = _defaults.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK and not (phone and int(cfg.get_value("meta", "version", 1)) < FILE_VERSION):
		for key in values:
			if cfg.has_section_key("graphics", key) and typeof(cfg.get_value("graphics", key)) == typeof(values[key]):
				values[key] = cfg.get_value("graphics", key)
	if not InputMap.has_action(&"wv_graphics"):
		InputMap.add_action(&"wv_graphics")
		for code in [KEY_O, KEY_F10]:
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(&"wv_graphics", key)
	# The sharpening, under everything flat.
	var under := CanvasLayer.new()
	under.layer = -20
	add_child(under)
	_sharp = ColorRect.new()
	_sharp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sharp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sharp_mat := ShaderMaterial.new()
	sharp_mat.shader = load("res://shaders/SHADER_sharpen.gdshader")
	_sharp.material = sharp_mat
	_sharp.visible = false
	under.add_child(_sharp)
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	_view.gui_input.connect(_on_gui_input)
	add_child(_view)
	_fps = Label.new()
	_fps.position = Vector2(14, 10)
	_fps.add_theme_font_override(&"font", _font)
	_fps.add_theme_font_size_override(&"font_size", 22)
	_fps.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	_fps.add_theme_constant_override(&"outline_size", 5)
	add_child(_fps)
	_debug = Label.new()
	_debug.position = Vector2(14, 40)
	_debug.add_theme_font_override(&"font", _font)
	_debug.add_theme_font_size_override(&"font_size", 18)
	_debug.add_theme_color_override(&"font_color", Color(0.75, 1.0, 0.8))
	_debug.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	_debug.add_theme_constant_override(&"outline_size", 5)
	_debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug.visible = false
	add_child(_debug)
	apply()


func _exit_tree() -> void:
	menu_open = false


func _process(_delta: float) -> void:
	_apply_view_height()          # (the window may have been dragged to another size)
	_apply_extra()                # (whatever of it had nothing to be set on yet)
	_fps.visible = bool(values["fps"])
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
	_debug_frame(_delta)
	if menu_open:
		_pad()


# ------------------------------------------------------------------ the debug overlay

var _debug: Label
var _debug_since := 0.0
var _debug_frames := 0
var _debug_worst := 0.0
var _debug_tally := {}


## THE DEBUG OVERLAY (the user: "give me a triangle count / draw calls / fps / etc
## full debug overlay option"): the tick in this menu, or F3. Rewritten twice a
## second, so it can be read; the frame times are of the frames since it last was.
func _debug_frame(dt: float) -> void:
	var on := bool(values.get("debug", false))
	if _debug.visible != on:
		_debug.visible = on
		_debug_since = 0.0
		_debug_frames = 0
		_debug_worst = 0.0
	if not on:
		return
	_debug_frames += 1
	_debug_since += dt
	_debug_worst = maxf(_debug_worst, dt)
	# (What the renderer drew is asked every frame and the most kept: a count
	# read on one frame in thirty can be the one frame nothing was uploaded.)
	for key: int in [RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME, RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME,
			RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME]:
		_debug_tally[key] = maxi(int(_debug_tally.get(key, 0)), int(RenderingServer.get_rendering_info(key)))
	if _debug_since < 0.5:
		return
	_debug.text = _debug_text(_debug_since / float(_debug_frames), _debug_worst)
	_debug_since = 0.0
	_debug_frames = 0
	_debug_worst = 0.0
	_debug_tally.clear()


static func _count(n: float) -> String:
	if n >= 1e6:
		return "%.2f M" % (n / 1e6)
	if n >= 1e4:
		return "%.1f k" % (n / 1e3)
	return str(int(n))


func _debug_text(mean: float, worst: float) -> String:
	var vp := get_viewport()
	var lines := PackedStringArray()
	lines.append("%d FPS   frame %.1f ms, worst %.1f ms" % [int(round(1.0 / maxf(mean, 1e-4))), mean * 1000.0, worst * 1000.0])
	lines.append("script %.1f ms   physics %.1f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	lines.append("triangles %s   draw calls %s   objects %s" % [
			_count(float(_debug_tally.get(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME, 0))),
			_count(float(_debug_tally.get(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME, 0))),
			_count(float(_debug_tally.get(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME, 0)))])
	# (This view's own, apart from the passes other viewports make: what is seen, and the shadow maps.)
	lines.append("  seen: %s tris, %s draws      shadows: %s tris, %s draws" % [
			_count(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))),
			_count(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))),
			_count(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))),
			_count(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))])
	var mb := 1.0 / 1048576.0
	lines.append("video %d MB (textures %d, buffers %d)   memory %d MB" % [
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) * mb),
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) * mb),
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) * mb),
			int(OS.get_static_memory_usage() * mb)])
	var size := vp.get_visible_rect().size
	var scale := vp.scaling_3d_scale
	lines.append("view %d x %d at %d%% = %d x %d   %s, %s" % [int(size.x), int(size.y), int(round(scale * 100.0)),
			int(size.x * scale), int(size.y * scale), RenderingServer.get_current_rendering_method(),
			RenderingServer.get_video_adapter_name()])
	lines.append("nodes %d   physics bodies %d   cores %d" % [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)), OS.get_processor_count()])
	var cam := vp.get_camera_3d()
	if cam != null:
		var at := cam.global_position
		lines.append("at %d, %d, %d   drawn out to %d m" % [int(at.x), int(at.y), int(at.z), int(cam.far)])
	if _enviro != null:
		lines.append("weather %s   hour %.1f" % [String(_enviro.get("weather")), float(_enviro.get("hour"))])
	return "\n".join(lines)


## Push every value to what it governs.
func apply() -> void:
	if _flora != null:
		_flora.apply_view(float(values["veg_distance"]), float(values["lod_distance"]), float(values["impostor_distance"]),
				float(values["grass_distance"]), float(values["grass_density"]), bool(values["veg_shadows"]), float(values["grass_far"]), float(values["grass_thick"]))
	if _enviro != null:
		_enviro.call(&"apply_graphics", values)
	_apply_display()
	_apply_view_height()
	if _world != null and not _terrain_lods.is_empty():
		var scaled := PackedFloat32Array()
		for d in _terrain_lods:
			scaled.append(d * float(values["terrain_detail"]))
		_world.set("lod_distances", scaled)
	if _world != null:
		_world.set("terrain_shadows", bool(values.get("terrain_shadows", true)))
		_world.set("near_allow", int(round(float(values.get("terrain_near", 2.0)))))
	RenderingServer.global_shader_parameter_set(&"plain_shading", 1.0 if bool(values.get("plain", false)) else 0.0)
	RenderingServer.global_shader_parameter_set(&"ground_fx", float(values.get("ground_fx", 2.0)))
	_apply_extra()


## THE REST: the far ground's short cuts (shader settings on the terrain's and
## the cliffs' materials), how the cliffs are drawn, and the ambient occlusion.
## Each is sent only when it has changed, and counted as sent only once what it
## is set on is there (the cliffs' material comes late), so this is asked again
## every frame and costs nothing when there is nothing to do.
var _sent := {}


func _apply_extra() -> void:
	var cliffs := get_node_or_null(^"../CliffRocks") as CliffRocks
	var ao := get_node_or_null(^"../AmbientOcclusion") as AmbientOcclusion
	var mats: Array = []
	if _world != null and _world.get(&"terrain_material") is ShaderMaterial:
		mats.append(_world.get(&"terrain_material"))
	var cliff_mat: Variant = cliffs.get("_material") if cliffs != null else null
	if cliff_mat is ShaderMaterial:
		mats.append(cliff_mat)
	# (0 is "never": the tick off.)
	var reaches := {
		"normal_reach": float(values["normal_reach"]) if bool(values["far_normals"]) else 0.0,
		"stochastic_reach": float(values["stochastic_reach"]) if bool(values["far_single"]) else 0.0,
	}
	for key in reaches:
		var mark := [reaches[key], mats.size()]
		if _sent.get(key) != mark and not mats.is_empty():
			for m: ShaderMaterial in mats:
				m.set_shader_parameter(key, reaches[key])
			# (Both there: done. Only the terrain's yet: sent again when the cliffs' comes.)
			_sent[key] = mark
	# SCREEN SPACE REFLECTION ON THE WATER (SHADER_water.gdshader): how many
	# steps its ray is walked in; none is off.
	if _sent.get("water_ssr") != values.get("water_ssr", 1.0):
		_sent["water_ssr"] = values.get("water_ssr", 1.0)
		var water := load("res://materials/MAT_water.tres") as ShaderMaterial
		if water != null:
			water.set_shader_parameter(&"ssr_steps", [0, 14, 28][clampi(int(round(float(_sent["water_ssr"]))), 0, 2)])
	if _sent.get("water_ssr_res") != values.get("water_ssr_res", 0.0):
		_sent["water_ssr_res"] = values.get("water_ssr_res", 0.0)
		var water_mat := load("res://materials/MAT_water.tres") as ShaderMaterial
		if water_mat != null:
			water_mat.set_shader_parameter(&"ssr_res", clampi(int(round(float(_sent["water_ssr_res"]))), 0, 2))
	for key in values:
		var name := String(key)
		if name.begins_with("cliff_") and cliffs != null and _sent.get(name) != values[key]:
			cliffs.set_view(name.substr(6), values[key])
			_sent[name] = values[key]
		elif name.begins_with("ao_") and ao != null and ao.is_node_ready() and _sent.get(name) != values[key]:
			ao.put(name.substr(3), float(values[key]))
			_sent[name] = values[key]


## THE VIEWPORT'S RESOLUTION: the 3D view drawn at a chosen number of lines
## (720p, 1080p ...) whatever the window or the screen is, and scaled to fit;
## the panels and the text over it stay at the window's own sharpness. "Rendering
## scale" multiplies it, for a size in between. Worked out again whenever the
## window changes size, since it is a share of that.
var _view_was := Vector3(-1, -1, -1)


func _apply_view_height() -> void:
	var vp := get_viewport()
	var lines := float(VIEW_HEIGHTS[clampi(int(round(float(values["view_height"]))), 0, VIEW_HEIGHTS.size() - 1)])
	var tall := float(get_window().size.y)
	var now := Vector3(lines, tall, float(values["render_scale"]) + 10.0 * float(values.get("upscale_sharpen", 0.0)))
	if now == _view_was:
		return
	_view_was = now
	var share := lines / maxf(tall, 1.0) if lines > 0.0 else 1.0
	vp.scaling_3d_scale = clampf(share * float(values["render_scale"]), 0.1, 2.0)
	_apply_sharpen()


## THE SHARPENING of a view drawn small (`SHADER_sharpen.gdshader`), and its
## textures read finer by half of how much smaller it is drawn. Off at 0.
func _apply_sharpen() -> void:
	if _sharp == null:
		return
	var vp := get_viewport()
	var amount := float(values.get("upscale_sharpen", 0.0))
	var scale := vp.scaling_3d_scale
	_sharp.visible = amount > 0.001
	vp.texture_mipmap_bias = clampf(0.5 * log(minf(scale, 1.0)) / log(2.0), -1.0, 0.0) if _sharp.visible else 0.0
	if _sharp.visible:
		var mat := _sharp.material as ShaderMaterial
		mat.set_shader_parameter(&"amount", amount)
		mat.set_shader_parameter(&"spread", clampf(1.0 / maxf(scale, 0.01), 1.0, 2.0))


## The window, the viewport and the camera. A phone has one window the size of
## its screen, so there only what is drawn inside it is touched.
var _window_was: Array[int] = [-1, -1]


func _apply_display() -> void:
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(int(round(float(values["msaa"]))), 0, 2)]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(values["fxaa"]) else Viewport.SCREEN_SPACE_AA_DISABLED
	Engine.max_fps = CAPS[clampi(int(round(float(values["fps_cap"]))), 0, CAPS.size() - 1)]
	var cam := vp.get_camera_3d()
	if cam != null:
		cam.fov = clampf(float(values["fov"]), 30.0, 120.0)
	if OS.has_feature("mobile") or DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(values["vsync"]) else DisplayServer.VSYNC_DISABLED)
	# Only when one of them has moved: resizing the window on every slider tick
	# would fight the player's own dragging of it.
	var mode := clampi(int(round(float(values["window_mode"]))), 0, 2)
	var size_i := clampi(int(round(float(values["window_size"]))), 0, SIZES.size() - 1)
	if _window_was == [mode, size_i]:
		return
	var first: bool = _window_was[0] < 0
	_window_was = [mode, size_i]
	if first and values["window_mode"] == _defaults["window_mode"] and values["window_size"] == _defaults["window_size"]:
		return            # as the window already is: leave it exactly so
	var win := get_window()
	if mode == 2:
		win.mode = Window.MODE_FULLSCREEN
		return
	win.mode = Window.MODE_WINDOWED
	win.borderless = mode == 1
	var screen := DisplayServer.screen_get_usable_rect(win.current_screen)
	var want := Vector2i(mini(SIZES[size_i].x, screen.size.x), mini(SIZES[size_i].y, screen.size.y))
	win.size = want
	win.position = screen.position + (screen.size - want) / 2


func _save() -> void:
	# Only what has been chosen: a value still as this machine began is left out, so
	# that the title's panel (which has no island to ask) does not write its own
	# guesses over what the game would begin with.
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	for key in values:
		if cfg.has_section_key("graphics", key) or values[key] != _defaults.get(key):
			cfg.set_value("graphics", key, values[key])
	cfg.set_value("meta", "version", FILE_VERSION)
	cfg.save(FILE)


func set_open(open: bool) -> void:
	if open == menu_open:
		return
	menu_open = open
	_opened_at = Engine.get_process_frames()
	_view.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	if open:
		for other_name in ["EnvironmentMenu", "OptionsMenu", "MapMenu", "CrtMenu"]:
			var other := get_node_or_null("../" + other_name)
			if other != null and other.has_method(&"set_open"):
				other.call(&"set_open", false)
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_drag = -1
		_save()
		if _was_captured and not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_view.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F3:
		values["debug"] = not bool(values.get("debug", false))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"wv_graphics"):
		set_open(not menu_open)
		get_viewport().set_input_as_handled()
	elif menu_open and event.is_action_pressed(&"ui_cancel") and not (event is InputEventJoypadButton):
		# (The pad's B is the pad's own, below: in the title's OPTIONS it is the title's.)
		set_open(false)
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ layout

func _k() -> float:
	return UiFit.scale(_view.size)


func _panel_rect() -> Rect2:
	var k := _k()
	var size := Vector2(1860.0, 222.0 + ROW_H * float(PER_COLUMN)) * k
	return Rect2((_view.size - size) * 0.5, size)


func _row_rect(i: int) -> Rect2:
	var k := _k()
	var p := _panel_rect()
	var w := (p.size.x - 68.0 * k - 40.0 * k * float(COLUMNS - 1)) / float(COLUMNS)
	return Rect2(p.position + Vector2(34.0 * k + (w + 40.0 * k) * float(i / PER_COLUMN), (196.0 + ROW_H * float(i % PER_COLUMN)) * k),
			Vector2(w, ROW_H * k))


## Where a row's slider runs, or its tick box sits.
func _control_rect(i: int) -> Rect2:
	var k := _k()
	var r := _row_rect(i)
	if ROWS[i][2] == "tick":
		return Rect2(Vector2(r.end.x - 122.0 * k, r.position.y + 8.0 * k), Vector2(56.0, 30.0) * k)
	return Rect2(Vector2(r.position.x + 262.0 * k, r.position.y + 8.0 * k), Vector2(196.0, 30.0) * k)


## The presets: a row for each kind of machine, six levels across, with the
## kind's name before it and DEFAULTS standing at the end of both.
func _preset_rect(kind: int, level: int) -> Rect2:
	var k := _k()
	var p := _panel_rect()
	var left := 34.0 * k + 130.0 * k
	var w := (p.size.x - 68.0 * k - 130.0 * k - 190.0 * k - 10.0 * k * float(LEVELS.size() - 1)) / float(LEVELS.size())
	return Rect2(p.position + Vector2(left + (w + 10.0 * k) * float(level), (76.0 + 50.0 * float(kind)) * k), Vector2(w, 42.0 * k))


func _defaults_rect() -> Rect2:
	var k := _k()
	var p := _panel_rect()
	return Rect2(Vector2(p.end.x - 34.0 * k - 176.0 * k, p.position.y + 76.0 * k), Vector2(176.0, 92.0) * k)


# ------------------------------------------------------------------ input

func _slide(i: int, x: float) -> void:
	var row: Array = ROWS[i]
	var track := _control_rect(i)
	var t := clampf((x - track.position.x) / track.size.x, 0.0, 1.0)
	_slide_to(i, lerpf(float(row[3]), float(row[4]), t))


## A slider (or a choice) set to a value, snapped to its step: the mouse's drag
## and the pad both.
func _slide_to(i: int, v: float) -> void:
	var row: Array = ROWS[i]
	v = clampf(snappedf(v, float(row[5])), float(row[3]), float(row[4]))
	if v != float(values[row[0]]):
		values[row[0]] = v
		apply()
	_view.queue_redraw()


func _flip(i: int) -> void:
	values[ROWS[i][0]] = not bool(values[ROWS[i][0]])
	apply()
	_view.queue_redraw()


func _reset() -> void:
	values = _defaults.duplicate()
	apply()
	_view.queue_redraw()


func _pick_preset(kind: int, level: int) -> void:
	values.merge(preset(KINDS[kind], level), true)
	apply()
	_view.queue_redraw()


func _on_gui_input(event: InputEvent) -> void:
	if not menu_open:
		return
	if event is InputEventMouseMotion:
		if _drag >= 0:
			_slide(_drag, (event as InputEventMouseMotion).position.x)
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mb.pressed:
		_drag = -1
		return
	if _defaults_rect().has_point(mb.position):
		_reset()
		return
	for kind in KINDS.size():
		for level in LEVELS.size():
			if _preset_rect(kind, level).has_point(mb.position):
				_pick_preset(kind, level)
				return
	for i in ROWS.size():
		if not _row_rect(i).has_point(mb.position):
			continue
		if ROWS[i][2] == "tick":
			_flip(i)
		elif _control_rect(i).grow(14.0 * _k()).has_point(mb.position):
			_drag = i
			_slide(i, mb.position.x)
		return
	if not _panel_rect().has_point(mb.position):
		set_open(false)


## THE PAD: up and down go through the two rows of presets and then the rows,
## a column at a time; on the presets left and right pick a button (DEFAULTS is
## the last of both rows) and A presses it; on a row left and right flip a tick
## or move a slider or a choice a notch, and A flips the tick, moves the slider
## up a notch or the choice on to the next (round to the first after the last).
## LB and RB go to the column beside; B shuts the menu. In the title's OPTIONS
## the title has B, LB and RB itself.
func _pad() -> void:
	if PadNav.present() != _pad_was:
		_pad_was = PadNav.present()
		_view.queue_redraw()
	if Engine.get_process_frames() == _opened_at:
		return
	var titled := TitleMenu.menu_open
	if PadNav.back() and not titled:
		set_open(false)
		return
	var count := KINDS.size() + ROWS.size()
	var move := PadNav.step()
	if move.y != 0:
		_focus = posmod(_focus + move.y, count)
		_view.queue_redraw()
	var page := 0 if titled else PadNav.page()
	if page != 0 and _focus >= KINDS.size():
		_focus = KINDS.size() + clampi(_focus - KINDS.size() + page * PER_COLUMN, 0, ROWS.size() - 1)
		_view.queue_redraw()
	if _focus < KINDS.size():
		if move.x != 0:
			_focus_button = clampi(_focus_button + move.x, 0, LEVELS.size())
			_view.queue_redraw()
		elif PadNav.accept():
			if _focus_button >= LEVELS.size():
				_reset()
			else:
				_pick_preset(_focus, _focus_button)
		return
	var i := _focus - KINDS.size()
	if move.x != 0:
		_nudge(i, move.x)
	elif PadNav.accept():
		_nudge(i, 1, true)


## A row moved one notch: a tick flipped, a choice to the one beside, a slider by
## a twentieth of its run (or by its own step, if that is more).
func _nudge(i: int, way: int, round_again := false) -> void:
	var row: Array = ROWS[i]
	if row[2] == "tick":
		_flip(i)
		return
	var notch := float(row[5])
	if row[2] == "slide":
		notch = maxf(notch, snappedf((float(row[4]) - float(row[3])) / 20.0, notch))
	var v := float(values[row[0]]) + notch * float(way)
	if round_again and row[2] == "step" and v > float(row[4]) + notch * 0.5:
		v = float(row[3])
	_slide_to(i, v)


func _focus_rect() -> Rect2:
	var k := _k()
	if _focus < KINDS.size():
		# (Just outside the button, so as not to be taken for a preset that is lit.)
		return (_defaults_rect() if _focus_button >= LEVELS.size() else _preset_rect(_focus, _focus_button)).grow(4.0 * k)
	return _row_rect(_focus - KINDS.size()).grow_individual(12.0 * k, 0.0, 12.0 * k, 0.0)


# ------------------------------------------------------------------ drawing

func _box(r: Rect2, fill: Color, radius: float, edge := Color(0, 0, 0, 0), width := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(radius * _k()))
	sb.corner_detail = 10
	sb.anti_aliasing = true
	if width > 0.0:
		sb.set_border_width_all(maxi(1, int(round(width * _k()))))
		sb.border_color = edge
	_view.draw_style_box(sb, r)


func _label(at: Vector2, text: String, px: float, color: Color, align := 0) -> void:
	var fs := int(px * _k())
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_view.draw_string(_font, at - Vector2(w * 0.5 * float(align), 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


func _shown(row: Array) -> String:
	var v := float(values[row[0]])
	match String(row[6]):
		"x":
			return "%.2fx" % v
		"%":
			return "%d%%" % int(round(v * 100.0))
		"m":
			return "%d m" % int(round(v))
		"deg":
			return "%d deg" % int(round(v))
		"n":
			return "%d" % int(round(v))
		"m2":
			return "%.2f m" % v
		"pc":
			return "%.1f%%" % (v * 100.0)
		"reach":
			return "ALWAYS" if v >= CliffRocks.ALL_REACH else "%d m" % int(v)
	var names := String(row[6]).split(",")
	return names[clampi(int(round(v)), 0, names.size() - 1)]


func _draw_view() -> void:
	if not menu_open:
		return
	var k := _k()
	_view.draw_rect(Rect2(Vector2.ZERO, _view.size), Color(0.0, 0.01, 0.02, 0.5))
	var p := _panel_rect()
	_box(p.grow(10.0 * k), Color(0, 0, 0, 0.22), 34.0)
	_box(p, PANEL, 26.0, EDGE, 1.5)
	_label(p.position + Vector2(34.0, 52.0) * k, "GRAPHICS", 26.0, Color(INK.r, INK.g, INK.b, 0.92))
	_label(Vector2(p.end.x - 34.0 * k, p.position.y + 50.0 * k), "O or F10 to close", 19.0, Color(INK.r, INK.g, INK.b, 0.45), 2)
	for kind in KINDS.size():
		var first := _preset_rect(kind, 0)
		_label(Vector2(p.position.x + 34.0 * k, first.position.y + 28.0 * k), KINDS[kind], 19.0, Color(INK.r, INK.g, INK.b, 0.6))
		for level in LEVELS.size():
			var b := _preset_rect(kind, level)
			# (Lit when everything it sets is as it sets it.)
			var on := true
			var want := preset(KINDS[kind], level)
			for key in want:
				if typeof(values[key]) == TYPE_BOOL:
					on = on and bool(values[key]) == bool(want[key])
				else:
					on = on and is_equal_approx(float(values[key]), float(want[key]))
			_box(b, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.28) if on else Color(1, 1, 1, 0.07), 12.0,
					ACCENT if on else EDGE, 1.5)
			_label(Vector2(b.get_center().x, b.position.y + 28.0 * k), LEVELS[level], 19.0, INK, 1)
	var db := _defaults_rect()
	_box(db, Color(1, 1, 1, 0.07), 12.0, EDGE, 1.5)
	_label(Vector2(db.get_center().x, db.get_center().y + 7.0 * k), "DEFAULTS", 19.0, INK, 1)
	for i in ROWS.size():
		var row: Array = ROWS[i]
		var r := _row_rect(i)
		if i % PER_COLUMN > 0:
			_view.draw_rect(Rect2(r.position, Vector2(r.size.x, maxf(1.0, k))), Color(1, 1, 1, 0.06))
		_label(r.position + Vector2(0.0, 31.0 * k), row[1], 19.0, Color(INK.r, INK.g, INK.b, 0.88))
		var c := _control_rect(i)
		if row[2] == "tick":
			var on := bool(values[row[0]])
			_box(c, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85) if on else Color(1, 1, 1, 0.1), 15.0, EDGE, 1.5)
			var knob := Vector2(c.end.x - 15.0 * k if on else c.position.x + 15.0 * k, c.get_center().y)
			_view.draw_circle(knob, 11.0 * k, Color(0.04, 0.05, 0.06) if on else Color(INK.r, INK.g, INK.b, 0.8))
			_label(Vector2(r.end.x, r.position.y + 31.0 * k), "ON" if on else "OFF", 18.0, Color(INK.r, INK.g, INK.b, 0.7), 2)
			continue
		var t := inverse_lerp(float(row[3]), float(row[4]), float(values[row[0]]))
		var track := Rect2(Vector2(c.position.x, c.get_center().y - 3.0 * k), Vector2(c.size.x, 6.0 * k))
		_box(track, Color(1, 1, 1, 0.12), 3.0)
		_box(Rect2(track.position, Vector2(track.size.x * t, track.size.y)), ACCENT, 3.0)
		_view.draw_circle(Vector2(track.position.x + track.size.x * t, c.get_center().y), 11.0 * k, INK)
		_label(Vector2(r.end.x, r.position.y + 31.0 * k), _shown(row), 18.0, Color(INK.r, INK.g, INK.b, 0.8), 2)
	# (Where the pad is, only while there is a pad.)
	if PadNav.present():
		_box(_focus_rect(), Color(0, 0, 0, 0), 12.0, ACCENT, 2.0)
