## Stream the municipal outline layer alongside the rest of the open world.
## Keeping the model and collision faces together also lets the raid cutout
## clip both with the same operation. No GIS dependency in the player.
extends RefCounted

const AS = preload("res://scripts/assets.gd")
const PATH = "data/philadelphia.world"
var lanes := []
var shops = preload("res://scripts/game/shopfronts.gd").new()
var panel: ArrayMesh
var enabled := false

func layout(world) -> Dictionary:
	var path := AS.path_abs(PATH)
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var length := f.get_32()
		if length > 0 and length < 64000000:
			var raw := f.get_buffer(f.get_length() - 4).decompress(length, FileAccess.COMPRESSION_GZIP)
			var data = JSON.parse_string(raw.get_string_from_utf8())
			if data is Dictionary and data.get("city") == 1 and data.has("chunks"):
				if FileAccess.file_exists(AS.path_abs("data/corridor.json")):
					var corridor: Dictionary = world._json("data/corridor.json")
					lanes = corridor.lanes
					shops.setup(world,data.chunks,corridor.shops)
				enabled = true
				world.W.el_col_skip.append_array(data.get("open_spans", []))
				for i in world.W.blocks.size():
					var b: Dictionary = world.W.blocks[i]
					if data.has("curbs"): b.parts = [data.curbs[i]]
					b.erase("garage")
					if b.id == "K-070": b.kind = "park"
				print("CITY Philadelphia exterior layer ", data.counts)
				return data
		push_error("Invalid Philadelphia exterior data. Loading original layout.")
	return world._json("data/world_layout.json")

func materials(world) -> void:
	if not enabled: return
	var mat: Dictionary = world.mat
	mat.citywall = world._tri_mat("tile_rh_brick", .56, Color(.51,.40,.36))
	mat.citywall.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.marble = world._flat(Color(.55,.535,.49))
	mat.roof.albedo_color = Color(.37,.356,.35)
	mat.citytop = world._tri_mat("tile_rh_concrete", .2, Color.WHITE)
	mat.citytop.vertex_color_use_as_albedo = true
	mat.citytop.vertex_color_is_srgb = true
	mat.citytop.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.cornice = world._flat(Color(.43,.395,.34))
	mat.bulb = world._flat(Color(.98,.85,.63))
	mat.bulb.emission_enabled = true
	mat.bulb.emission = Color(1,.74,.46)
	mat.bulb.emission_energy_multiplier = .95
	mat.earth = world._tri_mat("tile_rh_concrete", 0.25, Color(.41,.36,.31))
	mat.green = world._tri_mat("tile_rh_concrete", 0.26, Color(.25,.40,.21))
	mat.paving = world._tri_mat("tile_rh_asphalt", 0.18, Color(.43,.44,.46))
	mat.walk = world._tri_mat("tile_rh_concrete", 0.22, Color(.8,.72,.61))
	for m in [mat.green,mat.walk,mat.paving,mat.earth]:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.iron = world._flat(Color(.15,.22,.22))
	mat.wood = world._flat(Color(.55,.32,.18))
	mat.sign = world._flat(Color(.026,.255,.20))
	for i in 3:
		var m := StandardMaterial3D.new()
		m.albedo_texture = world._tex_rel("assets/kad/mural%d.png" % i)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1
		mat["mural%d" % i] = m
	panel = world._house_mesh(true)

func facades(world, root: Node3D, c: Dictionary, cut: bool) -> void:
	var bays: Array = c.get("panels", [])
	if cut:
		bays = bays.filter(func(e):
			var p := Vector3(e[0],0,e[1])
			return not world._cut_in(p, world.cut.r, float(e[3]) * .52))
	if not bays.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = panel
		mm.instance_count = bays.size()
		for i in bays.size():
			var e: Array = bays[i]
			var basis := Basis(Vector3.UP,e[2]) * Basis.from_scale(Vector3(e[3],e[4],1))
			mm.set_instance_transform(i,Transform3D(basis,Vector3(e[0],e[8],e[1])))
			mm.set_instance_custom_data(i,Color((e[5]+.5)/104.,e[6],e[7],e[9]))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	shops.detail(world,root,bays)
	shops.stores(world,root,c,cut)
	for e in c.get("blades",[]):
		var basis := Basis(Vector3.UP,e[2])
		signboard(root,Vector3(e[0],e[4],e[1])+basis.x*.93,basis,e[3],world.mat.sign,2.12,.32,47.)

