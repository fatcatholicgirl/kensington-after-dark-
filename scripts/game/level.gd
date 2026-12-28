## Builds and runs a playable level inside the 854x480 (16:9) SubViewport:
##   "range"   : gunplay test range (lanes at 10/25/50 m, strafing + crouched dummies, vault/cover blocks,
##               live DPS / TTK / RPM / accuracy / latency / frame-time readouts)
##   "mission" : ENCOUNTER 01 "Under the El" - wet-night Kensington Ave, 3 escalating K&A waves (13 enemies),
##               squad (Choi MP5, Miller FAL), ammo crates + drops, extraction, stats, instant restart.
## Environment GLBs get trimesh collision so bullets and the camera hit the real geometry.
extends Node3D
const PROF = preload("res://scripts/game/prof.gd")

const AS = preload("res://scripts/assets.gd")
const PLAYER = preload("res://scripts/game/player.gd")
const NPC = preload("res://scripts/game/npc.gd")
const FX = preload("res://scripts/game/fx.gd")
const AUDIO = preload("res://scripts/game/audio.gd")
const FRAG = preload("res://scripts/game/frag.gd")
var next_frag := 0
const RAID = preload("res://scripts/game/raid.gd")
const WORLD = preload("res://scripts/game/world.gd")

var mode := "mission"
var main = null
var cam: Camera3D
var hud
var fx
var audio
var player
var npcs: Array = []
var squad: Array = []
var cover_pts: Array = []
var cover_list: Array = []          # AI v2: {p: spot behind the cover, n: outward normal, low: bool, ok: -1/0/1, owner: npc}
var tokens: Dictionary = {}         # enemy id -> burst expiry (ai_clock): at most 2-3 enemies shoot at once
var ai_clock := 0.0
var sus_max := 0.0                  # t161u stealth: highest suspicion any unaware enemy has of a player (0..1)
var sus_t := -10.0                  # ai_clock when sus_max was last raised
var detected_t := -10.0             # ai_clock when an enemy last spotted a player for real
var flank_until := 0.0              # t161u: one enemy at a time goes round to flank a player camping cover
var ai_cover_q := 0                 # cover searches this frame (budget)
var push_until := 0.0               # one enemy pushes while the player reloads
var kills_by := {"player": 0, "squad": 0}
var dmg_taken := 0.0
var hp_min := 100.0
var player_deaths := 0
var ai_shots := {"enemy": 0, "squad": 0, "enemy_hit": 0, "squad_hit": 0, "blind": 0, "retreats": 0, "pushes": 0, "peeks": 0}
var pickups: Array = []        # [node, pos, kind]
var infinite_ammo := false
var god := false
var dummies_fight := false
var env: Environment
var phase := 0
var mission_time := 0.0
var finished := false
var extract := Vector3(2.0, 0.0, -40.0)
var waves := {}
var world = null               # AF-7 open world (--mode=open)
var net = null                 # t96u co-op session (main.gd's Net node); role "" = single-player
var cam_hold := false         # 1D --popshow lineup: player.gd leaves the camera alone, the world keeps ticking
var cam_override := false      # menu fly-by / aerial shots own the camera
var next_pk := 0               # t98u pickup ids (co-op sync)
var raid = null                # AF-5 raid builder/director (--mode=raid)
var stealth := preload("res://scripts/game/infiltration.gd").new(self)
var indoor_k := 0.0            # 0 street .. 1 inside (tighter camera, fog off)
var no_collide := ["decal", "poster", "grass", "manhole", "storm_drain", "puddle", "graffiti", "kensington"]

func build(m: String, camera: Camera3D, h) -> void:
	mode = m
	cam = camera
	hud = h
	audio = AUDIO.new(); add_child(audio)
	fx = FX.new(); add_child(fx)
	if mode == "range":
		_build_range()
	elif mode == "raid":
		raid = RAID.new()
		add_child(raid)
		raid.build(self)
		audio.ambience("rain_loop", -14)
	elif mode == "open":
		world = WORLD.new()
		add_child(world)
		world.build(self)
		h.map_blocks = []
	else:
		_build_street()
	hud.player = player
	hud.level = self
	hud.cam = cam
	hud.set_weapon(player.gun())
	# parse every character/weapon GLB now so later waves spawn without disk/GLTF hitches
	for mdl in ["hst_dealer", "hst_enforcer", "hst_boss", "v3_choi", "v3_miller"]:
		AS.load_glb("assets/characters/%s.glb" % mdl).free()
	for g in ["fn_fal", "mp5", "glock17", "muzzle_flash_1", "muzzle_flash_2"]:
		AS.load_glb("assets/guns/%s.glb" % g).free()

var _warm := 0
func _prewarm_fx() -> void:
	# draw one of every FX material in view during the first frames so shaders compile before the first firefight
	_warm += 1
	if _warm > 3:
		fx.prewarm_end()
		return
	fx.prewarm(cam.global_position - cam.global_transform.basis.z * 1.0)

# ------------------------------------------------------------------ helpers
func _tile(tex: String, scale: Vector3, rough: float, col := Color.WHITE) -> StandardMaterial3D:
	var img = Image.load_from_file(AS.path_abs("assets/env/%s.png" % tex))
	img.generate_mipmaps()
	var m = StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_scale = scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = rough
	m.albedo_color = col
	return m

func _sbox(pos: Vector3, size: Vector3, mat: Material, collide := true, cover := false) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	add_child(mi)
	if collide:
		var sb = StaticBody3D.new()
		var cs = CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = size
		cs.shape = bs; sb.add_child(cs); mi.add_child(sb)
	if cover:
		_cover_around(pos, size)
	return mi

var cover_boxes: Array = []     # [c, size, low] of every cover object (floor-plan / debug)
func _cover_around(c: Vector3, size: Vector3, y0 := 0.0) -> void:
	cover_boxes.append([Vector3(c.x, y0, c.z), size, size.y < 1.35])
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var off: float = (abs(d.x) * size.x + abs(d.z) * size.z) * 0.5 + 0.6
		cover_pts.append(Vector3(c.x, 0.0, c.z) + d * off)
		cover_list.append({"p": Vector3(c.x, y0, c.z) + d * off, "n": d, "low": size.y < 1.35, "ok": -1, "owner": null})

