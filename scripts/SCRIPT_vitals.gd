class_name Vitals
extends CanvasLayer

# HEALTH, HUNGER AND STAMINA, AND HOW EACH LEANS ON THE OTHERS.
#
#   health    what a fall takes, and what going without food takes: a landing
#             faster than `safe_fall` metres a second hurts, the more the faster,
#             and an empty stomach wears it down a little every second. It mends
#             by itself while you are fed (above `mend_above` food), paid for in
#             food. At nothing you are put back where you started, fed enough to
#             go on, with everything you were carrying. Going under the cloud sea
#             does the same.
#   stamina   spent by running, jumping, swimming and every swing of the axe
#             or sword; comes back when you ease off (in the water: when you
#             float still). Run it to nothing and you cannot
#             run again until some of it is back.
#   hunger    how fed you are, 100 full. It runs down by itself, slowly, and
#             faster for every bit of effort: getting stamina back is paid for
#             in food.
#
# THE CONNECTION RUNS BOTH WAYS. Effort costs food; and going hungry costs
# effort: below `hungry_at` your stamina comes back more and more slowly and
# its ceiling comes down, until on an empty stomach you have a third of it and
# it takes four times as long to return.
#
# Eating is what puts it right: berries, with the berries' slot selected in the
# hotbar, one to a click (SCRIPT_sword_play.gd holds them in the hand).
#
# The three bars sit over the hotbar, each under its name: health, hunger,
# stamina.
#
# AND TWO OF THE MIND (the user: "two new player mechanics / meters: fatigue,
# and psychosis ... i realize these are incomplete concepts but wire them up
# for further expansion"). See THE MIND, below: `fatigue`, `psychosis`, the
# hidden `comfort` that drives it, and what other things call to move them
# (`set_comfort`, `sleep`, `unsettle`, `calm`).

@export var explorer_path: NodePath = ^"../Explorer"
## Real minutes for a full stomach to empty doing nothing at all.
@export var minutes_to_starve := 30.0
## Minutes from watered to dry, standing still.
@export var minutes_to_parch := 22.0
## Below this much food, stamina starts to suffer.
@export var hungry_at := 40.0
## Stamina a second: spent running, and got back at rest on a full stomach.
@export var run_cost := 6.5
@export var regain := 15.0
## Seconds of ease before any comes back.
@export var regain_wait := 0.9
## Food spent for each point of stamina got back.
@export var food_per_stamina := 0.014
## What a jump and a swing cost.
@export var jump_cost := 4.0
@export var swing_cost := 5.0
## Stamina has to come back this far before you can run again after spending it all.
@export var second_wind := 22.0
## A landing slower than this (metres a second) costs nothing; each metre a
## second over it costs `fall_harm` health. (A drop of about 7 m is the limit.)
@export var safe_fall := 12.0
@export var fall_harm := 6.0
## Health lost a second on an empty stomach.
@export var starve_harm := 0.5
## Health mends above this much food, this fast, at this much food a point.
@export var mend_above := 50.0
@export var mend := 0.9
@export var food_per_health := 0.06
## Seconds of air in a breath, seconds to get it all back at the surface, and
## the health lost a second once it is gone.
## (The user: "make it last 20 seconds".)
@export var breath := 20.0
@export var breath_back := 3.5
@export var drown_harm := 14.0
## SWIMMING IS WORK. Stamina a second while swimming along, and how many times
## that with the head under. Floating still at the surface costs nothing and
## gets stamina back at `float_rest` of the usual rate: the way to rest out of
## your depth. Swum out (no stamina left, until the second wind), you swim at
## half speed and a breath under water goes `tired_breath` times as fast.
## AT THE SURFACE NO AIR IS EVER USED (the user: "make sure oxygen isnt used
## when floating on the surface of the water"): head out, it only comes back,
## however tired you are.
@export var swim_cost := 1.6
@export var dive_effort := 1.4
@export var float_rest := 0.35
@export var tired_breath := 1.8
## What one berry is worth.
@export var berry_food := 14.0
## And one cut of raw beef.
@export var beef_food := 18.0
## Cooked, it is worth a good deal more.
@export var steak_food := 55.0

const PANEL := Color(0.06, 0.07, 0.085, 0.62)
const EDGE := Color(1, 1, 1, 0.14)
const FOOD := Color(0.96, 0.66, 0.26)
const WIND := Color(0.56, 0.86, 1.0)
const AIR := Color(0.75, 0.95, 1.0)
const BOOST := Color(0.8, 0.58, 1.0)
const INK := Color(0.93, 0.95, 0.97)

