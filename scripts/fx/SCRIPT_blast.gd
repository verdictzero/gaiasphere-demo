class_name Blast
extends RefCounted

# A BIG EXPLOSION WITH A MUSHROOM CLOUD, put together from the effects there are
# (scripts/fx/SCRIPT_fx.gd, assets/fx: the gallery) and the machine debris
# (SCRIPT_debris.gd). What a reactor does when it overheats.
#
#   Blast.detonate(self, at)
#
# At once: a flash that lights the wood, the fireball ("explosion_large" with
# "explosion_fiery" in it), the ring along the ground ("shockwave", and
# "smoke_ring_burst" after it), earth and dust ("explosion_smoky", "dust_cloud",
# "debris_burst"), and a hundred and more broken parts thrown high.
#
# Then the cloud: one node that climbs fast and slows, letting smoke go into the
# world as it rises. What it leaves on the way up is THE STEM (kept fed from the
# ground by a column of black smoke and a fire); what it lets go once it is
# nearly up, from a wide flat box that widens, is THE CAP: big slow rolling
# smoke, with burning gas in it for the first seconds. After a quarter of a
# minute nothing more is let go, and what there is thins away where it hangs.

## `size`: 1 for a reactor; all of it scaled by this.
static func detonate(parent: Node3D, at: Vector3, size := 1.0) -> void:
	var tree := parent.get_tree()
	var hold := Node3D.new()
	hold.name = "Blast"
	parent.add_child(hold)
	hold.global_position = at
	# The flash.
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.86, 0.6)
	flash.omni_range = 160.0 * size
	flash.light_energy = 90.0
	flash.shadow_enabled = false
	flash.position = Vector3(0, 6.0 * size, 0)
	hold.add_child(flash)
	var dim := hold.create_tween()
	dim.tween_property(flash, "light_energy", 12.0, 0.5)
	dim.tween_property(flash, "light_energy", 0.0, 4.0)
	dim.tween_callback(flash.queue_free)
	# The burst itself.
	Fx.spawn(hold, "explosion_large", Vector3(0, 1.5, 0) * size, 5.0 * size)
	Fx.spawn(hold, "explosion_fiery", Vector3(0, 3.0, 0) * size, 7.0 * size)
	Fx.spawn(hold, "shockwave", Vector3(0, 0.3, 0), 16.0 * size)
	Fx.spawn(hold, "explosion_smoky", Vector3(0, 0.5, 0), 6.0 * size)
	Fx.spawn(hold, "dust_cloud", Vector3(0, 0.5, 0), 11.0 * size)
	Fx.spawn(hold, "debris_burst", Vector3(0, 1.0, 0), 5.0 * size)
	MechDebris.burst(hold, at + Vector3(0, 1.0, 0), 170, 30.0 * size, 0.6)
	MechDebris.burst(hold, at + Vector3(0, 0.6, 0), 80, 12.0 * size, 0.4)
	tree.create_timer(0.35).timeout.connect(func() -> void:
		if is_instance_valid(hold):
			Fx.spawn(hold, "smoke_ring_burst", Vector3(0, 0.6, 0), 12.0 * size)
			Fx.spawn(hold, "shockwave", Vector3(0, 0.3, 0), 30.0 * size))
	# THE CLOUD. One node climbs, fast and slowing; everything it lets go stays
	# where it was let go (in the world, not carried), so:
	var cap := Node3D.new()
	cap.position = Vector3(0, 3.0 * size, 0)
	hold.add_child(cap)
	var top := 50.0 * size
	var climb := hold.create_tween()
	climb.tween_property(cap, "position:y", top, 9.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	# THE STEM is the smoke it leaves all the way up ...
	var stem := Fx._particles({"type": "particles", "texture": "smoke_dark_01", "amount": 70, "lifetime": 15.0, "play": "through",
		"size": 4.5 * size, "grow": 8.0 * size, "rise": 0.7, "spread": 1.4 * size, "drift": 0.25, "fade": "in_out", "lit": true,
		"turn": 14.0, "world": true, "color": [0.5, 0.47, 0.44, 0.95]}, true)
	stem.preprocess = 0.0
	cap.add_child(stem)
	# ... kept fed from the ground, where it went up ...
	var foot := Fx.spawn(hold, "smoke_column_black", Vector3.ZERO, 4.5 * size)
	var fire := Fx.spawn(hold, "bonfire", Vector3.ZERO, 4.0 * size)
	# ... and THE CAP is what it lets go once it is nearly up: a wide flat layer of
	# big rolling smoke, wider as it goes on, with burning gas in it at first.
	var head := Fx._particles({"type": "particles", "texture": "smoke_roll_02", "amount": 110, "lifetime": 17.0, "play": "through",
		"size": 8.0 * size, "grow": 15.0 * size, "burst": 2.4 * size, "spread": 3.0 * size, "fade": "in_out", "lit": true,
		"turn": 9.0, "world": true, "color": [0.62, 0.58, 0.54, 0.96], "gravity": -0.25}, true)
	head.preprocess = 0.0
	head.emitting = false
	cap.add_child(head)
	var how := head.process_material as ParticleProcessMaterial
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	how.emission_box_extents = Vector3(5.0, 2.0, 5.0) * size
	how.direction = Vector3(0, 0.25, 0)
	how.spread = 88.0
	var widen := hold.create_tween()
	widen.tween_interval(3.2)
	widen.tween_callback(func() -> void: head.emitting = true)
	widen.tween_property(how, "emission_box_extents", Vector3(19.0, 3.5, 19.0) * size, 9.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var heart := Fx.spawn(cap, "fireball", Vector3.ZERO, 5.0 * size)
	var glow := Fx.spawn(cap, "bonfire", Vector3(0, -2.0 * size, 0), 3.5 * size)
	for when: float in [0.9, 2.0, 3.4, 5.0, 7.0]:
		tree.create_timer(when).timeout.connect(func() -> void:
			if is_instance_valid(cap):
				Fx.spawn(hold, "explosion_smoky", cap.position, 7.0 * size)
				Fx.spawn(hold, "explosion_fiery" if when < 3.0 else "smoke_ring_burst", cap.position, 8.0 * size))
	var fed: Array = [foot, fire]
	tree.create_timer(13.0).timeout.connect(func() -> void:
		if is_instance_valid(stem):
			stem.emitting = false
		if is_instance_valid(head):
			head.emitting = false)
	# The fire in it dies first, then nothing is fed, then it is gone.
	tree.create_timer(7.0).timeout.connect(func() -> void:
		for hot in [heart, glow]:
			if is_instance_valid(hot):
				Fx.stop(hot))
	tree.create_timer(30.0).timeout.connect(func() -> void:
		for node in fed:
			if is_instance_valid(node):
				Fx.stop(node))
	tree.create_timer(52.0).timeout.connect(func() -> void:
		if is_instance_valid(hold):
			hold.queue_free())