## indoor/outdoor prop cover for the raid: a box of `size` centred at c (c.y = floor), 0.55 m spots on the four sides
func add_cover(c: Vector3, size: Vector3, low: bool, sides := 15) -> void:
	cover_boxes.append([c, size, low])
	var i := 0
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		if sides & (1 << i):
			var off: float = (abs(d.x) * size.x + abs(d.z) * size.z) * 0.5 + 0.55
			var pp = Vector3(c.x, c.y, c.z) + d * off
			cover_list.append({"p": pp, "n": d, "low": low, "ok": -1, "owner": null})
		i += 1

func cover_ok(c: Dictionary) -> bool:
	if c.ok >= 0:
		return c.ok == 1
	var q = PhysicsShapeQueryParameters3D.new()
	var sh = SphereShape3D.new(); sh.radius = 0.24
	q.shape = sh; q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, (c.p as Vector3) + Vector3(0, 0.6, 0))
	var hit = get_world_3d().direct_space_state.intersect_shape(q, 1)
	c.ok = 0 if hit.size() > 0 else 1
	return c.ok == 1

## at most 3 enemies (2 when the player is hurt) may be mid-burst on the player's side at any moment
func attack_ok(n, burst_s: float) -> bool:
	var id = n.get_instance_id()
	if tokens.get(id, -1.0) > ai_clock:
		return true
	var cnt := 0
	for k in tokens.keys():
		if tokens[k] > ai_clock: cnt += 1
		else: tokens.erase(k)
	var mx := 3
	if player != null and player.hp < 55.0: mx = 2
	if player != null and player.hp < 35.0: mx = 1
	if raid != null and raid.phase == 2 and raid.entry_clock < 7.0: mx = min(mx, 2)   # breach shock: not everyone is on target yet
	if cnt >= mx:
		return false
	tokens[id] = ai_clock + burst_s
	return true

func try_flank() -> bool:
	if flank_until > ai_clock:
		return false
	flank_until = ai_clock + 8.0
	return true

func try_push(n) -> bool:
	if push_until > ai_clock:
		return false
	push_until = ai_clock + 2.6
	return true

func place(n: String, p: Vector3, ry: float, collide := true, cover := false) -> Node3D:
	var a = AS.load_glb("assets/env/%s.glb" % n)
	a.position = p
	a.rotation_degrees.y = ry
	add_child(a)
	var skip = not collide
	for k in no_collide:
		if n.contains(k): skip = true
	if not skip:
		for mi in a.find_children("*", "MeshInstance3D", true, false):
			var sb = StaticBody3D.new()
			var cs = CollisionShape3D.new()
			cs.shape = (mi as MeshInstance3D).mesh.create_trimesh_shape()
			sb.add_child(cs)
			mi.add_child(sb)
	if cover:
		var bb = _aabb(a)
		_cover_around(bb.get_center(), bb.size)
	# distance culling for street furniture (hidden in the fog anyway) -> fewer draw calls on HD 630
	var vr = 0.0
	for k in ["decal", "poster", "trash", "cone", "grass", "manhole", "recycle", "mailbox", "signs"]:
		if n.contains(k): vr = 32.0 if old_look else 40.0
	for k in ["pole", "lamp", "pallets", "crate", "barrier", "dumpster", "sedan"]:
		if n.contains(k): vr = 48.0 if old_look else 70.0   # fog no longer hides them at 48 m
	if vr > 0.0:
		for mi in a.find_children("*", "GeometryInstance3D", true, false):
			(mi as GeometryInstance3D).visibility_range_end = vr
	return a

func _aabb(n: Node) -> AABB:
	var box = AABB(); var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi = c as MeshInstance3D
		var b: AABB = mi.global_transform * mi.get_aabb()
		if first: box = b; first = false
		else: box = box.merge(b)
	return box

func _light(pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l = OmniLight3D.new()
	l.position = pos; l.light_color = col; l.light_energy = energy; l.omni_range = rng; l.omni_attenuation = 1.2
	add_child(l)

func _spot(pos: Vector3, dir: Vector3, col: Color, energy: float, rng: float, ang: float, shadow: bool) -> void:
	var l = SpotLight3D.new()
	l.light_color = col; l.light_energy = energy; l.spot_range = rng; l.spot_angle = ang; l.shadow_enabled = shadow
	add_child(l)
	l.position = pos
	l.look_at(pos + dir, Vector3.RIGHT)

var old_look := false   # --lookold: c8 fog + glossy ground (for before/after screenshots)
var look_c13 := false  # --lookc13: c13 lighting (pre-brightness) with c11 fog/ground

var flat_sky := false   # --flatsky: the old flat colour sky (before/after + fallback)

## t106u: PS2 Philly night sky (shaders/kad_night_sky.gdshader): sodium city glow, low lit clouds, faint moon, few stars.
## Same environment for the open world, the street start of raids, the mission street and co-op host + client.
## The Sky + ShaderMaterial hang off `env` (freed with the WorldEnvironment); nothing static, nothing cached (exit-crash safe).
func _night_sky() -> void:
	var sh := Shader.new()
	sh.code = FileAccess.get_file_as_string(AS.path_abs("shaders/kad_night_sky.gdshader"))
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED   # never build a radiance map from the animated sky
	env.fog_sky_affect = 0.0       # the sky owns its horizon glow; the fog colour is tuned to meet it
	env.fog_light_color = env.fog_light_color.lerp(Color(0.30, 0.20, 0.25), 0.22)

func _exit_tree() -> void:
	if stealth.street_slow > 0: Engine.time_scale = 1.0
	if env: env.sky = null

func _environment(night: bool) -> void:
	var we = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.085, 0.14) if night else Color(0.12, 0.12, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.42, 0.55) if night else Color(0.6, 0.6, 0.62)
	env.ambient_light_energy = 0.6 if night else 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.16, 0.13, 0.19) if night else Color(0.2, 0.2, 0.22)
	env.fog_density = 0.035 if night else 0.008
	if night and not old_look:
		# VISIBILITY (c11): depth fog that starts far out (street readable at 30-50 m), lighter fog + ambient,
		# still a dark violet night. Old: exponential fog density 0.035 (only ~35% visible at 30 m), ambient 0.6.
		env.ambient_light_color = Color(0.46, 0.46, 0.58)
		env.ambient_light_energy = 0.74
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = Color(0.2, 0.17, 0.25)
		env.fog_density = 0.85            # max fog opacity at/after fog_depth_end
		env.fog_depth_begin = 24.0
		env.fog_depth_end = 120.0
		env.fog_depth_curve = 1.4
		if not look_c13:
			# BRIGHTNESS (c14): target ~30-50% lift, dark violet night, lamp pools vs darker gaps.
			# First take stacked to +115% luma (too bright/washed). This pass is the shipped set.
			# c13: ambient (0.46,0.46,0.58)x0.74, fog (0.2,0.17,0.25), exposure 1.05
			env.ambient_light_color = Color(0.50, 0.52, 0.66)
			env.ambient_light_energy = 0.94
			env.fog_light_color = Color(0.22, 0.19, 0.28)   # slightly lighter; distances unchanged
			env.tonemap_exposure = 1.12
	if night and not old_look and not look_c13 and not flat_sky:
		_night_sky()
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if not night or old_look or look_c13:
		env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.8
	env.adjustment_contrast = 1.08
	we.environment = env
	add_child(we)

