## Install address-specific retail bays onto the municipal layer only. Keep
## the protected mission shells, their doors and all shop collisions intact.
extends RefCounted

const SHEET = "assets/kad/corridor.jpg"
var sheet: StandardMaterial3D
var relief := {}
var rows: float

func setup(world, chunks: Dictionary, shops: Array) -> void:
	if not FileAccess.file_exists(preload("res://scripts/assets.gd").path_abs(SHEET)): return
	rows = ceilf(shops.size()/8.)
	sheet = StandardMaterial3D.new()
	sheet.albedo_texture = world._tex_rel(SHEET)
	sheet.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	sheet.roughness = .64
	sheet.emission_enabled = not world.daysky
	sheet.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	sheet.emission_texture = sheet.albedo_texture
	sheet.emission = Color(1.,.85,.69)
	sheet.emission_energy_multiplier = .44
	for i in shops.size():
		var entry: Dictionary = shops[i]
		var chunk: Dictionary = chunks.get(entry.chunk,{})
		var index := int(entry.index)
		if index>=chunk.get("panels",[]).size(): continue
		var e: Array = chunk.panels[index]
		# Do not put a shop on an unrelated parcel after a layout rebake.
		if e.slice(0,5)!=entry.front: continue
		var pos := Vector2(e[0],e[1])
		for model in chunk.inst:
			if model.begins_with("awning_") or model=="porch" or model=="winac":
				chunk.inst[model]=chunk.inst[model].filter(func(prop):
					return pos.distance_to(Vector2(prop[0],prop[1]))>float(e[3])*.5)
		if not chunk.has("retail"): chunk.retail=[]
		chunk.retail.append([e[0],e[1],e[2],e[3],i])
		# Crop a residential upper story above the new ground-floor display.
		e[5] = 50+i%8 if e[4]>9. else 32+i%15
		e[8] = 3.54
		e[4] -= e[8]
		e[9] = .15

func _sills(world, stories: int) -> ArrayMesh:
	if relief.has(stories): return relief[stories]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height := 7.6 if stories==2 else 10.4
	for level in range(1,stories):
		var y := 1.2+3.*level
		for x in [-.271,.271]:
			world._bx(st,Vector3(x,(y-.046)/height,.077),Vector3(.311,.106/height,.155))
			world._bx(st,Vector3(x,(y+1.82)/height,.041),Vector3(.34,.147/height,.085))
	# Two shallow bands cast the characteristic horizontal rowhouse shadow.
	for y in [.927,.948]:
		world._bx(st,Vector3(0,y,.052),Vector3(.988,.009,.112))
	var mesh: ArrayMesh = world._commit(st,world.mat.cornice)[0]
	relief[stories] = mesh
	return mesh

func detail(world, root: Node3D, bays: Array) -> void:
	var groups := {2:[],3:[]}
	for bay in bays:
		if bay[9]!=0 or bay[8]!=0 or bay[3]>7.3: continue
		var v := int(bay[5])
		if v in [6,7] or (v>=50 and v<58): groups[3].append(bay)
		elif v<6 or (v>=28 and v<50): groups[2].append(bay)
	for n in groups:
		if groups[n].is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _sills(world,n)
		mm.instance_count = groups[n].size()
		for j in groups[n].size():
			var e: Array = groups[n][j]
			var basis := Basis(Vector3.UP,e[2])*Basis.from_scale(Vector3(e[3],e[4],1))
			mm.set_instance_transform(j,Transform3D(basis,Vector3(e[0],0,e[1])))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = 113.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

func _face(world, st: SurfaceTool, xf: Transform3D, x: float, y: float, z: float, width: float, height: float, cell: int, top: float, bottom: float) -> void:
	var origin := xf*Vector3(x-width*.5,y,z)
	var right := xf.basis.x*width
	var up := Vector3.UP*height
	var u := float(cell%8)
	var v := floorf(cell/8.)
	var left := (u+.004)/8.
	var end := (u+.996)/8.
	var high := (v+top)/rows
	var low := (v+bottom)/rows
	world._quad(st,[origin,origin+up,origin+up+right,origin+right],
		[Vector2(left,low),Vector2(left,high),Vector2(end,high),Vector2(end,low)],xf.basis.z)

func stores(world, root: Node3D, c: Dictionary, cut: bool) -> void:
	if not c.has("retail"): return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim := SurfaceTool.new()
	trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var built := false
	for e in c.retail:
		var pos := Vector3(e[0],0,e[1])
		var width: float = e[3]-.04
		if cut and world._cut_in(pos,world.cut.r,width*.52): continue
		built = true
		var xf := Transform3D(Basis(Vector3.UP,e[2]),pos)
		var i: int = e[4]
		_face(world,st,xf,0,.12,.035,width,2.55,i,.253,.996)
		_face(world,st,xf,0,2.67,.236,width,.87,i,.005,.253)
		# Recessed glazing, proud sign box, steel posts and a shutter casing.
		var local := SurfaceTool.new()
		local.begin(Mesh.PRIMITIVE_TRIANGLES)
		world._bx(local,Vector3(0,3.1,.104),Vector3(width,.86,.226))
		world._bx(local,Vector3(0,3.56,.122),Vector3(width+.018,.062,.294))
		world._bx(local,Vector3(0,2.63,.151),Vector3(width,.083,.32))
		for side in [-1.,1.]:
			world._bx(local,Vector3(side*(width*.5-.046),1.36,.055),Vector3(.092,2.52,.13))
		var door := (-1. if i%2==0 else 1.)*.344*width
		for sign in [-1.,1.]:
			world._bx(local,Vector3(door+sign*width*.105,1.33,.059),Vector3(.04,2.43,.058))
		world._bx(local,Vector3(door-width*.08,1.05,.11),Vector3(.027,.3,.054))
		trim.append_from(local.commit(),0,xf)
	if not built: return
	st.set_material(sheet)
	trim.set_material(world.mat.cornice)
	var mesh := st.commit()
	trim.commit(mesh)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
