class_name Enviro
extends Node3D

# THE SKY AND THE WEATHER, IN ONE PLACE: time of day, the sun and the moon and the
# one shadowed light they share, the atmosphere, volumetric clouds, fog, rain,
# lightning, god rays, wind and wetness. It owns the WorldEnvironment and the
# DirectionalLight3D, and every lit shader in the project reads what it publishes
# as global shader parameters (`enviro_*`), so the island, the water and the cloud
# sea all answer to the same light.
#
#   enviro.hour = 21.5                  # jump to a time
#   enviro.set_weather("storm", 20.0)   # blend to a preset over 20 seconds
#
# Keys while playing: T / G time forward / back, F1-F7 the weather presets.

signal weather_changed(name: String)
## A bolt of lightning has come down (SCRIPT_wildfire.gd may light the wood by it).
signal bolt_struck

const WEATHERS := {
	# coverage and density shape the clouds; fog is metres^-1; rain 0..1;
	# dim is how much direct light the cloud takes away; bolts per minute.
	#
	# THE ISLAND IS ALWAYS UNDER CLOUD AND IN FOG (the user: "can we also go for a
	# silent hill like performance hack with more distant fog, and it always at
	# least 80% cloudy? even thicker fog and clouds during rain / storms"). No
	# weather's coverage is under 0.8, and each has a SIGHT: how far the eye sees
	# before the fog has taken everything, metres. The air near the player is
	# clear, the fog a wall further off (`_apply`), and nothing past it is drawn.
	"clear":    {"coverage": 0.80, "density": 0.034, "fog": 0.00012, "mist": 0.0015, "wind": 0.25, "rain": 0.0, "dim": 0.08, "bolts": 0.0, "sight": 700.0, "snow": 0.0},
	"cloudy":   {"coverage": 0.84, "density": 0.040, "fog": 0.00022, "mist": 0.003, "wind": 0.40, "rain": 0.0, "dim": 0.3, "bolts": 0.0, "sight": 600.0, "snow": 0.0},
	"overcast": {"coverage": 0.90, "density": 0.052, "fog": 0.00045, "mist": 0.006, "wind": 0.50, "rain": 0.0, "dim": 0.70, "bolts": 0.0, "sight": 480.0, "snow": 0.0},
	"foggy":    {"coverage": 0.86, "density": 0.044, "fog": 0.0042, "mist": 0.03, "wind": 0.15, "rain": 0.0, "dim": 0.5, "bolts": 0.0, "sight": 160.0, "snow": 0.0},
	"rain":     {"coverage": 0.97, "density": 0.070, "fog": 0.0011, "mist": 0.012, "wind": 1.05, "rain": 0.6, "dim": 0.84, "bolts": 0.0, "sight": 240.0, "snow": 0.0},
	# The island as it is meant to be seen: broken cloud that lets a low sun through,
	# fog thick enough to carry its shafts.
	"golden_fog": {"coverage": 0.82, "density": 0.07, "fog": 0.0019, "mist": 0.035, "wind": 0.38, "rain": 0.0, "dim": 0.1, "bolts": 0.0, "sight": 360.0, "snow": 0.0},
	# (SNOW: not a weather the island comes to by itself, `WEATHER_NEXT` has no
	# way into it; the console's and the environment panel's. It is what lays
	# SHADERINC_snow.gdshaderinc's snow on the ground and the rocks.)
	"snow":     {"coverage": 0.96, "density": 0.060, "fog": 0.0014, "mist": 0.012, "wind": 0.6, "rain": 0.0, "dim": 0.75, "bolts": 0.0, "sight": 220.0, "snow": 1.0},
	"storm":    {"coverage": 1.00, "density": 0.092, "fog": 0.0016, "mist": 0.012, "wind": 1.9, "rain": 1.0, "dim": 0.94, "bolts": 7.0, "sight": 160.0, "snow": 0.0},
}
const WEATHER_KEYS := ["golden_fog", "clear", "cloudy", "overcast", "foggy", "rain", "storm", "snow"]

## Hour of the day, 0-24.
@export_range(0.0, 24.0) var hour := 8.5
## Whether time passes on its own. Off: the island is held at the hour above.
@export var advance := true
## Real minutes for one full day.
@export var day_minutes := 36.0
## Weather changes by itself every so often (the keys still set it by hand).
@export var auto_weather := true
## Real minutes a spell of weather lasts: shortest and longest.
@export var weather_minutes := Vector2(2.5, 6.0)
## Tilt of the sun's path from overhead, degrees.
@export var latitude := 38.0
## Where the moon is in its month: 0 new, 0.5 full.
@export_range(0.0, 1.0) var moon_phase := 0.42
@export var weather := "clear"
## 0 low, 1 medium, 2 high: cloud march steps, god-ray samples, shadow reach.
@export_range(0, 2) var quality := 1
## Cold, slightly drained colour: the look of the place. 0 turns the grade off.
@export_range(0.0, 1.0) var spooky := 0.5
## Share of the screen's resolution the 3D world is drawn at on a phone.
@export_range(0.25, 1.0) var mobile_render_scale := 0.5
## The film grade (a 3D colour lookup table built in _grade_lut): 0 off, 1 full.
@export_range(0.0, 1.0) var cinematic_grade := 0.85
## THE SKY'S SHARE OF CLOUD, LOCKED (the user: "make cloud cover locked at 50%,
## so there are nice big billowy clouds with lots of coverage"): whatever the
## weather, half the sky is cloud, in big separate heaps with blue between. The
## weather still sets how thick they are, the fog, the wind, the rain and how
## dim the day is. Under 0: not locked, each weather's own coverage.
@export var cloud_lock := 0.5
## Which of LOOKS the grade is.
@export var grade_look := 0
## How bright the night's own light is, as a multiple of a dark, starlit night.
@export_range(0.0, 20.0) var night_ambient := 5.5
@export var god_rays := true
## The camera: depth of field, the eye adjusting to light and dark, and the lens
## pass (grade, vignette, fringing, grain). Each can be turned off.
@export var depth_of_field := false
@export var eye_adaptation := true
@export var lens_effects := true
## Film grain over the picture (under the CRT), 0 none; SHADER_lens's `grain`.
## Off (the user: "kill film grain"); its slider gone from the panel.
@export_range(0.0, 0.3) var film_grain := 0.0
## Black bars for a 2.39:1 cinema frame.
@export var letterbox := false
## The anamorphic lens flare on the sun (0 turns it off).
@export_range(0.0, 2.0) var flare_strength := 0.85
## The ball of glow on the sun, and the rainbow ring round it (0 turns each off).
@export_range(0.0, 2.0) var flare_glow := 1.0
@export_range(0.0, 2.0) var flare_halo := 1.0
## THE FOG WALL. Every weather's sight (WEATHERS) times this; where the fog
## begins, as a share of the sight; how late it comes on between there and the
## sight (1 evenly, more and the near ground stays clearer); and whether what is
## past the sight is drawn at all (the camera's far plane is brought in to it:
## that is the saving, the far ground, cliffs and trees are never sent).
@export_range(0.25, 4.0) var fog_sight := 1.0
@export_range(0.0, 0.5) var fog_begin := 0.07
@export_range(0.5, 3.0) var fog_curve := 1.35
@export var fog_cull := true
## How far the fog turns gold when the sun is low (0 leaves it grey).
@export_range(0.0, 1.0) var fog_warmth := 0.8

