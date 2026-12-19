## godot --headless --fixed-fps 60 -s tools/check_fps.gd -- --mode=open --savedir=fps_check --meter --highfps=2
extends SceneTree

const SCALE = preload("res://scripts/game/render_scale.gd")
var fail := []

func _initialize() -> void:
	run.call_deferred()

func _drive(control, frames: int, ms: float) -> void:
	for i in frames: control.sample(ms)

func _test_scale() -> void:
	var control = SCALE.new()
	control.reset()
	_drive(control, 180, 1000.0 / 72.0)
	if control.step != SCALE.BASE: fail.append("stable target")
	control.sample(580.0)
	_drive(control, 10, 30.0)
	if control.step != SCALE.BASE: fail.append("transient stall")
	_drive(control, 360, 25.0)
	if control.step != 0: fail.append("lower bound")
	_drive(control, 100, 7.0)
	if control.step != 0: fail.append("cooldown")
	_drive(control, 4000, 7.0)
	if control.step != SCALE.HEIGHTS.size() - 1: fail.append("upper bound")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in ["--mode=open", "--savedir=fps_check", "--meter", "--highfps=2"]:
		if arg not in args:
			quit(2)
			return
	_test_scale()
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
	for i in [2, 3, 4, 0, 1, 2]:
		var world_detail: int = i if i <= 2 else 0
		if m.detail_index != i: fail.append("F4 or Alt+F4")
		if m.cam.far != [300.0, 190.0, 148.0][world_detail]: fail.append("camera")
		if m.svp.scaling_3d_scale != [1.0, 1.0, 0.75][world_detail]: fail.append("3D scale")
		var expected := Vector2i(1280,720) if i == 4 else Vector2i(854,480)
		if m.svp.size != expected or not m.meter.visible: fail.append("output")
		if w.active_lamps != [8, 4, 2][world_detail] or m.level.rain_node.amount != [500, 300, 150][world_detail]: fail.append("weather")
		if w.live.size() != loaded or w.R_LOAD != 165.0: fail.append("streaming")
		if i == 3:
			for step in SCALE.HEIGHTS.size():
				m.adaptive.step = step
				m._render_size()
				if roundi(m.svp.size.y * m.svp.scaling_3d_scale) != SCALE.HEIGHTS[step]:
					fail.append("auto height")
				if not (m.cl.scale * m.hud.size).is_equal_approx(Vector2(m.svp.size)):
					fail.append("HUD alignment")
		m._input(key)
	# Compare incremental streaming to a full radius scan on a walk and a
	# teleport. Force a scan only at the very end to drain any backlog.
	m.level.set_process(false)
	var start: Vector3 = w.focus
	var expected: Array = w.live.keys()
	for offset in [0.0, 0.05, 0.7, 1.0, 4.0, 8.0, 14.0, 21.0, 53.0, 150.0, 150.0, 150.0, 150.0, 150.0, 0.0]:
		w.focus = start + Vector3(offset, 0, 0)
		var fs: Array = w.stream_foci()
		var near: Array = []
		for k in w.chunks:
			var d: float = w._dmin(w.chunk_centers[k], fs)
			if k in expected:
				if d > w.R_DROP: expected.erase(k)
			elif d < w.R_LOAD:
				near.append([d,k])
		near.sort_custom(func(a,b): return a[0] < b[0])
		if not near.is_empty(): expected.append(near[0][1])
		w._stream()
		if w.live.size() != expected.size() or not w.live.has_all(expected):
			fail.append("stream radius at %s" % offset)
	w._stream(true)
	print("F4, Alt+F4, Auto, HUD and streaming. Failures ", fail)
	quit(0 if fail.is_empty() else 1)
