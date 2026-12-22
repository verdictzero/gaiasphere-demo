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
#                          surface 1 what has holes in it; lod3 is the billboards.
#   MAT_<tree>_billboard.tres
#   <tree>.tscn            a StaticBody3D: the four levels, handing over by distance, and
#                          capsules that follow the trunk (layer 1, as the ground is).

const OUT := "res://assets/pine/"
## Where each level hands over to the next, as shares of the tree's height.
const HAND_OVER := [1.0, 2.2, 4.5]
## Half the band two levels cross-dither over: SHADERINC_lod_fade's `lod_band`.
const BAND := 0.12

var _work := "res://.bake/pines"
var _bark: ShaderMaterial
var _needles: ShaderMaterial


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--work="):
			_work = a.substr(7)
	var failed := false
	_bark = _material("SHADER_pine_bark", "pine_atlas", OUT + "MAT_pine_bark.tres")
	_needles = _material("SHADER_pine_needles", "pine_atlas", OUT + "MAT_pine_needles.tres")
	var trees: Array = JSON.parse_string(FileAccess.get_file_as_string(OUT + "manifest.json"))
	for info: Dictionary in trees:
		if not _tree(info):
			push_error("build_pines: %s failed" % info["name"])
			failed = true
	print("pines: %d trees" % trees.size())
	quit(1 if failed else 0)


func _save(what: Resource, path: String, flags := 0) -> void:
	var err := ResourceSaver.save(what, path, flags)
	assert(err == OK, path)
	what.take_over_path(path)


func _material(shader: String, pictures: String, path: String) -> ShaderMaterial:
	# (Made afresh, but what has been set by hand on the one there is kept.)
	var old: ShaderMaterial = load(path) if ResourceLoader.exists(path) else null
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	if old != null:
		for u: Dictionary in m.shader.get_shader_uniform_list():
			var was: Variant = old.get_shader_parameter(u["name"])
			if was != null and not String(u["name"]).ends_with("_tex"):
				m.set_shader_parameter(u["name"], was)
	m.set_shader_parameter("albedo_tex", load(OUT + "textures/%s_basecolor.png" % pictures))
	m.set_shader_parameter("normal_tex", load(OUT + "textures/%s_normal.png" % pictures))
	if ResourceLoader.exists(OUT + "textures/%s_orm.jpg" % pictures):
		m.set_shader_parameter("orm_tex", load(OUT + "textures/%s_orm.jpg" % pictures))
	if m.get_shader_parameter("lod_timed") == null:
		m.set_shader_parameter("lod_timed", true)       # (by the clock, as the firs: SHADERINC_lod_fade)
	_save(m, path)
	return m


func _tree(info: Dictionary) -> bool:
	var tree := String(info["name"])
	var dir := OUT + tree + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var blob := FileAccess.get_file_as_bytes(_work.path_join(tree + ".bin"))
	var layout: Array = JSON.parse_string(FileAccess.get_file_as_string(_work.path_join(tree + ".json")))
	if blob.is_empty() or layout == null:
		return false
	var board := _material("SHADER_pine_billboard", "impostors/%s_impostor" % tree, dir + "MAT_%s_billboard.tres" % tree)
	var meshes: Array[ArrayMesh] = []
	for lod in layout.size():
		var mesh := ArrayMesh.new()
		mesh.resource_name = "%s_lod%d" % [tree, lod]
		var parts: Array = layout[lod]
		for s in parts.size():
			var mat: Material = board if parts.size() == 1 else ([_bark, _needles][s] as Material)
			_surface(mesh, blob, parts[s], mat, ["bark", "needles"][s] if parts.size() == 2 else "billboard")
		_save(mesh, dir + "%s_lod%d.res" % [tree, lod], ResourceSaver.FLAG_COMPRESS)
		meshes.append(mesh)
	_scene(info, meshes, dir + tree + ".tscn")
	return true


func _surface(mesh: ArrayMesh, blob: PackedByteArray, part: Dictionary, mat: Material, called: String) -> void:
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
	if called != "billboard":
		arrays[Mesh.ARRAY_TEX_UV2] = vt2
		arrays[Mesh.ARRAY_COLOR] = vc
	arrays[Mesh.ARRAY_INDEX] = blob.slice(int(idx[0]), int(idx[0]) + int(idx[1]) * 4).to_int32_array()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	var at := mesh.get_surface_count() - 1
	mesh.surface_set_material(at, mat)
	mesh.surface_set_name(at, called)


func _scene(info: Dictionary, meshes: Array[ArrayMesh], path: String) -> void:
	var tree := String(info["name"])
	var tall := float(info["height"])
	var body := StaticBody3D.new()
	body.name = tree.to_pascal_case()
	body.set_meta(&"girth", float(info["collision"]["girth"]))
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
	# knows which there are), and says nothing: all four levels were drawn at once. So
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
