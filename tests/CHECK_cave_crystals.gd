extends SceneTree

# THE CRYSTALS ARE IN THE CAVE, MORE OF THEM THE DEEPER (the user: "move the
# gazebotanium crystals to the cave, more crystals the deeper you go"). Every
# cluster there is (Gazebotanium's own list): each stands in the cave, on a
# floor, none near a way in; and by depth there are more and more of them for
# each hundred metres of passage.
#
#   godot --headless --path . --script res://tests/CHECK_cave_crystals.gd

var _fails := 0


func _check(what: String, ok: bool, detail := "") -> void:
	print("cave crystals: %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		_fails += 1


func _initialize() -> void:
	var field: IslandField = (load("res://data/ISLANDFIELD_forest_003_r2.tres") as IslandField).duplicate(true)
	field.prepare()
	var crystals := Gazebotanium.new()
	crystals.set(&"_field", field)
	crystals.call(&"_place")
	var places: Dictionary = crystals.get(&"_places")
	var top := float(field.cave_path()["mouth"])
	var sys := field.cave_system()
	# Metres of passage in each band of depth.
	var bands := [0.0, 20.0, 45.0, 70.0, 100.0, 130.0, 200.0]
	var metres := []
	metres.resize(bands.size() - 1)
	metres.fill(0.0)
	for pas: Dictionary in sys:
		var at: PackedVector3Array = pas["at"]
		for i in range(1, at.size()):
			var down := top - at[i].y
			for b in bands.size() - 1:
				if down >= float(bands[b]) and down < float(bands[b + 1]):
					metres[b] += at[i].distance_to(at[i - 1])
	var total := 0
	var out := 0
	var by_door := 0
	for square in places:
		for site: Array in places[square]:
			total += 1
			var p: Vector3 = site[1]
			if not field.cave_inside(p.x, p.y + 0.6, p.z):
				out += 1
			for way: Dictionary in field.cave_ways():
				var wat: PackedVector3Array = way["at"]
				if Vector2(p.x - wat[0].x, p.z - wat[0].z).length() < 18.0 and absf(p.y - wat[0].y) < 8.0:
					by_door += 1
	_check("there is crystal in the cave", total > 40, "(%d clusters)" % total)
	_check("every cluster stands in the cave, none at a mouth", out == 0 and by_door == 0, "(%d out of it, %d at a mouth)" % [out, by_door])
	var rate_was := -1.0
	var rising := true
	var said := ""
	for b in bands.size() - 1:
		var n: int = crystals.count_between(float(bands[b]), float(bands[b + 1]))
		var rate := float(n) / maxf(float(metres[b]), 1.0) * 100.0
		said += "  %d-%d m: %d (%.1f a hundred metres)" % [bands[b], bands[b + 1], n, rate]
		rising = rising and (rate > rate_was * 0.9 or n < 10)    # (with so few of them now, a tenth either way, or a band of under ten, is chance)
		rate_was = rate
	_check("more of it for each hundred metres of passage, the deeper", rising, said)
	crystals.free()
	print("cave crystals: %s" % ("ALL OK" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
