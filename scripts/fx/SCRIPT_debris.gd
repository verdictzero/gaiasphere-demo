class_name MechDebris
extends RefCounted

# BROKEN MACHINE PARTS, THROWN. A burst of pieces off the sheet of them
# (assets/debris/mech_bits.png: sixty-four photographs of gears, brackets, torn
# plate, boards and bolts, tools/build_debris_atlas.py), each particle one piece
# picked at random, tumbling, thrown up and out and falling. What a machine
# gives off when the axe takes it down, and a great deal more of when a reactor
# goes up.
#
#   MechDebris.burst(self, at, 14, 5.0)            a part taken down
#   MechDebris.burst(self, at, 160, 26.0, 0.7)     an explosion

const SHEET := "res://assets/debris/mech_bits.png"
const COLUMNS := 8

static var _look: StandardMaterial3D
static var _crystal: StandardMaterial3D


## BROKEN CRYSTAL, the same way: pieces off assets/crystal/crystal_bits.png (thirty
## -two photographs of amethyst shards and little clusters), with a faint light of
## their own, as gazebotanium has. What flies when the pickaxe is at a cluster.
static func shards(parent: Node, at: Vector3, count: int, speed: float, size := 0.16) -> GPUParticles3D:
	if _crystal == null:
		_crystal = StandardMaterial3D.new()
		_crystal.albedo_texture = load("res://assets/crystal/crystal_bits.png")
		_crystal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_crystal.alpha_scissor_threshold = 0.5
		_crystal.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_crystal.particles_anim_h_frames = 8
		_crystal.particles_anim_v_frames = 4
		_crystal.particles_anim_loop = false
		_crystal.cull_mode = BaseMaterial3D.CULL_DISABLED
		_crystal.roughness = 0.25
		_crystal.emission_enabled = true
		_crystal.emission_texture = _crystal.albedo_texture
		_crystal.emission_energy_multiplier = 0.5
	var bits := burst(parent, at, count, speed, size)
	(bits.draw_pass_1 as QuadMesh).material = _crystal
	return bits


## `count` pieces from `at`, thrown at up to `speed` metres a second; each about
## `size` metres across. Frees itself when they have fallen.
static func burst(parent: Node, at: Vector3, count: int, speed: float, size := 0.32) -> GPUParticles3D:
	if _look == null:
		_look = StandardMaterial3D.new()
		_look.albedo_texture = load(SHEET)
		_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_look.alpha_scissor_threshold = 0.5
		_look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_look.particles_anim_h_frames = COLUMNS
		_look.particles_anim_v_frames = COLUMNS
		_look.particles_anim_loop = false
		_look.cull_mode = BaseMaterial3D.CULL_DISABLED
		_look.roughness = 0.55
		_look.metallic = 0.3
	var bits := GPUParticles3D.new()
	bits.amount = maxi(count, 1)
	bits.one_shot = true
	bits.explosiveness = 0.96
	bits.lifetime = clampf(speed * 0.16 + 1.4, 1.6, 6.0)
	bits.local_coords = false
	var how := ParticleProcessMaterial.new()
	how.direction = Vector3.UP
	how.spread = 72.0
	how.initial_velocity_min = speed * 0.25
	how.initial_velocity_max = speed
	how.gravity = Vector3(0, -9.8, 0)
	how.angle_min = -180.0
	how.angle_max = 180.0
	how.angular_velocity_min = -520.0
	how.angular_velocity_max = 520.0
	how.scale_min = 0.45
	how.scale_max = 1.5
	how.damping_min = 0.2
	how.damping_max = 1.2
	# (Which piece: anywhere on the sheet, and staying that piece.)
	how.anim_offset_min = 0.0
	how.anim_offset_max = 1.0
	how.anim_speed_min = 0.0
	how.anim_speed_max = 0.0
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	how.emission_sphere_radius = size * 1.2
	bits.process_material = how
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _look
	bits.draw_pass_1 = quad
	bits.visibility_aabb = AABB(Vector3(-80, -40, -80), Vector3(160, 160, 160))
	parent.add_child(bits)
	bits.global_position = at
	bits.emitting = true
	bits.get_tree().create_timer(bits.lifetime + 0.5).timeout.connect(bits.queue_free)
	return bits
