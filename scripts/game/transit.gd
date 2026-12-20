## The El uses a single track-local frame. X follows Kensington Avenue towards
## Tioga, Y is world height, Z is the offset from the centre of the viaduct.
extends Node3D

const MODELS = preload("res://scripts/game/rail_models.gd")
const STOPS = [333., 1024.]
const HALF = [39., 31.]
const STAIRS = [284., 1010.]
const STREET = .15
const FLOOR_Y = 11.42
const STAIR_Z = 8.98
const RUN = 20.4
const RISE = FLOOR_Y - STREET
const TRACK = 1.825
const GUARD = 32 # movement only, clear for the camera and shots
const CAMERA = 64 # posts, back wall and overhead signs
const DWELL = 12.
const TRAVEL = 36.
const RAMP = 6.
const LEG = DWELL + TRAVEL
const CYCLE = LEG * 2.
const DOORS = [-20.8,-11.2,-4.8,4.8,11.2,20.8]

var w
var clock := CYCLE - 10.
var trains := []
var ride := -1
var origin := 0
var car_x := 0.
var car_center := 0.
var door_x := 0.

func setup(world) -> void:
	w = world
	var f: Dictionary = w.W.el_frame
	transform = Transform3D(Basis(Vector3.UP,atan2(-f.t[1],f.t[0])),Vector3(f.a[0],0,f.a[1]))
	var models := MODELS.new(w)
	for stop in 2:
		for side in [-1.,1.]: _station(models,stop,side)
	_headhouse(models)
	var car := models.car()
	var lights := models.headlights()
	for side in [1.,-1.]:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		body.collision_mask = 0
		add_child(body)
		_solid(body,Vector3(0,.95,0),Vector3(47.86,3.05,2.69))
		for x in [-16.,0.,16.]: models.put(body,car,Vector3.RIGHT*x)
		var leaves := []
		for leaf in [-1.,1.]:
			leaves.append(models.put(body,models.doors(side,leaf)))
			models.put(body,models.doors(-side,leaf))
		var signs := []
		for end in [-1.,1.]:
			var label := Label3D.new()
			label.font_size = 48
			label.pixel_size = .004
			label.outline_size = 0
			label.modulate = Color("ffb541")
			label.position = Vector3(23.93*end,2.17,0)
			label.rotation.y = PI*.5*end
			label.visibility_range_end = 105
			body.add_child(label)
			signs.append(label)
		var train := {"body":body, "side":side, "leaves":leaves, "lights":models.put(body,lights),
			"signs":signs, "stop":-1, "time":0., "speed":0., "open":false}
		trains.append(train)
		_update_train(train)
		body.reset_physics_interpolation()

