## godot --headless --fixed-fps 60 -s tools/check_fps.gd -- --mode=open --savedir=fps_check --meter --highfps=2
extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in ["--mode=open", "--savedir=fps_check", "--meter", "--highfps=2"]:
		if arg not in args:
			quit(2)
			return
	var m = load("res://game.tscn").instantiate()
	root.add_child(m)
	while not m.level or not m.level.player: await process_frame
	var w = m.level.world
	var loaded: int = w.live.size()
	var key := InputEventKey.new()
	key.keycode = KEY_F4
	key.pressed = true
	key.alt_pressed = true
	m._input(key)
	key.alt_pressed = false
	var fail := []
	for i in [2, 0, 1, 2]:
		if m.detail_index != i: fail.append("F4")
		if m.cam.far != [300.0, 190.0, 148.0][i]: fail.append("camera")
		if m.svp.scaling_3d_scale != [1.0, 1.0, 0.75][i]: fail.append("3D scale")
		if m.svp.size != Vector2i(854, 480) or not m.meter.visible: fail.append("HUD")
		if w.active_lamps != [8, 4, 2][i] or m.level.rain_node.amount != [500, 300, 150][i]: fail.append("weather")
		if w.live.size() != loaded or w.R_LOAD != 165.0: fail.append("streaming")
		m._input(key)
	print("F4 presets, Alt+F4, HUD and streaming. Failures ", fail)
	quit(0 if fail.is_empty() else 1)
