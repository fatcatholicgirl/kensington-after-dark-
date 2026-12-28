## godot --headless --fixed-fps 60 -s tools/check_raid_combat.gd -- --mode=open --god --savedir=combat_checks
## Add --full to check every interior instead of the ten row houses and one of each mission type.
## Optional --jobs and --shops restrict the run to the four special jobs or the service bays.
## --live spawns every guard, checks real floor collision and advances the wave timers
## directly. Omit it to watch the first attacker physically enter each building.
extends SceneTree

var main
var level
var world
var player
var failures := []
var live := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=combat_checks" in args and "--god" in args):
		printerr("Use -- --mode=open --god --savedir=combat_checks")
		quit(2)
		return
	live = "--live" in args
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
	check_mission_roster()
	await check_cover()
	player.set_process(false)
	world.R_LOAD = 2000
	world.R_DROP = 3000
	world._stream(true)
	for s in world.strong.list: world.strong.st[s.id].props = world.strong._props(s)
	await physics_frame
	await physics_frame
	for s in world.strong.list:
		await check_roof(s)
		world.strong._unman(s.id)
	var cases: Array = world.raids.by_id.keys()
	var types := {}
	for m in world.missions.list:
		if m.type in world.missions.INDOOR and ("--full" in args or not types.has(m.type)):
			types[m.type] = true
			cases.append(m.id)
	if "--jobs" in args:
		cases = cases.filter(func(id): return world.missions.has(id) and world.missions.by_id[id].type in preload("res://scripts/game/raid_job.gd").KINDS)
	if "--shops" in args:
		cases = cases.filter(func(id): return world.missions.has(id) and world.missions.by_id[id].type == "chop_shop")
	for id in cases:
		var prior := failures.size()
		await check_house(id)
		if failures.size() != prior: print("HOUSE CHECK ", failures.slice(prior))
	check_career(cases.size())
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

func check_roof(s) -> void:
	var sh = world.strong
	var idx: Array = []
	for i in s.guards.size():
		if s.guards[i][0] == "sniper": idx.append(i)
	if idx.size() != 2:
		failures.append("roof %s expected two snipers, found %d" % [s.id, idx.size()])
	if not s.has("ladder"):
		failures.append("missing ladder " + s.id)
		return
	if sh.st[s.id].vis == null: sh.st[s.id].vis = sh._show(s)
	if sh.st[s.id].vis.get_node_or_null("RoofLadder") == null:
		failures.append("invisible ladder " + s.id)
	player.global_position = Vector3(s.ladder.x, 0, s.ladder.z)
	sh._use_ladder(s, true)
	if absf(player.global_position.y - s.ladder.y) > 0.85:
		failures.append("ladder ascent " + s.id)
	sh._use_ladder(s, false)
	if player.global_position.y > 1.6:
		failures.append("ladder descent " + s.id)
	for i in idx:
		await _kill_sniper(s, i)

