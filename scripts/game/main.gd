## Entry point for PLAY / RANGE / FEEL_TEST. Renders the 3D world + HUD into an 854x480 (16:9) SubViewport shown
## nearest-neighbour scaled in the window (PS2-style pixels, cheap on Intel HD 630). Fixed 60 Hz physics with
## physics interpolation; input is forwarded to the game immediately in _input for low latency.
## Args (after --):  --mode=mission|range  --demo=<loco|vault|aim_fire|reload|cover|melee|mission|dps>
##                   (--mode=raid: AF-5 row-house CQB raid, --demo=raid bot run; F9 in game swaps mission <-> raid)
##                   (--mode=open: AF-7 open-world Kensington; --mode=menu: title menu over the open world;
##                    --walk: bot jogs the El corridor end to end; --showmap: open the territory map; --aerial=x,z,h,yaw,pitch)
##                   --cam=side  --perftest=<sec>  --feeltest  --novsync  --god
extends Node

const LEVEL = preload("res://scripts/game/level.gd")
const HUD = preload("res://scripts/game/game_hud.gd")
const BOT = preload("res://scripts/game/bot.gd")
const PROF = preload("res://scripts/game/prof.gd")
const VR = preload("res://scripts/view_res.gd")

var svp: SubViewport
var view: TextureRect
var cam: Camera3D
var level
var hud
var cl: CanvasLayer
var mode := "mission"
var args := {}
var frame_ms: Array = []
const GRAPHICS = preload("res://scripts/game/graphics_settings.gd")
const Gfx = GRAPHICS.Row
var graphics := GRAPHICS.new()
const SCALE = preload("res://scripts/game/render_scale.gd")
var adaptive := SCALE.new()
var detail_index: int:
	get: return graphics.preset_index()
var meter: Label
var meter_samples := 0
var meter_ms := 0.0
var latency_ms: Array = []
var perf_log: Array = []
var prof_proc: Array = []
var prof_phys: Array = []
var prof_gpu: Array = []
var prof_rcpu: Array = []
var last_us := 0
var t_run := 0.0
var side_cam := false
var feel := {}
var menu_on := false
const WORLD = preload("res://scripts/game/world.gd")
const SET = preload("res://scripts/game/settings.gd")
const RAID = preload("res://scripts/game/raid.gd")
const RAIDS = preload("res://scripts/game/raids.gd")
var raid_busy := false        # t91u: a fade-load to / from a row-house raid is running
var from_raid := false        # the open world being rebuilt is a return from a raid (skip --at / --continue)
var raidgo_t := -1.0
var raidseq_i := 0
var raidseq_t := -100.0
var opts_drag := -1          # slider being dragged with the mouse
var opts_pointer := Vector2.ZERO
var prev_t := 0.0
var prev_p: AudioStreamPlayer
const NET = preload("res://scripts/game/net.gd")
var coop_ip_mem := ""
var net                       # t96u co-op session node ("Net"): role "" = single-player

func _arg(k: String, def := "") -> String:
	return str(args.get(k, def))

func _exit_tree() -> void:
	preload("res://scripts/assets.gd").clear_cache()    # t93u: release-export quit crash fix (see assets.gd)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv = a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("seed"):
		seed(int(args["seed"]))
	if args.has("join"): args["mode"] = "menu"           # t96u: --join=ip[:port] connects from the title menu
	if args.has("host") and not args.has("mode"): args["mode"] = "open"
	if OS.has_feature("playtest"):        # friend playtest export: no launcher args -> title menu, fullscreen
		if not args.has("mode"): args["mode"] = "menu"
		DisplayServer.window_set_title("Kensington: After Dark (playtest)")
	mode = _arg("mode", "mission")
	_save_redirect()
	if mode == "raid" and args.has("raidblock"):      # t91u test hook: one block's raid variant, standalone
		RAID.cfg = RAIDS.entry(_arg("raidblock"))
		if args.has("raiddead"): RAID.cfg["dead"] = Array(_arg("raiddead").split(",")).map(func(x): return int(x))
	if mode == "raid" and args.has("raidmis"):        # t130u test hook: a block-mission interior in the old stand-alone raid scene
		var mid := String(_arg("raidmis")); var ml: Dictionary = RAID.layouts().get(mid, {})
		RAID.cfg = {"id": mid, "lay_id": mid, "mtype": String(ml.get("mission", "")), "tier": int(ml.get("tier", 2)), "wall": "wp_green",
			"dead": [], "how": "BREACH", "world": true, "coop": false, "timer": 0.0, "title": "", "street": "",
			"entry_door": "front", "traps": {}}
	SET.load_apply()
	graphics.load_options(args)
	process_mode = Node.PROCESS_MODE_ALWAYS     # pause menu keeps running; the level itself is PAUSABLE
	prev_p = AudioStreamPlayer.new(); add_child(prev_p)
	net = NET.new(); net.name = "Net"; net.main = self; add_child(net)
	if mode == "menu":
		mode = "open"
		menu_on = true
	preload("res://scripts/assets.gd").share = true
	side_cam = _arg("cam") == "side"
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 4
	get_tree().physics_interpolation = true
	Input.use_accumulated_input = false
	_apply_display()
	_input_map()
	svp = SubViewport.new()
	svp.use_occlusion_culling = not args.has("noocclusion")
	svp.size = VR.SVP
	if args.has("bigshot"):
		svp.size = VR.SVP * 2      # overview renders only (HUD hidden)
	if args.has("shot32"):
		svp.size = Vector2i(1024, 683)     # t112u test hook: 3:2 frames to compare with the owner's K&A reference photos (HUD hidden)
	svp.msaa_3d = graphics.msaa
	svp.audio_listener_enable_3d = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svp.physics_object_picking = false
	add_child(svp)
	var bg = ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	view = TextureRect.new()
	view.texture = svp.get_texture()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	_build()
	if args.has("host"):
		net.host(NET.PORT if _arg("host") == "1" else int(_arg("host")))
		if args.has("coopbot"): level.player.bot = NET.CoopBot.new(net, _arg("coopbot") == "hold")
	if args.has("join"):
		_coop_join_addr(_arg("join"))
	if args.has("perftest"):
		RenderingServer.viewport_set_measure_render_time(svp.get_viewport_rid(), true)
	RenderingServer.frame_post_draw.connect(_post_draw)
	last_us = Time.get_ticks_usec()

## t98u save safety: only a plain launch (--mode / --windowed / --fullscreen) may touch the real save. Every test / bot /
## co-op CLI run writes to user://testsave[_NAME]/ instead (--savedir=NAME picks the folder).
const USER_ARGS := ["mode", "windowed", "fullscreen", "meter", "highfps"]
func _save_redirect() -> void:
	var test := args.has("savedir")
	for k in args:
		if not USER_ARGS.has(k): test = true
	if not test: return
	var W = preload("res://scripts/game/world.gd")
	var dir := "user://testsave" + (("_" + _arg("savedir")) if args.has("savedir") and _arg("savedir") != "1" else "")
	W.SAVE_DIR = dir
	W.SAVE = dir + "/kad_save_v3.json"
	print("SAVEPATH ", ProjectSettings.globalize_path(W.SAVE))

func _input_map() -> void:
	var defs = {
		"fwd": [KEY_W, JOY_AXIS_LEFT_Y, -1], "back": [KEY_S, JOY_AXIS_LEFT_Y, 1], "left": [KEY_A, JOY_AXIS_LEFT_X, -1], "right": [KEY_D, JOY_AXIS_LEFT_X, 1],
		"frag": [KEY_H, JOY_BUTTON_DPAD_DOWN],
		"lure": [KEY_B, JOY_BUTTON_BACK],
		"fire": [MOUSE_BUTTON_LEFT, JOY_AXIS_TRIGGER_RIGHT, 1], "aim": [MOUSE_BUTTON_RIGHT, JOY_AXIS_TRIGGER_LEFT, 1],
		"reload": [KEY_R, JOY_BUTTON_X], "jump": [KEY_SPACE, JOY_BUTTON_A], "crouch": [KEY_C, JOY_BUTTON_B], "sprint": [KEY_SHIFT, JOY_BUTTON_LEFT_STICK],
		"cover": [KEY_Q, JOY_BUTTON_LEFT_SHOULDER], "shoulder": [KEY_E, JOY_BUTTON_RIGHT_STICK], "melee": [KEY_F, JOY_BUTTON_RIGHT_SHOULDER],
		"w1": [KEY_1], "w2": [KEY_2], "w3": [KEY_3], "wnext": [MOUSE_BUTTON_WHEEL_DOWN, JOY_BUTTON_Y], "wprev": [MOUSE_BUTTON_WHEEL_UP],
		"restart": [KEY_ENTER, JOY_BUTTON_START], "toggle_fight": [KEY_T], "use": [KEY_G, JOY_BUTTON_DPAD_UP],
		"lean_l": [KEY_Z, JOY_BUTTON_DPAD_LEFT], "lean_r": [KEY_X, JOY_BUTTON_DPAD_RIGHT],      # t161u: hold to lean / peek
	}
	for act in defs:
		if InputMap.has_action(act):
			InputMap.erase_action(act)
		InputMap.add_action(act, 0.4 if act == "fire" else 0.2)
		var d: Array = defs[act]
		var e0 = d[0]
		if act in ["fire", "aim", "wnext", "wprev"]:
			var mb = InputEventMouseButton.new(); mb.button_index = e0; InputMap.action_add_event(act, mb)
		else:
			var k = InputEventKey.new(); k.physical_keycode = e0; InputMap.action_add_event(act, k)
		if d.size() == 3:
			var ja = InputEventJoypadMotion.new(); ja.axis = d[1]; ja.axis_value = d[2]; InputMap.action_add_event(act, ja)
		elif d.size() == 2:
			var jb = InputEventJoypadButton.new(); jb.button_index = d[1]; InputMap.action_add_event(act, jb)
	var k2 = InputEventKey.new(); k2.physical_keycode = KEY_V; InputMap.action_add_event("melee", k2)
	var k3 = InputEventKey.new(); k3.physical_keycode = KEY_CTRL; InputMap.action_add_event("crouch", k3)
	var k4 = InputEventKey.new(); k4.physical_keycode = KEY_R; InputMap.action_add_event("restart", k4)
	var toss := InputEventMouseButton.new()
	toss.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event("lure", toss)

