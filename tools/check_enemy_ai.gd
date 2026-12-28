## godot --headless --fixed-fps 60 -s tools/check_enemy_ai.gd -- --mode=open --savedir=ai_checks
extends SceneTree

var failures := []
var checks := 0
var level
var player

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func guard(arch: String, pos: Vector3):
	var n = level.spawn_npc("hst_enforcer", "mp5", "enemy", arch, pos, PI)
	n.set_physics_process(false)
	n.state = n.S.COMBAT
	n.target = player
	n.last_seen = player.global_position
	n.seen_t = n.clock
	n._last_vis = n.clock
	n._target_visible_cached = true
	return n

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=ai_checks" in args):
		quit(2)
		return
	seed(22)
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	level = main.level
	player = level.player
	level.set_process(false)
	level.god = true
	level.audio.muted = true
	for sound in level.audio.get_children(): sound.stop()
	player.set_physics_process(false)
	for n in level.npcs: n.set_physics_process(false)
	# An isolated test floor with real colliders, away from the city and patrols.
	level._sbox(Vector3(0, 59.9, 0), Vector3(40, 0.2, 40), null)
	level.cover_list.clear()
	await test_cover()
	await test_pair()
	test_retake()
	await test_flash()
	print("Enemy AI checks ", checks, ". Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func test_cover() -> void:
	player.global_position = Vector3(0, 60, -9)
	var n = guard("rifleman", Vector3(0, 60, 0))
	for x in [0, -8]:
		var center := Vector3(x, 60, -2)
		var size := Vector3(3, 1.1 if x == 0 else 2.0, 0.5)
		level._sbox(center + Vector3.UP * size.y * 0.5, size, null)
		level.add_cover(center, size, true, 4)
	await physics_frame
	await physics_frame
	level.ai_cover_q = 0
	var c = n._find_cover(n.global_position, player.global_position, 5, 2, 20)
	check(c != null, "select crouch cover with clear peek")
	var bad = n._find_cover(Vector3(-8, 60, 0), Vector3(-8, 60, -9), 5, 2, 20)
	check(bad == null, "reject blocked standing shot")
	if c == null: return
	n.global_position = c.p
	n._take_cover(c)
	n.cov_mode = 2
	var origin: Vector3 = player.global_position + Vector3.UP * 1.3
	level.notify_shot(player.global_position, 45, player, origin, origin + Vector3.BACK * 2)
	check(n.cov_mode == 2, "shot ended short")
	level.notify_shot(player.global_position, 45, player, origin, origin + Vector3.BACK * 14)
	check(n.cov_mode == 1 and n.actor.crouch_target == 1 and n.hp == 100, "duck on near miss")
	n.cov_t = 0
	n.actor.start_reload(true)
	n._cover_step(0.1, true, 9)
	check(n.cov_mode == 1 and n.actor.blind == 0, "stay hidden while reloading")
	n.actor.cancel_reload()
	n.next_burst = n.clock + 1
	n._cover_step(0.3, true, 9)
	check(n.cov_mode == 1, "hold until ready to fire")
	n.next_burst = n.clock
	n._cover_step(0.1, true, 9)
	check(n.cov_mode == 2, "resume peeking")
	n._release_cover()
	check(n._find_cover(n.global_position, player.global_position, 5, 2, 20) == null, "avoid the exposed position")
	n.state = n.S.IDLE

func test_pair() -> void:
	player.global_position = Vector3(10, 60, -9)
	var lead = guard("rifleman", Vector3(8, 60, 0))
	var wing = guard("rusher", Vector3(10, 60, 0))
	await physics_frame
	level.flank_until = 0
	check(not lead._try_crossfire(player.global_position), "rifle holds while rusher can flank")
	wing._choose_goal()
	check(wing.angle_until > wing.clock and wing.goal.x > 12, "move away from partner into a new lane")
	check(not level.try_flank(), "reserve just one flank")
	wing._target_visible_cached = false
	var report: Vector3 = player.global_position
	player.global_position.x += 3
	check(wing._aim_point() == report, "track last sighting through obstruction")
	player.actor.start_reload(true)
	wing._combat_ai(0.016)
	check(wing.push_t <= 0, "unseen reload cannot trigger a push")
	wing._target_visible_cached = true
	wing._combat_ai(0.016)
	check(wing.push_t > 0, "visible reload triggers push")
	player.actor.cancel_reload()
	wing.push_t = 0.0
	wing.angle_until = 0.0
	var muzzle: Vector3 = wing.gun.muzzle_pos()
	var across: Vector3 = muzzle.lerp(player.global_position + Vector3.UP * 1.25, 0.5)
	lead.global_position = Vector3(across.x, 60, across.z)
	await physics_frame
	wing.next_shot = wing.clock
	wing.next_burst = wing.clock
	var ammo: int = wing.gun.ammo
	wing._combat_fire(0.016)
	check(wing.gun.ammo == ammo and wing.blocked_until > wing.clock, "hold fire for a crossing friend")
	check(not lead.take_damage(52, Vector3.BACK, false, player) and lead.hp == 48, "normal damage on first hit")
	check(lead.take_damage(52, Vector3.BACK, false, player), "normal damage on second hit")
	check(wing.danger_until > wing.clock and wing.danger_pos.is_equal_approx(lead.global_position), "witness avoids a casualty site")
	await physics_frame
	wing.next_shot = wing.clock
	wing._combat_fire(0.016)
	check(wing.gun.ammo == ammo - 1, "fire when lane clears")
	# Walls on either side leave no safe lateral path, even with clear endpoints.
	for x in [9, 11]: level._sbox(Vector3(x, 61, 0), Vector3(0.25, 2, 6), null)
	await physics_frame
	check(wing._angle_goal(report, wing.global_position) == Vector3.INF, "reject flank through a wall")
	wing.next_shot = wing.clock
	wing.next_burst = wing.clock
	wing._combat_fire(0.016)
	check(wing.gun.ammo == ammo - 1, "do not waste rounds on a wall")

class TestHouse:
	var inworld := true
	var entry_clock := 0.0
	var ROOMS := {"fire_landing": []}
	var door_by := {"back0": {}, "fire": {}}
	func rear_entry(): return "back0"

func test_retake() -> void:
	var plan = preload("res://scripts/game/retake.gd").new()
	plan._plan(0.0)
	var late = guard("rusher", Vector3(0, 60, 10))
	var second = guard("rusher", Vector3(0, 60, 11))
	late.entry_goal = Vector3(0, 60, 8)
	second.entry_goal = late.entry_goal
	var pair := [late, second]
	check(not late._yield_at_entry(pair, 0.05) and second._yield_at_entry(pair, 0.05), "give the lead guard room")
	for i in 20: second._yield_at_entry(pair, 0.05)
	check(not second._yield_at_entry(pair, 0.05), "a stalled guard cannot block the wave")
	late.retake_entry = "front"
	late.retake_wave = plan.wave
	second.retake_entry = "back0"
	second.retake_wave = plan.wave
	var house := TestHouse.new()
	check(plan.orders.count("front") == 2 and plan.orders.count("rear") == 2, "open with two pairs")
	check(plan.wait_at_door(house, late, 2.0), "front waits for the flank")
	check(not plan.wait_at_door(house, second, 1.0) and not plan.wait_at_door(house, late, 2.0), "both lanes commit")
	plan.attackers.append(late)
	plan.attackers.append(second)
	plan.next_slot = 2
	check(plan.next_delay() >= 1.5, "stagger the two entry pairs")
	plan.next_slot = plan.WAVE_SIZE
	var delay: float = plan.next_delay()
	check(delay == 8.0 and plan.countdown(delay, 8.0) == 3.5, "active pair delays reinforcements")
	late.dead = true
	check(plan.countdown(3.5, 3.0) == 0.5 and plan.countdown(0.5, 0.5) == 0.0, "time to reposition after breaking the pair")
	delay = plan.next_delay()
	check(plan.countdown(delay, 7.9) > 0.0 and plan.countdown(0.1, 0.2) == 0.0, "minimum rest after a quick clear")
	late.dead = false
	delay = plan.next_delay()
	check(plan.countdown(delay, 13.0) == 0.0, "a stalled pair cannot hold up the raid")
	plan.attackers.erase(second)
	plan._plan(0.0)
	late.dead = true
	plan._plan(7.0)
	check(plan.orders.count("rear") == 3 and plan.orders.count("front") == 1, "reinforce the rear after delayed street losses")
	var rear = guard("rusher", Vector3(0, 60, 12))
	rear.retake_entry = "back0"
	rear.dead = true
	plan.attackers.append(rear)
	plan._plan(14.0)
	check(plan.orders.count("front") == 3 and plan.orders.count("rear") == 1, "keep a flanker while shifting pressure after rear losses")
	check(plan._rear_routes(TestHouse.new()) == ["fire", "back0"], "prefer safer stairs with rear door fallback")
	check(plan.attackers.is_empty() and not plan.losses.has("front"), "count each loss once")
	late.retake_wave = plan.wave
	house.entry_clock = 19.0
	check(not plan.wait_at_door(house, late, 2.0), "blocked partner cannot stall a push")
	house.entry_clock = 15.0
	player.actor.start_reload(true)
	check(not plan.wait_at_door(house, late, 2.0) and plan.forming_until == 0, "exploit a visible reload")
	player.actor.cancel_reload()
	var wiped = preload("res://scripts/game/retake.gd").new()
	wiped._plan(0)
	for lane in ["front", "back0", "front", "back0"]:
		var fallen = guard("rusher", Vector3(-15, 60, -10))
		fallen.dead = true
		fallen.retake_entry = lane
		fallen.killer_team = "player" if lane == "front" else "squad"
		wiped.attackers.append(fallen)
	wiped._plan(7)
	check(wiped.orders.count("rear") == 3, "break a two-door wipe by outflanking the player's position")
	var mate = level.squad[0]
	mate.global_position = Vector3(-12, 60, 11)
	var pos: Vector3 = mate.chest()
	mate._duck_under_fire(pos + Vector3.BACK * 5, pos + Vector3.BACK)
	check(mate.duck_until == 0, "distant fire cannot pin a squadmate")
	mate._duck_under_fire(pos + Vector3.BACK * 5, pos)
	var ready: float = mate.duck_until
	check(ready > mate.clock and mate._squad(0.1)[1] == 0, "squad ducks under covering fire")
	mate.clock = ready + 0.1
	mate._duck_under_fire(pos + Vector3.BACK * 5, pos)
	check(mate.duck_until == ready, "repeated suppression cannot stunlock squad")

class FlashRoom extends Node3D:
	var L
	var coop := false
	var netc := false
	var extracting := true
	var entry_clock := 1.0
	var guards := []
	var _flash := 0.0

func test_flash() -> void:
	var room := FlashRoom.new()
	level.add_child(room)
	room.L = level
	var plan = preload("res://scripts/game/retake.gd").new()
	var fx = plan.flash
	var n = guard("rusher", Vector3(-16, 60, 12))
	player.global_position = Vector3(-16, 60, 5)
	plan.attackers = [n]
	plan._plan(room.entry_clock)
	plan.tick(room, 0.2)
	check(fx.left == 0, "no flash on first sight")
	room.entry_clock += 2.3
	plan.tick(room, 0.2)
	check(fx.left == fx.FUSE and plan.flash_wave == plan.wave, "one telegraphed throw at a held angle")
	if fx.left > 0:
		var eye: Vector3 = player.global_position + Vector3.UP * 1.45
		check(fx.exposure(room, eye, Vector3.BACK) > 0.9, "looking at a flash")
		check(fx.exposure(room, eye, Vector3.FORWARD) == 0, "turning away")
		check(fx.exposure(room, eye + Vector3.FORWARD * 5, Vector3.BACK) == 0, "stepping away")
		var dest: Vector3 = fx.end
		player.global_position += Vector3.RIGHT * 4
		fx.tick(room, 0.15)
		check(fx.end == dest, "moving does not redirect an airborne flash")
		level._sbox(Vector3(-16, 61, 8), Vector3(3, 2.5, 0.2), null)
		await physics_frame
		await physics_frame
		fx.tick(room, 0.6)
		check(fx.landed and fx.end.z > 8 and is_equal_approx(fx.left, fx.FUSE - 0.75), "a closed door stops the flash without shortening the fuse")
		check(fx.exposure(room, eye, Vector3.BACK) == 0, "solid cover shields the defender")
		fx.tick(room, 1.0)
		check(fx.left == 0 and not fx.visual.visible, "flash expires")
		player.global_position = Vector3(-16, 60, 5)
		check(not fx.try_throw(room, n, player.global_position), "cannot throw through closed door")
	room.queue_free()
