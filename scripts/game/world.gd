## AF-7 Phase 1A.2: the open-world Kensington map (--mode=open), Philly street rebuild.
## Layout is generated offline (tools/build_world.py + tools/build_philly.py -> data/world*.json, layout v2).
## Streaming: every 96 m chunk = MultiMesh per model (7-value inst with y), one rowhouse MultiMesh (facade shader),
## one mesh per surface material (sidewalk plateaus, curb faces, alleys, mass/yard prisms) and ONE StaticBody with
## the matching BoxShapes, stoop/curb ramps and the plateau ConcavePolygonShape. Built max one per frame inside R_LOAD.
## Far view = per-chunk impostor prisms shown only beyond R_LOAD. No invisible walls anywhere (--audit checks it).
extends Node3D
const AS = preload("res://scripts/assets.gd")
const BLOCKS = preload("res://scripts/game/blocks.gd")

var career = preload("res://scripts/game/career.gd").new()
var R_LOAD := 165.0
var R_DROP := 215.0
var LAMP_POOL := 8
const STRONG = preload("res://scripts/game/strongholds.gd")
var patrols
const POP = preload("res://scripts/game/population.gd")
const RAIDS = preload("res://scripts/game/raids.gd")
const MISSIONS = preload("res://scripts/game/missions.gd")
var raids                    # t91u row-house raids (raids.gd)
var missions                 # t108u block missions (missions.gd)
var strong
var pop                      # 1D residents + Afflicted (population.gd)
static var SAVE := "user://save/kad_save_v3.json"   # 1A.3 map cut: v1 saves belong to the old traced map
## t98u: test runs (any launch arg besides --mode / --windowed, or --savedir=X) save under user://testsave*/ (main.gd)
static var SAVE_DIR := "user://save"
const PROPS := ["rh_trash_can", "rh_trash_bag", "prop_trash_bags", "rh_dumpster", "rh_recycle_bin", "rh_mailbox_usps", "prop_news_box", "grass_tufts", "rubble_wood", "rubble_concrete"]

var transit
var traffic
var city = preload("res://scripts/game/city.gd").new()
var L
var W: Dictionary
var CH := 96.0
var chunks: Dictionary = {}
var live := {}
var chunk_centers := {}
var stream_last: Array = []
var stream_slack := 0.0
var textures := {}
var horizontal_materials := {}
var detail_index := 0
var active_lamps := 8
var parts := {}            # model -> [[Mesh, Transform3D], ...]
var lamp_grid := {}        # "i,j" -> [Vector3 head]
var pool: Array = []
var blocks
var t_lamp := 0.0
var t_blk := 0.0
var t_save := 0.0
var st_pending := ""
var play_time := 0.0
var menu_t := 0.0
var focus := Vector3.ZERO
var built_total := 0
var mat := {}
var walk = null
var walk_kind := "el"
var ka_station_xf := Transform3D()     # t112u: audit volume for the K&A headhouse
var daysky := "--daysky" in OS.get_cmdline_user_args()   # t111u test hook: overcast daytime look (screenshots only, no rain)
var aerial: Array = []     # [x, z, h, yaw_deg, pitch_deg] fixed camera (overview shots)
var house_mesh: ArrayMesh
var net_client := false     # t96u co-op client: static map + visuals only, the host runs every NPC and the save
var foci: Array = []        # t96u: every player position (strongholds man / wake / secure around any of them)
var imps: Array = []
const NO_COL := ["light_pool", "contact", "cornice", "arm_light", "el_light", "awning_g", "awning_r", "awning_w", "awning_b", "awning_y", "awning_k", "wire", "grass_tufts", "crosswalk", "cwbar", "ka_zebra", "treepit", "el_deck",
	"winac", "sneakers", "steam", "shaft", "rh_manhole", "dec", "graf", "ka_blades", "ka_signal", "rh_storm_drain"]   # t111u: K&A column signs ride the column's box   # 1A.3 grime: flat decals / wall tags / overhead details

# ------------------------------------------------------------------ build
func build(level) -> void:
	L = level
	net_client = L.main != null and L.main.net != null and L.main.net.role == "client"
	if L.main and L.main.has_method("_arg"):     # perf knobs: --lamps=N  --rload=metres
		LAMP_POOL = clampi(int(L.main._arg("lamps", str(LAMP_POOL))), 0, 32)
		R_LOAD = maxf(120.0, float(L.main._arg("rload", str(R_LOAD))))
		R_DROP = R_LOAD + 50.0
	active_lamps = LAMP_POOL
	W = _json("data/world.json")
	var lay: Dictionary = city.layout(self)
	CH = float(lay.chunk)
	chunks = lay.chunks
	# Avoid allocating and parsing the same grid coordinates every frame.
	for key in chunks:
		var ij = key.split(",")
		chunk_centers[key] = Vector2((float(ij[0]) + 0.5) * CH, (float(ij[1]) + 0.5) * CH)
	blocks = BLOCKS.new()
	blocks.setup(W)
	L._environment(true)
	var moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.6, 0.85); moon.light_energy = 0.22; moon.shadow_enabled = false
	if daysky: _day_env(moon)
	moon.rotation_degrees = Vector3(-52, 35, 0)
	add_child(moon)
	_materials()
	city.materials(self)
	_ground()
	_impostors()
	if city.enabled:
		for faces in lay.get("skyline", {}).values():
			add_child(_tri_mesh(faces, mat.imp))
	_stations()
	if not city.lanes.is_empty() and "--notraffic" not in OS.get_cmdline_user_args():
		traffic = preload("res://scripts/game/traffic.gd").new()
		add_child(traffic)
		traffic.setup(self,city.lanes)
	_garage()
	_ave_lines()
	_lamp_index()
	for i in LAMP_POOL:
		var l = SpotLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.26); l.light_energy = 2.6; l.spot_range = 12.0; l.spot_angle = 56.0     # 1A.3: dim sodium orange
		l.spot_attenuation = 1.1; l.shadow_enabled = false; l.visible = false
		add_child(l)
		l.rotation_degrees = Vector3(-90, 0, 0)
		pool.append(l)
	strong = STRONG.new()
	strong.setup(self, L)
	raids = RAIDS.new()
	raids.setup(self, L)
	missions = MISSIONS.new()
	missions.setup(self, L)
	if not "--noresidents" in OS.get_cmdline_user_args() and not net_client:     # 1D residents + Afflicted: ON by default (--noresidents = off, A/B perf)
		pop = POP.new()
		pop.setup(self, L)
	var sp: Array = W.spawn
	var t: Array = W.el_frame.t
	L._spawn_player(Vector3(sp[0], 0.05, sp[1]), atan2(t[0], t[1]))
	var side = Vector3(t[0], 0, t[1]).cross(Vector3.UP)
	if net_client:      # t96u: Choi + Miller belong to the host's world (they show up as replicated ghosts)
		if not daysky: L._rain()
		L.audio.ambience("rain_loop", -14)
		focus = L.player.position
		_stream(true)
		L.hud.objective = "CO-OP: liberate blocks together. Partner is the cyan dot. Down? Partner holds G."
		return
	patrols = preload("res://scripts/game/patrols.gd").new()
	patrols.setup(self, L)
	var choi = L.spawn_npc("v3_choi", "mp5", "squad", "squad", L.player.position - Vector3(t[0], 0, t[1]) * 2.0 + side * 1.4, atan2(t[0], t[1]))
	choi.follow_slot = Vector3(-1.6, 0, 1.8)
	var miller = L.spawn_npc("v3_miller", "fn_fal", "squad", "squad", L.player.position - Vector3(t[0], 0, t[1]) * 2.4 - side * 1.4, atan2(t[0], t[1]))
	miller.follow_slot = Vector3(1.7, 0, 2.4)
	if not daysky: L._rain()
	L.audio.ambience("rain_loop", -14)
	focus = L.player.position
	_stream(true)
	L.hud.objective = "Explore Kensington. Scout the blocks. [M] territory map"

func _json(rel: String) -> Dictionary:
	var s := FileAccess.get_file_as_string(AS.path_abs(rel))
	var d = JSON.parse_string(s)
	if d == null:
		push_error("world: cannot parse " + rel)
		return {}
	return d

func _tex(name: String) -> Texture2D:
	return _tex_rel("assets/env/%s.png" % name)

func _tex_rel(rel: String) -> Texture2D:
	if textures.has(rel): return textures[rel]
	var img = Image.load_from_file(AS.path_abs(rel))
	img.generate_mipmaps()
	var tex = ImageTexture.create_from_image(img)
	textures[rel] = tex
	return tex

func _tri_mat(tex: String, sc: float, col: Color) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_texture = _tex(tex); m.albedo_color = col
	m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * sc
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 0.92
	return m

func _flat(c: Color, cull_off := false) -> StandardMaterial3D:
	var m = StandardMaterial3D.new(); m.albedo_color = c; m.roughness = 0.9
	if cull_off: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _materials() -> void:
	mat.brick = _tri_mat("tile_rh_brick", 0.22, Color(0.78, 0.7, 0.66))
	mat.brick_dark = _tri_mat("tile_rh_brick", 0.16, Color(0.42, 0.38, 0.4))
	mat.concrete = _tri_mat("tile_rh_concrete", 0.2, Color(0.62, 0.62, 0.63))
	mat.asphalt = _tri_mat("tile_rh_asphalt", 0.16, Color(0.25, 0.25, 0.265))   # t112u: darker + smoother (linear mips, less speckle) per the K&A refs
	mat.asphalt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# surface materials named exactly like the layout's tris keys
	mat.sidewalk = _tri_mat("tile_rh_sidewalk", 0.42, Color(0.92, 0.9, 0.86))
	mat.sidewalk_brick = _tri_mat("tile_rh_brick", 0.55, Color(0.8, 0.58, 0.5))
	mat.curb = _tri_mat("tile_rh_concrete", 0.6, Color(1.0, 1.0, 0.97))
	mat.alley = _tri_mat("tile_rh_concrete", 0.3, Color(0.36, 0.36, 0.38))
	mat.dirt = _tri_mat("tile_rh_concrete", 0.2, Color(0.4, 0.33, 0.25))
	mat.grass = _tri_mat("tile_rh_sidewalk", 0.25, Color(0.24, 0.34, 0.2))
	mat.mass = _tri_mat("tile_rh_brick", 0.22, Color(0.56, 0.42, 0.38))
	mat.yardwall = _tri_mat("tile_rh_brick", 0.3, Color(0.6, 0.48, 0.43))
	mat.roof = _tri_mat("tile_rh_concrete", 0.2, Color(0.15, 0.14, 0.15))
	mat.imp = _tri_mat("tile_rh_brick", 0.16, Color(0.34, 0.28, 0.28))
	for k in ["brick_dark", "sidewalk", "sidewalk_brick", "curb", "alley", "dirt", "grass", "mass", "yardwall", "roof", "imp"]:
		mat[k].cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.trunk = _flat(Color(0.22, 0.16, 0.12))
	mat.leaf = _flat(Color(0.12, 0.2, 0.11)); mat.leaf.roughness = 1.0
	mat.marble = _flat(Color(0.8, 0.79, 0.75))
	mat.pole = _flat(Color(0.2, 0.16, 0.12))
	mat.wire = _flat(Color(0.04, 0.04, 0.04), true)
	mat.hydrant = _flat(Color(0.8, 0.3, 0.16))      # t111u: orange-red (K&A refs)
	mat.soil = _flat(Color(0.13, 0.1, 0.08))
	mat.kiosk = _tri_mat("tile_rh_concrete", 0.4, Color(0.55, 0.57, 0.56))
	mat.kiosk_trim = _flat(Color(0.12, 0.3, 0.22))
	mat.line_y = _flat(Color(0.5, 0.43, 0.18)); mat.line_w = _flat(Color(0.52, 0.52, 0.5))
	var cw = StandardMaterial3D.new(); cw.albedo_texture = _tex_rel("assets/kad/crosswalk.png")
	cw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; cw.alpha_scissor_threshold = 0.5
	cw.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS; cw.cull_mode = BaseMaterial3D.CULL_DISABLED; cw.roughness = 0.8
	mat.crosswalk = cw
	mat.ka_zebra = _flat(Color(0.8, 0.8, 0.78)); mat.ka_zebra.roughness = 0.75      # t111u: clean wide zebra bars at K&A
	# 1A.3 grime materials: alpha-cut ground decals (matte), wall tags, window AC, sneakers, steam + light shafts
	var dsh = Shader.new(); dsh.code = FileAccess.get_file_as_string(AS.path_abs("shaders/kad_decal.gdshader"))
	var dm = ShaderMaterial.new(); dm.shader = dsh
	dm.set_shader_parameter("atlas", _tex_rel("assets/kad/decals.png")); dm.set_shader_parameter("grid", Vector2(4, 2)); dm.set_shader_parameter("axis", 1); dm.set_shader_parameter("k", 0.85)
	mat.decal = dm
	var gm = ShaderMaterial.new(); gm.shader = dsh
	gm.set_shader_parameter("atlas", _tex_rel("assets/kad/graffiti_atlas.png")); gm.set_shader_parameter("grid", Vector2(3, 2)); gm.set_shader_parameter("axis", 2); gm.set_shader_parameter("k", 0.72)
	mat.graf = gm
	mat.winac = _flat(Color(0.52, 0.52, 0.48)); mat.winac_grille = _flat(Color(0.2, 0.2, 0.2))
	mat.sneaker = _flat(Color(0.85, 0.85, 0.82)); mat.sneaker_lace = _flat(Color(0.05, 0.05, 0.05), true)
	var stm = StandardMaterial3D.new(); stm.albedo_texture = _tex_rel("assets/kad/steam.png"); stm.albedo_color = Color(0.75, 0.72, 0.68, 0.55)
	stm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; stm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; stm.cull_mode = BaseMaterial3D.CULL_DISABLED
	stm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.steam = stm
	var shm = StandardMaterial3D.new(); shm.vertex_color_use_as_albedo = true; shm.albedo_color = Color(0.55, 0.5, 0.42, 1.0)
	shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; shm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shm.cull_mode = BaseMaterial3D.CULL_DISABLED; shm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.shaft = shm
	for a in ["g", "r", "w", "b", "y", "k"]:
		var am = StandardMaterial3D.new(); am.albedo_texture = _tex_rel("assets/kad/awning_%s.png" % a)
		am.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS; am.cull_mode = BaseMaterial3D.CULL_DISABLED; am.roughness = 0.95
		mat["awning_" + a] = am
	var sh = Shader.new(); sh.code = FileAccess.get_file_as_string(AS.path_abs("shaders/kad_house.gdshader"))
	var hm = ShaderMaterial.new(); hm.shader = sh
	hm.set_shader_parameter("city_fronts", city.enabled)
	hm.set_shader_parameter("atlas", _tex_rel("assets/kad/facade_atlas.png"))
	hm.set_shader_parameter("emis", _tex_rel("assets/kad/facade_emis.png"))
	hm.set_shader_parameter("bdetail", _tex_rel("assets/kad/brick_detail.png"))      # t110u: world-aligned brick relief, masked by the atlas alpha
	hm.set_shader_parameter("nvar", 104.0); hm.set_shader_parameter("rows", 13.0)      # t111u: 8 x 13 atlas (K&A cells 96-103)
	if daysky: hm.set_shader_parameter("emis_k", 0.45)
	hm.set_shader_parameter("brick", _tex("tile_rh_brick"))
	hm.set_shader_parameter("roof", _tex("tile_rh_concrete"))
	mat.house = hm
	house_mesh = _house_mesh()

