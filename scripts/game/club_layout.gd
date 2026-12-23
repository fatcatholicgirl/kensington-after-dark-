## Hand-authored Players Club. All dimensions are local to the marquee door.
## Use the raid layout format so AI, cover, the rear yard and the street cut
## all use the same walls and portal positions as the player.
extends RefCounted

const ID := "K-013-D"
const PINK := Color("ff408f")
const GOLD := Color("ffd482")
const ICE := Color("69edff")
const CLUB_MONITORS := ["01  ENTRY","02  STAGE","NO SIGNAL","04  VIP"]
const LEFT := -4.5
const RIGHT := 9.5
const GATES := ["vip", "security", "office"]
const ZONES := [["lobby", "show", "backstage"], ["vip", "cards"], ["security"], ["office"]]

var plan := {
	"id":ID, "mission":"players_club", "tier":2, "name":"Players Club", "ver":"club-1",
	"X0":LEFT, "X1":RIGHT, "W":14, "D":20, "floors":[0,1,2],
	"entry":"lobby", "hvt_room":"office", "stash_room":"office", "stash":[4.1,6,-4.2],
	"sectors":{"rooms":["lobby"], "choi":[-3,0,-2], "miller":[0,0,-2]},
	"rooms":{}, "room_f":{}, "room_t":{}, "hubs":{}, "obst":{},
	"portals":[], "vislinks":[], "walls":[], "boxes":[], "ramps":[], "stairvis":[],
	"doors":[], "props":[], "bulbs":[], "eprops":[], "windows":[], "orails":[],
	"guards":[], "pickups":[[-3.4,.14,-18],[5.6,3.14,-1],[8.2,6.14,-18]],
	"route":[[[-1.6,0,1],"wait",1.0],[[-1.6,0,1],"breach",1.8],[[-1.6,0,-2],"",.2]]
}

func _room(key: String, title: String, f: int, x0: float, x1: float, z0: float, z1: float, x: float, z: float) -> void:
	plan.rooms[key] = [x0,x1,z0,z1,3*f-1.5,3*f+1.5]
	plan.room_f[key] = f
	plan.room_t[key] = title
	plan.hubs[key] = [x,3*f,z]
	plan.obst[key] = []

func _wall(f: int, axis: String, at: float, lo: float, hi: float, holes := []) -> void:
	plan.walls.append([axis,at,lo,hi,3*f,3*f+3,"panel%d" % f,holes,.18,"f%d" % f,"int",true,""])

func _slab(f: int, x0: float, x1: float, z0: float, z1: float) -> void:
	plan.boxes.append(["","f%d" % mini(2,f),(x0+x1)/2,3*f-.075,(z0+z1)/2,x1-x0,.15,z1-z0,
		["dance","velvet","wood","roof"][f],true,-1,15,"int"])

func _link(a: String, b: String, x: float, z: float, door := "") -> void:
	var y: int = 3 * plan.room_f.get(a,0)
	plan.portals.append([a,b,[[x,y,z+.9],[x,y,z-.9]],door])

# A full-height, enclosed flight. Entry is always on the front end.
# The upper floor is cut around the ramp and the exit turns into the lounge.
func _flight(f: int, x: float, side: float, lower: String, upper: String) -> void:
	var y := 3*f
	var gate: String = GATES[f]
	var gx := x + 1.5*side
	var name := gate + "_stairs"
	var landing := gate + "_landing"
	_room(name,"stairs",f,x-1.5,x+1.5,-20,-4,x,-5)
	_room(landing,"landing",f+1,x-1.5,x+1.5,-20,-4,x,-14)
	_wall(f,"z",gx,-20,-4)
	_wall(f,"x",-4,x-1.5,x+1.5,[[x-.7,x+.7,y+2.06]])
	_wall(f+1,"z",gx,-20,-4,[[-15.4,-12.7,y+5.5]])
	_wall(f+1,"x",-4,x-1.5,x+1.5)
	plan.doors.append([gate,x-.7,y,-4,0,"in_door_red",name,1,1.4,false])
	_link(lower,name,x,-4,gate)
	plan.portals.append([name,landing,[[x,y,-5.4],[x,y,-6],[x,y+3,-12],[x,y+3,-14]],null])
	plan.portals.append([landing,upper,[[x,y+3,-14],[gx+side,y+3,-14]],null])
	plan.ramps.append([x,y,-6,x,y+3,-12,2.98,"","","f%d" % f])
	plan.stairvis.append([x,y,-6,0,2.5,1,6.0/3.4,"f%d" % f])
	_slab(f+1,x-1.5,x+1.5,-20,-12)
	_slab(f+1,x-1.5,x+1.5,-6,0)
	plan.vislinks.append([name,landing])

