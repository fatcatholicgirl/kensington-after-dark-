## godot --headless --fixed-fps 60 -s tools/check_corridor.gd -- --mode=open --god --savedir=traffic_check
extends SceneTree

var failures := []
var count := 0

func _initialize() -> void:
	run.call_deferred()

func check(good: bool, title: String) -> void:
	count += 1
	if not good: failures.append(title)

# Oriented footprints, including the long cargo vans.
func intersects(a, b) -> bool:
	var delta: Vector3 = a.pos-b.pos
	if delta.length_squared()>34.: return false
	for axis in [a.forward,b.forward,a.forward.cross(Vector3.UP),b.forward.cross(Vector3.UP)]:
		var ra: float = absf(axis.dot(a.forward))*a.half+absf(axis.cross(a.forward).y)*.96
		var rb: float = absf(axis.dot(b.forward))*b.half+absf(axis.cross(b.forward).y)*.96
		if absf(axis.dot(delta))>=ra+rb:return false
	return true

func run() -> void:
	if not "--savedir=traffic_check" in OS.get_cmdline_user_args():
		quit(2)
		return
	var m=load("res://game.tscn").instantiate()
	root.add_child(m)
	while not m.level or not m.level.player: await process_frame
	var l=m.level
	var w=l.world
	var t=w.traffic
	var p=l.player
	var shops := {}
	for c in w.chunks.values():
		for bay in c.get("retail",[]): shops[bay[4]]=true
	check(shops.size()==46,"46 unique retail panels")
	check(t!=null and t.drivers.size()>70,"drivers created")
	t.set_physics_process(false)
	p.set_physics_process(false)
	# Keep the squad off the carriageway for the intersection soak.
	for n in l.squad: n.global_position.y=8.
	var seen := {}
	for corner in [Vector3(201,3,-143),Vector3(532,3,-380),Vector3(352,3,48),Vector3(337,3,-310),Vector3(470,3,-61),Vector3(96,3,-67)]:
		p.global_position=corner
		var passes := 0
		var collisions := {}
		for i in 1800:
			t._physics_process(.05)
			if i%2:continue
			for d in t.nearby:
				if not d.car:continue
				seen[d.street]=true
				if d.speed>2. and corner.distance_to(d.pos)<70.: passes+=1
				for o in t.nearby:
					if d.serial<=o.serial or not o.car:continue
					if intersects(d,o):collisions[Vector2i(d.serial,o.serial)]=true
		check(passes>20,"traffic flows near "+str(corner))
		check(collisions.is_empty(),"crossing at %s %s" % [corner,collisions])
	check(seen.size()>=10,"varied streets")
	# Isolate a driver to check a pedestrian entering, waiting, then leaving.
	var d=t.nearby[0]
	for candidate in t.nearby:
		if candidate.street=="Kensington Ave" and candidate.car:
			d=candidate
			break
	d.distance=125.
	d.speed=d.rate
	t._sample(d)
	p.global_position=d.pos+d.forward*16.
	t.nearby.clear()
	t.nearby.append(d)
	t.scan=100.
	for i in 240:
		if i%6==0:t._plan(d)
		t._physics_process(1./60.)
	var gap: float=d.pos.distance_to(p.global_position)-d.half
	check(d.car and d.speed<.1 and d.brake.visible and gap>.55 and gap<2.5,"yield with bumper clearance "+str(gap))
	p.global_position+=d.forward.cross(Vector3.UP)*5.
	var from: float=d.distance
	for i in 180:
		if i%6==0:t._plan(d)
		t._physics_process(1./60.)
	check(d.distance>from+5. and d.speed>3.,"driver restarts")
	print("Corridor checks ",count," streets ",seen.size()," failures ",failures)
	m.queue_free()
	var end := Time.get_ticks_msec()+400
	while Time.get_ticks_msec()<end: await process_frame
	quit(0 if failures.is_empty() else 1)