var health := 100.0
var hunger := 100.0
var stamina := 100.0
## Air, 0 to 100: goes down with the head under water, comes back fast above it.
var oxygen := 100.0
## HYDRATION, 0 to 100: how watered you are. It runs down by itself (faster
## running), and comes back by DRINKING from a water tank (SCRIPT_power.gd): a
## little for unfiltered water, a lot for filtered. Run dry, you tire: stamina
## comes back at half its rate until you drink. (It does not kill: water is not
## yet to be had everywhere.)
var hydration := 100.0
var _wet_flash := 0.0

# ------------------------------------------------------------------ THE MIND
#
#   fatigue    0 rested to 100 dead on your feet. It climbs by itself while
#              you are awake (`minutes_to_exhaust` from nothing to all of it),
#              faster running. Past `tired_at` it tells on the body: stamina's
#              ceiling comes down and it returns more slowly. SLEEP takes it
#              away (`sleep`: SCRIPT_sleep.gd, on a bedroll).
#   psychosis  0 sound to 100. IT STARTS AT NOTHING and is moved only by
#              COMFORT, which the player is never shown.
#   comfort    -1 wretched to 1 at ease, worked out every moment from what is
#              true of the player now (`_comfort_now`: night in the open, worn
#              out, starved, watched) PLUS whatever other things have told it
#              (`set_comfort(&"campfire", 0.4)`: a named amount, kept until it
#              is set again or to nought). Under nought, psychosis climbs
#              (`minutes_to_break` at the worst of it); over, it eases
#              (`minutes_to_settle` at the best).
#
# THE WATCHER LOOKS HARDER AT A DISTURBED MIND (SCRIPT_watcher.gd asks
# `scrutiny()`: its light is drawn to the player from further off, and it is
# slower to forget them).
#
# THE MORE PSYCHOSIS, THE WORSE THE SLEEP: longer coming and oftener broken
# (SCRIPT_sleep.gd), and every waking in the night is a time the Watcher can
# find you.
#
# TO BUILD ON THIS: a fire, a lamp, a
# roof, music call `set_comfort`; a fright calls `unsettle(amount)`; and what
# psychosis DOES to the player (things seen, things heard) reads `psychosis`
# or `scrutiny()` and listens for `mind_changed`.

## Sent when psychosis crosses into another STAGE (0 sound, 1 uneasy, 2
## disturbed, 3 unhinged: `stage()`), with the new one.
signal mind_changed(stage: int)

## Minutes awake, standing about, from rested to exhausted; and where it starts to tell.
@export var minutes_to_exhaust := 45.0
@export var tired_at := 60.0
## Minutes at the worst comfort from sound to all the way gone, and at the best
## comfort all the way back.
@export var minutes_to_break := 12.0
@export var minutes_to_settle := 25.0
## What an hour slept in the open at night puts on psychosis (the user:
## "if the player sleeps outside at night that is uncomfortable and scary"),
## and what an hour slept under a roof takes off it. (A night is eight hours.)
@export var sleep_outside_dread := 3.0
@export var sleep_sheltered_calm := 4.0
## What each of the built-in comforts and discomforts is worth (`_comfort_now`).
@export var comfort_day := 0.3
@export var comfort_night_open := -0.5
@export var comfort_night_cover := -0.1
@export var comfort_worn_out := -0.3
@export var comfort_in_want := -0.2
@export var comfort_watched := -1.0
## THE WEATHER (the user: "being out in a storm / rained on should increase
## psychosis"): rained on in the open, at the hardest rain; out in a
## thunderstorm, on top of that; and a thunderstorm heard from under a roof.
## OUT IN A FIELD AT NIGHT WITH NO LIGHT (the user: "being in a field vs
## covered in the forest / bushes at night no light, extra increase in
## psychosis"): on top of the night in the open, by how bare the ground round
## the player is (none of it in among the trees). A torch or a lit pole ends it.
@export var comfort_night_field := -0.35
@export var flora_path: NodePath = ^"../Flora"
## How wooded it is where the player stands, 0 to 1 (asked of the Flora).
var wooded := 1.0
@export var comfort_rained_on := -0.45
@export var comfort_storm_open := -0.35
@export var comfort_storm_cover := -0.1
@export var enviro_path: NodePath = ^"../Enviro"

