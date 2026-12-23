extends SceneTree

# THE PINES ARE ALL THERE, AND WHAT IS WALKED INTO IS WHAT IS SEEN (assets/pine).
#
#   godot --headless --path . --script res://tests/CHECK_pines.gd
#
# For each of the sixteen: the scene opens; its five levels have the triangles the
# manifest says (LOD3, which Godot simplifies, about what it should), their materials and
# every picture those want; the forest's list of trees is in the order of the billboards'
# sheet; from any distance exactly one of the five is drawn; no face is inside out; and
#   a ray sent at the trunk, at four heights from sixteen sides, stops within `SLACK` of
#   the bark as it is drawn (so there is no gap to walk into and no wall in the air), or
#   among the roots, which stand out in ridges where the shape is round, `ROOTS`;
#   and a player-sized capsule stood anywhere within six metres of the foot touches a
#   shape only where there is bark for it to touch.

const SLACK := 0.10
const ROOTS := 0.20
const HEIGHTS := [0.4, 1.0, 1.7, 2.6]
const APART := 60.0
const LEVELS := 5

var _bad := 0
var _trees: Array[StaticBody3D] = []
var _infos: Array = []
var _frames := 0


func _initialize() -> void:
	_infos = JSON.parse_string(FileAccess.get_file_as_string("res://assets/pine/manifest.json"))
	# (Only where the pines are the island's trees. Where the firs stand there, as on
	# this branch, the forest has no list of pines, and the rest of this still holds.)
	var forest: Dictionary = (Flora as Script).get_script_constant_map()
	if forest.has("PINES") and (forest["PINES"] != _infos.map(func(info: Dictionary) -> String: return info["name"]) or (forest["TRUNKS"] as Array).size() != (forest["PINES"] as Array).size()):
		_fail("the forest's trees (Flora.PINES) are not the manifest's, in its order")
	for i in _infos.size():
		var tree := String(_infos[i]["name"])
		var packed := load("res://assets/pine/%s/%s.tscn" % [tree, tree]) as PackedScene
		if packed == null:
			_fail("%s: no scene" % tree)
			continue
		var n := packed.instantiate() as StaticBody3D
		n.position = Vector3(i * APART, 0, 0)
		root.add_child(n)
		_trees.append(n)
		_looks(n, _infos[i])
		_hands_over(n, _infos[i])
		# (Which of the pictures its card shows.)
		var card := (n.get_node("LOD%d" % (LEVELS - 1)) as MeshInstance3D).mesh.surface_get_arrays(0)
		if roundi((card[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[0].x) != i:
			_fail("%s: its card shows another tree" % tree)


func _fail(what: String) -> void:
	_bad += 1
	print("FAIL  ", what)


func _looks(tree: Node3D, info: Dictionary) -> void:
	for lod in LEVELS:
		var mesh := (tree.get_node("LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
		var tris := 0
		for s in mesh.get_surface_count():
			tris += mesh.surface_get_array_index_len(s) / 3
			var mat := mesh.surface_get_material(s) as ShaderMaterial
			if mat == null or mat.shader == null:
				_fail("%s lod%d surface %d: no material" % [info["name"], lod, s])
				continue
			for u: Dictionary in mat.shader.get_shader_uniform_list():
				if String(u["name"]).ends_with("_tex") and not mat.get_shader_parameter(u["name"]) is Texture2D:
					_fail("%s lod%d surface %d: no %s" % [info["name"], lod, s, u["name"]])
			_faces(mesh, s, "%s lod%d surface %d" % [info["name"], lod, s])
		var most := [int(info["lods"][0]["triangles"]), int(info["lods"][1]["triangles"]), int(info["lods"][2]["triangles"]), 2700, 2][lod] as int
		if tris > most or tris < (500 if lod == 3 else most):
			_fail("%s lod%d: %d triangles, not %d" % [info["name"], lod, tris, most])


## Each level starts where the one before it stops, and the engine does not stop drawing it
## anywhere the shader would still have it (the tree seen from its foot to its top, and
## the eye up to a metre behind where the levels are measured from).
func _hands_over(tree: Node3D, info: Dictionary) -> void:
	var tall := float(info["height"])
	var stops := 0.0
	for lod in LEVELS:
		var mi := tree.get_node("LOD%d" % lod) as MeshInstance3D
		var from: Variant = mi.get_instance_shader_parameter(&"lod_in")
		var to: Variant = mi.get_instance_shader_parameter(&"lod_out")
		var starts := float(from) if from != null else 0.0
		if not is_equal_approx(starts, stops) or (lod > 0 and starts <= 0.0):
			_fail("%s lod%d takes over at %.1f m, and the one before stops at %.1f" % [info["name"], lod, starts, stops])
		stops = float(to) if to != null else 0.0
		if (stops > starts) != (lod < LEVELS - 1):
			_fail("%s lod%d is drawn from %.1f m to %.1f" % [info["name"], lod, starts, stops])
		if mi.visibility_range_begin > maxf(starts - tall * 0.5 - 1.0, 0.0):
			_fail("%s lod%d: the engine draws it only from %.1f m" % [info["name"], lod, mi.visibility_range_begin])
		if mi.visibility_range_end > 0.0 and mi.visibility_range_end < stops + tall * 0.5 + 1.0:
			_fail("%s lod%d: the engine stops drawing it at %.1f m" % [info["name"], lod, mi.visibility_range_end])


## Fronts (clockwise, to Godot) face the way the normals do. By area: the author's
## coarser levels have slivers in them that do not, 1.4% of the bark at the most, and
## Godot's simplifier (LOD3) turns more of a thin limb round.
func _faces(mesh: ArrayMesh, s: int, called: String) -> void:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var good := 0.0
	var all := 0.0
	for i in range(0, idx.size(), 3):
		var face := (v[idx[i + 2]] - v[idx[i]]).cross(v[idx[i + 1]] - v[idx[i]])
		all += face.length()
		if face.dot(n[idx[i]] + n[idx[i + 1]] + n[idx[i + 2]]) >= 0.0:
			good += face.length()
	if good < all * (0.85 if called.contains("lod3") else 0.97):
		_fail("%s: only %.1f%% of it faces out" % [called, 100.0 * good / all])


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false
	var space := root.world_3d.direct_space_state
	for i in _trees.size():
		_solid(space, _trees[i], _infos[i])
	print("pines: %d trees, %s" % [_trees.size(), "all good" if _bad == 0 else "%d FAILED" % _bad])
	quit(1 if _bad > 0 else 0)
	return true


func _solid(space: PhysicsDirectSpaceState3D, tree: StaticBody3D, info: Dictionary) -> void:
	# The bark as drawn (its solid part and the furrowed skin over it), for rays to meet.
	var mesh := (tree.get_node("LOD0") as MeshInstance3D).mesh as ArrayMesh
	var bark := _wood(mesh)
	var worst := 0.0
	var roots := 0.0
	var sum := 0.0
	var n := 0
	for h: float in HEIGHTS:
		var mid := _axis(info, h)
		for k in 16:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 16.0)
			var from := mid + way * 1.2
			var seen := bark.intersect_ray(from, -way)
			var q := PhysicsRayQueryParameters3D.create(tree.position + from, tree.position + mid)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				_fail("%s: a ray at %.1f m went through the trunk" % [info["name"], h])
				continue
			# (A limb in the way is not the trunk's shape.)
			if seen.is_empty() or String((tree.shape_owner_get_owner(tree.shape_find_owner(hit["shape"])) as Node).name).begins_with("Limb"):
				continue
			var gap := absf(from.distance_to(seen["position"]) - (tree.position + from).distance_to(hit["position"]))
			var allowed := ROOTS if h < 0.7 else SLACK
			if gap > allowed:
				_fail("%s: at %.1f m, side %d, the bark is %.2f m from the middle and the shape %.2f" % [
					info["name"], h, k, 1.2 - from.distance_to(seen["position"]), 1.2 - (tree.position + from).distance_to(hit["position"])])
			if h > 0.7:
				worst = maxf(worst, gap)
			else:
				roots = maxf(roots, gap)
			sum += gap
			n += 1
	# Nowhere is there something to bump into that cannot be seen.
	var points := _points(mesh)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = cap
	var stood := 0
	var ghosts := 0
	for x in range(-24, 25):
		for z in range(-24, 25):
			var at := Vector3(x * 0.25, 0.95, z * 0.25)
			pq.transform = Transform3D(Basis.IDENTITY, tree.position + at)
			if space.intersect_shape(pq, 1).is_empty():
				continue
			stood += 1
			var near := false
			for p in points:
				var c := Vector3(at.x, clampf(p.y, at.y - 0.55, at.y + 0.55), at.z)
				if c.distance_to(p) < 0.35 + 0.25:
					near = true
					break
			if not near:
				ghosts += 1
	if ghosts > 0:
		_fail("%s: %d places blocked by nothing seen" % [info["name"], ghosts])
	if stood == 0:
		_fail("%s: nothing to walk into" % info["name"])
	print("%-15s trunk %d capsules, limbs %d, bark missed by %.3f m on average, %.3f at worst, %.3f among the roots" % [
		info["name"], (info["collision"]["trunk"] as Array).size(), (info["collision"]["limbs"] as Array).size(), sum / maxf(n, 1), worst, roots])


## The trunk's middle at a height, by its capsules.
func _axis(info: Dictionary, h: float) -> Vector3:
	for c: Dictionary in info["collision"]["trunk"]:
		var a := Vector3(c["a"][0], c["a"][1], c["a"][2])
		var b := Vector3(c["b"][0], c["b"][1], c["b"][2])
		if h <= b.y:
			return a.lerp(b, clampf((h - a.y) / (b.y - a.y), 0.0, 1.0))
	return Vector3(0, h, 0)


func _wood(mesh: ArrayMesh) -> TriangleMesh:
	var faces := PackedVector3Array()
	for s in 2:
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var out: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			# (Low down, of the barks' part of the atlas, and the trunk's own (its green is
			# how far out along a limb a vertex is) or a root's.)
			var own := maxf(out[idx[i]].g, maxf(out[idx[i + 1]].g, out[idx[i + 2]].g)) < 0.005
			if uv[idx[i]].x < 0.39 and v[idx[i]].y < 5.0 and (own or v[idx[i]].y < 0.8):
				faces.append_array([v[idx[i]], v[idx[i + 1]], v[idx[i + 2]]])
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	return tm


func _points(mesh: ArrayMesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in 2:
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size()):
			if v[i].y < 2.6 and v[i].y > -0.4:
				out.append(v[i])
	return out