func _build() -> void:
	if net: net.on_rebuild_begin()        # t98u: partner puppets / ghosts live in the level
	if level:
		level.queue_free()
		cl.queue_free()
		await get_tree().process_frame
	cam = Camera3D.new() if cam == null else cam
	if cam.get_parent() == null:
		svp.add_child(cam)
	cam.current = true
	cam.keep_aspect = Camera3D.KEEP_HEIGHT  # Hor+: same vertical FOV, wider horizontal at 16:9
	cam.near = 0.05
	cam.far = 300.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cl = CanvasLayer.new()
	cl.scale = Vector2(svp.size) / Vector2(VR.SVP)     # 1A.3: HUD keeps its 854x480 layout when the view renders at 2x (--bigshot shots)
	svp.add_child(cl)
	hud = HUD.new()
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.size = Vector2(VR.SVP)
	cl.add_child(hud)
	hud.set_deferred("size", Vector2(VR.SVP))
	level = LEVEL.new()
	level.main = self
	level.net = net
	level.old_look = args.has("lookold")
	level.flat_sky = args.has("flatsky")
	level.look_c13 = args.has("lookc13")
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	svp.add_child(level)
	level.build(mode, cam, hud)
	_apply_detail()
	level.god = args.has("god")
	if args.has("abl"):
		_ablate(_arg("abl").split(","))
	if args.has("demo"):
		level.player.bot = BOT.new(_arg("demo"))
		level.god = true
		if _arg("demo") == "dps":
			_dps_setup()
		# put the demo next to the thing it demonstrates (range layout): low wall at z=-19.5 (x 2.5..5.5),
		# 10 m dummy at (-3, 0, -10)
		var starts = {"fluid": Vector3(3.6, 0, -17.6), "vault": Vector3(3.4, 0, -15.6), "cover": Vector3(3.6, 0, -17.6), "melee": Vector3(-3.0, 0, -6.4)}
		if mode == "range" and starts.has(_arg("demo")):
			var pl = level.player
			pl.global_position = starts[_arg("demo")]
			pl.yaw = 0.0
			pl.snap_face()
			pl.reset_physics_interpolation()
		if args.has("nogod"):
			level.god = false        # c16: validate the AI honestly (player can die)
	elif args.has("feeltest"):
		level.player.bot = BOT.new("dps")
		level.god = true
		_dps_setup()
	elif mode == "open" and menu_on:
		_menu_enter()
	elif mode == "open" and args.has("audit"):
		_run_audit()
	elif mode == "open" and args.has("walk"):
		level.world.start_walk(_arg("walk") if _arg("walk") in ["grid", "curb"] else "el")
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if mode == "open" and args.has("continue") and not from_raid and net.role != "client":
		level.world.load_game()
	if mode == "open" and args.has("aerial"):
		var a = _arg("aerial").split(",")
		level.cam_override = true
		hud.visible = false
		level.world.aerial = [float(a[0]), float(a[1]), float(a[2]), float(a[3]) if a.size() > 3 else 0.0, float(a[4]) if a.size() > 4 else -60.0]
		if a.size() > 5: level.world.aerial.append(float(a[5]))     # t111u: optional fov
	if mode == "open" and args.has("at") and not from_raid and net.role != "client":
		var q = _arg("at").split(",")
		level.player.global_position = Vector3(float(q[0]), float(q[3]) if q.size() > 3 else 0.05, float(q[1]))
		level.player.yaw = deg_to_rad(float(q[2])) if q.size() > 2 else level.player.yaw
		level.player.snap_face()
		level.player.reset_physics_interpolation()
		for s in level.squad:
			s.global_position = level.player.global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
			s.reset_physics_interpolation()
		level.world.focus = level.player.global_position
		level.world._stream(true)
	if mode == "open" and args.has("pitch") and not from_raid and net.role != "client":     # t106u test hook: camera pitch in degrees (+ = look up)
		level.player.pitch = deg_to_rad(float(_arg("pitch")))
	if args.has("nohud") and hud: hud.visible = false     # t106u test hook: clean screenshots
	if mode == "open" and args.has("atsh") and not from_raid and net.role != "client":     # t96u test hook: stand 14 m out front of a stronghold
		var SH = level.world.strong
		var ash: Array = _arg("atsh").split(":")
		var s0 = SH.by_id[ash[0]]
		var fr: Array = SH._front(s0)
		var fp: Vector3 = fr[0] + fr[1] * (float(ash[1]) if ash.size() > 1 else 14.0)
		var v: Vector3 = Vector3(s0.anchor[0], 0, s0.anchor[1]) - fp
		level.player.global_position = fp + Vector3(0, 0.05, 0)
		level.player.yaw = atan2(-v.x, -v.z)
		level.player.snap_face()
		level.player.reset_physics_interpolation()
		for s in level.squad:
			s.global_position = level.player.global_position - v.normalized() * 2.5 + Vector3(randf_range(-1.5, 1.5), 0, 0)
			s.reset_physics_interpolation()
		level.world.focus = level.player.global_position
		level.world._stream(true)
	if mode == "open" and args.has("atmis") and not from_raid and net.role != "client":     # t108u test hook: stand out front of a block mission
		var MSx = level.world.missions
		var am: Array = _arg("atmis").split(":")
		var mm = MSx.by_id[am[0]]
		var mf: Vector3 = MSx._f(mm) if mm.has("door") else Vector3(cos(float(mm.car[2])), 0, -sin(float(mm.car[2])))   # courier: back off along the street, not across it
		var mp: Vector3 = MSx.door_pos(mm) + mf * (float(am[1]) if am.size() > 1 else 6.0)
		if not mm.has("door"): mp += Vector3(mm.out[0], 0, mm.out[1]) * 1.5
		if am.size() > 2: mp += Vector3(-mf.z, 0, mf.x) * float(am[2])      # optional sideways offset (screenshots), still facing the marker
		level.player.global_position = mp + Vector3(0, 0.1, 0)
		var lk: Vector3 = mp - MSx.door_pos(mm)
		level.player.yaw = atan2(lk.x, lk.z)
		level.player.snap_face()
		level.player.reset_physics_interpolation()
		for s in level.squad:
			s.global_position = level.player.global_position + mf * 2.0 + Vector3(randf_range(-1.5, 1.5), 0, 0)
			s.reset_physics_interpolation()
		level.world.focus = level.player.global_position
		level.world._stream(true)
	if mode == "raid" and args.has("raidbot") and net.role == "" and level.player.bot == null:
		level.player.bot = BOT.new("raid")
		level.god = args.has("god")
	if mode == "open" and args.has("showmap"):
		hud.map_open = true
	if args.has("optsshot"):        # screenshot / test hook: open the pause menu at start, optionally select a row
		_opts_open(false)
		hud.opts_sel = int(_arg("optsshot", "0"))
	if net:
		net.on_rebuild_end()
		# co-op test bots survive raid fade-loads (--coopbot; host --coopraidbot runs the AF-5 raid route inside)
		if net.role != "" and args.has("coopbot") and not menu_on and level.player.bot == null:
			if mode == "raid" and net.is_host() and args.has("coopraidbot"):
				if args.has("coopraidbot_at"):      # test: the host waits in the stack so the CLIENT fires the breach
					level.player.bot = NET.CoopBot.new(net, true)
					var lv = level
					get_tree().create_timer(float(_arg("coopraidbot_at"))).timeout.connect(func(): if is_instance_valid(lv) and lv == level and lv.raid: lv.player.bot = BOT.new("raid"))
				else: level.player.bot = BOT.new("raid")
			else: level.player.bot = NET.CoopBot.new(net, _arg("coopbot") == "hold")