func signboard(root: Node3D, p: Vector3, rot: Basis, text: String, material: Material, width: float, height: float, distance: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width,height,.06)
	mesh.material = material
	var board := MeshInstance3D.new()
	board.mesh = mesh
	board.transform = Transform3D(rot,p)
	board.visibility_range_end = distance
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(board)
	for side in [-1,1]:
		var label := Label3D.new()
		label.text = text
		label.pixel_size = minf(height/80.,width/(maxi(1,text.length())*33.))
		label.font_size = 48
		label.outline_size = 0
		label.modulate = Color(.99,.98,.87)
		label.position.z = .039*side
		label.rotation.y = 0 if side > 0 else PI
		label.visibility_range_end = distance
		board.add_child(label)

# Under the El, pairs of fixtures repeat every few columns. Project one cheap
# patch per head on wet asphalt. Keep the spot pool for freestanding lamps.
func light_pools(fixtures: Dictionary) -> void:
	var patches := []
	for model in ["el_light","arm_light"]:
		for e in fixtures.get(model, []):
			var arm: bool = model == "arm_light"
			var offset := 1.72 if arm else 0.
			var d := 11.0 if arm else 8.0
			patches.append([e[0]+cos(e[2])*offset,e[1]-sin(e[2])*offset,0.,d,1.,d,.027])
	if not patches.is_empty(): fixtures.light_pool = patches

# Match the +X noses and dimensions of the street vehicle GLBs. The cropped
# models have flat rear faces, so share this trim across the parked fleet too.
func vehicle_trim(world, model: String) -> Array:
	var half: float = {"veh_sedan":2.3,"veh_suv":2.4,"veh_van":2.55,"rh_sedan":2.35}[model]
	var back := -half-.033
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color("222831"))
	world._bx(st,Vector3(back,.335,0),Vector3(.08,.127,1.73))
	world._bx(st,Vector3(back,.63,0),Vector3(.031,.18,1.61))
	st.set_color(Color("9ba3a6"))
	world._bx(st,Vector3(back-.043,.375,0),Vector3(.016,.029,1.69))
	world._bx(st,Vector3(back-.018,.721,0),Vector3(.018,.027,1.48))
	st.set_color(Color("efe6c7"))
	world._bx(st,Vector3(back-.027,.585,0),Vector3(.02,.15,.335))
	st.set_color(Color("28466c"))
	world._bx(st,Vector3(back-.041,.652,0),Vector3(.01,.023,.335))
	for j in 6:
		world._bx(st,Vector3(back-.04,.585,(j-2.5)*.044),Vector3(.009,.062,.018))
	for side in [-1.,1.]:
		st.set_color(Color("911d21"))
		world._bx(st,Vector3(back-.027,.704,.656*side),Vector3(.035,.158,.328))
		st.set_color(Color("df9b55"))
		world._bx(st,Vector3(back-.047,.666,.774*side),Vector3(.014,.067,.082))
		st.set_color(Color("e6e0cb"))
		world._bx(st,Vector3(back-.048,.692,.556*side),Vector3(.014,.044,.085))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = .57
	return world._commit(st,m)