var sun_dir := Vector3.UP
var moon_dir := Vector3.DOWN
## The light the world is lit by right now (sun or moon), and its colour x energy.
var light_dir := Vector3.UP
var light_color := Color.WHITE
var fog_color := Color(0.4, 0.45, 0.5)
var wetness := 0.0
## How deep the snow lies, 0..1: it builds while it snows and melts after.
var snow_cover := 0.0
## True while the camera is under water (SCRIPT_underwater_view.gd sets it).
var submerged := false
## True only once the eye itself is well under: the whole picture is water.
var sunk := false
## 0 in the air, 1 sunk, and a little under a second between them: what the
## sun's flare and rays fade by (the user: "make sure that sun flare only cuts
## out after player is fully submerged, and fades in and out").
var _sunk_fade := 0.0

var _env: Environment
var _sky_mat: ShaderMaterial
var _light: DirectionalLight3D
var _cam_attr: CameraAttributesPractical
var _lens_mat: ShaderMaterial
var _graded := -1.0
var _graded_look := -1
var _flash_light: DirectionalLight3D
var _rays: MeshInstance3D
var _rays_mat: ShaderMaterial
var _rain: GPUParticles3D
var _now := {}            # the blended weather values in force
var _from := {}
var _to := {}
var _blend := 1.0
var _blend_seconds := 1.0
var _wind_drift := Vector3.ZERO
## THE FRONT: where the line between the cloud that was and the cloud that is
## coming has got to, 0 (far upwind) to 1 (far downwind, the whole sky changed);
## which way it travels; and what the cloud ahead of it is.
const FRONT_FROM := 36000.0
const FRONT_WIDE := 9000.0
var _front := 1.0
var _front_dir := Vector2(1, 0)
var _front_was := 0.4
var _wind_time := 0.0
var _flash := 0.0
var _bolt_wait := 4.0
var _rng := RandomNumberGenerator.new()
var _weather_left := 150.0
# What may follow what, so the sky changes the way weather does: it clouds over
# before it rains, and clears by stages.
const WEATHER_NEXT := {
	"clear": ["cloudy", "cloudy", "golden_fog"],
	"golden_fog": ["clear", "cloudy", "foggy"],
	"cloudy": ["clear", "golden_fog", "overcast", "overcast"],
	"overcast": ["cloudy", "rain", "rain", "foggy"],
	"foggy": ["golden_fog", "overcast", "cloudy"],
	"rain": ["overcast", "storm", "cloudy"],
	"storm": ["rain", "overcast"],
	"snow": ["overcast", "cloudy"],
}


## HOW FAR UNDER THE GROUND THE EYE IS, 0 (out under the sky) to 1 (deep in the
## cave: no light of the sky's at all). SCRIPT_cave.gd sets it (the user:
## "deeper you go the darker it is ... i want the player to have to use the
## flashlight"); the sky's light on everything, the sun's and the fog's own
## glow go down by it.
static var gloom := 0.0
## UNDER ROCK, NO SUN (0: open sky, 1: the roof is over the eye; SCRIPT_cave.gd's).
## Apart from `gloom`, which fades by depth: the sky's glow may still be had a
## way in, but the sun's light, if let in at all, shines through the rock where
## its shadow map ends and leaves hard shadows standing still on the walls (the
## user: "weird shadows in caves ... the shadows were static").
static var buried := 0.0


func _ready() -> void:
	if OS.has_feature("mobile"):
		quality = 0
		# Phones draw the 3D world at half resolution each way (a quarter of the pixels)
		# and scale it up; the controls and text over it stay sharp.
		get_viewport().scaling_3d_scale = mobile_render_scale
	_rng.seed = 152
	_to = WEATHERS.get(weather, WEATHERS["clear"]).duplicate()
	_from = _to.duplicate()
	_now = _to.duplicate()
	_front_was = float(_to["coverage"])
	_build_environment()
	_build_light()
	_build_rays()
	_build_rain()
	_apply(0.0)


# ------------------------------------------------------------------ the API

## How hard it is raining now, 0 (dry) to 1 (a storm's rain); and how much of a
## THUNDERSTORM it is, 0 to 1 (by its lightning).
func rain_now() -> float:
	return clampf(float(_now.get("rain", 0.0)), 0.0, 1.0)


func storm_now() -> float:
	return clampf(float(_now.get("bolts", 0.0)) / 7.0, 0.0, 1.0)


func set_weather(to: String, seconds := 12.0) -> void:
	if not WEATHERS.has(to):
		push_warning("enviro: no weather called '%s'" % to)
		return
	weather = to
	# The cloud comes in as a front (SHADER_enviro_sky): what the sky had is what
	# is ahead of the line, and the line starts far upwind.
	_front_was = _front_cover()
	_front = 0.0
	var blows := wind_vector()
	if Vector2(blows.x, blows.z).length() > 0.001:
		_front_dir = -Vector2(blows.x, blows.z).normalized()
	_from = _now.duplicate()
	_to = WEATHERS[to].duplicate()
	_blend = 0.0
	_blend_seconds = maxf(seconds, 0.01)
	weather_changed.emit(to)
	_weather_left = _rng.randf_range(weather_minutes.x, weather_minutes.y) * 60.0


## What the cloud overhead is now (the weather before, the weather coming, and
## how far over the front has got).
func _front_cover() -> float:
	if cloud_lock >= 0.0:
		return cloud_lock
	if _to.is_empty():
		return float(_now.get("coverage", 0.4))
	var at := lerpf(-FRONT_FROM, FRONT_FROM, _front)
	return lerpf(float(_to["coverage"]), _front_was, smoothstep(-FRONT_WIDE, FRONT_WIDE, -at))


## How foggy it is, 0 (clear air) to 1 (the thickest preset).
func fog_amount() -> float:
	return clampf(float(_now["fog"]) / 0.0042, 0.0, 1.0)


## 0 at night, 1 in full day.
func daylight() -> float:
	return smoothstep(-0.08, 0.22, sun_dir.y)


