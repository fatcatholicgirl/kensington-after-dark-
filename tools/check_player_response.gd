## godot --headless --fixed-fps 60 -s tools/check_player_response.gd -- --mode=range --savedir=controls_check
## Also run at 30 and 120 FPS. Movement always uses the game's 60 Hz physics ticks.
extends SceneTree

var failures := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures.append(label)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=range" in args and "--savedir=controls_check" in args):
		quit(2)
		return
	seed(18)
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var L = main.level
	var p = L.player
	L.set_process(false)
	L.audio.muted = true
	L._sbox(Vector3(0, 59.9, 0), Vector3(80, 0.2, 80), null)
	p.global_position = Vector3(0, 60.04, 0)
	p.reset_physics_interpolation()
	p.yaw = 0
	p.snap_face()
	for i in 15: await physics_frame
	await check_movement(p)
	await check_aim(p)
	await check_fire(p)
	print("Player response checks. Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func check_movement(p) -> void:
	var top: float = p.RUN * p.gun().d.move_mult
	Input.action_press("right")
	var up := -1
	for i in 36:
		await physics_frame
		if i == 0: check(p.velocity.x > 0.0, "respond on first physics tick")
		if up < 0 and p.velocity.x >= 0.9 * top: up = i + 1
		check(p.velocity.x <= top + 0.01, "no overshoot")
	check(up > 0 and up <= 10 and absf(p.velocity.x - top) < 0.01, "reach normal speed")
	check(absf(p.global_position.x - p.piv_s.x) < 0.44, "camera follows strafe")
	Input.action_release("right")
	Input.action_press("left")
	var reverse := -1
	for i in 40:
		await physics_frame
		if reverse < 0 and p.velocity.x < 0.0: reverse = i + 1
	check(reverse > 0 and reverse <= 4, "reverse within four ticks")
	Input.action_release("left")
	var x0: float = p.global_position.x
	for i in 40: await physics_frame
	var drift: float = x0 - p.global_position.x
	check(drift > 0.0 and drift < 0.25 and absf(p.velocity.x) < 0.01, "short smooth stop")
	print("Motion ticks to 90%% speed %d, reverse %d, stopping distance %.3f" % [up, reverse, drift])

func check_aim(p) -> void:
	Input.action_press("fwd")
	Input.action_press("sprint")
	for i in 42: await physics_frame
	check(absf(p.velocity.z + p.SPRINT) < 0.01 and p.actor.sprint > 0.9, "full sprint")
	Input.action_press("aim")
	for i in 13: await physics_frame
	check(p.ads == 1.0 and is_equal_approx(p.cam.fov, p.gun().d.ads_fov), "aim settled")
	check(p.actor.sprint < 0.12 and p.actor.raise > 0.85, "sprint to aim pose")
	Input.action_release("fwd")
	Input.action_release("sprint")
	var old: Vector3 = p.cam.global_position
	p.yaw += 0.48
	var expected := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	p._unhandled_input(click)
	click.pressed = false
	p._unhandled_input(click)
	check(p.stats.shots == 1, "one shot on mouse press")
	check(p.cam.global_position.distance_to(old) > 0.5 and -p.cam.global_basis.z.dot(expected) > 0.999, "same-frame flick")
	for i in 9: await physics_frame
	check(p.rec_vis.length() < 0.05, "view kick settles")
	for i in 14: await physics_frame
	check(p.bloom == 0 and p.spread_deg() < 0.05, "reticle returns to aimed accuracy")
	Input.action_release("aim")

func trigger(value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_TRIGGER_RIGHT
	ev.axis_value = value
	Input.parse_input_event(ev)

func check_fire(p) -> void:
	for slot in 3:
		if slot != p.gi: p.press_switch(slot)
		for i in 32: await physics_frame
		check(p.gi == slot, "switch %d" % slot)
		var g = p.gun()
		var before: int = p.stats.shots
		var start: float = p.clock
		# Repeated analog motion events belong to the same trigger squeeze.
		while p.clock - start < 0.96:
			trigger(0.9)
			await process_frame
		trigger(0.0)
		var shots: int = p.stats.shots - before
		var expected := 1 + floori((p.clock - start + 0.0001) / g.interval()) if g.d.auto else 1
		check(shots == expected, "cadence for slot %d, got %d expected %d" % [slot, shots, expected])
		for i in 14: await physics_frame
		check(p.stats.shots - before == shots, "release ends automatic fire")