func _cover(room: String, x: float, z: float, w: float, h: float, d: float, mat: String) -> void:
	var f: int = plan.room_f[room]
	plan.boxes.append([room,"f%d" % f,x,f*3+h*.5,z,w,h,d,mat,true,1 if h < 1.35 else 0,15,"room"])
	plan.obst[room].append([x-w*.5-.3,x+w*.5+.3,z-d*.5-.3,z+d*.5+.3,-1])

func _booth(room: String, x: float, z: float, face: float) -> void:
	var y: int = plan.room_f[room] * 3
	_cover(room,x,z,2.8,.485,1,"plum")
	plan.boxes.append([room,"",x,y+.85,z-.34*face,2.8,.76,.25,"plum",true,-1,15,"room"])
	plan.booths.append([room,x,y,z,face])

func _guard(room: String, arch: String, x: float, z: float, yaw: float) -> void:
	plan.guards.append([plan.guards.size(),room,arch,x,3*plan.room_f[room],z,yaw,
		arch == "heavy",arch == "rusher",[]])

func layout() -> Dictionary:
	_room("lobby","box office",0,LEFT,RIGHT,-4,0,-1.6,-2)
	_room("show","main stage",0,LEFT,6.5,-16,-4,-.7,-6)
	_room("backstage","backstage",0,LEFT,6.5,-20,-16,1,-18)
	_room("vip","VIP lounge",1,-1.5,6.5,-20,-10,2.5,-14)
	_room("cards","card room",1,-1.5,6.5,-10,0,2.5,-3)
	_room("security","security",2,-1.5,RIGHT,-20,-10,2,-14)
	_room("office","King's office",2,-1.5,RIGHT,-10,0,3,-7)
	# The front cross-hall connects both ends of each floor.
	_room("foyer","VIP foyer",1,LEFT,-1.5,-4,0,-3,-2)
	_room("coat","coat check",1,6.5,RIGHT,-4,0,8,-2)
	_room("safe","office vault",2,LEFT,-1.5,-4,0,-3,-2)
	for pair in [["cards","foyer",-1.5,-1],["cards","coat",6.5,1],["office","safe",-1.5,-1]]:
		var y: int = plan.room_f[pair[0]] * 3
		plan.portals.append([pair[0],pair[1],[[pair[2]-pair[3],y,-2],[pair[2]+pair[3],y,-2]],null])
	# Outside the first stairwell, the rear wall of the showroom continues to the service door.
	plan.rooms.backalley = [LEFT,RIGHT,-23,-20,-1.5,1.5]
	for f in 3:
		_wall(f,"z",LEFT,-20,0)
		_wall(f,"z",RIGHT,-20,0)
		_wall(f,"x",0,LEFT,RIGHT,[[-2.15,-1.05,2.15]] if f == 0 else [])
		_wall(f,"x",-20,LEFT,RIGHT,[[2.3,3.7,2.06]] if f == 0 else [])
	_slab(0,LEFT,RIGHT,-20,0)
	_slab(1,LEFT,6.5,-20,0)
	_slab(2,-1.5,RIGHT,-20,0)
	_slab(3,LEFT,RIGHT,-20,0)
	_flight(0,8,-1,"lobby","vip")
	_flight(1,-3,1,"foyer","security")
	_link("street","lobby",-1.6,0,"front")
	_wall(0,"x",-4,LEFT,6.5,[[-2.7,-.5,2.65],[3.8,5.9,2.65]])
	_link("lobby","show",-1.6,-4)
	_link("lobby","show",4.85,-4)
	_wall(0,"x",-16,LEFT,6.5,[[-2.4,-.4,2.6],[2,4,2.6]])
	_link("show","backstage",3,-16)
	_link("show","backstage",-1.4,-16)
	_link("backstage","backalley",3,-20,"back0")
	plan.doors.append(["back0",2.3,0,-20,0,"in_door_green","backstage",1,1.4,false])
	_wall(1,"x",-10,-1.5,6.5,[[-1,1.1,5.5],[3.9,6,5.5]])
	_link("cards","vip",0,-10)
	_link("cards","vip",4.95,-10)
	_wall(2,"x",-10,-1.5,RIGHT,[[2,3.6,8.06]])
	_link("office","security",2.8,-10,"office")
	plan.doors.append(["office",2,6,-10,0,"in_door_red","office",-1,1.6,false])
	# Cover, including two open lanes around the runway and a pair of banquettes.
	_cover("lobby",2,-.5,2.1,1.02,.8,"lacquer")
	_cover("show",2,-10,3.7,.78,5.8,"lacquer")
	_cover("show",-2.7,-10,.8,1.1,6,"mahogany")
	_cover("backstage",.6,-18.2,1.4,1.8,.8,"metal")
	plan.booths = []
	_booth("vip",.6,-16.7,1)
	_booth("vip",4.6,-12.1,-1)
	_cover("cards",2.5,-6.6,2.6,.92,1.8,"felt")
	_cover("security",3,-15.7,3.6,1.08,.85,"metal")
	_cover("security",6.8,-12.4,1.4,2.1,.95,"metal")
	_cover("office",3.7,-3,3.75,1.06,1,"mahogany")
	_booth("office",7.4,-6.7,1)
	_cover("office",.15,-5.9,1,2.4,1,"mahogany")
	plan.props = [
		["backstage","in_boxes",-3.35,0,-19.1,0,false,null,false],
		["backstage","in_shelf",5.3,0,-19.45,0,false,null,false],
		["coat","in_wardrobe",8.75,3,-2,-90,false,null,false],
		["safe","in_stash_table",-3,6,-1,180,false,null,false],
		["office","in_chair",3.5,6,-1.2,180,false,null,false]]
	_guard("lobby","pistol",2.4,-1.55,-1.8)
	_guard("show","rusher",5,-7,-.8)
	_guard("show","pistol",-3.7,-11,.2)
	_guard("show","rifleman",4.8,-14,-.4)
	_guard("show","pistol",-.9,-13,0)
	_guard("backstage","pistol",4.8,-17.7,PI)
	_guard("vip","pistol",1.1,-14.9,1.5)
	_guard("vip","rifleman",4,-18.5,.5)
	_guard("cards","rusher",.2,-7.9,PI)
	_guard("cards","pistol",5,-5,PI)
	_guard("cards","rifleman",2,-1.4,PI)
	_guard("security","rifleman",2,-17.4,-1.2)
	_guard("security","pistol",7.4,-14,-1.6)
	_guard("security","rusher",1,-11.6,-2.3)
	_guard("office","heavy",4.1,-1.7,PI)
	_guard("office","rifleman",8.4,-5.3,-2.2)
	_guard("office","rusher",.6,-3.8,2.8)
	return plan

