## Windowed captures for the rooftop retake and the new interiors.
## godot --rendering-driver opengl3 -s tools/capture_shots.gd -- --mode=open --savedir=shot_cap
extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=shot_cap" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var L = main.level
	var p = L.player
	L.audio.muted = true
	L.god = true
	for i in 20: await process_frame
	var dir := "/opt/cursor/artifacts"
	DirAccess.make_dir_recursive_absolute(dir)
	await shoot_ladder(main, L, p, dir)
	await shoot_interior(main, L, p, "K-001-C", dir + "/intel_floorplan.png")
	await shoot_interior(main, L, p, "K-014-C", dir + "/defend_floorplan.png")
	await shoot_roof(main, L, p, "K-008-C", dir + "/roof_counterattack.png")
	print("SHOTS DONE")
	quit(0)

func grab(main, path: String) -> void:
	for i in 8: await process_frame
	var img: Image = main.svp.get_texture().get_image()
	img.save_png(path)
	print("SAVED ", path, " ", img.get_width(), "x", img.get_height())

func shoot_ladder(main, L, p, dir: String) -> void:
	var s = L.world.strong.list[0]
	var w = L.world
	w.R_LOAD = 2000.0
	w.R_DROP = 3000.0
	var basis := Basis(Vector3.UP, s.ladder_yaw)
	var front := basis * Vector3(0, 0, 1)
	p.global_position = Vector3(s.ladder.x, 0.25, s.ladder.z) + front * 3.4
	p.yaw = s.ladder_yaw + PI
	p.pitch = -0.55
	p.snap_face()
	p.reset_physics_interpolation()
	w.focus = p.global_position
	w._stream(true)
	for i in 12: await process_frame
	if L.world.strong.st[s.id].vis == null:
		L.world.strong.st[s.id].vis = L.world.strong._show(s)
	await grab(main, dir + "/yellow_ladder.png")

func shoot_interior(main, L, p, id: String, path: String) -> void:
	if L.raid: L.main.exit_raid({"id": L.raid.cfg.id, "cleared": false})
	for i in 4: await process_frame
	var prov = L.world.prov(id)
	prov.park(id)
	L.world._stream(true)
	for i in 6: await process_frame
	L.main.enter_raid(id, "KICK")
	for i in 8: await process_frame
	var raid = L.raid
	if raid == null:
		print("NO RAID ", id)
		return
	p.global_position = raid.G(raid.stash_pos + Vector3(0, 0.08, -1.4))
	p.yaw = raid.fyaw
	p.pitch = -0.2
	p.snap_face()
	p.reset_physics_interpolation()
	await grab(main, path)

func shoot_roof(main, L, p, id: String, path: String) -> void:
	if L.raid: L.main.exit_raid({"id": L.raid.cfg.id, "cleared": false})
	for i in 4: await process_frame
	var prov = L.world.prov(id)
	prov.state[id].dead = range(prov.crew_left(id))
	prov.park(id)
	L.world._stream(true)
	for i in 4: await process_frame
	L.main.enter_raid(id, "KICK")
	for i in 8: await process_frame
	var raid = L.raid
	raid._enter("KICK")
	p.global_position = raid.G(raid.stash_pos)
	p.reset_physics_interpolation()
	raid.use(p.global_position)
	raid._check_done()
	var spins := 0
	while raid.extracting and raid.wave_index < 4 and spins < 40:
		raid._counter_tick(0.7)
		spins += 1
	raid._use_roof()
	p.pitch = 0.15
	p.snap_face()
	await grab(main, path)