func _kill_sniper(s, i: int) -> void:
	var sh = world.strong
	var q: Array = s.guards[i]
	var before: int = sh.st[s.id].guards.size()
	sh._spawn_one(s.id, i)
	if sh.st[s.id].guards.size() == before:
		failures.append("sniper spawn %s guard %d" % [s.id, i])
		return
	var npc = sh.st[s.id].guards[-1]
	await physics_frame
	npc._update_hitboxes()
	# Exercise sleeping crews as well as active ones.
	if int(s.id.right(3)) % 2 == 0:
		npc.process_mode = Node.PROCESS_MODE_DISABLED
		await physics_frame
	var goal: Vector3 = npc.body_box.global_position + Vector3.UP * 0.22
	var front := Vector3(sin(q[4]), 0, cos(q[4]))
	# Narrow streets can expose a guard only from along the block. Probe
	# the full street-facing arc at the same 6–24 m range. Cast from above
	# the rooftops to exclude ground inside closed city shells.
	for d in [8, 12, 16, 20, 24, 6]:
		for angle in range(-80, 81, 10):
			var offset := front.rotated(Vector3.UP, deg_to_rad(angle))
			var ground: Vector3 = npc.global_position * Vector3(1, 0, 1) + offset * d
			if not Geometry2D.is_point_in_polygon(Vector2(ground.x, ground.z), world.blocks.bounds): continue
			var floor_hit = player._ray(ground + Vector3.UP * 32, ground - Vector3.UP, 1)
			if not floor_hit or floor_hit.position.y > 0.8 or floor_hit.normal.y < 0.85: continue
			var feet: Vector3 = player._climb_landing([floor_hit.position])
			if feet == Vector3.INF: continue
			player.global_position = feet
			var eye: Vector3 = player.global_position + Vector3.UP * 1.64
			var shoulder := (goal - eye).cross(Vector3.UP).normalized() * 0.74
			var dir := (goal - eye - shoulder).normalized()
			player.cam.global_position = eye + shoulder - dir * 2.05
			if player._ray(eye, player.cam.global_position, 1): continue
			var trace = player._shot_trace(dir, dir)
			if trace.blocked or not trace.hit or trace.hit.collider != npc.body_box: continue
			for _hit in 8:
				player._apply_hit(trace.hit, trace.direction, player.gun().d)
				if npc.dead: return
	failures.append("street shot %s guard %d" % [s.id, i])

func check_house(id: String) -> void:
	var provider = world.prov(id)
	provider.park(id)
	if not live: provider.state[id].dead = range(provider.crew_left(id))
	var hunt: bool = world.missions.has(id) and provider.by_id[id].type == "hvt"
	if hunt: provider.state[id].dead.erase(0)
	main.enter_raid(id, "KICK")
	var raid = level.raid
	await physics_frame
	await physics_frame
	raid._enter("KICK")
	raid.open_door(raid.door_by.front, Vector3.ZERO, 6.0)
	player.global_position = raid.G(raid.stash_pos)
	if raid.mtype == "players_club": check_club(raid)
	if hunt:
		raid.use(player.global_position)
		if raid.secured or not raid.hvt: failures.append("premature target " + id)
		else: raid.hvt.take_damage(5000, Vector3.FORWARD, true, player)
	if live:
		if not raid.hvt: failures.append("missing boss " + id)
		for guard in raid.guards:
			if not guard.dead: guard.take_damage(5000, Vector3.FORWARD, true, player)
		for room in raid.room_floor:
			if raid._room_path("street", room).is_empty(): failures.append("no route " + id + " " + room)
		if raid.job:
			for p in raid.job.sites:
				var v: Vector3 = raid.G(p)
				var floor_hit = player._ray(v + Vector3.UP * 0.24, v - Vector3.UP * 0.5, 1)
				if not floor_hit: failures.append("missing floor " + id + " " + str(p))
	if raid.mtype == "players_club":
		raid.use(player.global_position)
		if not raid.secured: failures.append("club ledger")
	elif raid.job:
		check_job(raid, id)
	var before: int = raid.guards.size()
	var dead: Array = raid.dead_idx()
	if not raid.job: raid.use(player.global_position)
	raid._check_done()
	if not raid.extracting or provider.is_cleared(id):
		failures.append("trigger " + id)
		main.exit_raid({"id": id, "cleared": false})
		await physics_frame
		return
	# Exercise the actual floor and landing queries on both ends of the hatch.
	player.global_position = raid.G(raid.stash_pos)
	raid._use_roof()
	if not raid.on_roof(raid.lp(player)): failures.append("ascent " + id)
	else:
		raid._use_roof()
		if raid.on_roof(raid.lp(player)): failures.append("descent " + id)
	if raid.mtype == "defend":
		player.global_position = raid.G(Vector3(-1.6, 0, 4))
		raid.job.hold(20.0)
		if raid.job.remaining != 15.0 or raid.job.can_leave(): failures.append("unattended post " + id)
		player.global_position = raid.G(raid.stash_pos)
		raid.job.hold(14.5)
		if raid.job.can_leave(): failures.append("premature hold " + id)
		raid.job.hold(.6)
		if not raid.job.can_leave(): failures.append("hold " + id)
	var entered := false
	for t in (0 if live else 900):
		await physics_frame
		raid.tick(1.0 / 60.0)
		if raid.wave_index > 0 and raid.guards.size() > before and raid.lp(raid.guards[before]).z < 0.0: entered = true
		if entered: break
	var spins := 0
	while raid.extracting and raid.wave_index < raid.counter_total and spins < 90:
		raid._counter_tick(0.7)
		spins += 1
	if (not live and not entered) or raid.guards.size() != before + raid.counter_total: failures.append("wave " + id)
	if raid.wave_index: raid.guards[-1].take_damage(300.0, Vector3.FORWARD, false, player)
	if live: check_window(raid, id)
	if raid.dead_idx() != dead or not raid.extracting or provider.is_cleared(id): failures.append("persistence " + id)
	player.global_position = raid.G(Vector3(-1.6, 0, 4))
	player.dead = true
	raid._counter_tick(0.8)
	if provider.is_cleared(id): failures.append("down " + id)
	player.dead = false
	raid._counter_tick(0.8)
	if level.raid or not provider.is_cleared(id) or level.npcs.size() != level.squad.size(): failures.append("exit " + id)
	await physics_frame