static func _sign(parent: Node3D, text: String, p: Vector3, color: Color, scale_m: float, yaw := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = p
	label.rotation.y = yaw
	label.font_size = 64
	label.pixel_size = scale_m / 64
	label.modulate = color
	label.outline_size = 5
	label.outline_modulate = Color("130e1c")
	label.double_sided = false
	label.shaded = false
	parent.add_child(label)

static func _trim(parent: Node3D, c: Vector3, size: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.4
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = c
	parent.add_child(node)
	return node

static func marquee(parent: Node3D, done: bool, closed: bool) -> void:
	var color := Color("7affbc") if done else PINK
	var black := Color("443347")
	# The marquee origin is the street door, offset 1.6 m from the room frame.
	var depth := 1.91 if closed else .13
	var z := .145 - depth * .5
	_trim(parent,Vector3(4.1,5.84,z),Vector3(13.9,6.68,depth),black)
	for x in [-1.8,5.72]:
		_trim(parent,Vector3(x,1.25,z),Vector3(2.1 if x<0 else 9.95,2.5,depth),black)
	_trim(parent,Vector3(4.1,3.73,.51),Vector3(13.95,2.3,1),Color("100e19"))
	for y in [2.64,4.82,8.92]:
		_trim(parent,Vector3(4.1,y,1.03 if y<5 else .17),Vector3(13.96,.065,.06),color,true)
	for x in [-2.6,-.82,.82,4.1,7.35,10.8]:
		_trim(parent,Vector3(x,1.38,.18),Vector3(.065,2.26,.05),color,true)
		_trim(parent,Vector3(x,6.82,.18),Vector3(.055,3.65,.05),GOLD,true)
	_sign(parent,"P L A Y E R S    C L U B",Vector3(4.1,4.04,1.05),color,1.02)
	_sign(parent,"835    E  A L L E G H E N Y    •    G E N T L E M E N ’ S   C L U B",Vector3(4.1,3.09,1.05),GOLD,.32)
	_sign(parent,"21+",Vector3(-1.7,1.55,.19),GOLD,.44)
	_sign(parent,"V I P",Vector3(5.7,1.55,.19),color,.48)
	_sign(parent,"8 3 5",Vector3(2.43,1.55,.19),GOLD,.44)
	_sign(parent,"L I V E",Vector3(9.05,1.55,.19),GOLD,.44)
	# Repeat the crown from the territory marker above the marquee.
	var points := [Vector2(-1.05,6.14),Vector2(-1.55,7.88),Vector2(-.62,7.12),Vector2(0,8.32),
		Vector2(.62,7.12),Vector2(1.55,7.88),Vector2(1.05,6.14),Vector2(-1.05,6.14)]
	for i in points.size()-1:
		var mid: Vector2 = (points[i]+points[i+1])*.5
		var edge: Vector2 = points[i+1]-points[i]
		_trim(parent,Vector3(5.72+mid.x,mid.y,.21),Vector3(edge.length()+.06,.09,.06),color,true).rotation.z = edge.angle()

static func materials(r) -> void:
	for f in 3:
		r.M["panel%d" % f] = r._mat("indoor/tile_in_plaster",2.1,.85,[Color("9a466a"),Color("575599"),Color("93674d")][f])
	r.M.dance = r._mat("indoor/tile_in_floor_lino",1.6,.38,Color("423745"))
	r.M.velvet = r._mat("indoor/tile_in_carpet",2,.95,Color("a54374"))
	r.M.mahogany = r._mat("indoor/tile_in_floor_wood",1.7,.5,Color("88503a"))
	r.M.lacquer = r._flat(Color("291528"),.28)
	r.M.plum = r._flat(Color("992657"),.54)
	r.M.felt = r._flat(Color("1c6358"))
	r.M.brass = r._flat(GOLD,.25)
	r.M.brass.metallic = .65

static func dress(r) -> void:
	var rooms: Dictionary = r.rnodes
	var show: Node3D = rooms.show
	# Recessed light strips run along the walls, away from the playable lanes.
	for z in [-6.0,-8.0,-10.0,-12.0,-14.0]:
		_trim(show,Vector3(6.36,1.44,z),Vector3(.06,2.46,.055),PINK,true)
		_trim(show,Vector3(4.9,2.76,z),Vector3(3,.055,.055),PINK,true)
	for z in [-16.3,-11.3]:
		_trim(rooms.vip,Vector3(2.5,5.76,z),Vector3(7.75,.05,.05),ICE,true)
	for x in [-.65,1.1,3.9,5.65]:
		_trim(rooms.vip,Vector3(x,4.44,-19.84),Vector3(.04,2.45,.06),PINK,true)
	for x in [-.25,1.2,6.8,8.25]:
		_trim(rooms.office,Vector3(x,7.39,-.17),Vector3(1.3,2.72,.1),Color("6a352f"))
		_trim(rooms.office,Vector3(x,7.47,-.235),Vector3(.04,2.16,.035),GOLD,true)
	_trim(rooms.office,Vector3(4,7.4,-.17),Vector3(4,2.65,.1),Color("211822"))
	for i in 2:
		_trim(rooms.office,Vector3(4,7.5+i*.78,-.24),Vector3(3.75,.025,.03),GOLD,true)
	# Lit runway, twin poles, velvet backdrop and a bar with a backlit bottle rack.
	for x in [.16,3.84]:
		_trim(show,Vector3(x,.69,-10),Vector3(.06,.08,5.8),PINK,true)
	for z in [-7.11,-12.89]:
		_trim(show,Vector3(2,.69,z),Vector3(3.7,.08,.06),PINK,true)
	for z in [-8.55,-11.45]:
		var pole := CylinderMesh.new()
		pole.height = 2.08
		pole.top_radius = .037
		pole.bottom_radius = .037
		var mi := MeshInstance3D.new()
		mi.mesh = pole
		mi.position = Vector3(2,1.82,z)
		mi.material_override = r.M.brass
		show.add_child(mi)
	_trim(show,Vector3(.8,1.4,-15.85),Vector3(2.35,2.8,.07),Color("6e103a"))
	_sign(show,"P C",Vector3(.8,1.95,-15.78),PINK,.75)
	_trim(show,Vector3(-2.7,1.09,-10),Vector3(.9,.06,6.06),Color("b38d72"))
	_trim(show,Vector3(-2.24,1.06,-10),Vector3(.03,.035,6.06),GOLD,true)
	var rack := SurfaceTool.new()
	rack.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in [1.15,1.82]:
		_trim(show,Vector3(-4.24,y,-10),Vector3(.3,.05,5.9),ICE,true)
		for i in 18:
			var col: Color = [Color("5fab91"),Color("b45340"),GOLD][i%3]
			r._pbox(show,Vector3(-4.24,y+.17,-12.7+i*.315),Vector3(.12,.28,.12),col,.5,0,0,rack)
			r._pbox(show,Vector3(-4.24,y+.36,-12.7+i*.315),Vector3(.05,.12,.05),col,.5,0,0,rack)
	r._merged(show,rack)
	_sign(rooms.lobby,"MAIN STAGE",Vector3(-1.6,2.72,-3.88),PINK,.24)
	_trim(rooms.lobby,Vector3(2,1,-.93),Vector3(2.15,.05,.055),PINK,true)
	_sign(rooms.lobby,"BOX OFFICE    •    21+",Vector3(2,1.88,-.13),GOLD,.25,PI)
	_sign(rooms.lobby,"V I P    →",Vector3(1.7,1.7,-3.88),ICE,.4)
	_sign(rooms.lobby,"02   VIP   ↑",Vector3(8,2.46,-3.87),ICE,.34)
	_sign(rooms.foyer,"03   SECURITY   ↑",Vector3(-3,5.46,-3.87),GOLD,.28)
	_sign(rooms.security,"K I N G    /    PRIVATE",Vector3(2.8,8.47,-10.14),GOLD,.34,PI)
	_sign(rooms.backstage,"BACKSTAGE",Vector3(3,2.43,-19.88),GOLD,.36)
	_sign(rooms.lobby,"EXIT",Vector3(-1.6,2.46,-.16),Color("65ffad"),.35,PI)
	for i in 2:
		var color := ICE if i == 0 else GOLD
		var x := 8 if i == 0 else -3
		var stairs: Node3D = rooms[GATES[i]+"_stairs"]
		for side in [-1.36,1.36]:
			_trim(stairs,Vector3(x+side,i*3+2.14,-9),Vector3(.045,.06,6.7),color,true).rotation.x = atan(.5)
		_sign(rooms[GATES[i]+"_landing"],"02   /   VIP" if i == 0 else "03   /   SECURITY",Vector3(x,i*3+4.7,-19.88),color,.38)
	# Upholstered booths, table chips, the camera bank and King's brass-trimmed desk.
	for v in r.LAY.booths:
		var booth: Node3D = rooms[v[0]]
		for side in [-1.29,1.29]:
			_trim(booth,Vector3(v[1]+side,v[2]+.43,v[3]),Vector3(.25,.78,1.03),Color("661d40"))
		for j in [-1,0,1]:
			_trim(booth,Vector3(v[1]+j*.78,v[2]+.48,v[3]+.12*v[4]),Vector3(.75,.17,.79),Color("cb497c"))
		_trim(booth,Vector3(v[1],v[2]+.15,v[3]+.51*v[4]),Vector3(2.65,.04,.03),PINK,true)
	_sign(rooms.vip,"VIP  •  835",Vector3(2.5,4.85,-19.79),ICE,.45)
	_sign(rooms.cards,"PRIVATE TABLES",Vector3(2.5,5,-.14),PINK,.41,PI)
	for i in 5:
		_trim(rooms.cards,Vector3(2+i*.24,3.93,-6.6),Vector3(.18,.015,.29),Color("eee3d2"))
		_trim(rooms.cards,Vector3(1.65+i*.38,3.965,-7.18),Vector3(.11,.09,.11),PINK if i%2 else ICE)
	for i in 4:
		_trim(rooms.security,Vector3(2+i*1.33,7.8,-19.82),Vector3(1.25,.93,.14),Color("0d0d1e"))
		_trim(rooms.security,Vector3(2+i*1.33,7.8,-19.74),Vector3(1.12,.8,.04),Color("176584") if i!=2 else Color("be264b"),true)
	_trim(rooms.office,Vector3(3.7,7.04,-3),Vector3(3.85,.06,1.07),GOLD)
	_trim(rooms.office,Vector3(4.1,7.11,-3.23),Vector3(.52,.075,.38),Color("d94131"))
	_trim(rooms.office,Vector3(4.1,7.155,-3.23),Vector3(.1,.02,.38),GOLD,true)
	_sign(rooms.office,"K I N G",Vector3(4,7.91,-.26),GOLD,.77,PI)
	for i in CLUB_MONITORS.size():
		_sign(rooms.security,CLUB_MONITORS[i],Vector3(2+i*1.33,7.85,-19.69),Color.WHITE,.17)
	_trim(rooms.security,Vector3(3,7.11,-15.7),Vector3(3.65,.07,.9),Color("6b727f"))
	for x in [2.2,3.8]:
		_trim(rooms.security,Vector3(x,7.42,-15.7),Vector3(.82,.56,.14),Color("171926"))
		_trim(rooms.security,Vector3(x,7.42,-15.62),Vector3(.73,.47,.04),Color("17585d"),true)
	for lamp in [["lobby",1,2.4,-2,PINK],["show",2,2.4,-9,PINK],["show",-2,2.4,-11,ICE],
		["show",3,2.4,-14,GOLD],["backstage",1,2.3,-18,GOLD],["vip_stairs",8,3.4,-9,ICE],
		["vip",3,5.3,-14,ICE],["vip",1,5.3,-18,PINK],["cards",2.5,5.4,-6,GOLD],
		["cards",2,5.2,-2,ICE],["security_stairs",-3,6.4,-9,GOLD],["security",2,8.3,-14,ICE],
		["security",7,8.3,-16,GOLD],["office",4,8.3,-4,GOLD],["office",7,8.2,-7,PINK]]:
		r.bulb(lamp[0],Vector3(lamp[1],lamp[2],lamp[3]),lamp[4],2.6,8.2,false)