# ------------------------------------------------------------------ AF-7 main menu (title over a slow fly-by of the El)
func _menu_enter() -> void:
	menu_on = true
	level.cam_override = true
	level.player.input_enabled = false
	level.player.visible = false
	for s in level.squad: s.visible = false
	hud.menu_on = true
	hud.menu_has_save = WORLD.has_save()
	hud.menu_sel = 1 if hud.menu_has_save else 0
	hud.coop_ip = coop_ip_mem if coop_ip_mem != "" else _arg("join", "")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _menu_pick(i: int) -> void:
	if i == 1 and not hud.menu_has_save:
		return
	if i == 2:                       # t96u: CO-OP submenu (host / join)
		hud.coop_on = true; hud.coop_sel = 0
		return
	if i == 3:
		_opts_open(true)
		return
	if i == 4:
		get_tree().quit()
		return
	menu_on = false
	hud.menu_on = false
	level.cam_override = false
	level.player.input_enabled = true
	level.player.visible = true
	for s in level.squad: s.visible = true
	if i == 0:
		WORLD.wipe_save()
		level.world.save_game()
		hud.say("LOWER KENSINGTON", 3.0)
	else:
		level.world.load_game()
		hud.say("WELCOME BACK", 2.5)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _svp_pos(p: Vector2) -> Vector2:
	var ws = Vector2(get_viewport().get_visible_rect().size)
	var sc = min(ws.x / VR.SVP.x, ws.y / VR.SVP.y)
	var off = (ws - Vector2(VR.SVP) * sc) * 0.5
	return (p - off) / sc

func _menu_input(ev: InputEvent) -> void:
	if hud.coop_on:
		_coop_input(ev)
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_UP, KEY_W:
				hud.menu_sel = (hud.menu_sel + 4) % 5
				if hud.menu_sel == 1 and not hud.menu_has_save: hud.menu_sel = 0
			KEY_DOWN, KEY_S:
				hud.menu_sel = (hud.menu_sel + 1) % 5
				if hud.menu_sel == 1 and not hud.menu_has_save: hud.menu_sel = 2
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_menu_pick(hud.menu_sel)
			KEY_ESCAPE:
				get_tree().quit()
	elif ev is InputEventMouseMotion or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		var q = _svp_pos(ev.position)
		for i in hud.menu_rects.size():
			if (hud.menu_rects[i] as Rect2).has_point(q) and (i != 1 or hud.menu_has_save):
				hud.menu_sel = i
				if ev is InputEventMouseButton: _menu_pick(i)
	elif ev is InputEventJoypadButton and ev.pressed:
		if ev.button_index == JOY_BUTTON_A: _menu_pick(hud.menu_sel)
		elif ev.button_index == JOY_BUTTON_DPAD_DOWN:
			hud.menu_sel = (hud.menu_sel + 1) % 5
			if hud.menu_sel == 1 and not hud.menu_has_save: hud.menu_sel = 2
		elif ev.button_index == JOY_BUTTON_DPAD_UP:
			hud.menu_sel = (hud.menu_sel + 4) % 5
			if hud.menu_sel == 1 and not hud.menu_has_save: hud.menu_sel = 0

func _quit_save() -> void:
	if net and net.role == "client": return     # t96u: the client never saves
	if level and level.world and not menu_on and not args.has("walk") and not args.has("demo"):
		level.world.save_game()

# ------------------------------------------------------------------ PAUSE / SETTINGS overlay
## --audiotest: drive the pause menu with real input events (keys, pad, mouse) and print the bus state after each step
var at_step := -1
func _audiotest() -> void:
	var steps := [
		["esc", KEY_ESCAPE], ["down", KEY_DOWN], ["key", KEY_LEFT], ["key", KEY_LEFT], ["down", KEY_DOWN], ["key", KEY_RIGHT],
		["pad", JOY_BUTTON_DPAD_DOWN], ["pad", JOY_BUTTON_DPAD_LEFT], ["key", KEY_DOWN], ["wheel", MOUSE_BUTTON_WHEEL_DOWN],
		["mouse", 0.25], ["key", KEY_DOWN], ["key", KEY_ENTER], ["key", KEY_ENTER], ["esc", KEY_ESCAPE]]
	at_step += 1
	if at_step >= steps.size():
		print("ATEST done cfg=", FileAccess.get_file_as_string(SET.PATH).replace("\n", " | "))
		get_tree().quit(); return
	var st: Array = steps[at_step]
	var ev: InputEvent
	match st[0]:
		"esc", "key", "down":
			var k := InputEventKey.new(); k.keycode = st[1]; k.physical_keycode = st[1]; k.pressed = true; ev = k
		"pad":
			var j := InputEventJoypadButton.new(); j.button_index = st[1]; j.pressed = true; ev = j
		"wheel", "mouse":
			var r: Rect2 = hud.opts_rects[hud.opts_sel] if hud.opts_on else Rect2()
			var m := InputEventMouseButton.new(); m.pressed = true
			if st[0] == "wheel": m.button_index = st[1]; m.position = _svp_to_win(r.get_center())
			else:
				if hud.opts_sel - 1 not in range(hud.opts_bars.size()): return
				var b: Rect2 = hud.opts_bars[hud.opts_sel - 1]
				m.button_index = MOUSE_BUTTON_LEFT; m.position = _svp_to_win(b.position + Vector2(b.size.x * st[1], 4))
			ev = m
	Input.parse_input_event(ev)
	if st[0] == "mouse":
		var up := InputEventMouseButton.new(); up.button_index = MOUSE_BUTTON_LEFT; up.pressed = false; Input.parse_input_event(up)
	await get_tree().process_frame
	await get_tree().process_frame
	var vols := []
	for k in SET.KEYS: vols.append("%s=%d%%(%.1fdB)" % [k, int(round(SET.vol[k] * 100)), AudioServer.get_bus_volume_db(AudioServer.get_bus_index(SET.BUS[k]))])
	print("ATEST %d %s %s -> paused=%s menu=%s sel=%d %s mute=%s master_muted=%s" % [at_step, st[0], str(st[1]), get_tree().paused, hud.opts_on, hud.opts_sel, " ".join(vols), SET.mute, AudioServer.is_bus_mute(0)])

func _svp_to_win(p: Vector2) -> Vector2:
	var ws = Vector2(get_viewport().get_visible_rect().size)
	var sc = min(ws.x / VR.SVP.x, ws.y / VR.SVP.y)
	var off = (ws - Vector2(VR.SVP) * sc) * 0.5
	return p * sc + off

func _opts_open(from_title: bool) -> void:
	hud.opts_on = true; hud.opts_title = from_title
	_opts_page(false)
	if not from_title and level:
		if not (net and net.coop_live()): get_tree().paused = true     # t96u: co-op never freezes the shared world
		level.player.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _opts_page(show_graphics: bool) -> void:
	hud.opts_graphics = show_graphics
	hud.opts_sel = 0
	# Releasing mouse capture can send a motion event at the centre of the
	# screen. Only move keyboard / pad focus when the pointer really moves.
	opts_pointer = get_viewport().get_mouse_position()
	opts_drag = -1
	hud.opts_rects.clear()
	hud.opts_bars.clear()
	hud.queue_redraw()

func _opts_close() -> void:
	if hud.opts_graphics:
		_opts_page(false)
		return
	hud.opts_on = false; opts_drag = -1
	if hud.opts_title: return
	get_tree().paused = false
	if level and not hud.map_open: level.player.input_enabled = true
	if not args.has("demo"): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _preview(row: int) -> void:      # short sound on the bus being changed (plays while paused)
	if t_run - prev_t < 0.12 or level == null or level.audio == null: return
	prev_t = t_run
	var bus: String = ["SFX", "SFX", "Music", "Voice"][row]
	var st = level.audio.streams.get(["hitmarker", "hitmarker", "ui", "ui"][row])
	if row == 3:
		var vp: String = preload("res://scripts/assets.gd").res_or_exe("assets/voice/voice_01/08_combat_reactions/003.mp3")
		var vs := AudioStreamMP3.load_from_file(vp) if FileAccess.file_exists(vp) else null
		if vs and not (prev_p.playing and prev_p.bus == "Voice"): st = vs
		elif prev_p.playing and prev_p.bus == "Voice": return
	if st == null: return
	prev_p.bus = bus; prev_p.stream = st; prev_p.play()

func _opts_adjust(row: int, d: int) -> void:
	if hud.opts_graphics:
		if row < Gfx.RESET: _change_graphics(row, d)
	elif row in range(1, 5):
		var k: String = SET.KEYS[row - 1]
		SET.set_vol(k, float(SET.vol[k]) + 0.05 * d)
		_preview(row - 1)
	elif row == 5: SET.toggle_mute()
	elif row == 6: SET.cycle_device(d)

func _opts_activate(row: int) -> void:
	if hud.opts_graphics:
		if row == Gfx.BACK: _opts_close()
		else: _change_graphics(row, 1)
	elif row == 0: _opts_page(true)
	elif row in [5, 6]: _opts_adjust(row, 1)
	elif row == 7: _opts_close()
	elif row == 8:
		get_tree().paused = false
		_quit_save()
		get_tree().quit()

func _opts_bar_set(i: int, pos: Vector2) -> void:
	var b: Rect2 = hud.opts_bars[i]
	SET.set_vol(SET.KEYS[i], clampf((pos.x - b.position.x) / b.size.x, 0.0, 1.0))
	_preview(i)

