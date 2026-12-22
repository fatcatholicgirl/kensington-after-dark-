## Reproduce vaults into furniture and jumps into the outside corner of a stair rail.
## godot --headless --fixed-fps 60 -s tools/check_railings.gd -- --mode=open --god --seed=17 --savedir=railings
extends SceneTree

const DT := 1.0 / 60.0
# House-local starting position and direction in the 14-heading approach sweep.
const CASES := {
	"K-027-A": [],
	"K-014": [
		[Vector3(-0.69, 3.065, -4.313), 5],
		[Vector3(0.16, 0.065, -11.595), 8],
		[Vector3(0.16, 0.065, -11.312), 8]],
	"K-033": [
		[Vector3(5.99, 3.065, -9.25), 2],
		[Vector3(6.09, 3.065, -9.25), 2],
		[Vector3(5.38, 6.065, -11.913), 7],
		[Vector3(5.48, 6.065, -11.913), 7]],
	"K-039": [[Vector3(1.143, 3.065, -11.3), 0]],
	"K-043": [
		[Vector3(-0.89, 3.065, -8.794), 5],
		[Vector3(-0.79, 3.065, -8.794), 5]],
	"K-063": [
		[Vector3(-0.89, 3.065, -4.298), 5],
		[Vector3(-0.69, 3.065, -4.298), 5]],
	"K-068": [
		[Vector3(6.58, 3.065, -10.973), 0],
		[Vector3(6.68, 3.065, -10.973), 0],
		[Vector3(6.775, 6.065, -15.707), 7],
		[Vector3(6.875, 6.065, -15.707), 7]]
}

var player
var failures := []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--god" in args and "--savedir=railings" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var level = main.level
	level.set_process(false)
	level.audio.muted = true
	player = level.player
	player.set_process(false)
	player.set_physics_process(false)
	for mate in level.squad:
		mate.set_physics_process(false)
		mate.global_position = Vector3(0, -100, 0)
	var world = level.world
	world.R_LOAD = 2000
	world.R_DROP = 3000
	world._stream(true)
	await physics_frame
	for id in CASES:
		var provider = world.prov(id)
		provider.park(id)
		provider.state[id].dead = range(provider.crew_left(id))
		main.enter_raid(id, "KICK")
		var raid = level.raid
		raid._enter("KICK")
		await physics_frame
		await physics_frame
		if id == "K-027-A":
			check_passage(raid, -1.6, -5.0)
			check_passage(raid, -5.0, -1.6)
		for approach in CASES[id]:
			check_approach(raid, id, approach[0], TAU * approach[1] / 14.0)
		main.exit_raid({"id": id, "cleared": false})
		await physics_frame
	print("Railing checks %d. Failures %s" % [checks, failures])
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func drive(frames: int, action := "") -> void:
	if action: Input.action_press(action)
	for i in frames:
		player._physics_process_x(DT)
		player.clock += DT
	if action: Input.action_release(action)

func place(raid, start: Vector3, heading: Vector3) -> void:
	checks += 1
	var dir: Vector3 = raid.GD(heading)
	player.global_position = raid.G(start)
	player.yaw = atan2(-dir.x, -dir.z)
	player.snap_face()
	player.velocity = Vector3.ZERO
	player.acc_s = Vector3.ZERO
	player.vault_t = -1.0
	player.input_enabled = true
	player.reset_physics_interpolation()
	drive(8)

# The two crates against the wall used to leave 41.5 cm next to the long rail.
func check_passage(raid, start_z: float, end_z: float) -> void:
	var sign_z := signf(end_z - start_z)
	place(raid, Vector3(4.7, 3.065, start_z), Vector3(0, 0, sign_z))
	drive(54, "fwd")
	var end: Vector3 = raid.lp(player)
	if (end.z - end_z) * sign_z < 0 or absf(end.y - 3.0) > 0.1:
		failures.append("K-027-A blocked at %s" % end)

func check_approach(raid, id: String, start: Vector3, angle: float) -> void:
	place(raid, start, Vector3(cos(angle), 0, sin(angle)))
	if not player.is_on_floor():
		failures.append("%s invalid start %s" % [id, start])
		return
	# Use the actual jump input path, including a normal jump if the vault is unsafe.
	player.buf_jump = player.clock
	drive(22, "fwd")
	drive(49)
	var end: Vector3 = raid.lp(player)
	if not player.is_on_floor() or end.y < start.y - 0.2:
		failures.append("%s unsafe drop from %s to %s" % [id, start, end])
		return
	for action in ["back", "left", "right", "fwd"]:
		drive(24, action)
		var delta: Vector3 = raid.lp(player) - end
		if Vector2(delta.x, delta.z).length() > 0.5: return
	failures.append("%s stuck from %s at %s" % [id, start, end])