## unit rowhouse box: x -0.5..0.5, y 0..1, z -1..0; front face (z = 0) carries COLOR.r = 1 and UV (v = 0 at the cornice)
func _house_mesh(front_only := false) -> ArrayMesh:
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces = [
		[Vector3(0, 0, 1), [Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)], 1.0],
		[Vector3(0, 0, -1), [Vector3(0.5, 0, -1), Vector3(-0.5, 0, -1), Vector3(-0.5, 1, -1), Vector3(0.5, 1, -1)], 0.0],
		[Vector3(1, 0, 0), [Vector3(0.5, 0, 0), Vector3(0.5, 0, -1), Vector3(0.5, 1, -1), Vector3(0.5, 1, 0)], 0.0],
		[Vector3(-1, 0, 0), [Vector3(-0.5, 0, -1), Vector3(-0.5, 0, 0), Vector3(-0.5, 1, 0), Vector3(-0.5, 1, -1)], 0.0],
		[Vector3(0, 1, 0), [Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0), Vector3(0.5, 1, -1), Vector3(-0.5, 1, -1)], 0.0]]
	for f in faces:
		if front_only and f[2] == 0.0: continue
		var q: Array = f[1]
		for j in [0, 2, 1, 0, 3, 2]:
			var v: Vector3 = q[j]
			st.set_color(Color(f[2], 0, 0)); st.set_normal(f[0]); st.set_uv(Vector2(v.x + 0.5, 1.0 - v.y))
			st.add_vertex(v)
	var m: ArrayMesh = st.commit()
	m.surface_set_material(0, mat.house)
	return m

# ------------------------------------------------------------------ static pieces
# All horizontal faces have unit Y weight in Godot's triplanar material.
# Use the same world XZ coordinates with one texture sample instead of three.
const ROOF_TONES := {"citytop": Color(.23,.22,.225), "top_gray": Color(.505,.49,.47), "top_pale": Color(.855,.84,.805)}
const FLAT_TILES := ["roof", "sidewalk", "sidewalk_brick", "earth", "green", "paving", "walk"]

func _horizontal_material(base: StandardMaterial3D) -> StandardMaterial3D:
	if not horizontal_materials.has(base):
		var tile: StandardMaterial3D = base.duplicate()
		tile.uv1_world_triplanar = false
		tile.uv1_triplanar = false
		horizontal_materials[base] = tile
	return horizontal_materials[base]

func _pave(mi: MeshInstance3D, plane: PlaneMesh) -> void:
	var arrays := plane.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv := PackedVector2Array()
	for v in points:
		var pos: Vector3 = mi.transform * v
		uv.append(Vector2(pos.x, pos.z))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = mesh
	mi.material_override = _horizontal_material(mat.asphalt)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _ground() -> void:
	var b: Array = _bounds(W.skyline_outer)
	var cx = (b[0] + b[2]) * 0.5; var cz = (b[1] + b[3]) * 0.5
	var sx = b[2] - b[0] + 400.0; var sz = b[3] - b[1] + 400.0
	var mi = MeshInstance3D.new()
	var pm = PlaneMesh.new(); pm.size = Vector2(sx, sz)
	mi.position = Vector3(cx, 0, cz)
	_pave(mi, pm)
	add_child(mi)
	var sb = StaticBody3D.new(); var cs = CollisionShape3D.new(); var bs = BoxShape3D.new()
	bs.size = Vector3(sx, 1.0, sz); cs.shape = bs; sb.add_child(cs); sb.position = Vector3(cx, -0.5, cz)
	add_child(sb)
	ground_mi = mi; ground_cs = cs

func _bounds(poly: Array) -> Array:
	var r = [1e9, 1e9, -1e9, -1e9]
	for p in poly:
		r[0] = min(r[0], p[0]); r[1] = min(r[1], p[1]); r[2] = max(r[2], p[0]); r[3] = max(r[3], p[1])
	return r

func _pv(poly: Array) -> PackedVector2Array:
	var a := PackedVector2Array()
	for p in poly: a.append(Vector2(p[0], p[1]))
	return a

func _cap(st: SurfaceTool, poly: PackedVector2Array, y: float) -> int:
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		return 0
	for k in range(0, idx.size(), 3):
		for j in [0, 2, 1]:
			var q: Vector2 = poly[idx[k + j]]
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(q.x, y, q.y))
	return idx.size() / 3

func _walls(st: SurfaceTool, poly: PackedVector2Array, y0: float, y1: float, outward := true) -> void:
	var n := poly.size()
	for i in n:
		var a: Vector2 = poly[i]; var b: Vector2 = poly[(i + 1) % n]
		var d2 := b - a
		if d2.length() < 0.01: continue
		var n2 := Vector2(-d2.y, d2.x).normalized()
		var inside := Geometry2D.is_point_in_polygon((a + b) * 0.5 + n2 * 0.05, poly)
		if inside == outward: n2 = -n2
		var nrm = Vector3(n2.x, 0, n2.y)
		for v in [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y0, a.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]:
			st.set_normal(nrm); st.add_vertex(v)

func _mesh_node(st: SurfaceTool, m: Material, col_shape := false) -> MeshInstance3D:
	var mesh = st.commit()
	var mi = MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if col_shape and mesh.get_surface_count() > 0:
		var sb = StaticBody3D.new(); var cs = CollisionShape3D.new(); cs.shape = mesh.create_trimesh_shape()
		sb.add_child(cs); mi.add_child(sb)
	return mi

func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q: Vector2 = p[i]; var r: Vector2 = p[(i + 1) % p.size()]
		a += q.x * r.y - r.x * q.y
	return a * 0.5

## t111u --daysky: flat overcast daylight (pale grey sky, bright cool ambient, light haze). Test/screenshot hook only.
func _day_env(sun: DirectionalLight3D) -> void:
	var e: Environment = L.env
	e.sky = null; e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.74, 0.76, 0.78)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.84, 0.86, 0.88); e.ambient_light_energy = 0.98
	e.fog_mode = Environment.FOG_MODE_DEPTH; e.fog_light_color = Color(0.72, 0.74, 0.76); e.fog_density = 0.7
	e.fog_depth_begin = 60.0; e.fog_depth_end = 420.0; e.fog_depth_curve = 1.2; e.fog_sky_affect = 1.0
	e.tonemap_exposure = 1.0; e.adjustment_saturation = 0.82
	sun.light_color = Color(1.0, 0.98, 0.94); sun.light_energy = 0.6; sun.rotation_degrees = Vector3(-58, 25, 0)

func _stations() -> void:
	transit = preload("res://scripts/game/transit.gd").new()
	add_child(transit)
	transit.setup(self)
	var t: Array = W.el_frame.t; var n: Array = W.el_frame.n
	var tv = Vector3(t[0], 0, t[1]); var nv = Vector3(n[0], 0, n[1])
	var lat: float = W.get("el_col_lateral", 7.0)
	for i in W.stations.size():
		var s: Array = W.stations[i]
		var nm: String = W.station_names[i] if i < W.station_names.size() else "STATION"
		var p = Vector3(s[0], 0, s[1])
		var a = Vector3(W.el_frame.a[0], 0, W.el_frame.a[1])
		p = a + tv * clampf((p - a).dot(tv), 0.0, float(W.el_frame.len))
		if nm == "ALLEGHENY" and W.has("ka_station"):
			# t111u: K&A headhouse set piece (brick-banded piers, green windows, teal truss canopy, side stair); BoxShapes in the layout
			var ks: Array = W.ka_station      # [s, l]
			var hn: Node3D = AS.load_glb("assets/env/ka_station.glb")
			hn.position = a + tv * float(ks[0]) + nv * float(ks[1])
			hn.rotation.y = atan2(-tv.z, tv.x)
			ka_station_xf = Transform3D(Basis(Vector3.UP, hn.rotation.y), hn.position)
			for mi in hn.find_children("*", "MeshInstance3D", true, false):
				transit.clear_canopy(mi)
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				(mi as MeshInstance3D).visibility_range_end = 420.0
			add_child(hn)
			for k in 2:
				var sl = OmniLight3D.new(); sl.light_color = Color(0.85, 0.95, 0.8); sl.light_energy = 1.4; sl.omni_range = 13.0
				sl.position = hn.position + tv * (4.0 + k * 10.0) - nv * 6.5 + Vector3(0, 5.0, 0)   # t112u: under the body, over the sidewalk
				sl.distance_fade_enabled = true; sl.distance_fade_begin = 70.0; sl.distance_fade_length = 20.0
				add_child(sl)
			continue
		for sd in [-1.0, 1.0]:
			var lb = Label3D.new()
			lb.text = "%s  STATION" % nm
			lb.font_size = 64; lb.pixel_size = 0.012; lb.outline_size = 10
			lb.modulate = Color(0.95, 0.92, 0.8); lb.outline_modulate = Color(0.05, 0.07, 0.2)
			lb.position = p + nv * sd * (lat + 0.6) + Vector3(0, 7.0, 0)
			lb.rotation.y = atan2(nv.x * sd, nv.z * sd)
			lb.visibility_range_end = 140.0
			add_child(lb)
		var l = OmniLight3D.new()
		l.light_color = Color(0.45, 0.95, 0.65); l.light_energy = 1.6; l.omni_range = 11.0
		l.position = p + Vector3(0, 5.6, 0); l.distance_fade_enabled = true; l.distance_fade_begin = 70.0; l.distance_fade_length = 20.0
		add_child(l)
	# stair kiosks on the Kensington Ave sidewalk (their BoxShapes live in the chunk layout, same size)
	for k in W.get("kiosks", []):
		var bas = Basis(Vector3.UP, k[2])
		var mi = MeshInstance3D.new(); var bm = BoxMesh.new(); bm.size = Vector3(k[3], k[4], k[5])
		mi.mesh = bm; mi.material_override = mat.kiosk
		mi.position = Vector3(k[0], k[6] + k[4] * 0.5, k[1]); mi.basis = bas
		mi.visibility_range_end = 170.0
		add_child(mi)
		var tr = MeshInstance3D.new(); var tm = BoxMesh.new(); tm.size = Vector3(k[3] + 0.1, 0.35, k[5] + 0.1)
		tr.mesh = tm; tr.material_override = mat.kiosk_trim
		tr.position = Vector3(k[0], k[6] + k[4] - 0.17, k[1]); tr.basis = bas
		tr.visibility_range_end = 170.0
		add_child(tr)
		var lb = Label3D.new(); lb.text = "TIOGA   /   M" if city.enabled else "EL  TRAIN"; lb.font_size = 40; lb.pixel_size = 0.008; lb.outline_size = 6
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lb.modulate = Color(0.9, 0.95, 1.0)
		lb.position = Vector3(k[0], k[6] + k[4] + 0.35, k[1]); lb.visibility_range_end = 80.0
		add_child(lb)

## faded markings on Kensington Ave: double yellow centre line + dashed white lane lines (residential streets: none, like Philly)
func _ave_lines() -> void:
	var a = Vector3(W.el_frame.a[0], 0.006, W.el_frame.a[1]); var tv = Vector3(W.el_frame.t[0], 0, W.el_frame.t[1]); var nv = Vector3(W.el_frame.n[0], 0, W.el_frame.n[1])
	var ln: float = W.el_frame.len
	var sty = SurfaceTool.new(); sty.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stw = SurfaceTool.new(); stw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad = func(st: SurfaceTool, s0: float, s1: float, l0: float, l1: float):
		var q = [a + tv * s0 + nv * l0, a + tv * s1 + nv * l0, a + tv * s1 + nv * l1, a + tv * s0 + nv * l1]
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP); st.add_vertex(q[j])
	var s := -50.0
	while s < ln + 50.0:
		var e = minf(s + 40.0, ln + 50.0)
		quad.call(sty, s, e, -0.2, -0.08); quad.call(sty, s, e, 0.08, 0.2)
		s = e
	s = -50.0
	while s < ln + 50.0:
		for l in [-3.6, 3.6]:
			quad.call(stw, s, s + 3.0, l - 0.06, l + 0.06)
		s += 9.0
	for pr in [[sty, mat.line_y], [stw, mat.line_w]]:
		var mi = MeshInstance3D.new(); mi.mesh = pr[0].commit(); mi.material_override = pr[1]
		mi.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

## far silhouettes: one impostor mesh per chunk, visible only beyond the chunk load radius
func _impostors() -> void:
	for key in chunks:
		var fl: Array = chunks[key].tris.get("imp", [])
		if fl.is_empty(): continue
		var mi = _tri_mesh(fl, mat.imp)
		mi.visibility_range_begin = R_LOAD + 14.0
		add_child(mi)
		imps.append(mi)

