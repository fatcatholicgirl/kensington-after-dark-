## godot --headless --fixed-fps 60 -s tools/check_audio.gd -- --mode=open --savedir=audio_check --god
extends SceneTree
const SETTINGS = preload("res://scripts/game/settings.gd")
var failures := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--mode=open" in args and "--savedir=audio_check" in args and "--god" in args):
		quit(2)
		return
	var main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	var level = main.level
	var audio = level.audio
	var player = level.player
	level.set_process(false)
	player.set_physics_process(false)
	player.set_process(false)
	var total := 0
	for key in audio.takes:
		var clips: Array = audio.takes[key]
		for clip in clips:
			check(clip.mix_rate == 44100 and clip.get_length() > (.025 if key == "ui" else .05), key + " PCM length/rate")
			total += 1
		if clips.size() > 1:
			var last = audio._pick(key)
			for i in 16:
				var current = audio._pick(key)
				check(current != last, key + " repeated take")
				last = current
	check(total == 119 and audio.streams.size() == 47, "incomplete bank")
	for n in ["city_loop", "rain_loop"]:
		var bed = audio.streams[n]
		check(bed.stereo and bed.loop_end * 4 == bed.data.size(), n + " loop boundaries")
	for weapon in ["mp5", "glock"]:
		check(audio.streams[weapon + "_quiet"].get_length() > .3, weapon + " suppressor")
	SETTINGS.ensure_buses()
	SETTINGS.ensure_buses()
	check(AudioServer.get_bus_effect_count(0) == 1 and AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter, "master ceiling")
	for bus in ["Inside", "Obstructed", "UnderEl"]:
		var id := AudioServer.get_bus_index(bus)
		check(AudioServer.get_bus_send(id) == "SFX" and AudioServer.get_bus_effect_count(id) == 1, bus + " routing")
	var original: float = SETTINGS.vol.sfx
	SETTINGS.vol.sfx = 0
	SETTINGS.apply()
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "effects slider")
	SETTINGS.vol.sfx = original
	SETTINGS.apply()
	check(audio.city != null and (audio.rain == null) == ("--daysky" in args), "weather")
	var f: Dictionary = level.world.W.el_frame
	player.global_position = Vector3(f.a[0], 0.1, f.a[1])
	audio._update_listener()
	check(audio.room_bus == "UnderEl", "under viaduct")
	var el = level.world.transit
	el.clock = 23.
	el._physics_process(.016)
	player.global_position = el.trains[0].body.global_position - Vector3.UP*11.
	audio._update_listener()
	audio._physics_process(.016)
	check(audio.rail[0].playing and not audio.rail[1].playing, "only the nearby train sounds")
	check(audio.rail[0].global_position.is_equal_approx(el.trains[0].body.global_position), "rail position")
	el.clock = 1.
	el._physics_process(.016)
	audio._physics_process(1.)
	check(not audio.rail[0].playing, "quiet at stop")
	var id := "K-014-C"
	level.world.prov(id).park(id)
	main.enter_raid(id, "KICK")
	await physics_frame
	await physics_frame
	var raid = level.raid
	player.global_position = raid.G(raid.stash_pos)
	audio._update_listener()
	check(audio.room_bus == "Inside", "indoor routing")
	var street: Vector3 = raid.G(Vector3(0, 1, 3))
	audio.play3d("fal_shot", street)
	check(audio.pool3d.any(func(v): return v.bus == "Obstructed"), "outside shot through wall")
	audio.footstep(player.global_position, -3)
	check(audio.pool3d.any(func(v): return v.stream in audio.takes.step_wood or v.stream in audio.takes.step_street), "indoor footfall")
	player.global_position = street
	audio._update_listener()
	check(not audio.indoors, "exit routing")
	main.queue_free()
	# Dummy audio advances on a separate clock, even with --fixed-fps.
	var finish := Time.get_ticks_msec() + 275
	while Time.get_ticks_msec() < finish: await process_frame
	print("Audio checks %s takes. Failures %s" % [total, failures])
	quit(0 if failures.is_empty() else 1)