## The wind right now, gusts included: its direction times its strength (a breeze
## is about 0.3, a gale about 2). The direction backs and veers a little.
func wind_vector() -> Vector3:
	return Vector3(0.8, 0.0, 0.6).rotated(Vector3.UP, _veer) * wind_strength


## The wind's strength right now.
var wind_strength := 0.3
var _veer := 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_T:
			hour = fposmod(hour + 0.5, 24.0)
		elif k == KEY_G:
			hour = fposmod(hour - 0.5, 24.0)
		elif k >= KEY_F1 and k <= KEY_F7 and not event.echo:
			# The number keys are the hotbar's (SCRIPT_inventory.gd).
			set_weather(WEATHER_KEYS[k - KEY_F1], 8.0)


# ------------------------------------------------------------------ the graphics menu

## The environment panel has moved `spooky`, `cinematic_grade` or `letterbox`:
## the ones that are set up once rather than read every frame. (The grade is a
## lookup table worked out in script, so it is only rebuilt when it has moved.)
func apply_look() -> void:
	if _env == null:
		return
	_env.adjustment_saturation = lerpf(1.0, 0.94, spooky)
	if absf(cinematic_grade - _graded) > 0.001 or grade_look != _graded_look:
		_graded = cinematic_grade
		_graded_look = grade_look
		_env.adjustment_color_correction = _grade_lut(cinematic_grade, grade_look) if cinematic_grade > 0.0 else null
	if _lens_mat != null:
		_lens_mat.set_shader_parameter("letterbox_aspect", 2.39 if letterbox else 0.0)
		_lens_mat.set_shader_parameter("grain", film_grain)


## What the menu starts from: the state this machine was given at start-up.
## Whether the sun and moon cast shadows at all (the graphics menu's switch).
var shadows := true
var _shadow_fine := -1


func graphics_now() -> Dictionary:
	return {
		"dof": _cam_attr != null and _cam_attr.dof_blur_far_enabled,
		"bloom": _env != null and _env.glow_enabled,
		"god_rays": god_rays,
		"shadow_distance": _light.directional_shadow_max_distance if _light != null else 200.0,
		"clouds": float(quality),
		"shadows": shadows,
		"shadow_quality": float(quality),
		"render_scale": get_viewport().scaling_3d_scale,
	}