var fatigue := 0.0
var psychosis := 0.0
## ASLEEP (SCRIPT_sleep.gd sets it): fatigue does not climb and comfort does
## not act, `sleep` does both; and THE WATCHER DOES NOT SEE A SLEEPER
## (SCRIPT_watcher.gd asks this).
var asleep := false
## HOW HIDDEN the player is from the Watcher just now, 0 to 1 (SCRIPT_sleep.gd
## sets it: lying down inside a building). The Watcher's light is drawn to
## them the less, and must fall the more squarely on them to find them.
var hidden := 0.0
## What it is now, -1 to 1. HIDDEN: nothing shows it. (Read it to test.)
var comfort := 0.0
## Named amounts of comfort told to it by other things.
var _comforts := {}
var _stage := 0
var _cover := false
var _cover_in := 0.0
const DREAD := Color(0.72, 0.36, 1.0)
const WEARY := Color(0.62, 0.68, 0.74)


## A named comfort (over nought) or discomfort (under), from anything: kept
## until set again. Nought takes it away.
func set_comfort(source: StringName, amount: float) -> void:
	if is_zero_approx(amount):
		_comforts.erase(source)
	else:
		_comforts[source] = amount


## A fright, at once: so much psychosis. (And `calm`, so much less.)
func unsettle(amount: float) -> void:
	psychosis = clampf(psychosis + amount, 0.0, 100.0)


func calm(amount: float) -> void:
	unsettle(-amount)


## SLEPT, `hours` of it (SCRIPT_sleep.gd calls it, a little at a time). It takes
## fatigue away, an eighth of all of it an hour; and slept in the open at
## night it is no rest for the mind: `sleep_outside_dread` an hour. `shelter`
## is how shut in the sleeper is, 0 the open to 1 a room (Sleep.shelter_at):
## the more of it the less the dread, and the more the mind is eased.
func sleep(hours: float, shelter := 0.0, at_night: Variant = null) -> void:
	fatigue = clampf(fatigue - 100.0 / 8.0 * hours, 0.0, 100.0)
	var dark: bool = is_night() if at_night == null else bool(at_night)
	if dark:
		unsettle(sleep_outside_dread * (1.0 - shelter) * hours)
	calm(sleep_sheltered_calm * shelter * hours)


## How hard the Watcher looks at this player, 0 to 1: psychosis, as a share.
func scrutiny() -> float:
	return clampf(psychosis / 100.0, 0.0, 1.0)


## 0 sound, 1 uneasy, 2 disturbed, 3 unhinged.
func stage() -> int:
	return 0 if psychosis < 25.0 else (1 if psychosis < 50.0 else (2 if psychosis < 75.0 else 3))


func is_night() -> bool:
	var enviro := get_node_or_null(enviro_path) if is_inside_tree() else null
	if enviro == null:
		return false
	var sun: Variant = enviro.get("sun_dir")
	return sun is Vector3 and (sun as Vector3).y < -0.05


## Is there something over the player's head (a roof, a cave)? Looked for
## twice a second.
func under_cover() -> bool:
	return _cover


## COMFORT, NOW: the sum of what is true of the player and what it has been
## told. ADD NEW DISCOMFORTS HERE, or tell it from outside with `set_comfort`.
func _comfort_now() -> float:
	var c := 0.0
	if is_night():
		c += comfort_night_cover if _cover else comfort_night_open
		if not _cover and float(_comforts.get(&"light", 0.0)) <= 0.0:
			c += comfort_night_field * (1.0 - wooded)
	elif is_inside_tree() and get_node_or_null(enviro_path) != null:
		c += comfort_day
	c += comfort_worn_out * smoothstep(tired_at, 100.0, fatigue)
	c += _weather_comfort()
	if hunger < 20.0:
		c += comfort_in_want
	if hydration < 20.0:
		c += comfort_in_want
	if is_inside_tree():
		for w: Node in get_tree().get_nodes_in_group(&"watchers"):
			if w.get("seeing") == true:
				c += comfort_watched
				break
	for amount: float in _comforts.values():
		c += amount
	return clampf(c, -1.0, 1.0)


## What the weather takes: the rain on a player with no roof over them, and a
## thunderstorm (less of it under one).
func _weather_comfort() -> float:
	var enviro := get_node_or_null(enviro_path) if is_inside_tree() else null
	if enviro == null or not enviro.has_method(&"rain_now"):
		return 0.0
	var storm := float(enviro.call(&"storm_now"))
	if _cover:
		return comfort_storm_cover * storm
	return comfort_rained_on * float(enviro.call(&"rain_now")) + comfort_storm_open * storm


