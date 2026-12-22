extends SceneTree

# STEP TWO of the pine pack (tools/build_pines.py is step one, and says what the pack is
# and what was wrong with it): the arrays it left in the work folder made into Godot's
# own meshes, one set of materials, and a scene for each tree that can be dropped into
# any level as it is.
#
#   godot --headless --path . --script res://tools/build_pines.gd [-- --work=.bake/pines]
#
# For each tree, in assets/pine/<tree>/:
#   <tree>_lod0..3.res     ArrayMesh, its materials on it. Surface 0 is solid bark,
#                          surface 1 what has holes in it. (LOD3 is simplified here.)
#   <tree>_lod4.res        the billboard: one card, whose material is the same for all
#                          sixteen trees (SHADER_pine_billboard).
#   <tree>.tscn            a StaticBody3D: the five levels, handing over by distance, and
#                          capsules that follow the trunk (layer 1, as the ground is). Its
#                          metadata: `girth`, and `crown` (what of it gives shade: middle,
#                          how far up and down from there, how far to the side).

const OUT := "res://assets/pine/"
## Where each level hands over to the next, as shares of the tree's height.
const HAND_OVER := [0.8, 1.6, 2.6, 4.0]
## In LOD3: a limb with less bark than this is left off, one with more than that is a
## trunk, square metres; and how much of each has to go on facing outward.
const WOOD := 0.45
const TRUNK := 5.0
const OUTWARD := 0.75
## How far across the atlas the furrowed bark goes.
const FURROWED := 0.196
## Half the band two levels cross-dither over: SHADERINC_lod_fade's `lod_band`.
const BAND := 0.12

var _work := "res://.bake/pines"
var _bark: ShaderMaterial
var _needles: ShaderMaterial
var _board: ShaderMaterial


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--work="):
			_work = a.substr(7)
	var failed := false
	_bark = _material("SHADER_pine_bark", "pine_atlas", OUT + "MAT_pine_bark.tres")
	_needles = _material("SHADER_pine_needles", "pine_atlas", OUT + "MAT_pine_needles.tres")
	var trees: Array = JSON.parse_string(FileAccess.get_file_as_string(OUT + "manifest.json"))
	var across := PackedVector4Array()
	var up := PackedVector4Array()
	for info: Dictionary in trees:
		for v: Array in info["views"]:
			across.append(Vector4(v[0][0], v[0][1], v[0][2], v[0][3]))
			up.append(Vector4(v[1][0], v[1][1], v[1][2], v[1][3]))
	_board = _material("SHADER_pine_billboard", "pine_impostors", OUT + "MAT_pine_billboard.tres", {"views_across": across, "views_up": up})
	for kind in trees.size():
		var info: Dictionary = trees[kind]
		if not _tree(info, kind):
			push_error("build_pines: %s failed" % info["name"])
			failed = true
	print("pines: %d trees" % trees.size())
	quit(1 if failed else 0)


func _save(what: Resource, path: String, flags := 0) -> void:
	var err := ResourceSaver.save(what, path, flags)
	assert(err == OK, path)
	what.take_over_path(path)


func _material(shader: String, pictures: String, path: String, given := {}) -> ShaderMaterial:
	# (Made afresh, but what has been set by hand on the one there is kept.)
	var old: ShaderMaterial = load(path) if ResourceLoader.exists(path) else null
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	if old != null:
		for u: Dictionary in m.shader.get_shader_uniform_list():
			var was: Variant = old.get_shader_parameter(u["name"])
			if was != null and not String(u["name"]).ends_with("_tex"):
				m.set_shader_parameter(u["name"], was)
	for k: String in given:
		m.set_shader_parameter(k, given[k])
	m.set_shader_parameter("albedo_tex", load(OUT + "textures/%s_basecolor.png" % pictures))
	m.set_shader_parameter("normal_tex", load(OUT + "textures/%s_normal.png" % pictures))
	if ResourceLoader.exists(OUT + "textures/%s_orm.jpg" % pictures):
		m.set_shader_parameter("orm_tex", load(OUT + "textures/%s_orm.jpg" % pictures))
	if m.get_shader_parameter("lod_timed") == null:
		m.set_shader_parameter("lod_timed", true)       # (by the clock, SHADERINC_lod_fade)
	_save(m, path)
	return m


func _tree(info: Dictionary, kind: int) -> bool:
	var tree := String(info["name"])
	var dir := OUT + tree + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var blob := FileAccess.get_file_as_bytes(_work.path_join(tree + ".bin"))
	var layout: Array = JSON.parse_string(FileAccess.get_file_as_string(_work.path_join(tree + ".json")))
	if blob.is_empty() or layout == null:
		return false
	var meshes: Array[ArrayMesh] = []
	var counts: Array = []
	for lod in layout.size():
		var mesh := ArrayMesh.new()
		mesh.resource_name = "%s_lod%d" % [tree, lod]
		var parts: Array = layout[lod]
		for s in 2:
			_surface(mesh, blob, parts[s], [_bark, _needles][s] as Material, ["bark", "needles"][s], WOOD if lod == 3 and s == 0 else 0.0)
		meshes.append(mesh)
		counts.append((mesh.surface_get_array_index_len(0) + mesh.surface_get_array_index_len(1)) / 3)
	meshes.append(_card(info, kind))
	for lod in meshes.size():
		_save(meshes[lod], dir + "%s_lod%d.res" % [tree, lod], ResourceSaver.FLAG_COMPRESS)
	print("%-15s %s triangles, and a card (LOD3: %d wood)" % [tree, counts, meshes[3].surface_get_array_index_len(0) / 3])
	_scene(info, meshes, dir + tree + ".tscn")
	return true


