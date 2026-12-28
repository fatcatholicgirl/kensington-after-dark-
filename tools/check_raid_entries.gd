## godot --headless --fixed-fps 60 -s tools/check_raid_entries.gd -- --mode=open --god --savedir=entry_checks
## Add --full to test every alternate entrance in the open-world map.
extends SceneTree

var main
var level
var world
var player
var failures := []
var count := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=entry_checks" in args and "--god" in args):
		quit(2)
		return
	main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	level = main.level
	world = level.world
	player = level.player
	level.set_process(false)
	level.audio.muted = true
	player.set_physics_process(false)
	player.set_process(false)
	player.collision_mask = 1
	for mate in level.squad: mate.set_physics_process(false)
	world.R_LOAD = 2000
	world.R_DROP = 3000
	world._stream(true)
	await physics_frame
	await physics_frame
	var ids: Array = ["K-071-B", "K-065-D", "K-045", "K-063", "K-001-B", "K-003-C", "K-057-B"]
	if "--full" in args:
		ids = world.raids.by_id.keys()
		for m in world.missions.list:
			if m.type in world.missions.INDOOR: ids.append(m.id)
	for id in ids:
		for entry in world.missions.entries_of(id):
			if entry != "front": await check_entry(id, entry)
	for id in ["K-071-B", "K-063"]:
		await check_flank(id)
	await check_club_walk()
	await check_window_fire()
	print("Checked %d alternate entrances, two retakes, Players Club and street fire. Failures %s" % [count, failures])
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func check_window_fire() -> void:
	var id := "K-004"
	var provider = world.prov(id)
	provider.park(id)
	provider.state[id].dead = range(provider.crew_left(id))
	world.missions.entry_sel[id] = "front"
	main.enter_raid(id, "KICK")
	var r = level.raid
	r._enter("KICK")
	r.secured = true
	r._check_done()
	var w = r.firing_window
	var gunner
	for i in 4:
		r._counter_tick(3.0)
		if r.guards.is_empty(): continue
		var g = r.guards[-1]
		g.set_physics_process(false)
		if g.window_until > 0: gunner = g
	if not gunner or not w.panel:
		failures.append("no street gunner")
	else:
		var muzzle: Vector3 = r.G(Vector3(w.x, 1.4, 3.0))
		var aim: Vector3 = r.G(Vector3(w.x, 1.4, 0))
		player.global_position = r.G(Vector3(w.x, 0.01, -1.2))
		gunner.global_position = muzzle - Vector3.UP * 1.4
		level.tokens.clear()
		await physics_frame
		await physics_frame
		var before: float = level.dmg_taken
		if not w.fire(r, gunner, muzzle, aim) or not w.opened or level.dmg_taken != before:
			failures.append("first round should only break boards")
		gunner.clock += 1.0
		w.fire(r, gunner, muzzle, aim)
		if level.dmg_taken <= before: failures.append("exposed defender")
		before = level.dmg_taken
		gunner.clock += 1.0
		w.fire(r, gunner, muzzle - Vector3.UP * 0.35, aim - Vector3.UP * 0.35)
		if level.dmg_taken != before: failures.append("shot passed through sill")
		var friend = r.guards[0] if r.guards[0] != gunner else r.guards[1]
		friend.global_position = (muzzle + aim) * 0.5 - Vector3.UP * 1.4
		await physics_frame
		var ammo: int = gunner.gun.ammo
		gunner.clock += 1.0
		w.fire(r, gunner, muzzle, aim)
		if gunner.gun.ammo != ammo or level.dmg_taken != before: failures.append("fired through teammate")
		gunner.window_bursts = 2
		gunner.burst_left = 0
		if w.suppress(r, gunner): failures.append("gunner never leaves window")
	main.exit_raid({"id":id, "cleared":false})
	await physics_frame

