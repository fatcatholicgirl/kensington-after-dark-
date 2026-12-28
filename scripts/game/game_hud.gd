## Gameplay HUD on top of the green tactical HUD (hud_green.gd): bloom crosshair, hitmarkers, Fortnite-style
## damage numbers, ammo counter + reload bar, hurt direction, objective/banners, range readouts, end screens.
extends "res://scripts/hud_green.gd"
const PROF = preload("res://scripts/game/prof.gd")

var player = null
var level = null
var marks: Array = []          # [t, world_pos, dmg, head, kill]
var hits_x: Array = []         # [t, head, kill]
var hurts: Array = []          # [t, world_from]
const GLINT_TIME := 0.24
const SNIPER_CUE_TIME := 0.8
var sniper_alerts: Array[Dictionary] = []
var clock := 0.0
var objective := ""
var banner := ""
var banner_t := -10.0
var banner_len := 3.0
var readout: Array = []        # lines for the range panel
var end_lines: Array = []
var end_title := ""
var font: Font
var show_cross := true
var mm_mates: Array = []          # t98u co-op: partner world xz (open-world minimap)
var mm_foes: Array = []           # spotted enemy world xz (solo and co-op)
var prompt := ""               # raid: [G] breach / open / secure
var flash_a := 0.0             # raid: breach flash overlay
var black_a := 0.0             # t91u: fade-load to / from a row-house raid
var black_txt := ""
# AF-7 open world
var menu_on := false
var menu_sel := 0
# PAUSE / SETTINGS overlay. Input and page transitions live in main.gd.
const SET = preload("res://scripts/game/settings.gd")
const GRAPHICS = preload("res://scripts/game/graphics_settings.gd")
const VALUE_INSET := 90.0
var opts_graphics := false
var opts_on := false
var opts_sel := 0
var opts_title := false        # opened from the title menu (no QUIT TO DESKTOP row, RESUME reads BACK)
var opts_rects: Array = []     # row rects
var opts_bars: Array = []      # slider rects in SET.KEYS order
var menu_has_save := false
var coop_on := false            # t96u co-op submenu (HOST / JOIN [address] / BACK)
var coop_sel := 0
var coop_ip := ""
var coop_status := ""
var coop_rects: Array = []
var lobby_lines: Array = []     # host lobby panel (port, UPnP, addresses) until the partner joins
var coop_line := ""             # one-line co-op status once both are in
var menu_rects: Array = []
var map_open := false
var mm_mesh: ArrayMesh = null
var mm_clip: Control = null
var mm_anchor := Vector2(1e9, 0)
var mm_cache: Array = []       # minimap: [clipped piece, colour]
var mm_key := Vector3(1e9, 0, 0)
var mm_key_ya := 0.0
var mm_seen := -1
var mm_cache_t := 0.0
var street_txt := ""           # 1A.3 GTA-style street banner (bottom-right) + persistent label under the minimap
var street_sub := ""
var sh_line := ""            # 1B: nearest Hong Shing stronghold
var street_t := -10.0
const TIER_COL := [Color(0.92, 0.86, 0.25), Color(0.95, 0.6, 0.18), Color(0.92, 0.42, 0.12), Color(0.85, 0.16, 0.12), Color(0.5, 0.05, 0.06)]
const LIB_COL := Color(0.3, 0.85, 0.42)

func _ready() -> void:
	super._ready()
	font = ThemeDB.fallback_font
	ammo_max = 0
	squad_style = "portraits"

func set_weapon(g) -> void:
	weapon = g.id

func hitmark(p: Vector3, dmg: float, head: bool, kill: bool) -> void:
	marks.append([clock, p + Vector3(randf_range(-0.25, 0.25), 0.2, 0), dmg, head, kill])
	hits_x.append([clock, head, kill])

func hurt(from: Vector3) -> void:
	hurts.append([clock, from])

func sniper_spotted(source: Vector3) -> void:
	if player.dead or level.finished: return
	sniper_alerts.append({"start": clock, "source": source, "glint": false})

func _bearing(source: Vector3) -> Vector2:
	var to: Vector3 = source - player.global_position
	var f := -cam.global_basis.z
	var ang := atan2(to.x, to.z) - atan2(f.x, f.z)
	return Vector2(-sin(ang), -cos(ang))

func _draw_sniper_alert(c: Vector2, cue: Dictionary) -> void:
	var age: float = clock - cue.start
	var source: Vector3 = cue.source
	# A short warm glint at the roof, with a bright core and narrow flare.
	if cue.glint and not cam.is_position_behind(source):
		var p := cam.unproject_position(source) * (size / Vector2(cam.get_viewport().size))
		var k := 1.0 - smoothstep(0.04, GLINT_TIME, age)
		var span := Vector2(5.0 + 10.0 * k, 0)
		draw_circle(p, 9.0 * k, Color(1, 0.55, 0.14, 0.18 * k))
		draw_circle(p, 5.0 * k, Color(1, 0.76, 0.32, 0.5 * k))
		draw_line(p - span, p + span, Color(1, 0.86, 0.52, 0.85 * k), 1.0, true)
		draw_line(p - Vector2(0, 6) * k, p + Vector2(0, 6) * k, Color(1, 1, 0.9, k), 1.0, true)
		draw_circle(p, 2.4 * k, Color(1, 1, 0.94, k))
	# A hollow chevron stays readable off-screen and distinct from red damage hits.
	var dir := _bearing(source)
	var side := dir.orthogonal() * 6.0
	var tip := c + dir * (49.0 + 5.0 * smoothstep(0.0, 0.18, age))
	var base := tip - dir * 5.0
	var points := PackedVector2Array([base - side, tip, base + side])
	var alpha := 1.0 - smoothstep(0.25, SNIPER_CUE_TIME, age)
	draw_polyline(points, Color(0.1, 0.05, 0.01, 0.8 * alpha), 4.0, true)
	draw_polyline(points, Color(1.0, 0.77, 0.28, alpha), 2.0, true)

func street_banner(t: String, sub: String) -> void:
	street_txt = t; street_sub = sub; street_t = clock

var sub_spk := ""             # 1D voiced-line subtitle (speaker + text), bottom centre
var sub_txt := ""
var sub_t := -10.0
var sub_len := 3.0

func subtitle(spk: String, t: String, dur := 3.0) -> void:
	sub_spk = spk; sub_txt = t; sub_t = clock; sub_len = dur

func _wrap(s: String, sz: int, maxw: float) -> Array:
	var out: Array = []
	var cur := ""
	for wd in s.split(" "):
		var t := wd if cur == "" else cur + " " + wd
		if cur != "" and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > maxw:
			out.append(cur); cur = wd
		else: cur = t
	if cur != "": out.append(cur)
	return out

func say(t: String, dur := 3.0) -> void:
	banner = t
	banner_t = clock
	banner_len = dur

var _sl_t := 0.0
func _process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_process_x(dt)
	PROF.add("hud_proc", _pt0)

func _process_x(dt: float) -> void:
	clock += dt
	if black_a > 0.0 and black_txt == "": black_a = maxf(0.0, black_a - dt * 2.2)
	if player:
		health = player.hp / 100.0
		weapon = player.gun().id
	marks = marks.filter(func(m): return clock - m[0] < 0.9)
	hits_x = hits_x.filter(func(m): return clock - m[0] < 0.22)
	hurts = hurts.filter(func(m): return clock - m[0] < 1.2)
	if not sniper_alerts.is_empty():
		if player.dead or level.finished: sniper_alerts.clear()
		while not sniper_alerts.is_empty() and clock - sniper_alerts[0].start >= SNIPER_CUE_TIME:
			sniper_alerts.pop_front()
		for cue in sniper_alerts:
			# The shoulder camera can be behind cover even when the player is exposed.
			cue.glint = clock - cue.start < GLINT_TIME and cam.is_position_in_frustum(cue.source) and player._ray(cam.global_position, cue.source, 1).is_empty()
	if level and level.main and level.main.args.has("suslog") and player:      # t161u test hook: stealth + lean telemetry
		_sl_t -= dt
		if _sl_t <= 0.0:
			_sl_t = 0.5
			var cl: Vector3 = player.global_transform.affine_inverse() * player.cam.global_position
			print("SUSLOG t=%.1f sus=%.2f detected=%s hp=%.0f lean=%.2f cam_local=%s" % [level.ai_clock, level.sus_max, str(level.ai_clock - level.detected_t < 4.0), player.hp, player.lean_s, str(cl.snapped(Vector3(0.01, 0.01, 0.01)))])
	if level and level.ai_clock - level.sus_t > 0.4:      # t161u stealth meter: drains once nobody is looking
		level.sus_max = move_toward(level.sus_max, 0.0, dt * 0.3)
	queue_redraw()