func _body(pos: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	return body

func _solid(body: CollisionObject3D, pos: Vector3, size: Vector3, angle := 0.) -> void:
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = pos
	node.rotation.z = angle
	body.add_child(node)

func _slope(body: StaticBody3D, a: Vector3, b: Vector3, width: float, depth := .22) -> void:
	var angle := atan2(b.y-a.y,b.x-a.x)
	var normal := Vector3(-sin(angle),cos(angle),0)
	_solid(body,(a+b)*.5-normal*depth*.5,Vector3(a.distance_to(b),depth,width),angle)

func _exit_x(stop: int, side: float) -> float:
	if stop == 0: return 346.6 if side > 0 else 345.3
	return 1047.07 if side > 0 else 1045.07

func _station(models, stop: int, side: float) -> void:
	var half: float = HALF[stop]
	var gap: float = STAIRS[stop]+RUN+1.7-STOPS[stop]
	var title: String = w.W.station_names[stop]
	var deck := _body(Vector3(STOPS[stop],FLOOR_Y,0))
	models.platform(deck,title,half,side,gap,_exit_x(stop,side)-STOPS[stop])
	_solid(deck,Vector3(0,-.65,5.425*side),Vector3(half*2.,1.3,4.35))
	# Smooth camera boundary along the posts, with a gap at the stair opening.
	# This avoids pulsing in and out at each post while strafing along the train.
	var wall := _body(deck.position,CAMERA)
	var roof_end: float = 10. if stop==0 else half-2.
	var roof_start := -half+2.
	_solid(deck,Vector3((roof_start+roof_end)*.5,3.18,5.56*side),Vector3(roof_end-roof_start,.18,4.48))
	_solid(wall,Vector3(_exit_x(stop,side)-STOPS[stop],2.48,5.59*side),Vector3(.1,.48,3.1))
	var fence := _body(deck.position,GUARD)
	_solid(fence,Vector3(0,1.5,3.26*side),Vector3(half*2.,3.,.06))
	for end in [-half,half]:
		_solid(fence,Vector3(end,1.5,5.4*side),Vector3(.1,3.,4.4))
		var edge: float = gap+signf(end)*1.7
		_solid(wall,Vector3((end+edge)*.5,1.65,7.18*side),Vector3(absf(end-edge),3.3,.2))
		_solid(fence,Vector3((end+edge)*.5,1.5,7.22*side),Vector3(absf(end-edge),3.,.38))
	var stairs := _body(Vector3(STAIRS[stop],STREET,STAIR_Z*side))
	models.stairs(stairs,title,RUN,RISE,side)
	_slope(stairs,Vector3.ZERO,Vector3(RUN,RISE,0),1.94)
	_solid(stairs,Vector3(RUN+1.7,RISE-.14,-.34*side),Vector3(3.4,.28,2.65))
	_solid(stairs,Vector3(0,3,0),Vector3(.08,.58,2.02))
	var rails := _body(stairs.position,GUARD)
	for z in [-.96,.96]:
		_slope(rails, Vector3(0,2.3,z), Vector3(RUN,RISE+2.3,z), .07, 2.65)
	_solid(rails,Vector3(RUN+1.7,RISE+1.,.96*side),Vector3(3.42,2.6,.1))
	_solid(rails,Vector3(RUN+3.4,RISE+1.,-.34*side),Vector3(.1,2.6,2.65))

func _headhouse(models) -> void:
	# Replace just the three solid blocks inside the original K&A stair mesh.
	if not w.W.has("ka_station"): return
	for chunk in w.chunks.values():
		for i in range(chunk.boxes.size()-1,-1,-1):
			var b: Array = chunk.boxes[i]
			if absf(b[5]-1.4)>.01: continue
			var p := to_local(Vector3(b[0],0,b[1]))
			if absf(p.z-8.4)<.1 and p.x>363. and p.x<374.: chunk.boxes.remove_at(i)
	var body := _body(Vector3.ZERO)
	_slope(body,Vector3(363.3,6.3,8.4),Vector3(373.7,STREET,8.4),1.45)
	_solid(body,Vector3(362.9,6.16,8.4),Vector3(.8,.28,1.45))
	_solid(body,Vector3(362.48,7.3,8.4),Vector3(.12,2.,1.5))
	models.sign_at(body,Vector3(363.,8.45,8.4),"M   /   PLATFORM",2.5,.5,true)
	for side in [-1.,1.]:
		models.sign_at(body,Vector3(_exit_x(0,side),3.38,8.52*side),"ALLEGHENY  /  M",3.3,.61)

func _update_train(train: Dictionary) -> void:
	var phase := fposmod(clock+(LEG if train.side<0 else 0.),CYCLE)
	var stop := 0 if phase<LEG else 1
	var t := fmod(phase,LEG)
	var moving := maxf(0.,t-DWELL)
	# Integral of a trapezoidal velocity profile. Both end points have zero speed.
	var ramp := minf(moving,TRAVEL-moving)
	var progress := moving - RAMP*.5
	if ramp<RAMP:
		progress = ramp*ramp/(2.*RAMP)
		if moving>TRAVEL*.5: progress = TRAVEL-RAMP-progress
	train.body.position = Vector3(lerpf(STOPS[stop],STOPS[1-stop],progress/(TRAVEL-RAMP)),FLOOR_Y,TRACK*train.side)
	train.speed = minf(1.,ramp/RAMP)
	train.time = t
	train.open = t>=1. and t<=DWELL-1.5
	var slide := .69*smoothstep(.25,.98,minf(t,DWELL-.5-t))
	train.leaves[0].position.x = -slide
	train.leaves[1].position.x = slide
	if train.stop != stop:
		train.stop = stop
		train.lights.rotation.y = PI*stop
		for label in train.signs: label.text = "M  "+w.W.station_names[1-stop]

func _physics_process(dt: float) -> void:
	clock = fposmod(clock+dt,CYCLE)
	for train in trains: _update_train(train)
	if ride<0: return
	var p = w.L.player
	var train: Dictionary = trains[ride]
	if p.dead or (train.stop!=origin and train.open):
		_leave(p,1-origin if train.stop!=origin else origin)
		return
	_seat_party(p,train)

func _seat_party(p, train: Dictionary) -> void:
	p.global_position = train.body.to_global(Vector3.RIGHT*car_x)
	# Keep Choi and Miller in another carriage. Their normal catch-up
	# routine would put them in mid-air over the avenue during the trip.
	var other := 16. if car_center==0. else 0.
	for i in w.L.squad.size():
		var mate = w.L.squad[i]
		mate.global_position = train.body.to_global(Vector3.RIGHT*(other-2.+4.*i))

func _boarding_spot(stop: int) -> Vector3:
	return to_global(Vector3(STOPS[stop]+door_x,FLOOR_Y,4.65*trains[ride].side))

func save_position(p) -> Vector3:
	return _boarding_spot(origin) if ride>=0 else p.global_position

func _board(p, index: int, door: float) -> void:
	var train: Dictionary = trains[index]
	origin = train.stop
	ride = index
	door_x = door
	car_center = roundf(door/16.)*16.
	# Aim through the middle of the window beside this door, past the handrail.
	car_x = car_center + signf(door-car_center)*3.28 + (-.56 if origin==0 else .56)
	p.set_riding(true)
	if w.L.rain_node: w.L.rain_node.visible = false
	_seat_party(p,train)
	for mate in w.L.squad:
		mate.velocity = Vector3.ZERO
		mate.reset_physics_interpolation()
	var view := basis*Vector3(.43 if origin==0 else -.43,0,train.side)
	p.yaw = atan2(-view.x,-view.z)
	p.pitch = -.12
	p.reset_physics_interpolation()

func _leave(p, stop: int) -> void:
	var pos := _boarding_spot(stop)
	var dir := basis.z*float(trains[ride].side)
	# Search along the platform if someone is standing in the doorway.
	var spots := [pos]
	for dx in [-1.,1.,-2.,2.]: spots.append(pos+basis.x*dx)
	for i in w.L.squad.size():
		var mate = w.L.squad[i]
		mate.global_position = pos+basis.x*(-2.7+i*5.4)+dir*.66+Vector3.UP*.04
		mate.reset_physics_interpolation()
	p.set_riding(false)
	if w.L.rain_node: w.L.rain_node.visible = true
	ride = -1
	if not p.climb_to(spots,atan2(-dir.x,-dir.z),-.08):
		p.global_position = pos+Vector3.UP*.04
		p.reset_physics_interpolation()

func interact_tick(use := Input.is_action_just_pressed("use")) -> void:
	var l = w.L
	var p = l.player
	if l.finished or p.dead or p.bot or not p.input_enabled or (ride<0 and (l.raid or l.hud.prompt!="")): return
	if ride>=0:
		var train: Dictionary = trains[ride]
		var eta: float = LEG-train.time if train.stop==origin else 0.
		l.hud.prompt = "M   /   NEXT  %s     %ds" % [w.W.station_names[1-origin],ceili(eta)]
		if train.open and train.stop==origin:
			l.hud.prompt += "      [G] EXIT"
			if use: _leave(p,origin)
		return
	var pos := to_local(p.global_position)
	if absf(pos.z)>12. or absf(pos.z)<3.: return
	var side := signf(pos.z)
	var stop := 0 if pos.x<650. else 1
	var x := _exit_x(stop,side)
	var on_deck: bool = absf(pos.y-FLOOR_Y)<.65 and absf(pos.z)<7.7 and absf(pos.x-STOPS[stop])<=HALF[stop]
	var street := pos.y<1. and absf(pos.z-8.6*side)<2. and absf(pos.x-x)<4.
	var landing := side>0 and absf(pos.z-8.4)<1. and absf(pos.x-363.1)<1. and absf(pos.y-6.3)<.8
	var exit_here: bool = on_deck and absf(pos.x-x)<1.65 and absf(pos.z)>5.35
	if street or landing or exit_here:
		l.hud.prompt = "[G] EXIT TO STREET" if exit_here else "[G] %s  /  PLATFORM" % w.W.station_names[stop]
		if use:
			var end := Vector3(x,FLOOR_Y,5.72*side)
			if exit_here:
				end = Vector3(x if stop==0 and side>0 else x-3.35,STREET,8.65*side)
			var dir := -basis.x if exit_here else -basis.z*side
			var target := to_global(end)
			p.climb_to([target,target-basis.x,target+basis.x],atan2(-dir.x,-dir.z),-.1)
		return
	if not on_deck: return
	var index := 0 if side>0 else 1
	var train: Dictionary = trains[index]
	var dest: String = w.W.station_names[1-stop]
	var door := 0.
	var distance := INF
	for dx in DOORS:
		var d := absf(pos.x-STOPS[stop]-dx)
		if d<distance:
			distance = d
			door = dx
	if train.stop==stop and train.open:
		if distance<2.3 and absf(pos.z)<5.6:
			l.hud.prompt = "[G] BOARD  /  %s     %ds" % [dest,ceili(DWELL-1.5-train.time)]
			if use and p.actor.throw_t<0.: _board(p,index,door)
		else:
			l.hud.prompt = "M   /   %s     MOVE TO AN OPEN DOOR" % dest
	else:
		var eta: float = (CYCLE if train.stop==stop else LEG)-train.time
		if train.stop==stop and train.time<1.: eta = 0.
		l.hud.prompt = "M   /   %s     ARRIVING IN %ds" % [dest,ceili(eta)]

func clear_canopy(mi: MeshInstance3D) -> void:
	# The old crossbeams at 13.3 m intersect the rolling stock. Lift just
	# the trusswork, stretching the supports from their existing 11.1 m feet.
	var mesh := ArrayMesh.new()
	for i in mi.mesh.get_surface_count():
		var arrays: Array = mi.mesh.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for j in verts.size():
			if verts[j].y>12.: verts[j].y += 1.52
		arrays[Mesh.ARRAY_VERTEX] = verts
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(i,mi.mesh.surface_get_material(i))
	mi.mesh = mesh
