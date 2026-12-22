## Test both launches in one clean, temporary user directory.
## export HOME=$(mktemp -d) XDG_DATA_HOME=$(mktemp -d)
## Repeat the following command with --reload appended to verify persistence.
## godot --headless --fixed-fps 60 -s tools/check_graphics.gd -- --mode=open --savedir=graphics_check --god
extends SceneTree

const G = preload("res://scripts/game/graphics_settings.gd")
const AUDIO = preload("res://scripts/game/settings.gd")
var main
var errors := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: errors.append(label)

func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	main._input(e)

func pad(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	main._input(e)

func mouse(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = main._svp_to_win(pos)
	e.pressed = true
	main._input(e)
	e.pressed = false
	main._input(e)

func draw_page(name: String) -> void:
	for i in 3: await process_frame
	if OS.has_environment("KAD_MENU_SHOTS") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(OS.get_environment("KAD_MENU_SHOTS").path_join(name + ".jpg"), 0.96)

func check_saved() -> void:
	check(main.graphics.world_detail == 1 and main.cam.far == 190.0, "world detail")
	check(main.svp.size == Vector2i(1280,720) and main.detail_index == -1, "custom resolution")
	check(main.svp.msaa_3d == Viewport.MSAA_2X, "MSAA")
	check(Engine.max_fps == 30 and main.adaptive.target == 30.0, "cap")
	check(main.graphics.vsync == DisplayServer.VSYNC_DISABLED, "V-Sync")
	check(main.meter and main.meter.visible, "counter")
	check(is_equal_approx(AUDIO.vol.voice, 0.25), "independent audio")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--savedir=graphics_check" not in args or "--mode=open" not in args or "--god" not in args:
		quit(2)
		return
	main = load("res://game.tscn").instantiate()
	root.add_child(main)
	while not main.level or not main.level.player: await process_frame
	for i in 7: await process_frame
	var hud = main.hud
	if "--reload" in args:
		check_saved()
		main._menu_enter()
		main._menu_pick(3)
		pad(JOY_BUTTON_A)
		check(main.menu_on and hud.opts_graphics and not paused, "title settings")
		await draw_page("title")
		check(hud.opts_sel == 0, "pad focus")
		key(KEY_UP)
		key(KEY_UP)
		key(KEY_ENTER)
		check(main.graphics.value(G.Row.PRESET) == "Full" and main.svp.size.y == 480, "reset preset")
		check(Engine.max_fps == 0 and not main.meter.visible, "reset display")
		check(is_equal_approx(AUDIO.vol.voice, 0.25), "reset kept voice level")
		key(KEY_ESCAPE)
		key(KEY_ESCAPE)
		check(main.menu_on and not hud.opts_on, "return to title")
	else:
		key(KEY_ESCAPE)
		await draw_page("pause")
		check(hud.opts_on and paused and not main.level.player.input_enabled, "pause")
		check(hud.opts_sel == 0, "initial keyboard focus")
		mouse(hud.opts_bars[3].position + Vector2(37.5,4))
		check(is_equal_approx(AUDIO.vol.voice, 0.25), "audio slider")
		mouse(hud.opts_rects[0].get_center())
		await draw_page("graphics")
		check(paused and hud.opts_graphics and hud.opts_rows() == 10, "mouse open graphics")
		var preset: Rect2 = hud.opts_rects[0]
		mouse(preset.end - Vector2(20,14))
		check(main.detail_index == 1, "right arrow")
		mouse(preset.end - Vector2(160,14))
		check(main.detail_index == 0, "left arrow")
		key(KEY_LEFT)
		check(main.detail_index == 4 and main.svp.size.y == 720, "HD")
		await draw_page("hd")
		pad(JOY_BUTTON_DPAD_DOWN)
		pad(JOY_BUTTON_DPAD_RIGHT)
		check(main.svp.size == Vector2i(1600,900), "900p")
		key(KEY_RIGHT)
		check(main.svp.size == Vector2i(1920,1080), "1080p")
		check((main.cl.scale * hud.size).is_equal_approx(Vector2(main.svp.size)), "HUD scale")
		await draw_page("fullhd")
		key(KEY_LEFT)
		key(KEY_LEFT)
		mouse(hud.opts_rects[G.Row.WORLD].get_center(), MOUSE_BUTTON_WHEEL_UP)
		for row in [G.Row.MSAA, G.Row.VSYNC, G.Row.LIMIT]:
			key(KEY_DOWN)
			key(KEY_RIGHT)
		key(KEY_DOWN)
		var old: bool = main.graphics.fullscreen
		key(KEY_ENTER)
		await draw_page("screen")
		check(main.graphics.fullscreen != old, "display mode")
		key(KEY_ENTER)
		key(KEY_DOWN)
		pad(JOY_BUTTON_A)
		await draw_page("custom")
		check_saved()
		for fps in [30, 60, 72]:
			main.adaptive.reset()
			main.adaptive.set_ceiling(fps)
			for i in 480: main.adaptive.sample(1000.0 / fps)
			check(main.adaptive.step > main.SCALE.BASE, "recover quality at %d FPS" % fps)
		pad(JOY_BUTTON_B)
		check(paused and hud.opts_on and not hud.opts_graphics, "back keeps pause")
		key(KEY_ESCAPE)
		check(not paused and not hud.opts_on and main.level.player.input_enabled, "resume")
		pad(JOY_BUTTON_START)
		pad(JOY_BUTTON_A)
		check(hud.opts_graphics and paused, "pad reopen")
		key(KEY_ESCAPE)
		key(KEY_ESCAPE)
	print("Graphics menu. Failures ", errors)
	main.queue_free()
	for i in 5: await process_frame
	quit(0 if errors.is_empty() else 1)