## t92u: stronghold icon colour - amber while its stash is secured but the block's row house still waits (not liberated yet)
const SH_PENDING := Color(1.0, 0.68, 0.12)
func _sh_col(SH, id: String) -> Color:
	var st = level.world.blocks.status.get(id, "occupied")
	if st == "liberated" or st == "restored": return LIB_COL
	if level.world.raids and level.world.raids.sh_done.has(id): return SH_PENDING
	return LIB_COL if SH.cleared(id) else Color(0.95, 0.15, 0.12)

## t108u: mission icon on a CanvasItem (big map / minimap clip). Done = green.
func _mis_icon(ci: CanvasItem, ty: String, q: Vector2, r: float, done: bool) -> void:
	var bk := Color(0, 0, 0, 0.9)
	match ty:
		"players_club":
			ci.draw_circle(q,r*1.98,bk)
			var crown := PackedVector2Array()
			for v in [Vector2(-1.5,-.95),Vector2(-.58,-.18),Vector2(0,-1.5),Vector2(.58,-.18),Vector2(1.5,-.95),Vector2(1,1),Vector2(-1,1)]:
				crown.append(q + v*r)
			ci.draw_colored_polygon(crown, LIB_COL if done else Color("ff408f"))
		"bodega":
			ci.draw_rect(Rect2(q - Vector2(r, r), Vector2(r * 2, r * 2)), bk)
			ci.draw_rect(Rect2(q - Vector2(r * 0.7, r * 0.7), Vector2(r * 1.4, r * 1.4)), LIB_COL if done else Color(1.0, 0.85, 0.15))
		"stash_apt":     # t109u: green house (roof + box)
			ci.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r * 1.5), q + Vector2(r * 1.3, -r * 0.2), q + Vector2(r * 1.1, r * 1.1), q + Vector2(-r * 1.1, r * 1.1), q + Vector2(-r * 1.3, -r * 0.2)]), bk)
			ci.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r * 1.05), q + Vector2(r * 0.85, -r * 0.15), q + Vector2(r * 0.75, r * 0.75), q + Vector2(-r * 0.75, r * 0.75), q + Vector2(-r * 0.85, -r * 0.15)]), LIB_COL if done else Color(0.3, 0.85, 0.45))
		"chop_shop":     # grey gate with an orange slat
			ci.draw_rect(Rect2(q - Vector2(r * 1.2, r), Vector2(r * 2.4, r * 2)), bk)
			ci.draw_rect(Rect2(q - Vector2(r * 0.9, r * 0.7), Vector2(r * 1.8, r * 1.4)), LIB_COL if done else Color(0.7, 0.72, 0.75))
			if not done: ci.draw_rect(Rect2(q - Vector2(r * 0.9, r * 0.12), Vector2(r * 1.8, r * 0.3)), Color(1.0, 0.5, 0.08))
		"trap_house":    # black box with a red X
			ci.draw_rect(Rect2(q - Vector2(r, r), Vector2(r * 2, r * 2)), bk)
			var xc := LIB_COL if done else Color(1.0, 0.15, 0.1)
			ci.draw_line(q + Vector2(-r * 0.75, -r * 0.75), q + Vector2(r * 0.75, r * 0.75), xc, maxf(1.2, r * 0.45))
			ci.draw_line(q + Vector2(r * 0.75, -r * 0.75), q + Vector2(-r * 0.75, r * 0.75), xc, maxf(1.2, r * 0.45))
		"pursuit":       # red dot (the corner lamp)
			ci.draw_circle(q, r * 1.25, bk)
			ci.draw_circle(q, r * 0.85, LIB_COL if done else Color(1.0, 0.18, 0.12))
		"intel":
			ci.draw_rect(Rect2(q - Vector2(r * 0.9, r * 1.15), Vector2(r * 1.8, r * 2.2)), bk)
			ci.draw_rect(Rect2(q - Vector2(r * 0.6, r * 0.85), Vector2(r * 1.2, r * 1.6)), LIB_COL if done else Color(0.95, 0.85, 0.45))
		"sabotage":
			ci.draw_circle(q, r * 1.15, bk)
			ci.draw_circle(q, r * 0.75, LIB_COL if done else Color(0.9, 0.15, 0.08))
		"hvt":
			ci.draw_circle(q, r * 1.2, bk)
			ci.draw_rect(Rect2(q - Vector2(r * 0.18, r * 0.85), Vector2(r * 0.36, r * 1.7)), LIB_COL if done else Color(0.95, 0.78, 0.2))
		"defend":
			ci.draw_rect(Rect2(q - Vector2(r * 1.2, r * 0.55), Vector2(r * 2.4, r * 1.1)), bk)
			ci.draw_rect(Rect2(q - Vector2(r * 0.9, r * 0.35), Vector2(r * 1.8, r * 0.7)), LIB_COL if done else Color(0.55, 0.42, 0.22))
		_:
			ci.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r * 1.4), q + Vector2(r * 1.3, r * 1.0), q + Vector2(-r * 1.3, r * 1.0)]), bk)
			ci.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r * 0.95), q + Vector2(r * 0.85, r * 0.65), q + Vector2(-r * 0.85, r * 0.65)]), LIB_COL if done else Color(1.0, 0.5, 0.08))

