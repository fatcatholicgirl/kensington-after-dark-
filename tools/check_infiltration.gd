## godot --headless --fixed-fps 60 -s tools/check_infiltration.gd -- --mode=open --savedir=recon_checks
extends SceneTree

var main
var L
var p
var checks := 0
var failures := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=recon_checks" in args):
		quit(2)
		return
	seed(104)
	main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	L = main.level
	p = L.player
	L.set_process(false)
	L.audio.muted = true
	for sound in L.audio.get_children(): sound.stop()
	for mate in L.squad: mate.set_physics_process(false)
	p.set_physics_process(false)
	p.set_process(false)
	L.world.R_LOAD = 2000
	L.world.R_DROP = 3000
	L.world._stream(true)
	await physics_frame
	await physics_frame
	if "--full" in args: await survey()
	await test_approach()
	print("Infiltration checks ", checks, ". Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func survey() -> void:
	var w = L.world
	var patrols = w.patrols
	w.foci = [Vector3(0,80,0)]
	patrols._watch_tick()
	check(patrols.doors.size() >= 156, "all raid and indoor mission sites")
	for row in patrols.doors:
		var f: Vector3 = row[2]
		var side := Vector3(f.z,0,-f.x)
		for flank in [1.0,-1.0]:
			var placed: bool = patrols._post(row[1], f, side, flank)
			check(placed, "clear lookout post at %s side %d" % [row[0], flank])
			if not placed: continue
			var g = L.stealth.watch.pop_back()
			L.npcs.erase(g)
			g.queue_free()
		await physics_frame

func test_approach() -> void:
	var w = L.world
	var s = L.stealth
	var row = w.raids.by_id["K-004"]
	var c: Vector3 = w.raids.door_pos(row)
	var f: Vector3 = w.raids._f(row)
	var side := Vector3(f.z,0,-f.x)
	var pt = w.patrols
	p.global_position = c + f * 2.6 + side * 38
	w.foci = [p.global_position]
	# Only the selected address is being tested. Other nearby jobs can share a watch.
	pt.doors = [["K-004", c, f]]
	pt.tick()
	check(s.watch.size() == 2 and not L.raid, "two guards before interaction")
	if s.watch.size() != 2: return
	var n = s.watch[0]
	var other = s.watch[1]
	for sentry in s.watch:
		sentry.set_physics_process(false)
		check(sentry.lookout and (sentry.post-c).dot(f) > 0, "exterior post")
		check(sentry.post.distance_to(p.global_position) >= 8.0, "no close spawns")
	check(n.wait != other.wait and (n.post-c).dot(side)*(other.post-c).dot(side) < 0, "staggered opposite flanks")
	check(InputMap.has_action("lure"), "distraction input")
	p.crouched = true
	p.ads = 1.0
	s.observe(n,0.2)
	check(not s.tags.has(n), "no free marks")
	s.observe(n,0.3)
	check(s.tags.has(n), "steady aim marks a lookout")
	var initial: Vector3 = n.global_position
	n.global_position = L.cam.global_position + L.cam.global_basis.z * 10.0
	s.tick(0.2,0.2)
	check(not s.tags[n].visible and s.tags[n].at == initial, "only last confirmed location remains")
	s.tick(12.1,12.1)
	check(not s.tags.has(n), "stale mark fades")
	n.global_position = initial
	# Use a flat platform to isolate stealth decisions from parked traffic.
	var origin := Vector3(0,60,0)
	L._sbox(origin - Vector3.UP * 0.1, Vector3(36,0.2,36), null)
	p.global_position = origin
	n.global_position = origin + Vector3(2,0,-6)
	other.global_position = origin + Vector3(-4,0,-5)
	n.body_yaw = PI
	await physics_frame
	check(not n._can_see(p) and n.can_ambush(), "can sneak up behind sentry")
	check(s.lure(p,Vector3(0,-0.13,-1).normalized()), "toss a distraction")
	check(n.state == n.S.SEARCH and n.target == null and n.goal.distance_to(p.global_position) > 6.0, "investigate the sound only")
	check(other.state == n.S.PATROL and not s.compromised and n.can_ambush(), "second guard stays on post")
	check(not s.lure(p,Vector3.FORWARD), "no distraction spam")
	n.body_yaw = 0
	check(n._can_see(p), "lookout has line of sight")
	var low: float = n._sus_rate(p)
	p.crouched = false
	p.velocity = Vector3.FORWARD * 6
	check(n._sus_rate(p) > low * 2, "sprint is easier to spot than crouch")
	n.clock += 0.1
	n._sus_clock = n.clock - 0.1
	n.think = 0
	n._enemy(0.1)
	s.tick(0.1,0.1)
	check(s.status == "SUSPICIOUS" and not n.target, "investigating guard still needs confirmation")
	for i in 12:
		n.clock += 0.1
		n.think = 0
		n._enemy(0.1)
		if s.reports.has(n): break
	s.tick(0.05,0.1)
	check(s.status == "CALLING" and not s.compromised and Engine.time_scale < 1.0, "interruptible radio warning")
	var screen = L._sbox(origin + Vector3(1,1,-3),Vector3(4,2,0.2),null)
	await physics_frame
	s.tick(0.1,0.2)
	check(s.reports.is_empty() and not s.warned(c) and not s.compromised, "solid cover interrupts radio")
	screen.queue_free()
	await physics_frame
	s.tick(1.0,1.0)
	check(is_equal_approx(Engine.time_scale,1.0), "normal speed restored")
	s.report(other,p)
	other.take_damage(999.0,Vector3.FORWARD,false,p,true)
	s.tick(1.2,1.2)
	check(not s.compromised and not s.warned(c), "taking down caller prevents alarm")
	s.report(n,p)
	s.tick(1.2,1.2)
	check(s.status == "ALERT" and s.warned(c) and not s.warned(c+Vector3.RIGHT*100), "report warns nearby house")
	s.alarm(c+Vector3.RIGHT*100)
	check(s.warned(c), "another block's warning does not cancel the first one")
	n.global_position = initial
	w.raids.park("K-004")
	w.foci = [p.global_position]
	p.velocity = Vector3.ZERO
	p.crouched = true
	main.enter_raid("K-004", "QUIET")
	var r = L.raid
	for g in r.guards: g.set_physics_process(false)
	check(r.compromised and not r.weapons_hold() and r.guards[0].state == n.S.SEARCH, "warned crew watches front")
	check(r.guards.size() > 0 and n in L.npcs and n not in r.guards and r.dead_idx().is_empty(), "outside guards persist separately")
	n._target_visible_cached = false
	s.tick(3.3,3.3)
	check(s.status == "SEARCH" and not r.compromised and r.weapons_hold(), "lose contact and hold fire")
	s.tick(9.2,9.2)
	check(s.status == "HIDDEN" and n.state in [n.S.PATROL,n.S.IDLE], "stand down and resume posts")
	main.exit_raid({"id":"K-004","cleared":false})
	w.foci = [Vector3(0,80,0)]
	pt._watch_tick()
	check(s.watch.is_empty() and n not in L.npcs, "release distant guards")
	await physics_frame
	# Repeat the walk with the complete mission map competing for watch slots.
	pt.doors.clear()
	L.ai_clock += 40
	w.play_time += 100
	for metres in range(38, -1, -2):
		p.global_position = c + f * 2.7 + side * metres
		w.foci = [p.global_position]
		pt._watch_tick()
		for g in s.watch: g.set_physics_process(false)
	check(pt.watches.has("K-004") and pt.watches.size() <= pt.WATCH_LIMIT, "prioritize the nearer house on a busy block")
	check(not s.warned(c), "street warning expires")
	w.missions.park("K-013-D")
	w.foci = [p.global_position]
	pt._watch_tick()
	for g in s.watch: g.set_physics_process(false)
	check(pt.watches.has("K-013-D") and not s.watch.is_empty(), "Players Club has street cover")
	main.enter_raid("K-013-D","QUIET")
	var club = L.raid
	for g in club.guards: g.set_physics_process(false)
	check(club.weapons_hold() and not club.guards.is_empty() and not s.watch.is_empty(), "quiet approach keeps both crews and holds fire")
	main.exit_raid({"id":"K-013-D","cleared":false})
	await physics_frame
