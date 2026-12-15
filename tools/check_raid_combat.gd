## godot --headless --fixed-fps 60 -s tools/check_raid_combat.gd -- --mode=open --god --savedir=combat_checks
## Add --full to check every interior instead of the ten row houses and one of each mission type.
extends SceneTree

var main
var level
var world
var player
var failures := []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=combat_checks" in args and "--god" in args):
		printerr("Use -- --mode=open --god --savedir=combat_checks")
		quit(2)
		return
	main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	level = main.level
	world = level.world
	player = level.player
	# Drive only the encounters under test. Keep physics enabled on the map.
	level.set_process(false)
	level.audio.muted = true
	for sound in level.audio.get_children(): sound.stop()
	player.set_physics_process(false)
	for mate in level.squad:
		mate.set_physics_process(false)
		mate.global_position = Vector3(-100, -100, -100)
	await check_cover()
	player.set_process(false)
	world.R_LOAD = 2000
	world.R_DROP = 3000
	world._stream(true)
	for s in world.strong.list: world.strong.st[s.id].props = world.strong._props(s)
	await physics_frame
	await physics_frame
	for s in world.strong.list:
		if not await check_roof(s): failures.append("roof " + s.id)
		world.strong._unman(s.id)
	var cases: Array = world.raids.by_id.keys()
	var types := {}
	for m in world.missions.list:
		if m.type in world.missions.INDOOR and ("--full" in args or not types.has(m.type)):
			types[m.type] = true
			cases.append(m.id)
	for id in cases: await check_house(id)
	print("Checked cover, %d roofs and %d interiors. Failures %s" % [world.strong.list.size(), cases.size(), failures])
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func check_cover() -> void:
	# Above the map, move a wall across the body ray, then the camera ray, then clear.
	player.global_position = Vector3(0, 40, 0)
	player.yaw = 0
	player.pitch = 0
	player.reset_physics_interpolation()
	var wall = level._sbox(Vector3(0, 41, -1.25), Vector3(0.6, 2, 0.1), null)
	var back = level._sbox(Vector3(0, 41, -15), Vector3(6, 3, 0.2), null)
	for x in [0.0, 0.55, 3.0]:
		wall.position.x = x
		for i in 4: await process_frame
		var tr = player._shot_trace(Vector3.FORWARD, Vector3.FORWARD)
		if player.shot_blocked != (x < 3) or not tr.hit or (tr.hit.collider.get_parent() == wall) != player.shot_blocked:
			failures.append("cover at x=%s" % x)
	wall.queue_free()
	back.queue_free()

func check_roof(s) -> bool:
	var sh = world.strong
	var idx: Array = []
	for i in s.guards.size():
		if s.guards[i][0] == "sniper": idx.append(i)
	if idx.size() != 2 or not s.has("ladder"): return false
	if sh.st[s.id].vis == null: sh.st[s.id].vis = sh._show(s)
	if sh.st[s.id].vis.get_node_or_null("RoofLadder") == null: return false
	for i in idx:
		if not await _kill_sniper(s, i): return false
	return true

func _kill_sniper(s, i: int) -> bool:
	var sh = world.strong
	var q: Array = s.guards[i]
	var before: int = sh.st[s.id].guards.size()
	sh._spawn_one(s.id, i)
	if sh.st[s.id].guards.size() == before: return false
	var npc = sh.st[s.id].guards[-1]
	await physics_frame
	npc._update_hitboxes()
	# Exercise sleeping crews as well as active ones.
	if int(s.id.right(3)) % 2 == 0:
		npc.process_mode = Node.PROCESS_MODE_DISABLED
		await physics_frame
	var goal: Vector3 = npc.body_box.global_position + Vector3.UP * 0.22
	var front := Vector3(sin(q[4]), 0, cos(q[4]))
	var side := Vector3(front.z, 0, -front.x)
	for d in [8, 12, 16, 20, 24, 6]:
		for dx in [0, 2, -2, 4, -4]:
			var ground: Vector3 = npc.global_position * Vector3(1, 0, 1) + front * d + side * dx
			var floor_hit = player._ray(ground + Vector3.UP * 2.2, ground - Vector3.UP, 1)
			if not floor_hit or floor_hit.position.y > 0.8 or floor_hit.normal.y < 0.85: continue
			player.global_position = floor_hit.position + Vector3.UP * 0.02
			var eye: Vector3 = player.global_position + Vector3.UP * 1.64
			var shoulder := (goal - eye).cross(Vector3.UP).normalized() * 0.74
			var dir := (goal - eye - shoulder).normalized()
			player.cam.global_position = eye + shoulder - dir * 2.05
			if player._ray(eye, player.cam.global_position, 1): continue
			var trace = player._shot_trace(dir, dir)
			if trace.blocked or not trace.hit or trace.hit.collider != npc.body_box: continue
			for _hit in 8:
				player._apply_hit(trace.hit, trace.direction, player.gun().d)
				if npc.dead: return true
	return false

func check_house(id: String) -> void:
	var provider = world.prov(id)
	provider.park(id)
	# Start with a cleared interior crew so this exercises just the departure.
	provider.state[id].dead = range(provider.crew_left(id))
	main.enter_raid(id, "KICK")
	var raid = level.raid
	await physics_frame
	await physics_frame
	raid._enter("KICK")
	raid.open_door(raid.door_by.front, Vector3.ZERO, 6.0)
	player.global_position = raid.G(raid.stash_pos)
	var before: int = raid.guards.size()
	var dead: Array = raid.dead_idx()
	raid.use(player.global_position)
	raid._check_done()
	if not raid.extracting or provider.is_cleared(id):
		failures.append("trigger " + id)
		main.exit_raid({"id": id, "cleared": false})
		await physics_frame
		return
	var entered := false
	for t in 900:
		await physics_frame
		raid.tick(1.0 / 60.0)
		if raid.wave_index > 0 and raid.guards.size() > before and raid.lp(raid.guards[before]).z < 0.0: entered = true
		if entered: break
	var spins := 0
	while raid.extracting and raid.wave_index < raid.counter_total and spins < 90:
		raid._counter_tick(0.7)
		spins += 1
	if not entered or raid.guards.size() != before + raid.counter_total: failures.append("wave " + id)
	if raid.wave_index: raid.guards[-1].take_damage(300.0, Vector3.FORWARD, false, player)
	if raid.dead_idx() != dead or not raid.extracting or provider.is_cleared(id): failures.append("persistence " + id)
	player.global_position = raid.G(Vector3(-1.6, 0, 4))
	player.dead = true
	raid._counter_tick(0.8)
	if provider.is_cleared(id): failures.append("down " + id)
	player.dead = false
	raid._counter_tick(0.8)
	if level.raid or not provider.is_cleared(id) or level.npcs.size() != level.squad.size(): failures.append("exit " + id)
	await physics_frame