func _spawn_player(p: Vector3, ry: float) -> void:
	player = PLAYER.new()
	player.level = self
	player.cam = cam
	player.position = p
	player.rotation.y = ry
	add_child(player)

## 1B: the Hong Shing Triad is the only crime faction -> every old generic gang model maps onto the 3 sheet looks
const HST_LOOK := {"enemy_hoodie": "hst_dealer", "enemy_cap": "hst_dealer", "enemy_jacket": "hst_enforcer", "v3_ka_guard": "hst_enforcer", "hero_ka_guard": "hst_enforcer"}

func spawn_npc(model: String, wid: String, team: String, arch: String, p: Vector3, ry: float, patrol := []) -> Node:
	if team == "enemy":
		model = "hst_boss" if arch == "heavy" else HST_LOOK.get(model, model)
	var n = NPC.new()
	n.position = p
	n.rotation.y = ry
	add_child(n)
	n.setup(self, model, wid, team, arch)
	n.patrol = patrol
	if team == "squad":
		squad.append(n)
	npcs.append(n)
	return n

func squad_list() -> Array:
	return squad

## t96u: every player the AI may target (single-player: just you)
func players_list() -> Array:
	if net == null or net.role == "": return [player]
	return [player] + net.puppet_list()

# ------------------------------------------------------------------ AI services
func notify_shot(pos: Vector3, radius: float, src, muzzle := Vector3.INF, impact := Vector3.INF) -> void:
	if stealth.active and (src == player or (src and "is_puppet" in src)):
		stealth.alarm(pos)
	if world and world.pop: world.pop.on_shot(pos, radius)
	for n in npcs:
		if n.team == "enemy" and not n.dead and n != src and n.global_position.distance_to(pos) < radius:
			n.hear(pos, src if src == player or (src and src.team != "enemy") else null)
			if muzzle.is_finite() and impact.is_finite() and n.state == n.S.COMBAT and not n.is_dummy:
				var chest: Vector3 = n.chest()
				var near := Geometry3D.get_closest_point_to_segment(chest, muzzle, impact)
				if chest.distance_squared_to(near) < 1.0: n._under_fire(near)
	if src == player and mode == "mission" and phase == 1:
		_start_wave(2)

func notify_noise(pos: Vector3, radius: float, src = null) -> void:
	for n in npcs:
		if n.team == "enemy" and not n.dead and n.global_position.distance_to(pos) < radius:
			n.hear(pos, player if src == null else src)

func best_cover(from: Vector3, threat: Vector3):
	var space = get_world_3d().direct_space_state
	var best = null
	var bs = 1e9
	for c in cover_pts:
		var d: float = c.distance_to(from)
		if d > 16.0: continue
		var td: float = c.distance_to(threat)
		if td < 7.0 or td > 32.0: continue
		var q = PhysicsRayQueryParameters3D.create(c + Vector3(0, 0.7, 0), threat + Vector3(0, 1.0, 0), 1)
		var r = space.intersect_ray(q)
		if r.is_empty() or (r.position as Vector3).distance_to(c) > 2.2: continue
		# prefer cover that closes to a 12-20 m fight (keeps riflemen pushing instead of camping at 35 m)
		var s = d + randf() * 3.0 + abs(td - 16.0) * 0.8
		if s < bs:
			bs = s; best = c
	return best

func on_npc_dead(n) -> void:
	if n.is_dummy:
		return
	if n.team == "enemy":
		kills_by[n.killer_team if n.killer_team in kills_by else "player"] += 1
		_pickup(n.global_position + Vector3(randf_range(-0.4, 0.4), 0.15, randf_range(-0.4, 0.4)), "ammo_small")
	if raid != null:        # stand-alone raid scene or a seamless on-block raid (t130u)
		raid.on_npc_dead(n)
		if mode == "raid": return
	_check_waves()

func respawn_dummy(n) -> void:
	var home: Vector3 = n.dummy_home
	var mv: float = n.dummy_move
	var model: String = n.model_name
	var wid: String = n.gun_id
	var ry: float = n.body_yaw
	npcs.erase(n)
	n.queue_free()
	var d = spawn_npc(model, wid, "enemy", "rifleman", home, ry)
	d.is_dummy = true
	d.dummy_home = home
	d.dummy_move = mv
	d.state = d.S.IDLE
	d.actor.crouch_target = 1.0 if home.z < -19.0 and home.z > -21.0 else 0.0

