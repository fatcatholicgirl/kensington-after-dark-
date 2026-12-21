## Local civilian traffic. Paths use the same metre-scale map as curb colliders.
## Vehicles outside the streaming radius only advance a distance along a path.
extends Node3D

const STREAM := 130.
const TYPES = ["veh_sedan","veh_suv","veh_sedan","veh_van"]
const LENGTHS = [4.6,4.8,4.6,5.1]
const HEIGHTS = [1.42,1.85,1.42,2.12]

class Driver:
	var route: Curve3D
	var length: float
	var street: String
	var distance: float
	var rate: float
	var speed: float
	var goal: float
	var half: float
	var model: int
	var serial: int
	var pos: Vector3
	var forward: Vector3
	var car: StaticBody3D
	var brake: MeshInstance3D
	var bounds: AABB

var w
var drivers: Array[Driver] = []
var nearby: Array[Driver] = []
var templates := {}
var scan := 0.
var motor: AudioStreamWAV

func setup(world, lanes: Array) -> void:
	w = world
	var rng := RandomNumberGenerator.new()
	rng.seed = 19134
	for lane in lanes:
		var curve := Curve3D.new()
		curve.bake_interval = 1.5
		var bounds := AABB()
		for v in lane.points:
			var point := Vector3(v[0],0,v[1])
			bounds = bounds.expand(point) if curve.point_count else AABB(point,Vector3.ZERO)
			curve.add_point(point)
		var length := curve.get_baked_length()
		var avenue: bool = lane.name.ends_with(" Ave")
		var count := maxi(1,roundi(length/(84. if avenue else 132.)))
		var start := rng.randf_range(.15,.87)
		for i in count:
			var d := Driver.new()
			d.serial = drivers.size()
			d.route = curve
			d.length = length
			d.bounds = bounds.grow(STREAM+20.)
			d.street = lane.name
			d.distance = (start+i)*length/count
			d.model = rng.randi_range(0,3)
			d.half = LENGTHS[d.model]*.5
			d.rate = rng.randf_range(7.4,9.4) if avenue else rng.randf_range(5.,6.7)
			d.goal = d.rate
			d.speed = d.rate
			drivers.append(d)
	motor = _engine()

# A very low, looping tyre and engine bed. Frequency follows road speed.
func _engine() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 915
	var data := PackedByteArray()
	data.resize(22050*2)
	var noise := 0.
	for j in 22050:
		var t := TAU*j/22050.
		noise = .91*noise+.09*rng.randf_range(-1.,1.)
		var sample := .23*sin(t*67.)+.09*sin(t*134.)+.03*sin(t*201.)+noise*.93
		data.encode_s16(j*2,clampi(int(sample*32767.),-32767,32767))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	sound.data = data
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = 22050
	return sound

func _lights(d: Driver, rear: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		var x := -d.half-.096 if rear else d.half+.027
		w._bx(st,Vector3(x,.719 if rear else .64,.65*side),Vector3(.02,.083,.29))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ff3320") if rear else Color("ffedc2")
	st.set_material(mat)
	return st.commit()

func _attach(d: Driver) -> void:
	var car := StaticBody3D.new()
	# Same movement layer as platform barriers. Traffic cannot grab cover
	# input or change the scripted getaway car's route.
	car.collision_layer = 32
	car.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.*d.half,HEIGHTS[d.model],1.91)
	col.position.y = box.size.y*.5
	col.shape = box
	car.add_child(col)
	for part in w._parts(TYPES[d.model]):
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.transform = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(mi)
	var shade := MeshInstance3D.new()
	shade.mesh = w._parts("contact")[0][0]
	shade.scale = Vector3(d.half*2.55,1,2.8)
	shade.position.y = .028
	car.add_child(shade)
	if not templates.has(d.model):
		templates[d.model] = [_lights(d,false),_lights(d,true)]
	for n in 2:
		var lights := MeshInstance3D.new()
		lights.mesh = templates[d.model][n]
		lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if n==1: d.brake = lights
		else: lights.visible = not w.daysky
		car.add_child(lights)
	var engine := AudioStreamPlayer3D.new()
	engine.name = "Motor"
	engine.bus = "SFX"
	engine.stream = motor
	engine.max_distance = 27.
	engine.unit_size = 4.
	car.add_child(engine)
	d.car = car
	add_child(car)
	_update_car(d)
	car.reset_physics_interpolation()

func _sample(d: Driver) -> void:
	d.pos = d.route.sample_baked(d.distance)
	var a := d.route.sample_baked(maxf(0.,d.distance-2.4))
	var b := d.route.sample_baked(minf(d.length,d.distance+2.4))
	d.forward = (b-a).normalized()

func _update_car(d: Driver) -> void:
	d.car.transform = Transform3D(Basis(Vector3.UP,atan2(-d.forward.z,d.forward.x)),d.pos)
	d.brake.visible = d.speed<.25 or d.goal+.7<d.speed