func _txt(p: Vector2, s: String, sz: int, col: Color, center := false) -> void:
	var w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var q = p - Vector2(w * 0.5, 0) if center else p
	draw_string(font, q + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, col.a * 0.85))
	draw_string(font, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func _draw() -> void:
	var _pt0 = Time.get_ticks_usec()
	_draw_x()
	if opts_on: _draw_opts()
	PROF.add("hud_draw", _pt0)

func _draw_infiltration(c: Vector2) -> void:
	if map_open or opts_on or player.riding or level.cam_override or level.finished: return
	var s = level.stealth
	var y := 93.0 if level.raid and level.raid.mtype == "players_club" else 54.0
	var state: String = s.status
	var title := state
	var bar: float = s.progress
	var ink := Color("9de2c0")
	if state == "HIDDEN":
		if not level.raid:
			title = "LOOKOUTS   /   UNSEEN"
			if s.warned(player.global_position):
				title = "BLOCK WARNED"
				ink = Color("ffcf78")
		if level.sus_max > 0.04:
			title = "NOTICED"
			bar = level.sus_max
			ink = Color("ffcf78")
	elif state == "CALLING":
		title = "RADIO   /   BREAK SIGHT"
		ink = Color("ff9066")
	elif state == "ALERT":
		ink = Color("ff675f")
	else:
		ink = Color("ffcf78")
	draw_rect(Rect2(c.x - 80, y - 12, 160, 18), Color(0.01, 0.05, 0.055, 0.76))
	_txt(Vector2(c.x,y), title, 10, ink, true)
	draw_rect(Rect2(c.x - 78,y + 3,156,2), Color(ink,0.22))
	draw_rect(Rect2(c.x - 78,y + 3,156 * clampf(bar,0,1),2), ink)
	if s.bearing.is_finite():
		var dir := _bearing(s.bearing)
		var tip := c + dir * 40
		var side := dir.orthogonal() * 5
		draw_colored_polygon(PackedVector2Array([tip,tip-dir*7+side,tip-dir*7-side]),ink)
	if state in ["HIDDEN", "SEARCH", "SUSPICIOUS"]:
		var toss := "[B] DISTRACT" if s.lure_left <= 0 else "DISTRACT  %ds" % ceili(s.lure_left)
		var tip := "AIM TO MARK    %s    [F] REAR TAKEDOWN" % toss if not level.raid else toss
		_txt(Vector2(c.x, y+18),tip,10,Color("def0e4"),true)
	if s.scan > 0.0 and player.ads >= 0.65:
		if s.scan >= s.TAG_TIME: _txt(c+Vector2(0,27),"MARKED",10,Color("a9ffdf"),true)
		else: draw_arc(c,15,-PI*0.5,TAU*s.scan/s.TAG_TIME-PI*0.5,30,Color("a9ffdf"),1.5,true)

func _draw_x() -> void:
	if menu_on:
		_draw_menu()
		return
	var _pb = Time.get_ticks_usec()
	super._draw()
	PROF.add("hud_base", _pb)
	if not lobby_lines.is_empty() or coop_line != "": _draw_lobby()
	if level and level.world:
		var _pm = Time.get_ticks_usec()
		_draw_minimap_open()
		PROF.add("hud_mm", _pm)
	var W = size.x
	var H = size.y
	var c = Vector2(W, H) * 0.5
	if player == null:
		return
	if level and level.raid and not player.dead and not map_open:
		var incoming = level.raid.retake.flash
		if incoming.left > 0 and player.global_position.distance_squared_to(incoming.end) < 36.0:
			var toward := _bearing(incoming.end)
			var tip: Vector2 = c + toward * 55.0
			var edge := toward.orthogonal() * 6.0
			var warn := Color("ffca68")
			draw_colored_polygon(PackedVector2Array([tip,tip-toward*9+edge,tip-toward*9-edge]),warn)
			draw_rect(Rect2(c.x-103,c.y-91,206,21),Color(0.04,0.025,0.01,0.88))
			_txt(c + Vector2(0,-77), "FLASH  %.1f   MOVE OR TURN AWAY" % incoming.left, 10, warn, true)
			draw_rect(Rect2(c.x-103,c.y-72,206*incoming.left/incoming.FUSE,2),warn)
	var g = player.gun()
	# ---- ammo (inside the green weapon panel)
	var wr = Rect2(W - 136, H - 56, 124, 44)
	var fr := Rect2(W - 200, H - 56, 58, 44)
	_frame(fr)
	var frag_color := FILL if player.frags > 0 else Color(0.96, 0.48, 0.3)
	var icon := fr.position + Vector2(17, 16)
	draw_circle(icon, 7, frag_color)
	draw_rect(Rect2(icon + Vector2(-3, -10), Vector2(6, 5)), frag_color)
	draw_line(icon + Vector2(0, -10), icon + Vector2(9, -7), frag_color, 2.0)
	_txt(fr.position + Vector2(40, 21), str(player.frags), 15, frag_color, true)
	_txt(fr.position + Vector2(29, 37), "FRAG [H]", 10, frag_color, true)
	if g.suppressed: _txt(wr.position + Vector2(47, -19), "SUPPRESSED", 11, FILL)
	var mag: int = int(g.d.mag)
	var tw: float = min(8.6, 104.0 / mag)
	for i in mag:
		var tr = Rect2(wr.position + Vector2(10 + i * tw, 30), Vector2(max(1.5, tw - 2.4), 6))
		draw_rect(tr, FILL if i < g.ammo else Color(0.12, 0.2, 0.16))
	var inf: bool = level and level.infinite_ammo
	_txt(wr.position + Vector2(10, -4), "%d / %s" % [g.ammo, "--" if inf else str(g.reserve)], 12, Color(0.85, 0.95, 0.85) if g.ammo > mag / 4 else Color(1.0, 0.45, 0.3))
	_txt(wr.position + Vector2(wr.size.x - 4 - font.get_string_size(g.d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, -4), g.d.name, 10, EDGE)
	if player.actor.reloading():
		var u: float = player.actor.reload_t / player.actor.reload_len
		draw_rect(Rect2(c + Vector2(-30, 26), Vector2(60, 4)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(c + Vector2(-30, 26), Vector2(60 * u, 4)), FILL)
		_txt(c + Vector2(0, 44), "RELOADING", 10, FILL, true)
	elif g.ammo == 0:
		_txt(c + Vector2(0, 44), "RELOAD (R)", 10, Color(1, 0.5, 0.3), true)
	if not player.dead and not map_open:
		for cue in sniper_alerts: _draw_sniper_alert(c, cue)
		for frag in get_tree().get_nodes_in_group(&"own_frag"):
			if frag.remaining <= 0 or frag.global_position.distance_to(player.global_position + Vector3.UP) >= frag.SELF_RADIUS: continue
			_txt(c + Vector2(0, 40), "FRAG   %.1f" % frag.remaining, 13, Color("ff974b"), true)
			break
		if level.raid and player.clock < player.ready_at:
			_txt(c + Vector2(0, 24), "READYING", 9, Color("ffcb84"), true)
	# ---- crosshair (gap grows with real bloom/spread)
	if show_cross and not player.dead and not player.riding:
		var sp: float = player.spread_deg()
		var fov: float = player.cam.fov
		var gap: float = 3.0 + tan(deg_to_rad(sp)) / tan(deg_to_rad(fov * 0.5)) * H * 0.5
		var col = Color(1, 1, 1, 0.9 if player.actor.sprint < 0.5 else 0.25)
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var a: Vector2 = c + d * gap
			var b: Vector2 = c + d * (gap + 5.0)
			draw_line(a + Vector2(1, 1), b + Vector2(1, 1), Color(0, 0, 0, 0.6), 2.0)
			draw_line(a, b, col, 1.0)
		if player.shot_blocked:
			# A slashed ring stays distinct from the diagonal hitmarker.
			var warn := Color(1.0, 0.48, 0.12)
			for ink in [Color(0, 0, 0, 0.85), warn]:
				var width := 2.0 if ink == warn else 4.0
				draw_arc(c, 6.0, 0, TAU, 24, ink, width, true)
				draw_line(c + Vector2(-4, 4), c + Vector2(4, -4), ink, width, true)
			_txt(c + Vector2(0, -19), "BLOCKED", 10, warn, true)
		else:
			draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), col)
	# ---- t161u stealth meter: how close the nearest unaware guard is to spotting you (DETECTED for 4 s after a real spot)
	if level and not player.dead and level.stealth.active:
		_draw_infiltration(c)
	elif level and not player.dead:
		var det: bool = level.ai_clock - level.detected_t < 4.0
		var sv: float = 1.0 if det else level.sus_max
		if sv > 0.02:
			var bw := 96.0; var bp: Vector2 = Vector2(c.x - bw * 0.5, 58.0)
			var sc: Color = Color(1.0, 0.2, 0.15) if det else (Color(1.0, 0.75, 0.2) if sv > 0.45 else Color(0.85, 0.95, 0.85))
			draw_rect(Rect2(bp - Vector2(1, 1), Vector2(bw + 2, 7)), Color(0, 0, 0, 0.65))
			draw_rect(Rect2(bp, Vector2(bw * sv, 5)), sc)
			_txt(Vector2(c.x, bp.y - 4), "DETECTED" if det else ("SUSPICIOUS" if sv > 0.45 else "NOTICED"), 10, sc, true)
	# ---- hitmarkers + damage numbers
	for h in hits_x:
		var k: float = 1.0 - (clock - h[0]) / 0.22
		var hc = Color(1, 0.2, 0.15, k) if h[2] else (Color(1, 0.85, 0.2, k) if h[1] else Color(1, 1, 1, k))
		var s: float = 6.0 + (3.0 if h[2] else 0.0)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d * 3.0, c + d * s, hc, 1.5 if h[2] else 1.0)
	if cam:
		for m in marks:
			var t: float = clock - m[0]
			var wp: Vector3 = m[1] + Vector3(0, t * 0.9, 0)
			if cam.is_position_behind(wp):
				continue
			var sp2 = cam.unproject_position(wp) * (size / Vector2(cam.get_viewport().size))
			var a2: float = clamp(1.6 - t * 1.8, 0.0, 1.0)
			var col2 = Color(1.0, 0.85, 0.15, a2) if m[3] else Color(1, 1, 1, a2)
			var pop: int = 16 if t < 0.08 else (14 if m[3] else 12)
			_txt(sp2, str(int(round(m[2]))), pop, col2, true)
	# ---- damage direction + low health vignette
	for h in hurts:
		var k3: float = 1.0 - (clock - h[0]) / 1.2
		var dv := _bearing(h[1])
		var p0 = c + dv * 70.0
		var tn = Vector2(-dv.y, dv.x)
		draw_colored_polygon(PackedVector2Array([p0 + dv * 12.0, p0 + tn * 14.0, p0 - tn * 14.0]), Color(0.9, 0.1, 0.05, 0.7 * k3))
	if player.hp < 45.0:
		var a4: float = (1.0 - player.hp / 45.0) * (0.35 + 0.1 * sin(clock * 6.0))
		for i in 6:
			var gw = 6.0 + i * 6.0
			var col4 = Color(0.6, 0.0, 0.0, a4 * (1.0 - i / 6.0) * 0.5)
			draw_rect(Rect2(0, 0, W, gw), col4); draw_rect(Rect2(0, H - gw, W, gw), col4)
			draw_rect(Rect2(0, 0, gw, H), col4); draw_rect(Rect2(W - gw, 0, gw, H), col4)
	# ---- objective / banner / stats
	if objective != "":
		_txt(Vector2(14, 36), objective, 11, Color(0.85, 0.95, 0.85))
	if level and level.raid and level.raid.mtype == "players_club" and not map_open:
		var health: float = level.raid.job.boss_health
		if health > 0:
			draw_rect(Rect2(W*.5-110,57,220,21),Color(.06,.02,.07,.92))
			_txt(Vector2(W*.5-101,71),"KING",11,Color("ffd482"))
			draw_rect(Rect2(W*.5-62,64,162,7),Color("462539"))
			draw_rect(Rect2(W*.5-62,64,162*health,7),Color("ff408f"))
	if level and level.mode == "mission":
		var st: Dictionary = player.stats
		_txt(Vector2(14, 50), "KILLS %d   %s" % [st.kills, _fmt_time(level.mission_time)], 10, Color(0.75, 0.85, 0.75, 0.9))
	elif level and level.mode == "raid":
		var st2: Dictionary = player.stats
		_txt(Vector2(14, 50), "KILLS %d   HOSTILES %d   %s" % [st2.kills, level.raid.hostiles_left(), _fmt_time(level.mission_time)], 10, Color(0.75, 0.85, 0.75, 0.9))
		if prompt != "" and end_title == "":
			_txt(Vector2(W * 0.5, H * 0.66), prompt, 12, Color(0.95, 0.9, 0.6, 0.95), true)
	elif level and level.world and prompt != "" and end_title == "" and not map_open:
		# Leave the seated passenger and the subtitles clear of the route strip.
		var line_y: float = H * (.92 if player.riding else .66)
		var width: float = minf(W, font.get_string_size(prompt,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x + 26.)
		draw_rect(Rect2(W * 0.5 - width*.5, line_y - 13, width, 18), Color(0, 0, 0, 0.6 if player.riding else .45))
		_txt(Vector2(W * 0.5, line_y), prompt, 12, Color(0.95, 0.9, 0.6, 0.95), true)
	if flash_a > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1.0, 0.98, 0.92, clamp(flash_a, 0.0, 1.0)))
	var bt = clock - banner_t
	if bt < banner_len and banner != "":
		var a5: float = clamp(min(bt * 6.0, (banner_len - bt) * 2.0), 0.0, 1.0)
		draw_rect(Rect2(0, H * 0.26 - 16, W, 26), Color(0, 0, 0, 0.5 * a5))
		_txt(Vector2(W * 0.5, H * 0.26 + 2), banner, 16, Color(0.95, 0.9, 0.6, a5), true)
	if level and level.world and not map_open and level.world.career.reward_until > clock:
		var text: String = level.world.career.reward
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 28
		draw_rect(Rect2((W-width)*0.5, H*0.26 + 13, width, 21), Color(0.02, 0.08, 0.07, 0.92))
		_txt(Vector2(W*0.5, H*0.26 + 28), text, 11, Color(0.53, 1, 0.7), true)
	var sbt = clock - sub_t
	if sbt < sub_len and sub_txt != "" and not map_open:
		var a6: float = clamp(min(sbt * 8.0, (sub_len - sbt) * 3.0), 0.0, 1.0)
		var rows: Array = _wrap(sub_txt, 12, W * 0.62)
		var y0: float = H * 0.80 - rows.size() * 15.0
		var hw: float = 0.0
		for r in rows: hw = max(hw, font.get_string_size(r, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
		draw_rect(Rect2(W * 0.5 - hw * 0.5 - 10, y0 - 15, hw + 20, rows.size() * 15.0 + 20), Color(0, 0, 0, 0.45 * a6))
		_txt(Vector2(W * 0.5, y0 - 2), sub_spk.to_upper(), 9, Color(0.95, 0.8, 0.35, a6), true)
		for i in rows.size():
			_txt(Vector2(W * 0.5, y0 + 12 + i * 15.0), rows[i], 12, Color(1, 1, 1, a6), true)
	if level and level.world and street_txt != "" and not map_open:
		_draw_street_banner(W, H)
	if readout.size() > 0:
		var rr = Rect2(10, 108, 196, 14 + readout.size() * 12)
		draw_rect(rr, Color(0.02, 0.06, 0.05, 0.78)); draw_rect(rr, EDGE, false, 1.0)
		for i in readout.size():
			_txt(rr.position + Vector2(6, 14 + i * 12), readout[i], 10, Color(0.8, 0.95, 0.85))
	if end_title != "":
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.55))
		_txt(Vector2(W * 0.5, H * 0.32), end_title, 24, Color(0.95, 0.9, 0.6) if (end_title.begins_with("MISSION C") or end_title.begins_with("RAID C")) else Color(1, 0.35, 0.3), true)
		for i in end_lines.size():
			_txt(Vector2(W * 0.5, H * 0.32 + 30 + i * 16), end_lines[i], 12, Color(0.85, 0.95, 0.85), true)

	if level and level.world:
		_draw_block_line()
		if map_open:
			_draw_map()
	if black_a > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, clampf(black_a, 0.0, 1.0)))
		if black_txt != "":
			_txt(Vector2(W * 0.5, H * 0.5), black_txt, 14, Color(0.95, 0.9, 0.6, clampf(black_a, 0.0, 1.0)), true)