func on_player_dead() -> void:
	if mode == "range":
		await get_tree().create_timer(1.5).timeout
		player.hp = 100.0
		player.dead = false
		player.actor.dead = false
		player.actor.frozen = false
		player.actor.model.rotation = Vector3.ZERO
		player.actor.model.position = Vector3.ZERO
		return
	player_deaths += 1
	if net and net.coop_live() and mode in ["open", "raid"]:     # t96u/t98u co-op: down -> bleed out / revive / respawn (net.gd)
		Engine.time_scale = 1.0
		net.on_local_dead()
		return
	finished = true
	hud.end_title = "MISSION FAILED"
	hud.end_lines = ["Reid is down.", "", "ENTER / R / START  -  restart encounter"]
	if raid != null and mode == "open":      # t130u: down inside an on-block raid house
		Engine.time_scale = 1.0
		hud.end_lines = ["Reid is down.", "Choi and Miller drag you out to the stoop. The guards you dropped stay down.", "", "ENTER / R / START  -  back to the block"]
	if mode == "raid":
		Engine.time_scale = 1.0
		hud.end_lines = ["Reid is down.  Time %s   Kills %d" % [hud._fmt_time(mission_time), player.stats.kills], "", "ENTER / R / START  -  restart raid        F9  -  street mission"]
		if raid and raid.cfg.get("world", false):
			hud.end_lines = ["Reid is down.  Time %s   Kills %d" % [hud._fmt_time(mission_time), player.stats.kills],
				"Choi and Miller drag you out. The guards you dropped stay down.", "", "ENTER / R / START  -  back to the block"]

# ------------------------------------------------------------------ pickups
func _pickup(p: Vector3, kind: String) -> void:
	var a: Node3D
	if kind == "ammo_crate":
		a = AS.load_glb("assets/env/rh_crate_wood.glb")
		a.scale = Vector3.ONE * 0.55
	else:
		var mi = MeshInstance3D.new()
		var bm = BoxMesh.new(); bm.size = Vector3(0.26, 0.14, 0.16)
		var m = StandardMaterial3D.new(); m.albedo_color = Color(0.32, 0.36, 0.18); m.emission_enabled = true; m.emission = Color(0.25, 0.3, 0.1)
		mi.mesh = bm; mi.material_override = m
		a = mi
	a.position = p
	add_child(a)
	next_pk += 1
	pickups.append([a, p, kind, next_pk])
	if net and net.is_host(): net.pickup_new(next_pk, p, kind)

## t98u: the client shows the host's pickups (net.gd h_pk*): same look, no local consume
func remote_pickup(id: int, p: Vector3, kind: String) -> void:
	for pk in pickups:
		if pk[3] == id: return
	_pickup(p, kind)
	pickups[-1][3] = id

func remove_pickup(id: int) -> void:
	for pk in pickups.duplicate():
		if pk[3] == id:
			if is_instance_valid(pk[0]): (pk[0] as Node3D).queue_free()
			pickups.erase(pk)

func in_raid_room(at: Vector3) -> bool:
	return raid != null and raid.room_of(raid.LP(at)) not in raid.OUTSIDE

func throw_frag(who, dir: Vector3) -> bool:
	if not dir.is_finite() or dir.is_zero_approx(): return false
	dir = dir.normalized()
	var start: Vector3 = who.global_position + Vector3.UP * (1.05 if who.crouched else 1.48)
	if who.get("in_cover") == true and who.get("cover_n") != null:
		var lean := float(who.actor.lean) if who.get("actor") else 0.0
		var ads := float(who.ads) if who.get("ads") != null else 0.0
		var rid: RID = who.cover_rid if who.get("cover_rid") is RID else RID()
		start = PLAYER.cleared_origin(get_world_3d().direct_space_state, start, dir, who.cover_n, bool(who.cover_low), lean, ads, [who.get_rid()], rid, float(who.yaw))
	var indoors := in_raid_room(who.global_position) or in_raid_room(who.global_position + dir * 2.0)
	var motion: Vector3 = dir * 24.0 + Vector3.UP * 5.5 + who.velocity.limit_length(8.0) * 0.75
	if indoors:
		motion = dir * (9.0 if who.crouched else 13.0) + Vector3.UP * 1.2 + who.velocity.limit_length(3.0) * 0.2
	if not FRAG.can_release(get_world_3d().direct_space_state, start, motion):
		if who == player: hud.say("THROW BLOCKED   /   FRAG KEPT", 1.1)
		return false
	next_frag += 1
	spawn_frag(who, next_frag, start, motion, false)
	if net and net.is_host(): net.frag_thrown(next_frag, start, motion, who == player)
	return true

func spawn_frag(who, id: int, start: Vector3, motion: Vector3, replica: bool) -> void:
	var frag := FRAG.new()
	frag.name = "Frag_%d" % id
	add_child(frag)
	frag.launch(self, who, id, start, motion, replica)

func give_ammo(full: bool, announce := true) -> void:
	if full: player.frags = FRAG.CAPACITY
	for g in player.guns:
		g.reserve = min(g.reserve + (int(g.d.mag) * (2 if full else 1)), int(g.d.reserve) * 2)
	audio.play("ui", -2)
	if announce: hud.say("+ AMMO" if not full else "AMMO + FRAG RESUPPLIED", 1.0)

func _update_pickups() -> void:
	var keep: Array = []
	var brackets: Array = []
	for pk in pickups:
		var p: Vector3 = pk[1]
		if p.distance_to(player.global_position) < 2.4 and not player.dead and net and net.is_client():
			net.claim_pickup(pk[3])         # t98u: host decides; the box stays until it answers
			keep.append(pk)
			continue
		if p.distance_to(player.global_position) < 2.4 and not player.dead:   # generous magnet radius
			if net and net.is_host(): net.pickup_gone(pk[3])
			give_ammo(pk[2] == "ammo_crate")
			(pk[0] as Node3D).queue_free()
			continue
		keep.append(pk)
		if p.distance_to(player.global_position) < 14.0:
			brackets.append(p + Vector3(0, 0.3, 0))
	pickups = keep
	if mode == "mission" and phase >= 4:
		brackets.append(extract + Vector3(0, 1.2, 0))
	if raid != null:
		if raid.phase < 2:
			brackets.append(raid.G(raid.front_door_pos + Vector3.UP * 1.3))
		elif raid.mtype == "players_club":
			if not raid.secured and raid.job.left == 0:
				var next: Vector3 = raid.G(raid.job.target() + Vector3.UP * 1.1)
				if player.global_position.distance_to(next) < 9.0: brackets.append(next)
		elif not raid.secured and player.global_position.distance_to(raid.G(raid.stash_pos)) < 9.0:
			brackets.append(raid.G(raid.stash_pos + Vector3(0, 1.1, 0)))
	hud.interact = brackets

