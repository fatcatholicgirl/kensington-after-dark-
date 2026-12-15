## Check the actual player capsule walking through both sides of every raid door.
## godot --headless --fixed-fps 60 -s tools/check_doorways.gd -- --mode=open --god --savedir=doors
extends SceneTree

var main
var world
var player
var failures := []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=doors" in args and "--god" in args):
		quit(2)
		return
	main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var level = main.level
	level.set_process(false)
	level.audio.muted = true
	world = level.world
	player = level.player
	player.set_physics_process(false)
	player.set_process(false)
	player.collision_mask = 1
	for mate in level.squad:
		mate.set_physics_process(false)
		mate.global_position = Vector3(-100, -100, -100)
	if not "--cold" in args:
		world.R_LOAD = 2000
		world.R_DROP = 3000
		world._stream(true)
		await physics_frame
	var cases := ["K-014-C"]
	if not "--single" in args:
		for id in world.raids.by_id: cases.append(id)
		for m in world.missions.list:
			if m.type in world.missions.INDOOR and not m.id in cases: cases.append(m.id)
	for id in cases:
		var provider = world.prov(id)
		provider.park(id)
		provider.state[id].dead = range(provider.crew_left(id))
		main.enter_raid(id, "KICK")
		if "--cold" in args:
			# Streaming can finish after a fast trip to a distant job.
			world.focus = player.global_position
			world._stream(true)
		var r = level.raid
		r._enter("KICK")
		r.open_door(r.door_by.front, Vector3.ZERO, 6.0)
		var door = r.door_by.front
		door.ang = door.target
		door.piv.rotation.y = door.base + door.ang
		await physics_frame
		await physics_frame
		walk(r, id, 1.0)
		walk(r, id, -1.0)
		main.exit_raid({"id":id, "cleared":false})
		await physics_frame
	print("Checked %d front doors in both directions. Failures %s" % [cases.size(), failures])
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func walk(r, id: String, sign_z: float) -> void:
	var start := Vector3(-1.6, 0, -1.6 * sign_z)
	var floor_hit = player._ray(r.G(start + Vector3.UP * .65), r.G(start - Vector3.UP * 1.1), 1)
	if floor_hit.is_empty():
		failures.append("floor " + id)
		return
	player.global_position = floor_hit.position + Vector3.UP * 0.02
	player.velocity = Vector3.ZERO
	player.acc_s = Vector3.ZERO
	player._leave_cover()
	var heading: Vector3 = r.GD(Vector3(0, 0, sign_z))
	player.yaw = atan2(-heading.x, -heading.z)
	player.input_enabled = true
	Input.action_press("fwd")
	for i in 105:
		player._physics_process_x(1.0 / 60.0)
		if player.in_cover:
			failures.append(id + " caught at door")
			break
		if r.lp(player).z * sign_z > 1.4: break
	Input.action_release("fwd")
	if r.lp(player).z * sign_z > 1.4: return
	var desc := ""
	for i in player.get_slide_collision_count():
		var hit = player.get_slide_collision(i)
		desc += " %s hit %s n %s" % [hit.get_collider().get_path(), r.LP(hit.get_position()), r.LD(hit.get_normal())]
	print("STUCK ",id, " out=",sign_z > 0, " at ", r.lp(player)," y=",r.XF.origin.y," stoop=",r.cfg.stoop,desc)
	failures.append(id + (" out" if sign_z > 0 else " in"))
