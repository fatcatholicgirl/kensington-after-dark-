## godot --headless --fixed-fps 60 -s tools/check_transit.gd -- --mode=open --god --savedir=rail_check
extends SceneTree

var p
var el
var w
var count := 0
var failures := []
const DT = 1. / 60.

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, title: String) -> void:
	count += 1
	if ok: return
	failures.append(title)
	print("FAIL ",title," local ",el.to_local(p.global_position)," velocity ",p.velocity," cover ",p.in_cover," prompt ",p.level.hud.prompt)

func place(pos: Vector3, direction: Vector3) -> void:
	p.global_position = el.to_global(pos)
	var dir: Vector3 = el.basis*direction
	p.yaw = atan2(-dir.x,-dir.z)
	p.pitch = 0
	p.snap_face()
	p.velocity = Vector3.ZERO
	p.acc_s = Vector3.ZERO
	p.crouched = false
	p.vault_t = -1
	p.slide_t = -1
	p.reset_physics_interpolation()
	for i in 20: p._physics_process_x(DT)

func walk(dir: Vector3, target: float, axis := 0) -> void:
	var v: Vector3 = el.basis*dir
	p.yaw = atan2(-v.x,-v.z)
	Input.action_press("fwd")
	for i in 570:
		p._physics_process_x(DT)
		if (el.to_local(p.global_position)[axis]-target)*dir[axis]>0.: break
	Input.action_release("fwd")
	for i in 20: p._physics_process_x(DT)

func use() -> void:
	p.level.hud.prompt = ""
	el.interact_tick(true)

func station(stop: int, side: float) -> void:
	var x: float = el.STAIRS[stop]
	var route := "%d/%d " % [stop,side]
	place(Vector3(x-2.,.3,el.STAIR_Z*side),Vector3.RIGHT)
	walk(Vector3.RIGHT,x+el.RUN+1.2)
	var top: Vector3 = el.to_local(p.global_position)
	check(absf(top.y-el.FLOOR_Y)<.1 and top.x>x+el.RUN,route+"walk up")
	walk(Vector3.FORWARD*side,5.4*side,2)
	check(absf(p.global_position.y-el.FLOOR_Y)<.1 and absf(el.to_local(p.global_position).z)<5.6,route+"turn onto deck")
	walk(Vector3.BACK*side,8.82*side,2)
	walk(Vector3.LEFT,x-1.)
	check(p.global_position.y<.35 and el.to_local(p.global_position).x<x,route+"walk down")
	var ex: float = el._exit_x(stop,side)
	place(Vector3(ex if stop==0 and side>0 else ex-3.35,.32,8.65*side),Vector3.RIGHT)
	use()
	check(absf(p.global_position.y-el.FLOOR_Y)<.1,route+"entrance")
	use()
	check(absf(p.global_position.y-.15)<.3,route+"street exit")
	place(Vector3(el.STOPS[stop]-20.8,el.FLOOR_Y+.04,4.7*side),Vector3.FORWARD*side)
	for frame in 8: p._process_x(DT)
	check(absf(el.to_local(p.cam.global_position).z)<7.,route+"camera clears signs")
	var index := 0 if side>0 else 1
	el.clock = (0. if index==stop else el.LEG)+.1
	el._physics_process(DT)
	place(Vector3(el.STOPS[stop]+4.8,el.FLOOR_Y+.04,4.7*side),Vector3.FORWARD*side)
	use()
	check(not p.riding and el.ride<0,route+"wait for doors")
	var train: Dictionary = el.trains[index]
	advance(35,Vector3.FORWARD*side)
	check(not p.riding and absf(el.to_local(p.global_position).z)>3.5,route+"track edge")
	advance(55)
	use()
	check(not p.riding and train.open,route+"wait for walk-on")
	advance(42,Vector3.FORWARD*side)
	check(p.riding and el.ride==index,route+"board")
	if not p.riding: return
	advance(50,Vector3.BACK*side)
	check(not p.riding and p.visible,route+"exit before departure")
	advance(61,Vector3.FORWARD*side)
	advance(20)
	check(p.riding,route+"board again")
	advance(1030)
	var q: Vector3 = train.body.to_local(p.global_position)
	check(absf(q.x-4.8)<.12 and absf(q.y)<.05 and p.riding and train.speed>.9,route+"steady at speed")
	for mate in p.level.squad:
		check(absf(mate.global_position.y-el.FLOOR_Y)<.01 and mate.global_position.distance_to(p.global_position)<24.,route+"squad onboard")
	for i in 14: p._process_x(DT)
	check(absf(p.cam.global_position.y-el.FLOOR_Y-1.57)<.06,route+"aisle view")
	w.save_game()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(w.SAVE)).player
	var loc: Vector3 = el.to_local(Vector3(saved[0],saved[1],saved[2]))
	check(absf(loc.x-el.STOPS[stop]-4.8)<.1 and absf(loc.z)>4.,route+"save on platform")
	advance(42,Vector3.BACK*side)
	q = train.body.to_local(p.global_position)
	check(p.riding and q.z*side<1.05,route+"closed door at speed")
	advance(23,Vector3.FORWARD*side)
	advance(20)
	advance(56,Vector3.LEFT)
	advance(16)
	var view: Vector3 = el.basis.z
	p.yaw = atan2(-view.x,-view.z)
	use()
	check(el.talk_target!=null and el.talk_target.talking>0. and el.talk_target.visits>0,route+"speak to passenger while moving")
	advance(448,Vector3.RIGHT)
	advance(24)
	q = train.body.to_local(p.global_position)
	check(absf(q.x-20.8)<.39 and absf(q.y)<.06,route+"walk through gangway to front door")
	for frame in 1200:
		if train.open: break
		advance(1)
	check(p.riding and train.open and train.stop==1-stop,route+"stay aboard on arrival")
	advance(65,Vector3.BACK*side)
	advance(200)
	var end: Vector3 = el.to_local(p.global_position)
	check(not p.riding and p.visible and absf(end.y-el.FLOOR_Y)<.1 and absf(end.x-el.STOPS[1-stop]-20.8)<.5,route+"walk off at next stop")
	for mate in p.level.squad:
		check(absf(el.to_local(mate.global_position).z-4.955*side)<.1 and mate.collision_layer==2,route+"squad arrival")
		mate.global_position = Vector3(0,1,0)