# ------------------------------------------------------------------ per frame
func _process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_process_x(dt)
	PROF.add("level", _pt0)

func _process_x(dt: float) -> void:
	if player == null:
		return
	ai_clock += dt
	ai_cover_q = 0
	if _warm <= 4:
		_prewarm_fx()
	stealth.tick(dt, dt / maxf(Engine.time_scale,0.01))
	_update_pickups()
	# HUD: spotted enemies (red triangles + minimap dots), squad health
	var marked: Array = []
	var dots: Array = []
	# Open-world markers are drawn once in world coordinates by the clipped
	# map. Standalone levels use player-relative offsets on the base HUD.
	var compass: Transform2D = Transform2D.IDENTITY if world else hud.minimap_transform()
	var coop: bool = net != null and net.coop_live()
	var foes_w: Array = []
	for n in (net.ghost_list() if coop and net.is_client() else npcs):     # t98u: the client marks the host's replicated guards
		if n.dead or n.team != "enemy": continue
		var rel: Vector3 = n.global_position - player.global_position
		if stealth.active and (n.lookout or (raid and (mode == "raid" or n.raid_npc))):
			var tag = stealth.tags.get(n)
			if tag == null: continue
			if tag.visible: marked.append(n)
			var last: Vector3 = tag.at
			if world: foes_w.append(Vector2(last.x,last.z))
			else: dots.append(compass * Vector2(last.x - player.global_position.x, last.z - player.global_position.z))
			continue
		if n.aware() and rel.length() < 45.0 and n._target_visible_cached:
			marked.append(n)
		if rel.length() < 40.0 and (n.aware() or rel.length() < 18.0):
			if world: foes_w.append(Vector2(n.global_position.x, n.global_position.z))
			else: dots.append(compass * Vector2(rel.x, rel.z))
	hud.enemies = marked
	hud.mm_foes = foes_w
	hud.map_dots = dots.filter(func(d): return abs(d.x) < 42 and abs(d.y) < 38)
	var sq = [["reid", player.hp / 100.0]]
	for s in squad:
		sq.append([s.model_name.replace("v3_", ""), s.hp / s.max_hp])
	if coop:     # t98u: partner on the squad panel + minimap (cyan), enemy dots on the open-world minimap
		var mw: Array = []; var mr: Array = []
		for pp in net.puppet_list():
			if not pp.has_data: continue
			sq.append(["reid", 0.0 if pp.dead else pp.hp / 100.0])
			if world:
				mw.append(Vector2(pp.global_position.x, pp.global_position.z))
			else:
				var offset: Vector3 = pp.global_position - player.global_position
				var rv := compass * Vector2(offset.x, offset.z)
				mr.append(rv.clamp(Vector2(-42, -38), Vector2(42, 38)))
		hud.mm_mates = mw; hud.map_mates = mr
	elif not hud.mm_mates.is_empty() or not hud.map_mates.is_empty():
		hud.mm_mates = []; hud.map_mates = []
	hud.squad = sq
	if mode == "mission":
		_mission(dt)
	elif mode == "raid":
		raid.tick(dt)
	elif mode == "open":
		world.tick(dt)
		if raid != null and is_instance_valid(raid): raid.tick(dt)      # t130u: the raid house is open right on the block
	else:
		_range_readout()

# ------------------------------------------------------------------ RANGE
func _build_range() -> void:
	_environment(false)
	infinite_ammo = true
	var floor_m = _tile("tile_concrete", Vector3(30, 30, 1), 0.85, Color(0.75, 0.75, 0.76))
	_sbox(Vector3(0, -0.05, -20), Vector3(60, 0.1, 90), floor_m)
	var wall = _tile("tile_ug_concrete", Vector3(12, 2, 1), 0.9)
	_sbox(Vector3(0, 3, -64), Vector3(60, 6, 0.5), wall)
	_sbox(Vector3(-30, 3, -20), Vector3(0.5, 6, 90), wall)
	_sbox(Vector3(30, 3, -20), Vector3(0.5, 6, 90), wall)
	_sbox(Vector3(0, 3, 25), Vector3(60, 6, 0.5), wall)
	var stripe = StandardMaterial3D.new(); stripe.albedo_color = Color(0.85, 0.7, 0.15)
	var lbl_m = StandardMaterial3D.new(); lbl_m.albedo_color = Color(0.9, 0.9, 0.9)
	for z in [-10.0, -25.0, -50.0]:
		_sbox(Vector3(0, 0.005, z + 1.5), Vector3(24, 0.01, 0.12), stripe, false)
		var l = Label3D.new(); l.text = "%d m" % int(-z); l.position = Vector3(-9, 0.4, z + 1.5); l.pixel_size = 0.01; l.modulate = Color(0.95, 0.9, 0.5)
		l.rotation_degrees.x = -90; add_child(l)
	# cover/vault course on the left
	var conc = _tile("tile_concrete", Vector3(2, 1, 1), 0.9, Color(0.6, 0.6, 0.62))
	_sbox(Vector3(-14, 0.5, -6), Vector3(3, 1.0, 0.6), conc, true, true)         # low wall (vault + low cover)
	_sbox(Vector3(-20, 1.5, -10), Vector3(4, 3.0, 0.6), conc, true, true)        # high wall (peek / blind fire)
	place("rh_barrier_jersey", Vector3(-10, 0, -14), 0, true, true)
	place("rh_barrier_jersey", Vector3(-6, 0, -14), 0, true, true)
	place("rh_sedan", Vector3(-17, 0, -20), 90, true, true)
	place("rh_dumpster", Vector3(13, 0, -8), 0, true, true)
	_sbox(Vector3(4, 0.55, -19.5), Vector3(3.0, 1.1, 0.5), conc, true, true)    # dummy's low wall at 20 m
	# dummies
	var specs = [[Vector3(-3, 0, -10), 0.0], [Vector3(1, 0, -25), 0.0], [Vector3(-1, 0, -50), 0.0], [Vector3(6, 0, -15), 3.5], [Vector3(4, 0, -21), 0.0]]
	var models = ["v3_ka_guard", "enemy_hoodie", "enemy_jacket", "v3_ka_guard", "enemy_cap"]
	for i in specs.size():
		var d = spawn_npc(models[i], "fn_fal", "enemy", "rifleman", specs[i][0], 0.0)
		d.is_dummy = true
		d.dummy_home = specs[i][0]
		d.dummy_move = specs[i][1]
		d.state = d.S.IDLE
		if i == 4: d.actor.crouch_target = 1.0
	var sun = DirectionalLight3D.new(); sun.light_energy = 0.9; sun.rotation_degrees = Vector3(-50, 30, 0); sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	_spawn_player(Vector3(0, 0, 4), PI)