func _tri_mesh(fl: Array, m: Material, horizontal := false, colors := PackedColorArray()) -> MeshInstance3D:
	var vs := PackedVector3Array(); var ns := PackedVector3Array()
	vs.resize(fl.size() / 3); ns.resize(fl.size() / 3)
	for k in range(0, fl.size(), 9):
		var p0 = Vector3(fl[k], fl[k + 1], fl[k + 2]); var p1 = Vector3(fl[k + 3], fl[k + 4], fl[k + 5]); var p2 = Vector3(fl[k + 6], fl[k + 7], fl[k + 8])
		var nn := Vector3.UP
		if not horizontal:
			nn = (p1 - p0).cross(p2 - p0)
			nn = nn.normalized() if nn.length() > 1e-6 else Vector3.UP
			if nn.y < -0.5: nn = -nn
		var i = k / 3
		vs[i] = p0; vs[i + 1] = p1; vs[i + 2] = p2; ns[i] = nn; ns[i + 1] = nn; ns[i + 2] = nn
	var arr = []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs; arr[Mesh.ARRAY_NORMAL] = ns
	if not colors.is_empty(): arr[Mesh.ARRAY_COLOR] = colors
	if horizontal:
		var uv := PackedVector2Array()
		uv.resize(vs.size())
		for i in vs.size(): uv[i] = Vector2(vs[i].x, vs[i].z)
		arr[Mesh.ARRAY_TEX_UV] = uv
		m = _horizontal_material(m)
	var am = ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi = MeshInstance3D.new(); mi.mesh = am; mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _garage() -> void:
	for b in W.blocks:
		if not b.has("garage"):
			continue
		var g: Array = b.garage
		var c = Vector3(g[0], 0, g[1]); var yaw: float = g[2]; var w: float = min(g[3], 70.0); var d: float = min(g[4], 70.0)
		var bas = Basis(Vector3.UP, yaw)
		var cubes: Array = []   # [center(local), size]
		for lv in 3:
			var y = 3.4 * (lv + 1)
			cubes.append([Vector3(0, y - 0.2, 0), Vector3(w, 0.4, d)])
			for sd in [-1.0, 1.0]:
				cubes.append([Vector3(0, y + 0.55, sd * d * 0.5), Vector3(w, 1.1, 0.3)])
				cubes.append([Vector3(sd * w * 0.5, y + 0.55, 0), Vector3(0.3, 1.1, d)])
		var nx = int(w / 9.0); var nz = int(d / 9.0)
		for ix in nx + 1:
			for iz in nz + 1:
				cubes.append([Vector3(-w * 0.5 + w * ix / nx, 5.0, -d * 0.5 + d * iz / nz), Vector3(0.7, 10.0, 0.7)])
		# stair core + ramp hint
		cubes.append([Vector3(w * 0.5 - 4.0, 6.0, d * 0.5 - 4.0), Vector3(5.0, 12.0, 5.0)])
		var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
		var bx = BoxMesh.new(); bx.material = mat.concrete
		mm.mesh = bx; mm.instance_count = cubes.size()
		var sb = StaticBody3D.new(); add_child(sb)
		for i in cubes.size():
			var xf = Transform3D(bas * Basis.from_scale(cubes[i][1]), c + bas * cubes[i][0])
			mm.set_instance_transform(i, xf)
			var cs = CollisionShape3D.new(); var bs = BoxShape3D.new(); bs.size = cubes[i][1]
			cs.shape = bs; cs.transform = Transform3D(bas, c + bas * cubes[i][0]); sb.add_child(cs)
		var mmi = MultiMeshInstance3D.new(); mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		var lb = Label3D.new(); lb.text = "PARKING  P"; lb.font_size = 72; lb.pixel_size = 0.02; lb.outline_size = 12
		lb.modulate = Color(0.95, 0.85, 0.35); lb.position = c + bas * Vector3(0, 11.2, d * 0.5 + 0.3); lb.rotation.y = yaw
		add_child(lb)
		for k in 4:
			var l = OmniLight3D.new(); l.light_color = Color(0.85, 0.95, 0.75); l.light_energy = 1.2; l.omni_range = 14.0
			l.position = c + bas * Vector3((k % 2 - 0.5) * w * 0.5, 2.9, (k / 2 - 0.5) * d * 0.5)
			l.distance_fade_enabled = true; l.distance_fade_begin = 60.0; l.distance_fade_length = 20.0
			add_child(l)

func _lamp_index() -> void:
	for key in chunks:
		var fixtures: Dictionary = chunks[key].inst
		for e in fixtures.get("rh_street_lamp", []):
			var head := _ixf(e) * Vector3(1.6,6.3,0)
			var k = "%d,%d" % [floori(head.x / 32.0), floori(head.z / 32.0)]
			if not lamp_grid.has(k): lamp_grid[k] = []
			lamp_grid[k].append(head)
		if city.enabled and not daysky: city.light_pools(fixtures)

# ------------------------------------------------------------------ meshes for instancing
func _parts(model: String) -> Array:
	if parts.has(model):
		return parts[model]
	var out: Array = []
	if model in ["light_pool", "contact","porch","seat","cornice","arm_light","el_light"] or model.begins_with("mural"):
		out = city.parts(self,model)
		parts[model] = out
		return out
	elif model in ["el_deck", "el_cols"]:
		_el_split()
		return parts[model]
	if model in ["stoop", "pole", "wire", "hydrant", "treepit", "crosswalk", "cwbar", "ka_zebra", "awning_g", "awning_r", "awning_w", "awning_b", "awning_y", "awning_k",
			"winac", "sneakers", "steam", "shaft", "dec", "graf"]:
		out = _proc(model)
	elif model == "rh_street_lamp" or model == "rh_street_lamp_dead":
		# 1A.3: sodium-orange cobra heads, dimmer; "_dead" = same pole, lamp out
		var n0: Node3D = AS.load_glb("assets/env/rh_street_lamp.glb")
		for mi in n0.find_children("*", "MeshInstance3D", true, false):
			var me: Mesh = ((mi as MeshInstance3D).mesh as Mesh).duplicate()
			for si in me.get_surface_count():
				var m0 = me.surface_get_material(si)
				if m0 is StandardMaterial3D and (m0 as StandardMaterial3D).emission_enabled:
					var m1: StandardMaterial3D = m0.duplicate()
					if model == "rh_street_lamp_dead":
						m1.emission_enabled = false; m1.albedo_color = Color(0.25, 0.22, 0.2)
					else:
						m1.emission = Color(1.0, 0.55, 0.2); m1.emission_energy_multiplier = 0.9; m1.albedo_color = Color(1.0, 0.62, 0.3)
					me.surface_set_material(si, m1)
			out.append([me, (mi as MeshInstance3D).transform])
		n0.free()
	elif model == "fence_chainlink":
		var n1: Node3D = AS.load_glb("assets/env/fence_chainlink.glb")
		for mi in n1.find_children("*", "MeshInstance3D", true, false):
			var me: Mesh = ((mi as MeshInstance3D).mesh as Mesh).duplicate()
			for si in me.get_surface_count():
				var m0 = me.surface_get_material(si)
				if m0 is StandardMaterial3D:
					var m1: StandardMaterial3D = m0.duplicate(); m1.albedo_color = Color(0.72, 0.56, 0.44)   # rusted
					me.surface_set_material(si, m1)
			out.append([me, (mi as MeshInstance3D).transform])
		n1.free()
	elif model == "box_brick":
		var bm = BoxMesh.new(); bm.material = mat.brick
		out.append([bm, Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0))])
	elif model == "tree":
		var cy = CylinderMesh.new(); cy.top_radius = 0.12; cy.bottom_radius = 0.18; cy.height = 3.0; cy.radial_segments = 6; cy.rings = 1
		cy.material = mat.trunk
		out.append([cy, Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0))])
		if city.enabled:
			out.append([city.canopy(), Transform3D.IDENTITY])
		else:
			var sp = SphereMesh.new(); sp.radius = 1.9; sp.height = 3.0; sp.radial_segments = 7; sp.rings = 4
			sp.material = mat.leaf
			out.append([sp, Transform3D(Basis.IDENTITY, Vector3(0, 3.9, 0))])
	else:
		var n: Node3D = AS.load_glb("assets/env/%s.glb" % model)
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			out.append([(mi as MeshInstance3D).mesh, (mi as MeshInstance3D).transform])
		n.free()
	if model in ["veh_sedan","veh_suv","veh_van","rh_sedan"]:
		out.append(city.vehicle_trim(self,model))
	parts[model] = out
	return out

func _vis_end(model: String) -> float:
	if model in ["light_pool", "contact","seat","porch","cornice","arm_light","el_light"] or model.begins_with("mural"): return 89.0
	if model in PROPS or model in ["hydrant", "treepit"]: return 60.0
	if model.begins_with("veh_") or model == "rh_sedan" or model == "fence_chainlink": return 110.0
	if model.begins_with("awning") or model in ["stoop", "crosswalk", "cwbar", "ka_zebra", "wire"]: return 100.0
	if model in ["dec", "sneakers", "steam", "rh_manhole"]: return 55.0
	if model in ["graf", "winac", "shaft"]: return 75.0
	return 0.0

# ------------------------------------------------------------------ procedural street pieces (all sizes match the layout's BoxShapes / ramps)
func _bx(st: SurfaceTool, c: Vector3, s: Vector3) -> void:
	var h = s * 0.5
	var fs = [[Vector3.UP, Vector3(0, h.y, 0), Vector3(h.x, 0, 0), Vector3(0, 0, h.z)], [Vector3.DOWN, Vector3(0, -h.y, 0), Vector3(h.x, 0, 0), Vector3(0, 0, -h.z)],
		[Vector3.RIGHT, Vector3(h.x, 0, 0), Vector3(0, 0, h.z), Vector3(0, h.y, 0)], [Vector3.LEFT, Vector3(-h.x, 0, 0), Vector3(0, 0, -h.z), Vector3(0, h.y, 0)],
		[Vector3.BACK, Vector3(0, 0, h.z), Vector3(0, h.y, 0), Vector3(h.x, 0, 0)], [Vector3.FORWARD, Vector3(0, 0, -h.z), Vector3(0, h.y, 0), Vector3(-h.x, 0, 0)]]
	for f in fs:
		var o: Vector3 = c + f[1]; var u: Vector3 = f[2]; var v: Vector3 = f[3]
		var q = [o - u - v, o + u - v, o + u + v, o - u + v]
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_normal(f[0]); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(q[j])

func _cyl(st: SurfaceTool, c: Vector3, r: float, h: float, seg := 6) -> void:
	for i in seg:
		var a0 = TAU * i / seg; var a1 = TAU * (i + 1) / seg
		var d0 = Vector3(cos(a0), 0, sin(a0)); var d1 = Vector3(cos(a1), 0, sin(a1))
		var q = [c + d0 * r, c + d1 * r, c + d1 * r + Vector3(0, h, 0), c + d0 * r + Vector3(0, h, 0)]
		for j in [0, 2, 1, 0, 3, 2]:
			st.set_normal(((d0 + d1) * 0.5).normalized()); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(q[j])
		for v in [c + Vector3(0, h, 0), c + d1 * r + Vector3(0, h, 0), c + d0 * r + Vector3(0, h, 0)]:
			st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(v)

func _quad(st: SurfaceTool, q: Array, uv: Array, n: Vector3) -> void:
	for j in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n); st.set_uv(uv[j]); st.add_vertex(q[j])

func _commit(st: SurfaceTool, m: Material) -> Array:
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, m)
	return [mesh, Transform3D.IDENTITY]