func apply_graphics(g: Dictionary) -> void:
	if _cam_attr != null:
		var dof := bool(g.get("dof", false))
		_cam_attr.dof_blur_far_enabled = dof
		_cam_attr.dof_blur_near_enabled = dof
		if dof:
			_cam_attr.dof_blur_far_distance = 160.0
			_cam_attr.dof_blur_far_transition = 500.0
			_cam_attr.dof_blur_near_distance = 0.55
			_cam_attr.dof_blur_near_transition = 0.5
			_cam_attr.dof_blur_amount = 0.04
	if _env != null:
		_env.glow_enabled = bool(g.get("bloom", true))
	god_rays = bool(g.get("god_rays", true))
	if _rays != null:
		_rays.visible = god_rays
	shadows = bool(g.get("shadows", true))
	# How finely the sun's shadows are drawn: the size of the map they are drawn
	# into, how many bands of distance share it, and how soft their edges are.
	var fine := clampi(int(round(float(g.get("shadow_quality", 1.0)))), 0, 2)
	if fine != _shadow_fine:
		_shadow_fine = fine
		RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][fine], false)
		RenderingServer.directional_soft_shadow_filter_set_quality(
				[RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][fine])
		if _light != null:
			_light.directional_shadow_mode = (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if fine == 0
					else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
			_light.directional_shadow_blend_splits = fine > 0
	if _light != null:
		_light.directional_shadow_max_distance = float(g.get("shadow_distance", 220.0))
	if _sky_mat != null:
		var q := clampi(int(round(float(g.get("clouds", 1.0)))), 0, 2)
		_sky_mat.set_shader_parameter("cloud_steps", [32, 80, 112][q])
		_sky_mat.set_shader_parameter("cloud_light_steps", [3, 5, 6][q])
	get_viewport().scaling_3d_scale = clampf(float(g.get("render_scale", 1.0)), 0.25, 1.5)


# ------------------------------------------------------------------ building

func _build_environment() -> void:
	var shape := NoiseTexture3D.new()
	shape.width = 64
	shape.height = 64
	shape.depth = 64
	shape.seamless = true
	shape.seamless_blend_skirt = 0.3
	var n3 := FastNoiseLite.new()
	n3.noise_type = FastNoiseLite.TYPE_CELLULAR
	n3.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	n3.frequency = 0.05
	n3.fractal_octaves = 3
	n3.seed = 7
	shape.noise = n3
	shape.invert = true
	var weather_map := NoiseTexture2D.new()
	weather_map.width = 256
	weather_map.height = 256
	weather_map.seamless = true
	var n2 := FastNoiseLite.new()
	n2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n2.frequency = 0.012
	n2.fractal_octaves = 4
	n2.seed = 21
	weather_map.noise = n2

	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/SHADER_enviro_sky.gdshader")
	_sky_mat.set_shader_parameter("cloud_shape", shape)
	_sky_mat.set_shader_parameter("cloud_weather", weather_map)
	_sky_mat.set_shader_parameter("cloud_steps", [32, 80, 112][quality])
	_sky_mat.set_shader_parameter("cloud_light_steps", [3, 5, 6][quality])
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# NO REFLECTIONS FROM THE SKY'S CUBEMAP. The sky changes every frame (clouds
	# drift, the sun moves), so that cubemap was being rebuilt continuously, a face
	# and a mip at a time, and anything mirror-smooth showed the half-built steps:
	# the water flickered light and dark from frame to frame on a phone. The water
	# works its reflection of the sky out for itself from the colours below, which
	# is steady and far cheaper.
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# AgX: bright, saturated light (a low sun, the beam on the sword) rolls off to
	# white the way film does instead of clipping to a flat colour. It comes out
	# flat, and the grade below puts the contrast back.
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_white = 8.0
	_env.tonemap_exposure = 1.15
	# Bloom: what is brighter than white (the sun's disc and glare, glitter on the
	# water, the beam on the sword) spreads into a glow.
	_env.glow_enabled = true
	_env.glow_intensity = 0.6
	_env.glow_strength = 1.15
	_env.glow_bloom = 0.06
	_env.glow_hdr_threshold = 1.0
	_env.glow_hdr_scale = 2.0
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for level in 7:
		_env.set_glow_level(level, [0.0, 0.6, 1.0, 1.0, 0.8, 0.5, 0.0][level] if quality > 0
				else [0.0, 0.8, 1.0, 0.0, 0.0, 0.0, 0.0][level])
	_env.fog_enabled = true
	# (Its one colour, the colour the sky's low band is veiled to in
	# SHADER_enviro_sky: what fades into the fog fades into the sky behind it.)
	_env.fog_aerial_perspective = 0.0
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_sky_affect = 0.0
	# The pooled mist lies below the island's rim, on the cloud sea, not over the wall.
	_env.fog_height = -30.0
	_env.adjustment_enabled = true
	_env.adjustment_saturation = lerpf(1.0, 0.94, spooky)
	_env.adjustment_contrast = 1.0
	if cinematic_grade > 0.0:
		_env.adjustment_color_correction = _grade_lut(cinematic_grade, grade_look)
		_graded = cinematic_grade
		_graded_look = grade_look
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	# THE CAMERA. The far distance goes soft, and so does whatever is right against
	# the lens; the exposure drifts toward what is in view, so walking out of the
	# trees into the sun dazzles and then settles, and the deep wood opens up.
	var cam := CameraAttributesPractical.new()
	_cam_attr = cam
	if depth_of_field and quality > 0:
		cam.dof_blur_far_enabled = true
		cam.dof_blur_far_distance = 160.0
		cam.dof_blur_far_transition = 500.0
		cam.dof_blur_near_enabled = true
		cam.dof_blur_near_distance = 0.55
		cam.dof_blur_near_transition = 0.5
		cam.dof_blur_amount = 0.04
	# Not on a phone: the exposure chasing glitter on the water reads as flicker.
	if eye_adaptation and quality > 0:
		cam.auto_exposure_enabled = true
		cam.auto_exposure_scale = 0.38
		cam.auto_exposure_speed = 0.7
		cam.auto_exposure_min_sensitivity = 60.0
		cam.auto_exposure_max_sensitivity = 800.0
	we.camera_attributes = cam
	if lens_effects:
		var layer := CanvasLayer.new()
		layer.name = "Lens"
		layer.layer = 5
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lens := ShaderMaterial.new()
		lens.shader = load("res://shaders/SHADER_lens.gdshader")
		lens.set_shader_parameter("letterbox_aspect", 2.39 if letterbox else 0.0)
		lens.set_shader_parameter("grain", film_grain)
		_lens_mat = lens
		if quality == 0:
			lens.set_shader_parameter("fringe", 0.0)
		rect.material = lens
		layer.add_child(rect)
		add_child(layer)
	add_child(we)


## THE GRADES (the user: "make me a new cinematic LUT for this game ... or like a
## bunch with image samples"): each a recipe for one lookup table, `_grade_lut`
## the kitchen. What a recipe can ask for:
##
##   olive, thin   greens pulled toward olive, and thinned (a game's foliage is
##                 the green of a screen; a film's is nearer moss)
##   teal, deep    blues turned toward teal, and darkened
##   warm          warm hues (fire, torchlight, sand) made fuller
##   curve         how much of a print's S-curve
##   bleach        silver left in the print: harder, drained
##   shadow, high  the split tone: what is added to the darks and to the lights
##   sat           colour in the darks, the middle and at the top
##   black, gain   the print's black (never quite black) and its white
const LOOKS := [
	{"name": "COLD PRINT", "olive": 0.2, "thin": 0.24, "teal": 0.13, "deep": 0.06, "warm": 0.12, "curve": 0.55, "bleach": 0.22,
		"shadow": Vector3(-0.03, 0.01, 0.028), "high": Vector3(0.036, 0.016, -0.03), "sat": Vector3(0.7, 1.04, 0.72),
		"black": Vector3(0.012, 0.02, 0.024), "gain": Vector3(1.0, 1.0, 1.0)},
	{"name": "DUSK FILM", "olive": 0.0, "thin": 0.0, "teal": 0.0, "deep": 0.0, "warm": 0.0, "curve": 0.55, "bleach": 0.0,
		"shadow": Vector3(-0.022, 0.012, 0.03), "high": Vector3(0.035, 0.012, -0.03), "sat": Vector3(0.82, 1.14, 0.92),
		"black": Vector3(0.012, 0.012, 0.012), "gain": Vector3(0.982, 0.982, 0.982)},
	{"name": "BLEACH BYPASS", "olive": 0.1, "thin": 0.3, "teal": 0.05, "deep": 0.1, "warm": 0.0, "curve": 0.7, "bleach": 0.6,
		"shadow": Vector3(-0.008, 0.0, 0.012), "high": Vector3(0.008, 0.004, -0.008), "sat": Vector3(0.4, 0.62, 0.45),
		"black": Vector3(0.006, 0.008, 0.01), "gain": Vector3(1.0, 1.0, 1.0)},
	{"name": "TEAL AND AMBER", "olive": 0.3, "thin": 0.1, "teal": 0.3, "deep": 0.12, "warm": 0.35, "curve": 0.6, "bleach": 0.08,
		"shadow": Vector3(-0.05, 0.012, 0.04), "high": Vector3(0.06, 0.022, -0.05), "sat": Vector3(0.9, 1.16, 0.85),
		"black": Vector3(0.004, 0.014, 0.018), "gain": Vector3(1.0, 0.99, 0.97)},
	{"name": "FADED SEVENTIES", "olive": 0.34, "thin": 0.12, "teal": 0.1, "deep": 0.0, "warm": 0.18, "curve": 0.2, "bleach": 0.0,
		"shadow": Vector3(0.02, 0.014, -0.012), "high": Vector3(0.03, 0.02, -0.04), "sat": Vector3(0.75, 0.86, 0.7),
		"black": Vector3(0.062, 0.056, 0.044), "gain": Vector3(0.95, 0.93, 0.86)},
	{"name": "FOG AND ASH", "olive": 0.15, "thin": 0.5, "teal": 0.1, "deep": 0.0, "warm": 0.1, "curve": 0.3, "bleach": 0.15,
		"shadow": Vector3(-0.01, 0.006, 0.004), "high": Vector3(0.012, 0.012, 0.0), "sat": Vector3(0.45, 0.6, 0.5),
		"black": Vector3(0.04, 0.046, 0.044), "gain": Vector3(0.94, 0.95, 0.93)},
	{"name": "NIGHT VISION NOIR", "olive": 0.0, "thin": 0.6, "teal": 0.0, "deep": 0.2, "warm": 0.0, "curve": 0.85, "bleach": 0.35,
		"shadow": Vector3(-0.012, 0.0, 0.018), "high": Vector3(0.004, 0.004, 0.0), "sat": Vector3(0.1, 0.18, 0.1),
		"black": Vector3(0.004, 0.008, 0.014), "gain": Vector3(0.97, 0.99, 1.0)},
	{"name": "CROSS PROCESS", "olive": -0.12, "thin": 0.0, "teal": 0.22, "deep": 0.0, "warm": 0.1, "curve": 0.65, "bleach": 0.1,
		"shadow": Vector3(-0.03, 0.036, 0.0), "high": Vector3(0.04, 0.03, -0.07), "sat": Vector3(0.9, 1.2, 0.9),
		"black": Vector3(0.0, 0.026, 0.012), "gain": Vector3(1.0, 1.0, 0.9)},
	{"name": "GOLDEN STOCK", "olive": 0.26, "thin": 0.0, "teal": 0.0, "deep": 0.05, "warm": 0.3, "curve": 0.45, "bleach": 0.0,
		"shadow": Vector3(0.008, 0.0, -0.004), "high": Vector3(0.05, 0.026, -0.04), "sat": Vector3(0.9, 1.12, 0.9),
		"black": Vector3(0.02, 0.014, 0.008), "gain": Vector3(1.0, 0.97, 0.9)},
]


## THE GRADE, as a lookup table: every colour the picture can hold, mapped to the
## colour it should be, by the recipe `which` of LOOKS.
func _grade_lut(amount: float, which: int = 0) -> Texture3D:
	var look: Dictionary = LOOKS[clampi(which, 0, LOOKS.size() - 1)]
	var olive: float = look["olive"]
	var thin: float = look["thin"]
	var teal: float = look["teal"]
	var deep: float = look["deep"]
	var warmer: float = look["warm"]
	var curve: float = look["curve"]
	var bleach: float = look["bleach"]
	var to_shadow: Vector3 = look["shadow"]
	var to_high: Vector3 = look["high"]
	var sats: Vector3 = look["sat"]
	var black: Vector3 = look["black"]
	var gain: Vector3 = look["gain"]
	var n := 32
	var grey := Vector3(0.2126, 0.7152, 0.0722)
	var slices: Array[Image] = []
	for b in n:
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		for g in n:
			for r in n:
				var c := Vector3(r, g, b) / float(n - 1)
				var lum := c.dot(grey)
				# What hue it is, and how much of one it is at all.
				var chroma := maxf(c.x, maxf(c.y, c.z)) - minf(c.x, minf(c.y, c.z))
				var hue := Color(c.x, c.y, c.z).h
				var coloured := smoothstep(0.02, 0.2, chroma)
				var green := _near_hue(hue, 0.30, 0.16) * coloured
				var blue := _near_hue(hue, 0.60, 0.13) * coloured
				var warm := _near_hue(hue, 0.07, 0.11) * coloured
				var s := c
				# greens to olive: some of the green given to red, and thinned
				s += Vector3(chroma * olive, -chroma * olive * 0.35, -chroma * olive * 0.15) * green
				s = Vector3(lum, lum, lum).lerp(s, 1.0 - thin * green)
				# blues to teal, and down
				s += Vector3(-chroma * teal * 0.4, chroma * teal, -chroma * teal * 0.55) * blue
				s *= 1.0 - deep * blue
				# warmths fuller
				s = Vector3(lum, lum, lum).lerp(s, 1.0 + warmer * warm)
				# the curve, per channel
				s = Vector3(_film(s.x, curve), _film(s.y, curve), _film(s.z, curve))
				# the bleach: the picture laid over its own grey
				var l1 := s.dot(grey)
				s = s.lerp(Vector3(_overlay(s.x, l1), _overlay(s.y, l1), _overlay(s.z, l1)), bleach)
				# the split
				var shadow := 1.0 - smoothstep(0.0, 0.42, lum)
				var high := smoothstep(0.5, 1.0, lum)
				s += to_shadow * shadow + to_high * high
				# colour: in the darks, in the middle, at the top
				var l2 := s.dot(grey)
				var sat := lerpf(sats.x, sats.y, smoothstep(0.03, 0.45, lum)) * lerpf(1.0, sats.z / maxf(sats.y, 0.01), smoothstep(0.72, 1.0, lum))
				s = Vector3(l2, l2, l2).lerp(s, sat)
				# the print's black and white
				s = black + s * (gain - black)
				s = c.lerp(s, amount)
				img.set_pixel(r, g, Color(clampf(s.x, 0.0, 1.0), clampf(s.y, 0.0, 1.0), clampf(s.z, 0.0, 1.0)))
		slices.append(img)
	var lut := ImageTexture3D.new()
	lut.create(Image.FORMAT_RGB8, n, n, n, false, slices)
	return lut


## How near `hue` (0..1, round) is to `to`: 1 on it, 0 `wide` away.
static func _near_hue(hue: float, to: float, wide: float) -> float:
	var d := absf(fposmod(hue - to + 0.5, 1.0) - 0.5)
	return 1.0 - smoothstep(0.0, wide, d)


static func _overlay(x: float, over: float) -> float:
	return 2.0 * x * over if x < 0.5 else 1.0 - 2.0 * (1.0 - x) * (1.0 - over)


static func _film(x: float, much: float = 0.55) -> float:
	# a toe that holds the blacks down, a shoulder that eases the whites in
	x = clampf(x, 0.0, 1.0)
	var t := x * x * (3.0 - 2.0 * x)
	return lerpf(x, t, much)


## A LOW LIGHT'S SHADOWS (the user's video, "weird shadow masking issues"): with
## the sun a few degrees over the horizon its light skims the ground, and every
## slight slope of the terrain turned away from it took a shadow of its own, its
## edge the stair of the terrain's triangles, jumping as the shadow map's detail
## changed with distance: big jagged shadows over open flat sand, falling toward
## the sun (where nothing stands to cast them). So as the light comes down to
## the horizon, the ground is let off shadowing itself: the shadow's offset
## along the surface grows (what is barely turned away is no longer counted in
## shadow) and the shadows themselves fade somewhat, which is how a low sun
## through the air looks anyway. High in the sky, nothing changes.
## (`low_light_fix` off puts it back as it was, for comparing.)
static var low_light_fix := true
const LOW_LIGHT := Vector2(0.06, 0.3)        # the light's height (sin of it) where it is all / none


func _low_light_shadows(height: float) -> void:
	var low := 1.0 - smoothstep(LOW_LIGHT.x, LOW_LIGHT.y, height) if low_light_fix else 0.0
	_light.shadow_normal_bias = lerpf(1.6, 4.5, low)
	_light.shadow_bias = lerpf(0.06, 0.16, low)
	_light.shadow_opacity = lerpf(1.0, 0.6, low)


func _build_light() -> void:
	_light = DirectionalLight3D.new()
	_light.name = "DirectionalLight3D"
	_light.shadow_enabled = true
	_light.directional_shadow_mode = (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 0
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	_light.directional_shadow_max_distance = [120.0, 220.0, 320.0][quality]
	_light.directional_shadow_blend_splits = quality > 0
	_light.shadow_bias = 0.06
	_light.shadow_normal_bias = 1.6
	_light.shadow_blur = 1.2
	add_child(_light)
	# Lightning: a second, unshadowed light that is dark except for the flash.
	_flash_light = DirectionalLight3D.new()
	_flash_light.name = "Lightning"
	_flash_light.light_color = Color(0.75, 0.82, 1.0)
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	_flash_light.rotation_degrees = Vector3(-65.0, 40.0, 0.0)
	add_child(_flash_light)


func _build_rays() -> void:
	_rays_mat = ShaderMaterial.new()
	_rays_mat.shader = load("res://shaders/SHADER_god_rays.gdshader")
	_rays_mat.render_priority = 100
	_rays_mat.set_shader_parameter("samples", [16, 32, 48][quality])
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_rays = MeshInstance3D.new()
	_rays.name = "GodRays"
	_rays.mesh = quad
	_rays.material_override = _rays_mat
	_rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rays.extra_cull_margin = 16384.0
	_rays.visible = god_rays
	add_child(_rays)


func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = [4000, 9000, 14000][quality]
	_rain.lifetime = 0.9
	_rain.preprocess = 0.9
	_rain.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	_rain.local_coords = false
	_rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 0.5, 22)
	pm.direction = Vector3(0.12, -1, 0.08)
	pm.spread = 2.0
	pm.initial_velocity_min = 24.0
	pm.initial_velocity_max = 30.0
	pm.gravity = Vector3(0, -6, 0)
	_rain.process_material = pm
	var streak := QuadMesh.new()
	streak.size = Vector2(0.009, 0.42)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# No billboard in the material: the particles themselves turn to face the camera
	# with their length along the way they are falling, so driven rain slants.
	sm.albedo_color = Color(0.75, 0.8, 0.85, 0.14)
	# Drops right in front of the lens fade out: up close they are bars, not rain.
	sm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	sm.distance_fade_min_distance = 1.5
	sm.distance_fade_max_distance = 5.0
	streak.material = sm
	_rain.draw_pass_1 = streak
	_rain.emitting = false
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)