func check_window(raid, id: String) -> void:
	var pane = raid.firing_window
	if raid.mtype == "players_club":
		if pane.panel: failures.append("unexpected club window")
		return
	if not pane.panel:
		failures.append("missing window " + id)
		return
	var centre := Vector3(pane.x, 1.5, 0)
	var out: Vector3 = raid.G(centre + Vector3.BACK * 0.45)
	var inside: Vector3 = raid.G(centre + Vector3.FORWARD * 0.3)
	if not player._ray(out, inside, 1): failures.append("missing boards " + id)
	pane.open(raid)
	if player._ray(out, inside, 1) or player._ray(inside, out, 1):
		failures.append("blocked firing lane " + id)
	for shift in [Vector3.DOWN * 0.43, Vector3.UP * 0.77, Vector3.LEFT * 0.56, Vector3.RIGHT * 0.56]:
		var offset: Vector3 = raid.GD(shift)
		if not player._ray(out + offset, inside + offset, 1): failures.append("gap by window " + id)
	if not raid.pack_state().window or not world.cut.has("window"):
		failures.append("missing window state " + id)

func check_club(raid) -> void:
	var job = raid.job
	for i in 4:
		if job.stage != i or job.left != ([6,5,3,3][i] if live else 0):
			failures.append("club crew stage " + str(i))
		raid.use(raid.G(raid.stash_pos))
		if raid.secured and (live or i < 3): failures.append("club premature ledger")
		for gate in ["vip","security","office"].slice(i):
			if live:
				raid.kick_door(raid.door_by[gate],player.global_position)
				if raid.door_by[gate].open: failures.append("club bypass " + gate)
		if live and i == 3:
			if not raid.hvt:
				failures.append("no King")
				return
			raid.hvt.take_damage(195,Vector3.FORWARD,true,player)
			job.tick(.1)
			if not job.moved or job.boss_health > .5: failures.append("King second phase")
			raid.hvt.take_damage(500,Vector3.FORWARD,true,player)
			raid.use(raid.G(raid.stash_pos))
			if raid.secured: failures.append("club skipped bodyguards")
		for guard in raid.guards:
			if not guard.dead: guard.take_damage(5000,Vector3.FORWARD,true,player)
		if i < 3:
			var gate = raid.door_by[["vip","security","office"][i]]
			if gate.locked: failures.append("club still locked " + gate.name)
			var state = raid.pack_state()
			job.left = 99
			raid.apply_state(state)
			if job.left or gate.locked: failures.append("club sync " + gate.name)
			raid.use(raid.door_center(gate))
	if raid.dead_idx().size() != 17: failures.append("club saved roster")

