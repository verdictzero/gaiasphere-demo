extends SceneTree

# THE CONVEYOR, checked without drawing it: the test yard
# (scenes/SCENE_conveyor_test.tscn) run on by hand.
#
#   godot --headless --path . --script res://tests/CHECK_conveyor.gd
#
# - the slices' outlines are read (the frame's many edges, the belt's few) and
#   every belt is a mesh of two surfaces;
# - the legs stand `support_every` apart along each belt, and none under the bridge;
# - nothing is lost: made = riding + taken, and no two things closer than `item_gap`;
# - the splitter sends turn about while both ways are open;
# - consumer B jammed, its belt fills and everything goes to A at the producer's rate;
# - both jammed, every belt fills and the producer stops;
# - started over (R), the yard is laid out again from nothing.

var _bad := 0
var _yard: Node3D
var _f := 0


func _initialize() -> void:
	_yard = (load("res://scenes/SCENE_conveyor_test.tscn") as PackedScene).instantiate()
	root.add_child(_yard)


func _ok(what: String, fine: bool) -> void:
	print("%s  %s" % ["ok  " if fine else "FAIL", what])
	if not fine:
		_bad += 1


func _run(c: Conveyor, seconds: float) -> void:
	for i in int(seconds * 60.0):
		c.advance(1.0 / 60.0)


func _spaced(c: Conveyor) -> bool:
	for b in c.belts:
		for i in range(1, b.at.size()):
			if b.at[i - 1] - b.at[i] < c.item_gap - 0.001:
				return false
		if not b.at.is_empty() and b.at[0] > b.length + 0.001:
			return false
	return true


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	_yard.set_process(false)
	var c: Conveyor = _yard.get(&"conveyor")
	c.set_process(false)
	# (The first line alone: the second, with the storage and the refiner, has a
	# check of its own, tests/CHECK_belt_kit.gd.)
	c.clear()
	_yard.call(&"lay_out")
	var a: Conveyor.Part = _yard.get(&"taker_a")
	var b: Conveyor.Part = _yard.get(&"taker_b")
	var maker: Conveyor.Part = _yard.get(&"producer")
	var frame: Conveyor.Outline = c.get(&"_frame")
	var surface: Conveyor.Outline = c.get(&"_surface")
	_ok("outlines: frame %d edges, belt %d, frame's underside %.2f" % [frame.pos.size() / 2, surface.pos.size() / 2, frame.low],
			frame.pos.size() / 2 >= 20 and surface.pos.size() / 2 == 4 and absf(frame.low + 0.15 * Conveyor.SCALE) < 0.01)
	var meshed := c.belts.size() == 3
	for belt in c.belts:
		meshed = meshed and belt.node.mesh.get_surface_count() == 2 and belt.length > 10.0 * Conveyor.SCALE
	_ok("3 belts, each a frame and a surface (%.1f, %.1f, %.1f m)" % [c.belts[0].length, c.belts[1].length, c.belts[2].length], meshed)
	var legs_at: Array = c.stood()[0]
	var want := 0
	for belt in c.belts:
		want += int((belt.length - c.support_clear * 2.0) / c.support_every) + 1
	var under := 0
	for leg: Transform3D in legs_at:
		var at := leg.origin
		# (Of the raised belt's: the lower one's own legs stand there too.)
		if at.y > 1.0 * Conveyor.SCALE and absf(at.x - 8.0 * Conveyor.SCALE) < 1.5 * Conveyor.SCALE and absf(at.z) < 1.5 * Conveyor.SCALE:
			under += 1
	_ok("legs: %d stand (%d places, the rest over the lower belt), %d under the bridge" % [legs_at.size(), want, under],
			legs_at.size() > 20 and legs_at.size() <= want and under == 0)

	_run(c, 30.0)
	var first := c.belts[1].at.size() + a.count
	var second := c.belts[2].at.size() + b.count
	_ok("splitter turn about: %d one way, %d the other" % [first, second], absi(first - second) <= 1 and first > 3)
	_run(c, 120.0)
	_ok("nothing lost: made %d = riding %d + A %d + B %d" % [c.made, c.riding(), a.count, b.count],
			c.made == c.riding() + a.count + b.count and maker.count == c.made)
	_ok("never closer than the gap", _spaced(c))

	b.jammed = true
	_run(c, 500.0)
	var full := int(c.belts[2].length / c.item_gap)
	var before := a.count
	_run(c, 60.0)
	_ok("B jammed: its belt holds %d (room for %d), A takes %.2f a second of the %.2f made" % [c.belts[2].at.size(), full + 1, float(a.count - before) / 60.0, maker.rate],
			c.belts[2].at.size() >= full and absf(float(a.count - before) / 60.0 - maker.rate) < 0.08)

	a.jammed = true
	_run(c, 120.0)
	var made := c.made
	_run(c, 20.0)
	_ok("both jammed: the producer stops at %d, %d waiting on the belts" % [c.made, c.riding()], c.made == made and _spaced(c))
	b.jammed = false
	a.jammed = false
	_run(c, 20.0)
	_ok("unjammed: it starts again (%d)" % c.made, c.made > made and c.made == c.riding() + a.count + b.count)
	c.clear()
	_yard.call(&"lay_out")
	_run(c, 10.0)
	_ok("started over: %d machines, %d belts, %d made" % [c.parts.size(), c.belts.size(), c.made], c.parts.size() == 4 and c.belts.size() == 3 and c.made >= 14 and c.made <= 16)
	print("conveyor: %s" % ("all fine" if _bad == 0 else "%d FAILED" % _bad))
	quit(1 if _bad > 0 else 0)
	return true
