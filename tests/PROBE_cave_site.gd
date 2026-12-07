extends SceneTree

# WHERE THE CAVE CAN GO: round where the player lands (as LandingSpot finds it,
# on the trails), a hillside the cave can run up into. At each candidate the cave
# is turned uphill and its course run: the roof must go under the ground within
# 5 to 14 m and stay at least 1.5 m under it all the way to the end, nothing of
# it under a river or a trail, its mouth not steep. The best few, nearest first.
#
#   godot --headless --path . --script res://tests/PROBE_cave_site.gd

func _initialize() -> void:
	var field: IslandField = (load("res://data/ISLANDFIELD_forest_003_r2.tres") as IslandField).duplicate(true)
	field.prepare()
	var hub: IslandField.Island = field.island_in_cell(field.hub_cell())
	var dir := Vector2.from_angle(deg_to_rad(200.0))
	var want := hub.center + dir * hub.radius * 0.33
	var land := want
	var near := 1e30
	for e in field.trails(hub):
		var zn: IslandField.Zone = e
		if zn.a.distance_to(want) < near:
			near = zn.a.distance_to(want)
			land = zn.a
	print("landing at ", land, " y ", field.height_at(land.x, land.y))
	var found: Array = []
	var step := 6.0
	for gy in range(-87, 88):
		for gx in range(-87, 88):
			var p := land + Vector2(gx, gy) * step
			var dist := p.distance_to(land)
			if dist < 30.0 or dist > 520.0:
				continue
			var s := field.sample(p.x, p.y)
			if not bool(s.get("on_land", false)) or bool(s.get("flow", false)) or String(s.get("zone", "")) == "path":
				continue
			if float(s.get("mask", 0.0)) < 0.1:
				continue
			var h := float(s["height"])
			var gr := Vector2(field.height_at(p.x + 6, p.y, h) - field.height_at(p.x - 6, p.y, h),
					field.height_at(p.x, p.y + 6, h) - field.height_at(p.x, p.y - 6, h)) / 12.0
			if gr.length() < 0.12 or gr.length() > 0.5:
				continue
			field.cave_enabled = true
			field.cave_at = p
			field.cave_heading_deg = rad_to_deg(gr.angle())
			field.set("_cave_ways", [])
			var c := field.cave_path()
			var at: PackedVector3Array = c["at"]
			var tall: PackedFloat32Array = c["tall"]
			var along: PackedFloat32Array = c["along"]
			var covered := -1.0
			var worst := 1e9
			var ok := true
			for i in at.size():
				var g := field.height_at(at[i].x, at[i].z, -1e9)
				var cs := field.sample(at[i].x, at[i].z)
				if bool(cs.get("flow", false)) or String(cs.get("zone", "")) == "path" or not bool(cs.get("on_land", false)):
					ok = false
					break
				var roof := at[i].y + tall[i]
				if covered < 0.0:
					if along[i] > 1.0 and roof < g - 0.4:
						covered = along[i]
				else:
					worst = minf(worst, g - roof)
			if not ok or covered < 5.0 or covered > 14.0 or worst < 1.5:
				continue
			found.append([dist, p, field.cave_heading_deg, covered, worst, h])
	found.sort_custom(func(a, b): return a[4] - a[0] * 0.004 > b[4] - b[0] * 0.004)
	for f in found.slice(0, 12):
		print("site %s  %.0f m off, heading %.0f, covered from %.1f m, %.1f m of ground over it at least, y %.1f" % [f[1], f[0], f[2], f[3], f[4], f[5]])
	print("%d sites" % found.size())
	quit()
