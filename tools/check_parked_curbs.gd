## godot --headless --fixed-fps 60 -s tools/check_parked_curbs.gd -- --mode=open --savedir=curb_checks
extends SceneTree

# K-051, Russell St. Parked sedan, van and SUV centers and half widths in metres.
const CARS := [
	Vector3(302.18, 0.905, -541.53),
	Vector3(334.25, 1.03, -536.06),
	Vector3(402.40, 0.92, -524.45),
	Vector3(421.12, 0.98, -521.26),
]
const STREET_YAW := -0.1688
var failures := []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=curb_checks" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var level = main.level
	level.set_process(false)
	level.audio.muted = true
	for mate in level.squad:
		mate.set_physics_process(false)
		mate.global_position = Vector3(-100, -100, -100)
	level.world.focus = Vector3(369, 0, -550)
	level.world._stream(true)
	await physics_frame
	await physics_frame
	for car in CARS:
		for side in [-1, 1]:
			await check_curb(level.player, car, side)
	print("K-051 parked curb checks. Failures ", failures)
	main.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

func check_curb(p, car: Vector3, side: int) -> void:
	var road := Basis(Vector3.UP, STREET_YAW)
	var edge := Vector3(car.x, 0, car.z) - road.z * car.y
	var label := "car x=%.2f, direction %d" % [car.x, side]
	p.global_position = edge - road.z * 1.05 + Vector3.UP * 0.17
	p.velocity = Vector3.ZERO
	p.acc_s = Vector3.ZERO
	p.yaw = STREET_YAW
	p.reset_physics_interpolation()
	for i in 10: await physics_frame
	# Walk off the sidewalk into the car. Stay in contact while moving along it.
	Input.action_press("back")
	for i in 24: await physics_frame
	var contact: Vector3 = p.global_position
	if not p.in_cover or p.cover_n.dot(-road.z) < 0.95:
		failures.append(label + " missing automatic car cover")
	if absf((edge - contact).dot(road.z) - p.shape.shape.radius) > 0.06:
		failures.append(label + " missing vehicle contact")
	var strafe := "right" if side > 0 else "left"
	Input.action_press(strafe)
	for i in 30: await physics_frame
	Input.action_release(strafe)
	Input.action_release("back")
	var end: Vector3 = p.global_position
	if (end - contact).dot(road.x) * side < 1.0:
		failures.append(label + " pinned along curb")
	Input.action_press("fwd")
	for i in 16: await physics_frame
	Input.action_release("fwd")
	if p.in_cover or (end - p.global_position).dot(road.z) < 0.5 or p.global_position.y < 0.13:
		failures.append(label + " unable to step back onto sidewalk")