func check_entry(id: String, entry: String) -> void:
	count += 1
	var provider = world.prov(id)
	provider.park(id)
	player.velocity = Vector3.ZERO
	player.acc_s = Vector3.ZERO
	provider.state[id].dead = []
	provider.state[id].dead = range(provider.crew_left(id))
	world.missions.entry_sel[id] = entry
	var how := "KICK" if count % 2 else "BREACH"
	main.enter_raid(id, how)
	var raid = level.raid
	var label := id + " " + entry
	var door: String = "back0" if entry == "back" else entry
	var room := "fire_landing" if entry == "fire" else "yard"
	if raid.edoor != door or raid.room_of(raid.lp(player)) != room: failures.append(label + " stack")
	await physics_frame
	await physics_frame
	raid._world_tick(0.2)
	if how == "BREACH":
		if raid.breach_stage != 1: failures.append(label + " charge")
		raid.tick(raid.CHARGE_FUSE - 0.1)
		if raid.door_by[door].open: failures.append(label + " premature breach")
		raid.tick(0.2)
	else: raid.tick(.2)
	# Advance beyond the slow-motion breach before timing the walk.
	raid.tick(.65)
	await physics_frame
	await physics_frame
	var d = raid.door_by[door]
	if not d.open or raid.door_by.front.open or raid.phase != 2: failures.append(label + " breach")
	var c: Vector3 = raid._dc(d)
	# Walk from the stack into the room, then turn and come back out.
	for direction in [1.0, -1.0]:
		player.velocity = Vector3.ZERO
		player.acc_s = Vector3.ZERO
		player.input_enabled = true
		var heading: Vector3 = raid.GD(Vector3(0, 0, direction))
		player.yaw = atan2(-heading.x, -heading.z)
		Input.action_press("fwd")
		for i in 72:
			player._physics_process_x(1.0 / 60.0)
			if (raid.lp(player).z - c.z) * direction > .8: break
		Input.action_release("fwd")
		if (raid.lp(player).z - c.z) * direction <= .8 or absf(raid.lp(player).y - c.y) > .4:
			failures.append(label + (" blocked in" if direction > 0 else " blocked out"))
			print("BLOCKED ", label, " ", direction, " ", raid.lp(player))
			break
	if entry == "fire":
		player.global_position = raid.G(raid.ladder + Vector3.UP * 3.04)
		raid._use_ladder()
		if raid.room_of(raid.lp(player)) != "yard": failures.append(label + " down")
		raid._use_ladder()
		if raid.room_of(raid.lp(player)) != "fire_landing": failures.append(label + " up")
	if raid._out(raid.lp(player)): failures.append(label + " false extraction")
	main.exit_raid({"id": id, "cleared": false})
	await physics_frame

# Re-enter after two cleared floors. Walk both staircases and return to
# the street using the player controller, with no jumps or teleporting.
func check_club_walk() -> void:
	var ms = world.missions
	var id := "K-013-D"
	ms.state[id].dead = range(13)
	ms.from_save(ms.to_save())
	ms.entry_sel[id] = "front"
	ms.park(id)
	player.input_enabled = true
	player.velocity = Vector3.ZERO
	ms.tick(.6,player.global_position)
	if ms.near != id: failures.append("club marquee")
	main.enter_raid(id,"KICK")
	var raid = level.raid
	await physics_frame
	await physics_frame
	raid.tick(.2)
	raid.tick(.8)
	await physics_frame
	await physics_frame
	for pair in [[Vector3(4.5,0,-13.5),Vector3(8,0,-3.2)],
			[Vector3(-1.2,0,-6),Vector3(3,0,-18)],
			[Vector3(5,3,-7),Vector3(.5,3,-14)]]:
		var step: Vector3 = raid._nav_step(self,pair[0],pair[1])
		if abs(step.x - pair[0].x) > 1.0: failures.append("club aisle from %s" % pair[0])
	var route := [Vector3(-1.6,0,-2), Vector3(8,0,-2), Vector3(8,0,-3.2),
		Vector3(8,3,-14), Vector3(.1,3,-14), Vector3(.1,3,-2), Vector3(-3,3,-2),
		Vector3(-3,3,-3.2), Vector3(-3,6,-14), Vector3(2.8,6,-14), Vector3(2.8,6,-10.8),
		Vector3(2.8,6,-5), Vector3(4.1,6,-4.2)]
	for i in route.size():
		if not _walk_to(raid,route[i]): break
		if i in [2,7,10]:
			if i == 10:
				if raid.job.left != 1: failures.append("club partial crew")
				for n in raid.guards: n.take_damage(5000,Vector3.FORWARD,true,player)
			raid.use(player.global_position)
			for n in raid.guards: n.set_physics_process(false)
			raid.tick(.8)
			await physics_frame
			await physics_frame
	if raid.job.stage != 3 or not raid.hvt or raid.job.left != 3:
		failures.append("club office on retry")
	else:
		world.save_game()
		var saved = JSON.parse_string(FileAccess.get_file_as_string(world.SAVE))
		var outside: Vector3 = raid.LP(raid._v(saved.player))
		if saved.missions.state[id].dead.size() != 14 or outside.distance_to(Vector3(-1.6,.1,2.2)) > .05:
			failures.append("club save upstairs")
		player.dead = true
		level.finished = true
		raid._inworld_tick(1.0)
		player.dead = false
		level.finished = false
		if not level.raid:
			failures.append("club closed before restart")
			return
		for n in raid.guards:
			if not n.dead: n.take_damage(5000,Vector3.FORWARD,true,player)
		raid.use(player.global_position)
		if not raid.extracting: failures.append("club ledger on retry")
		route.reverse()
		route.append(Vector3(-1.6,0,3.5))
		for goal in route:
			if not _walk_to(raid,goal): break
		if not raid._out(raid.lp(player)): failures.append("club extraction route")
	main.exit_raid({"id":id,"cleared":false})
	await physics_frame