var _dps_hist: Array = []
func _range_readout() -> void:
	var p = player
	var now: float = p.clock
	p.dmg_log = p.dmg_log.filter(func(e): return now - e[0] < 3.0)
	var dsum = 0.0
	for e in p.dmg_log: dsum += e[1]
	var dps = dsum / 3.0
	var st: Dictionary = p.stats
	var acc = 100.0 * st.hits / max(1, st.shots)
	var hs = 100.0 * st.heads / max(1, st.hits)
	var lat: Array = main.latency_ms if main else []
	var lat_s = "--"
	if lat.size() > 0:
		var s = 0.0
		for v in lat: s += v
		lat_s = "%.1f ms (last %.1f)" % [s / lat.size(), lat[lat.size() - 1]]
	var ft: Array = main.frame_ms if main else []
	var fts = 0.0
	var fmax = 0.0
	for v in ft:
		fts += v; fmax = max(fmax, v)
	var g = p.gun()
	hud.readout = [
		"GUNPLAY RANGE   [1/2/3] weapon  [T] dummies fire",
		"%s  %d RPM  %d dmg (x%.2f head)" % [g.d.name, int(g.d.rpm), int(g.d.dmg), float(g.d.head)],
		"DPS (3 s)      %.0f" % dps,
		"TTK last kill  %.2f s" % p.ttk_last,
		"shots %d  hits %d  acc %.0f%%  HS %.0f%%" % [st.shots, st.hits, acc, hs],
		"spread now     %.2f deg" % p.spread_deg(),
		"input->shot    %s" % lat_s,
		"frame          %.2f ms avg  %.1f max" % [fts / max(1, ft.size()), fmax],
		"FPS            %d" % Engine.get_frames_per_second(),
	]