func _draw_street_banner(W: float, H: float) -> void:
	var st := clock - street_t
	if st > 3.2: return
	var a: float = clampf(minf(st / 0.45, (3.2 - st) / 0.7), 0.0, 1.0)
	var slide: float = (1.0 - clampf(st / 0.45, 0.0, 1.0)) * 26.0
	var nm := street_txt.to_upper()
	var sz := 20
	var w: float = font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var x1: float = W - 16.0 + slide
	var y: float = H - 110.0
	# soft dark plate + gold underline, right aligned (GTA style)
	draw_rect(Rect2(x1 - w - 22, y - 22, w + 26, 40), Color(0, 0, 0, 0.42 * a))
	draw_rect(Rect2(x1 - w - 22, y + 4, w + 26, 2), Color(0.95, 0.78, 0.3, 0.9 * a))
	draw_string(font, Vector2(x1 - w - 8 + 2, y + 2), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, 0.9 * a))
	draw_string(font, Vector2(x1 - w - 8, y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0.98, 0.94, 0.82, a))
	if street_sub != "":
		var w2: float = font.get_string_size(street_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		_txt(Vector2(x1 - w2 - 8, y + 15), street_sub, 9, Color(0.8, 0.88, 0.82, 0.9 * a))

static func _fmt_time(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]

# ------------------------------------------------------------------ AF-7: block line, minimap, territory map, title menu
static func tier_col(t: int) -> Color:
	return TIER_COL[clampi(t - 1, 0, 4)]

func _block_col(id: String) -> Color:
	var B = level.world.blocks
	var st: String = B.status[id]
	if st == "liberated" or st == "restored": return LIB_COL
	return tier_col(int(B.by_id[id].tier))

func _draw_block_line() -> void:
	var B = level.world.blocks
	if B.cur == "" or map_open: return
	var b: Dictionary = B.by_id[B.cur]
	var t := int(b.tier)
	var s1 := "%s  %s" % [b.id, String(b.district).to_upper()]
	_txt(Vector2(14, 50), s1, 10, Color(0.75, 0.85, 0.75, 0.9))
	var w := font.get_string_size(s1, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_txt(Vector2(22 + w, 50), "T%d %s" % [t, String(B.status[B.cur]).to_upper()], 10, tier_col(t))
	if sh_line != "":
		_txt(Vector2(14, 64), sh_line, 10, Color(1.0, 0.35, 0.28, 0.95) if sh_line.contains("ALARM") else Color(0.95, 0.72, 0.3, 0.95))

# World X/Z already correspond to east/south on the map. Rotate by the
# inverse of the camera bearing to keep forward up, without mirroring east.
func map_heading() -> float:
	var forward := -cam.global_basis.z
	return atan2(forward.x, -forward.z)

func minimap_transform(center := Vector2.ZERO, zoom := 1.0) -> Transform2D:
	return Transform2D(-map_heading(), Vector2(zoom, zoom), 0.0, center)

func _draw_minimap_open() -> void:
	var W := size.x
	var mr := Rect2(W - 104, 10, 92, 84)
	var B = level.world.blocks
	# blocks + El + border live in a clipped child drawn with one transform per frame:
	# the world-space mesh is rebuilt only when the player moves 30 m or discovers a block (was ~1 ms/frame on the PC)
	if mm_clip == null:
		mm_clip = Control.new()
		mm_clip.clip_contents = true
		mm_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mm_clip)
		mm_clip.draw.connect(_mm_clip_draw)
	mm_clip.position = mr.position + Vector2(2, 2)
	mm_clip.size = mr.size - Vector2(4, 4)
	mm_clip.visible = not map_open
	var pp: Vector3 = player.global_position
	var p2 := Vector2(pp.x, pp.z)
	mm_cache_t += get_process_delta_time()
	if mm_anchor.distance_to(p2) > 30.0 or mm_seen != B.seen.size() or mm_cache_t > 2.0:
		mm_cache_t = 0.0; mm_anchor = p2; mm_seen = B.seen.size()
		var mv := PackedVector2Array(); var mc := PackedColorArray(); var mi := PackedInt32Array()
		for di in [-2, -1, 0, 1, 2]:
			for dj in [-2, -1, 0, 1, 2]:
				for id in B.grid.get("%d,%d" % [floori(p2.x / B.CELL) + di, floori(p2.y / B.CELL) + dj], []):
					var c0: Array = B.by_id[id].c
					if p2.distance_to(Vector2(c0[0], c0[1])) > 190.0: continue
					var col: Color = MAP_FG if not B.seen.has(id) else _block_col(id).darkened(0.35)
					col.a = 0.9
					for qv in B.parts[id]:
						var poly := PackedVector2Array()
						for q in qv: poly.append(q - p2)
						var tri := Geometry2D.triangulate_polygon(poly)
						if tri.is_empty(): continue
						var b0 := mv.size()
						mv.append_array(poly)
						for _q in poly.size(): mc.append(col)
						for ti in tri: mi.append(b0 + ti)
		mm_mesh = null
		if mi.size() > 0:
			var arr := []; arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = mv; arr[Mesh.ARRAY_COLOR] = mc; arr[Mesh.ARRAY_INDEX] = mi
			mm_mesh = ArrayMesh.new()
			mm_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mm_clip.queue_redraw()
	draw_rect(mr, EDGE, false, 1.0)
	# heading readout + persistent street label under the minimap
	var hdg := posmod(roundi(rad_to_deg(map_heading())), 360)
	var card: String = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(round(hdg / 45.0)) % 8]
	var stl: String = B.street if B.street != "" else "-"
	var w1: float = font.get_string_size(stl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	draw_rect(Rect2(mr.end.x - maxf(w1, 60.0) - 8, mr.end.y + 2, maxf(w1, 60.0) + 8, 26), Color(0.02, 0.06, 0.05, 0.7))
	_txt(Vector2(mr.end.x - w1 - 4, mr.end.y + 13), stl, 9, Color(0.95, 0.92, 0.78, 0.95))
	_txt(Vector2(mr.position.x + 3, mr.end.y + 25), "%s %03d" % [card, hdg], 8, Color(0.7, 0.85, 0.75, 0.85))
	var mt := "[M] MAP"
	_txt(Vector2(mr.end.x - font.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x - 4, mr.end.y + 25), mt, 8, Color(0.7, 0.85, 0.75, 0.8))

func _draw_map() -> void:
	var Wd := size.x; var Hd := size.y
	var B = level.world.blocks
	var WD: Dictionary = level.world.W
	draw_rect(Rect2(0, 0, Wd, Hd), Color(0.01, 0.03, 0.03, 0.93))
	var mr := Rect2(12, 30, 560, 438)
	draw_rect(mr, Color(0.03, 0.08, 0.07)); draw_rect(mr, EDGE, false, 1.0)
	_txt(Vector2(14, 22), "KENSINGTON  -  TERRITORY MAP", 14, Color(0.85, 0.95, 0.85))
	_txt(Vector2(280, 21), level.world.career.status(), 11, Color(0.54, 0.97, 0.73))
	var bb: Array = level.world._bounds(WD.edge)
	var sc: float = min((mr.size.x - 16) / (bb[2] - bb[0]), (mr.size.y - 16) / (bb[3] - bb[1]))
	var off := mr.position + (mr.size - Vector2(bb[2] - bb[0], bb[3] - bb[1]) * sc) * 0.5
	var tf := func(q: Vector2) -> Vector2: return off + (q - Vector2(bb[0], bb[1])) * sc
	var edge := PackedVector2Array()
	for q in WD.edge: edge.append(tf.call(Vector2(q[0], q[1])))
	if not Geometry2D.triangulate_polygon(edge).is_empty(): draw_colored_polygon(edge, Color(0.09, 0.1, 0.11))
	for id in B.parts:
		var col := _block_col(id)
		if not B.seen.has(id): col = col.darkened(0.62)
		for qv in B.parts[id]:
			var poly := PackedVector2Array()
			for q in qv: poly.append(tf.call(q))
			draw_colored_polygon(poly, col)
			poly.append(poly[0])
			draw_polyline(poly, Color(0, 0, 0, 0.55), 1.0)
	var ef: Dictionary = WD.el_frame
	var ei: Array = WD.get("el_inside", [[ef.a[0], ef.a[1]], [ef.a[0] + ef.t[0] * ef.len, ef.a[1] + ef.t[1] * ef.len]])
	draw_line(tf.call(Vector2(ei[0][0], ei[0][1])), tf.call(Vector2(ei[1][0], ei[1][1])), Color(0.35, 0.8, 0.95), 3.0)
	# real map border + border street names
	if B.bounds.size() > 2:
		var bl := PackedVector2Array()
		for q in B.bounds: bl.append(tf.call(q))
		bl.append(bl[0])
		draw_polyline(bl, Color(0.95, 0.28, 0.2, 0.95), 2.0)
		var bn: Dictionary = WD.get("bounds_names", {})
		var cen := Vector2.ZERO
		for q in B.bounds: cen += q
		cen /= B.bounds.size()
		for side in [["south", Vector2(0, 1)], ["north", Vector2(0, -1)], ["west", Vector2(-1, 0)], ["east", Vector2(1, 0)]]:
			if not bn.has(side[0]): continue
			var best := -1e9; var bp := Vector2.ZERO; var bd := Vector2.ZERO
			for i in B.bounds.size():     # the border edge whose outward normal points most toward this side
				var e0: Vector2 = B.bounds[i]; var e1: Vector2 = B.bounds[(i + 1) % B.bounds.size()]
				var m := (e0 + e1) * 0.5
				var sc2: float = (m - cen).normalized().dot(side[1]) * e0.distance_to(e1)
				if sc2 > best: best = sc2; bp = m; bd = e1 - e0
			var sp2: Vector2 = tf.call(bp)
			var lbl: String = String(bn[side[0]]).to_upper()
			var out: Vector2 = (bp - cen).normalized() * 12.0
			_txt(sp2 + out + Vector2(0, 3), lbl, 9, Color(1.0, 0.55, 0.45, 0.95), true)
	# north arrow
	var na := Vector2(mr.end.x - 26, mr.position.y + 34)
	draw_circle(na, 15, Color(0, 0, 0, 0.55)); draw_arc(na, 15, 0, TAU, 20, EDGE, 1.0)
	draw_colored_polygon(PackedVector2Array([na + Vector2(0, -12), na + Vector2(5, 3), na + Vector2(0, 0), na + Vector2(-5, 3)]), Color(0.95, 0.3, 0.25))
	draw_colored_polygon(PackedVector2Array([na + Vector2(0, 12), na + Vector2(5, 3), na + Vector2(0, 0), na + Vector2(-5, 3)]), Color(0.8, 0.85, 0.82))
	_txt(na + Vector2(0, -17), "N", 11, Color(1.0, 0.4, 0.35), true)
	for i in WD.stations.size():
		var sp: Vector2 = tf.call(Vector2(WD.stations[i][0], WD.stations[i][1]))
		draw_rect(Rect2(sp - Vector2(3, 3), Vector2(6, 6)), Color(0.9, 0.95, 1.0))
		_txt(sp + Vector2(6, -4), String(WD.station_names[i]), 8, Color(0.75, 0.9, 1.0, 0.9))
	var SH = level.world.strong
	if SH:      # 1B: one Hong Shing stronghold per block (diamond + tier; green = liberated)
		for s in SH.list:
			var sp2: Vector2 = tf.call(Vector2(s.anchor[0], s.anchor[1]))
			var cc: Color = _sh_col(SH, String(s.id))
			draw_colored_polygon(PackedVector2Array([sp2 + Vector2(0, -5), sp2 + Vector2(5, 0), sp2 + Vector2(0, 5), sp2 + Vector2(-5, 0)]), Color(0, 0, 0, 0.8))
			draw_colored_polygon(PackedVector2Array([sp2 + Vector2(0, -4), sp2 + Vector2(4, 0), sp2 + Vector2(0, 4), sp2 + Vector2(-4, 0)]), cc)
	var RD = level.world.raids
	if RD:      # t91u: row-house raids - red door = Hong Shing row house, green = cleared
		for r in RD.list:
			var rp: Vector2 = tf.call(Vector2(r.door[0], r.door[1]))
			var rc: Color = LIB_COL if RD.is_cleared(r.id) else Color(1.0, 0.2, 0.15)
			draw_rect(Rect2(rp - Vector2(4, 6), Vector2(8, 11)), Color(0, 0, 0, 0.85))
			draw_rect(Rect2(rp - Vector2(3, 5), Vector2(6, 9)), rc)
			draw_rect(Rect2(rp + Vector2(1, -1), Vector2(1, 1)), Color(1.0, 0.85, 0.3))
	var MS = level.world.missions
	if MS:
		for m in MS.list:
			var mp: Vector2 = tf.call(Vector2(MS.door_pos(m).x, MS.door_pos(m).z))
			_mis_icon(self, String(m.type), mp, 3.6, MS.is_cleared(m.id))
	for q in B.pois:
		var pp: Vector2 = tf.call(q.p)
		if q.found:
			draw_colored_polygon(PackedVector2Array([pp + Vector2(0, -4), pp + Vector2(4, 0), pp + Vector2(0, 4), pp + Vector2(-4, 0)]), Color(0.95, 0.4, 0.75))
		else:
			_txt(pp - Vector2(2, -3), "?", 8, Color(0.7, 0.7, 0.75, 0.6))
	# player arrow
	var p3: Vector3 = player.global_position
	var pc: Vector2 = tf.call(Vector2(p3.x, p3.z))
	var f = -cam.global_transform.basis.z
	var dv := Vector2(f.x, f.z).normalized() * 9.0
	var tn := Vector2(-dv.y, dv.x) * 0.55
	draw_colored_polygon(PackedVector2Array([pc + dv, pc - dv * 0.5 + tn, pc - dv * 0.5 - tn]), Color(1, 1, 1))
	draw_arc(pc, 11.0 + 2.0 * sin(clock * 5.0), 0, TAU, 16, Color(1, 1, 1, 0.6), 1.0)
	# side panel
	var c: Dictionary = B.counts()
	var px := 588.0; var y := 44.0
	var pr := Rect2(580, 30, 262, 438)
	draw_rect(pr, Color(0.03, 0.08, 0.07)); draw_rect(pr, EDGE, false, 1.0)
	_txt(Vector2(px, y), "LIBERATED", 10, EDGE); y += 22
	_txt(Vector2(px, y), "%d%%" % int(round(c.pct)), 22, LIB_COL)
	_txt(Vector2(px + 70, y - 4), "%d / %d blocks secured" % [c.liberated, c.total], 10, Color(0.85, 0.95, 0.85)); y += 14
	draw_rect(Rect2(px, y, 240, 6), Color(0.12, 0.2, 0.16)); draw_rect(Rect2(px, y, 240 * c.pct / 100.0, 6), LIB_COL); y += 20
	var lines := [["Blocks remaining", str(c.occupied)], ["Blocks scouted", "%d / %d" % [c.discovered, c.total]],
		["Hong Shing strongholds", "%d / %d cleared" % [c.liberated, c.total]], ["Points of interest", "%d / %d found" % [c.pois_found, c.pois]],
		["Block missions", ("%d / %d done" % [level.world.missions.n_done(), level.world.missions.n_live()]) if level.world.missions else "0"],
		["Time on the street", _fmt_time(level.world.play_time)]]
	for ln in lines:
		_txt(Vector2(px, y), ln[0], 10, Color(0.7, 0.82, 0.74)); _txt(Vector2(px + 140, y), ln[1], 10, Color(0.92, 0.96, 0.9)); y += 13
	y += 4
	_txt(Vector2(px, y), "DISTRICT DIFFICULTY", 10, EDGE); y += 15
	for d in c.districts:
		var avg: float = c.districts[d][1] / max(1, c.districts[d][0])
		_txt(Vector2(px, y), String(d), 10, Color(0.85, 0.92, 0.86))
		_txt(Vector2(px + 150, y), "T%.1f  (%d)" % [avg, c.districts[d][0]], 10, tier_col(int(round(avg)))); y += 12
	y += 4
	_txt(Vector2(px, y), "LEGEND", 10, EDGE); y += 14
	var leg := [[LIB_COL, "Liberated"], [TIER_COL[0], "Tier 1  Hong Shing corner fronts"], [TIER_COL[1], "Tier 2  trap houses"], [TIER_COL[2], "Tier 3  distribution houses"],
		[TIER_COL[3], "Tier 4  fortified compounds"], [TIER_COL[4], "Tier 5  triad HQ"]]
	for e in leg:
		draw_rect(Rect2(px, y - 8, 10, 9), e[0]); _txt(Vector2(px + 16, y), e[1], 10, Color(0.85, 0.92, 0.86)); y += 13
	draw_colored_polygon(PackedVector2Array([Vector2(px + 5, y - 8), Vector2(px + 10, y - 3), Vector2(px + 5, y + 2), Vector2(px, y - 3)]), Color(0.95, 0.4, 0.75))
	_txt(Vector2(px + 16, y), "Point of interest   dim = unscouted", 10, Color(0.85, 0.92, 0.86)); y += 13
	draw_colored_polygon(PackedVector2Array([Vector2(px + 5, y - 9), Vector2(px + 9, y - 5), Vector2(px + 5, y - 1), Vector2(px + 1, y - 5)]), Color(0.95, 0.15, 0.12))
	_txt(Vector2(px + 16, y), "Hong Shing Triad stronghold (green = liberated)", 10, Color(0.85, 0.92, 0.86)); y += 13
	if level.world.raids:
		draw_colored_polygon(PackedVector2Array([Vector2(px + 5, y - 9), Vector2(px + 9, y - 5), Vector2(px + 5, y - 1), Vector2(px + 1, y - 5)]), SH_PENDING)
		_txt(Vector2(px + 16, y), "Stronghold taken - row house still to raid", 10, Color(0.85, 0.92, 0.86)); y += 13
	if level.world.raids:
		draw_rect(Rect2(px + 2, y - 10, 6, 9), Color(1.0, 0.2, 0.15))
		_txt(Vector2(px + 16, y), "Row-house raid (red door)  %d / %d cleared" % [level.world.raids.n_cleared(), level.world.raids.list.size()], 10, Color(0.85, 0.92, 0.86)); y += 13
	if level.world.missions:
		var lc := Color(0.85, 0.92, 0.86)
		_mis_icon(self, "bodega", Vector2(px + 5, y - 5), 3.6, false); _txt(Vector2(px + 14, y), "Bodega", 10, lc)
		_mis_icon(self, "courier", Vector2(px + 82, y - 4), 3.6, false); _txt(Vector2(px + 91, y), "Courier car", 10, lc); y += 13
		_mis_icon(self, "players_club", Vector2(px + 168, y - 18), 3.6, false)
		_txt(Vector2(px + 178, y - 13), "Players Club", 10, lc)
		_mis_icon(self, "stash_apt", Vector2(px + 5, y - 5), 3.6, false); _txt(Vector2(px + 14, y), "Stash", 10, lc)
		_mis_icon(self, "chop_shop", Vector2(px + 52, y - 5), 3.6, false); _txt(Vector2(px + 61, y), "Chop shop", 10, lc)
		_mis_icon(self, "trap_house", Vector2(px + 118, y - 5), 3.6, false); _txt(Vector2(px + 127, y), "Trap house", 10, lc)
		_mis_icon(self, "pursuit", Vector2(px + 190, y - 5), 3.6, false); _txt(Vector2(px + 199, y), "Runner", 10, lc); y += 13
		for entry in [["intel","Files",5], ["sabotage","Bypass",45], ["hvt","HVT",102], ["defend","Post",153]]:
			_mis_icon(self, entry[0], Vector2(px + entry[2], y - 5), 3.6, false)
			_txt(Vector2(px + entry[2] + 9, y), entry[1], 10, lc)
	var cur: String = B.cur
	if cur != "":
		var b: Dictionary = B.by_id[cur]
		_txt(Vector2(px, pr.end.y - 26), "YOU: %s  %s  T%d" % [cur, String(b.district).to_upper(), int(b.tier)], 10, tier_col(int(b.tier)))
	_txt(Vector2(px, pr.end.y - 10), "[M] / [ESC] close", 10, Color(0.65, 0.78, 0.7))

func opts_rows() -> int:
	if opts_graphics: return GRAPHICS.LABELS.size()
	return 8 if opts_title else 9

func _draw_opts() -> void:
	var gfx = level.main.graphics
	var pw := 480.0
	var ph := 428.0 if opts_graphics else (378.0 if opts_title else 410.0)
	var px := (size.x - pw) * 0.5
	var py := (size.y - ph) * 0.5
	var muted := Color(0.62, 0.75, 0.69)
	var bright := Color(0.97, 0.94, 0.82)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.02, 0.62))
	draw_rect(Rect2(px, py, pw, ph), Color(0.025, 0.055, 0.05, 0.97))
	draw_rect(Rect2(px, py, pw, ph), Color(0.29, 0.46, 0.38), false, 1.0)
	draw_rect(Rect2(px, py, pw, 3), FILL)
	var title := "SETTINGS" if opts_title else "PAUSED"
	_txt(Vector2(px + 22, py + 34), "GRAPHICS" if opts_graphics else title, 20, bright)
	var context := title if opts_graphics else "KENSINGTON   /   AFTER DARK"
	_txt(Vector2(px + pw - 22 - font.get_string_size(context, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, py + 31), context, 10, muted)
	if not opts_graphics:
		_txt(Vector2(px + 24, py + 100), "AUDIO", 10, FILL)
		draw_rect(Rect2(px + 74, py + 96, pw - 98, 1), Color(0.21, 0.35, 0.28))
	opts_rects.clear()
	opts_bars.clear()
	for i in opts_rows():
		var y := py + 48 + i * 32
		if not opts_graphics and i > 0: y += 26
		if (opts_graphics and i >= GRAPHICS.Row.RESET) or (not opts_graphics and i >= 7):
			y += 8
		var r := Rect2(px + 14, y, pw - 28, 28)
		opts_rects.append(r)
		var on := i == opts_sel
		if on:
			draw_rect(r, Color(0.085, 0.22, 0.16))
			draw_rect(Rect2(r.position, Vector2(3, r.size.y)), FILL)
		elif i == 0:
			draw_rect(r, Color(0.06, 0.12, 0.1))
		var col := bright if on else Color(0.76, 0.83, 0.79)
		var mid := Vector2(r.end.x - VALUE_INSET, r.position.y + 18)
		var accent := Color(0.65, 0.95, 0.72) if on else EDGE
		if opts_graphics:
			_txt(r.position + Vector2(10, 18), GRAPHICS.LABELS[i], 12, col)
			if i < GRAPHICS.Row.RESET:
				_txt(mid, gfx.value(i), 12, accent, true)
				_txt(mid - Vector2(70, 0), "<", 13, accent, true)
				_txt(mid + Vector2(70, 0), ">", 13, accent, true)
			continue
		if i == 0:
			_txt(r.position + Vector2(10, 18), "GRAPHICS", 13, col)
			_txt(mid, gfx.value(GRAPHICS.Row.PRESET), 12, accent, true)
			_txt(mid + Vector2(70, 0), ">", 13, accent, true)
		elif i <= 4:
			var k: String = SET.KEYS[i - 1]
			var v: float = SET.vol.get(k, SET.DEF[k])
			_txt(r.position + Vector2(10, 17), SET.LABELS[i - 1], 11, col)
			var bar := Rect2(r.position.x + 236, r.position.y + 9, 150, 8)
			opts_bars.append(bar)
			draw_rect(bar, Color(0.0, 0.0, 0.0, 0.6))
			var dim: bool = SET.mute
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * v, bar.size.y)), Color(0.35, 0.45, 0.4) if dim else FILL)
			draw_rect(bar, EDGE, false, 1.0)
			draw_rect(Rect2(bar.position.x + bar.size.x * v - 2, bar.position.y - 4, 4, 16), col)
			_txt(Vector2(r.end.x - 34, r.position.y + 17), "%d%%" % int(round(v * 100.0)), 11, col)
		elif i == 5:
			_txt(r.position + Vector2(10, 17), "MUTE ALL", 11, col)
			_txt(Vector2(r.end.x - 60, r.position.y + 17), "ON" if SET.mute else "OFF", 11, Color(1.0, 0.45, 0.3) if SET.mute else col)
		elif i == 6:
			_txt(r.position + Vector2(10, 17), "OUTPUT DEVICE", 11, col)
			var dn: String = SET.device
			if dn.length() > 30: dn = dn.substr(0, 29) + "~"
			_txt(Vector2(r.end.x - 10 - font.get_string_size("< %s >" % dn, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, r.position.y + 17), "< %s >" % dn, 10, col)
		elif i == 7:
			_txt(r.position + Vector2(10, 17), "BACK" if opts_title else "RESUME", 12, col)
		else:
			_txt(r.position + Vector2(10, 17), "SAVE & QUIT TO DESKTOP", 12, col)
	if opts_graphics:
		var hint: String = GRAPHICS.HINTS[opts_sel]
		if gfx.save_failed: hint = "Could not save preferences. Changes apply for this session."
		_txt(Vector2(size.x * 0.5, py + ph - 34), hint, 11, bright, true)
	var help := "W/S select     A/D adjust     Enter choose     Mouse wheel     Esc / B back"
	_txt(Vector2(size.x * 0.5, py + ph - 13), help, 10, muted, true)

func _draw_menu() -> void:
	var Wd := size.x; var Hd := size.y
	for i in 12:
		draw_rect(Rect2(0, Hd - (i + 1) * 18, Wd, 18), Color(0, 0, 0, 0.06 * (12 - i)))
	draw_rect(Rect2(0, 0, Wd, Hd), Color(0.02, 0.0, 0.05, 0.25))
	var tx := 56.0
	_txt(Vector2(tx, 128), "KENSINGTON:", 34, Color(0.95, 0.9, 0.78))
	_txt(Vector2(tx, 166), "AFTER DARK", 34, Color(0.92, 0.3, 0.22))
	_txt(Vector2(tx + 2, 190), "EXPLORE.  DISCOVER.  LIBERATE.  RESTORE.", 11, Color(0.78, 0.85, 0.8))
	if coop_on:
		_draw_coop(tx)
		return
	var items := ["NEW GAME", "CONTINUE", "CO-OP", "SETTINGS", "QUIT"]
	menu_rects = []
	for i in 5:
		var r := Rect2(tx, 236 + i * 34, 220, 26)
		menu_rects.append(r)
		var on := i == menu_sel
		var dis := i == 1 and not menu_has_save
		if on:
			draw_rect(r, Color(0.04, 0.12, 0.09, 0.85)); draw_rect(r, EDGE, false, 1.0)
			draw_colored_polygon(PackedVector2Array([r.position + Vector2(-12, 7), r.position + Vector2(-4, 13), r.position + Vector2(-12, 19)]), FILL)
		var col: Color = Color(0.4, 0.45, 0.42) if dis else (Color(0.95, 0.95, 0.85) if on else Color(0.75, 0.82, 0.78))
		_txt(r.position + Vector2(10, 18), items[i], 15, col)
		if i == 1 and dis:
			_txt(r.position + Vector2(118, 18), "no save", 9, Color(0.5, 0.55, 0.52))
	_txt(Vector2(tx, Hd - 22), "W/S or arrows + ENTER  -  mouse  -  pad A", 9, Color(0.6, 0.68, 0.64, 0.9))
	_txt(Vector2(Wd - 14 - font.get_string_size("PHASE 1A  OPEN WORLD", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x, Hd - 22), "PHASE 1A  OPEN WORLD", 9, Color(0.6, 0.68, 0.64, 0.9))

## t96u CO-OP submenu
func _draw_coop(tx: float) -> void:
	var Hd := size.y
	_txt(Vector2(tx, 226), "CO-OP  -  2 PLAYERS ONLINE", 13, Color(0.92, 0.3, 0.22))
	var rows := ["HOST A GAME", "JOIN  " + (coop_ip if coop_ip != "" else "type ip:port"), "BACK"]
	coop_rects = []
	for i in 3:
		var r := Rect2(tx, 240 + i * 34, 330, 26)
		coop_rects.append(r)
		var on := i == coop_sel
		if on:
			draw_rect(r, Color(0.04, 0.12, 0.09, 0.85)); draw_rect(r, EDGE, false, 1.0)
			draw_colored_polygon(PackedVector2Array([r.position + Vector2(-12, 7), r.position + Vector2(-4, 13), r.position + Vector2(-12, 19)]), FILL)
		var col: Color = Color(0.95, 0.95, 0.85) if on else Color(0.75, 0.82, 0.78)
		if i == 1 and coop_ip == "": col = Color(0.5, 0.56, 0.52) if not on else Color(0.7, 0.75, 0.7)
		var t: String = rows[i]
		if i == 1 and on and int(clock * 2.0) % 2 == 0: t += "_"
		_txt(r.position + Vector2(10, 18), t, 15, col)
	if coop_status != "":
		_txt(Vector2(tx, 352), coop_status, 11, Color(1.0, 0.8, 0.35))
	_txt(Vector2(tx, 378), "HOST: you play your own save; your friend drops in next to you.", 9, Color(0.7, 0.78, 0.74))
	_txt(Vector2(tx, 392), "JOIN: type the address from the host's lobby panel (Ctrl+V pastes).", 9, Color(0.7, 0.78, 0.74))
	_txt(Vector2(tx, 406), "Port 24565 UDP. Same PC test: 127.0.0.1", 9, Color(0.7, 0.78, 0.74))
	_txt(Vector2(tx, Hd - 22), "UP/DOWN + ENTER  -  type the address on JOIN  -  ESC back", 9, Color(0.6, 0.68, 0.64, 0.9))

func _draw_lobby() -> void:
	var Wd := size.x
	if not lobby_lines.is_empty():
		var w := 0.0
		for l in lobby_lines: w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x)
		var r := Rect2(Wd * 0.5 - w * 0.5 - 10, 74, w + 20, lobby_lines.size() * 14 + 10)
		draw_rect(r, PANEL); draw_rect(r, EDGE, false, 1.0)
		for i in lobby_lines.size():
			var c: Color = Color(1.0, 0.8, 0.35) if i == 0 else (Color(0.95, 0.95, 0.85) if i < lobby_lines.size() - 1 else Color(0.55, 0.9, 0.6, 0.6 + 0.4 * absf(sin(clock * 3.0))))
			if String(lobby_lines[i]).begins_with("UPnP FAILED"): c = Color(1.0, 0.45, 0.35)
			_txt(r.position + Vector2(10, 17 + i * 14), lobby_lines[i], 10, c)
	elif coop_line != "":
		_txt(Vector2(Wd * 0.5, 40), coop_line, 9, Color(0.75, 0.95, 0.8, 0.9), true)

func _mm_clip_draw() -> void:
	if player == null or cam == null or level == null or level.world == null: return
	var B = level.world.blocks
	var pp: Vector3 = player.global_position
	var p2 := Vector2(pp.x, pp.z)
	var k := 0.85
	var cl: Vector2 = mm_clip.size * 0.5
	var base := minimap_transform(cl, k)
	mm_clip.draw_set_transform_matrix(base * Transform2D(0.0, mm_anchor - p2))
	if mm_mesh: mm_clip.draw_mesh(mm_mesh, null)
	mm_clip.draw_set_transform_matrix(base * Transform2D(0.0, -p2))
	var ef: Dictionary = level.world.W.el_frame
	var a := Vector2(ef.a[0], ef.a[1]); var tt := Vector2(ef.t[0], ef.t[1])
	mm_clip.draw_line(a, a + tt * float(ef.len), Color(0.45, 0.85, 0.95, 0.9), 2.0 / k)
	if B.bounds.size() > 2:
		var bl := PackedVector2Array(B.bounds); bl.append(B.bounds[0])
		mm_clip.draw_polyline(bl, Color(0.95, 0.28, 0.2, 0.95), 2.0 / k)
	var SH = level.world.strong
	if SH:      # 1B stronghold markers: red diamond = Hong Shing held, green = liberated
		for s in SH.list:
			var q := Vector2(s.anchor[0], s.anchor[1])
			if q.distance_to(p2) > 120.0: continue
			var cc: Color = _sh_col(SH, String(s.id))
			var r: float = 4.0 / k
			mm_clip.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r), q + Vector2(r, 0), q + Vector2(0, r), q + Vector2(-r, 0)]), cc)
	var RD = level.world.raids
	if RD:      # t91u: row-house raid doors
		for rr in RD.list:
			var q2 := Vector2(rr.door[0], rr.door[1])
			if q2.distance_to(p2) > 120.0: continue
			var r2: float = 3.5 / k
			mm_clip.draw_rect(Rect2(q2 - Vector2(r2 * 0.8, r2 * 1.2), Vector2(r2 * 1.6, r2 * 2.4)), Color(0, 0, 0, 0.9))
			mm_clip.draw_rect(Rect2(q2 - Vector2(r2 * 0.55, r2 * 0.95), Vector2(r2 * 1.1, r2 * 1.9)), LIB_COL if RD.is_cleared(rr.id) else Color(1.0, 0.2, 0.15))
	var MS = level.world.missions
	if MS:      # t108u block mission markers
		for m in MS.list:
			var q6 := Vector2(MS.door_pos(m).x, MS.door_pos(m).z)
			if q6.distance_to(p2) > 120.0: continue
			_mis_icon(mm_clip, String(m.type), q6, 3.4 / k, MS.is_cleared(m.id))
	# Draw actors over the streets with the same rotation and scale as the blocks.
	for q3 in mm_foes:
		var r3: float = 2.2 / k
		mm_clip.draw_rect(Rect2(q3 - Vector2(r3, r3), Vector2(r3 * 2, r3 * 2)), Color(0.95, 0.2, 0.2))
	for q4 in mm_mates:
		var q5: Vector2 = q4
		if q5.distance_to(p2) > 40.0: q5 = p2 + (q5 - p2).normalized() * 40.0     # far away: pinned to the rim
		mm_clip.draw_circle(q5, 3.4 / k, Color(0, 0, 0, 0.8))
		mm_clip.draw_circle(q5, 2.6 / k, Color(0.3, 0.9, 1.0))
	mm_clip.draw_set_transform_matrix(Transform2D.IDENTITY)
	mm_clip.draw_colored_polygon(PackedVector2Array([cl + Vector2(0, -6), cl + Vector2(6, 5), cl + Vector2(-6, 5)]), Color(0.45, 0.95, 0.6))
	# compass: the minimap turns with the camera, so N/E/S/W ride the rim (N in red)
	for cd in [[Vector2(0, -1), "N"], [Vector2(1, 0), "E"], [Vector2(0, 1), "S"], [Vector2(-1, 0), "W"]]:
		var dv: Vector2 = base.basis_xform(cd[0]).normalized()
		var q: Vector2 = cl + Vector2(dv.x * 43.0, dv.y * 39.0)
		q = Vector2(clampf(q.x, 7.0, mm_clip.size.x - 7.0), clampf(q.y, 9.5, mm_clip.size.y - 3.0))
		var isn: bool = cd[1] == "N"
		mm_clip.draw_circle(q + Vector2(0, -3), 5.5 if isn else 4.5, Color(0, 0, 0, 0.7))
		if isn: mm_clip.draw_arc(q + Vector2(0, -3), 5.5, 0, TAU, 12, Color(0.95, 0.3, 0.25), 1.0)
		var sz: int = 9 if isn else 8
		var tcol: Color = Color(1.0, 0.35, 0.3) if isn else Color(0.85, 0.95, 0.88)
		var tw: float = font.get_string_size(cd[1], HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var tq: Vector2 = q + Vector2(-tw * 0.5, 0.5)
		mm_clip.draw_string(font, tq + Vector2(1, 1), cd[1], HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, 0.85))
		mm_clip.draw_string(font, tq, cd[1], HORIZONTAL_ALIGNMENT_LEFT, -1, sz, tcol)