func _proc(model: String) -> Array:
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match model:
		"stoop":
			# 3 marble risers x 0.18 m; facade at local z = -0.45, front of the bottom step at z = +0.475 (matches the 1.4 m collision ramp)
			_bx(st, Vector3(0, 0.27, -0.31), Vector3(1.3, 0.54, 0.28))
			_bx(st, Vector3(0, 0.18, 0.0), Vector3(1.3, 0.36, 0.34))
			_bx(st, Vector3(0, 0.09, 0.32), Vector3(1.3, 0.18, 0.31))
			return [_commit(st, mat.marble)]
		"pole":
			_cyl(st, Vector3.ZERO, 0.14, 9.2, 6)
			_bx(st, Vector3(0, 8.35, 0), Vector3(0.12, 0.12, 1.9))
			return [_commit(st, mat.pole)]
		"wire":
			for side in [-0.6, 0.6]:
				for k in 8:
					var x0 = -0.5 + k / 8.0; var x1 = x0 + 1.0 / 8.0
					var y0 = -0.35 * (1.0 - 4.0 * x0 * x0); var y1 = -0.35 * (1.0 - 4.0 * x1 * x1)
					_quad(st, [Vector3(x0, y0 - 0.015, side), Vector3(x1, y1 - 0.015, side), Vector3(x1, y1 + 0.015, side), Vector3(x0, y0 + 0.015, side)],
						[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3.BACK)
					_quad(st, [Vector3(x0, y0, side - 0.015), Vector3(x1, y1, side - 0.015), Vector3(x1, y1, side + 0.015), Vector3(x0, y0, side + 0.015)],
						[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3.UP)
			return [_commit(st, mat.wire)]
		"hydrant":
			_cyl(st, Vector3.ZERO, 0.13, 0.56, 6)
			_cyl(st, Vector3(0, 0.56, 0), 0.17, 0.1, 6)
			_cyl(st, Vector3(0, 0.66, 0), 0.09, 0.1, 6)
			_bx(st, Vector3(0, 0.42, 0), Vector3(0.36, 0.1, 0.1))
			return [_commit(st, mat.hydrant)]
		"ka_zebra":
			_quad(st, [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3.UP)
			return [_commit(st, mat.ka_zebra)]
		"cwbar":
			# one faded thermoplastic bar (texture slice of the worn ladder), 1 x 1 unit, scaled 0.55 x 3.0 by the layout
			_quad(st, [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)],
				[Vector2(0.035, 0), Vector2(0.15, 0), Vector2(0.15, 1), Vector2(0.035, 1)], Vector3.UP)
			return [_commit(st, mat.crosswalk)]
		"treepit":
			_bx(st, Vector3(0, 0.0, 0), Vector3(1.2, 0.012, 1.2))
			return [_commit(st, mat.soil)]
		"crosswalk":
			# continental ladder: bars run along local x (the crossing), stacked across the 3 m width (texture u)
			_quad(st, [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)],
				[Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], Vector3.UP)
			return [_commit(st, mat.crosswalk)]
		"winac":
			# window AC unit: half in the window, 0.32 m out of the wall (facade at local z = 0)
			_bx(st, Vector3(0, 0.21, 0.08), Vector3(0.66, 0.42, 0.5))
			var a1 = _commit(st, mat.winac)
			var s2 = SurfaceTool.new(); s2.begin(Mesh.PRIMITIVE_TRIANGLES)
			_quad(s2, [Vector3(-0.28, 0.06, 0.335), Vector3(0.28, 0.06, 0.335), Vector3(0.28, 0.36, 0.335), Vector3(-0.28, 0.36, 0.335)],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3.BACK)
			return [a1, _commit(s2, mat.winac_grille)]
		"sneakers":
			# a pair hanging by the laces under the wire (origin = wire point)
			_bx(st, Vector3(-0.09, -0.62, 0), Vector3(0.1, 0.1, 0.28))
			_bx(st, Vector3(0.09, -0.55, 0.03), Vector3(0.1, 0.1, 0.28))
			var a2 = _commit(st, mat.sneaker)
			var s3 = SurfaceTool.new(); s3.begin(Mesh.PRIMITIVE_TRIANGLES)
			_quad(s3, [Vector3(-0.1, -0.57, 0), Vector3(-0.08, -0.57, 0), Vector3(0.01, 0, 0), Vector3(-0.01, 0, 0)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3.BACK)
			_quad(s3, [Vector3(0.08, -0.5, 0), Vector3(0.1, -0.5, 0), Vector3(0.01, 0, 0), Vector3(-0.01, 0, 0)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3.BACK)
			return [a2, _commit(s3, mat.sneaker_lace)]
		"steam":
			# billboarded puffs rising from a manhole / grate (2 stacked cards)
			for ang in [0.0, PI / 3.0, PI * 2.0 / 3.0]:      # 3 crossed cards (MultiMesh-safe, no billboard)
				var bs = Basis(Vector3.UP, ang)
				_quad(st, [bs * Vector3(-0.9, 0.0, 0), bs * Vector3(0.9, 0.0, 0), bs * Vector3(0.9, 1.9, 0), bs * Vector3(-0.9, 1.9, 0)], [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], bs * Vector3.BACK)
				_quad(st, [bs * Vector3(-1.3, 1.2, 0), bs * Vector3(1.3, 1.2, 0), bs * Vector3(1.3, 3.8, 0), bs * Vector3(-1.3, 3.8, 0)], [Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)], bs * Vector3.BACK)
			return [_commit(st, mat.steam)]
		"shaft":
			# light shaft through the El deck: crossed additive cards, bright at the deck (y 5.6), fading to the street
			for ang in [0.0, PI * 0.5]:
				var bas = Basis(Vector3.UP, ang)
				var q = [bas * Vector3(-0.6, 0.0, 0), bas * Vector3(0.6, 0.0, 0), bas * Vector3(0.9, 5.6, 0), bas * Vector3(-0.9, 5.6, 0)]
				var cs = [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.5, 0.45, 0.35, 0.5), Color(0.5, 0.45, 0.35, 0.5)]
				for j in [0, 1, 2, 0, 2, 3]:
					st.set_color(cs[j]); st.set_normal(Vector3.UP); st.set_uv(Vector2.ZERO); st.add_vertex(q[j])
			return [_commit(st, mat.shaft)]
		"dec":
			# ground decal: unit quad; kad_decal shader picks the atlas cell from the instance's y scale
			_quad(st, [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)],
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Vector3.UP)
			return [_commit(st, mat.decal)]
		"graf":
			# wall tag: unit quad on the wall plane (x -0.5..0.5, y 0..1) facing local +z; cell from the z scale
			_quad(st, [Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)],
				[Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], Vector3.BACK)
			return [_commit(st, mat.graf)]
		_:
			# awning: sloped canvas from the facade (y 0.55) out 1.0 m (y 0), 0.25 m valance
			_quad(st, [Vector3(-0.5, 0.55, 0), Vector3(0.5, 0.55, 0), Vector3(0.5, 0, 1.0), Vector3(-0.5, 0, 1.0)],
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Vector3(0, 0.88, 0.48))
			_quad(st, [Vector3(-0.5, 0, 1.0), Vector3(0.5, 0, 1.0), Vector3(0.5, -0.25, 1.0), Vector3(-0.5, -0.25, 1.0)],
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.3), Vector2(0, 0.3)], Vector3.BACK)
			return [_commit(st, mat[model])]

## el_section.glb split into deck/rails (widened to span the Ave) and columns (moved out to the curbs at +-el_col_lateral)
func _el_split() -> void:
	var sc: float = W.get("el_deck_scale", 1.0); var lat: float = W.get("el_col_lateral", 2.9)
	var n: Node3D = AS.load_glb(W.get("el_glb", "assets/env/el_section.glb"))     # t112u: open world uses the raised el_section_tall.glb
	var ctop: float = W.get("el_col_top", 5.65)
	var deck := []; var cols := []
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = (mi as MeshInstance3D).transform
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var arr = mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns = arr[Mesh.ARRAY_NORMAL]; var uvs = arr[Mesh.ARRAY_TEX_UV]; var idx = arr[Mesh.ARRAY_INDEX]
			# t113u: variant masks for the K&A long span (open world only): bit 0 = drop the -n column at local x -5, bit 1 = the -n column at x +5
			var masks: Array = [0]
			for c in chunks.values():
				for e in c.inst.get("el_cols", []):
					var mask := _el_variant_mask(e)
					if not masks.has(mask): masks.append(mask)
			var o := {}
			for mk in masks:
				o[mk] = {"d": [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()], "c": [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]}
			var cnt: int = idx.size() if idx != null and idx.size() > 0 else vs.size()
			for k in range(0, cnt, 3):
				var ii = [k, k + 1, k + 2]
				if idx != null and idx.size() > 0: ii = [idx[k], idx[k + 1], idx[k + 2]]
				var p = [xf * vs[ii[0]], xf * vs[ii[1]], xf * vs[ii[2]]]
				var is_col: bool = p[0].y < ctop and p[1].y < ctop and p[2].y < ctop
				var slot := _el_station_col_slot(p)          # 1 / 2 = part of a -n column (shaft, head, haunch), 0 = keep
				for mk in masks:
					if slot != 0 and (int(mk) & slot) != 0: continue
					var dst = o[mk]["c"] if is_col else o[mk]["d"]
					for j in 3:
						var q: Vector3 = p[j]
						var nn: Vector3 = (xf.basis * ns[ii[j]]).normalized() if ns != null and ns.size() > 0 else Vector3.UP
						if is_col:
							q.z += signf(q.z) * (lat - 2.9)
						else:
							q.z *= sc; nn = Vector3(nn.x, nn.y, nn.z / sc).normalized()
						dst[0].append(q); dst[1].append(nn)
						dst[2].append(uvs[ii[j]] if uvs != null and uvs.size() > 0 else Vector2.ZERO)
			var m = (mi as MeshInstance3D).get_active_material(s)
			var mcol = m
			var mdeck = m
			if m is StandardMaterial3D:     # t111u: the El v2 atlas carries its own teal paint / grime (old 1A.3 rust tint removed)
				mcol = (m as StandardMaterial3D).duplicate(); mcol.albedo_color = Color(0.71, 0.69, 0.66) if daysky else Color(0.95, 0.9, 0.82); mcol.roughness = 0.85
				mcol.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				mdeck = mcol
			for mk in masks:
				for key in ["d", "c"]:
					if o[mk][key][0].is_empty(): continue
					var a2 = []; a2.resize(Mesh.ARRAY_MAX)
					a2[Mesh.ARRAY_VERTEX] = o[mk][key][0]; a2[Mesh.ARRAY_NORMAL] = o[mk][key][1]; a2[Mesh.ARRAY_TEX_UV] = o[mk][key][2]
					var am = ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2); am.surface_set_material(0, mcol if key == "c" else mdeck)
					if int(mk) == 0: (deck if key == "d" else cols).append([am, Transform3D.IDENTITY])
					else:
						var vk := "el_%s_v%d" % ["deck" if key == "d" else "cols", int(mk)]
						if not parts.has(vk): parts[vk] = []
						parts[vk].append([am, Transform3D.IDENTITY])
	n.free()
	parts["el_deck"] = deck; parts["el_cols"] = cols

## t113u: 1 if the triangle belongs to the -n (station side) column at local x -5, 2 for local x +5, else 0.
## Column parts sit at |z| 2.0..3.45 (shaft, hazard, plinth, head z 2.04..2.7, haunch z 2.7..3.1); the cross girder spans both sides.
func _el_station_col_slot(p: Array) -> int:
	if W.get("el_col_skip", []).is_empty(): return 0
	var dy: float = float(W.get("el_col_top", 5.65)) - 5.65
	var lo := Vector3(1e9, 1e9, 1e9); var hi := -lo
	for q in p: lo = lo.min(q); hi = hi.max(q)
	var side := 2 if hi.z <= -1.9 and lo.z >= -3.5 else 0
	if side == 0 and (lo.z < 1.9 or hi.z > 3.5): return 0
	if hi.y - lo.y < 0.15 and hi.z - lo.z > 3.0: return 0
	if hi.y > 8.45 + dy: return 0
	if hi.x - lo.x > 1.3: return 0
	var cx := (lo.x + hi.x) * 0.5
	if absf(cx + 5.0) < 0.75: return 1 << side
	if absf(cx - 5.0) < 0.75: return 2 << side
	return 0

## t113u: K&A long span - El sections whose -n column(s) are listed in world.json "el_col_skip" ([s, l]) draw a variant mesh without
## that column (shaft + hazard + plinth + head + haunch); collision boxes for those columns are removed in tools/ka_layout.py.
func _el_variant_mask(e: Array) -> int:
	var a2: Array = W.el[0]; var b2: Array = W.el[1]
	var t2 := Vector2(b2[0] - a2[0], b2[1] - a2[1]).normalized(); var n2 := Vector2(-t2.y, t2.x) * -1.0
	var c := Vector2(e[0] - a2[0], e[1] - a2[1]); var cs := c.dot(t2)
	var mk := 0
	for q in W.get("el_col_skip", []):
		var bit := 4 if float(q[1]) > 0.0 else 1
		if absf(float(q[0]) - (cs - 5.0)) < 0.6: mk |= bit
		if absf(float(q[0]) - (cs + 5.0)) < 0.6: mk |= (bit << 1)
	return mk

func _build_el_variants(root: Node3D, model: String, arr: Array, ve: float) -> void:
	var groups := {}
	for e in arr:
		var mk := _el_variant_mask(e)
		if not groups.has(mk): groups[mk] = []
		groups[mk].append(e)
	if not parts.has(model): _el_split()
	for mk in groups:
		var plist: Array = parts.get(model, []) if int(mk) == 0 else parts.get("%s_v%d" % [model, int(mk)], [])
		if int(mk) == 0 and plist.is_empty(): plist = _parts(model)
		for part in plist:
			var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]; mm.instance_count = groups[mk].size()
			for i in groups[mk].size():
				mm.set_instance_transform(i, _ixf(groups[mk][i]) * part[1])
			var mmi = MultiMeshInstance3D.new(); mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if ve > 0.0: mmi.visibility_range_end = ve + CH * 0.5
			root.add_child(mmi)

# Only non-solid decorative meshes have adjustable ranges. Loading of
# playable chunks, surfaces, vehicles and characters is independent of F4.
const TRIM := ["dec", "sneakers", "steam", "shaft", "winac", "grass_tufts", "treepit", "graf", "wire", "porch", "cornice", "contact"]
func _trim_range(mi: MultiMeshInstance3D) -> void:
	var original: float = mi.get_meta("trim_end")
	mi.visibility_range_end = minf(original, [10000.0, 84.0, 69.0][detail_index])

func set_detail(index: int) -> void:
	detail_index = index
	active_lamps = mini(LAMP_POOL, [LAMP_POOL, 4, 2][index])
	_lamps()
	if L.rain_node:
		L.rain_node.amount = [500, 300, 150][index]
	for root in live.values():
		for mi in root.get_children():
			if mi.has_meta("trim_end"): _trim_range(mi)

