## godot --headless --fixed-fps 60 -s tools/check_sniper_cue.gd -- --mode=open --savedir=sniper_checks
extends SceneTree

var failures := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures.append(label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=sniper_checks" in args):
		quit(2)
		return
	seed(18)
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var L = main.level
	var p = L.player
	var hud = L.hud
	L.set_process(false)
	L.audio.muted = true
	L.god = true
	L.cam_hold = true
	p.set_physics_process(false)
	p.global_position = Vector3(0, 60, 0)
	L.cam.global_position = Vector3(0, 61.6, 2)
	L.cam.rotation = Vector3.ZERO
	# A clear elevated platform isolates the guard from the city and squad.
	L._sbox(Vector3(4, 65.9, -21), Vector3(6, 0.2, 4), null)
	var n = L.spawn_npc("hst_boss", "fn_fal", "enemy", "sniper", Vector3(4, 66.05, -20), 0.0)
	L.world.strong._stats(n, "sniper")
	var wall = L._sbox(Vector3(2, 64, -10), Vector3(8, 12, 0.2), null)
	for i in 5: await physics_frame
	n._spot(p, 0.0, false)
	for i in 30: await physics_frame
	check(hud.sniper_alerts.is_empty(), "report through cover")
	wall.position.x = 25
	for i in 24:
		await process_frame
		if not hud.sniper_alerts.is_empty(): break
	if hud.sniper_alerts.is_empty():
		failures.append("missing visual sighting")
	else:
		for i in 2: await process_frame
		var cue = hud.sniper_alerts[0]
		check(cue.glint and cue.source.distance_to(n._eyes()) < 0.1, "visible flash on guard")
		check(hud._bearing(cue.source).x > 0 and hud._bearing(cue.source).y < 0, "front right")
		L.cam.rotation.y = PI
		for i in 2: await process_frame
		check(not cue.glint and hud._bearing(cue.source).y > 0, "behind camera")
		L.cam.rotation.y = 0
		wall.position.x = 2
		for i in 3: await process_frame
		check(not cue.glint, "cover hides glint")
		wall.position.x = 25
		for i in 14: await process_frame
		check(not cue.glint and hud.sniper_alerts.size() == 1, "flash fades before marker")
		check(L.ai_shots.enemy == 0, "reaction window")
		for i in 80: await process_frame
		check(hud.sniper_alerts.is_empty() and L.ai_shots.enemy > 0, "no repeat under sustained contact")
		wall.position.x = 2
		for i in 95: await physics_frame
		wall.position.x = 25
		for i in 22: await physics_frame
		check(hud.sniper_alerts.size() == 1, "reacquired after cover")
	print("Sniper cue checks. Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
