## godot --headless --fixed-fps 60 -s tools/check_cover_peek.gd -- --mode=open --savedir=cover_peek
## Leaned and peeked shots must clear the cover being used. A real obstruction still blocks.
extends SceneTree

var failures := []
var L
var p

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures.append(label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=cover_peek" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	L = main.level
	p = L.player
	L.audio.muted = true
	L.god = true
	L.cam_hold = true
	L.set_process(false)
	p.set_physics_process(false)
	p.set_process(false)
	for m in L.squad:
		m.set_physics_process(false)
		m.global_position = Vector3(-80, -40, -80)
	L._sbox(Vector3(80, 59.9, -6), Vector3(220, 0.2, 28), null)
	for i in 4: await physics_frame
	await low_wall()
	await car()
	await corner()
	await doorframe()
	await frag_and_weapons()
	print("Cover peek checks. Failures ", failures)
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func stand(at: Vector3) -> void:
	p.global_position = at
	p.yaw = 0.0
	p.pitch = 0.0
	p.velocity = Vector3.ZERO
	p.snap_face()
	p.reset_physics_interpolation()
	p.in_cover = true
	p.ads = 0.0
	p.lean_s = 0.0
	p.lean_in = 0.0

func bind_cover(low: bool) -> void:
	p.cover_low = low
	p.cover_n = Vector3(0, 0, 1)
	var from: Vector3 = p.global_position + Vector3(0, 0.8, 0)
	var hit: Dictionary = p._ray(from, from + Vector3(0, 0, -2.4), 1)
	p.cover_rid = hit.rid if not hit.is_empty() else RID()
	p.cover_point = hit.position if not hit.is_empty() else p.global_position

func look(at: Vector3, side: Vector3) -> Vector3:
	p.cam.global_position = p.global_position + Vector3(0, 1.58, 0.45) + side
	p.cam.look_at(at, Vector3.UP)
	return -p.cam.global_basis.z

func parent_of(tr: Dictionary) -> Node:
	if tr.hit.is_empty(): return null
	var c = tr.hit.collider
	return c.get_parent() if c else null

func low_wall() -> void:
	var wall = L._sbox(Vector3(0, 60.62, -1.15), Vector3(3.4, 1.24, 0.3), null)
	wall.name = "low"
	var target = L._sbox(Vector3(0, 61.2, -8.0), Vector3(0.9, 2.2, 0.45), null)
	target.name = "tgt"
	for i in 3: await physics_frame
	stand(Vector3(0, 60.05, 0.45))
	bind_cover(true)
	p.actor.crouch = 1.0
	p.ads = 0.0
	var fwd := look(target.global_position, Vector3(0, -0.15, 0))
	var tucked = p._shot_trace(fwd, fwd)
	check(tucked.blocked and parent_of(tucked) == wall, "low wall blocks a shot that stays down, got %s blocked %s" % [parent_of(tucked), tucked.blocked])
	p.actor.crouch = 0.0
	p.ads = 1.0
	fwd = look(target.global_position, Vector3(0, 0.35, 0))
	var over = p._shot_trace(fwd, fwd)
	check(not over.blocked and parent_of(over) == target, "low wall peek reaches the target, got %s blocked %s" % [parent_of(over), over.blocked])
	var blocker = L._sbox(Vector3(0, 61.4, -4.4), Vector3(0.55, 3.2, 0.4), null)
	blocker.name = "real"
	for i in 2: await physics_frame
	# The muzzle line meets the post. The camera, offset to the side, still sees the target.
	var seen := look(target.global_position, Vector3(1.5, 0.35, 0))
	var stopped = p._shot_trace(seen, seen)
	check(stopped.blocked and parent_of(stopped) == blocker, "low wall peek still blocks on a real post, got %s blocked %s" % [parent_of(stopped), stopped.blocked])
	var enemy_from := Vector3(0, 60.7, -2.6)
	var enemy_ray: Dictionary = p._ray(enemy_from, p.global_position + Vector3(0, 0.7, 0), 1)
	check(not enemy_ray.is_empty() and enemy_ray.collider.get_parent() == wall, "enemy ray still hits the low wall, got %s" % (enemy_ray.collider.get_parent().name if not enemy_ray.is_empty() else "none"))
	wall.queue_free(); target.queue_free(); blocker.queue_free()

func car() -> void:
	var body = L._sbox(Vector3(40, 60.68, -2.8), Vector3(1.9, 1.36, 4.4), null)
	body.name = "car"
	var target = L._sbox(Vector3(40, 61.2, -9.2), Vector3(0.9, 2.2, 0.45), null)
	target.name = "tgt"
	for i in 3: await physics_frame
	stand(Vector3(40, 60.05, 0.35))
	bind_cover(true)
	var fwd := look(target.global_position, Vector3(0, 0.55, 0))
	p.ads = 1.0
	var over = p._shot_trace(fwd, fwd)
	check(not over.blocked and parent_of(over) == target, "car peek reaches the target, got %s blocked %s" % [parent_of(over), over.blocked])
	var blocker = L._sbox(Vector3(40, 61.4, -6.2), Vector3(0.55, 3.2, 0.4), null)
	blocker.name = "real"
	for i in 2: await physics_frame
	var seen := look(target.global_position, Vector3(1.5, 0.55, 0))
	var stopped = p._shot_trace(seen, seen)
	check(stopped.blocked and parent_of(stopped) == blocker, "car peek still blocks on a real post, got %s blocked %s" % [parent_of(stopped), stopped.blocked])
	body.queue_free(); target.queue_free(); blocker.queue_free()

func corner() -> void:
	var wall = L._sbox(Vector3(82.2, 61.35, -1.35), Vector3(4.4, 2.7, 0.36), null)
	wall.name = "corner"
	var target = L._sbox(Vector3(78.6, 61.25, -7.2), Vector3(0.8, 2.2, 0.45), null)
	target.name = "tgt"
	for i in 3: await physics_frame
	stand(Vector3(80.55, 60.05, 0.35))
	bind_cover(false)
	p.lean_s = 1.0
	p.ads = 1.0
	var fwd := look(target.global_position, Vector3(-1.05, 0, 0))
	var opened = p._shot_trace(fwd, fwd)
	check(not opened.blocked and parent_of(opened) == target, "corner lean to the opening, got %s blocked %s" % [parent_of(opened), opened.blocked])
	p.ads = 0.0
	var hip := look(target.global_position, Vector3(-1.05, 0, 1.3))
	var hip_shot = p._shot_trace(hip, hip)
	check(not hip_shot.blocked and parent_of(hip_shot) == target, "corner hip lean to the opening")
	p.lean_s = -1.0
	p.ads = 1.0
	var into := look(Vector3(80.55, 61.35, -1.35), Vector3(0.15, 0, 0.15))
	var buried = p._shot_trace(into, into)
	check(buried.blocked and parent_of(buried) == wall, "lean into the corner stays blocked by that wall, got %s blocked %s" % [parent_of(buried), buried.blocked])
	p.lean_s = 1.0
	var blocker = L._sbox(Vector3(79.15, 61.4, -3.6), Vector3(0.7, 3.2, 0.45), null)
	blocker.name = "real"
	for i in 2: await physics_frame
	var fwd2 := look(target.global_position, Vector3(-1.7, 0.2, 0))
	var stopped = p._shot_trace(fwd2, fwd2)
	check(stopped.blocked and parent_of(stopped) == blocker, "corner lean still blocks on a real post, got %s blocked %s" % [parent_of(stopped), stopped.blocked])
	wall.queue_free(); target.queue_free(); blocker.queue_free()

func doorframe() -> void:
	var left = L._sbox(Vector3(118.55, 61.35, -1.3), Vector3(0.5, 2.7, 0.36), null)
	var right = L._sbox(Vector3(121.45, 61.35, -1.3), Vector3(0.5, 2.7, 0.36), null)
	left.name = "jambL"; right.name = "jambR"
	var target = L._sbox(Vector3(120, 61.25, -8.0), Vector3(0.8, 2.2, 0.45), null)
	target.name = "tgt"
	for i in 3: await physics_frame
	stand(Vector3(120, 60.05, 0.4))
	# Take cover on the right jamb. Both leans stay inside the opening.
	p.cover_low = false
	p.cover_n = Vector3(0, 0, 1)
	var from: Vector3 = p.global_position + Vector3(0.9, 0.9, 0)
	var hit: Dictionary = p._ray(from, from + Vector3(0, 0, -2.2), 1)
	p.cover_rid = hit.rid if not hit.is_empty() else RID()
	p.cover_point = hit.position if not hit.is_empty() else p.global_position
	for lean in [1.0, -1.0]:
		p.lean_s = lean
		p.ads = 1.0
		var side := Vector3(-0.7 if lean > 0.0 else 0.7, 0, 0)
		var fwd := look(target.global_position, side)
		var shot = p._shot_trace(fwd, fwd)
		check(not shot.blocked and parent_of(shot) == target, "doorframe lean %.0f, got %s blocked %s" % [lean, parent_of(shot), shot.blocked])
		p.ads = 0.15
		var close := look(target.global_position, side + Vector3(0, 0, -0.9))
		var ads_shot = p._shot_trace(close, close)
		check(not ads_shot.blocked and parent_of(ads_shot) == target, "doorframe ads lean %.0f" % lean)
	var blocker = L._sbox(Vector3(120, 61.35, -3.5), Vector3(0.5, 3.0, 0.4), null)
	blocker.name = "real"
	for i in 2: await physics_frame
	for lean in [1.0, -1.0]:
		p.lean_s = lean
		p.ads = 1.0
		var side := Vector3(0.85 if lean > 0.0 else -0.85, 0.15, 0)
		var fwd := look(target.global_position, side)
		var shot = p._shot_trace(fwd, fwd)
		check(shot.blocked and parent_of(shot) == blocker, "doorframe obstruction lean %.0f, got %s blocked %s" % [lean, parent_of(shot), shot.blocked])
	left.queue_free(); right.queue_free(); target.queue_free(); blocker.queue_free()

func frag_and_weapons() -> void:
	var wall = L._sbox(Vector3(160, 60.55, -1.15), Vector3(3.2, 1.1, 0.3), null)
	wall.name = "low"
	var target = L._sbox(Vector3(160, 61.15, -8.0), Vector3(0.9, 2.2, 0.45), null)
	for i in 3: await physics_frame
	stand(Vector3(160, 60.05, 0.45))
	bind_cover(true)
	p.ads = 1.0
	var fwd := look(target.global_position, Vector3(0, 0.2, 0))
	for slot in [0, 2]:
		p.gi = slot
		var shot = p._shot_trace(fwd, fwd)
		check(not shot.blocked and parent_of(shot) == target, "weapon slot %d peek" % slot)
	var before: Vector3 = p.global_position
	L.throw_frag(p, Vector3(0, 0.15, -1).normalized())
	var frag = L.get_node_or_null("Frag_1")
	var top := 61.1
	check(frag != null and frag.global_position.y > top - 0.05, "frag leaves over the low wall at y %.2f" % (frag.global_position.y if frag else -1))
	if frag: frag.queue_free()
	# Host line of sight uses the same cleared origin as the shooter.
	var chest: Vector3 = p.global_position + Vector3(0, 0.85, 0)
	var aim_at: Vector3 = target.global_position
	var origin: Vector3 = load("res://scripts/game/player.gd").cleared_origin(p.get_world_3d().direct_space_state, chest, aim_at - chest, p.cover_n, true, 0.0, 1.0, [p.get_rid()], p.cover_rid, p.yaw)
	var los: Dictionary = p._ray(origin, aim_at, 1)
	check(not los.is_empty() and los.collider.get_parent() == target, "co-op los from the peeked origin hits the target")
	var chest_los: Dictionary = p._ray(chest, aim_at, 1)
	check(not chest_los.is_empty() and chest_los.collider.get_parent() == wall, "chest los still meets the wall")
	p.global_position = before