func _walk_to(raid, goal: Vector3) -> bool:
	player.velocity = Vector3.ZERO
	player.acc_s = Vector3.ZERO
	Input.action_press("fwd")
	# Allow the full staircase at indoor walking speed, including the
	# equipped weapon's movement penalty and acceleration from rest.
	var speed: float = player.RAID_WALK * player.gun().d.move_mult
	var distance: float = player.global_position.distance_to(raid.G(goal))
	for step in ceili(60.0 * (distance / speed + 1.5)):
		var heading: Vector3 = raid.G(goal) - player.global_position
		if heading.length() < .2:
			Input.action_release("fwd")
			return true
		player.yaw = atan2(-heading.x,-heading.z)
		player._physics_process_x(1.0 / 60.0)
	Input.action_release("fwd")
	failures.append("club blocked at %s toward %s" % [raid.lp(player),goal])
	return false

# Hold at the front. Removing both street rushers must cause a double
# flank on wave two, and the flankers must physically cross the thresholds.
func check_flank(id: String) -> void:
	var provider = world.prov(id)
	provider.park(id)
	provider.state[id].dead = []
	provider.state[id].dead = range(provider.crew_left(id))
	world.missions.entry_sel[id] = "front"
	main.enter_raid(id, "KICK")
	var raid = level.raid
	player.global_position = raid.G(Vector3(-1.6, 0.03, -3.5))
	raid._enter("KICK")
	raid.open_door(raid.door_by.front, Vector3.ZERO, 6.0)
	raid.secured = true
	raid._check_done()
	var crossed := {}
	var losses := 0
	# Include the longer setup and the maximum regroup interval, then
	# allow up to ten seconds for the second wave to breach the rear.
	var budget := ceili((raid.RETAKE.PREP_SECONDS + 3.2 + raid.RETAKE.REGROUP_MAX + 10.0) * 60)
	for i in budget:
		await physics_frame
		raid.tick(1.0 / 60.0)
		for j in mini(raid.guards.size(), 8):
			var n = raid.guards[j]
			if n.retake_entry == "front" and j < 4 and not n.dead:
				n.take_damage(5000, Vector3.FORWARD, true, player)
				losses += 1
			if n.retake_entry in ["back0", "fire"] and raid.room_of(raid.lp(n)) not in raid.OUTSIDE:
				crossed[j] = n.retake_entry
		if crossed.size() >= 3: break
	if losses != 2 or crossed.size() != 3: failures.append(id + " flanks " + str(crossed))
	if raid.ROOMS.has("fire_landing") and "fire" not in crossed.values(): failures.append(id + " upstairs")
	main.exit_raid({"id":id, "cleared":false})
	await physics_frame