## The billboard: a card as big as the tree is from its widest side. The shader has the
## rest (`views_across`, `views_up`): this says which kind it is, and which corner is which.
func _card(info: Dictionary, kind: int) -> ArrayMesh:
	var r := float(info["radius"])
	var low := float(info["views"][0][1][0])
	var high := float(info["views"][0][1][1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-r, low, 0), Vector3(r, low, 0), Vector3(r, high, 0), Vector3(-r, high, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var which := Vector2(kind, 0)
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([which, which, which, which])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.resource_name = "%s_lod4" % info["name"]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _board)
	mesh.surface_set_name(0, "billboard")
	mesh.custom_aabb = AABB(Vector3(-r, low, -r), Vector3(r * 2.0, high - low, r * 2.0))        # (it turns)
	return mesh


## `smallest`: simplified, without the limbs that have less bark than this (0: as it is).
func _surface(mesh: ArrayMesh, blob: PackedByteArray, part: Dictionary, mat: Material, called: String, smallest := 0.0) -> void:
	var take := func(key: String, wide: int) -> PackedFloat32Array:
		var at: Array = part[key]
		return blob.slice(int(at[0]), int(at[0]) + int(at[1]) * wide * 4).to_float32_array()
	var pos: PackedFloat32Array = take.call("pos", 3)
	var nrm: PackedFloat32Array = take.call("nrm", 3)
	var uv: PackedFloat32Array = take.call("uv", 2)
	var uv2: PackedFloat32Array = take.call("uv2", 2)
	var col: PackedFloat32Array = take.call("col", 4)
	var n := pos.size() / 3
	var v := PackedVector3Array(); v.resize(n)
	var vn := PackedVector3Array(); vn.resize(n)
	var vt := PackedVector2Array(); vt.resize(n)
	var vt2 := PackedVector2Array(); vt2.resize(n)
	var vc := PackedColorArray(); vc.resize(n)
	for i in n:
		v[i] = Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])
		vn[i] = Vector3(nrm[i * 3], nrm[i * 3 + 1], nrm[i * 3 + 2])
		vt[i] = Vector2(uv[i * 2], uv[i * 2 + 1])
		vt2[i] = Vector2(uv2[i * 2], uv2[i * 2 + 1])
		vc[i] = Color(col[i * 4], col[i * 4 + 1], col[i * 4 + 2], col[i * 4 + 3])
	var idx: Array = part["idx"]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = vn
	arrays[Mesh.ARRAY_TANGENT] = take.call("tan", 4)
	arrays[Mesh.ARRAY_TEX_UV] = vt
	arrays[Mesh.ARRAY_TEX_UV2] = vt2
	arrays[Mesh.ARRAY_COLOR] = vc
	arrays[Mesh.ARRAY_INDEX] = blob.slice(int(idx[0]), int(idx[0]) + int(idx[1]) * 4).to_int32_array()
	if smallest > 0.0:
		arrays = _simplified(arrays, smallest)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	var at := mesh.get_surface_count() - 1
	mesh.surface_set_material(at, mat)
	mesh.surface_set_name(at, called)


## Godot's own simplifier (it picks among the vertices there are), then only the vertices
## that are left. ONE LIMB AT A TIME: given the whole of a tree's wood it makes of a thin
## limb a flat strip that is inside out for half of its length. So each limb is brought
## down as far as it goes with `OUTWARD` of it still facing out, and the smallest are left
## off. THE TRUNK IS NOT TOUCHED (`TRUNK`, and the furrowed bark of its foot): it is what
## is seen most of, and build_pines.py's `thinned` has taken out what of it is hidden.
func _simplified(arrays: Array, smallest: float) -> Array:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var all: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Which limb each triangle is of: whatever hangs together, by where its corners are.
	var head := PackedInt32Array()
	var there := {}
	for i in v.size():
		var spot := v[i].snappedf(0.0005)
		if not there.has(spot):
			there[spot] = i
		head.append(there[spot])
	var top := func(i: int) -> int:
		while head[i] != i:
			i = head[i]
		return i
	for t in range(0, all.size(), 3):
		for k in [1, 2]:
			var x: int = top.call(all[t])
			var y: int = top.call(all[t + k])
			head[maxi(x, y)] = mini(x, y)
	var limbs := {}
	for t in range(0, all.size(), 3):
		var of: int = top.call(all[t])
		var list: PackedInt32Array = limbs.get(of, PackedInt32Array())
		list.append_array(all.slice(t, t + 3))
		limbs[of] = list
	var best := PackedInt32Array()
	for limb: PackedInt32Array in limbs.values():
		if (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[limb[0]].x < FURROWED:
			best.append_array(limb)
			continue
		var full := _facing(v, n, limb)
		if full.x < smallest:
			continue
		if full.x > TRUNK:
			best.append_array(limb)
			continue
		var kept := limb
		var im := ImporterMesh.new()
		var one := arrays.duplicate()
		one[Mesh.ARRAY_INDEX] = limb
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, one)
		im.generate_lods(60.0, 0.0, [])
		for i in im.get_surface_lod_count(0):
			var idx := im.get_surface_lod_indices(0, i)
			var now := _facing(v, n, idx)
			if now.y < OUTWARD or now.x < full.x * 0.6:
				break
			kept = idx
		best.append_array(kept)
	var slot := {}
	var idx := PackedInt32Array()
	for i in best:
		if not slot.has(i):
			slot[i] = slot.size()
		idx.append(slot[i])
	for sort in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
		var from: Variant = arrays[sort]
		var each := 4 if sort == Mesh.ARRAY_TANGENT else 1
		var to: Variant = from.duplicate()
		to.resize(slot.size() * each)
		for i: int in slot:
			for k in each:
				to[slot[i] * each + k] = from[i * each + k]
		arrays[sort] = to
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays


## How many square metres these triangles come to, and what share of it faces the way its
## normals do.
func _facing(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array) -> Vector2:
	var good := 0.0
	var all := 0.0
	for i in range(0, idx.size(), 3):
		var face := (v[idx[i + 2]] - v[idx[i]]).cross(v[idx[i + 1]] - v[idx[i]]) * 0.5
		all += face.length()
		if face.dot(n[idx[i]] + n[idx[i + 1]] + n[idx[i + 2]]) >= 0.0:
			good += face.length()
	return Vector2(all, good / maxf(all, 1e-9))


func _scene(info: Dictionary, meshes: Array[ArrayMesh], path: String) -> void:
	var tree := String(info["name"])
	var tall := float(info["height"])
	var body := StaticBody3D.new()
	body.name = tree.to_pascal_case()
	body.set_meta(&"girth", float(info["collision"]["girth"]))
	var shady: Dictionary = info["crown"]
	body.set_meta(&"crown", [Vector3(shady["middle"][0], shady["middle"][1], shady["middle"][2]), float(shady["half"]), float(shady["radius"])])
	for i in meshes.size():
		var mi := MeshInstance3D.new()
		mi.name = "LOD%d" % i
		mi.mesh = meshes[i]
		body.add_child(mi)
		mi.owner = body
		# The shader does the handing over, by the distance to the tree's foot. The
		# engine's own range only stops drawing what the shader would fold away, and
		# measures to the middle of the tree, not the foot: hence `spare`.
		var from := tall * float(HAND_OVER[i - 1]) if i > 0 else 0.0
		var to := tall * float(HAND_OVER[i]) if i < HAND_OVER.size() else 0.0
		var spare := tall * 0.6
		if from > 0.0:
			mi.visibility_range_begin = maxf(from * (1.0 - BAND) - spare, 0.0)
		if to > 0.0:
			mi.visibility_range_end = to * (1.0 + BAND) + spare
		mi.extra_cull_margin = 1.0            # (the wind takes it out of its box)
		if i == meshes.size() - 1:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hit: Dictionary = info["collision"]
	var lots := {"Trunk": hit["trunk"], "Stem": [], "Limb": hit["limbs"]}
	for stem: Array in hit["stems"]:
		(lots["Stem"] as Array).append_array(stem)
	for sort: String in lots:
		var n := 0
		for c: Dictionary in lots[sort]:
			var a := Vector3(c["a"][0], c["a"][1], c["a"][2])
			var b := Vector3(c["b"][0], c["b"][1], c["b"][2])
			var shape := CapsuleShape3D.new()
			shape.radius = float(c["radius"])
			shape.height = a.distance_to(b) + shape.radius * 2.0
			var cs := CollisionShape3D.new()
			cs.name = "%s%d" % [sort, n]
			cs.shape = shape
			cs.transform = Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), (a + b) * 0.5)
			body.add_child(cs)
			cs.owner = body
			n += 1
	var packed := PackedScene.new()
	packed.pack(body)
	_save(packed, path)
	body.free()
	# A SCENE PACKED WITH NO RENDERER LOSES ITS INSTANCE UNIFORMS (it is the renderer that
	# knows which there are), and says nothing: all the levels were drawn at once. So
	# they are written in by hand, as the editor would have.
	var text := FileAccess.get_file_as_string(path)
	for i in meshes.size():
		var head := text.find('[node name="LOD%d"' % i)
		var line := text.find("\n", head) + 1
		assert(head >= 0)
		var put := ""
		if i > 0:
			put += "instance_shader_parameters/lod_in = %s\n" % var_to_str(tall * float(HAND_OVER[i - 1]))
		if i < HAND_OVER.size():
			put += "instance_shader_parameters/lod_out = %s\n" % var_to_str(tall * float(HAND_OVER[i]))
		text = text.insert(line, put)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