func _build_chunk(key: String) -> void:
	var c: Dictionary = chunks[key]
	var root = Node3D.new()
	root.name = "C_" + key.replace(",", "_").replace("-", "m")
	var cutc := _cut_hits_chunk(key)
	var cleared_props := []
	if cutc: cut_keys[key] = true
	for model in c.inst:
		var arr: Array = c.inst[model]
		if cutc and model in PROPS:
			for e in arr:
				if _cut_in(Vector3(e[0], 0, e[1]), cut.ap, 0.0): cleared_props.append(e)
		if cutc: arr = arr.filter(func(e): return not _cut_inst_hidden(model, e))
		if arr.is_empty(): continue
		var ve := _vis_end(model)
		if model in ["el_deck", "el_cols"] and not W.get("el_col_skip", []).is_empty():
			_build_el_variants(root, model, arr, ve); continue
		for part in _parts(model):
			var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]; mm.instance_count = arr.size()
			for i in arr.size():
				mm.set_instance_transform(i, _ixf(arr[i]) * part[1])
			var mmi = MultiMeshInstance3D.new(); mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if ve > 0.0:
				mmi.visibility_range_end = ve + CH * 0.5
				if model in TRIM:
					mmi.set_meta("trim_end", mmi.visibility_range_end)
					_trim_range(mmi)
			root.add_child(mmi)
	# rowhouses: one MultiMesh, facade variant / lit windows / brick tint in the custom data
	var hs: Array = c.get("houses", [])
	if cutc:
		var nf0 := cut_fronts.size()
		hs = _cut_houses(hs)
		if cut_fronts.size() > nf0 and cut_facade != null: call_deferred("_build_cut_facade")     # t152u: chunk streamed in after the raid began
	if not hs.is_empty():
		var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
		mm.mesh = house_mesh; mm.instance_count = hs.size()
		for i in hs.size():
			var h: Array = hs[i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, h[2]) * Basis.from_scale(Vector3(h[3], h[4], h[5])), Vector3(h[0], 0, h[1])))
			mm.set_instance_custom_data(i, Color((float(h[6]) + 0.5) / 104.0, float(h[7]), float(h[8]), 0.0))
		var mmi = MultiMeshInstance3D.new(); mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	if city.enabled: city.facades(self,root,c,cutc)
	var city_collision := []
	var roof_faces := []
	var roof_colors := PackedColorArray()
	for m in c.get("tris", {}):
		if m == "imp" or c.tris[m].is_empty(): continue
		var trs: Array = _cut_tris(c.tris[m]) if cutc else c.tris[m]
		if trs.is_empty(): continue
		# Color the clipped triangles so a streamed chunk still uses a single roof draw.
		if m in ROOF_TONES:
			roof_faces.append_array(trs)
			var tint := PackedColorArray()
			tint.resize(trs.size() / 3)
			tint.fill(ROOF_TONES[m])
			roof_colors.append_array(tint)
			continue
		root.add_child(_tri_mesh(trs, mat[m], m in FLAT_TILES))
		if m == "citywall": city_collision.append_array(trs)
	if not roof_faces.is_empty():
		root.add_child(_tri_mesh(roof_faces, mat.citytop, true, roof_colors))
		city_collision.append_array(roof_faces)
	# collision: everything that is drawn and solid, nothing else
	var sb = StaticBody3D.new(); root.add_child(sb)
	var surfaces := {}
	for prop in ["pole", "rh_street_lamp", "rh_street_lamp_dead", "hydrant", "ka_signal_pole", "rh_trash_can", "ka_bus", "rubble_wood"]:
		for inst in c.inst.get(prop, []):
			surfaces[Vector2(inst[0], inst[1])] = "wood" if prop == "rubble_wood" else "metal"
	for bx in c.boxes:
		if cutc and _cut_box(sb, bx, cleared_props): continue
		var cs = CollisionShape3D.new(); var bs = BoxShape3D.new()
		bs.size = Vector3(max(bx[3], 0.05), max(bx[4], 0.05), max(bx[5], 0.05)); cs.shape = bs
		# A single physics body can contain both a vehicle and a brick wall.
		var material_key := Vector2(bx[0], bx[1])
		if bx[6] == 0.02 and bs.size.x >= 4.6 and bs.size.x <= 5.2 and bs.size.z >= 1.8 and bs.size.z < 2.1:
			cs.set_meta("surface", "metal")
		elif surfaces.has(material_key):
			cs.set_meta("surface", surfaces[material_key])
		cs.transform = Transform3D(Basis(Vector3.UP, bx[2]), Vector3(bx[0], bx[6] + bx[4] * 0.5, bx[1]))
		sb.add_child(cs)
	for r in c.get("ramps", []):
		# t160u: on a stoop house the stoop's own ramp collision is dropped too (raid.gd lays one continuous walkable
		# ramp through the doorway: the stoop's ramp top met the raised floor in a step you had to jump over)
		if cutc and (_cut_in(Vector3(r[0], 0, r[2]), cut.r, 0.4) or _cut_in(Vector3(r[0], 0, r[2]), cut.ap, 0.0)): continue
		if cutc and bool(cut.get("keep_stoop", false)) and _lc(Vector3(r[0], 0, r[2])).y > float(cut.r[3]) + 0.1: continue
		var cs = CollisionShape3D.new(); var bs = BoxShape3D.new()
		bs.size = Vector3(r[5], r[6], r[7]); cs.shape = bs
		cs.transform = Transform3D(Basis(Vector3.UP, r[3]) * Basis(Vector3.RIGHT, r[4]), Vector3(r[0], r[1], r[2]))
		sb.add_child(cs)
	var col: Array = c.get("col", [])
	if cutc and not col.is_empty(): col = _cut_tris(col)
	if not city_collision.is_empty(): col = col + city_collision
	if not col.is_empty():
		var f := PackedVector3Array(); f.resize(col.size() / 3)
		for k in range(0, col.size(), 3):
			f[k / 3] = Vector3(col[k], col[k + 1], col[k + 2])
		# Use only the opaque wall and roof triangles, after any doorway
		# cut. The occluder follows the lifetime of this exact chunk.
		if not city_collision.is_empty() and L.main and L.main.svp.use_occlusion_culling:
			var points := f.slice(f.size() - city_collision.size() / 3)
			var occ := ArrayOccluder3D.new()
			occ.set_arrays(points, PackedInt32Array(range(points.size())))
			var node := OccluderInstance3D.new()
			node.occluder = occ
			root.add_child(node)
		var cp = ConcavePolygonShape3D.new(); cp.set_faces(f); cp.backface_collision = true
		var cs = CollisionShape3D.new(); cs.shape = cp; sb.add_child(cs)
	add_child(root)
	live[key] = root
	built_total += 1

func _ixf(e: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, e[2]) * Basis.from_scale(Vector3(e[3], e[4], e[5])), Vector3(e[0], e[6] if e.size() > 6 else 0.0, e[1]))

## t98u: the host streams map chunks (collision + meshes) around BOTH players, so crews / residents near a far-off
## partner stand on real ground and see real walls. Single-player / client: just the local focus.
func stream_foci() -> Array:
	var a: Array = [Vector2(focus.x, focus.z)]
	if not net_client and L.net and L.net.role == "host":
		for pp in L.net.puppet_list():
			if pp.has_data: a.append(Vector2(pp.global_position.x, pp.global_position.z))
	return a

static func _dmin(c: Vector2, fs: Array) -> float:
	var b := 1e9
	for f in fs: b = minf(b, c.distance_to(f))
	return b

# No chunk can cross its load/drop threshold until at least one player
# moves as far as the nearest threshold. Compare against the last scan,
# not the last frame. Forced loads always rescan (teleports, map changes).
func _same_stream_region(fs: Array) -> bool:
	if stream_slack <= 0.0 or fs.size() != stream_last.size(): return false
	for i in fs.size():
		if fs[i].distance_squared_to(stream_last[i]) >= stream_slack * stream_slack:
			return false
	return true

func _stream(all_now := false) -> void:
	var fs := stream_foci()
	if not all_now and _same_stream_region(fs): return
	stream_last = fs
	stream_slack = R_LOAD
	var want: Array = []
	for key in chunks:
		if live.has(key): continue
		var d := _dmin(chunk_centers[key], fs)
		if d < R_LOAD:
			want.append([d, key])
		else:
			stream_slack = minf(stream_slack, d - R_LOAD)
	want.sort_custom(func(a, b): return a[0] < b[0])
	for item in want:
		_build_chunk(item[1])
		if not all_now: break
	if not all_now and want.size() > 1: stream_slack = 0.0
	for key in live.keys():
		var d := _dmin(chunk_centers[key], fs)
		if d > R_DROP:
			live[key].queue_free()
			live.erase(key)
			stream_slack = minf(stream_slack, d - R_LOAD)
		else:
			stream_slack = minf(stream_slack, R_DROP - d)

func _lamps() -> void:
	var near: Array = []
	var ci = floori(focus.x / 32.0); var cj = floori(focus.z / 32.0)
	for i in range(ci - 2, ci + 3):
		for j in range(cj - 2, cj + 3):
			for h in lamp_grid.get("%d,%d" % [i, j], []):
				near.append([Vector2(h.x - focus.x, h.z - focus.z).length(), h])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in pool.size():
		var l: SpotLight3D = pool[i]
		if i < active_lamps and i < near.size() and near[i][0] < 60.0:
			l.visible = true; l.position = near[i][1]
		else:
			l.visible = false

# ------------------------------------------------------------------ per frame
func tick(dt: float) -> void:
	if L.cam_override and not aerial.is_empty():
		var bas = Basis(Vector3.UP, deg_to_rad(aerial[3])) * Basis(Vector3.RIGHT, deg_to_rad(aerial[4]))
		L.cam.global_transform = Transform3D(bas, Vector3(aerial[0], aerial[2], aerial[1]))
		L.cam.fov = float(aerial[5]) if aerial.size() > 5 else 60.0; L.cam.far = 4000.0
		var fw = -bas.z
		var hit = L.cam.global_position + fw * (aerial[2] / max(0.2, -fw.y))
		focus = Vector3(hit.x, 0, hit.z)
		R_LOAD = max(520.0, float(aerial[2]) * 1.6); R_DROP = 99999.0
		for mi in imps: mi.visibility_range_begin = R_LOAD
		if float(aerial[2]) > 20.0: L.env.fog_enabled = false     # t111u: eye-level aerial shots keep the street fog
		L.env.tonemap_exposure = 1.9
		L.env.ambient_light_energy = 1.5
		_stream(true)
		if L.main and L.main.args.has("aerialtick"):      # t160u test hook: door markers live under the fixed camera (before/after shots)
			if strong: strong.tick(dt, focus)
			if raids: raids.tick(dt, focus)
			if missions: missions.tick(dt, focus)
		return
	if L.cam_override:
		_menu_cam(dt)
		focus = L.cam.global_position
	else:
		focus = L.player.global_position
		play_time += dt
		t_save += dt
		if t_save > 30.0 and walk == null and L.raid == null:
			t_save = 0.0; save_game()
	_stream()
	t_lamp -= dt
	if t_lamp <= 0.0:
		t_lamp = 0.25; _lamps()
	if L.rain_node:
		L.rain_node.global_position = focus + Vector3(0, 5, -2)
	t_blk -= dt
	if t_blk <= 0.0 and not L.cam_override:
		t_blk = 0.4
		var fresh = blocks.discover(Vector2(focus.x, focus.z))
		if fresh != "":
			L.hud.say(fresh, 2.2)
		# 1A.3 street banner: needs the same street for two checks in a row (no flicker at corners)
		var sn: String = blocks.street_at(Vector2(focus.x, focus.z))
		if sn != "" and sn == st_pending and sn != blocks.street:
			blocks.street = sn
			var sub := ""
			if blocks.cur != "":
				var bb: Dictionary = blocks.by_id[blocks.cur]
				sub = "%s  -  %s  -  T%d" % [blocks.cur, String(bb.district).to_upper(), int(bb.tier)]
			if L.hud.has_method("street_banner"): L.hud.street_banner(sn, sub)
		st_pending = sn
	if strong and not L.cam_override and walk == null:
		foci = [focus]
		if L.net and L.net.role == "host":
			for pp in L.net.puppet_list():
				if pp.has_data:
					foci.append(pp.global_position)
					blocks.mark_seen(Vector2(pp.global_position.x, pp.global_position.z))     # the partner maps blocks too
		strong.tick(dt, focus)
		if raids: raids.tick(dt, focus)      # t98u: the client sees the red doors + can call the stack-up
		if missions: missions.tick(dt, focus)
		if pop: pop.tick(dt, focus)
		if not L.player.riding: strong.ladder_tick()
		transit.interact_tick()
		if patrols: patrols.tick()
		var hl: String = strong.hud_line()
		if hl == "" and raids: hl = raids.hint(focus)
		if hl == "" and missions: hl = missions.hint(focus)
		if hl == "" and pop: hl = pop.help_hint(focus)
		L.hud.sh_line = "" if L.player.riding else hl
	if walk:
		walk.step(self, dt)

func _menu_cam(dt: float) -> void:
	menu_t += dt
	var a = Vector3(W.el_frame.a[0], 0, W.el_frame.a[1]); var tv = Vector3(W.el_frame.t[0], 0, W.el_frame.t[1]); var nv = Vector3(W.el_frame.n[0], 0, W.el_frame.n[1])
	var s = 300.0 + fmod(menu_t * 3.2, float(W.el_frame.len) - 400.0)
	var p = a + tv * s + nv * 4.0 + Vector3(0, 3.0 + sin(menu_t * 0.2) * 0.5, 0)
	var look = p + tv * 12.0 - nv * 1.5 + Vector3(0, 1.8, 0)
	L.cam.global_transform = Transform3D(Basis.IDENTITY, p).looking_at(look, Vector3.UP)
	L.cam.fov = 64.0

## t108u: who owns a door id (row house or block mission)
func prov(id: String):
	if missions and missions.has(id): return missions
	return raids

# ------------------------------------------------------------------ save / load
func save_game() -> void:
	if net_client: return          # t96u: the client never writes a save (not the host's, not its own)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	var p = L.player
	var feet: Vector3 = transit.save_position(p)
	var d = {"version": 3, "map": "osm_clearfield_tioga_g_frankford", "saved": Time.get_datetime_string_from_system(), "play_time": play_time,
		"player": [feet.x, feet.y, feet.z, p.yaw], "world": blocks.to_save(),
		"raids": raids.to_save() if raids else {}, "missions": missions.to_save() if missions else {}}
	# The club interior exists only during a raid. F5, quit and a wipe can
	# all save from upstairs. Resume by the marquee with the same kills.
	var raid = L.raid
	if raid and raid.inworld and raid.mtype == "players_club" and not raid._out(raid.lp(p)):
		var id: String = raid.cfg.id
		if not missions.is_cleared(id):
			var outside: Vector3 = raid.G(Vector3(-1.6,.1,2.2))
			d.player = [outside.x,outside.y,outside.z,raid.fyaw]
			d.missions.state[id] = {"done":false, "dead":raid.dead_idx(), "fails":missions.state[id].fails}
	var f = FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d)); f.close()

static func has_save() -> bool:
	return FileAccess.file_exists(SAVE)

static func wipe_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

func load_game() -> bool:
	if not has_save(): return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if typeof(d) != TYPE_DICTIONARY: return false
	blocks.from_save(d.get("world", {}))
	if raids: raids.from_save(d.get("raids", {}))
	if missions: missions.from_save(d.get("missions", {}))
	play_time = float(d.get("play_time", 0.0))
	var pp: Array = d.get("player", [])
	if pp.size() >= 4:
		var pos = Vector3(pp[0], max(0.05, pp[1]), pp[2])
		L.player.global_position = pos
		L.player.yaw = pp[3]
		L.player.snap_face()          # t130u: body_yaw was left from spawn -> loaded saves could stand backwards
		L.player.reset_physics_interpolation()
		var k = 0
		for s in L.squad:
			s.global_position = pos + Vector3(1.5 * (k * 2 - 1), 0, 1.5); k += 1
			s.reset_physics_interpolation()
		focus = pos
		_stream(true)
	return true