func _opts_input(ev: InputEvent) -> void:
	var n: int = hud.opts_rows()
	if ev is InputEventKey and ev.pressed:
		match ev.keycode:
			KEY_UP, KEY_W: hud.opts_sel = (hud.opts_sel + n - 1) % n
			KEY_DOWN, KEY_S: hud.opts_sel = (hud.opts_sel + 1) % n
			KEY_LEFT, KEY_A: if not ev.echo or not hud.opts_graphics: _opts_adjust(hud.opts_sel, -1)
			KEY_RIGHT, KEY_D: if not ev.echo or not hud.opts_graphics: _opts_adjust(hud.opts_sel, 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: if not ev.echo: _opts_activate(hud.opts_sel)
			KEY_ESCAPE, KEY_P: if not ev.echo: _opts_close()
	elif ev is InputEventJoypadButton and ev.pressed:
		match ev.button_index:
			JOY_BUTTON_DPAD_UP: hud.opts_sel = (hud.opts_sel + n - 1) % n
			JOY_BUTTON_DPAD_DOWN: hud.opts_sel = (hud.opts_sel + 1) % n
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER: _opts_adjust(hud.opts_sel, -1)
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER: _opts_adjust(hud.opts_sel, 1)
			JOY_BUTTON_A: _opts_activate(hud.opts_sel)
			JOY_BUTTON_B, JOY_BUTTON_START: _opts_close()
	elif ev is InputEventJoypadMotion and absf(ev.axis_value) > 0.6 and t_run - prev_t > 0.18:
		if ev.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]: prev_t = t_run
		if ev.axis == JOY_AXIS_LEFT_Y: hud.opts_sel = (hud.opts_sel + (1 if ev.axis_value > 0 else n - 1)) % n
		elif ev.axis == JOY_AXIS_LEFT_X: _opts_adjust(hud.opts_sel, 1 if ev.axis_value > 0 else -1)
	elif ev is InputEventMouseMotion:
		if args.has("audiotest"): return          # the real desktop mouse must not steer the scripted test
		var q = _svp_pos(ev.position)
		if opts_drag >= 0: _opts_bar_set(opts_drag, q); return
		if ev.relative.is_zero_approx() or ev.position.distance_squared_to(opts_pointer) < 1.0: return
		opts_pointer = ev.position
		for i in hud.opts_rects.size():
			if (hud.opts_rects[i] as Rect2).has_point(q): hud.opts_sel = i
	elif ev is InputEventMouseButton:
		var q2 = _svp_pos(ev.position)
		if ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed: opts_drag = -1; return
		if not ev.pressed: return
		for i in hud.opts_rects.size():
			if not (hud.opts_rects[i] as Rect2).has_point(q2): continue
			hud.opts_sel = i
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP: _opts_adjust(i, 1)
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: _opts_adjust(i, -1)
			elif ev.button_index == MOUSE_BUTTON_LEFT:
				if hud.opts_graphics and i < Gfx.RESET:
					var center: float = hud.opts_rects[i].end.x - HUD.VALUE_INSET
					_opts_adjust(i, -1 if q2.x < center and q2.x >= center - 85 else 1)
				elif not hud.opts_graphics and i in range(1, 5):
					var b: Rect2 = hud.opts_bars[i - 1]
					if q2.x >= b.position.x - 8 and q2.x <= b.end.x + 8: opts_drag = i - 1; _opts_bar_set(i - 1, q2)
				else: _opts_activate(i)
			return

func _change_graphics(row: int, direction: int) -> void:
	graphics.adjust(row, direction)
	if row in [Gfx.SCREEN, Gfx.VSYNC, Gfx.LIMIT, Gfx.RESET]: _apply_display(row)
	if row == Gfx.METER: _apply_meter()
	if row in [Gfx.MSAA, Gfx.RESET]: svp.msaa_3d = graphics.msaa
	if row in [Gfx.PRESET, Gfx.RESOLUTION, Gfx.WORLD, Gfx.RESET]: _apply_detail()

func _apply_display(row := Gfx.RESET) -> void:
	var screen := DisplayServer.WINDOW_MODE_FULLSCREEN if graphics.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if row in [Gfx.SCREEN, Gfx.RESET] and DisplayServer.window_get_mode() != screen:
		DisplayServer.window_set_mode(screen)
	if row != Gfx.LIMIT: DisplayServer.window_set_vsync_mode(graphics.vsync)
	Engine.max_fps = graphics.limit
	var ceiling := float(graphics.limit)
	if graphics.vsync != DisplayServer.VSYNC_DISABLED and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		var hz := DisplayServer.screen_get_refresh_rate()
		if hz <= 0.0: hz = 60.0
		ceiling = minf(hz, ceiling) if ceiling > 0.0 else hz
	adaptive.set_ceiling(ceiling)
	if row == Gfx.RESET: _apply_meter()

func _apply_meter() -> void:
	if graphics.show_meter and not meter: _create_meter()
	if meter: meter.visible = graphics.show_meter

func _render_size() -> void:
	# Keep HUD layout at 854 x 480, including when HD increases the render target.
	if args.has("bigshot") or args.has("shot32"): return
	var h: int = graphics.resolution if graphics.resolution else SCALE.HEIGHTS[adaptive.step]
	var size := VR.SVP if h <= 480 else Vector2i(roundi(h * 16.0 / 9.0), h)
	if svp.size != size:
		svp.size = size
		cl.scale = Vector2(size) / Vector2(VR.SVP)
	svp.scaling_3d_scale = minf(1.0, float(h) / VR.SVP.y)

func _detail_label() -> String:
	var height := graphics.resolution if graphics.resolution else int(SCALE.HEIGHTS[adaptive.step])
	return "%s %dp" % [graphics.value(Gfx.PRESET), height]

func _apply_detail() -> void:
	adaptive.reset()
	_render_size()
	if level and level.world and not args.has("aerial"):
		var world_detail := graphics.world_detail
		cam.far = [300.0, 190.0, 148.0][world_detail]
		level.world.set_detail(world_detail)
	meter_ms = 0.0
	meter_samples = 0
	if meter: meter.text = _detail_label()
	print("DISPLAY ", _detail_label(), " scale=", svp.scaling_3d_scale,
		" far=", cam.far, " vsync=", DisplayServer.window_get_vsync_mode())

func _create_meter() -> void:
	var overlay := CanvasLayer.new()
	overlay.layer = 110
	add_child(overlay)
	meter = Label.new()
	overlay.add_child(meter)
	meter.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	meter.position = Vector2(get_viewport().get_visible_rect().size.x - 134, get_viewport().get_visible_rect().size.y * .5 - 28)
	meter.custom_minimum_size = Vector2(118, 72)
	meter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	meter.add_theme_font_size_override("font_size", 16)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(.012, .024, .026, .83)
	bg.border_width_left = 3
	bg.border_color = Color(.42, .85, .74)
	meter.add_theme_stylebox_override("normal", bg)
	meter.text = "FPS"

func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.keycode == KEY_F4 and ev.pressed and not ev.echo and not ev.alt_pressed:
		if is_instance_valid(level) and not level.is_queued_for_deletion():
			graphics.show_meter = true
			_apply_meter()
			_change_graphics(Gfx.PRESET, 1)
		get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and ev.keycode == KEY_F3 and ev.pressed and not ev.echo:
		_change_graphics(Gfx.METER, 1)
		get_viewport().set_input_as_handled()
		return
	if hud and hud.opts_on:
		_opts_input(ev)
		get_viewport().set_input_as_handled()
		return
	if menu_on:
		_menu_input(ev)
		return
	if level and not level.finished and not args.has("demo") and ((ev is InputEventJoypadButton and ev.pressed and ev.button_index == JOY_BUTTON_START) or (ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_P)):
		_opts_open(false)
		return
	if mode == "open" and ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_M:
		hud.map_open = not hud.map_open
		level.player.input_enabled = not hud.map_open
		return
	if mode == "open" and hud.map_open and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		hud.map_open = false
		level.player.input_enabled = true
		return
	if mode == "open" and ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F5:
		level.world.save_game()
		hud.say("GAME SAVED", 1.5)
		return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
		if args.has("demo"):
			_quit_save(); get_tree().quit()
		else:
			_opts_open(false)          # ESC = pause menu (graphics, audio, resume, save & quit)
		return
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_F10:
		_quit_save()
		get_tree().quit()
	if ev is InputEventMouseButton and ev.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not args.has("demo"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if ev.is_action_pressed("restart") and level and level.finished and mode == "open" and level.raid and RAID.cfg.get("inworld", false):
		_raid_down_out()
		return
	if ev.is_action_pressed("restart") and level and level.finished and mode == "raid" and RAID.cfg.get("world", false):
		exit_raid({"id": RAID.cfg.id, "cleared": false, "died": true, "dead": level.raid.dead_idx()})
		return
	if ev.is_action_pressed("restart") and level and (level.finished or (mode == "range" and ev is InputEventKey and ev.keycode == KEY_ENTER)):
		_build()
		return
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_F9 and mode in ["mission", "raid"] and not RAID.cfg.get("world", false):
		# in-game mission select: street encounter <-> row-house raid
		mode = "raid" if mode == "mission" else "mission"
		Engine.time_scale = 1.0
		_build()
		return
	if ev.is_action_pressed("toggle_fight") and level and mode == "range":
		level.dummies_fight = not level.dummies_fight
		hud.say("DUMMIES FIRE BACK" if level.dummies_fight else "DUMMIES PASSIVE", 1.2)
	# forward straight into the game viewport (fire is handled inside this call -> lowest latency)
	svp.push_input(ev, true)

## t130u test hook (--worldprobe=trap_house): rays every 0.5 m over 36x36 m round every mission door of that type on the
## open block (no raid) -> any spot with nothing under it for 14 m is a fall-forever hole
var _wp_done := false
func _world_probe() -> void:
	_wp_done = true
	var W = level.world; var MSx = W.missions
	var space = level.get_world_3d().direct_space_state
	var ty := String(_arg("worldprobe"))
	var tot := 0
	for id in MSx.by_id:
		var m = MSx.by_id[id]
		if ty != "all" and String(m.type) != ty: continue
		var c: Vector3 = MSx.door_pos(m)
		level.player.global_position = c + Vector3(0, 0.3, 0); W.focus = c; W._stream(true)
		await get_tree().physics_frame; await get_tree().physics_frame
		var v := 0; var first := []
		var x := -18.0
		while x <= 18.0:
			var z := -18.0
			while z <= 18.0:
				var top := c + Vector3(x, 12.0, z)
				var h = space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 26.0, 0), 1, [level.player.get_rid()]))
				if h.is_empty() or h.position.y < -0.6:
					v += 1
					if first.size() < 4: first.append([snappedf(top.x, 0.1), snappedf(top.z, 0.1), "none" if h.is_empty() else snappedf(h.position.y, 0.01)])
				z += 0.5
			x += 0.5
		tot += v
		print("WORLDPROBE %s %s holes=%d %s" % [id, m.type, v, str(first)])
	print("WORLDPROBE total holes=%d" % tot)
	get_tree().quit()

