extends SceneTree

# WHAT THE GAME READS AS IT SETS ITSELF UP: the game's scene put in the tree and
# given a few frames, then every resource in the project asked whether it is in
# the cache. Those that are, and that the scene does not already name (it is read
# with them), are written to data/preload_list.txt, which the title reads in on
# other threads while the spinner goes round (SCRIPT_title_menu.gd), so that the
# scripts' own load() calls find them already there.
#
#   godot --headless --path . --script res://tests/LIST_preload.gd

const KINDS := ["glb", "gltf", "jpg", "png", "webp", "tres", "res", "tscn", "gdshader", "wav", "ogg", "mp3", "obj"]
var _scene: Node
var _frames := 0


func _initialize() -> void:
	var packed := load("res://scenes/SCENE_gaiasphere_demo.tscn") as PackedScene
	_scene = packed.instantiate()
	root.add_child(_scene)


func _walk(dir: String, out: PackedStringArray) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or d == "_inbox" or d == "tests" or d == "addons":
			continue
		if FileAccess.file_exists(dir.path_join(d).path_join(".gdignore")):
			continue
		_walk(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() in KINDS:
			out.append(dir.path_join(f))


func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	var named := {}
	for dep in ResourceLoader.get_dependencies("res://scenes/SCENE_gaiasphere_demo.tscn"):
		named[dep.get_slice("::", dep.get_slice_count("::") - 1)] = true
	var all := PackedStringArray()
	_walk("res://", all)
	var keep := PackedStringArray()
	var dirs := {}
	for p in all:
		if ResourceLoader.has_cached(p) and not named.has(p):
			keep.append(p)
			dirs[p.get_base_dir()] = true
	# (A model read for its mesh and let go is no longer in the cache: every
	# model in a folder something was read from is taken as read too.)
	for p in all:
		if p.get_extension() in ["glb", "gltf"] and dirs.has(p.get_base_dir()) and not p in keep and not named.has(p):
			keep.append(p)
	keep.sort()
	var f := FileAccess.open("res://data/preload_list.txt", FileAccess.WRITE)
	f.store_string("\n".join(keep) + "\n")
	f.close()
	print("preload list: %d of %d resources" % [keep.size(), all.size()])
	return true
