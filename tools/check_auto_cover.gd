## godot --headless --fixed-fps 60 -s tools/check_auto_cover.gd -- --mode=open --god --savedir=auto_cover
## Exercise the controller, camera and collision queries together with mapped inputs.
extends SceneTree

const DT := 1.0 / 60.0
var p
var failures := []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print(message, " pos=", p.global_position, " n=", p.cover_n, " vel=", p.velocity)

func drive(frames: int, actions: Array = []) -> void:
	for action in actions: Input.action_press(action)
	for i in frames:
		p._physics_process_x(DT)
		p._process_x(DT)
	for action in actions: Input.action_release(action)

func stand(x: float, z := 1.5) -> void:
	p._leave_cover()
	p.crouched = false
	p.slide_t = -1.0
	p.vault_t = -1.0
	p.yaw = 0.0
	p.pitch = 0.0
	p.snap_face()
	p.global_position = Vector3(x, 60.02, z)
	p.velocity = Vector3.ZERO
	p.acc_s = Vector3.ZERO
	p.reset_physics_interpolation()
	drive(15)

func check_soft_entry() -> void:
	stand(0.0, 0.68)
	drive(4, ["fwd"])
	drive(18)
	check(not p.in_cover and p.position.z > 0.45, "short tap pulled player into cover")
	stand(-1.5, 0.43)
	drive(32, ["fwd", "right"])
	check(not p.in_cover and p.position.x > -0.2, "diagonal brush slowed strafe")
	stand(0.0, 0.43)
	# After the 0.20 input dead zone these are 35% and 55% movement.
	Input.action_press("fwd", 0.48)
	drive(24)
	Input.action_release("fwd")
	check(not p.in_cover, "light stick pressure caught")
	Input.action_press("fwd", 0.64)
	drive(18)
	Input.action_release("fwd")
	check(p.in_cover, "deliberate pressure did not engage")
	p.yaw = -0.30
	drive(6, ["right"])
	check(not p.in_cover, "shallow move away held player to wall")
	stand(0.0, 2.15)
	p.press_cover()
	var peak_speed := 0.0
	var peak_turn := 0.0
	for i in 68:
		var previous_yaw: float = p.body_yaw
		drive(1)
		if i == 2: check(p.velocity.length() < 0.8, "manual approach lunged from rest")
		peak_speed = maxf(peak_speed, p.velocity.length())
		peak_turn = maxf(peak_turn, absf(angle_difference(previous_yaw, p.body_yaw)) / DT)
	check(p.in_cover and absf(p.position.z - 0.37) < 0.04, "manual approach from full reach")
	check(peak_speed < 3.35, "manual approach too fast")
	check(rad_to_deg(peak_turn) < 740.0, "body snapped around entering cover")
	stand(0.0)
	p.press_cover()
	drive(6)
	drive(8, ["right"])
	check(not p.in_cover and p.cover_enter_t < 0 and p.velocity.x > 3.0, "lateral cancel lost control")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=auto_cover" in args and "--god" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var level = main.level
	level.audio.muted = true
	level.set_process(false)
	p = level.player
	p.set_physics_process(false)
	p.set_process(false)
	for mate in level.squad:
		mate.set_physics_process(false)
		mate.global_position = Vector3(-100, -100, -100)
	level._sbox(Vector3(20, 59.9, 0), Vector3(72, 0.2, 26), null)
	var wall = level._sbox(Vector3(0, 61.2, -1.5), Vector3(5, 2.4, 3), null)
	level._sbox(Vector3(9, 60.55, -0.2), Vector3(4, 1.1, 0.4), null)
	level._sbox(Vector3(13.04, 61.2, -0.2), Vector3(3.92, 2.4, 0.4), null)
	level._sbox(Vector3(20, 61.2, -0.1), Vector3(0.22, 2.4, 0.2), null)
	var door = level._sbox(Vector3(25, 61, -0.05), Vector3(1.2, 2, 0.1), null)
	door.get_child(0).add_to_group(&"cover_excluded")
	level._sbox(Vector3(31, 61.2, -0.1), Vector3(4, 2.4, 0.2), null)
	level._sbox(Vector3(33.1, 61.2, 2), Vector3(0.2, 2.4, 4), null)
	for i in 3: await physics_frame
	check_soft_entry()
	stand(0.0, 0.5)
	check(not p.in_cover, "resting by a wall")
	drive(2, ["fwd"])
	check(not p.in_cover, "brief tap caught")
	drive(20, ["fwd"])
	check(p.in_cover and not p.cover_low and absf(p.position.z - 0.37) < 0.04, "tall wall entry")
	drive(24, ["aim"])
	check(p.cover_peek == 0.0 and absf(p.lean_s) < 0.02 and p.shot_blocked, "false peek through flat wall")
	drive(12, ["back", "right"])
	check(not p.in_cover and p.position.z > 0.7, "diagonal exit")
	stand(-1.5, 0.43)
	drive(28, ["right"])
	check(not p.in_cover and p.position.x > -0.1, "caught while passing")
	stand(0.0)
	p.press_cover()
	drive(32)
	check(p.in_cover and p.shake == 0, "manual approach")
	drive(3, ["fwd"])
	p.press_cover()
	drive(40, ["fwd"])
	check(not p.in_cover, "manual release recaptured")
	drive(2)
	drive(12, ["fwd"])
	check(p.in_cover, "press again to reenter")
	drive(1, ["sprint", "right"])
	check(not p.in_cover, "sprint exit")
	stand(0.0)
	p.press_cover()
	drive(3)
	drive(8, ["back"])
	check(not p.in_cover and p.cover_enter_t < 0.0, "manual approach cancel")
	for side in [-1, 1]:
		stand(2.04 * side)
		drive(28, ["fwd"])
		check(p.shoulder_vis > 0.9, "camera flipped while passing edge %d" % side)
		drive(26, ["aim"])
		check(p.cover_peek == side and p.lean_s * side < -0.65, "automatic peek %d" % side)
		check(p.shoulder_vis * side > 0.9 and not p.shot_blocked, "open view %d" % side)
		var key := InputEventAction.new()
		key.action = "shoulder"
		key.pressed = true
		p._unhandled_input(key)
		drive(25, ["aim"])
		check(p.shoulder_vis * side < -0.9 and p.cover_peek == 0.0, "shoulder override %d" % side)
		drive(16, ["lean_l" if side == 1 else "lean_r"])
		check(p.lean_s * side > 0.8, "manual lean %d" % side)
		var strafe := "right" if side == 1 else "left"
		drive(34, [strafe])
		check(not p.in_cover and p.position.x * side > 3.0 and p.shoulder == 1.0, "free edge exit %d" % side)
		stand(2.0 * side)
		drive(26, ["fwd"])
		drive(42, ["fwd", strafe])
		check(p.in_cover and p.cover_n.x * side > 0.95 and p.position.z < -0.35, "outside turn %d" % side)
		drive(12)
		check(p.in_cover and absf(p.position.x * side - 2.87) < 0.06, "settle after turn %d" % side)
		drive(12, [strafe])
		check(not p.in_cover, "release after turn %d" % side)
	stand(2.12)
	drive(32, ["fwd"])
	drive(14, ["fwd", "right"])
	check(p.cover_turn != Vector3.ZERO, "outside turn never started")
	drive(2, ["back"])
	check(not p.in_cover and p.cover_turn == Vector3.ZERO, "turn could not be interrupted")
	stand(10.0)
	drive(36, ["fwd"])
	check(p.in_cover and p.cover_low and p.actor.crouch_target > 0.95, "automatic duck")
	drive(30, ["aim"])
	check(p.actor.crouch_target < 0.05 and p.cover_lift > 0.4 and not p.shot_blocked, "rise above low wall")
	drive(26)
	check(p.actor.crouch_target > 0.95 and p.cover_lift < 0.01, "return to low wall")
	var old_rid: RID = p.cover_rid
	drive(38, ["right"])
	check(p.in_cover and not p.cover_low and p.cover_rid != old_rid and p.position.x > 11.2, "change height across seam")
	stand(9.0)
	drive(27, ["fwd"])
	p.buf_jump = p.clock
	drive(1, ["fwd"])
	check(not p.in_cover and p.vault_t >= 0.0, "vault from cover")
	stand(14.55)
	drive(30, ["fwd"])
	drive(22, ["fwd", "right"])
	check(not p.in_cover and p.position.x > 15.25, "wrapped a thin doorway")
	stand(20.0)
	drive(32, ["fwd"])
	check(not p.in_cover, "post caught")
	stand(25.0)
	drive(32, ["fwd"])
	check(not p.in_cover, "swinging door caught")
	stand(31.5)
	drive(32, ["fwd"])
	drive(40, ["right"])
	check(p.in_cover and p.cover_n.x < -0.95, "inside turn")
	drive(15, ["fwd", "right"])
	check(p.cover_n.x < -0.95 and p.cover_peek == 0.0, "inside corner stability")
	stand(0.0)
	drive(28, ["fwd", "sprint"])
	check(not p.in_cover, "sprint caught")
	drive(18, ["fwd"])
	check(p.in_cover, "release sprint to take cover")
	wall.queue_free()
	await physics_frame
	await physics_frame
	drive(2)
	check(not p.in_cover and not p.cover_rid.is_valid(), "streamed out wall")
	# Let the engine run the full animation and interpolated camera at a low barrier.
	stand(9.0)
	p.set_physics_process(true)
	p.set_process(true)
	Input.action_press("fwd")
	for i in 50: await physics_frame
	Input.action_release("fwd")
	var low_view: float = p.cam.global_position.y
	check(p.in_cover and p.actor.crouch > 0.85 and p.shape.shape.height < 1.25, "live crouch pose")
	Input.action_press("aim")
	for i in 34: await physics_frame
	check(p.actor.crouch < 0.1 and p.shape.shape.height > 1.75, "live aim pose")
	check(p.cam.global_position.y > low_view + 0.5 and not p.shot_blocked, "live low cover camera")
	Input.action_release("aim")
	for i in 30: await physics_frame
	check(p.actor.crouch > 0.85 and absf(p.cam.global_position.y - low_view) < 0.12, "live duck after aiming")
	print("Automatic cover checks ", checks, ". Failures ", failures)
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
