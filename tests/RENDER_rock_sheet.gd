extends SceneTree

# EVERY ROCK MODEL the cliffs and the cave are made of, on one sheet, each
# brought to the same height with its name and true size under it: the cliff
# block, the cliff kit, the boulders, and the dripstone the cave makes itself.
# All in one plain grey, so the shapes can be compared. To renders/rock_sheet.png.
#
#   godot --path . --script res://tests/RENDER_rock_sheet.gd

const COLS := 6
const CELL := Vector2(10.0, 11.5)
const FIT := 7.0

var _n := 0


func _initialize() -> void:
	var r := Node3D.new()
	root.add_child(r)
	var items: Array = []        # [name, mesh, note]
	items.append(["cliff_block", Flora._mesh_of(CliffRocks.BLOCK), "cliffs, cave mouth, cave"])
	for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/cliff/manifest.json")):
		var n: String = entry["name"]
		items.append([n, Flora._mesh_of("res://assets/cliff/%s/%s_lod0.gltf" % [n, n]), "cliffs, cave" if n in Cave.FURNISH_KIT else "cliffs"])
	for b in ["boulder_a", "boulder_b", "boulder_c", "boulder_d", "boulder_e"]:
		items.append([b, Flora._mesh_of("res://assets/boulder/%s/%s_lod0.gltf" % [b, b]), "ground"])
	for k in 4:
		items.append(["dripstone %d" % (k + 1), Cave._dripstone(0xD21B + k * 977), "made in code: cave"])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.48, 0.45)
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rows := ceili(float(items.size()) / float(COLS))
	for i in items.size():
		var mesh := items[i][1] as Mesh
		if mesh == null:
			print("rock sheet: no mesh for ", items[i][0])
			continue
		var box := mesh.get_aabb()
		var s := FIT / maxf(box.size.x, maxf(box.size.y, box.size.z))
		var cell := Vector3((float(i % COLS) - float(COLS - 1) * 0.5) * CELL.x, (float(rows - 1) * 0.5 - float(i / COLS)) * CELL.y, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		var turn := Basis(Vector3.UP, 0.6).scaled(Vector3.ONE * s)
		mi.transform = Transform3D(turn, cell + Vector3(0, 0.8, 0) - turn * box.get_center())
		r.add_child(mi)
		var label := Label3D.new()
		label.text = "%s\n%.1f x %.1f x %.1f m, %d tris\n%s" % [items[i][0], box.size.x, box.size.y, box.size.z, _tris(mesh), items[i][2]]
		label.font_size = 96
		label.pixel_size = 0.0055
		label.modulate = Color.BLACK
		label.outline_size = 0
		label.position = cell + Vector3(0, -4.4, 6.0)
		r.add_child(label)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 40, 0)
	sun.shadow_enabled = true
	r.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.8, 0.83, 0.86)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.52, 0.55)
	r.add_child(env)
	var cam := Camera3D.new()
	r.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(float(rows) * CELL.y + 1.0, (float(COLS) * CELL.x + 2.0) / 1.5)
	cam.look_at_from_position(Vector3(0, 0, 60), Vector3.ZERO)
	cam.make_current()


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func _process(_d: float) -> bool:
	_n += 1
	if _n == 8:
		root.get_viewport().get_texture().get_image().save_png("res://renders/rock_sheet.png")
		return true
	return false
