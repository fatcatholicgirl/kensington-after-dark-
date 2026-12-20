## El geometry, in metres along the track. Batch the details in two surfaces
## (paint and luminous trim) and instance the same rolling stock on both lines.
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

func finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for st in [paint, lit]:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = .69
		if st == lit: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st.set_material(mat)
		st.commit(mesh)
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
	box(Vector3(0,-.17,0),Vector3(15.76,.34,2.68),EDGE)
	box(Vector3(0,-.025,0),Vector3(15.74,.05,2.65),"7e898c")
	box(Vector3(0,-.55,0),Vector3(8.3,.52,2.14),RUBBER)
	box(Vector3(0,2.44,0),Vector3(15.76,.2,2.65),SILVER)
	box(Vector3(0,2.57,0),Vector3(15.68,.14,2.25),"879499")
	for side in [-1.,1.]:
		for x in [-5.51,5.51]:
			box(Vector3(x,-.67,side*.82),Vector3(2.92,.57,.38),RUBBER)
			for dx in [-.88,.88]:
				box(Vector3(x+dx,-.67,side*1.05),Vector3(.56,.38,.15),"424850")
		box(Vector3(0,2.24,side*1.29),Vector3(15.75,.28,.1),SILVER)
		box(Vector3(0,2.317,side*.74),Vector3(14.51,.06,.12),LAMP,true)
		for x in [-6.69,0.,6.69]:
			var length := 8.2 if x==0 else 2.38
			box(Vector3(x,.48,1.29*side),Vector3(length,.96,.1),SILVER)
			box(Vector3(x,.76,1.345*side),Vector3(length,.23,.017),BLUE)
			box(Vector3(x,.56,1.345*side),Vector3(length,.10,.017),RED)
			for y in [.12,.22,.32,.42]:
				box(Vector3(x,y,1.347*side),Vector3(length,.022,.025),"748185")
			for y in [1.,2.06]:
				box(Vector3(x,y,1.29*side),Vector3(length,.08,.11),RUBBER)
			var panes := 5 if x==0 else 2
			for i in panes+1:
				box(Vector3(x+length*(float(i)/panes-.5),1.54,1.29*side),Vector3(.106,1.07,.11),RUBBER)
			box(Vector3(x,.43,.999*side),Vector3(length-.24,.15,.5),"26587c")
			box(Vector3(x,.7,1.19*side),Vector3(length-.24,.56,.086),"375e76")
		for x in [-3.84,0.,3.84]:
			box(Vector3(x,1.17,.62*side),Vector3(.04,2.34,.04),GOLD)
		# Cab face, windshield surrounds and rooftop cooling grilles.
		box(Vector3(7.83*side,1.17,0),Vector3(.12,2.34,2.6),RUBBER)
		box(Vector3(7.9*side,.38,0),Vector3(.05,.78,2.61),SILVER)
		box(Vector3(7.93*side,.69,0),Vector3(.025,.18,2.59),BLUE)
		for z in [-.64,.64]:
			box(Vector3(7.9*side,1.44,z),Vector3(.03,1.05,1.08),"344958")
		box(Vector3(4.6*side,2.72,0),Vector3(3.2,.17,1.66),"657177")
		for j in 12:
			box(Vector3(4.6*side+j*.23-1.265,2.81,0),Vector3(.09,.025,1.35),EDGE)
	return finish()

# One mesh per sliding direction for all three cars. Only the platform side opens.
func doors(side: float, leaf: float) -> ArrayMesh:
	for center in [-16.,0.,16.]:
		for dx in [-4.8,4.8]:
			var x: float = center+dx+.35*leaf
			box(Vector3(x,1.05,1.357*side),Vector3(.69,2.10,.043),SILVER)
			box(Vector3(x,1.5,1.358*side),Vector3(.48,.83,.052),"25414c")
			box(Vector3(x-.328*leaf,1.03,1.359*side),Vector3(.033,2.06,.05),RUBBER)
			box(Vector3(x,.24,1.36*side),Vector3(.49,.035,.06),GOLD,true)
	return finish()

func headlights() -> ArrayMesh:
	box(Vector3(23.93,.42,0),Vector3(.036,.19,2.46),RUBBER)
	for side in [-1.,1.]:
		for z in [-1.05,1.05]:
			box(Vector3(23.95*side,.42,z),Vector3(.05,.14,.26),LAMP if side>0 else RED,true)
	return finish()