# ------------------------------------------------------------------ MISSION: Encounter 01 "Under the El"
func _build_street() -> void:
	_environment(true)
	# VISIBILITY (c11): matte ground with a faint wet sheen (old: asphalt rough 0.12 spec 1.0, sidewalk 0.25/0.8, puddle 0.22/0.55)
	var asph = _tile("tile_rh_asphalt", Vector3(40, 40, 1), 0.12 if old_look else 0.62, Color(0.42, 0.42, 0.46))
	asph.metallic_specular = 1.0 if old_look else 0.3
	_sbox(Vector3(0, -0.05, -10), Vector3(120, 0.1, 140), asph)
	var walk = _tile("tile_rh_sidewalk", Vector3(3, 50, 1), 0.25 if old_look else 0.78, Color(0.62, 0.62, 0.64))
	walk.metallic_specular = 0.8 if old_look else 0.25
	for sx in [-1, 1]:
		_sbox(Vector3(sx * 6.5, 0.07, -15), Vector3(3.0, 0.14, 110), walk)
	var puddle = StandardMaterial3D.new(); puddle.albedo_color = Color(0.11, 0.1, 0.13); puddle.roughness = 0.22 if old_look else 0.42; puddle.metallic_specular = 0.55 if old_look else 0.35   # c6: 0.05/1.0 glare blob
	for pp in [Vector3(-2.5, 0.006, 8), Vector3(1.8, 0.006, 2), Vector3(-1.0, 0.006, -6), Vector3(3.0, 0.006, -14), Vector3(-1.5, 0.006, -30)]:
		var mi = MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(2.4, 1.8); mi.mesh = pm
		mi.material_override = puddle; mi.position = pp; add_child(mi)
	# buildings, same block as the approved wet-night composite, extended north to the El station
	place("rh_corner", Vector3(-13.5, 0, 10.8), 90)
	place("rh_row3", Vector3(-14.0, 0, 0.0), 90)
	place("rh_narrow", Vector3(-14.0, 0, -9.8), 90)
	place("rh_abandoned", Vector3(-14.0, 0, -14.7), 90)
	place("rh_row3", Vector3(-14.0, 0, -24.9), 90)
	place("rh_row3", Vector3(-14.0, 0, -39.9), 90)
	place("rh_row3", Vector3(14.0, 0, 4.0), -90)
	place("rh_abandoned", Vector3(14.0, 0, -6.1), -90)
	place("rh_row3", Vector3(14.0, 0, -16.2), -90)
	place("rh_narrow", Vector3(14.0, 0, -26.0), -90)
	place("rh_row3", Vector3(14.0, 0, -35.8), -90)
	place("rh_row3", Vector3(-14.0, 0, 30.0), 90)
	place("rh_row3", Vector3(14.0, 0, 24.0), -90)
	place("rh_rear_wall", Vector3(0.0, 0, 34.0), 0)
	place("rh_rear_wall", Vector3(0.0, 0, -52.0), 180)
	var endm = StandardMaterial3D.new(); endm.albedo_color = Color(0.07, 0.065, 0.075); endm.roughness = 1.0
	_sbox(Vector3(0, 3, 35), Vector3(30, 6, 0.4), endm)
	_sbox(Vector3(0, 3, -53), Vector3(30, 6, 0.4), endm)
	for k in 6:
		place("el_section", Vector3(1.0, 0, 26.0 - k * 16.0), 90)
	place("rh_decal_kensington", Vector3(-7.95, 1.2, -12.0), 90)
	place("rh_decal_graffiti_1", Vector3(-7.95, 0.8, -16.0), 90)
	place("rh_decal_graffiti_2", Vector3(7.95, 1.0, -7.0), -90)
	place("rh_poster_missing", Vector3(-7.94, 1.5, 3.2), 90)
	place("rh_poster_eviction", Vector3(-7.94, 1.4, -10.6), 90)
	place("rh_poster_torn", Vector3(7.94, 1.5, -2.0), -90)
	for z in [14.0, -10.0, -34.0]:
		place("rh_utility_pole", Vector3(-5.6, 0.14, z), 90)
		place("rh_utility_pole", Vector3(5.6, 0.14, z + 12.0), 90)
	for z in [6.0, -16.0, -38.0]:
		place("rh_street_lamp", Vector3(-5.4, 0.14, z), 0)
		# c13: (1.0,0.66,0.34) e=7/6 r=15 a=62; c14: warmer sodium, wider brighter pools (no extra shadow casters)
		var warm = Color(1.0, 0.72, 0.36) if (not look_c13 and not old_look) else Color(1.0, 0.66, 0.34)
		var re: float = 18.0 if (not look_c13 and not old_look) else 15.0
		var ag: float = 66.0 if (not look_c13 and not old_look) else 62.0
		_spot(Vector3(-4.0, 6.3, z), Vector3(0.15, -1, 0), warm, 8.6 if (not look_c13 and not old_look) else 7.0, re, ag, z == 6.0)
	for z in [-4.0, -27.0]:
		place("rh_street_lamp", Vector3(5.4, 0.14, z), 180)
		var warm2 = Color(1.0, 0.72, 0.36) if (not look_c13 and not old_look) else Color(1.0, 0.66, 0.34)
		var re2: float = 18.0 if (not look_c13 and not old_look) else 15.0
		var ag2: float = 66.0 if (not look_c13 and not old_look) else 62.0
		_spot(Vector3(4.0, 6.3, z), Vector3(-0.15, -1, 0), warm2, 7.2 if (not look_c13 and not old_look) else 6.0, re2, ag2, false)
	place("rh_street_signs", Vector3(-5.4, 0.14, 13.0), 90)
	place("rh_mailbox_usps", Vector3(-5.7, 0.14, 1.5), 90, true, true)
	# cover props along the street (also AI cover points)
	place("rh_sedan", Vector3(-3.8, 0, -3.0), 90, true, true)
	place("rh_sedan", Vector3(3.9, 0, -20.0), -90, true, true)
	place("rh_sedan", Vector3(-3.6, 0, -33.0), 92, true, true)
	place("rh_dumpster", Vector3(-6.9, 0.14, -20.5), 90, true, true)
	place("rh_dumpster", Vector3(6.9, 0.14, -40.0), -90, true, true)
	place("rh_recycle_bin", Vector3(-7.2, 0.14, -7.6), 90)
	place("rh_trash_can", Vector3(-7.3, 0.14, -8.4), 0)
	place("rh_trash_bag", Vector3(-7.0, 0.14, -8.9), 0, false)
	place("rh_traffic_cone", Vector3(-3.6, 0, 3.4), 0, false)
	place("rh_barrier_jersey", Vector3(2.8, 0, 6.0), 15, true, true)
	place("rh_barrier_jersey", Vector3(-1.0, 0, -12.0), -8, true, true)
	place("rh_barrier_jersey", Vector3(1.6, 0, -27.0), 6, true, true)
	place("rh_barrier_concrete", Vector3(-2.2, 0, -43.0), 0, true, true)
	place("rh_barrier_concrete", Vector3(3.6, 0, -45.0), 0, true, true)
	place("rh_pallets", Vector3(7.0, 0.14, -12.0), -90, true, true)
	place("rh_crate_wood", Vector3(6.6, 0.14, -30.5), 0, true, true)
	place("rh_manhole", Vector3(1.5, 0, 9.0), 0)
	place("rh_grass", Vector3(-7.6, 0.14, -13.8), 0)
	place("rh_grass", Vector3(7.6, 0.14, -5.0), 0)
	var moon = DirectionalLight3D.new()
	# c13: (0.5,0.5,0.8)x0.32; c14: stronger cool fill, still no moon shadows (FPS)
	if not look_c13 and not old_look:
		moon.light_color = Color(0.56, 0.60, 0.92); moon.light_energy = 0.46
	else:
		moon.light_color = Color(0.5, 0.5, 0.8); moon.light_energy = 0.32
	moon.rotation_degrees = Vector3(-35, -160, 0)
	add_child(moon)
	if not look_c13 and not old_look:
		_light(Vector3(-4.2, 2.4, 13.0), Color(0.55, 0.6, 0.85), 1.10, 7.0)
		_light(Vector3(2.0, 3.0, -40.0), Color(0.5, 0.9, 0.7), 1.35, 9.0)
	else:
		_light(Vector3(-4.2, 2.4, 13.0), Color(0.55, 0.6, 0.85), 0.9, 6.0)
		_light(Vector3(2.0, 3.0, -40.0), Color(0.5, 0.9, 0.7), 1.2, 8.0)     # El stair light at the extraction
	_rain()
	_pickup(Vector3(-6.5, 0.14, -10.5), "ammo_crate")
	_pickup(Vector3(5.6, 0.14, -29.0), "ammo_crate")
	_spawn_player(Vector3(-2.0, 0.0, 19.0), PI)
	var choi = spawn_npc("v3_choi", "mp5", "squad", "squad", Vector3(-3.6, 0, 21.0), PI)
	choi.follow_slot = Vector3(-1.6, 0, 1.8)
	var miller = spawn_npc("v3_miller", "fn_fal", "squad", "squad", Vector3(-0.4, 0, 21.4), PI)
	miller.follow_slot = Vector3(1.7, 0, 2.4)
	_start_wave(1)
	audio.ambience("rain_loop", -14)
	hud.say("ENCOUNTER 01 - UNDER THE EL", 3.5)
	hud.objective = "Push north up Kensington Ave. Clear the Hong Shing crew."
	phase = 1