func advance(frames: int, dir := Vector3.ZERO) -> void:
	if dir!=Vector3.ZERO:
		var v: Vector3 = el.basis*dir
		p.yaw = atan2(-v.x,-v.z)
		Input.action_press("fwd")
	for i in frames:
		el._physics_process(DT)
		p._physics_process_x(DT)
	Input.action_release("fwd")

func closing_edge() -> void:
	var train: Dictionary = el.trains[0]
	for inside in [false,true]:
		el.clock = el.LEG+el.DWELL-1.55
		el._physics_process(DT)
		place(Vector3(el.STOPS[1]-11.2,el.FLOOR_Y+.01,el.TRACK+(1.29 if inside else 1.45)),Vector3.FORWARD)
		advance(120)
		var q: Vector3 = train.body.to_local(p.global_position)
		if not inside:
			check(not p.riding and q.z>1.75 and absf(q.y)<.04,"doors close outside")
			continue
		check(p.riding and q.z<1. and absf(q.y)<.04,"doors close inside")
		advance(2340)
		check(p.riding and train.open and train.stop==0,"first arrival after late boarding")
		advance(2880)
		q = train.body.to_local(p.global_position)
		check(p.riding and train.open and train.stop==1 and absf(q.x+11.2)<.12,"round trip without drift")
		advance(64,Vector3.BACK)
		advance(180)
		check(not p.riding and el.party_train<0,"leave after round trip")

func run() -> void:
	if "--savedir=rail_check" not in OS.get_cmdline_user_args():
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var l = main.level
	p = l.player
	w = l.world
	el = w.transit
	l.set_process(false)
	p.set_physics_process(false)
	p.set_process(false)
	el.set_physics_process(false)
	for stop in 2:
		w.focus = el.to_global(Vector3.RIGHT*el.STOPS[stop])
		w._stream(true)
		await physics_frame
		await physics_frame
		for side in [-1.,1.]: station(stop,side)
		if stop==0:
			place(Vector3(375.,.32,8.4),Vector3.LEFT)
			walk(Vector3.LEFT,363.4)
			check(absf(p.global_position.y-6.3)<.25,"original headhouse stair")
			use()
			check(absf(p.global_position.y-el.FLOOR_Y)<.1,"headhouse landing")
	closing_edge()
	print("Transit checks ",count,". Failures ",failures)
	main.queue_free()
	var end := Time.get_ticks_msec()+350
	while Time.get_ticks_msec()<end: await process_frame
	quit(0 if failures.is_empty() else 1)
