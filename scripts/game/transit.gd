## The El uses a single track-local frame. X follows Kensington Avenue towards
## Tioga, Y is world height, Z is the offset from the centre of the viaduct.
extends Node3D

const MODELS = preload("res://scripts/game/rail_models.gd")
const PASSENGER = preload("res://scripts/game/rail_passenger.gd")
const CABIN = 128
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
var gates := {}
var talk_target
var talk_until := 0.
var party := []
var party_train := -1
var party_door := 0.
var party_exit := false
var party_t := 0.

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
		var body := StaticBody3D.new()
		body.collision_layer = CABIN
		body.collision_mask = 0
		add_child(body)
		var shutters := _cabin_collision(body,side)
		models.fit_cars(body,car,side)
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
			"signs":signs, "shutters":shutters, "passengers":[], "stop":-1, "time":0., "speed":0., "open":false}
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

func _solid(body: CollisionObject3D, pos: Vector3, size: Vector3, angle := 0.) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = pos
	node.rotation.z = angle
	body.add_child(node)
	return node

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
	# Only retract protection where an open door lines up with the platform.
	var edge_x := -half
	var doors := []
	for x in DOORS:
		var from_x: float = x-.78
		_solid(fence,Vector3((edge_x+from_x)*.5,1.5,3.26*side),Vector3(from_x-edge_x,3.,.06))
		doors.append(_solid(fence,Vector3(x,1.5,3.26*side),Vector3(1.56,3.,.06)))
		edge_x = x+.78
	_solid(fence,Vector3((half+edge_x)*.5,1.5,3.26*side),Vector3(half-edge_x,3.,.06))
	gates[Vector2i(stop,int(side))] = doors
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
	# The rider's sweep must see this tick's floor, even when several
	# physics steps run between rendered frames.
	train.body.force_update_transform()
	train.speed = minf(1.,ramp/RAMP)
	train.time = t
	var opened := t>=1. and t<=DWELL-1.5
	if train.open!=opened or train.stop!=stop:
		for station in 2:
			for gate in gates[Vector2i(station,int(train.side))]:
				gate.disabled = opened and station==stop
		for shutter in train.shutters: shutter.disabled = opened
		train.open = opened
	var slide := .805*smoothstep(.25,.98,minf(t,DWELL-.5-t))
	train.leaves[0].position.x = -slide
	train.leaves[1].position.x = slide
	if train.stop != stop:
		train.stop = stop
		train.lights.rotation.y = PI*stop
		for label in train.signs: label.text = "M  "+w.W.station_names[1-stop]

func _cabin_collision(body: StaticBody3D, side: float) -> Array:
	# A single level floor across all three cars avoids steps in the gangways.
	_solid(body, Vector3(0,-.13,0), Vector3(47.7,.26,2.92))
	_solid(body, Vector3(0,2.45,0), Vector3(47.7,.22,2.7))
	var doors := []
	for x in DOORS:
		doors.append(_solid(body,Vector3(x,1.15,1.32*side),Vector3(1.6,2.3,.14)))
		_solid(body,Vector3(x,1.15,-1.32*side),Vector3(1.6,2.3,.14))
	for end in [-1.,1.]:
		_solid(body,Vector3(23.78*end,1.17,0),Vector3(.2,2.34,2.7))
		for z in [-1.,1.]:
			_solid(body,Vector3(8.*end,1.17,.99*z),Vector3(.45,2.34,.76))
	for center in [-16.,0.,16.]:
		for z in [-1.,1.]:
			_solid(body,Vector3(center,1.17,.999*z),Vector3(8.,2.34,.68))
			for x in [-6.8,6.8]:
				_solid(body,Vector3(center+x,1.17,1.26*z),Vector3(2.4,2.34,.18))
	return doors

func _nearest_door(x: float) -> float:
	var nearest: float = DOORS[0]
	for door in DOORS:
		if absf(x-door)<absf(x-nearest): nearest = door
	return nearest

func _passengers(train: Dictionary, p) -> void:
	if not w.pop: return
	var distance: float = train.body.global_position.distance_squared_to(p.global_position)
	if distance<92.*92. and train.passengers.is_empty():
		for i in 6:
			var seat_side := 1. if i%2==0 else -1.
			var center := (floori(i*.5)-1)*16.
			var rider := PASSENGER.new()
			train.body.add_child(rider)
			rider.setup(w.L,i+(0 if train.side>0 else 2),Vector3(center+seat_side*2.48,0,seat_side*.97))
			train.passengers.append(rider)
	elif distance>125.*125. and not train.passengers.is_empty():
		for rider in train.passengers: rider.queue_free()
		train.passengers.clear()

