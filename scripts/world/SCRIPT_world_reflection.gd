class_name WorldReflection
extends Node3D

# THE WORLD, REFLECTED IN THE STEEL.
#
# The sky's own reflections are off (rebuilding its radiance map every frame of
# a moving clock is what made the water flicker on phones), so nothing metal had
# anything to mirror and the blade rendered near black.
#
# THIS WAS A REFLECTION PROBE that went where the player went and photographed
# the world round them. On this engine (4.7-dev5) every capture's six views each
# log `Parameter "rt" is null (render_target_set_subsampled_allowed)` (a probe's
# views have no render target and the engine asks one for its setting anyway;
# tests/PROBE_probe_error.gd: a bare scene with one probe does it), and in play
# that has been followed by the game crashing (the user: "segmentation fault
# while building buildings out of wood pieces", right after twelve of them).
# So there is no probe: the steel's mirror is reckoned instead, from the sky's
# own colours (SHADER_steel_sky.gdshader, laid over the multitool), and is only
# dimmed here, under rock.
#
# MIRROR_LAYER stays: what is held in the hand is on it, and the camera's own
# lights (the hand's glow) and the truck's camera go by it.

## The render layer (1-20) that marks what is held in the hand.
const MIRROR_LAYER := 10

## The overlay for the steel (one, shared; SCRIPT_sword_play.gd lays it on).
static var steel: ShaderMaterial


static func steel_material(metal_rough: Texture2D) -> ShaderMaterial:
	if steel == null:
		steel = ShaderMaterial.new()
		steel.shader = load("res://shaders/SHADER_steel_sky.gdshader")
	steel.set_shader_parameter(&"metal_rough", metal_rough)
	return steel


func _process(_delta: float) -> void:
	var hitch_from := Hitch.now()
	_frame_job(_delta)
	Hitch.add(&"Reflection", hitch_from)


func _frame_job(_delta: float) -> void:
	if steel != null:
		steel.set_shader_parameter(&"lit", 1.0 - maxf(Enviro.gloom, Enviro.buried))
