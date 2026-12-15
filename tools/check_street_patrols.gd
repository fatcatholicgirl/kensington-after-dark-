## godot --headless --fixed-fps 60 -s tools/check_street_patrols.gd -- --mode=open --savedir=street_checks
extends SceneTree

var failures := []
var main
var L
var p
var w

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures.append(label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=street_checks" in args):
		quit(2)
		return
	seed(22)
	main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	L = main.level
	p = L.player
	w = L.world
	L.set_process(false)
	L.god = true
	L.audio.muted = true
	for sound in L.audio.get_children(): sound.stop()
	for mate in L.squad:
		mate.set_physics_process(false)
		mate.global_position = Vector3(-100, -100, -100)
	await physics_frame
	await physics_frame
	await check_patrol()
	await check_throw()
	print("Street patrol and frag checks. Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func check_patrol() -> void:
	var patrols = w.patrols
	w.foci = [p.global_position]
	w.play_time = 4.0
	patrols.tick()
	check(patrols.pairs.size() == 1, "street spawn")
	if patrols.pairs.is_empty(): return
	var id = patrols.pairs.keys()[0]
	var pair = patrols.pairs[id]
	check(pair.members.size() == 2, "pair size")
	var a = pair.members[0]
	var b = pair.members[1]
	var start: Vector3 = a.global_position
	for frame in 55: await physics_frame
	check(a.global_position.distance_to(start) > 0.6, "patrol moving")
	check(a.global_position.distance_to(b.global_position) < 4.0, "pair spacing")
	b.hear(b.global_position, null)
	w.play_time += 0.3
	patrols.tick()
	check(not pair.called, "noise alone must not summon backup")
	p.set_physics_process(false)
	p.global_position = b.global_position + b.facing() * 6.0
	p.reset_physics_interpolation()
	w.foci = [p.global_position]
	for frame in 150:
		await physics_frame
		w.play_time += 1.0/60
		patrols.tick()
		if pair.called: break
	check(pair.called and pair.backup.is_empty(), "visual contact starts delayed call")
	for frame in 320:
		await physics_frame
		w.play_time += 1.0/60
		patrols.tick()
	check(pair.backup.size() == 2 and pair.due < 0, "backup arrives once")
	var original = pair.backup.duplicate()
	w.play_time = patrols.backup_ready + 1.0
	patrols.tick()
	check(pair.due < 0 and pair.backup == original, "no recursive reinforcement after cooldown")
	# Break contact and advance the AI timers past combat and search.
	p.global_position += Vector3.UP * 80
	for n in pair.members + pair.backup:
		n.clock += 8.0
		n.think = 0.0
	for frame in 20: await physics_frame
	for n in pair.members + pair.backup: n.clock += 15.0
	for frame in 4: await physics_frame
	for n in pair.members + pair.backup:
		check(n.state == n.S.PATROL and n.patrol.size() == 2, "return to patrol")
	w.blocks.status[id] = "liberated"
	w.play_time += 0.5
	patrols.tick()
	check(not patrols.pairs.has(id) and not L.npcs.has(a), "liberation releases patrol")
	for other in patrols.pairs.keys(): patrols._release(other)
	await physics_frame

func check_throw() -> void:
	# A flat test platform above the map makes the flight and wall checks repeatable.
	p.set_physics_process(false)
	p.global_position = Vector3(0, 60, 0)
	p.hp = 100
	p.yaw = 0
	p.pitch = 0
	p.reset_physics_interpolation()
	L._sbox(Vector3(0, 59.9, -10), Vector3(40, 0.2, 40), null)
	L._sbox(Vector3(1.5, 61.6, -12), Vector3(0.25, 3.2, 15), null)
	for i in 8: await process_frame
	var press := InputEventKey.new()
	press.physical_keycode = KEY_H
	press.pressed = true
	Input.parse_input_event(press)
	for i in 22: await physics_frame
	var frag = L.get_node_or_null("Frag_1")
	check(frag != null and p.frags == 4, "H launches one of five frags")
	if not frag: return
	var landed := false
	for i in 55:
		await physics_frame
		if not is_instance_valid(frag): break
		if frag.resting or (frag.velocity.y > 0.0 and frag.global_position.y < 60.5): landed = true
	check(landed and is_instance_valid(frag) and frag.global_position.z < -5, "flight and landing")
	if not is_instance_valid(frag): return
	var aim := Vector3(0.1, 60.0, frag.global_position.z)
	var enemy = L.spawn_npc("hst_enforcer", "mp5", "enemy", "rifleman", aim, 0.0)
	var covered = L.spawn_npc("hst_enforcer", "mp5", "enemy", "rifleman", aim + Vector3.RIGHT * 2.0, 0.0)
	enemy.set_physics_process(false)
	covered.set_physics_process(false)
	var kills: int = p.stats.kills
	frag.detonate()
	check(L.next_frag == 1 and frag.is_queued_for_deletion(), "empty slot and expiry")
	check(enemy.dead and p.stats.kills >= kills + 1, "area damage and kill credit")
	check(covered.hp < covered.max_hp, "frag damages an enemy through cover")
	p.frags = 0
	p.press_frag()
	check(L.next_frag == 1, "no throw from an empty belt")
	var mate = L.squad[0]
	mate.global_position = p.global_position + Vector3.LEFT
	var hp = mate.hp
	var before = L.dmg_taken
	L.throw_frag(p, Vector3.UP)
	L.get_node("Frag_2").detonate()
	check(L.dmg_taken > before and mate.hp == hp, "self damage and squad protection")
	# The wall between the player and a blast on the far side still protects the thrower.
	p.hp = 100.0
	p.dead = false
	p.actor.dead = false
	p.global_position = Vector3(-4, 60.04, -12)
	p.reset_physics_interpolation()
	var shielded = L.dmg_taken
	L.throw_frag(p, Vector3.UP)
	var far: Node = L.get_node("Frag_3")
	far.global_position = Vector3(4.0, 61.2, -12)
	far.detonate()
	check(L.dmg_taken == shielded, "wall blocks player self-damage")
	L.give_ammo(false)
	check(p.frags == 0, "no frag from small drops")
	L.give_ammo(true)
	L.give_ammo(true)
	check(p.frags == 5, "ammo crate restores five frags")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_DOWN
	pad.pressed = true
	check(pad.is_action_pressed("frag"), "controller binding")