func _physics_process(dt: float) -> void:
	clock = fposmod(clock+dt,CYCLE)
	var p = w.L.player
	talk_until = maxf(0.,talk_until-dt)
	for i in trains.size():
		var train: Dictionary = trains[i]
		var body: StaticBody3D = train.body
		var previous := body.global_position
		var was_open: bool = train.open
		_update_train(train)
		if not is_instance_valid(p): continue
		_passengers(train,p)
		# Carry the rider by exactly the train's displacement once. The normal
		# capsule sweep then handles footsteps relative to the stationary cabin.
		if ride==i:
			p.global_position += body.global_position-previous
		if train.open or was_open:
			_threshold(p,i,was_open and not train.open)
	if is_instance_valid(p):
		_party_tick(dt)
		if w.L.rain_node: w.L.rain_node.visible = ride<0

func _threshold(p, i: int, closing: bool) -> void:
	var train: Dictionary = trains[i]
	var q: Vector3 = train.body.to_local(p.global_position)
	var out: float = q.z*train.side
	if absf(q.y)>1.55 or out<.6 or out>2.1: return
	var door := _nearest_door(q.x)
	if absf(q.x-door)>.8: return
	var inside := out<1.37
	# Clear just the capsule radius at the closing edge, before the train
	# moves. A rider inside stays aboard, someone outside stays on the deck.
	if closing:
		var safe := minf(out,.89) if inside else maxf(out,1.85)
		p.global_position += basis.z*(safe-out)*train.side
	if inside and ride<0 and not p.dead:
		ride = i
		p.set_riding(true)
		_route_party(i,door,false)
	elif not inside and ride==i:
		ride = -1
		p.set_riding(false)
		talk_target = null
		_route_party(i,door,true)

func camera_weight(pos: Vector3) -> float:
	if ride>=0: return 1.
	var pt := to_local(pos)
	if absf(pt.y-FLOOR_Y)>1. or absf(pt.z)>5.15: return 0.
	var train: Dictionary = trains[0 if pt.z>0 else 1]
	if not train.open: return 0.
	var x: float = pt.x-train.body.position.x
	return (1.-smoothstep(.55,1.5,absf(x-_nearest_door(x))))*(1.-smoothstep(3.33,5.1,absf(pt.z)))

func save_position(p) -> Vector3:
	if ride<0: return p.global_position
	var train: Dictionary = trains[ride]
	var q: Vector3 = train.body.to_local(p.global_position)
	return to_global(Vector3(STOPS[train.stop]+_nearest_door(q.x),FLOOR_Y,4.65*train.side))

func _route_party(index: int, door: float, exiting: bool) -> void:
	party_train = index
	party_door = door
	party_exit = exiting
	party_t = 0.
	party.clear()
	var train: Dictionary = trains[index]
	for i in w.L.squad.size():
		var mate = w.L.squad[i]
		var q: Vector3 = train.body.to_local(mate.global_position)
		var side: float = train.side
		var spread := -1. if i==0 else 1.
		# If the player changes cars, use each teammate's nearest exit so
		# nobody must sprint the length of the train before the doors close.
		var passage := _nearest_door(q.x) if exiting else door
		var aisle := Vector3(passage,0,.18*side)
		var apron := Vector3(passage,0,2.38*side)
		var park := Vector3(roundf(door/16.)*16.+spread*6.46,0,-.86*side)
		var outside := apron+Vector3(2.1*spread,0,.75*side)
		var steps: Array
		if exiting:
			steps = [Vector3(q.x,0,0),aisle,apron,outside] if q.z*side<1.37 else [outside]
		else:
			# Squad members separated on the street regroup at the entrance.
			if absf(q.y)>.75 or q.distance_to(apron)>12.:
				q = outside
				mate.global_position = train.body.to_global(q)
				mate.reset_physics_interpolation()
			steps = [apron,aisle,Vector3(park.x,0,0),park] if q.z*side>1.37 else [Vector3(q.x,0,0),Vector3(park.x,0,0),park]
		party.append({"pos":q,"steps":steps})
		mate.velocity = Vector3.ZERO
		mate.collision_layer = 0

