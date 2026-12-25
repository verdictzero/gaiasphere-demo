@tool
extends EditorScenePostImport

# WHAT A CREATURE'S GLB CANNOT SAY FOR ITSELF, set as it is imported (the angler
# bass, the mothman; named in their .glb.import as the import script):
#
#   which clips go round    glTF has no word for it; the NOTES.md beside each
#                           model lists them, and they are named here
#   hard-edged pixels       their 512 px atlases are drawn to be seen unsmoothed
#   the glow                full strength, so what lights up does in the dark

const ROUND := ["Idle", "Swim", "Dart", "Bait", "Crawl", "Walk", "Hover", "Fly", "Glide"]


func _post_import(scene: Node) -> Object:
	for p: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		for clip in p.get_animation_list():
			p.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if String(clip) in ROUND else Animation.LOOP_NONE
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null:
				continue
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			m.vertex_color_use_as_albedo = true
			m.emission_energy_multiplier = 2.0
	return scene