# ------------------------------------------------------------------ walk test (--walk): bot jogs the El corridor end to end
class WalkBot:
	var pts: Array = []
	var i := 0
	var t := 0.0
	var stuck_t := 0.0
	var last := Vector3.ZERO
	var events: Array = []
	var dist := 0.0
	var done := false
	var teleports := 0
	var wp_t := 0.0          # time spent on the current waypoint (orbit detection)
	var wp_i := -1
	func drive(p, _dt: float) -> void:
		if done or i >= pts.size():
			p.mv = Vector2.ZERO; return
		var to: Vector3 = pts[i] - p.global_position; to.y = 0
		var passed := false
		if i > 0:
			var seg: Vector3 = pts[i] - pts[i - 1]; seg.y = 0
			passed = seg.length() > 0.1 and to.dot(seg) < 0.0
		if to.length() < 3.0 or passed:
			i += 1
			return
		var want = atan2(-to.x, -to.z)
		p.yaw = lerp_angle(p.yaw, want, 0.5)
		p.mv = Vector2(0, 1)
		p.want_sprint = true
		p.want_fire = false; p.want_aim = false
	func step(w, dt: float) -> void:
		var p = w.L.player
		t += dt
		var pos: Vector3 = p.global_position
		dist += Vector2(pos.x - last.x, pos.z - last.z).length() if last != Vector3.ZERO else 0.0
		if (pos - last).length() < 1.2 * dt and last != Vector3.ZERO:
			stuck_t += dt
		else:
			stuck_t = 0.0
		last = pos
		if i != wp_i:
			wp_i = i; wp_t = 0.0
		wp_t += dt
		if wp_t > 8.0 and i < pts.size():     # moving but never reaching it (circling an obstacle): log + nudge to it
			events.append("orbit at %.0f,%.0f (wp %d) -> nudged" % [pos.x, pos.z, i])
			p.global_position = Vector3(pts[i].x, pos.y + 0.3, pts[i].z); teleports += 1; wp_t = 0.0
		if stuck_t > 2.5 and i < pts.size():
			events.append("stuck at %.0f,%.0f (wp %d) -> nudged" % [pos.x, pos.z, i])
			p.global_position = pos.move_toward(pts[i], 4.0) + Vector3(0, 0.3, 0); teleports += 1; stuck_t = 0.0
		if i >= pts.size() and not done:
			done = true
			events.append("reached end at t=%.1f" % t)

## --walk=curb: the bot walks from the roadway over the curb, across the sidewalk and up a stoop (many stoops near spawn)
class StepBot extends WalkBot:
	var cases: Array = []      # [start, target]
	var ci := 0
	var ct := 0.0
	var ok := 0
	var fails: Array = []
	var maxy := 0.0
	var curb_ok := 0
	var armed := false
	func drive(p, _dt: float) -> void:
		if done or ci >= cases.size():
			p.mv = Vector2.ZERO; return
		var to: Vector3 = cases[ci][1] - p.global_position; to.y = 0
		p.yaw = atan2(-to.x, -to.z)
		p.mv = Vector2(0, 1) if to.length() > 0.15 else Vector2.ZERO
		p.want_sprint = false; p.want_fire = false; p.want_aim = false
	func step(w, dt: float) -> void:
		if done or not armed: return
		var p = w.L.player
		t += dt
		if ci >= cases.size():
			done = true; events.append("stoops climbed %d / %d" % [ok, cases.size()]); return
		if ct == 0.0:
			p.global_position = cases[ci][0]; p.velocity = Vector3.ZERO; p.reset_physics_interpolation(); maxy = 0.0
		ct += dt
		var pos: Vector3 = p.global_position
		maxy = maxf(maxy, pos.y)
		var tg: Vector3 = cases[ci][1]
		if ct > 0.3 and pos.y > 0.45 and Vector2(pos.x - tg.x, pos.z - tg.z).length() < 0.7:
			ok += 1; curb_ok += 1; ci += 1; ct = 0.0; i = ci
		elif ct > 7.0:
			if maxy > 0.12: curb_ok += 1
			fails.append({"stoop": [snappedf(tg.x, 0.1), snappedf(tg.z, 0.1)], "start": [snappedf(cases[ci][0].x, 0.1), snappedf(cases[ci][0].z, 0.1)], "end": [snappedf(pos.x, 0.1), snappedf(pos.y, 0.01), snappedf(pos.z, 0.1)], "maxy": snappedf(maxy, 0.01)})
			ci += 1; ct = 0.0; i = ci

func _curb_cases(n_max: int) -> Array:
	var sp = Vector3(W.spawn[0], 0, W.spawn[1])
	var all: Array = []
	for key in chunks:
		for e in chunks[key].inst.get("stoop", []):
			all.append([Vector2(e[0] - sp.x, e[1] - sp.z).length(), e])
	all.sort_custom(func(a, b): return a[0] < b[0])
	var space := get_world_3d().direct_space_state
	var out: Array = []
	for it in all:
		if out.size() >= n_max: break
		var e: Array = it[1]
		var nv = Vector3(sin(e[2]), 0, cos(e[2]))
		var o = Vector3(e[0], 0, e[1])
		var st = o + nv * (2.3 - 0.45 + 1.6) + Vector3(0, 0.1, 0)
		var tg = o - nv * 0.22 + Vector3(0, 0.55, 0)
		# skip stoops with a parked car / pole / hydrant in the straight line (the test is about steps, not props)
		var clear := true
		for hh in [0.35, 1.0]:
			var rq = PhysicsRayQueryParameters3D.create(st + Vector3(0, hh, 0), o + nv * 0.6 + Vector3(0, hh, 0))
			var hit = space.intersect_ray(rq)
			if not hit.is_empty() and hit.collider is StaticBody3D: clear = false
		for sx in [-0.5, 0.5]:
			var side = Vector3(nv.z, 0, -nv.x) * sx
			var rq2 = PhysicsRayQueryParameters3D.create(st + side + Vector3(0, 0.35, 0), o + nv * 0.6 + side + Vector3(0, 0.35, 0))
			var h2 = space.intersect_ray(rq2)
			if not h2.is_empty() and h2.collider is StaticBody3D: clear = false
		var pq := PhysicsPointQueryParameters3D.new()
		for hh in [0.3, 0.9]:
			for sx in [-0.4, 0.0, 0.4]:
				pq.position = st + Vector3(nv.z, 0, -nv.x) * sx + Vector3(0, hh, 0)
				if not space.intersect_point(pq, 1).is_empty(): clear = false     # start point inside a parked car
		if clear: out.append([st, tg])
	return out

func start_walk(kind := "el") -> void:
	walk = WalkBot.new()
	walk_kind = kind
	if kind == "curb":
		walk = StepBot.new()
		R_LOAD = 400.0; R_DROP = 600.0
		_stream(true)
		await get_tree().physics_frame
		await get_tree().physics_frame
		walk.cases = _curb_cases(40)
		for c in walk.cases: walk.pts.append(c[1])
		walk.armed = true
		L.player.bot = walk
		L.god = true
		return
	if kind == "grid":
		for q in W.walk_route:
			var p = Vector3(q[0], 0.05, q[1])
			# densify long legs so the steering stays on the street centre
			if not walk.pts.is_empty():
				var prev: Vector3 = walk.pts[-1]
				var n := int(prev.distance_to(p) / 12.0)
				for k in range(1, n):
					walk.pts.append(prev.lerp(p, float(k) / n))
			walk.pts.append(p)
	else:
		var a = Vector3(W.el_frame.a[0], 0.05, W.el_frame.a[1]); var tv = Vector3(W.el_frame.t[0], 0, W.el_frame.t[1])
		var ln: float = W.el_frame.len
		if W.has("el_inside"):     # 1A.3: only the part of the Ave inside the map (the deck runs on behind the barricades)
			var ei: Array = W.el_inside
			a = Vector3(ei[0][0], 0.05, ei[0][1]); ln = Vector2(ei[1][0] - ei[0][0], ei[1][1] - ei[0][1]).length()
		var s := 8.0
		while s < ln - 10.0:
			walk.pts.append(a + tv * s); s += 24.0
	L.player.bot = walk
	L.god = true

func walk_report() -> Dictionary:
	if walk == null: return {}
	if walk is StepBot:
		return {"route": "curb + stoop climb: road -> over the 0.15 m curb -> sidewalk -> up 3 x 0.18 m stoop risers", "cases": walk.cases.size(), "stoops_climbed": walk.ok,
			"curbs_climbed": walk.curb_ok, "fails": walk.fails, "done": walk.done, "time_s": snappedf(walk.t, 0.1), "events": walk.events}
	return {"route": "El corridor SW->NE" if walk_kind == "el" else "street grid loop (A*): spawn > NW > N > NE > E > S > spawn", "waypoints": walk.pts.size(), "reached": walk.i, "done": walk.done, "time_s": snappedf(walk.t, 0.1),
		"dist_m": snappedf(walk.dist, 1.0), "nudges": walk.teleports, "events": walk.events, "chunks_built": built_total, "chunks_live": live.size()}

# ------------------------------------------------------------------ collision audit (--audit): visuals vs colliders, invisible-wall sweep
const AUD_CELL := 8.0
var _vg := {}            # "i,j" -> [AABB] visual volumes (world)

func _vg_add(b: AABB) -> void:
	for i in range(floori(b.position.x / AUD_CELL), floori(b.end.x / AUD_CELL) + 1):
		for j in range(floori(b.position.z / AUD_CELL), floori(b.end.z / AUD_CELL) + 1):
			var k = "%d,%d" % [i, j]
			if not _vg.has(k): _vg[k] = []
			_vg[k].append(b)

func _vg_has(p: Vector3, grow: float) -> bool:
	for b in _vg.get("%d,%d" % [floori(p.x / AUD_CELL), floori(p.z / AUD_CELL)], []):
		if (b as AABB).grow(grow).has_point(p): return true
	return false

func _model_aabb(model: String) -> AABB:
	var r := AABB(); var first := true
	for part in _parts(model):
		var b: AABB = (part[1] as Transform3D) * (part[0] as Mesh).get_aabb()
		r = b if first else r.merge(b)
		first = false
	return r

func run_audit() -> Dictionary:
	R_LOAD = 1e6; R_DROP = 1e7
	_stream(true)
	for i in 4: await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	_vg.clear()
	var lat: float = W.get("el_col_lateral", 7.0)
	var ma := {}
	var n_vis := 0
	# ---- visual volumes
	for key in chunks:
		var c: Dictionary = chunks[key]
		for h in c.get("houses", []):
			var xf = Transform3D(Basis(Vector3.UP, h[2]) * Basis.from_scale(Vector3(h[3], h[4], h[5])), Vector3(h[0], 0, h[1]))
			_vg_add(xf * AABB(Vector3(-0.5, 0, -1), Vector3(1, 1, 1))); n_vis += 1
		for model in c.inst:
			if model in ["el_deck", "wire", "crosswalk", "cwbar", "treepit", "grass_tufts"]: continue
			if model == "el_cols":
				for e in c.inst[model]:
					for lx in [-5.0, 5.0]:
						for lz in [-lat, lat]:
							var p = _ixf(e) * Vector3(lx, 0, lz)
							_vg_add(AABB(p + Vector3(-0.6, 0, -0.6), Vector3(1.2, 5.7, 1.2)))
				continue
			if not ma.has(model): ma[model] = _model_aabb(model)
			for e in c.inst[model]:
				_vg_add(_ixf(e) * (ma[model] as AABB)); n_vis += 1
		for m in ["mass", "yardwall", "curb", "sidewalk", "sidewalk_brick", "alley", "dirt", "grass", "roof"]:
			var fl: Array = c.tris.get(m, [])
			for k in range(0, fl.size(), 9):
				var b = AABB(Vector3(fl[k], fl[k + 1], fl[k + 2]), Vector3.ZERO).expand(Vector3(fl[k + 3], fl[k + 4], fl[k + 5])).expand(Vector3(fl[k + 6], fl[k + 7], fl[k + 8]))
				if m in ["mass", "yardwall"]: b = b.grow(0.7)
				_vg_add(b)
	if ka_station_xf != Transform3D():      # t112u: K&A headhouse piers + stair (one glb, BoxShapes in the layout)
		_vg_add(ka_station_xf * AABB(Vector3(0.0, 0, 7.6), Vector3(31.4, 6.6, 1.6)))
	for k in W.get("kiosks", []):
		_vg_add(Transform3D(Basis(Vector3.UP, k[2]), Vector3(k[0], k[6], k[1])) * AABB(Vector3(-k[3] * 0.5, 0, -k[5] * 0.5), Vector3(k[3], k[4], k[5])))
	# ---- 1. visuals without collision
	var q := PhysicsPointQueryParameters3D.new(); q.collide_with_areas = false
	var miss := {}
	var miss_ex := []
	var probes := 0
	var tests: Array = []        # [tag, point]
	for key in chunks:
		var c: Dictionary = chunks[key]
		for h in c.get("houses", []):
			var xf = Transform3D(Basis(Vector3.UP, h[2]), Vector3(h[0], 0, h[1]))
			tests.append(["house", xf * Vector3(0, 1.0, -0.5 * h[5])])
		for model in c.inst:
			if model in NO_COL or model == "el_cols": continue
			for e in c.inst[model]:
				var xf: Transform3D = _ixf(e)
				var p: Vector3
				if model in ["pole", "rh_street_lamp", "rh_street_lamp_dead", "tree", "hydrant", "ka_signal_pole"]: p = xf.origin + Vector3(0, 0.4, 0)
				elif model == "stoop": p = xf * Vector3(0, 0.06, 0.25)
				else:
					var b: AABB = xf * (ma[model] as AABB)
					p = b.get_center(); p.y = minf(p.y, b.position.y + 0.6)
				tests.append([model, p])
	for t in tests:
		probes += 1
		q.position = t[1]
		if space.intersect_point(q, 1).is_empty():
			miss[t[0]] = miss.get(t[0], 0) + 1
			if miss_ex.size() < 30: miss_ex.append([t[0], snappedf(t[1].x, 0.1), snappedf(t[1].y, 0.1), snappedf(t[1].z, 0.1)])
	for key in chunks:
		var c: Dictionary = chunks[key]
		# mass / yard walls: probe 0.25 m either side of each wall piece at 0.9 m height
		for m in ["mass", "yardwall"]:
			var fl: Array = c.tris.get(m, [])
			for k in range(0, fl.size(), 18):
				var p0 = Vector3(fl[k], fl[k + 1], fl[k + 2]); var p1 = Vector3(fl[k + 3], fl[k + 4], fl[k + 5]); var p2 = Vector3(fl[k + 6], fl[k + 7], fl[k + 8])
				var nn = (p1 - p0).cross(p2 - p0)
				if nn.length() < 1e-4 or absf(nn.normalized().y) > 0.3: continue
				nn = nn.normalized()
				var cc = (p0 + p1 + p2) / 3.0; cc.y = 0.9
				probes += 1
				q.position = cc + nn * 0.25; var e1 = space.intersect_point(q, 1).is_empty()
				q.position = cc - nn * 0.25; var e2 = space.intersect_point(q, 1).is_empty()
				if e1 and e2:
					miss[m] = miss.get(m, 0) + 1
					if miss_ex.size() < 30: miss_ex.append([m, snappedf(cc.x, 0.1), snappedf(cc.y, 0.1), snappedf(cc.z, 0.1)])
		# sidewalk plateaus: a ray straight down must stop on the curb-height plateau, not fall to the road
		for m in ["sidewalk", "sidewalk_brick"]:
			var fl: Array = c.tris.get(m, [])
			for k in range(0, fl.size(), 9):
				var cc = Vector3(fl[k] + fl[k + 3] + fl[k + 6], 0, fl[k + 2] + fl[k + 5] + fl[k + 8]) / 3.0
				var rq = PhysicsRayQueryParameters3D.create(cc + Vector3(0, 2.0, 0), cc + Vector3(0, -1.0, 0))
				var hit = space.intersect_ray(rq)
				probes += 1
				if hit.is_empty() or hit.position.y < 0.02:
					miss["plateau"] = miss.get("plateau", 0) + 1
					if miss_ex.size() < 30: miss_ex.append(["plateau", snappedf(cc.x, 0.1), 0.15, snappedf(cc.z, 0.1)])
	# ---- 2. colliders without visuals (every BoxShape / ramp / plateau triangle of every chunk body)
	var orphans := 0; var orphan_ex := []; var shapes := 0
	for key in live:
		for sb in live[key].get_children():
			if not sb is StaticBody3D: continue
			for cs in sb.get_children():
				var shp = cs.shape
				if shp is BoxShape3D:
					shapes += 1
					var p: Vector3 = cs.global_transform.origin
					if not _vg_has(p, 0.35):
						orphans += 1
						if orphan_ex.size() < 30: orphan_ex.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1), str((shp as BoxShape3D).size)])
				elif shp is ConcavePolygonShape3D:
					var f: PackedVector3Array = shp.get_faces()
					for k in range(0, f.size(), 3):
						shapes += 1
						var cc = (f[k] + f[k + 1] + f[k + 2]) / 3.0
						if not _vg_has(cc, 0.4):
							orphans += 1
							if orphan_ex.size() < 30: orphan_ex.append([snappedf(cc.x, 0.1), snappedf(cc.y, 0.1), snappedf(cc.z, 0.1), "plateau tri"])
	# ---- 3. invisible-wall sweep: horizontal rays from walkable points; every blocking hit must be inside a drawn volume
	var pts: Array = []
	var rt: Array = W.walk_route
	for i in range(1, rt.size()):
		var a = Vector2(rt[i - 1][0], rt[i - 1][1]); var b = Vector2(rt[i][0], rt[i][1])
		var nseg = maxi(1, int(a.distance_to(b) / 4.0))
		for k in nseg:
			var v = a.lerp(b, float(k) / nseg)
			pts.append(Vector3(v.x, 0.0, v.y))
	for key in chunks:
		var fl: Array = chunks[key].tris.get("sidewalk", [])
		for k in range(0, fl.size(), 27):
			pts.append(Vector3((fl[k] + fl[k + 3] + fl[k + 6]) / 3.0, 0.15, (fl[k + 2] + fl[k + 5] + fl[k + 8]) / 3.0))
		var cw: Array = chunks[key].inst.get("cwbar", [])
		for k in range(0, cw.size(), 4):
			pts.append(Vector3(cw[k][0], 0.0, cw[k][1]))
	var inv := 0; var inv_ex := []; var rays := 0; var blocked := 0
	for p in pts:
		for hgt in [0.5, 1.2]:
			for d in 8:
				var dir = Vector3(cos(TAU * d / 8.0), 0, sin(TAU * d / 8.0))
				var o = p + Vector3(0, hgt, 0)
				var rq = PhysicsRayQueryParameters3D.create(o, o + dir * 2.5)
				var hit = space.intersect_ray(rq)
				rays += 1
				if hit.is_empty() or absf(hit.normal.y) > 0.7 or not (hit.collider is StaticBody3D): continue     # world geometry only (not the squad)
				blocked += 1
				if not _vg_has(hit.position, 0.3):
					inv += 1
					if inv_ex.size() < 30: inv_ex.append([snappedf(hit.position.x, 0.1), snappedf(hit.position.y, 0.1), snappedf(hit.position.z, 0.1)])
	# ---- 4. player capsule vs player model
	var pl = L.player; var cap := {}
	for cs in pl.find_children("*", "CollisionShape3D", true, false):
		if cs.shape is CapsuleShape3D: cap = {"radius": cs.shape.radius, "height": cs.shape.height}
	var vb := AABB(); var fst := true
	for mi in pl.find_children("*", "MeshInstance3D", true, false):
		if not (mi as MeshInstance3D).is_visible_in_tree(): continue
		var b: AABB = pl.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		vb = b if fst else vb.merge(b)
		fst = false
	var total_miss := 0
	for k in miss: total_miss += miss[k]
	return {"chunks": live.size(), "visual_volumes": n_vis, "probes": probes, "visuals_without_collision": total_miss, "missing_by_kind": miss, "missing_examples": miss_ex,
		"collider_shapes_checked": shapes, "colliders_without_visual": orphans, "orphan_examples": orphan_ex,
		"sweep_points": pts.size(), "sweep_rays": rays, "sweep_blocking_hits": blocked, "invisible_walls": inv, "invisible_examples": inv_ex,
		"player_capsule": cap, "player_visual_aabb_size": [snappedf(vb.size.x, 0.01), snappedf(vb.size.y, 0.01), snappedf(vb.size.z, 0.01)],
		"clean": total_miss == 0 and orphans == 0 and inv == 0}

