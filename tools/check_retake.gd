## godot --headless --fixed-fps 60 -s tools/check_retake.gd -- --mode=open --savedir=retake_checks
## Suppressed fire, five-frag sync bits, player magazines, and one ladder climb.
extends SceneTree

var failures := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures.append(label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=retake_checks" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var L = main.level
	var p = L.player
	L.set_process(false)
	L.audio.muted = true
	L.god = true
	p.set_physics_process(false)
	for mate in L.squad:
		mate.set_physics_process(false)
		mate.global_position = Vector3(-80, -40, -80)
	check(p.frags == 5, "start with five frags")
	check(p.guns[0].d.mag == 35 and not p.guns[0].suppressed, "FAL magazine 35")
	check(p.guns[1].d.mag == 50 and p.guns[1].suppressed, "MP5 magazine 50 suppressed")
	check(p.guns[2].d.mag == 27 and p.guns[2].suppressed, "Glock magazine 27 suppressed")
	for n in [0, 3, 5]:
		p.frags = n
		var flags := int(L.net._pack_player(p)[16])
		check(((flags >> 8) & 7) == n, "co-op frag count %d" % n)
	p.frags = 5
	p.global_position = Vector3(0, 40, 0)
	p.yaw = 0
	p.pitch = 0
	p.snap_face()
	p.reset_physics_interpolation()
	var guard = L.spawn_npc("hst_enforcer", "mp5", "enemy", "rifleman", Vector3(0, 40.05, -8), PI)
	guard.set_physics_process(false)
	p.gi = 1
	p.pitch = -1.1
	var heard: int = guard.state
	p._shoot()
	check(guard.state == heard and not guard.aware(), "suppressed shot raises no alert")
	p.gi = 0
	p._shoot()
	check(guard.aware(), "loud shot alerts a nearby guard")
	var w = L.world
	var strong = w.strong
	w.R_LOAD = 2000.0
	w.R_DROP = 3000.0
	p.global_position = strong.list[0].ladder
	w._stream(true)
	for i in 8: await physics_frame
	var climbed := 0
	for s in strong.list:
		if not s.has("ladder"):
			failures.append("missing ladder " + s.id)
			continue
		var home: Vector3 = p.global_position
		strong._use_ladder(s, true)
		if p.global_position.y > 2.0: climbed += 1
		else: failures.append("climb " + s.id)
		p.global_position = home
	check(climbed == strong.list.size(), "yellow ladders reach every stronghold roof (%d)" % climbed)
	print("Retake checks. Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
