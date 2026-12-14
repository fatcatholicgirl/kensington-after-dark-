## Runtime GLB loading (no editor import needed) + PS2-style material fix-up.
extends RefCounted

static var cache := {}
static var share := false        # game: parse each GLB once, hand out duplicates (shared meshes/materials, no mid-fight hitches)
static var scenes := {}

static func path_abs(rel: String) -> String:
	var p := ProjectSettings.globalize_path("res://" + rel)
	if FileAccess.file_exists(p):
		return p
	return OS.get_executable_path().get_base_dir().path_join(rel)

## res:// path when the file is in the project/pack, else the loose copy next to the exported exe (playtest build)
static func res_or_exe(rel: String) -> String:
	if FileAccess.file_exists("res://" + rel): return "res://" + rel
	return OS.get_executable_path().get_base_dir().path_join(rel)

## t93u: free the cached GLB templates (orphan nodes that own RenderingServer instances) while the
## servers are still alive. Called from main._exit_tree(). Orphan render nodes left until static
## teardown crashed the release export template at quit (0xc0000005); see also fx.gd casing GLB.
static func clear_cache() -> void:
	for k in scenes:
		var n = scenes[k]
		if is_instance_valid(n): n.free()
	scenes.clear()
	cache.clear()

static func load_glb(rel: String) -> Node3D:
	if share:
		if not scenes.has(rel):
			scenes[rel] = _load_glb(rel)
		return scenes[rel].duplicate()
	return _load_glb(rel)

static func _load_glb(rel: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path_abs(rel), st)
	if err != OK:
		push_error("GLB load failed: %s (%d)" % [rel, err])
		return Node3D.new()
	var n: Node3D = doc.generate_scene(st)
	fix_materials(n)
	return n

static func fix_materials(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var m = mi.mesh.surface_get_material(i)
			if m is BaseMaterial3D:
				var bm: BaseMaterial3D = m
				bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				var nm := bm.resource_name
				if bm.albedo_texture and not cache.has(bm.albedo_texture):
					var img := bm.albedo_texture.get_image()
					if img and not img.has_mipmaps():
						img.generate_mipmaps()
						var t := ImageTexture.create_from_image(img)
						cache[t] = true
						bm.albedo_texture = t
				if bm.emission_enabled and bm.emission_texture:
					bm.emission_energy_multiplier = 1.6
				if nm.ends_with("_add"):
					bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.no_depth_test = false
					bm.disable_receive_shadows = true
				if nm.ends_with("_unshaded"):
					bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				bm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	for c in n.get_children():
		fix_materials(c)

static func find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := find_skeleton(c)
		if s:
			return s
	return null

static func find_node(n: Node, name: String) -> Node:
	if n.name == name:
		return n
	for c in n.get_children():
		var r := find_node(c, name)
		if r:
			return r
	return null
