## godot --headless --fixed-fps 60 -s tools/check_el_bosses.gd -- --mode=open --savedir=el_bosses
## Every El lair has a floor at the street, the mezzanine and the platform.
## Each boss falls back at both health thresholds. A train kills an enemy on
## the track. A dead boss pays out. The co-op snapshot round-trips.
extends SceneTree

var failures: Array = []
var L
var el

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=el_bosses" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player or not main.level.world or not main.level.world.el:
		await process_frame
	L = main.level
	el = L.world.el
	L.audio.muted = true
	L.god = true
	L.set_process(false)
	L.player.set_physics_process(false)
	for n in L.npcs:
		n.set_physics_process(false)
	for m in L.squad:
		m.set_physics_process(false)
		m.global_position = Vector3(-80, -40, -80)
	check(el.lairs.size() == 3, "three lairs")
	var ids: Array = []
	for r in el.lairs:
		ids.append(r.id)
	check(ids == ["EL-SOMERSET", "EL-ALLEGHENY", "EL-TIOGA"], "lair ids " + str(ids))
	for r in el.lairs:
		await floors(r.id)
		phases(r.id)
		el.close_lair(false)
	train_kills()
	payout()
	snapshot()
	el.close_lair(false)
	print("El boss checks. Failures ", failures)
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func floors(id: String) -> void:
	el.open_lair(id)
	_freeze()
	for i in 3:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = L.get_world_3d().direct_space_state
	var names := ["street", "mezzanine", "platform"]
	var pads: Array = el.pads()
	check(pads.size() == 3, id + " pad count")
	for i in pads.size():
		var from: Vector3 = pads[i]
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -2.4, 0), 1)
		var hit: Dictionary = space.intersect_ray(q)
		var drop := 99.0
		if not hit.is_empty():
			drop = from.y - (hit.position as Vector3).y
		check(not hit.is_empty() and drop > 0.4 and drop < 1.05, "%s %s floor drop %.2f" % [id, names[i], drop])

func phases(id: String) -> void:
	if el.active != id:
		el.open_lair(id)
	_freeze()
	var boss = el.boss
	check(boss != null and is_instance_valid(boss), id + " boss spawned")
	if boss == null:
		return
	var full: float = boss.max_hp
	boss.hp = full * 0.9
	el._boss_tick(0.1)
	check(el.phase == 0, id + " stays on the street above 66%")
	boss.hp = full * 0.5
	el._boss_tick(0.1)
	check(el.phase == 1, id + " falls back to the mezzanine")
	check(boss.global_position.distance_to(el._anchor(1)) < 0.6, id + " mezzanine anchor")
	boss.hp = full * 0.2
	el._boss_tick(0.1)
	check(el.phase == 2, id + " falls back to the platform")
	check(boss.global_position.distance_to(el._anchor(2)) < 0.6, id + " platform anchor")

func train_kills() -> void:
	el.open_lair("EL-TIOGA")
	_freeze()
	check(el.root != null, "tioga built")
	if el.root == null:
		return
	var spot: Vector3 = el.track_point(1.2)
	var n = L.spawn_npc("hst_enforcer", "glock17", "enemy", "rusher", spot, 0.0)
	n.set_physics_process(false)
	n.global_position = spot
	el.place_train_on(n)
	el._train_hurt()
	check(n.dead, "train kills an enemy on the track")

func payout() -> void:
	el.close_lair(false)
	el.open_lair("EL-SOMERSET")
	_freeze()
	var boss = el.boss
	check(boss != null, "payout boss")
	if boss == null:
		return
	boss.take_damage(9000.0, Vector3(0, 0, 1), false, null)
	check(boss.dead, "boss died")
	el._boss_tick(0.1)
	var r: Dictionary = el.by_id("EL-SOMERSET")
	check(r.cleared, "lair marked cleared")
	check(el.loot_ready, "crate dropped")
	L.player.frags = 0
	L.player.global_position = el.loot.global_position
	var before: int = el.paid
	el._loot_tick()
	check(el.paid == before + 400, "paid $400")
	check(L.player.frags == 5, "frags refilled")
	check(not el.loot_ready, "crate picked up")

func snapshot() -> void:
	el.open_lair("EL-ALLEGHENY")
	_freeze()
	el.phase = 2
	el.boss_hp = 40.0
	el.boss_max = 300.0
	el.train_clock = 12.25
	el.warning = true
	el.loot_ready = false
	var packed: PackedFloat32Array = el.pack_state()
	el.phase = 0
	el.boss_hp = 1.0
	el.boss_max = 1.0
	el.train_clock = 0.0
	el.warning = false
	el.apply_state(packed)
	check(el.phase == 2, "snapshot phase")
	check(is_equal_approx(el.boss_hp, 40.0), "snapshot hp")
	check(is_equal_approx(el.boss_max, 300.0), "snapshot max")
	check(is_equal_approx(el.train_clock, 12.25), "snapshot train clock")
	check(el.warning, "snapshot warning")
	check(packed.size() == 7, "snapshot width")

func _freeze() -> void:
	if el.boss != null and is_instance_valid(el.boss):
		el.boss.set_physics_process(false)
	for n in el.adds:
		if is_instance_valid(n):
			n.set_physics_process(false)