func _mind(delta: float, running: bool) -> void:
	if asleep:
		comfort = 0.0
		if stage() != _stage:
			_stage = stage()
			mind_changed.emit(_stage)
		return
	fatigue = minf(fatigue + 100.0 / maxf(minutes_to_exhaust * 60.0, 1.0) * (1.6 if running else 1.0) * delta, 100.0)
	_cover_in -= delta
	if _cover_in <= 0.0 and is_inside_tree():
		_cover_in = 0.5
		var from := _explorer.global_position + Vector3(0, 1.8, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 9.0, 0))
		q.exclude = [_explorer.get_rid()]
		_cover = not _explorer.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		var flora := get_node_or_null(flora_path)
		wooded = float(flora.call(&"wooded_at", _explorer.global_position)) if flora != null and flora.has_method(&"wooded_at") else 1.0
	comfort = _comfort_now()
	if comfort < 0.0:
		psychosis = minf(psychosis - comfort * 100.0 / maxf(minutes_to_break * 60.0, 1.0) * delta, 100.0)
	else:
		psychosis = maxf(psychosis - comfort * 100.0 / maxf(minutes_to_settle * 60.0, 1.0) * delta, 0.0)
	if stage() != _stage:
		_stage = stage()
		mind_changed.emit(_stage)
## True from running stamina out until `second_wind` of it is back.
## GOD MODE, for trying things out (F3, or the tick in the options panel, SCRIPT_options_menu.gd):
## nothing hurts, no breath runs out, nothing tires or starves, and building is
## free: every piece can be crafted for nothing and set down without being used
## up (SCRIPT_inventory.gd, SCRIPT_building.gd).
static var debug := false
## True while the head is under water.
var under := false
var spent := false
var _explorer: CharacterBody3D
var _rest := 0.0
var _view: Control
var _font: Font
var _flash := 0.0            # the hunger bar's glow just after eating
var _hurt := 0.0             # the red at the screen's edge just after harm
var _dropping := 0.0         # the fastest this fall has got, metres a second
var _airborne := false
var _dead := false
var _fell_at := Vector3.ZERO     # where they were when they died
var _shroud: ColorRect
var _epitaph: Label
var _epitaph_note: Label
var _epitaph_box: VBoxContainer
const BLOOD := Color(0.86, 0.2, 0.22)


func _ready() -> void:
	layer = 29
	debug = false
	if not InputMap.has_action(&"wv_debug"):
		InputMap.add_action(&"wv_debug")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_F3
		InputMap.action_add_event(&"wv_debug", key)
	_explorer = get_node_or_null(explorer_path) as CharacterBody3D
	_font = load("res://branding/fonts/RobotoCondensed-Regular.ttf")
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	add_child(_view)
	# What comes down over the screen at the end, and what it says.
	_shroud = ColorRect.new()
	_shroud.color = Color(0, 0, 0, 0)
	_shroud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shroud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shroud)
	# THE DEATH SCREEN'S WORDS (a DeathNote, SCRIPT_death_note.gd): the title in
	# the middle of the screen and, on the line under it, smaller and dimmer,
	# the note in its brackets; both centred, and the pair of them centred.
	_epitaph_box = VBoxContainer.new()
	_epitaph_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_epitaph_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_epitaph_box.add_theme_constant_override(&"separation", 10)
	_epitaph_box.modulate.a = 0.0
	_epitaph_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_epitaph_box)
	_epitaph = Label.new()
	_epitaph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_epitaph.add_theme_font_override(&"font", _font)
	_epitaph.add_theme_font_size_override(&"font_size", 34)
	_epitaph.add_theme_color_override(&"font_color", Color(0.9, 0.9, 0.92))
	_epitaph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_epitaph_box.add_child(_epitaph)
	_epitaph_note = Label.new()
	_epitaph_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_epitaph_note.add_theme_font_override(&"font", _font)
	_epitaph_note.add_theme_font_size_override(&"font_size", 19)
	_epitaph_note.add_theme_color_override(&"font_color", Color(0.9, 0.9, 0.92, 0.62))
	_epitaph_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_epitaph_note.visible = false
	_epitaph_box.add_child(_epitaph_note)
	if _explorer != null and _explorer.has_signal(&"fell"):
		_explorer.connect(&"fell", _lost.bind("YOU FELL FROM THE ISLAND", false))


## The most stamina a body this hungry can hold, and how fast it comes back, as
## shares of what a fed one manages.
func ceiling() -> float:
	return 100.0 * lerpf(0.33, 1.0, clampf(hunger / maxf(hungry_at, 1.0), 0.0, 1.0)) * _weary(0.6)


## What being tired leaves of something: all of it up to `tired_at`, down to
## `least` of it exhausted.
func _weary(least: float) -> float:
	return lerpf(1.0, least, smoothstep(tired_at, 100.0, fatigue))