# ------------------------------------------------------------------ t130u seamless on-block raids: the raid interior is
# built right behind the real doorway (raid.gd, inworld). While it stands, every map piece that overlaps the house's
# footprint is cut out of the chunk meshes + collision (facade boxes, block mass walls, roof, sidewalk plateau, stoop at the
# door, the big ground box) so the rooms, the basement stairs and the doorway are open. Ends = chunks rebuilt from data.
var ground_mi: MeshInstance3D
var ground_cs: CollisionShape3D
var cut := {}                 # {xf: local->world, xfi, r: [x0, x1, z0, z1] footprint (local), ap: door apron (local)}
var cut_keys := {}            # chunks built with the cut applied
var cut_ground: Node3D = null
var cut_fronts := {}          # t152u: street facades of the rowhouses the cut removes -> redrawn as-is (same atlas cell / tint / lit)
var cut_facade: Node3D = null
const CUT_B := 4000.0

## local frame of a raid house: x along the facade, +z out to the street, door centre at local (-1.6, 0, 0)
## t160u: a door with a marble stoop in front of it has its sill 0.54 m up (3 risers) - the painted door on the facade
## sits there. The house floor goes up to that sill and the real stoop stays, so the front looks exactly like before.
var raid_stoop := false
const STOOP_H := 0.54
func raid_frame(door: Vector3, ang: float) -> Transform3D:
	var b := Basis(Vector3.UP, ang)
	var o: Vector3 = door - b * Vector3(-1.6, 0, 0)
	o.y = 0.15        # sidewalk plateau height (the floor of every house sits on it)
	var f := Vector3(sin(ang), 0, cos(ang))
	# Fast travel can open an address before its sidewalk streams in. Sampling
	# the underlying road instead puts a 15 cm step across the exit. Load just
	# the chunks whose geometry can reach the sample, including overhangs.
	# A surveyed narrow sidewalk can end before the old 1.2 m sample.
	# Match the sill to the surface just outside the raid cutout.
	var sample := door + f * (.12 if city.enabled else 1.2)
	for i in range(floori((sample.x - 24.0) / CH), floori((sample.x + 24.0) / CH) + 1):
		for j in range(floori((sample.z - 24.0) / CH), floori((sample.z + 24.0) / CH) + 1):
			var key := "%d,%d" % [i, j]
			if chunks.has(key) and not live.has(key): _build_chunk(key)
	var q := PhysicsRayQueryParameters3D.create(sample + Vector3(0, 2.0, 0), sample + Vector3(0, -1.0, 0), 1)
	var hit: Dictionary = L.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and absf(hit.position.y - 0.15) < 0.3: o.y = hit.position.y
	var sy := stoop_at(door, ang)
	raid_stoop = sy > -1.0
	if raid_stoop: o.y = sy + STOOP_H
	return Transform3D(b, o)

## t160u: the y of the stoop standing square in front of this doorway (-9 = none). Pure data lookup (no physics).
func stoop_at(door: Vector3, ang: float) -> float:
	var ex := Vector2(cos(ang), -sin(ang)); var ez := Vector2(sin(ang), cos(ang))
	var ci := int(floor(door.x / CH)); var cj := int(floor(door.z / CH))
	for i in [ci - 1, ci, ci + 1]:
		for j in [cj - 1, cj, cj + 1]:
			var k := "%d,%d" % [i, j]
			if not chunks.has(k): continue
			for e in chunks[k].inst.get("stoop", []):
				var d := Vector2(float(e[0]) - door.x, float(e[1]) - door.z)
				if absf(d.dot(ex)) < 0.25 and absf(d.dot(ez) - 0.45) < 0.25:
					return float(e[6]) if e.size() > 6 else 0.15
	return -9.0

func raid_cut_begin(xf: Transform3D, r: Array, ap: Array, keep_stoop := false) -> void:
	var t0 := Time.get_ticks_usec()
	cut = {"xf": xf, "xfi": xf.affine_inverse(), "r": r, "ap": ap, "keep_stoop": keep_stoop}
	var pts: Array = []
	for u in [r[0], r[1]]:
		for v in [r[2], r[3], ap[3]]:
			pts.append(xf * Vector3(u, 0, v))
	var mn := Vector2(1e9, 1e9); var mx := Vector2(-1e9, -1e9)
	for p in pts:
		mn = mn.min(Vector2(p.x, p.z)); mx = mx.max(Vector2(p.x, p.z))
	cut["aabb"] = Rect2(mn - Vector2(1, 1), mx - mn + Vector2(2, 2))
	cut_fronts = {}
	_rebuild_cut_chunks()
	_build_cut_facade()
	if cut_facade == null: cut_facade = Node3D.new(); cut_facade.name = "cut_facade"; add_child(cut_facade)     # streamed chunks fill it in
	# ground: the one big box -> four boxes round the footprint (the basement goes below y = 0)
	if ground_cs: ground_cs.disabled = true
	if ground_mi: ground_mi.visible = false
	cut_ground = Node3D.new(); cut_ground.name = "cut_ground"; add_child(cut_ground)
	var sb := StaticBody3D.new(); cut_ground.add_child(sb)
	var B := CUT_B
	for q in [[-B, r[0], -B, B], [r[1], B, -B, B], [r[0], r[1], -B, r[2]], [r[0], r[1], r[3], B]]:
		var c := Vector3((q[0] + q[1]) * 0.5, 0, (q[2] + q[3]) * 0.5)
		var w := xf * c
		# t130u floor fix: the street-side ground box reaches 0.3 m under the facade so there is no seam at the threshold
		var qz0: float = q[2] - (0.3 if q[2] == r[3] else 0.0)
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(q[1] - q[0], 1.0, q[3] - qz0); cs.shape = bs
		var wc := xf * Vector3((q[0] + q[1]) * 0.5, 0, (qz0 + q[3]) * 0.5)
		cs.transform = Transform3D(xf.basis, Vector3(wc.x, -0.5, wc.z))
		sb.add_child(cs)
		var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(q[1] - q[0], q[3] - q[2])
		mi.transform = Transform3D(xf.basis, Vector3(w.x, 0, w.z))
		_pave(mi, pm)
		cut_ground.add_child(mi)
	print("RAIDCUT begin chunks=%s %.1f ms" % [str(cut_keys.keys()), (Time.get_ticks_usec() - t0) / 1000.0])

func raid_cut_end() -> void:
	if cut.is_empty(): return
	var t0 := Time.get_ticks_usec()
	cut = {}
	var ks: Array = cut_keys.keys()
	cut_keys.clear()
	for k in ks:
		if live.has(k):
			live[k].free(); live.erase(k)
			_build_chunk(k)
	if cut_ground: cut_ground.free(); cut_ground = null
	if cut_facade: cut_facade.free(); cut_facade = null
	cut_fronts = {}
	if ground_cs: ground_cs.disabled = false
	if ground_mi: ground_mi.visible = true
	print("RAIDCUT end chunks=%s %.1f ms" % [str(ks), (Time.get_ticks_usec() - t0) / 1000.0])

func _rebuild_cut_chunks() -> void:
	for k in live.keys():
		if _cut_hits_chunk(k):
			live[k].free(); live.erase(k)
			_build_chunk(k)

func _cut_hits_chunk(key: String) -> bool:
	if cut.is_empty(): return false
	var ij = key.split(",")
	var cr := Rect2(float(ij[0]) * CH - 24.0, float(ij[1]) * CH - 24.0, CH + 48.0, CH + 48.0)     # pieces overhang their chunk
	return cr.intersects(cut.aabb)

func _lc(p: Vector3) -> Vector2:
	var q: Vector3 = cut.xfi * Vector3(p.x, 0, p.z)
	return Vector2(q.x, q.z)

func _wc(u: Vector2, y: float) -> Vector3:
	var w: Vector3 = cut.xf * Vector3(u.x, 0, u.y)
	return Vector3(w.x, y, w.z)

func _cut_in(p: Vector3, r: Array, grow: float) -> bool:
	var q := _lc(p)
	return q.x > r[0] - grow and q.x < r[1] + grow and q.y > r[2] - grow and q.y < r[3] + grow

## instanced props: anything standing inside the house goes, the stoop / railing / clutter on the doorway apron goes
func _cut_inst_hidden(model: String, e: Array) -> bool:
	var p := Vector3(e[0], 0, e[1])
	var q := _lc(p)
	var r: Array = cut.r
	if q.x > r[0] and q.x < r[1] and q.y > r[2] and q.y < r[3] - 0.45: return true
	# t160u: what hangs on the facade (awnings, window AC units, tags) and the stoop of a raised house stay: the front
	# must look the same as before the door went in; only loose clutter on the doorway apron is cleared away
	if model == "contact" and e[6] > .1 and bool(cut.get("keep_stoop", false)): return false
	if model == "cornice": return _cut_in(p,cut.r,float(e[3]) * .52)
	if model in ["porch","seat"] or model.begins_with("mural"): return _cut_in(p,cut.r,1.0)
	if model.begins_with("awning") or model in ["winac", "graf"]: return false
	if model == "stoop" and bool(cut.get("keep_stoop", false)): return false
	if _cut_in(p, cut.ap, 0.0) and not model in ["dec", "cwbar", "crosswalk", "ka_zebra", "wire", "pole", "rh_street_lamp", "light_pool", "arm_light", "el_light", "tree", "treepit"]: return true
	return false

