## El geometry, in metres along the track. Batch by finish
## and instance the same rolling stock on both lines.
extends RefCounted

const STEEL = "466361"
const EDGE = "203637"
const GOLD = "ffb927"
const LAMP = "fff3ce"
const SILVER = "a5b1b5"
const BLUE = "1560a8"
const RED = "cd3d30"
const RUBBER = "151d24"
var w
var paint: SurfaceTool
var lit: SurfaceTool

func _init(world) -> void:
	w = world
	_begin()

func _begin() -> void:
	paint = SurfaceTool.new()
	lit = SurfaceTool.new()
	for st in [paint, lit]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

func box(c: Vector3, size: Vector3, color: String, light := false) -> void:
	var st := lit if light else paint
	st.set_color(Color(color))
	w._bx(st, c, size)

# Project tileable finishes in metres. The street box helper uses one
# constant UV, which would sample just one pixel over the entire car.
var skins := {}
var details := {}

func _skin(kind: String) -> StandardMaterial3D:
	if skins.has(kind): return skins[kind]
	var img := Image.create(128,128,false,Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9411
	for y in 128:
		var grain := rng.randf_range(.82,1.)
		for x in 128:
			var v := grain * rng.randf_range(.93,1.)
			if kind=="rubber":
				v = rng.randf_range(.58,.86)
				if rng.randf()<.05: v = 1.
				if x==0 or y==0: v = .38
			elif kind=="cloth":
				v = rng.randf_range(.68,.92)
				if (x+y)%16<3 or (x-y)%24==0: v = 1.
			img.set_pixel(x,y,Color(v,v,v))
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = .46 if kind=="metal" else .9
	mat.metallic = .23 if kind=="metal" else 0.
	skins[kind] = mat
	return mat

func panel(c: Vector3, size: Vector3, tint: String, kind := "metal") -> void:
	if not details.has(kind):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(_skin(kind))
		details[kind] = surface
	var st: SurfaceTool = details[kind]
	var cube := BoxMesh.new()
	cube.size = size
	var a := cube.get_mesh_arrays()
	for i in a[Mesh.ARRAY_INDEX]:
		var v: Vector3 = a[Mesh.ARRAY_VERTEX][i]
		var n: Vector3 = a[Mesh.ARRAY_NORMAL][i]
		var uv := Vector2(v.z if absf(n.x)>.5 else v.x,v.z if absf(n.y)>.5 else v.y)
		st.set_color(Color(tint))
		st.set_uv(uv * (Vector2(.74,2.3) if kind=="metal" else Vector2(1.8,1.8)))
		st.set_normal(n)
		st.add_vertex(c+v)

# A single transparent face per pane keeps the tint consistent from
# either side, including when the two trains pass each other.
func glass(c: Vector3, width: float, height: float, cab := false) -> void:
	if not details.has("glass"):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color("456a82",.11)
		surface.set_material(mat)
		details["glass"] = surface
	var dx := (Vector3.BACK if cab else Vector3.RIGHT)*width*.5
	var dy := Vector3.UP*height*.5
	for v in [-dx-dy,-dx+dy,dx+dy,-dx-dy,dx+dy,dx-dy]:
		details["glass"].add_vertex(c+v)

func finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for st in [paint, lit]:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = .69
		if st == lit: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st.set_material(mat)
		st.commit(mesh)
	for st in details.values(): st.commit(mesh)
	details.clear()
	_begin()
	return mesh

func put(parent: Node3D, mesh: Mesh, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.position = pos
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 365
	parent.add_child(mi)
	return mi

func sign_at(parent: Node3D, pos: Vector3, label: String, width: float, height: float, across := false) -> void:
	var rot := Basis(Vector3.UP, PI / 2 if across else 0.0)
	w.city.signboard(parent, pos, rot, label, w.mat.kiosk_trim, width, height, 160.)

func platform(parent: Node3D, station: String, half: float, side: float, gap: float, exit_x: float) -> void:
	# Origin at the stopping mark, platform surface y=0.
	box(Vector3(0,-.71,5.425*side), Vector3(half*2,1.18,4.35), "686961")
	box(Vector3(0,-.06,5.425*side), Vector3(half*2+.01,.12,4.36), "a8a69a")
	box(Vector3(0,.006,3.54*side), Vector3(half*2,.015,.53), GOLD)
	for i in range(-int(half)+1,int(half)):
		box(Vector3(i,.016,3.54*side), Vector3(.025,.012,.53), "bc821a")
		if i % 3 == 0: box(Vector3(i,.002,5.7*side), Vector3(.016,.007,3.76), "676966")
		if i % 2 == 0 and absf(i-gap) > 1.8:
			box(Vector3(i,.56,7.46*side), Vector3(.075,1.12,.075), STEEL)
	for end in [-half,half]:
		var edge: float = gap + signf(end)*1.7
		for y in [.4, .77, 1.1]:
			box(Vector3((end+edge)/2,y,7.46*side), Vector3(absf(end-edge),.066,.066), STEEL)
			box(Vector3(end,y,5.4*side), Vector3(.07,.07,4.3), STEEL)
		for z in [3.3,5.4,7.46]: box(Vector3(end,.55,z*side), Vector3(.09,1.1,.09), STEEL)
		sign_at(parent,Vector3(end, -4.86,5.36*side),station+" STATION",4.5,.7,true)
	# Leave the K&A headhouse roof in place over the north end.
	var start := -half+2.
	var stop := 10.0 if station == "ALLEGHENY" else half-2.
	var mid := (start+stop)*.5
	box(Vector3(mid,3.18,5.56*side),Vector3(stop-start,.18,4.48),STEEL)
	for z in [3.35,7.77]:
		box(Vector3(mid,3.07,z*side),Vector3(stop-start,.34,.10),EDGE)
		box(Vector3(mid,3.12,z*side),Vector3(stop-start,.05,.11),SILVER)
	for x in range(int(start)+1,int(stop),5):
		if absf(x-gap)<1.9 or absf(x-exit_x)<1.1: continue
		box(Vector3(x,1.54,7.17*side),Vector3(.17,3.08,.17),STEEL)
		box(Vector3(x,.27,7.17*side),Vector3(.26,.54,.26),EDGE)
		box(Vector3(x,2.99,5.55*side),Vector3(.16,.19,4.25),STEEL)
		box(Vector3(x,2.86,5.35*side),Vector3(.22,.065,2.2),LAMP,true)
	for x in [-20.,0.,20.]:
		sign_at(parent,Vector3(x,2.14,7.12*side),"M   /   "+station,4.95,.74)
		for post in [-2.25,2.25]:
			box(Vector3(x+post,1.25,7.13*side),Vector3(.06,2.5,.06),EDGE)
	sign_at(parent,Vector3(exit_x,2.48,5.59*side),"EXIT   /   STREET",3.1,.48,true)
	for x in [-20.8,-11.2,-4.8,4.8,11.2,20.8]:
		for dx in [-.72,.72]:
			box(Vector3(x+dx,.02,4.02*side),Vector3(.12,.018,.41),LAMP,true)
	put(parent,finish())

func stairs(parent: Node3D, station: String, run: float, rise: float, side: float) -> void:
	# Stair root at sidewalk. The continuous collision plane runs through the nosings.
	box(Vector3(.21,-.145,0),Vector3(.42,.29,1.94),EDGE)
	var step := Vector3(run/60.,rise/60.,0.)
	for i in 60:
		var p := step*(i+.5)
		box(p-Vector3.UP*step.y*.5,Vector3(step.x+.002,step.y,1.94),"838982")
		box(p-Vector3(step.x*.43,0,0),Vector3(.055,.022,1.94),GOLD if i%10==0 else SILVER)
		if i%4 == 0:
			for z in [-.96,.96]: box(p+Vector3(0,.38,z),Vector3(.055,1.32,.055),STEEL)
	for z in [-.96,.96]:
		for y in [-.18,.54,1.03]:
			var beam := BoxMesh.new()
			beam.size = Vector3(Vector2(run,rise).length(),.36 if y<0 else .07,.085)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(STEEL if y<0 else SILVER)
			beam.material = mat
			put(parent,beam,Vector3(run*.5,rise*.5+y,z)).rotation.z = atan2(rise,run)
		box(Vector3(0,1.54,z),Vector3(.1,3.08,.1),STEEL)
	for x in [6.,13.,run+1.7]:
		var h := minf(x/run,1.)*rise
		for z in [-.83,.83]:
			box(Vector3(x,h/2.-.11,z),Vector3(.16,h-.22,.16),STEEL)
		box(Vector3(x,h-.32,0),Vector3(.35,.26,2.1),EDGE)
	box(Vector3(run+1.7,rise-.14,-.34*side),Vector3(3.4,.28,2.65),STEEL)
	for x in [run,run+1.7,run+3.4]:
		box(Vector3(x,rise+.52,.96*side),Vector3(.08,1.04,.08),STEEL)
	for y in [.48,1.03]:
		box(Vector3(run+1.7,rise+y,.96*side),Vector3(3.45,.08,.08),STEEL)
		box(Vector3(run+3.4,rise+y,-.34*side),Vector3(.08,.08,2.65),STEEL)
	box(Vector3(0,2.70,0),Vector3(.17,.05,1.99),LAMP,true)
	sign_at(parent,Vector3(0,3,0),"M / "+station,2.02,.58,true)
	put(parent,finish())

func car() -> ArrayMesh:
	box(Vector3(0,-.22,0),Vector3(15.8,.34,2.68),EDGE)
	panel(Vector3(0,-.025,0),Vector3(15.8,.05,2.68),"687783","rubber")
	box(Vector3(0,-.55,0),Vector3(8.3,.52,2.14),RUBBER)
	panel(Vector3(0,2.44,0),Vector3(15.8,.2,2.68),"e0e4df")
	box(Vector3(0,2.57,0),Vector3(15.68,.14,2.25),"879499")
	for side in [-1.,1.]:
		for x in [-5.51,5.51]:
			box(Vector3(x,-.67,side*.82),Vector3(2.92,.57,.38),RUBBER)
			for dx in [-.88,.88]:
				box(Vector3(x+dx,-.67,side*1.05),Vector3(.56,.38,.15),"424850")
		panel(Vector3(0,2.23,side*1.29),Vector3(15.8,.26,.1),"cdd5dc")
		box(Vector3(0,2.31,side*.74),Vector3(15.7,.06,.19),EDGE)
		box(Vector3(0,2.27,side*.74),Vector3(15.55,.04,.13),LAMP,true)
		box(Vector3(0,2.06,side*.65),Vector3(15.5,.036,.036),GOLD)
		for x in [-5.94,-3.28,-1.51,1.51,3.28,5.94]:
			box(Vector3(x,1.975,.65*side),Vector3(.034,.17,.026),EDGE)
			for edge in [-.064,.064]:
				box(Vector3(x+edge,1.84,.65*side),Vector3(.021,.12,.023),GOLD)
			for y in [1.9,1.78]:
				box(Vector3(x,y,.65*side),Vector3(.148,.021,.023),GOLD)
		for x in [-6.75,0.,6.75]:
			var length := 8. if x==0 else 2.3
			panel(Vector3(x,.48,1.29*side),Vector3(length,.96,.1),"dbe2e6")
			box(Vector3(x,.76,1.345*side),Vector3(length,.23,.017),BLUE)
			box(Vector3(x,.56,1.345*side),Vector3(length,.10,.017),RED)
			for y in [.12,.22,.32,.42]:
				box(Vector3(x,y,1.347*side),Vector3(length,.022,.025),"748185")
			for y in [1.,2.06]:
				box(Vector3(x,y,1.29*side),Vector3(length,.08,.11),RUBBER)
			glass(Vector3(x,1.53,1.29*side),length,.98)
			var panes := 5 if x==0 else 2
			for i in panes+1:
				var px: float = x+(length-.1)*(float(i)/panes-.5)
				box(Vector3(px,1.54,1.29*side),Vector3(.1,1.07,.11),RUBBER)
				panel(Vector3(px,1.54,1.29*side),Vector3(.057,1.08,.12),SILVER)
		# Individual cushions, kick boards and support rails.
		box(Vector3(0,.21,1.02*side),Vector3(7.76,.42,.43),"303d49")
		panel(Vector3(0,.39,.99*side),Vector3(7.78,.08,.55),SILVER)
		for i in 14:
			var x := (i-6.5)*.55
			panel(Vector3(x,.465,.989*side),Vector3(.536,.09,.522),"3173b2","cloth")
			panel(Vector3(x,.76,1.174*side),Vector3(.536,.49,.113),"356da4","cloth")
		for x in [-3.89,0.,3.89]:
			box(Vector3(x,1.17,.65*side),Vector3(.037,2.34,.037),GOLD)
			for y in [.035,2.05,2.305]:
				box(Vector3(x,y,.65*side),Vector3(.066,.07,.066),SILVER)
		for x in [-4.8,4.8]:
			panel(Vector3(x,.006,1.19*side),Vector3(1.6,.012,.31),SILVER)
			box(Vector3(x,.015,1.085*side),Vector3(1.6,.008,.06),GOLD)
			for d in [-.82,.82]:
				box(Vector3(x+d,1.05,1.285*side),Vector3(.05,2.1,.125),EDGE)
		# Blue route strip above each bank of windows.
		box(Vector3(0,2.21,1.232*side),Vector3(7.91,.137,.02),BLUE)
		box(Vector3(0,2.21,1.22*side),Vector3(7.08,.013,.006),"a7cde0")
		for j in range(-6,7):
			box(Vector3(j*.59,2.21,1.217*side),Vector3(.062,.063,.015),LAMP,true)
		box(Vector3(4.6*side,2.72,0),Vector3(3.2,.17,1.66),"657177")
		for j in 12:
			box(Vector3(4.6*side+j*.23-1.265,2.81,0),Vector3(.09,.025,1.35),EDGE)
	return finish()

func fit_cars(body: Node3D, car_mesh: Mesh, side: float) -> void:
	for center in [-16.,0.,16.]:
		put(body,car_mesh,Vector3.RIGHT*center)
		var number := Label3D.new()
		number.text = "M     %d" % (1132+int(center/16.)+(3 if side<0. else 0))
		number.font_size = 56
		number.pixel_size = .003
		number.position = Vector3(center,2.22,1.35*side)
		number.rotation.y = 0. if side>0. else PI
		number.modulate = Color("12263c")
		number.outline_size = 0
		number.visibility_range_end = 50.
		body.add_child(number)
		for x in [-4.8,4.8]:
			var label := Label3D.new()
			label.text = "M   /   ALLEGHENY     •     TIOGA"
			label.font_size = 48
			label.pixel_size = .0018
			label.position = Vector3(center+x,2.22,1.22*side)
			label.rotation.y = PI if side>0. else 0.
			label.modulate = Color("142c43")
			label.outline_size = 0
			label.visibility_range_end = 28.
			body.add_child(label)
	for end in [-1.,1.]:
		# End caps only at the two cabs. Raised tread plates span the joints.
		panel(Vector3(23.79*end,.48,0),Vector3(.21,.96,2.66),"cedbe2")
		box(Vector3(23.89*end,.69,0),Vector3(.035,.18,2.6),BLUE)
		box(Vector3(23.79*end,2.16,0),Vector3(.21,.36,2.66),RUBBER)
		glass(Vector3(23.78*end,1.47,0),2.4,1.02,true)
		for z in [-1.24,0.,1.24]:
			box(Vector3(23.79*end,1.47,z),Vector3(.2,1.02,.17),RUBBER)
		panel(Vector3(8.*end,0,0),Vector3(.38,.025,1.23),SILVER)
		box(Vector3(8.*end,2.3,0),Vector3(.48,.16,2.67),RUBBER)
		for z in [-1.,1.]:
			box(Vector3(8.*end,1.12,.99*z),Vector3(.38,2.24,.73),RUBBER)
			for i in range(-3,4):
				box(Vector3(8.*end+.061*i,1.12,.99*z),Vector3(.034,2.24,.78),"34404a")
			box(Vector3(8.*end,2.19,.35*z),Vector3(.42,.045,.06),LAMP,true)
	put(body,finish())

func doors(side: float, leaf: float) -> ArrayMesh:
	for center in [-16.,0.,16.]:
		for dx in [-4.8,4.8]:
			var x: float = center+dx+.4*leaf
			for y in [.49,2.01]:
				panel(Vector3(x,y,1.387*side),Vector3(.795,.98 if y<1. else .18,.041),"d0d8df")
			for d in [-.34,.34]:
				panel(Vector3(x+d,1.45,1.387*side),Vector3(.115,.94,.041),SILVER)
				box(Vector3(x+d*.82,1.45,1.387*side),Vector3(.036,.94,.05),RUBBER)
			glass(Vector3(x,1.45,1.387*side),.54,.91)
			for y in [.99,1.91]:
				box(Vector3(x,y,1.387*side),Vector3(.59,.048,.05),RUBBER)
			box(Vector3(x-.38*leaf,1.05,1.387*side),Vector3(.038,2.1,.052),RUBBER)
			box(Vector3(x,.24,1.387*side),Vector3(.49,.035,.06),GOLD)
			box(Vector3(x,.75,1.387*side),Vector3(.49,.074,.055),RED)
	return finish()

func headlights() -> ArrayMesh:
	box(Vector3(23.93,.42,0),Vector3(.036,.19,2.46),RUBBER)
	for side in [-1.,1.]:
		for z in [-1.05,1.05]:
			box(Vector3(23.95*side,.42,z),Vector3(.05,.14,.26),LAMP if side>0 else RED,true)
	return finish()
