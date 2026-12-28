## godot --headless --fixed-fps 60 -s tools/check_tactical_raids.gd -- --mode=open --savedir=tactical_checks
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
	if not ("--mode=open" in args and "--savedir=tactical_checks" in args):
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
	await test_safety()
	await test_house()
	await test_gate()
	print("Tactical raid checks ", checks, ". Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func test_safety() -> void:
	p.global_position = Vector3(0,60,0)
	p.cam.global_transform = Transform3D(Basis.IDENTITY, p.global_position + Vector3(0,1.5,1))
	L._sbox(Vector3(0,61,-0.8), Vector3(3,2.5,0.15), null)
	await physics_frame
	await physics_frame
	var count: int = p.frags
	p._on_anim("release_frag")
	check(p.frags == count and L.next_frag == 0, "blocked throw keeps stock")
	p.global_position.x += 4
	check(L.throw_frag(p, Vector3.FORWARD), "legal throw")
	var frag = L.get_node("Frag_1")
	check(frag.velocity.length() > 24, "outdoor range")
	check(frag._damage(frag.global_position) == 260.0, "enemy blast unchanged")
	check(frag._self_damage(frag.global_position + Vector3.UP * 0.4) == 64.0, "self damage cap")
	check(frag._self_damage(frag.global_position + Vector3.LEFT * 6) == 0.0, "shorter self radius")
	p.hp = 100.0
	L.god = false
	frag.detonate()
	check(not p.dead and p.hp > 0 and p.hp < 100, "survives close open blast at full health")
	L.god = true
	await physics_frame

func start_house(id: String):
	L.world.prov(id).park(id)
	p.crouched = true
	p.velocity = Vector3.ZERO
	main.enter_raid(id, "QUIET")
	var r = L.raid
	for n in r.guards: n.set_physics_process(false)
	await physics_frame
	await physics_frame
	r.tick(0.25)
	r.tick(0.55)
	return r

func test_house() -> void:
	var r = await start_house("K-004")
	var front = r.door_by.front
	var c: Vector3 = r.door_center(front)
	p.global_position = c + r.GD(Vector3.BACK) * 1.1
	check(front.ajar and not front.open and r.phase == 1 and r.weapons_hold(), "silent partial entry")
	check(absf(front.ang) > 0.2 and absf(front.ang) < 0.6, "physical peek angle")
	var state: Dictionary = r.pack_state()
	front.ajar = false
	r.apply_state(state)
	check(front.ajar, "co-op partial state")
	var guard = r.guards[0]
	guard.global_position = c + r.GD(Vector3.FORWARD) * 1.4
	check("MOVEMENT" in r._listen(front,p,0.8), "listen across a door")
	r.use(p.global_position, true)
	check(front.open and not front.ajar and r.phase == 2 and r.entry == "QUIET" and r.weapons_hold(), "ease open")
	L.notify_shot(p.global_position, 45, p)
	check(not r.weapons_hold(), "loud fire breaks stealth")
	r.close_door(front)
	check(not r.force_entry(front,c), "closed door delays entry")
	r.entry_clock += 1.1
	check(not r.force_entry(front,c) and not front.open, "closed door holds while attackers prepare")
	r.entry_clock += 0.3
	check(r.force_entry(front,c) and front.open, "attacker completes the kick")
	guard.global_position = r.G(r.stash_pos)
	r.use(guard.global_position)
	check(not r.secured, "cannot grab evidence under guard")
	var inner = null
	for d in r.doors:
		if not d.get("locked",false) and d.name not in ["front","back0","back1","fire"]:
			inner = d
			break
	check(inner != null, "house has an internal door")
	if inner != null:
		r.close_door(inner)
		r.tick(1.0)
		await physics_frame
		var door: Vector3 = r.door_center(inner)
		var normal: Vector3 = inner.piv.global_basis.z
		check(r.CHARGE_FUSE == 2.25, "entry charge gives time to stand clear")
		guard.global_position = door + normal * 0.85
		guard.velocity = -normal
		guard.state = guard.S.COMBAT
		guard.stun_t = 0.0
		r._ai_door(guard, inner)
		check(inner.has("pushing") and not inner.open, "guard telegraphs a door push")
		if inner.has("pushing"):
			r.entry_clock += 1.0
			r._finish_push(inner)
			check(not inner.open, "guard must wait at the door")
			guard.stun_t = 0.5
			r._finish_push(inner)
			check(not inner.has("pushing") and not inner.open, "stunning the guard interrupts entry")
			guard.stun_t = 0.0
			r._ai_door(guard, inner)
			r.entry_clock += 1.2
			r._finish_push(inner)
			check(inner.open and not inner.has("pushing"), "guard completes an uninterrupted entry")
			r.close_door(inner)
		guard.global_position = r.G(r.stash_pos)
		guard.velocity = Vector3.ZERO
		p.global_position = door + normal * 1.15
		if not L.in_raid_room(p.global_position):
			normal = -normal
			p.global_position = door + normal * 1.15
		var ok: bool = L.throw_frag(p,-normal)
		check(ok, "allow a close door throw")
		if ok:
			var grenade = L.get_node("Frag_%d" % L.next_frag)
			check(grenade.velocity.length() < 10 and grenade.velocity.y <= 1.3, "crouched short toss")
			for i in 112: await physics_frame
			check(grenade.global_position.distance_to(door) < 1.0, "no door rebound")
			for i in 6: await physics_frame
			check(inner.destroyed and inner.open and inner.blown and not inner.piv.visible, "timed blast destroys interior door")
			check(inner.body.collision_layer == 0 and r._nd(r._dc(inner),0.1) == null, "clear collision and prompt")
			r.close_door(inner)
			check(inner.open and r.force_entry(inner,door), "destroyed doors give no delay")
			var snap = r.pack_state()
			inner.destroyed = false
			inner.body.collision_layer = 1
			inner.piv.show()
			r.apply_state(snap)
			check(inner.destroyed and not inner.piv.visible and inner.body.collision_layer == 0, "co-op destruction state")
		check(not front.destroyed, "distant door intact")
		r.close_door(front)
		r.tick(1.0)
		await physics_frame
		var outside: Vector3 = c + r.GD(Vector3.BACK) * 1.2 + Vector3.UP * 0.5
		check(front in r.exposed_doors(outside), "exposed front door")
		var shield = L._sbox(c + r.GD(Vector3.BACK) * 0.6 + Vector3.UP, Vector3(2,2,0.1), null)
		shield.global_basis = r.XF.basis
		await physics_frame
		check(front not in r.exposed_doors(outside), "wall shields a door")
		shield.queue_free()
	main.exit_raid({"id":"K-004", "cleared":false})
	await physics_frame

func test_gate() -> void:
	var r = await start_house("K-013-D")
	var gate = r.door_by.vip
	var blast: Vector3 = gate.piv.to_global(Vector3(0.4,0.4,0.4))
	check(gate.locked and not gate in r.exposed_doors(blast), "locked progression gate protected")
	var front = r.door_by.front
	r.kick_door(front,p.global_position)
	check(r.phase == 2 and not r.weapons_hold() and front.open, "kick from peek")
	r.tick(1.0)
	var pos: Vector3 = r.G(Vector3(-1.6,0.03,-1.8))
	p.global_position = pos
	p.crouched = false
	p.velocity = Vector3.ZERO
	p.acc_s = Vector3.ZERO
	p.input_enabled = true
	var fwd: Vector3 = r.GD(Vector3.FORWARD)
	p.yaw = atan2(-fwd.x,-fwd.z)
	Input.action_press("fwd")
	for i in 22: p._physics_process_x(1.0/60)
	var walk := Vector2(p.velocity.x,p.velocity.z).length()
	check(absf(walk - 2.25 * p.gun().d.move_mult) < 0.05, "controlled indoor pace with equipped weapon")
	Input.action_press("sprint")
	for i in 18: p._physics_process_x(1.0/60)
	check(absf(Vector2(p.velocity.x, p.velocity.z).length() - 3.65) < 0.05, "short indoor sprint")
	Input.action_release("sprint")
	Input.action_release("fwd")
	check(p.ready_at > p.clock and not p._try_fire(), "sprint needs weapon recovery")
	var ammo: int = p.gun().ammo
	p.press_fire()
	for i in 15: p._process_x(1.0/60)
	check(p.gun().ammo == ammo - 1, "first shot buffered through recovery")
	main.exit_raid({"id":"K-013-D", "cleared":false})
	await physics_frame