func recovery() -> float:
	# (Hungry, it comes back slower; run dry, at half of that again.)
	return lerpf(0.25, 1.0, clampf(hunger / maxf(hungry_at, 1.0), 0.0, 1.0)) * (0.5 if hydration <= 0.0 else 1.0) * _weary(0.5)


## An effort made: a swing, a jump. Returns false (and takes nothing) only when
## `needed` is asked for and there is not that much left.
func spend(amount: float, needed := false) -> bool:
	if needed and stamina < amount:
		return false
	stamina = maxf(stamina - amount, 0.0)
	_rest = 0.0
	if stamina <= 0.0:
		spent = true
	return true


## Harm done: health down, the screen's edge red for a moment, and the end if
## that was the last of it (`how` is what the screen then says).
## (`how`: plain words, or a DeathNote for a title with a note under it.)
func hurt(amount: float, how: Variant = "YOU DIED") -> void:
	if debug:
		return
	if _dead or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_hurt = clampf(_hurt + amount / 25.0, 0.3, 1.0)
	if health <= 0.0:
		_lost(how, true)


## Killed outright, whatever health there was (`how` as for `hurt`). `sudden`:
## the dark comes down at once, as jaws do.
func die(how: Variant = "YOU DIED", sudden := false) -> void:
	if debug or _dead:
		return
	health = 0.0
	_lost(how, true, sudden)


## The end, and the beginning again: the screen goes dark, the player is put
## back at the start (unless the island has already done that), mended and fed
## enough to go on, and the dark lifts. What that costs: SCRIPT_afterlife.gd.
func _lost(how: Variant, put_back: bool, sudden := false) -> void:
	if _dead:
		return
	_dead = true
	_fell_at = _explorer.global_position if _explorer != null else Vector3.ZERO
	var words := DeathNote.of(how)
	# (COMING BACK: SCRIPT_afterlife.gd. With no note of its own, the screen says what that is.)
	if words.note.strip_edges() == "" and is_inside_tree() and get_node_or_null(^"../Afterlife") != null:
		words = DeathNote.new(words.title, "YOU WAKE IN THE RING.  WHAT YOU CARRIED LIES WHERE YOU FELL")
	_epitaph.text = words.title
	_epitaph_note.text = words.shown_note()
	_epitaph_note.visible = _epitaph_note.text != ""
	if not is_inside_tree():
		_revive(put_back)
		return
	var fade := create_tween()
	fade.tween_property(_shroud, "color:a", 1.0, 0.05 if sudden else (0.12 if not put_back else 0.7))
	fade.parallel().tween_property(_epitaph_box, "modulate:a", 1.0, 0.5)
	fade.tween_callback(_revive.bind(put_back))
	fade.tween_interval(1.6)
	fade.tween_property(_shroud, "color:a", 0.0, 1.2)
	fade.parallel().tween_property(_epitaph_box, "modulate:a", 0.0, 0.7)


func _revive(put_back: bool) -> void:
	if put_back and _explorer != null and _explorer.has_method(&"arrive"):
		_explorer.call(&"arrive")
	# (ROGUELITE: back in the ring at first light, the bag left where they fell,
	# what got them killed blown up: SCRIPT_afterlife.gd.)
	var after := get_node_or_null(^"../Afterlife") if is_inside_tree() else null
	if after != null and after.has_method(&"died"):
		after.call(&"died", _fell_at)
	health = 100.0
	oxygen = 100.0
	hunger = maxf(hunger, 45.0)
	hydration = maxf(hydration, 45.0)
	stamina = ceiling()
	spent = false
	_dropping = 0.0
	_airborne = false
	_hurt = 0.0
	_dead = false


## On the ground or not. (`grounded`, where a body has it, stands in for the
## physics: a test's body is never really standing on anything.)
func _on_ground() -> bool:
	var told: Variant = _explorer.get("grounded")
	return bool(told) if told != null else _explorer.is_on_floor()


func eat(food: float) -> void:
	hunger = minf(hunger + food, 100.0)
	_flash = 1.0


## WOLF COLA PUTS EVERYTHING RIGHT (the user: "they can consume wolf cola as a
## heal-all i dont intend to have in the full real game"): a stand-in for
## trying things out, NOT a mechanic. Body and mind, all of it.
func heal_all() -> void:
	health = 100.0
	hunger = 100.0
	stamina = 100.0
	oxygen = 100.0
	hydration = 100.0
	fatigue = 0.0
	psychosis = 0.0
	spent = false
	_flash = 1.0
	_wet_flash = 1.0


