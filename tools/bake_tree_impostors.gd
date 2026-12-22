extends SceneTree

# BAKES THE FIRS' FAR BILLBOARDS FROM THEIR OWN MESHES, in the engine, so the
# billboard is the tree: the same leaves, the same colours, the same outline.
# (The user: "we need final tier billboard LODs to look and be lit more like
# real trees ... use 2K or higher textures for tree billboards".)
#
# For each fir, its nearest mesh is drawn square on from +Z, with no light at
# all, twice: once its plain colour (texture x tint x the mesh's own shade),
# once its normals (x across the card, y up it, z at the eye). Each is drawn at
# twice the size it is kept at; tools/pack_tree_impostors.py brings them down,
# bleeds the colour out past the outline (so the mipmaps do not darken it) and
# writes assets/fir/textures/impostors/<fir>_impostor_{basecolor,normal}.png:
# ONE VIEW, 1024 x 2048 (the card's whole rectangle, whatever its shape).
#
#   xvfb-run -a godot --path . --script res://tools/bake_tree_impostors.gd -- --out=/some/folder
#   python3 tools/pack_tree_impostors.py /some/folder assets/fir/textures/impostors

# (The firs stood on the island until the pines of assets/pine took their place.)
const FIRS := ["fir_small_a", "fir_small_b", "fir_medium_a", "fir_medium_b",
		"fir_tall_a", "fir_tall_b", "fir_giant_a", "fir_giant_b"]

const TALL := 4096       # as drawn: twice what is kept, and as wide as the card is to its height

const COLOUR := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_cut = 0.38;
uniform bool shaded = true;
// (Drawn by the Compatibility renderer into a see-through viewport, an unlit
// colour comes out as the texture's own numbers: checked against the needle
// texture's mean. Nothing is to be turned to the screen's curve here.)
void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (t.a < alpha_cut) { discard; }
	ALBEDO = t.rgb * tint * (shaded ? COLOR.rgb : vec3(1.0));
}
"""

const NORMALS := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float alpha_cut = 0.38;
void fragment() {
	if (texture(albedo_tex, UV).a < alpha_cut) { discard; }
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ALBEDO = n * 0.5 + 0.5;
}
"""

var _out := "."
var _view: SubViewport
var _cam: Camera3D
var _tree: MeshInstance3D
var _n := 0
var _at := 0
var _pass := 0
var _mats := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_view = SubViewport.new()
	_view.size = Vector2i(TALL / 2, TALL)
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_view.add_child(_cam)
	_tree = MeshInstance3D.new()
	_view.add_child(_tree)
	var needles: Texture2D = load("res://assets/fir/textures/fir_branch_basecolor.png")
	var bark: Texture2D = load("res://assets/fir/textures/pine_bark_basecolor.jpg")
	# (The tints are the ones SCRIPT_flora.gd gives the near trees.)
	for pass_name: String in ["colour", "normal"]:
		for part: String in ["bark", "needles"]:
			var shader := Shader.new()
			shader.code = COLOUR if pass_name == "colour" else NORMALS
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("albedo_tex", bark if part == "bark" else needles)
			if pass_name == "colour":
				mat.set_shader_parameter("tint", Color(0.5, 0.45, 0.4) if part == "bark" else Color(0.62, 0.74, 0.62))
				mat.set_shader_parameter("shaded", part != "bark")
			mat.set_shader_parameter("alpha_cut", 0.0 if part == "bark" else 0.38)
			_mats[pass_name + part] = mat
	_stage()


func _stage() -> void:
	var fir: String = FIRS[_at]
	var mesh := Flora._mesh_of("res://assets/fir/%s/%s_lod0.gltf" % [fir, fir])
	var card := Flora._mesh_of("res://assets/fir/%s/%s_lod7_billboard.gltf" % [fir, fir])
	var box := card.get_aabb()
	_tree.mesh = mesh
	var pass_name := "colour" if _pass == 0 else "normal"
	_tree.set_surface_override_material(0, _mats[pass_name + "bark"])
	_tree.set_surface_override_material(1, _mats[pass_name + "needles"])
	# (The card's own rectangle, exactly: what is drawn is what it will show.)
	_cam.size = box.size.y
	_cam.near = 0.1
	_cam.far = 400.0
	_cam.position = Vector3(box.get_center().x, box.get_center().y, 200.0)
	_view.size = Vector2i(roundi(float(TALL) * box.size.x / box.size.y), TALL)
	if _pass == 0:
		print("bake: %s card %.2f x %.2f m, drawn %d x %d" % [fir, box.size.x, box.size.y, _view.size.x, _view.size.y])


func _process(_d: float) -> bool:
	_n += 1
	if _n % 6 != 5:
		return false
	var fir: String = FIRS[_at]
	_view.get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [fir, "colour" if _pass == 0 else "normal"]))
	_pass += 1
	if _pass > 1:
		_pass = 0
		_at += 1
		if _at >= FIRS.size():
			quit(0)
			return true
	_stage()
	return false