func _rain() -> void:
	var p = CPUParticles3D.new()
	p.amount = 500
	p.lifetime = 0.8
	p.preprocess = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(9, 5, 9)
	p.direction = Vector3(0.08, -1, 0.04)
	p.spread = 2.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 13.0
	p.initial_velocity_max = 15.0
	var qm = QuadMesh.new(); qm.size = Vector2(0.012, 0.35)
	var m = StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.6, 0.65, 0.8, 0.35); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	qm.material = m
	p.mesh = qm
	p.local_coords = false
	add_child(p)
	rain_node = p

var rain_node: CPUParticles3D

func _start_wave(w: int) -> void:
	if waves.has(w):
		return
	waves[w] = []
	var L: Array = waves[w]
	match w:
		1:
			L.append(spawn_npc("v3_ka_guard", "glock17", "enemy", "pistol", Vector3(-6.2, 0.14, 1.0), 0.0, [Vector3(-6.2, 0.14, 1.0), Vector3(-6.2, 0.14, -12.0)]))
			L.append(spawn_npc("enemy_cap", "glock17", "enemy", "pistol", Vector3(6.2, 0.14, -16.0), PI, [Vector3(6.2, 0.14, -16.0), Vector3(6.2, 0.14, -2.0)]))
			L.append(spawn_npc("v3_ka_guard", "fn_fal", "enemy", "rifleman", Vector3(-2.0, 0, -5.4), 0.4))
			L.append(spawn_npc("enemy_jacket", "fn_fal", "enemy", "rifleman", Vector3(-5.6, 0.14, -22.4), 0.2))
		2:
			hud.say("CONTACT - REINFORCEMENTS FROM THE NORTH", 3.0)
			L.append(spawn_npc("enemy_hoodie", "mp5", "enemy", "rusher", Vector3(-3.0, 0, -44.0), 0.0))
			L.append(spawn_npc("enemy_hoodie", "mp5", "enemy", "rusher", Vector3(3.0, 0, -46.0), 0.0))
			L.append(spawn_npc("enemy_jacket", "fn_fal", "enemy", "rifleman", Vector3(0.0, 0, -47.0), 0.0))
			L.append(spawn_npc("v3_ka_guard", "fn_fal", "enemy", "rifleman", Vector3(5.5, 0.14, -42.0), 0.0))
			for n in L:
				n.hear(player.global_position, null)
				n.goal = Vector3(randf_range(-4, 4), 0, -24.0)
		3:
			hud.say("HOLD UNDER THE EL - HONG SHING LIEUTENANT INCOMING", 3.0)
			hud.objective = "Hold under the El. Take down the lieutenant."
			L.append(spawn_npc("v3_ka_guard", "fn_fal", "enemy", "heavy", Vector3(1.0, 0, -49.0), 0.0))
			L.append(spawn_npc("enemy_jacket", "fn_fal", "enemy", "rifleman", Vector3(-5.5, 0.14, -48.0), 0.0))
			L.append(spawn_npc("enemy_cap", "fn_fal", "enemy", "rifleman", Vector3(5.5, 0.14, -48.5), 0.0))
			L.append(spawn_npc("enemy_hoodie", "mp5", "enemy", "rusher", Vector3(-4.0, 0, -50.0), 0.0))
			L.append(spawn_npc("enemy_hoodie", "mp5", "enemy", "rusher", Vector3(4.0, 0, -50.5), 0.0))
			for n in L:
				n.hear(player.global_position, null)
				n.goal = Vector3(randf_range(-4, 4), 0, -36.0)
	if phase < w:
		phase = w

var phase2_t := 0.0

func _alive(w: int) -> int:
	var c = 0
	for n in waves.get(w, []):
		if not n.dead: c += 1
	return c

func _check_waves() -> void:
	if phase == 2 and _alive(1) + _alive(2) <= 1:
		_start_wave(3)
	elif phase == 3 and _alive(1) + _alive(2) + _alive(3) == 0:
		phase = 4
		hud.say("AREA CLEAR", 2.5)
		hud.objective = "Reach the extraction van at the El stairs."
		audio.play("ui", 0)

func _mission(dt: float) -> void:
	if finished:
		return
	mission_time += dt
	if rain_node:
		rain_node.global_position = player.global_position + Vector3(0, 5, -2)
	if phase == 1:
		for n in waves.get(1, []):
			if n.aware() or n.dead:
				_start_wave(2)
				break
		if player.global_position.z < -6.0:
			_start_wave(2)
	if phase == 2 and player.global_position.z < -26.0:
		_start_wave(3)
	# pacing: never let the fight stall - wave 3 arrives after 75 s of wave 2 regardless, and the last
	# two stragglers of any wave stop camping and push the player
	if phase == 2:
		phase2_t += dt
		if phase2_t > 75.0:
			_start_wave(3)
	if phase == 3:
		var alive: Array = []
		for w in [1, 2, 3]:
			for n in waves.get(w, []):
				if not n.dead: alive.append(n)
		if alive.size() <= 2:
			for n in alive:
				if n.target == null:
					n._spot(player, 0.2)
				n.goal = player.global_position
	if phase == 4 and player.global_position.distance_to(extract) < 3.0:
		finished = true
		var st: Dictionary = player.stats
		hud.end_title = "MISSION COMPLETE"
		hud.end_lines = ["Time  %s" % hud._fmt_time(mission_time), "Kills  %d     Headshots  %d" % [st.kills, st.heads],
			"Accuracy  %.0f%%" % (100.0 * st.hits / max(1, st.shots)), "", "ENTER / R / START  -  play again"]
		player.input_enabled = false