func _process(dt: float) -> void:
	if args.has("worldprobe") and not _wp_done and mode == "open" and t_run > 3.0 and level and level.world: _world_probe()
	var now = Time.get_ticks_usec()
	var ms = (now - last_us) / 1000.0
	last_us = now
	t_run += dt
	if args.has("audiotest") and t_run > 2.0 + at_step * 0.5 and int((t_run - 2.0) / 0.5) > at_step: _audiotest()
	if graphics.resolution == 0:
		if menu_on or get_tree().paused or raid_busy or not is_instance_valid(level) or not hud or hud.map_open or hud.opts_on:
			adaptive.settle()
		elif adaptive.sample(ms):
			_render_size()
	if meter and meter.visible and not frame_ms.is_empty() and ms < 1000.0:
		meter_ms += ms
		meter_samples += 1
		if meter_ms >= 500.0:
			meter.text = "%.0f FPS\n%.1f ms" % [1000.0 * meter_samples / meter_ms, meter_ms / meter_samples]
			meter.text += "\n" + _detail_label()
			meter_ms = 0.0
			meter_samples = 0
	frame_ms.append(ms)
	if frame_ms.size() > 120: frame_ms.pop_front()
	if args.has("perftest") and t_run > float(_arg("perfat", "3")):
		if perf_log.is_empty():
			PROF.acc = {}
			PROF.frames = 0
		PROF.frames += 1
		perf_log.append(ms)
		prof_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		prof_phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		prof_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(svp.get_viewport_rid()))
		prof_rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(svp.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu())
		if t_run > float(_arg("perfat", "3")) + float(_arg("perftest", "20")):
			_write_perf()
	if side_cam and level and level.player:
		var p = level.player
		var a: Node3D = p.actor
		var b = a.global_transform.basis
		var c = a.global_position + b.x * -3.4 + b.z * 0.6 + Vector3(0, 1.05, 0)
		cam.global_transform = Transform3D(Basis.IDENTITY, c).looking_at(a.global_position + Vector3(0, 0.95, 0) + b.z * 0.3, Vector3.UP)
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.fov = 50.0
	if args.has("raidgo") and mode == "open" and not raid_busy and raidgo_t < 0.0 and level and level.raid == null and t_run > float(_arg("raidgo_at", "3.0")) and level and level.world and level.world.raids:
		raidgo_t = t_run
		var rg: Array = _arg("raidgo").split(":")
		level.world.prov(rg[0]).park(rg[0])
		if rg.size() > 2 and level.world.missions: level.world.missions.entry_sel[rg[0]] = rg[2]     # t109u: ID:HOW:front|back|fire
		if args.has("raidface"):          # test: stand N m out on the street looking at the door (screenshots)
			var Pq = level.world.prov(rg[0]); var fq: Vector3 = Pq._f(Pq.by_id[rg[0]])
			level.player.global_position += fq * float(_arg("raidface", "0"))
			level.player.yaw = atan2(fq.x, fq.z); level.player.snap_face()
			level.player.reset_physics_interpolation()
		enter_raid(rg[0], rg[1] if rg.size() > 1 else "BREACH")
	# t98u test: --raidseq=K-004,K-014,... runs every listed house in a row (co-op: with --raidgo_nogate), --raidexit ends each
	if args.has("raidseq") and mode == "open" and not raid_busy and level and level.world and level.world.raids and t_run > float(_arg("raidgo_at", "3.0")) and t_run - raidseq_t > 7.0:
		var qs: Array = _arg("raidseq").split(",")
		if raidseq_i < qs.size() and (net.role != "host" or net.coop_live()):
			raidseq_t = t_run
			var rid: String = qs[raidseq_i]; raidseq_i += 1
			print("RAIDSEQ %d/%d %s" % [raidseq_i, qs.size(), rid])
			level.world.prov(rid).park(rid)
			enter_raid(rid, "BREACH")
	if mode == "raid" or (level and level.raid): raidseq_t = t_run
	if args.has("raidexit") and not raid_busy and level and level.raid and RAID.cfg.get("world", false) and level.mission_time > float(_arg("raidexit")):
		var allg: Array = []
		for n in level.raid.guards: allg.append(level.raid.gi_of.get(n, -1))
		exit_raid({"id": RAID.cfg.id, "cleared": true, "dead": allg})
	if args.has("libtest") and mode == "open" and not args.has("libtest_done") and t_run > 3.0 and level and level.world and level.world.strong:
		args["libtest_done"] = "1"           # test hook: the stronghold's duffel is secured right now (liberation chain test)
		level.world.strong._liberate(_arg("libtest"))
		print("LIBTEST %s status=%s sh_done=%s raid_cleared=%s" % [_arg("libtest"), level.world.blocks.status.get(_arg("libtest")), str(level.world.raids.sh_done.has(_arg("libtest"))), str(level.world.raids.is_cleared(_arg("libtest")))])
	if args.has("maxtime") and t_run > float(_arg("maxtime")):
		_finish_demo()
	if level and level.player and level.player.bot and level.player.bot.done:
		_finish_demo()
	if args.has("mapat") and level and level.world and t_run > float(_arg("mapat")) and not hud.map_open:
		hud.map_open = true
	if args.has("feeltest"):
		_feeltest(dt)
	if args.has("shot") and level:
		var ts = _arg("shot").split(",")
		var si: int = shot_i
		if si < ts.size() and t_run >= float(ts[si]):
			shot_i += 1
			var img = svp.get_texture().get_image()
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
			img.save_png(ProjectSettings.globalize_path("res://shots/look_%s_%d.png" % [_arg("tag", "x"), si]))
			print("SHOT ", si)
			if shot_i >= ts.size() and not args.has("shotkeep"): _finish_demo()
	if args.has("smooth") and level and level.player and t_run > 0.5:
		_smooth_sample()

