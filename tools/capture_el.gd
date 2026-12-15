## Windowed frames of the three El lairs.
## godot --rendering-driver opengl3 -s tools/capture_el.gd -- --mode=open --savedir=el_shots --daysky
extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=el_shots" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player or not main.level.world.el:
		await process_frame
	var L = main.level
	var p = L.player
	var el = L.world.el
	L.audio.muted = true
	L.god = true
	L.set_process(false)
	for n in L.npcs:
		n.set_physics_process(false)
	for m in L.squad:
		m.set_physics_process(false)
		m.global_position = Vector3(-80, -40, -80)
	var dir := "/opt/cursor/artifacts"
	DirAccess.make_dir_recursive_absolute(dir)
	await stair(main, L, p, el, dir + "/el_somerset_stair.png")
	await platform(main, L, p, el, dir + "/el_allegheny_platform.png")
	await train(main, L, p, el, dir + "/el_tioga_train.png")
	print("EL SHOTS DONE")
	quit(0)

func grab(main, path: String) -> void:
	for i in 6:
		await process_frame
	var img: Image = main.svp.get_texture().get_image()
	img.save_png(path)
	print("SAVED ", path, " ", img.get_width(), "x", img.get_height())

func frame(L, p, feet: Vector3, eye: Vector3, at: Vector3) -> void:
	L.cam_hold = true
	p.set_process(false)
	p.set_physics_process(false)
	p.shot_blocked = false
	p.global_position = feet
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	var look: Vector3 = at - feet
	p.yaw = atan2(-look.x, -look.z)
	p.snap_face()
	L.world.focus = feet
	L.world.R_LOAD = 160.0
	L.world.R_DROP = 220.0
	L.world._stream(true)
	for i in 3:
		await process_frame
	p.cam.global_position = eye
	p.cam.look_at(at, Vector3.UP)
	p.shot_blocked = false

func stair(main, L, p, el, path: String) -> void:
	el.open_lair("EL-SOMERSET")
	_park(el, 1)
	var root: Node3D = el.root
	var feet: Vector3 = root.global_transform * Vector3(-1.6, 0.45, 1.8)
	var eye: Vector3 = root.global_transform * Vector3(-0.4, 2.1, 2.8)
	var at: Vector3 = root.global_transform * Vector3(1.4, 3.2, 0.35)
	await frame(L, p, feet, eye, at)
	await grab(main, path)

func platform(main, L, p, el, path: String) -> void:
	el.open_lair("EL-ALLEGHENY")
	_park(el, 2)
	el.phase = 2
	el.boss_hp = float(el.boss.hp) * 0.45
	el.boss.hp = el.boss_hp
	el.boss_max = float(el.boss.max_hp)
	var root: Node3D = el.root
	var feet: Vector3 = root.global_transform * Vector3(-2.2, 12.45, -0.7)
	var eye: Vector3 = root.global_transform * Vector3(-4.6, 14.1, 0.6)
	var at: Vector3 = el.boss.global_position + Vector3(0, 1.3, 0)
	await frame(L, p, feet, eye, at)
	await grab(main, path)

func train(main, L, p, el, path: String) -> void:
	el.open_lair("EL-TIOGA")
	_park(el, 1)
	_park(el, 2)
	el.phase = 2
	el.train_clock = el.WARN_AT + 0.05
	el.warning = true
	el._train_visual()
	el.train.position.x = -7.5
	var root: Node3D = el.root
	var feet: Vector3 = root.global_transform * Vector3(2.2, 12.45, -0.6)
	var eye: Vector3 = root.global_transform * Vector3(4.2, 13.9, 1.2)
	var nose: Vector3 = el.train.global_position + root.global_basis.x * 3.4 + Vector3(0, 0.45, 0)
	await frame(L, p, feet, eye, nose)
	await grab(main, path)

func _park(el, ph: int) -> void:
	if el.boss != null and is_instance_valid(el.boss):
		el.boss.set_physics_process(false)
		el.boss.global_position = el._anchor(ph)
		el.boss.velocity = Vector3.ZERO
	for n in el.adds:
		if is_instance_valid(n):
			n.set_physics_process(false)
			n.global_position = n.global_position + Vector3(0, -30, 0)
