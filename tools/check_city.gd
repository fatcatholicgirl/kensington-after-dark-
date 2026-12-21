## godot --headless --fixed-fps 60 -s tools/check_city.gd -- --mode=open --savedir=city_check --god
extends SceneTree

const STARTS := {
	"Kensington Avenue shops": Vector3(122.01, 0.28, -76.06),
	"Allegheny": Vector3(153, 0.20, -108),
	"Harrowgate Park": Vector3(801.77, 0.25, -451.2),
	"Tioga": Vector3(755, 0.25, -535)
}
var failures := []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=city_check" in args and "--god" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var level = main.level
	var world = level.world
	level.set_process(false)
	level.audio.muted = true
	if not world.city.enabled: failures.append("Missing city layer")
	if world.blocks.parts.size() != 72: failures.append("Expected 72 blocks")
	for id in world.blocks.parts:
		var polygons: Array = world.blocks.parts[id]
		if polygons.size() != 1 or polygons[0].size() < 4:
			failures.append("Curb outline missing or split at " + id)
	var tones := {}
	var mapped_lights := 0
	var patches := 0
	for c in world.chunks.values():
		for name in world.ROOF_TONES:
			if not c.tris.get(name, []).is_empty(): tones[name] = true
		patches += c.inst.get("light_pool", []).size()
		mapped_lights += c.inst.get("arm_light", []).size() + c.inst.get("el_light", []).size()
	if patches != (0 if world.daysky else mapped_lights): failures.append("Street light pools")
	if tones.size() != 3: failures.append("Incomplete roof tones")
	if mapped_lights < 400: failures.append("Missing street light inventory")
	var ev := InputEventKey.new()
	ev.keycode = KEY_F3
	ev.pressed = true
	main._input(ev)
	if not main.meter or not main.meter.visible: failures.append("Show meter")
	main._input(ev)
	if main.meter and main.meter.visible: failures.append("Hide meter")
	var player = level.player
	player.set_physics_process(false)
	player.set_process(false)
	player.collision_mask = 1
	for name in STARTS:
		var p: Vector3 = STARTS[name]
		world.focus = p
		world._stream(true)
		player.global_position = p
		await physics_frame
		await physics_frame
		if not player.test_move(player.global_transform, Vector3.DOWN * 0.6):
			failures.append(name + " missing floor")
		for d in [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]:
			if player.test_move(player.global_transform, d * 1.2):
				failures.append(name + " blocked " + str(d))
	print("City launch points and F3. Failures ", failures)
	main.queue_free()
	var end := Time.get_ticks_msec()+400
	while Time.get_ticks_msec()<end: await process_frame
	quit(0 if failures.is_empty() else 1)