# ------------------------------------------------------------------ smoothness metric (--smooth, run with --fixed-fps 60)
# per frame: player velocity change (m/s), camera rotation change (deg) + camera position change (m), and the largest
# per-bone local rotation change (deg). 2nd differences ("jerk": change of the per-frame change) expose pops/snaps.
var shot_i := 0
var sm := {}
func _smooth_sample() -> void:
	var p = level.player
	var a = p.actor
	var q = cam.global_transform.basis.get_rotation_quaternion()
	var cpos = cam.global_position
	var v: Vector3 = p.velocity
	var bq := []
	for i in a.skel.get_bone_count():
		bq.append(a.skel.get_bone_pose_rotation(i))
	if sm.has("q"):
		var dv = v - sm.v
		var dq: Quaternion = q * sm.q.inverse()
		var cw = dq.get_axis() * dq.get_angle() if dq.get_angle() > 1e-6 else Vector3.ZERO
		var dp = cpos - sm.p
		var bmax = 0.0
		var bjerk = 0.0
		var bw := []
		for i in bq.size():
			var d: Quaternion = bq[i] * sm.bq[i].inverse()
			var ang = d.get_angle()
			if ang > PI: ang = TAU - ang
			var w = d.get_axis() * ang if ang > 1e-6 else Vector3.ZERO
			bw.append(w)
			bmax = max(bmax, rad_to_deg(ang))
			if sm.has("bw"):
				var jj = rad_to_deg((w - sm.bw[i]).length())
				if jj > bjerk:
					bjerk = jj
					sm.bjk = i
		_sm_add("vel_delta_ms", dv.length())
		_sm_add("cam_rot_delta_deg", rad_to_deg(cw.length()))
		_sm_add("cam_pos_delta_m", dp.length())
		_sm_add("bone_delta_deg", bmax)
		if sm.has("dv"):
			_sm_add("vel_jerk_ms", (dv - sm.dv).length())
			_sm_add("cam_rot_jerk_deg", rad_to_deg((cw - sm.cw).length()))
			_sm_add("cam_pos_jerk_m", (dp - sm.dp).length())
			_sm_add("bone_jerk_deg", bjerk)
			if bjerk > 10.0: sm.pops = sm.get("pops", 0) + 1
			var ev := []
			if bjerk > 25.0: ev.append("bone %.0f %s" % [bjerk, a.skel.get_bone_name(sm.get("bjk", 0))])
			if (dp - sm.dp).length() > 0.25: ev.append("campos %.2f" % (dp - sm.dp).length())
			if (dv - sm.dv).length() > 1.2: ev.append("vel %.2f" % (dv - sm.dv).length())
			if rad_to_deg((cw - sm.cw).length()) > 1.5: ev.append("camrot %.2f" % rad_to_deg((cw - sm.cw).length()))
			if ev.size() > 0 and sm.get("evn", 0) < 80:
				sm.evn = sm.get("evn", 0) + 1
				if not sm.has("events"): sm.events = []
				sm.events.append("%.2f %s" % [level.player.bot.t if level.player.bot else t_run, ", ".join(ev)])
		sm.dv = dv; sm.cw = cw; sm.dp = dp; sm.bw = bw
	sm.q = q; sm.p = cpos; sm.v = v; sm.bq = bq
	if level.player.bot and level.player.bot.done and not sm.has("written"):
		sm.written = true
		var r := {"tag": _arg("tag", "run"), "demo": _arg("demo"), "frames": sm.get("vel_delta_ms", []).size(), "bone_pops_over_10deg_jerk": sm.get("pops", 0), "events": sm.get("events", [])}
		for k in ["vel_delta_ms", "vel_jerk_ms", "cam_rot_delta_deg", "cam_rot_jerk_deg", "cam_pos_delta_m", "cam_pos_jerk_m", "bone_delta_deg", "bone_jerk_deg"]:
			var s = _stats(sm.get(k, []))
			r[k] = {"max": snappedf(s.get("max", 0), 0.001), "p99": snappedf(s.get("p99", 0), 0.001), "avg": snappedf(s.get("avg", 0), 0.0001)}
		_save_json("smooth_%s_%s" % [_arg("demo"), _arg("tag", "run")], r)

func _sm_add(k: String, x: float) -> void:
	if not sm.has(k): sm[k] = []
	sm[k].append(x)

func _post_draw() -> void:
	if level and level.player and pending_lat.size() > 0:
		var now = Time.get_ticks_usec()
		for t0 in pending_lat:
			latency_ms.append((now - t0) / 1000.0)
		pending_lat.clear()
		if latency_ms.size() > 40: latency_ms.pop_front()

var pending_lat: Array = []
var _demo_done := false

func _run_audit() -> void:
	level.god = true
	var r: Dictionary = await level.world.run_audit()
	_save_json("audit_open_%s" % _arg("tag", "run"), r)
	get_tree().quit()

func _finish_demo() -> void:
	if _demo_done: return
	_demo_done = true
	if level and level.world and level.world.walk:
		_save_json("walk_open_%s" % _arg("tag", "run"), level.world.walk_report())
	if args.has("aistats") and level:
		var pl = level.player
		_save_json("ai_stats_%s_%s" % [mode, _arg("tag", "run")], {
			"mode": mode, "god": level.god, "survived": not pl.dead, "player_deaths": level.player_deaths,
			"hp_end": snappedf(pl.hp, 0.1), "hp_min": snappedf(level.hp_min, 0.1), "damage_taken": snappedf(level.dmg_taken, 0.1),
			"ai": level.ai_shots, "kills_player": level.kills_by.player, "kills_squad": level.kills_by.squad,
			"enemies_alive": level.npcs.filter(func(n): return n.team == "enemy" and not n.dead and not n.is_dummy).size(),
			"mission_time": snappedf(level.mission_time, 0.1), "finished": level.finished,
			"raid_done": level.raid.secured if level.raid else false})
	if args.has("perftest") and perf_log.size() > 60:
		_write_perf()      # demo ended before the perf window: write what was measured
		return
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()

# ------------------------------------------------------------------ automated tests
var dps_state := 0
var dps_w := 0
var dps_t0 := 0.0
var dps_results := {}
var lat_next := 2.0

func _dps_setup() -> void:
	# keep only the 10 m dummy in front of the player
	for n in level.npcs:
		if n.dummy_home.z < -12.0 or n.dummy_move > 0.0:
			n.position.x += 40.0
			n.dummy_home.x += 40.0

func _feeltest(dt: float) -> void:
	var p = level.player
	if p == null: return
	# latency probe: a real mouse-button event through the OS input path every 0.6 s (bot paused meanwhile)
	if t_run > lat_next and t_run < 9.0:
		lat_next = t_run + 0.6
		p.bot = null
		p.gun().next_shot = 0.0
		p.actor.cancel_reload()
		p.gun().ammo = int(p.gun().d.mag)
		var t0 = Time.get_ticks_usec()
		p.lat_pending = t0
		pending_lat.append(t0)
		var e = InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = true
		Input.parse_input_event(e)
		var e2 = InputEventMouseButton.new(); e2.button_index = MOUSE_BUTTON_LEFT; e2.pressed = false
		get_tree().create_timer(0.05).timeout.connect(func(): Input.parse_input_event(e2))
		return
	if t_run < 9.5:
		return
	# DPS / TTK per weapon against the 10 m dummy, ADS, full auto (FAL/MP5) or max-rate taps (Glock)
	if dps_state == 0:
		if dps_w >= 3:
			_write_feel()
			return
		p.bot = BOT.new("dps")
		if p.gi != dps_w:
			p.press_switch(dps_w)
		p.stats = {"shots": 0, "hits": 0, "heads": 0, "kills": 0, "dmg": 0.0}
		dps_t0 = t_run
		dps_state = 1
	elif dps_state == 1:
		if p.stats.kills >= 3 or t_run - dps_t0 > 14.0:
			var g = p.gun()
			dps_results[g.id] = {"kills": p.stats.kills, "shots": p.stats.shots, "hits": p.stats.hits, "heads": p.stats.heads,
				"ttk_last_s": p.ttk_last, "time_s": t_run - dps_t0, "dmg": p.stats.dmg,
				"acc_pct": 100.0 * p.stats.hits / max(1, p.stats.shots),
				"ttk_ideal_body_s": (ceil(100.0 / float(g.d.dmg)) - 1.0) * 60.0 / float(g.d.rpm),
				"ttk_ideal_head_s": (ceil(100.0 / (float(g.d.dmg) * float(g.d.head))) - 1.0) * 60.0 / float(g.d.rpm),
				"dps_ideal": float(g.d.dmg) * float(g.d.rpm) / 60.0}
			dps_w += 1
			dps_state = 0

func _stats(a: Array) -> Dictionary:
	if a.is_empty(): return {}
	var s = a.duplicate(); s.sort()
	var tot = 0.0
	for v in s: tot += v
	return {"avg": tot / s.size(), "p50": s[s.size() / 2], "p95": s[int(s.size() * 0.95)], "p99": s[int(s.size() * 0.99)], "max": s[s.size() - 1], "n": s.size()}

func _write_feel() -> void:
	var lat = _stats(latency_ms)
	var r = {"latency_input_to_frame_ms": lat, "frame_ms": _stats(frame_ms), "dps": dps_results,
		"vsync": DisplayServer.window_get_vsync_mode(), "gpu": RenderingServer.get_video_adapter_name()}
	_save_json("feel_test", r)
	get_tree().quit()

func _write_perf() -> void:
	var r = {"mode": mode, "frame_ms": _stats(perf_log), "fps_avg": 1000.0 / max(0.01, _stats(perf_log).avg),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"npcs": level.npcs.size(), "vsync": DisplayServer.window_get_vsync_mode(), "gpu": RenderingServer.get_video_adapter_name(),
		"process_ms": _stats(prof_proc).get("avg", 0), "physics_ms": _stats(prof_phys).get("avg", 0),
		"gpu_ms": _stats(prof_gpu).get("avg", 0), "render_cpu_ms": _stats(prof_rcpu).get("avg", 0),
		"window": DisplayServer.window_get_size(), "svp": [svp.size.x, svp.size.y], "script_ms_per_frame": PROF.report(),
		"demo": _arg("demo"), "kills": level.player.stats.kills, "phase": level.phase if mode == "mission" else 0}
	if level.world:
		r["world"] = {"chunks_live": level.world.live.size(), "chunks_built": level.world.built_total, "pos": [level.player.global_position.x, level.player.global_position.z],
			"walk": level.world.walk_report()}
	if level.raid:
		r["by_area"] = level.raid.perf_report()
		r["raid_done"] = level.finished
		r["mission_time"] = level.mission_time
	if net and net.role != "":
		r["coop"] = {"role": net.role, "partner": net.partner, "ghosts": net.ghosts.size(), "ping_ms": net.ping_ms(), "net": net.st}
	_save_json("perf_%s" % mode if not args.has("perftag") else "perf_%s_%s" % [mode, _arg("perftag")], r)
	get_tree().quit()