## the 4 convex regions that make up "everything but the footprint"
func _cut_regions() -> Array:
	var r: Array = cut.r; var B := CUT_B
	return [PackedVector2Array([Vector2(-B, -B), Vector2(r[0], -B), Vector2(r[0], B), Vector2(-B, B)]),
		PackedVector2Array([Vector2(r[1], -B), Vector2(B, -B), Vector2(B, B), Vector2(r[1], B)]),
		PackedVector2Array([Vector2(r[0], -B), Vector2(r[1], -B), Vector2(r[1], r[2]), Vector2(r[0], r[2])]),
		PackedVector2Array([Vector2(r[0], r[3]), Vector2(r[1], r[3]), Vector2(r[1], B), Vector2(r[0], B)])]

static func _area2(a: PackedVector2Array) -> float:
	var s := 0.0
	for i in a.size():
		var p: Vector2 = a[i]; var q: Vector2 = a[(i + 1) % a.size()]
		s += p.x * q.y - q.x * p.y
	return s * 0.5

func _rect_hits(mn: Vector2, mx: Vector2) -> bool:
	var r: Array = cut.r
	return mx.x > r[0] and mn.x < r[1] and mx.y > r[2] and mn.y < r[3]

## flat triangle soup (9 floats per tri) minus the footprint prism (floors / roofs clipped in plan, walls along their run)
func _cut_tris(tr: Array) -> Array:
	var out: Array = []
	var regs := _cut_regions()
	var r: Array = cut.r
	for k in range(0, tr.size(), 9):
		var P := [Vector3(tr[k], tr[k + 1], tr[k + 2]), Vector3(tr[k + 3], tr[k + 4], tr[k + 5]), Vector3(tr[k + 6], tr[k + 7], tr[k + 8])]
		var Q := PackedVector2Array([_lc(P[0]), _lc(P[1]), _lc(P[2])])
		var mn: Vector2 = Q[0].min(Q[1]).min(Q[2]); var mx: Vector2 = Q[0].max(Q[1]).max(Q[2])
		if not _rect_hits(mn, mx):
			for j in 9: out.append(tr[k + j])
			continue
		var ar := _area2(Q)
		if absf(ar) > 1e-4:
			# plan-clipped piece: y from the triangle's plane (barycentric in plan)
			for reg in regs:
				for poly in Geometry2D.intersect_polygons(Q, reg):
					if poly.size() < 3 or absf(_area2(poly)) < 1e-5: continue
					if signf(_area2(poly)) != signf(ar): poly.reverse()
					for i in range(1, poly.size() - 1):
						for u in [poly[0], poly[i], poly[i + 1]]:
							var bc := _bary(u, Q[0], Q[1], Q[2])
							var y: float = P[0].y * bc.x + P[1].y * bc.y + P[2].y * bc.z
							var w := _wc(u, y)
							out.append(w.x); out.append(w.y); out.append(w.z)
			continue
		# vertical wall triangle: clip along its run (s) between where the run enters / leaves the footprint
		var a: Vector2 = Q[0]; var dir := Vector2.ZERO; var best := 0.0
		for i in 3:
			for j in 3:
				var dd: float = Q[i].distance_to(Q[j])
				if dd > best: best = dd; a = Q[i]; dir = (Q[j] - Q[i])
		if best < 1e-4:
			for j in 9: out.append(tr[k + j])
			continue
		dir = dir.normalized()
		var s0 := -1e9; var s1 := 1e9
		for ax in 2:
			var pp: float = a.x if ax == 0 else a.y; var dd2: float = dir.x if ax == 0 else dir.y
			var lo: float = r[0] if ax == 0 else r[2]; var hi: float = r[1] if ax == 0 else r[3]
			if absf(dd2) < 1e-6:
				if pp <= lo or pp >= hi: s0 = 1; s1 = 0
			else:
				var ta := (lo - pp) / dd2; var tb := (hi - pp) / dd2
				s0 = maxf(s0, minf(ta, tb)); s1 = minf(s1, maxf(ta, tb))
		if s0 >= s1:
			for j in 9: out.append(tr[k + j])
			continue
		var S := PackedVector2Array()
		for i in 3: S.append(Vector2((Q[i] - a).dot(dir), P[i].y))
		var sa := _area2(S)
		for reg in [PackedVector2Array([Vector2(-CUT_B, -CUT_B), Vector2(s0, -CUT_B), Vector2(s0, CUT_B), Vector2(-CUT_B, CUT_B)]),
				PackedVector2Array([Vector2(s1, -CUT_B), Vector2(CUT_B, -CUT_B), Vector2(CUT_B, CUT_B), Vector2(s1, CUT_B)])]:
			for poly in Geometry2D.intersect_polygons(S, reg):
				if poly.size() < 3 or absf(_area2(poly)) < 1e-5: continue
				if signf(_area2(poly)) != signf(sa): poly.reverse()
				for i in range(1, poly.size() - 1):
					for u in [poly[0], poly[i], poly[i + 1]]:
						var w := _wc(a + dir * u.x, u.y)
						out.append(w.x); out.append(w.y); out.append(w.z)
	return out

static func _bary(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var v0 := b - a; var v1 := c - a; var v2 := p - a
	var d := v0.x * v1.y - v1.x * v0.y
	if absf(d) < 1e-9: return Vector3(1, 0, 0)
	var v := (v2.x * v1.y - v1.x * v2.y) / d
	var w := (v0.x * v2.y - v2.x * v0.y) / d
	return Vector3(1.0 - v - w, v, w)

## a collision box that overlaps the footprint: replaced by convex prisms of what is left outside it (true = handled)
func _cut_box(sb: StaticBody3D, bx: Array, cleared_props: Array) -> bool:
	var bas := Basis(Vector3.UP, bx[2])
	var c := Vector3(bx[0], 0, bx[1])
	var hx: float = maxf(bx[3], 0.05) * 0.5; var hz: float = maxf(bx[5], 0.05) * 0.5
	# Loose props hidden from the doorway can have off-centre collision
	# boxes. Match their origin and rotation so the entry stays walkable.
	if bx[4] < 2.0 and _cut_in(c, cut.ap, 0.0):
		for e in cleared_props:
			if not is_equal_approx(e[2], bx[2]): continue
			var local := bas.inverse() * (Vector3(e[0], 0, e[1]) - c)
			if absf(local.x) <= hx and absf(local.z) <= hz: return true
	var Q := PackedVector2Array()
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		Q.append(_lc(c + bas * Vector3(s.x * hx, 0, s.y * hz)))
	var mn: Vector2 = Q[0]; var mx: Vector2 = Q[0]
	for q in Q: mn = mn.min(q); mx = mx.max(q)
	if not _rect_hits(mn, mx): return false
	var y0: float = bx[6]; var y1: float = bx[6] + maxf(bx[4], 0.05)
	for reg in _cut_regions():
		for poly in Geometry2D.intersect_polygons(Q, reg):
			if poly.size() < 3 or absf(_area2(poly)) < 0.004: continue
			var pts := PackedVector3Array()
			for u in poly:
				pts.append(_wc(u, y0)); pts.append(_wc(u, y1))
			var cs := CollisionShape3D.new(); var sh := ConvexPolygonShape3D.new(); sh.points = pts; cs.shape = sh
			sb.add_child(cs)
	return true

func open_raid_window(opening: Rect2) -> void:
	if cut.is_empty(): return
	cut["window"] = opening
	_build_cut_facade()

# Subtract the opening in each affected facade's original UV coordinates.
# Keeping it in the cut also covers chunks streamed in during a retake.
func _window_rects(rects: Array, local: Transform3D, window: Rect2) -> Array:
	var a := local * Vector3(window.position.x, window.position.y, 0)
	var b := local * Vector3(window.end.x, window.end.y, 0)
	var out := []
	for r in rects:
		var l := maxf(r[0], a.x)
		var h := minf(r[1], b.x)
		var bottom := maxf(r[2], a.y)
		var top := minf(r[3], b.y)
		if l >= h or bottom >= top:
			out.append(r)
			continue
		if r[0] < l: out.append([r[0], l, r[2], r[3]])
		if r[1] > h: out.append([h, r[1], r[2], r[3]])
		if r[2] < bottom: out.append([l, h, r[2], bottom])
		if r[3] > top: out.append([l, h, top, r[3]])
	return out

## rowhouse facade boxes (visual): the house the raid is in disappears, a neighbour that pokes into the footprint is
## trimmed to what is left beside / behind it (same variant, same facing)
## t152u: raid start must not change how the house looks from the street -> every rowhouse front the cut took out is drawn
## again with the same shader and instance data, leaving real openings clear.
## It sits >= 0.19 m out in the raid frame so the raid's own brick skin / boarded windows (z <= 0.17) stay hidden behind it.
func _build_cut_facade() -> void:
	if cut.is_empty(): return
	if cut_facade: cut_facade.free(); cut_facade = null
	if cut_fronts.is_empty(): return
	cut_facade = Node3D.new(); cut_facade.name = "cut_facade"; add_child(cut_facade)
	var xf: Transform3D = cut.xf
	for key in cut_fronts:
		var h: Array = cut_fronts[key]
		var T := Transform3D(Basis(Vector3.UP, h[2]) * Basis.from_scale(Vector3(h[3], h[4], h[5])), Vector3(h[0], 0, h[1]))
		var Ti := T.affine_inverse()
		var zl: float = (cut.xfi * Vector3(h[0], 0, h[1])).z
		var dz: float = (maxf(zl, 0.19) - zl + 0.005) / float(h[5])
		var a: Vector3 = Ti * (xf * Vector3(-2.15, 0, 0)); var b: Vector3 = Ti * (xf * Vector3(-1.05, 0, 0))
		var ht: Vector3 = Ti * (xf * Vector3(-1.6, 2.15, 0))
		var hb: Vector3 = Ti * (xf * Vector3(-1.6, 0.0, 0))       # t160u: the sill (0.54 m up on a stoop house)
		var hx0 := minf(a.x, b.x); var hx1 := maxf(a.x, b.x); var hy1: float = ht.y; var hy0: float = clampf(hb.y, 0.0, 1.0)
		var rects: Array = []
		if hx1 > -0.5 and hx0 < 0.5:
			if hx0 > -0.5: rects.append([-0.5, hx0, 0.0, 1.0])
			if hx1 < 0.5: rects.append([hx1, 0.5, 0.0, 1.0])
			rects.append([maxf(hx0, -0.5), minf(hx1, 0.5), clampf(hy1, 0.0, 1.0), 1.0])
			if hy0 > 0.001: rects.append([maxf(hx0, -0.5), minf(hx1, 0.5), 0.0, hy0])
		else:
			rects.append([-0.5, 0.5, 0.0, 1.0])
		if cut.has("window"):
			rects = _window_rects(rects, Ti * xf, cut.window)
			if rects.is_empty(): continue
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in rects:
			var vs := [Vector3(q[0], q[2], dz), Vector3(q[1], q[2], dz), Vector3(q[1], q[3], dz), Vector3(q[0], q[3], dz)]
			for j in [0, 2, 1, 0, 3, 2]:
				var v: Vector3 = vs[j]
				st.set_color(Color(1, 0, 0)); st.set_normal(Vector3(0, 0, 1)); st.set_uv(Vector2(v.x + 0.5, 1.0 - v.y))
				st.add_vertex(v)
		var m: ArrayMesh = st.commit()
		m.surface_set_material(0, mat.house)
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
		mm.mesh = m; mm.instance_count = 1
		mm.set_instance_transform(0, T)
		mm.set_instance_custom_data(0, Color((float(h[6]) + 0.5) / 104.0, float(h[7]), float(h[8]), 0.0))
		var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cut_facade.add_child(mmi)
	print("RAIDFACADE kept=%d (original facade shader + atlas cells, doorway open)" % cut_fronts.size())

func _cut_houses(hs: Array) -> Array:
	var out: Array = []
	var r: Array = cut.r
	var fy: float = cut.xf.basis.get_euler().y
	for h in hs:
		var bas := Basis(Vector3.UP, h[2])
		var fr := Vector3(h[0], 0, h[1])
		var Q: Array = []
		for s in [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, -1), Vector2(-0.5, -1)]:
			Q.append(_lc(fr + bas * Vector3(s.x * h[3], 0, s.y * h[5])))
		var mn: Vector2 = Q[0]; var mx: Vector2 = Q[0]
		for q in Q: mn = mn.min(q); mx = mx.max(q)
		if not (mx.x > r[0] + 0.05 and mn.x < r[1] - 0.05 and mx.y > r[2] + 0.05 and mn.y < r[3] - 0.05):
			out.append(h); continue
		var dy := wrapf(float(h[2]) - fy, -PI, PI)
		var flip := absf(dy) > PI * 0.5
		if absf(absf(dy) - (PI if flip else 0.0)) > 0.08:
			var cq: Vector2 = (mn + mx) * 0.5
			if not (cq.x > r[0] and cq.x < r[1] and cq.y > r[2] and cq.y < r[3]): out.append(h)
			continue
		if not flip and absf(mx.y - r[3]) < 1.0: cut_fronts["%.2f,%.2f" % [h[0], h[1]]] = h
		var pieces: Array = []      # [x0, x1, z0, z1] local
		if mn.x < r[0] - 0.1: pieces.append([mn.x, minf(r[0], mx.x), mn.y, mx.y])
		if mx.x > r[1] + 0.1: pieces.append([maxf(r[1], mn.x), mx.x, mn.y, mx.y])
		var ix0: float = maxf(mn.x, r[0]); var ix1: float = minf(mx.x, r[1])
		if ix1 - ix0 > 0.1:
			if mn.y < r[2] - 0.1: pieces.append([ix0, ix1, mn.y, r[2]])
			if mx.y > r[3] + 0.1: pieces.append([ix0, ix1, r[3], mx.y])
		for pc in pieces:
			var w: float = pc[1] - pc[0]; var d: float = pc[3] - pc[2]
			if w < 0.1 or d < 0.1: continue
			var fz: float = pc[2] if flip else pc[3]
			var fw := _wc(Vector2((pc[0] + pc[1]) * 0.5, fz), 0.0)
			var h2: Array = h.duplicate()
			h2[0] = fw.x; h2[1] = fw.z; h2[3] = w; h2[5] = d
			out.append(h2)
	return out
