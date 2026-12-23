extends SceneTree

# BAKES THE FIRS' FAR CARDS FROM THEIR OWN MESHES, in the engine, so the card is
# the tree: the same leaves, the same colours, the same outline. (The user: "we
# need final tier billboard LODs to look and be lit more like real trees ... use
# 2K or higher textures for tree billboards".)
#
# For each fir (the sixteen trees, the four young ones, the four saplings:
# DATA_firs.gd), its nearest mesh is drawn square on from +Z, with no light at
# all, twice: once its plain colour (texture x tint x the mesh's own shade),
# once its normals (x across the card, y up it, z at the eye). What is drawn is
# the rectangle round the fir's card (DATA_firs.gd's CARDS), at twice the size
# its picture has on the sheet; tools/pack_tree_impostors.py brings them down,
# bleeds the colour out past the outline (so the mipmaps do not darken it) and
# sets them all on the one sheet, assets/fir/textures/impostors/
# fir_cards_{basecolor,normal}.png.
#
#   xvfb-run -a godot --path . --script res://tools/bake_tree_impostors.gd -- --out=/some/folder
#   python3 tools/pack_tree_impostors.py /some/folder assets/fir

const OVER := 2          # drawn this many times the size it is kept at
## THE LEAVES AS FULL AS THE MESH IS WHERE THE CARD TAKES OVER. SHADER_foliage
## leans on a leaf's alpha with distance (its `a = t.a * (1 + d / 40)`, to 2.6),
## so a tree sixty metres off is a good deal fuller than the same tree at arm's
## length; baked as at arm's length, the card was the thinner tree, and the
## crown lost a third of its leaves at the hand-over.
const ALPHA_LEAN := 1.0 + Flora.TREE_MESH_REACH / 40.0
## The bark's colour on a card. Not the near trees' own (0.5, 0.45, 0.4): a
## card takes no shadow, and its trunk stood sunlit and red-brown under a crown
## whose real trunk is in that crown's shade, lit by the sky. Greyer, then.
const CARD_BARK := Color(0.45, 0.47, 0.47)

const COLOUR := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_cut = 0.38;
uniform float alpha_lean = 1.0;
uniform bool shaded = true;
// (Drawn into a see-through viewport, an unlit colour comes out as the
// texture's own numbers: checked against the needle texture's mean. Nothing
// is to be turned to the screen's curve here.)
void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (t.a * alpha_lean < alpha_cut) { discard; }
	ALBEDO = t.rgb * tint * (shaded ? COLOR.rgb : vec3(1.0));
}
"""

const NORMALS := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float alpha_cut = 0.38;
uniform float alpha_lean = 1.0;
void fragment() {
	if (texture(albedo_tex, UV).a * alpha_lean < alpha_cut) { discard; }
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ALBEDO = n * 0.5 + 0.5;
}
"""

var _out := "."
var _view: SubViewport
var _cam: Camera3D
var _tree: MeshInstance3D
var _firs: Array = []
var _n := 0
var _at := 0
var _pass := 0
var _mats := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	_firs = Flora.FIRS + Flora.YOUNG_FIRS
	_view = SubViewport.new()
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
	var needles: Texture2D = load("res://assets/fir/textures/fir_atlas_basecolor.png")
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
				mat.set_shader_parameter("tint", CARD_BARK if part == "bark" else Flora.FIR_TINT)
				mat.set_shader_parameter("shaded", part != "bark")
			mat.set_shader_parameter("alpha_cut", 0.0 if part == "bark" else 0.38)
			mat.set_shader_parameter("alpha_lean", 1.0 if part == "bark" else ALPHA_LEAN)
			_mats[pass_name + part] = mat
	_stage()


func _stage() -> void:
	var fir: String = _firs[_at]
	var mesh := Flora._mesh_of("res://assets/fir/%s/%s_lod0.gltf" % [fir, fir])
	var card: Dictionary = Flora.FirData.CARDS[fir]
	var rows: Array = card["rows"]
	var rect: Array = card["rect"]
	var low := float(rows[0])
	var high := float(rows[8])
	_tree.mesh = mesh
	var pass_name := "colour" if _pass == 0 else "normal"
	# (A sapling is one surface, its stem drawn with its leaves.)
	if mesh.get_surface_count() > 1:
		_tree.set_surface_override_material(0, _mats[pass_name + "bark"])
		_tree.set_surface_override_material(1, _mats[pass_name + "needles"])
	else:
		_tree.set_surface_override_material(0, _mats[pass_name + "needles"])
	# (The card's own rectangle, exactly: what is drawn is what it will show.)
	_cam.size = high - low
	_cam.near = 0.1
	_cam.far = 400.0
	_cam.position = Vector3(0.0, (low + high) * 0.5, 200.0)
	_view.size = Vector2i(int(rect[2]) * OVER, int(rect[3]) * OVER)
	if _pass == 0:
		print("bake: %s %.2f m tall, drawn %d x %d" % [fir, high - low, _view.size.x, _view.size.y])


func _process(_d: float) -> bool:
	_n += 1
	if _n % 6 != 5:
		return false
	var fir: String = _firs[_at]
	_view.get_texture().get_image().save_png(_out.path_join("%s_%s.png" % [fir, "colour" if _pass == 0 else "normal"]))
	_pass += 1
	if _pass > 1:
		_pass = 0
		_at += 1
		if _at >= _firs.size():
			quit(0)
			return true
	_stage()
	return false