func parts(w, model: String) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if model.begins_with("mural"):
		w._quad(st,[Vector3(-.5,0,0),Vector3(.5,0,0),Vector3(.5,1,0),Vector3(-.5,1,0)],
			[Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)],Vector3.BACK)
		return [w._commit(st,w.mat[model])]
	if model == "contact" or model == "light_pool":
		# Share the same falloff geometry for instanced lighting and shade.
		var fade := GradientTexture2D.new()
		fade.width = 64
		fade.height = 64
		fade.fill = GradientTexture2D.FILL_RADIAL
		fade.fill_from = Vector2(.5,.5)
		fade.fill_to = Vector2(1,.5)
		fade.gradient = Gradient.new()
		var tint := Color(.82,.55,.29,.13) if model == "light_pool" else Color(0,0,0,.63)
		fade.gradient.colors = PackedColorArray([tint,Color(tint,0.)])
		var shade := StandardMaterial3D.new()
		shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shade.albedo_texture = fade
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE
		plane.material = shade
		return [[plane,Transform3D.IDENTITY]]
	if model == "cornice":
		# Shallow pressed-metal coping, fascia and lower lip, sized to the bay.
		w._bx(st,Vector3(0,.983,.065),Vector3(1,.022,.18))
		w._bx(st,Vector3(0,.996,.12),Vector3(1,.008,.32))
		w._bx(st,Vector3(0,.971,.094),Vector3(1,.006,.24))
		w._bx(st,Vector3(-.488,.49,.075),Vector3(.017,.96,.095))
		return [w._commit(st,w.mat.cornice)]
	if model == "arm_light" or model == "el_light":
		var arm: bool = model == "arm_light"
		var x := 1.72 if arm else 0.
		if arm:
			w._bx(st,Vector3(.85,.03,0),Vector3(1.7,.082,.082))
			w._bx(st,Vector3(.06,-.13,0),Vector3(.22,.57,.22))
		w._bx(st,Vector3(x,.09,0),Vector3(.76,.19,.38))
		var casing = w._commit(st,w.mat.iron)
		var lens := SurfaceTool.new()
		lens.begin(Mesh.PRIMITIVE_TRIANGLES)
		w._bx(lens,Vector3(x,-.025,0),Vector3(.63,.06,.29))
		return [casing,w._commit(lens,w.mat.bulb)]
	if model == "porch":
		for dir in [-.76,.76]:
			w._bx(st,Vector3(dir,1.45,.78),Vector3(.055,2.56,.055))
			w._bx(st,Vector3(dir,1.06,.43),Vector3(.055,.07,.84))
			for i in 5:
				w._bx(st,Vector3(dir,.64,.15*i+.09),Vector3(.03,.83,.03))
		return [w._commit(st,w.mat.iron)]
	if model == "seat":
		for x in [-.67,.67]:
			w._bx(st,Vector3(x,.24,0),Vector3(.1,.48,.49))
			w._bx(st,Vector3(x,.64,-.25),Vector3(.085,.55,.075))
		var base = w._commit(st,w.mat.iron)
		var slats := SurfaceTool.new()
		slats.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 4:
			w._bx(slats,Vector3(0,.49,.145*i-.21),Vector3(1.86,.06,.12))
		for i in 3:
			w._bx(slats,Vector3(0,.62+.125*i,-.22),Vector3(1.86,.10,.055))
		return [base,w._commit(slats,w.mat.wood)]
	return []

# Four uneven lobes in one mesh. Reuse the existing instanced trunk.
func canopy() -> ArrayMesh:
	var leaf := SphereMesh.new()
	leaf.radius = 1.0
	leaf.height = 2.0
	leaf.radial_segments = 6
	leaf.rings = 2
	var a := leaf.surface_get_arrays(0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lobe in [Vector4(-.75,3.68,.18,1.22),Vector4(.78,3.35,.56,1.12),
			Vector4(.26,3.82,-.81,1.28),Vector4(-.12,4.72,.15,1.44)]:
		for i in a[Mesh.ARRAY_INDEX]:
			var n: Vector3 = a[Mesh.ARRAY_NORMAL][i]
			var pt: Vector3 = a[Mesh.ARRAY_VERTEX][i]
			var light := clampf((lobe.y + pt.y * lobe.w - 2.4) / 3.8, 0, 1)
			st.set_color(Color(.086,.16,.11).lerp(Color(.33,.45,.21),light))
			st.set_normal(n)
			st.add_vertex(Vector3(lobe.x,lobe.y,lobe.z) + pt * lobe.w * Vector3(1,.90,1))
	st.index()
	var leaves := StandardMaterial3D.new()
	leaves.vertex_color_use_as_albedo = true
	leaves.vertex_color_is_srgb = true
	leaves.roughness = 1.0
	st.set_material(leaves)
	return st.commit()