# ------------------------------------------------------------------ each frame

func _process(dt: float) -> void:
	_sunk_fade = move_toward(_sunk_fade, 1.0 if sunk else 0.0, dt / 0.8)
	var hitch_from := Hitch.now()
	_frame_job(dt)
	Hitch.add(&"Enviro", hitch_from)


func _frame_job(dt: float) -> void:
	if auto_weather and advance:
		_weather_left -= dt
		if _weather_left <= 0.0:
			var next: Array = WEATHER_NEXT.get(weather, ["cloudy"])
			set_weather(next[_rng.randi() % next.size()], 150.0)
	if advance and day_minutes > 0.0:
		hour = fposmod(hour + dt * 24.0 / (day_minutes * 60.0), 24.0)
	if _front < 1.0:
		# (The line crosses the whole sky in the time the weather takes to turn; a
		# change asked for at once still takes a few seconds to come over.)
		_front = minf(1.0, _front + dt / maxf(_blend_seconds, 6.0))
	if _blend < 1.0:
		_blend = minf(1.0, _blend + dt / _blend_seconds)
		var k := smoothstep(0.0, 1.0, _blend)
		for key in _to:
			_now[key] = lerpf(float(_from[key]), float(_to[key]), k)
	_apply(dt)


func _apply(dt: float) -> void:
	# (The cloud OVERHEAD: the light goes when the front gets here, not before.)
	var coverage := _front_cover()
	var dim := float(_now["dim"])
	var rain := float(_now["rain"])
	# GUSTS. The weather sets the wind's mean; it blows in gusts and lulls round
	# that, and the harder it blows the gustier it is: a breeze is steady, a gale
	# slams and slackens. Everything that answers to wind reads this one number
	# (the trees and bushes and grass, the waves and their foam, the rain's slant,
	# the clouds, the fog banks, the pollen).
	var mean := float(_now["wind"])
	var gusty := smoothstep(0.5, 1.6, mean)
	var gt := Time.get_ticks_msec() * 0.001
	# (Long gusts and slow veering even in a storm: it heaves, it does not jitter.)
	var gust := sin(gt * 0.27) * 0.55 + sin(gt * 0.61 + 1.7) * 0.33 + sin(gt * 1.2 + 0.4) * 0.12
	wind_strength = maxf(0.02, mean * (1.0 + gust * lerpf(0.12, 0.32, gusty)))
	_veer = sin(gt * 0.09) * lerpf(0.1, 0.3, gusty)
	var wind := wind_strength

	# Where the sun and moon are.
	var ang := hour / 24.0 * TAU - PI * 0.5
	var tilt := deg_to_rad(latitude)
	sun_dir = Vector3(cos(ang), sin(ang) * cos(tilt), sin(ang) * sin(tilt)).normalized()
	var mang := ang + PI + (moon_phase - 0.5) * TAU
	moon_dir = Vector3(cos(mang), sin(mang) * cos(tilt * 0.8), -sin(mang) * sin(tilt * 0.8)).normalized()

	var day := daylight()
	var dusk := exp(-pow(sun_dir.y / 0.16, 2.0))
	var sun_tint := Color(1.0, 0.62, 0.3).lerp(Color(1.0, 0.95, 0.86), smoothstep(0.02, 0.42, sun_dir.y))
	# A low sun is the strong, warm one: this is where the contrast comes from.
	var sun_energy := smoothstep(-0.03, 0.1, sun_dir.y) * lerpf(3.4, 2.0, smoothstep(0.1, 0.5, sun_dir.y))
	var moon_tint := Color(0.55, 0.68, 1.0)
	var moon_lit := 1.0 - absf(moon_phase - 0.5) * 2.0
	var moon_energy := smoothstep(-0.02, 0.16, moon_dir.y) * (1.0 - day) * (0.4 + 0.55 * moon_lit)

	# One shadowed light, the sun's by day and the moon's by night, and THE HAND-
	# OVER IS SLOW AND GOES THROUGH DARK: as the sun comes up toward the horizon
	# the moonlight dies away to nothing (over the sun's last sixth of a turn of
	# height under it), only then is the light the sun's, and the sunlight comes
	# up from nothing in its turn; the same backwards at dusk. So the light's
	# direction changes while there is no light to see it by, and neither its
	# strength nor its colour ever steps. (It used to go to whichever was the
	# stronger, with a dip a moment wide: a blink.)
	var direct := 1.0 - dim
	moon_energy *= 1.0 - smoothstep(-0.17, -0.05, sun_dir.y)
	sun_energy *= smoothstep(-0.05, 0.1, sun_dir.y)
	var use_sun := sun_dir.y > -0.05
	light_dir = sun_dir if use_sun else moon_dir
	var energy := (sun_energy if use_sun else moon_energy) * (0.12 + 0.88 * direct)
	var tint := sun_tint if use_sun else moon_tint
	light_color = Color(tint.r * energy, tint.g * energy, tint.b * energy)
	_light.light_color = tint
	_light.light_energy = energy * (1.0 - maxf(gloom, buried))
	if light_dir.y > 0.02:
		_light.global_basis = Basis.looking_at(-light_dir, Vector3.UP)
	# (Nor any shadows from a sun that is not lighting anything: under the ground
	# the whole cave was drawn again into its shadow maps.)
	_light.shadow_enabled = _light.light_energy > 0.02 and shadows
	_low_light_shadows(light_dir.y)

	# Sky colours: night, day, and grey as the cloud closes in.
	var zenith := Color(0.004, 0.007, 0.018).lerp(Color(0.09, 0.24, 0.62), day)
	var horizon := Color(0.016, 0.024, 0.045).lerp(Color(0.52, 0.66, 0.82), day)
	horizon = horizon.lerp(Color(0.75, 0.42, 0.24), dusk * 0.45 * direct)
	var grey := (zenith.r + zenith.g + zenith.b) / 3.0 * 1.6 + 0.006
	var overcast := smoothstep(0.55, 1.0, coverage)
	zenith = zenith.lerp(Color(grey, grey * 1.02, grey * 1.06), overcast * 0.85)
	var hgrey := (horizon.r + horizon.g + horizon.b) / 3.0
	horizon = horizon.lerp(Color(hgrey, hgrey * 1.02, hgrey * 1.05), overcast * 0.8)
	# Under a closed sky the horizon is no brighter than the cloud above it.
	horizon = horizon.lerp(zenith * 1.5, overcast * 0.65)
	# ... and the whole sky behind the cloud is as dark as the cloud: thick cloud
	# takes the light out of all of it.
	var overcast_dim := lerpf(1.0, 0.6, overcast * dim)
	zenith *= overcast_dim
	horizon *= overcast_dim
	# The look: a cold green-grey cast over whatever the hour gives.
	var cast := Color(0.84, 0.98, 1.0).lerp(Color.WHITE, 1.0 - spooky)
	zenith *= cast
	horizon *= cast

	var ambient := horizon.lerp(zenith, 0.45)
	# Light from the whole sky is nearer white than the blue overhead.
	var ambient_grey := (ambient.r + ambient.g + ambient.b) / 3.0
	ambient = ambient.lerp(Color(ambient_grey, ambient_grey, ambient_grey), 0.55)
	var ambient_energy := lerpf(0.75, 1.9, day) * lerpf(1.0, 1.2, overcast)
	# UNDER THE GROUND THE SKY'S LIGHT DOES NOT REACH (`gloom`, SCRIPT_cave.gd's).
	ambient_energy *= 1.0 - gloom
	fog_color = horizon.lerp(ambient, 0.35)
	fog_color += Color(tint.r, tint.g, tint.b) * energy * (0.05 + 0.06 * dusk)
	# Golden hour: the air itself goes gold. Fog keeps its brightness and takes the
	# low sun's colour, more the lower the sun and the more of it gets through.
	var gold := clampf(dusk * direct * fog_warmth, 0.0, 1.0)
	var fog_lum := (fog_color.r + fog_color.g + fog_color.b) / 3.0
	fog_color = fog_color.lerp(Color(1.0, 0.68, 0.36) * fog_lum * 1.5, gold)

	_env.ambient_light_color = ambient + Color(0.03, 0.045, 0.075) * night_ambient * (1.0 - day) + Color(0.012, 0.016, 0.02) + Color(0.7, 0.75, 1.0) * _flash * 0.6
	_env.ambient_light_energy = ambient_energy
	_env.fog_light_color = fog_color * (1.0 - gloom)
	# Fog is a layer on the ground: seen from high above, the island shows through it.
	var cam_y := 0.0
	var view_cam := get_viewport().get_camera_3d()
	if view_cam != null:
		cam_y = view_cam.global_position.y
	# THE FOG WALL: clear air round the player, then fog coming on with distance
	# until, at the weather's sight, it is all there is. From high over the island
	# it opens out (the island is seen whole from the air), and under the ground
	# it is the cave's own dark that closes the view.
	var aloft := smoothstep(70.0, 420.0, cam_y)
	var sight := float(_now.get("sight", 600.0)) * fog_sight * lerpf(1.0, 16.0, aloft)
	_env.fog_density = lerpf(1.0, 0.5, aloft)
	_env.fog_depth_begin = sight * fog_begin
	_env.fog_depth_end = sight
	_env.fog_depth_curve = fog_curve
	_env.fog_height_density = float(_now["mist"])
	_env.fog_sun_scatter = 0.0
	# NOTHING PAST THE WALL IS DRAWN. (The camera's own far plane is kept, and
	# given back when the fog opens past it.)
	if view_cam != null:
		if not view_cam.has_meta(&"far_own"):
			view_cam.set_meta(&"far_own", view_cam.far)
		var own := float(view_cam.get_meta(&"far_own"))
		view_cam.far = minf(own, maxf(sight * 1.02, 60.0)) if fog_cull else own
	# (Nor is the sky mirrored in wet rock down there.)
	_env.background_energy_multiplier = 1.0 - gloom

	# Lightning.
	var bolts := float(_now["bolts"])
	if bolts > 0.0 and dt > 0.0:
		_bolt_wait -= dt
		if _bolt_wait <= 0.0:
			_flash = _rng.randf_range(0.6, 1.0)
			bolt_struck.emit()
			_bolt_wait = _rng.randf_range(0.4, 2.0) * 60.0 / bolts
	_flash = maxf(0.0, _flash - dt * 3.5) if dt > 0.0 else _flash
	var flicker := _flash * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.09))
	_flash_light.light_energy = flicker * 3.0

	# Wind and wet.
	# The sway's clock: quicker in a wind, but only so far. A storm at twice the
	# wind does not sway twice as fast; it would only look frantic.
	_wind_time += dt * (0.6 + minf(wind, 0.75) + 0.12 * maxf(wind - 0.75, 0.0))
	_wind_drift += wind_vector() * dt * 22.0
	wetness = move_toward(wetness, clampf(rain * 1.5, 0.0, 1.0), dt * (0.08 if rain > 0.01 else 0.02))
	var snowing := float(_now.get("snow", 0.0))
	snow_cover = move_toward(snow_cover, snowing, dt * (0.03 if snowing > snow_cover else 0.012))

	var cloud_light := Color(tint.r, tint.g, tint.b) * (minf(sun_energy, 1.8) if use_sun else moon_energy * 2.2)
	_sky_mat.set_shader_parameter("zenith_color", zenith)
	_sky_mat.set_shader_parameter("horizon_color", horizon)
	_sky_mat.set_shader_parameter("ground_color", fog_color * 0.8)
	_sky_mat.set_shader_parameter("veil_color", fog_color * (1.0 - gloom))
	_sky_mat.set_shader_parameter("veil", 1.0 - aloft)
	_sky_mat.set_shader_parameter("sun_dir", sun_dir)
	_sky_mat.set_shader_parameter("sun_color", sun_tint)
	_sky_mat.set_shader_parameter("sun_energy", smoothstep(-0.06, 0.1, sun_dir.y) * direct)
	_sky_mat.set_shader_parameter("sun_glow_color", sun_tint.lerp(Color(1.0, 0.5, 0.25), dusk))
	_sky_mat.set_shader_parameter("moon_dir", moon_dir)
	_sky_mat.set_shader_parameter("moon_color", moon_tint)
	_sky_mat.set_shader_parameter("moon_energy", (1.0 - day) * direct + 0.0001)
	_sky_mat.set_shader_parameter("moon_phase", moon_phase)
	_sky_mat.set_shader_parameter("stars", (1.0 - smoothstep(-0.2, -0.02, sun_dir.y)) * (1.0 - overcast))
	# (The sky is given the weather COMING, the weather that WAS and where the line
	# between them is: not the blend of the two all over.)
	_sky_mat.set_shader_parameter("cloud_coverage", float(_to["coverage"]) if not _to.is_empty() and cloud_lock < 0.0 else coverage)
	_sky_mat.set_shader_parameter("cloud_coverage_was", _front_was if cloud_lock < 0.0 else coverage)
	_sky_mat.set_shader_parameter("cloud_coverage_here", coverage)
	_sky_mat.set_shader_parameter("front_dir", _front_dir)
	_sky_mat.set_shader_parameter("front_at", lerpf(-FRONT_FROM, FRONT_FROM, _front))
	_sky_mat.set_shader_parameter("front_wide", FRONT_WIDE)
	_sky_mat.set_shader_parameter("cloud_density", float(_now["density"]))
	_sky_mat.set_shader_parameter("cloud_wind", _wind_drift)
	_sky_mat.set_shader_parameter("cloud_light_dir", light_dir)
	_sky_mat.set_shader_parameter("cloud_light_color", cloud_light)
	_sky_mat.set_shader_parameter("cloud_ambient", ambient * ambient_energy * lerpf(1.0, 0.55, overcast))
	_sky_mat.set_shader_parameter("flash", flicker)
	_sky_mat.set_shader_parameter("sun_gap", dusk * (1.0 - smoothstep(0.8, 1.0, coverage)))

	# What every other lit shader reads.
	var wv := wind_vector()
	RenderingServer.global_shader_parameter_set(&"enviro_light_dir", light_dir)
	RenderingServer.global_shader_parameter_set(&"enviro_light_color", light_color)
	RenderingServer.global_shader_parameter_set(&"enviro_ambient", _env.ambient_light_color * ambient_energy)
	RenderingServer.global_shader_parameter_set(&"enviro_sky_zenith", zenith.lerp(ambient, overcast * 0.6))
	RenderingServer.global_shader_parameter_set(&"enviro_sky_horizon", horizon.lerp(ambient, overcast * 0.4))
	RenderingServer.global_shader_parameter_set(&"enviro_fog_color", fog_color)
	RenderingServer.global_shader_parameter_set(&"enviro_wind", Vector4(wv.x, wv.z, wind, _wind_time))
	RenderingServer.global_shader_parameter_set(&"enviro_wetness", wetness)
	RenderingServer.global_shader_parameter_set(&"enviro_snow", snow_cover)
	RenderingServer.global_shader_parameter_set(&"enviro_rain", rain)
	RenderingServer.global_shader_parameter_set(&"enviro_flash", flicker)
	# The underwater pass still reads its old names.
	RenderingServer.global_shader_parameter_set(&"tod_sun_dir", light_dir)
	RenderingServer.global_shader_parameter_set(&"tod_sun_color", light_color)
	RenderingServer.global_shader_parameter_set(&"tod_haze_tint", fog_color * 2.2)
	RenderingServer.global_shader_parameter_set(&"tod_water_tint", ambient * 2.0)

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Rain rides above the camera.
	_rain.global_position = cam.global_position + Vector3(0, 14, 0) - cam.global_basis.z * 6.0
	_rain.emitting = rain > 0.02
	# Rain is driven by the wind: near upright in still air, slanting hard in a gale.
	var rain_pm := _rain.process_material as ParticleProcessMaterial
	rain_pm.direction = Vector3(wv.x * 0.45, -1.0, wv.z * 0.45).normalized()
	rain_pm.gravity = Vector3(wv.x * 9.0, -6.0, wv.z * 9.0)
	_rain.amount_ratio = clampf(rain, 0.05, 1.0)

	# God rays: where the light sits on screen, and how much of it gets through.
	if god_rays:
		_rays.global_position = cam.global_position
		var facing := (-cam.global_basis.z).dot(light_dir)
		var strength := smoothstep(0.05, 0.45, facing) * smoothstep(0.0, 0.1, light_dir.y)
		strength *= (0.25 + 0.75 * direct) * (0.7 + fog_amount() * 1.3)
		var uv := Vector2(0.5, 0.5)
		if facing > 0.0:
			var sp := cam.unproject_position(cam.global_position + light_dir * 1000.0)
			var size := get_viewport().get_visible_rect().size
			uv = Vector2(sp.x / size.x, sp.y / size.y)
		_rays_mat.set_shader_parameter("light_uv", uv)
		_rays_mat.set_shader_parameter("flare", flare_strength * (1.0 - smoothstep(0.0, 1.0, _sunk_fade)) * smoothstep(0.0, 0.3, facing)
				* smoothstep(0.0, 0.08, light_dir.y) * minf(energy, 1.6) * (1.0 if use_sun else 0.3))
		_rays_mat.set_shader_parameter("glow_ball", flare_glow)
		# (The moon's ring is a pale thing.)
		_rays_mat.set_shader_parameter("rainbow", flare_halo * (1.0 if use_sun else 0.5))
		_rays_mat.set_shader_parameter("ray_color", Color(tint.r, tint.g, tint.b))
		_rays_mat.set_shader_parameter("intensity", strength * lerpf(1.0, 0.3, smoothstep(0.0, 1.0, _sunk_fade)) * (0.52 if use_sun else 0.26) * lerpf(1.0, 0.2, smoothstep(40.0, 300.0, cam.global_position.y)) * minf(energy + 0.15, 1.0))
