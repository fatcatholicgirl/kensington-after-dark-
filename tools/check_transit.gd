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
	for i in 90: el._physics_process(DT)
	use()
	check(p.riding and el.ride==index,route+"board")
	if not p.riding: return
	use()
	check(not p.riding and p.visible,route+"exit before departure")
	use()
	check(p.riding,route+"board again")
	for i in 1703: el._physics_process(DT)
	p._process_x(DT)
	check(absf(el.to_local(p.global_position).x-el.car_x-678.5)<.1 and p.riding,route+"halfway")
	for mate in p.level.squad:
		check(absf(mate.global_position.y-el.FLOOR_Y)<.01 and mate.global_position.distance_to(p.global_position)<24.,route+"squad onboard")
	check(absf(p.cam.global_position.y-el.FLOOR_Y-1.52)<.05,route+"window view")
	w.save_game()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(w.SAVE)).player
	var loc: Vector3 = el.to_local(Vector3(saved[0],saved[1],saved[2]))
	check(absf(loc.x-el.STOPS[stop]-4.8)<.1 and absf(loc.z)>4.,route+"save on platform")
	for i in 1190: el._physics_process(DT)
	var end: Vector3 = el.to_local(p.global_position)
	check(not p.riding and p.visible and absf(end.y-el.FLOOR_Y)<.1 and absf(end.x-el.STOPS[1-stop]-4.8)<.1,route+"arrival")
	for mate in p.level.squad:
		check(absf(el.to_local(mate.global_position).z-5.31*side)<.01,route+"squad arrival")
		mate.global_position = Vector3(0,1,0)
	walk(Vector3.FORWARD*side,2.9*side,2)
	check(absf(el.to_local(p.global_position).z)>3.5,route+"track edge")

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
	print("Transit checks ",count,". Failures ",failures)
	main.queue_free()
	var end := Time.get_ticks_msec()+350
	while Time.get_ticks_msec()<end: await process_frame
	quit(0 if failures.is_empty() else 1)