func _save_json(n: String, d: Dictionary) -> void:
	var dir = ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var f = FileAccess.open(dir.path_join(n + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  "))
	f.close()
	print("WROTE ", n, " ", JSON.stringify(d))

# perf ablation (diagnostics only): --abl=spot,omni,shadow,rain,fog,post,npc,svp320
func _ablate(what: Array) -> void:
	for n in level.find_children("*", "Light3D", true, false):
		if "spot" in what and n is SpotLight3D: n.visible = false
		if "omni" in what and n is OmniLight3D: n.visible = false
		if "shadow" in what: n.shadow_enabled = false
	if "rain" in what:
		for n in level.find_children("*", "CPUParticles3D", true, false): n.emitting = false; n.visible = false
	if "fog" in what and level.env: level.env.fog_enabled = false
	if "post" in what and level.env:
		level.env.adjustment_enabled = false; level.env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if "npc" in what:
		for n in level.npcs: n.visible = false
	if "svp320" in what: svp.size = Vector2i(427, 240)  # half-res 16:9 diagnostic

# ------------------------------------------------------------------ t91u row-house raids: fade-load in / out of the open world
func enter_raid(id: String, how: String, requested_entry := "") -> void:
	if raid_busy or level == null or level.world == null or level.world.raids == null or level.raid != null: return
	var coop := false
	if net and net.coop_live():            # t98u: two-man breach stack (rule + flow in net.gd)
		if net.is_client():
			net.request_raid(id, how, level.world.missions.selected_entry(id))
			return
		var why: String = net.raid_gate(id, level.player.global_position)
		if why != "":
			hud.say(why, 3.0); net.say_all(why, 3.0)
			print("NETRAID_GATE %s" % why)
			return
		coop = true
	raid_busy = true
	var MS = level.world.missions
	var is_m: bool = MS != null and MS.has(id)        # t108u: indoor block missions run in the same raid scene
	var RD = MS if is_m else level.world.raids
	var r: Dictionary = RD.by_id[id]
	var cfg: Dictionary
	if is_m:
		cfg = MS.cfg_for(id, how, coop)
	else:
		cfg = {"id": id, "tier": int(r.tier), "boss": r.get("boss", "stash"), "wall": r.get("wall", "wp_green"),
			"dead": RD.state[id].dead.duplicate(), "how": how, "world": true, "lay": RD.state[id].get("lay", ""), "coop": coop}
	# Build on the block. Only alternate entries reposition the stack.
	var p0: Vector3 = level.player.global_position
	cfg["inworld"] = true
	cfg["entry_door"] = requested_entry if requested_entry in MS.entries_of(id) else MS.selected_entry(id)
	var xf: Transform3D = level.world.raid_frame(RD.door_pos(r), float(r.door[2]))
	cfg["xf"] = [xf.origin.x, xf.origin.y, xf.origin.z, float(r.door[2])]
	cfg["stoop"] = level.world.raid_stoop        # t160u: house floor up at the stoop's sill, the real stoop stays
	level.world.save_game()
	if coop: net.raid_go(cfg)
	_raid_open(cfg)
	raid_busy = false
	var p1: Vector3 = level.player.global_position
	print("RAIDIN %s T%d how=%s dead=%s guards=%d seamless=1 pos_before=(%.2f,%.2f,%.2f) pos_after=(%.2f,%.2f,%.2f) moved=%.3f" % [id, int(r.tier), how, str(RAID.cfg.dead), level.raid.guards.size(), p0.x, p0.y, p0.z, p1.x, p1.y, p1.z, p0.distance_to(p1)])

## t130u: build the raid house in place (host, single-player and the co-op client all run this)
var _bot0 = null

func _raid_open(cfg: Dictionary) -> void:
	RAID.cfg = cfg
	var W = level.world
	var xa: Array = cfg.xf
	var xf := Transform3D(Basis(Vector3.UP, float(xa[3])), Vector3(float(xa[0]), float(xa[1]), float(xa[2])))
	var lay: Dictionary = RAID.layouts().get(String(cfg.get("lay_id", cfg.get("id", ""))), {})
	var fp: Array = [-2.62, 3.62, -15.62, 0.06]          # the hand-built AF-5 house
	if not lay.is_empty() and not lay.get("orig", false):
		fp = [float(lay.X0) - 0.14, float(lay.X1) + 0.14, -float(lay.D) - 0.12, 0.06]
	# Keep the service yard clear of adjoining buildings on both peers.
	fp[2] -= RAID.YARD_DEPTH
	W.raid_cut_begin(xf, fp, [-2.7, -0.5, -0.1, 1.9], bool(cfg.get("stoop", false)))
	var P = W.prov(String(cfg.id))
	if P: P.refresh(String(cfg.id))          # the closed street door goes; the house's own (kickable) door is the way in
	level.raid = RAID.new()
	level.raid.name = "raid_inworld"
	level.add_child(level.raid)
	level.raid.build(level)
	level.indoor_k = 0.0
	hud.prompt = ""
	if args.has("raidbot") and (net.role == "" or (net.is_host() and args.has("coopraidbot"))):
		_bot0 = level.player.bot
		level.player.bot = BOT.new("raid")
		level.god = args.has("god")

## t130u: the house was cleared / failed -> the block gets the result right away (no teleport, the house stays open)
func raid_result(res: Dictionary) -> void:
	var W = level.world
	var rid := String(res.get("id", ""))
	res["inworld"] = true
	if W.missions and W.missions.has(rid): W.missions.apply_result(res)
	else: W.raids.apply_result(res)
	if level.raid: level.raid.result_sent = true
	var stt: String = String(W.blocks.status.get(rid, ""))
	if W.missions and W.missions.has(rid):
		stt = "done" if W.missions.is_cleared(rid) else "open"
		stt += " block=" + String(W.blocks.status.get(String(W.missions.by_id[rid].block), "?"))
	print("RAIDRESULT %s cleared=%s status=%s" % [rid, str(res.get("cleared", false)), stt])

func exit_raid(res: Dictionary) -> void:
	if raid_busy: return
	if RAID.cfg.get("inworld", false) and level and level.raid:
		_raid_close(res)
		return
	raid_busy = true
	var was_coop: bool = RAID.cfg.get("coop", false)
	hud.black_a = 1.0; hud.black_txt = "BACK TO THE BLOCK"
	await get_tree().process_frame
	await get_tree().process_frame
	RAID.cfg = {}
	Engine.time_scale = 1.0
	mode = "open"
	from_raid = true
	await _build()
	level.world.load_game()
	if level.world.missions and level.world.missions.has(String(res.get("id", ""))): level.world.missions.apply_result(res)
	else: level.world.raids.apply_result(res)
	if was_coop and net and net.coop_live(): net.raid_out(res, level.player.global_position, level.player.yaw)
	from_raid = false
	hud.black_a = 1.0; hud.black_txt = ""
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	raid_busy = false
	var rid := String(res.get("id", ""))
	var stt: String = String(level.world.blocks.status.get(rid, ""))
	if level.world.missions and level.world.missions.has(rid):      # t109u: block missions report their own state (was status=?)
		stt = "done" if level.world.missions.is_cleared(rid) else ("failed x%d" % int(level.world.missions.state[rid].fails) if int(level.world.missions.state[rid].fails) > 0 else "open")
		stt += " block=" + String(level.world.blocks.status.get(String(level.world.missions.by_id[rid].block), "?"))
	print("RAIDOUT %s cleared=%s dead=%d status=%s" % [rid, str(res.get("cleared", false)), res.get("dead", []).size(), stt])

## t130u: everybody walked back out (or went down) -> the house closes up again, same spot, nobody is moved
func _raid_close(res: Dictionary) -> void:
	var R = level.raid
	var was_coop: bool = RAID.cfg.get("coop", false)
	var rid := String(res.get("id", RAID.cfg.get("id", "")))
	if not R.result_sent and not R.netc:
		res["inworld"] = true
		var W0 = level.world
		if W0.missions and W0.missions.has(rid): W0.missions.apply_result(res)
		else: W0.raids.apply_result(res)
	_raid_teardown()
	if was_coop and net and net.coop_live(): net.raid_out(res, level.player.global_position, level.player.yaw)
	var pp: Vector3 = level.player.global_position
	print("RAIDOUT %s cleared=%s dead=%d seamless=1 at=(%.2f,%.2f,%.2f)" % [rid, str(res.get("cleared", false)), res.get("dead", []).size(), pp.x, pp.y, pp.z])

## down inside the house (single-player): Choi + Miller drag you out to the stoop; the guards you dropped stay down
func _raid_down_out() -> void:
	var R = level.raid
	var rid := String(RAID.cfg.get("id", ""))
	var P = level.world.prov(rid)
	var r = P.by_id[rid]
	_raid_close({"id": rid, "cleared": false, "died": true, "dead": R.dead_idx()})
	var f: Vector3 = P._f(r)
	NET.revive(level.player, P.door_pos(r) + f * 2.2 + Vector3(0, 0.25, 0))
	level.player.input_enabled = true
	level.finished = false
	hud.end_title = ""; hud.end_lines = []

func _raid_teardown() -> void:
	var R = level.raid
	var rid := String(RAID.cfg.get("id", ""))
	if R and is_instance_valid(R): R.teardown()
	level.raid = null
	if args.has("raidbot") and level.player.bot != null and level.player.bot != _bot0: level.player.bot = _bot0
	RAID.cfg = {}
	Engine.time_scale = 1.0
	level.world.raid_cut_end()
	var P = level.world.prov(rid)
	if P and rid != "": P.refresh(rid)
	hud.mm_seen = -1

# ------------------------------------------------------------------ t96u CO-OP menu + session flow
func _coop_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed:
		if ev.keycode == KEY_ESCAPE and not ev.echo: hud.coop_on = false; return
		if ev.keycode in [KEY_UP] and not ev.echo: hud.coop_sel = (hud.coop_sel + 2) % 3; return
		if ev.keycode in [KEY_DOWN, KEY_TAB] and not ev.echo: hud.coop_sel = (hud.coop_sel + 1) % 3; return
		if ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and not ev.echo: _coop_pick(hud.coop_sel); return
		if hud.coop_sel == 1:
			if ev.keycode == KEY_BACKSPACE: hud.coop_ip = hud.coop_ip.substr(0, maxi(0, hud.coop_ip.length() - 1)); return
			if ev.keycode == KEY_V and ev.ctrl_pressed:
				hud.coop_ip = (hud.coop_ip + DisplayServer.clipboard_get().strip_edges()).substr(0, 60); return
			var ch := String.chr(ev.unicode) if ev.unicode > 0 else ""
			if ch != "" and ch.length() == 1 and (ch.is_valid_int() or ch in [".", ":", "-"] or (ch.to_lower() >= "a" and ch.to_lower() <= "z")) and hud.coop_ip.length() < 60:
				hud.coop_ip += ch
		elif not ev.echo:
			if ev.keycode in [KEY_W]: hud.coop_sel = (hud.coop_sel + 2) % 3
			elif ev.keycode in [KEY_S]: hud.coop_sel = (hud.coop_sel + 1) % 3
			elif ev.keycode == KEY_SPACE: _coop_pick(hud.coop_sel)
	elif ev is InputEventMouseMotion or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		var q = _svp_pos(ev.position)
		for i in hud.coop_rects.size():
			if (hud.coop_rects[i] as Rect2).has_point(q):
				hud.coop_sel = i
				if ev is InputEventMouseButton: _coop_pick(i)
	elif ev is InputEventJoypadButton and ev.pressed:
		match ev.button_index:
			JOY_BUTTON_A: _coop_pick(hud.coop_sel)
			JOY_BUTTON_B: hud.coop_on = false
			JOY_BUTTON_DPAD_DOWN: hud.coop_sel = (hud.coop_sel + 1) % 3
			JOY_BUTTON_DPAD_UP: hud.coop_sel = (hud.coop_sel + 2) % 3

func _coop_pick(i: int) -> void:
	match i:
		0: _coop_host()
		1: _coop_join_addr(hud.coop_ip)
		2: hud.coop_on = false

## HOST: play your own save (or a fresh one) and open the port; the lobby panel shows how your friend gets in
func _coop_host() -> void:
	hud.coop_on = false
	_menu_pick(1 if hud.menu_has_save else 0)
	if net.host(NET.PORT) != OK:
		hud.say("COULDN'T OPEN PORT %d - IS ANOTHER COPY HOSTING?" % NET.PORT, 4.0)

func _coop_join_addr(s: String) -> void:
	s = s.strip_edges()
	coop_ip_mem = s
	if s == "": hud.coop_status = "TYPE THE HOST'S ADDRESS FIRST"; return
	var host_s := s
	var p := NET.PORT
	if s.count(":") == 1:
		host_s = s.get_slice(":", 0)
		p = int(s.get_slice(":", 1)) if s.get_slice(":", 1).is_valid_int() else NET.PORT
	hud.coop_on = true; hud.coop_sel = 1
	hud.coop_status = "CONNECTING TO %s:%d ..." % [host_s.to_upper(), p]
	net.join(host_s, p)

## client: the host said welcome -> rebuild the open world in client mode (no AI, no save) next to the host
func coop_client_start(pos: Vector3, yaw: float) -> void:
	hud.black_a = 1.0; hud.black_txt = "JOINING %s" % net.partner.to_upper()
	menu_on = false; hud.menu_on = false; hud.coop_on = false
	mode = "open"
	await _build()
	hud = level.hud
	var pl = level.player
	pl.global_position = pos              # the host already picked the spot beside its player
	pl.yaw = yaw
	pl.snap_face()
	pl.reset_physics_interpolation()
	level.world.focus = pl.global_position
	level.world._stream(true)
	hud.black_a = 1.0; hud.black_txt = ""
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if args.has("coopbot"): pl.bot = NET.CoopBot.new(net, _arg("coopbot") == "hold")
	hud.say("YOU'RE IN - ROLLIN' WITH %s" % net.partner.to_upper(), 3.0)
	print("NETCLIENT_READY at=(%.1f,%.1f)" % [pl.global_position.x, pl.global_position.z])

## t98u client: the host went into a row house with you -> build the same house in client mode, start in the stack
func client_enter_raid(cfg: Dictionary) -> void:
	if cfg.get("inworld", false) and level and level.world:
		if level.raid: _raid_teardown()
		_raid_open(cfg.duplicate(true))
		print("RAIDIN_CLIENT %s T%d seamless=1 at=(%.2f,%.2f,%.2f)" % [RAID.cfg.get("id", "?"), int(RAID.cfg.get("tier", 1)), level.player.global_position.x, level.player.global_position.y, level.player.global_position.z])
		return
	raid_busy = true
	var ttl: String = preload("res://scripts/game/missions.gd").new().kind_name(String(cfg.get("mtype", ""))) if String(cfg.get("mtype", "")) != "" else "HONG SHING ROW HOUSE"
	hud.black_a = 1.0; hud.black_txt = "%s  %s  T%d  -  STACKING UP WITH %s" % [ttl, cfg.get("id", "?"), int(cfg.get("tier", 1)), net.partner.to_upper()]
	hud.prompt = ""
	await get_tree().process_frame
	RAID.cfg = cfg.duplicate(true)
	mode = "raid"
	Engine.time_scale = 1.0
	await _build()
	hud.black_a = 1.0; hud.black_txt = ""
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	raid_busy = false
	print("RAIDIN_CLIENT %s T%d" % [RAID.cfg.get("id", "?"), int(RAID.cfg.get("tier", 1))])

## t98u client: the host came back out -> open world again (client mode), host's latest map state, beside the host
func client_exit_raid(pos: Vector3, yaw: float) -> void:
	if level and level.raid and level.raid.inworld:
		_raid_teardown()
		var W1 = level.world
		if not net.last_ws.is_empty(): W1.blocks.from_save(net.last_ws)
		if W1.raids and not net.last_rs.is_empty(): W1.raids.from_save(net.last_rs)
		if W1.missions and not net.last_rs.is_empty(): W1.missions.from_save(net.last_rs.get("ms", {}))
		print("RAIDOUT_CLIENT seamless=1 at=(%.1f,%.1f)" % [level.player.global_position.x, level.player.global_position.z])
		return
	raid_busy = true
	hud.black_a = 1.0; hud.black_txt = "BACK TO THE BLOCK"
	await get_tree().process_frame
	RAID.cfg = {}
	Engine.time_scale = 1.0
	mode = "open"
	from_raid = true
	await _build()
	from_raid = false
	var W = level.world
	if not net.last_ws.is_empty(): W.blocks.from_save(net.last_ws)
	if W.raids and not net.last_rs.is_empty(): W.raids.from_save(net.last_rs)
	if W.missions and not net.last_rs.is_empty(): W.missions.from_save(net.last_rs.get("ms", {}))
	var pl = level.player
	pl.global_position = pos; pl.yaw = yaw
	pl.snap_face()
	pl.reset_physics_interpolation()
	W.focus = pos
	W._stream(true)
	level.hud.mm_seen = -1
	hud.black_a = 1.0; hud.black_txt = ""
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	raid_busy = false
	print("RAIDOUT_CLIENT at=(%.1f,%.1f)" % [pos.x, pos.z])

## client: host gone / you left -> back to the title menu (the menu world is single-player again)
func coop_back_to_menu(msg: String) -> void:
	if raid_busy:
		await get_tree().create_timer(0.5).timeout     # t98u: a raid fade-load was running - finish it, then leave
		if raid_busy: return
	raid_busy = true
	get_tree().paused = false
	RAID.cfg = {}
	Engine.time_scale = 1.0
	mode = "open"
	menu_on = true
	await _build()
	hud.coop_on = true; hud.coop_sel = 1
	hud.coop_status = msg
	raid_busy = false
	print("NETMENU ", msg)
	if args.has("exit_on_menu"):
		await get_tree().create_timer(1.5).timeout
		get_tree().quit()