func drink(water: float) -> void:
	hydration = minf(hydration + water, 100.0)
	_wet_flash = 1.0


func _process(delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(delta)
	Hitch.add(&"Vitals", hitch_from)


func _frame_job(delta: float) -> void:
	if _explorer == null or not bool(_explorer.get("arrived")) or _dead:
		return
	if Input.is_action_just_pressed(&"wv_debug"):
		debug = not debug
	if debug:
		health = 100.0
		oxygen = 100.0
		hunger = 100.0
		hydration = 100.0
		stamina = 100.0
		fatigue = 0.0
		psychosis = 0.0
		spent = false
		under = false
		_dropping = 0.0
		_airborne = false
		_explorer.set("run_allowed", true)
		_view.queue_redraw()
		return
	var flying := bool(_explorer.get("flying"))
	# FALLS. The fastest the drop got is what the landing is judged by; water
	# deep enough to swim in breaks it, and flying is not falling.
	var grounded := _on_ground()
	var in_water := float(_explorer.get("deep")) > 1.0 if _explorer.get("deep") != null else false
	if flying or in_water:
		_dropping = 0.0
		_airborne = false
	elif not grounded:
		_airborne = true
		_dropping = maxf(_dropping, -_explorer.velocity.y)
	elif _airborne:
		_airborne = false
		if _dropping > safe_fall:
			hurt((_dropping - safe_fall) * fall_harm, "YOU FELL")
		_dropping = 0.0
	# AIR. The head is under when the water stands over the eyes; a breath lasts
	# `breath` seconds, and when it is gone the water takes health instead.
	var eyes := float(_explorer.get("eye_height")) if _explorer.get("eye_height") != null else 1.6
	under = not flying and _explorer.get("deep") != null and float(_explorer.get("deep")) > eyes + 0.05
	var swimming: bool = not flying and _explorer.get("swimming") == true
	var stroking: bool = swimming and (Vector2(_explorer.velocity.x, _explorer.velocity.z).length() > 0.6 or absf(_explorer.velocity.y) > 0.6)
	var swum_out: bool = swimming and spent
	if under:
		var rate := tired_breath if swum_out else 1.0
		oxygen = maxf(oxygen - 100.0 / maxf(breath, 1.0) * rate * delta, 0.0)
		if oxygen <= 0.0:
			hurt(drown_harm * delta, "YOU DROWNED")
			if _dead:
				return
	else:
		oxygen = minf(oxygen + 100.0 / maxf(breath_back, 0.1) * delta, 100.0)
	# An empty stomach wears health down; a fed one mends it, for food.
	if hunger <= 0.0:
		hurt(starve_harm * delta, "YOU STARVED")
		_hurt = minf(_hurt, 0.25)
	elif hunger > mend_above and health < 100.0:
		var mended := minf(mend * delta, 100.0 - health)
		health += mended
		hunger = maxf(hunger - mended * food_per_health, 0.0)
	_hurt = maxf(_hurt - delta * 1.3, 0.0)
	if _dead:
		return
	var running := bool(_explorer.get("running")) and not flying
	# Hunger: always, a little; more for the effort of running.
	var idle := 100.0 / maxf(minutes_to_starve * 60.0, 1.0)
	hunger = maxf(hunger - idle * (2.0 if running else 1.0) * delta, 0.0)
	hydration = maxf(hydration - 100.0 / maxf(minutes_to_parch * 60.0, 1.0) * (2.0 if running else 1.0) * delta, 0.0)
	_wet_flash = maxf(_wet_flash - delta * 1.5, 0.0)
	_mind(delta, running)
	if not flying and Input.is_action_just_pressed(&"wv_up") and _on_ground():
		spend(jump_cost)
	if running:
		spend(run_cost * delta)
	elif stroking:
		spend(swim_cost * (dive_effort if under else 1.0) * delta)
	else:
		_rest += delta
		if _rest >= regain_wait and stamina < ceiling():
			# Walking gets it back too, more slowly than standing.
			var moving := Vector2(_explorer.velocity.x, _explorer.velocity.z).length() > 1.0
			var back := minf(regain * recovery() * (float_rest if swimming else (0.6 if moving else 1.0)) * delta, ceiling() - stamina)
			stamina += back
			hunger = maxf(hunger - back * food_per_stamina, 0.0)
	stamina = minf(stamina, maxf(ceiling(), stamina - 30.0 * delta))      # the ceiling coming down takes it with it, gently
	if spent and stamina >= minf(second_wind, ceiling() * 0.6):
		spent = false
	_explorer.set("run_allowed", not spent)
	_explorer.set("swim_tired", swum_out)
	_flash = maxf(_flash - delta * 1.6, 0.0)
	_view.queue_redraw()


# ------------------------------------------------------------------ the bars

func _box(r: Rect2, fill: Color, radius: float, edge := Color(0, 0, 0, 0), width := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(radius))
	sb.corner_detail = 8
	sb.anti_aliasing = true
	if width > 0.0:
		sb.set_border_width_all(maxi(1, int(round(width))))
		sb.border_color = edge
	_view.draw_style_box(sb, r)


func _draw_view() -> void:
	if Inventory.menu_open or GraphicsMenu.menu_open or EnvironmentMenu.menu_open or CrtMenu.menu_open or OptionsMenu.menu_open or MapMenu.menu_open or NetworkMenu.menu_open or TitleMenu.menu_open:
		return
	var k := UiFit.scale(_view.size)
	# Harm: red in at the edges of the screen, gone in a moment.
	if _hurt > 0.01:
		var deep := 150.0 * k
		for step in 6:
			var inset := deep * float(step) / 6.0
			var band := deep / 6.0
			var red := Color(BLOOD.r, 0.05, 0.05, _hurt * 0.3 * (1.0 - float(step) / 6.0))
			_view.draw_rect(Rect2(inset, inset, _view.size.x - inset * 2.0, band), red)
			_view.draw_rect(Rect2(inset, _view.size.y - inset - band, _view.size.x - inset * 2.0, band), red)
			_view.draw_rect(Rect2(inset, inset + band, band, _view.size.y - (inset + band) * 2.0), red)
			_view.draw_rect(Rect2(_view.size.x - inset - band, inset + band, band, _view.size.y - (inset + band) * 2.0), red)
	var cell := 84.0 * k
	var left := (_view.size.x - cell * 9.0) * 0.5 + 5.0 * k
	var top := _view.size.y - cell - 26.0 * k - 64.0 * k
	var gap := 18.0 * k
	var wide := (cell * 9.0 - 10.0 * k - gap * 2.0) / 3.0
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	if debug:
		# Small, in the bottom left corner, just over the mark there.
		_view.draw_string(_font, Vector2(24.0 * k, _view.size.y - 176.0 * k), "GOD MODE", HORIZONTAL_ALIGNMENT_LEFT, -1, int(15.0 * k),
				Color(1.0, 0.85, 0.3, 0.9))
	# AIR: a bar of its own over the other three, there only while it matters
	# (under water, or still getting a breath back).
	if under or oxygen < 99.5:
		var air := Rect2(Vector2(left + wide + gap, top - 40.0 * k), Vector2(wide, 16.0 * k))
		_box(air, PANEL, 8.0 * k, EDGE, 1.5 * k)
		var air_in := air.grow(-3.0 * k)
		var air_colour := AIR.lerp(Color(1.0, 0.25, 0.2), pulse * 0.8) if oxygen < 25.0 else AIR
		if oxygen > 0.5:
			_box(Rect2(air_in.position, Vector2(air_in.size.x * oxygen / 100.0, air_in.size.y)), air_colour, 5.0 * k)
		var air_at := Vector2(air.position.x + 2.0 * k, air.position.y - 7.0 * k)
		_view.draw_string(_font, air_at + Vector2(1, 1) * k, "OXYGEN", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(0, 0, 0, 0.6))
		_view.draw_string(_font, air_at, "OXYGEN", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(INK.r, INK.g, INK.b, 0.85))
	# WATER: over the health bar, in the same row as the air and the boost.
	var wet := Rect2(Vector2(left, top - 40.0 * k), Vector2(wide, 16.0 * k))
	_box(wet, PANEL, 8.0 * k, EDGE, 1.5 * k)
	var wet_in := wet.grow(-3.0 * k)
	var wet_colour := Color(0.36, 0.66, 1.0)
	if hydration < 20.0:
		wet_colour = wet_colour.lerp(Color(1.0, 0.25, 0.2), pulse * 0.7)
	if _wet_flash > 0.0:
		wet_colour = wet_colour.lerp(Color(1, 1, 1), _wet_flash * 0.6)
	if hydration > 0.5:
		_box(Rect2(wet_in.position, Vector2(wet_in.size.x * hydration / 100.0, wet_in.size.y)), wet_colour, 5.0 * k)
	var wet_at := Vector2(wet.position.x + 2.0 * k, wet.position.y - 7.0 * k)
	_view.draw_string(_font, wet_at + Vector2(1, 1) * k, "WATER", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(0, 0, 0, 0.6))
	_view.draw_string(_font, wet_at, "WATER", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(INK.r, INK.g, INK.b, 0.85))
	# THE MIND: a row over those: fatigue on the left, psychosis on the right.
	for side in 2:
		var much: float = Delusions.warp([fatigue, psychosis][side], 4 + side)
		var mind := Rect2(Vector2(left + (wide + gap) * 2.0 * float(side), top - 80.0 * k), Vector2(wide, 16.0 * k))
		_box(mind, PANEL, 8.0 * k, EDGE, 1.5 * k)
		var mind_in := mind.grow(-3.0 * k)
		var mind_colour: Color = [WEARY, DREAD][side]
		if much > 80.0:
			mind_colour = mind_colour.lerp(Color(1.0, 0.25, 0.2), pulse * 0.7)
		if much > 0.5:
			_box(Rect2(mind_in.position, Vector2(mind_in.size.x * much / 100.0, mind_in.size.y)), mind_colour, 5.0 * k)
		var mind_name: String = ["FATIGUE", "PSYCHOSIS"][side]
		var mind_at := Vector2(mind.position.x + 2.0 * k, mind.position.y - 7.0 * k)
		_view.draw_string(_font, mind_at + Vector2(1, 1) * k, mind_name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(0, 0, 0, 0.6))
		_view.draw_string(_font, mind_at, mind_name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(INK.r, INK.g, INK.b, 0.85))
	# BOOST: the truck's jets, a bar of its own over the stamina's while it is
	# driven (SCRIPT_uni_truck.gd's `boost_left`).
	var truck := get_node_or_null(^"../UniTruck")
	var boost := float(truck.call(&"boost_left")) if truck != null and truck.has_method(&"boost_left") else -1.0
	if boost >= 0.0:
		var jet := Rect2(Vector2(left + (wide + gap) * 2.0, top - 40.0 * k), Vector2(wide, 16.0 * k))
		_box(jet, PANEL, 8.0 * k, EDGE, 1.5 * k)
		var jet_in := jet.grow(-3.0 * k)
		var jet_colour := BOOST.lerp(Color(1.0, 0.25, 0.2), pulse * 0.8) if boost < 0.2 else BOOST
		if boost > 0.005:
			_box(Rect2(jet_in.position, Vector2(jet_in.size.x * boost, jet_in.size.y)), jet_colour, 5.0 * k)
		var jet_at := Vector2(jet.position.x + 2.0 * k, jet.position.y - 7.0 * k)
		_view.draw_string(_font, jet_at + Vector2(1, 1) * k, "BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(0, 0, 0, 0.6))
		_view.draw_string(_font, jet_at, "BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * k), Color(INK.r, INK.g, INK.b, 0.85))
	for side in 3:
		# (A disturbed mind does not read its own body right: SCRIPT_delusions.gd.)
		var value: float = Delusions.warp([health, hunger, stamina][side], side)
		var colour: Color = [BLOOD, FOOD, WIND][side]
		var r := Rect2(Vector2(left + (wide + gap) * float(side), top), Vector2(wide, 16.0 * k))
		_box(r, PANEL, 8.0 * k, EDGE, 1.5 * k)
		var inner := r.grow(-3.0 * k)
		if side == 2:
			# What hunger has taken off the top of the stamina bar: shaded out.
			var lost := 1.0 - ceiling() / 100.0
			if lost > 0.005:
				_box(Rect2(inner.position + Vector2(inner.size.x * (1.0 - lost), 0), Vector2(inner.size.x * lost, inner.size.y)),
						Color(FOOD.r, FOOD.g, FOOD.b, 0.28), 5.0 * k)
		var low := value < 20.0 or (side == 2 and spent)
		var shown := colour.lerp(Color(1.0, 0.25, 0.2) if side != 0 else Color(1, 1, 1), pulse * 0.7) if low else colour
		if side == 1 and _flash > 0.0:
			shown = shown.lerp(Color(1, 1, 1), _flash * 0.6)
		if value > 0.5:
			_box(Rect2(inner.position, Vector2(inner.size.x * value / 100.0, inner.size.y)), shown, 5.0 * k)
		# Named, not pictured: a small label over each bar's left end.
		var fs := int(16.0 * k)
		var name: String = ["HEALTH", "HUNGER", "STAMINA"][side]
		var at := Vector2(r.position.x + 2.0 * k, r.position.y - 7.0 * k)
		_view.draw_string(_font, at + Vector2(1, 1) * k, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6))
		_view.draw_string(_font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK.r, INK.g, INK.b, 0.85))