func _party_tick(dt: float) -> void:
	if party_train<0: return
	var train: Dictionary = trains[party_train]
	party_t += dt
	var done := true
	for i in party.size():
		var mate = w.L.squad[i]
		var slot: Dictionary = party[i]
		var q: Vector3 = slot.pos
		var old := q
		if not slot.steps.is_empty():
			done = false
			if party_t>.32*i or not train.open:
				q = q.move_toward(slot.steps[0],dt*4.25)
				if q.distance_squared_to(slot.steps[0])<.001: slot.steps.pop_front()
		if not train.open and party_exit:
			q = slot.steps.back() if not slot.steps.is_empty() else q
			slot.steps.clear()
		elif not train.open and q.z*train.side>1.:
			q = Vector3(party_door,0,.5*train.side)
			while slot.steps.size()>2: slot.steps.pop_front()
		slot.pos = q
		mate.global_position = train.body.to_global(q)
		var v: Vector3 = basis*(q-old)/maxf(dt,.001)
		var face: Vector3 = v if v.length_squared()>.01 else basis.z*float(train.side)
		mate.body_yaw = lerp_angle(mate.body_yaw,atan2(face.x,face.z),1.-exp(-dt*10.))
		mate.actor.rotation.y = mate.body_yaw
		mate.actor.vel_local = mate.actor.global_basis.inverse()*v.limit_length(4.25)
		mate.actor.grounded = true
		mate.actor.raise_target = 0.
		mate.actor.turn_rate = 0.
	if done and party_exit:
		for mate in w.L.squad: mate.collision_layer = 2
		party.clear()
		party_train = -1

func _rider_prompt(train: Dictionary, use: bool) -> void:
	var l = w.L
	var p = l.player
	var view := Vector3(-sin(p.yaw),0,-cos(p.yaw))
	var best := .55
	talk_target = null
	for rider in train.passengers:
		var diff: Vector3 = rider.global_position-p.global_position
		diff.y = 0.
		if diff.length_squared()>2.15*2.15: continue
		var alignment := view.dot(diff.normalized())
		if alignment>best:
			talk_target = rider
			best = alignment
	var name_here: String = w.W.station_names[train.stop]
	var next: String = w.W.station_names[1-train.stop]
	if talk_target and talk_until<=0.:
		var info := "%s   •   DOORS OPEN" % name_here if train.open else "NEXT  "+next
		l.hud.prompt = "[G] TALK TO %s    /    %s" % [talk_target.speaker.to_upper(),info]
		if use:
			talk_target.talk()
			talk_until = talk_target.talking+.4
	elif train.open:
		l.hud.prompt = "%s   /   WALK OFF    •    DOORS CLOSE IN %ds" % [name_here,ceili(DWELL-1.5-train.time)]
	elif train.time<DWELL:
		l.hud.prompt = "%s   /   DOORS %s" % [name_here,"OPENING" if train.time<1. else "CLOSING"]
	else:
		l.hud.prompt = "M   /   NEXT  %s     %ds" % [next,ceili(LEG-train.time)]

func interact_tick(use := Input.is_action_just_pressed("use")) -> void:
	var l = w.L
	var p = l.player
	if l.finished or p.dead or p.bot or not p.input_enabled or l.raid: return
	if ride>=0:
		_rider_prompt(trains[ride],use)
		return
	if l.hud.prompt!="": return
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
	if train.stop==stop and train.open:
		l.hud.prompt = "WALK THROUGH AN OPEN DOOR   /   %s    %ds" % [dest,ceili(DWELL-1.5-train.time)]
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

# Narrow stairs need a single file instead of the street's flanking formation.
func stair_slot(mate, fallback: Vector3) -> Vector3:
	var pl := to_local(w.L.player.global_position)
	var q := to_local(mate.global_position)
	var side := signf(pl.z)
	if absf(pl.z)<3. or absf(pl.z)>11. or side*q.z<2.: return fallback
	var start: float = STAIRS[0 if pl.x<650. else 1]
	if pl.x<start-5. or pl.x>start+RUN+14.: return fallback
	var i: int = w.L.squad.find(mate)
	if pl.y>FLOOR_Y-.3 and absf(pl.z)<7.75:
		if q.y<FLOOR_Y-.4 or absf(q.z)>7.9:
			if q.x<start+RUN+.6:
				return to_global(Vector3(start+RUN+2.2,FLOOR_Y,STAIR_Z*side))
			return to_global(Vector3(start+RUN+1.7,FLOOR_Y,5.5*side))
		return to_global(Vector3(pl.x+(-2.35 if i==0 else 2.35),FLOOR_Y,5.9*side))
	if absf(pl.z)<7.75: return fallback
	var direction := 1. if w.L.player.velocity.dot(basis.x)>=0. else -1.
	var x := clampf(pl.x-direction*(.83+i*1.9),start-4.,start+RUN+1.8)
	return to_global(Vector3(x,pl.y,(STAIR_Z-.14+i*.28)*side))