func _detach(d: Driver) -> void:
	if d.car:
		d.car.collision_layer = 0
		d.car.queue_free()
		d.car = null
		d.brake = null

func _stream(at: Vector3) -> void:
	nearby.clear()
	for d in drivers:
		if not d.bounds.has_point(at):
			_detach(d)
			continue
		_sample(d)
		var distance := at.distance_to(d.pos)
		if distance>STREAM+10.:
			_detach(d)
			continue
		if not d.car:
			if distance>STREAM: continue
			# Never materialise around a player or another car on a crossing.
			if distance<7. or _occupied(d): continue
			_attach(d)
		nearby.append(d)
		var engine: AudioStreamPlayer3D = d.car.get_node("Motor")
		if distance<28.:
			engine.pitch_scale = .76+.07*d.speed+.024*(d.serial%5)
			engine.volume_db = -21.+d.speed*.65
			if not engine.playing: engine.play()
		elif engine.playing: engine.stop()

func _occupied(d: Driver) -> bool:
	for other in drivers:
		if other.car and other.pos.distance_squared_to(d.pos)<36.: return true
	return false

func _slow(d: Driver, gap: float) -> void:
	# Stopping distance under 4.5 m/s² braking. Retain a small buffer.
	d.goal = minf(d.goal,sqrt(9.*maxf(0.,gap-.48)))

func _yield_to(d: Driver, p: Vector3, radius: float) -> void:
	if absf(p.y)>2.2: return
	var delta := p-d.pos
	var ahead := delta.dot(d.forward)
	if ahead<0. or ahead>20.: return
	if absf(d.forward.cross(delta).y)<1.11+radius:
		_slow(d,ahead-d.half-radius)

func _avoid(d: Driver, other: Driver) -> void:
	var delta := other.pos-d.pos
	if delta.length_squared()>32.*32.: return
	var along := d.forward.dot(other.forward)
	var ahead := d.forward.dot(delta)
	if along>.83:
		if ahead>0. and absf(d.forward.cross(delta).y)<2.22:
			_slow(d,ahead-d.half-other.half-1.3)
		return
	# Compare time to the actual crossing. Give priority to traffic
	# already in it, then to the first arrival with a stable tie-break.
	var sine := d.forward.cross(other.forward).y
	if absf(sine)<.25: return
	var a := delta.cross(other.forward).y/sine
	var b := delta.cross(d.forward).y/sine
	var clearance := 1.7 + 1.95/absf(sine)
	if a<0. or a>22. or b < -other.half-clearance or b>22.: return
	var first := a/maxf(d.speed,2.)
	var second := b/maxf(other.speed,2.)
	# A driver already beyond the stop line clears the junction first.
	# If two drivers enter within one tick, let only one proceed.
	var committed := a-d.half<clearance
	var occupied := b-other.half<clearance
	if committed and (not occupied or a<b or (a==b and d.serial<other.serial)): return
	if occupied or second<first-.45 or (second<=first+.45 and other.serial<d.serial):
		_slow(d,a-d.half-clearance)

func _plan(d: Driver) -> void:
	d.goal = d.rate
	for other in nearby:
		if d!=other: _avoid(d,other)
	var l = w.L
	_yield_to(d,l.player.global_position,.58)
	for npc in l.npcs:
		if not npc.dead: _yield_to(d,npc.global_position,.5)
	if w.pop:
		for person in w.pop.people:
			if not person.dead: _yield_to(d,person.global_position,.45)
	for e in w.missions.drives.values():
		if is_instance_valid(e.n) and e.st!="gone": _yield_to(d,e.n.global_position,2.5)
	if l.net and l.net.coop_live():
		for peer in l.net.puppet_list():
			if peer.has_data: _yield_to(d,peer.global_position,.58)

func _physics_process(dt: float) -> void:
	if not is_instance_valid(w.L.player): return
	var at: Vector3 = w.focus if w.L.cam_override else w.L.player.global_position
	scan -= dt
	if scan<=0.:
		scan = .1
		_stream(at)
		for d in nearby: _plan(d)
	for d in drivers:
		if d.car:
			# A pedestrian can step off the kerb between two AI updates.
			_yield_to(d,w.L.player.global_position,.58)
			d.speed = move_toward(d.speed,d.goal,dt*(6.8 if d.goal<d.speed else 2.35))
			if d.goal==0.: d.speed = 0.
		else: d.speed = d.rate
		d.distance += dt*d.speed
		if d.distance>=d.length:
			# Hold at a clipped street end until the player looks away.
			if d.car and d.pos.distance_squared_to(at)<65.*65. and w.L.cam.is_position_in_frustum(d.pos+Vector3.UP):
				d.distance = d.length
				d.speed = 0.
				continue
			_detach(d)
			d.distance = 0.
		if d.car:
			_sample(d)
			_update_car(d)