func check_job(raid, id: String) -> void:
	var job = raid.job
	var expected: int = {"intel": 3, "sabotage": 2}.get(raid.mtype, 1)
	if job.sites.size() != expected: failures.append("site count " + id)
	if expected > 1:
		raid.use(raid.G(raid.stash_pos))
		if raid.secured or job.stage != 0: failures.append("bypassed " + id)
	if raid.mtype == "sabotage":
		raid.use(raid.G(job.target()))
		job.tick(36)
		if job.stage != 0 or not job.props[0].visible: failures.append("bypass reset " + id)
	for i in expected:
		player.global_position = raid.G(job.target())
		if job.prompt(raid.lp(player)).is_empty(): failures.append("prompt " + id)
		raid.use(player.global_position)
		if job.stage != i + 1 or raid.secured != (i == expected - 1): failures.append("stage " + id)
		var snapshot = raid.pack_state()
		job.stage = 99
		raid.apply_state(snapshot)
		if job.stage != i + 1: failures.append("snapshot " + id)

func check_mission_roster() -> void:
	var ms = world.missions
	for retired in ["hostage", "escort"]:
		if ms.D.types.has(retired) or retired in ms.LIVE or retired in ms.INDOOR:
			failures.append("retired mission type " + retired)
	for block in ms.by_block.values():
		for m in block:
			# Red doors use the block ID for play and persistence.
			var id: String = m.block if m.type == "rowhouse" else m.id
			if not ms.D.types.has(m.type) or (m.live and not world.prov(id).has(id)):
				failures.append("unavailable mission " + m.id)
	# Entries from earlier saves are keyed by location. Keep clears and partial
	# progress when a different objective takes over the same address.
	var saved: Dictionary = ms.to_save()
	ms.from_save({"v":1, "state":{
		"K-011-C":{"done":true}, "K-014-B":{"done":true}, "K-012-C":{"done":true},
		"K-019-A":{"dead":[0,2], "fails":1}}})
	if not ms.is_cleared("K-011-C") or not ms.is_cleared("K-014-B") or world.career.jobs != 3 or world.career.rank != 1:
		failures.append("previous clears and rank")
	if ms.is_cleared("K-019-A") or ms.state["K-019-A"].dead != [0,2] or ms.state["K-019-A"].fails != 1:
		failures.append("previous partial mission")
	ms.from_save(saved)

func check_career(count: int) -> void:
	var career = world.career
	if career.jobs != count: failures.append("job count " + str(career.jobs))
	var ms = world.missions
	var prior := int(career.rank)
	var saved: Dictionary = ms.to_save()
	var raid_save: Dictionary = world.raids.to_save().duplicate(true)
	world.raids.from_save(raid_save)
	ms.from_save(saved)
	if career.jobs != count or career.rank != prior: failures.append("restore")
	var id: String = ms.list[0].id
	for m in ms.list:
		if not ms.is_cleared(m.id):
			id = m.id
			break
	player.guns[0].reserve = 0
	ms.complete(id)
	if player.guns[0].reserve == 0: failures.append("missing payout")
	player.guns[0].reserve = 0
	ms.complete(id)
	ms.from_save(ms.to_save(), true)
	if player.guns[0].reserve != 0 or career.jobs != count+1: failures.append("duplicate payout")
	for m in ms.list: ms.state[m.id].done = true
	for r in world.raids.list: world.raids.state[r.id].cleared = true
	career.sync(world)
	if career.jobs != 207 or career.rank != 7 or career.recovery_delay() >= 5.0 or not "MAX" in career.status():
		failures.append("max rank " + career.status())
	ms.state["K-013-D"].done = false
	career.sync(world)
	ms.complete("K-013-D")
	if career.jobs != 207 or "207 JOBS" not in career.reward: failures.append("post-Legend reward")
