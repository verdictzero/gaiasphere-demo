class_name Sfx
extends RefCounted

# SOUNDS AT A PLACE IN THE WORLD (assets/sfx, made by tools/build_hit_sounds.py):
#
#   Sfx.play(self, "clank", at)      metal on stone or metal (the hammer)
#   Sfx.play(self, "chop", at)       a blade into wood
#   Sfx.play(self, "knock", at)      a hammer on a plank
#
# One of the kind's three, at random, a little higher or lower each time, from a
# player of its own that goes when it has finished.

const KINDS := ["clank", "chop", "knock"]
const EACH := 3

static var _streams := {}


static func play(parent: Node, kind: String, at: Vector3, loud_db := 0.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if not _streams.has(kind):
		var list: Array = []
		for i in EACH:
			var path := "res://assets/sfx/%s_%d.wav" % [kind, i + 1]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[kind] = list
	var list: Array = _streams[kind]
	if list.is_empty():
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = list[randi() % list.size()]
	voice.unit_size = 6.0
	voice.volume_db = loud_db
	voice.pitch_scale = randf_range(0.9, 1.1)
	parent.add_child(voice)
	voice.global_position = at
	voice.play()
	voice.finished.connect(voice.queue_free)
