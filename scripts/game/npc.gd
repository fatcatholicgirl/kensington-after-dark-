## NPCs on the shared procedural actor: K&A enemies (rifleman / rusher / pistol guard / heavy), squadmates
## (Choi, Miller) and range dummies. Simple, readable state machine:
##   PATROL -> (see / hear / get shot) -> ALERT (reaction delay, snap to threat) -> COMBAT
##   COMBAT: archetype-specific positioning (hold cover, flank-rush, suppress) + burst fire with
##           distance/motion-based accuracy and visible tracers; SEARCH last known position when LOS is lost.
extends CharacterBody3D
const PROF = preload("res://scripts/game/prof.gd")

const ACTOR = preload("res://scripts/game/actor.gd")
const WEAPON = preload("res://scripts/game/weapon.gd")

enum S { IDLE, PATROL, ALERT, COMBAT, SEARCH, FOLLOW, DEAD }

var level = null
var team := "enemy"
var arch := "rifleman"
var is_dummy := false
var actor
var gun
var hp := 100.0
var max_hp := 100.0
var armor := 0.0            # 1B Hong Shing sheet armor: body hits reduced by armor/250 (100 -> 40%)
var dead := false
var state := S.PATROL
var patrol: Array = []
var street_pair := false
var search_started := -1.0
var next_report := 0.0
var pi_ := 0
var wait := 0.0
var target = null           # Node3D (player or npc)
var last_seen := Vector3.ZERO
var seen_t := -10.0
var _sniper_seen: Dictionary[int, float] = {}
var alert_t := 0.0
var react := 0.5
var burst_left := 0
var next_shot := 0.0
var next_burst := 0.0
var goal := Vector3.ZERO
var repath := 0.0
var strafe := 1.0
var clock := 0.0
var body_yaw := 0.0
var retake_entry := ""
var retake_wave := 0
var pin_until := -1.0
var window_until := 0.0
var window_aim := Vector3.INF
var window_bursts := 0
var sweep_goal := Vector3.INF
var sweep_until := 0.0
var entry_goal := Vector3.INF   # waypoint inside the assigned door until the rusher crosses
var entry_wait := 0.0
var raid_npc := false           # t130u: one of the crew inside an on-block raid house (raid AI rules)
var lookout := false
var returning := false
var glimpse := -10.0

func on_watch() -> bool:
	return (lookout or _rm()) and team == "enemy" and arch != "dog" and not is_dummy and (not level.raid or (not level.raid.extracting and level.raid.phase < 3))

func can_ambush() -> bool:
	return not aware() or (on_watch() and state == S.SEARCH and not level.stealth.reports.has(self))
## raid AI rules: the stand-alone raid scene, or (seamless on-block raid) the house crew + Choi / Miller
func _rm() -> bool:
	return level.mode == "raid" or (level.raid != null and (raid_npc or team == "squad"))
var head_box: StaticBody3D
var body_box: StaticBody3D
var think := 0.0
var vision := 26.0
var speed_mul := 1.0
var acc_mul := 1.0
var follow_slot := Vector3.ZERO
var dummy_move := 0.0
var dummy_home := Vector3.ZERO
var downed := false
var respawn_t := -1.0
var model_name := ""
var gun_id := ""
var combat_t := 0.0

var post := Vector3.ZERO          # raid: the spot a guard holds
var stun_t := 0.0                 # raid: flashbanged
var killer_team := ""
var _still := 0

func setup(lv, model: String, wid: String, _team: String, _arch: String) -> void:
	level = lv; team = _team; arch = _arch; model_name = model; gun_id = wid
	collision_layer = 2
	collision_mask = 1 | 2
	var cs = CollisionShape3D.new()
	var cap = CapsuleShape3D.new(); cap.radius = 0.3; cap.height = 1.8
	cs.shape = cap; cs.position.y = 0.9
	add_child(cs)
	actor = ACTOR.new()
	add_child(actor)
	actor.setup("assets/characters/%s.glb" % model)
	gun = WEAPON.new()
	gun.setup(wid)
	actor.equip(gun)
	actor.raise_speed = 9.0
	head_box = _hitbox("head", SphereShape3D.new(), 0.15)
	body_box = _hitbox("body", CapsuleShape3D.new(), 0.0)
	body_yaw = rotation.y
	rotation.y = 0.0
	actor.rotation.y = body_yaw
	match arch:
		"rusher":      # t161u: reactions ~25 % faster, heavy 220 -> 180 hp (TTK pass)
			speed_mul = 1.3; react = 0.27; acc_mul = 0.85
		"pistol":
			speed_mul = 1.0; react = 0.42; acc_mul = 0.95
		"heavy":
			hp = 180.0; max_hp = 180.0; speed_mul = 0.7; react = 0.34; acc_mul = 1.05
		"rifleman":
			react = 0.38; acc_mul = 1.05
		"squad":
			react = 0.2; acc_mul = 0.9; vision = 32.0
	react *= randf_range(0.85, 1.2)
	think = randf() * 0.15                # stagger the AI so 18 guards never think on the same frame
	if team == "squad":
		collision_mask |= 32 # El platform edges
		state = S.FOLLOW
		combat_t = -10.0
	actor.footstep.connect(func(_s): level.audio.footstep(global_position, -12.0))

func _hitbox(part: String, sh: Shape3D, r: float) -> StaticBody3D:
	var b = StaticBody3D.new()
	b.collision_layer = 4
	b.collision_mask = 0
	var c = CollisionShape3D.new()
	if sh is SphereShape3D:
		(sh as SphereShape3D).radius = r
	else:
		var cap = sh as CapsuleShape3D
		cap.radius = 0.26; cap.height = 1.25
	c.shape = sh
	b.add_child(c)
	b.set_meta("npc", self)
	b.set_meta("part", part)
	add_child(b)
	b.top_level = true
	return b

func facing() -> Vector3:
	return Vector3(sin(body_yaw), 0, cos(body_yaw))

func aware() -> bool:
	return state == S.ALERT or state == S.COMBAT or state == S.SEARCH

func chest() -> Vector3:
	return global_position + Vector3(0, 1.3 - 0.4 * actor.crouch, 0)

# ------------------------------------------------------------------ damage
func take_damage(dmg: float, dir: Vector3, head: bool, from, melee := false, quiet := false) -> bool:
	if dead:
		return false
	if not head and armor > 0.0 and not melee:
		dmg *= 1.0 - armor / 250.0
	hp -= dmg
	actor.hit(actor.global_transform.basis.inverse() * dir, 1.3 if head else 0.9)
	if team == "squad":
		hp = max(hp, 25.0)
		return false
	if hp <= 0.0:
		killer_team = "squad" if (from and from != level.player and "team" in from and from.team == "squad") else "player"
		_die(dir, head)
		return true
	# A suppressed hit does not give the shooter away. Seeing them still does.
	if from and not quiet:
		_spot(from, 0.15)
	elif quiet and on_watch() and not level.stealth.compromised and not level.stealth.reports.has(self):
		# Turn toward the impact's bearing without learning the shooter's position.
		level.stealth.investigate(self, global_position - dir.normalized() * 3.0, false)
	if team == "enemy" and not is_dummy and dmg > 0 and state == S.COMBAT:
		_under_fire(global_position)
	return false

func _die(dir: Vector3, head: bool) -> void:
	dead = true
	_release_cover()
	if team == "enemy" and not is_dummy:
		if on_watch() and not level.stealth.compromised:
			for mate in level.stealth.crew:
				if mate == self or mate.dead or not mate.on_watch() or level.stealth.reports.has(mate): continue
				if mate.global_position.distance_squared_to(global_position) < 100 and mate._can_see(self):
					level.stealth.investigate(mate, global_position, mate.lookout or mate.arch == "rusher")
		# Witnesses avoid the exposed position. Don't give away the attacker's location.
		for n in level.npcs:
			if n.dead or n.team != team or n.state != S.COMBAT or n.is_dummy or n._rm() != _rm(): continue
			if absf(n.global_position.y - global_position.y) > 1.4 or n.global_position.distance_squared_to(global_position) > 100: continue
			if n._los(self): n._under_fire(global_position)
	if arch == "sniper": process_mode = Node.PROCESS_MODE_INHERIT # play death even if the crew was asleep
	state = S.DEAD
	var fwd = facing()
	actor.die(1 if dir.dot(fwd) < 0.0 or head else 0)
	head_box.get_child(0).disabled = true
	body_box.get_child(0).disabled = true
	(get_child(0) as CollisionShape3D).disabled = true
	if gun.parts.has("mag"):
		pass
	level.on_npc_dead(self)
	if is_dummy:
		respawn_t = 2.0

func _spot(t, delay := -1.0, relay := true) -> void:
	target = t
	last_seen = t.global_position
	seen_t = clock
	sus = 1.0
	var was_calm: bool = state == S.PATROL or state == S.IDLE or state == S.SEARCH
	if state == S.PATROL or state == S.IDLE or state == S.SEARCH or state == S.FOLLOW and team != "squad":
		state = S.ALERT
		alert_t = react if delay < 0.0 else delay
	if team == "enemy" and level and t != null and (t == level.player or "is_puppet" in t):
		level.detected_t = level.ai_clock
		if on_watch(): level.stealth.alarm(post if lookout else Vector3.INF)
		# t161u callout: guards close by that can see this one (or share the room) are told where the shooter is
		if relay and was_calm:
			for n in level.npcs:
				if n == self or n.dead or n.team != "enemy" or n.is_dummy or n.aware(): continue
				var dd: float = n.global_position.distance_to(global_position)
				if dd < 14.0 and absf(n.global_position.y - global_position.y) < 2.0 and ((dd < 5.0 and not _rm()) or n._los(self)):
					n._spot(t, n.react + 0.35 + dd * 0.03, false)

## t161u stealth: suspicion per second for a guard who can see `t` but is not yet aware
func _sus_rate(t) -> float:
	var d: float = t.global_position.distance_to(global_position)
	if d < 2.2: return 99.0                     # right in his face
	var r: float = 1.0 / (0.3 + d * 0.085)        # ~0.6 s at 4 m, ~1.2 s at 10 m, ~2.5 s at 25 m
	var to: Vector3 = t.global_position - global_position; to.y = 0
	if to.length() > 0.01 and facing().dot(to.normalized()) < 0.7: r *= 0.55     # edge of his vision
	if "crouched" in t and t.crouched: r *= 0.5
	var v: float = Vector2(t.velocity.x, t.velocity.z).length() if "velocity" in t else 0.0
	if v > 5.0: r *= 1.9
	elif v < 0.4: r *= 0.7
	if "team" in t and t.team == "squad": r *= 0.8
	if state == S.SEARCH: r *= 1.45 if on_watch() else 2.5
	if on_watch() and level.stealth.compromised: r *= 4.0
	return r

func hear(pos: Vector3, src) -> void:
	if dead or team != "enemy" or is_dummy and not level.dummies_fight:
		return
	if on_watch() and not level.stealth.compromised and state not in [S.ALERT,S.COMBAT]:
		if not level.stealth.reports.has(self):
			level.stealth.investigate(self, pos, lookout or arch == "rusher")
		return
	if state == S.SEARCH and _rm() and src and entry_goal == Vector3.INF:
		last_seen = pos
		if _los(src): _spot(src)
		return
	if state == S.PATROL or state == S.IDLE:
		last_seen = pos
		search_started = clock
		state = S.SEARCH
		goal = pos
		if _rm() and arch != "rusher":
			goal = post   # CQB: hold the room, turn to the noise, gun half-up
		if src and _los(src):
			_spot(src)
		elif src and _rm() and arch in ["rifleman", "pistol"]:
			# A footstep through the wall is a bearing, not visual contact.
			# Set up a defensive angle within this room while the player approaches.
			var c = _find_cover(global_position, pos, 4.0, 2.0, 16.0, 5.0)
			if c != null and level.raid.room_of(level.raid.LP(c.p)) == level.raid.room_of(level.raid.lp(self)):
				goal = c.p

# ------------------------------------------------------------------ perception
func _eyes() -> Vector3:
	return global_position + Vector3.UP * (1.55 - 0.4 * actor.crouch)

func _los(t) -> bool:
	# A passing train is enclosed. Don't raise street alarms over the
	# passengers, including companions still moving through the carriage.
	if team=="enemy" and level.world and level.player.riding and (t==level.player or t in level.squad):
		return false
	var low: bool = (on_watch() or retake_wave > 0) and "crouched" in t and t.crouched
	var b: Vector3 = t.global_position + Vector3(0, 0.95 if low else 1.3, 0)
	var q = PhysicsRayQueryParameters3D.create(_eyes(), b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# Only confirmed visual contact counts. Reports and damage can also call
# _spot(), even while the player is behind cover.
func _sniper_sighting(t) -> void:
	if t != level.player and not "is_puppet" in t: return
	var id: int = t.get_instance_id()
	var previous := _sniper_seen.get(id, -10.0)
	_sniper_seen[id] = clock
	if clock - previous < 1.2: return
	# Give a newly sighted player a moment, even on a mid-combat target switch.
	next_shot = maxf(next_shot, clock + 0.65)
	if t == level.player:
		level.hud.sniper_spotted(_eyes())
	elif level.net:
		level.net.warn_sniper(t.peer_id, _eyes())

func _can_see(t) -> bool:
	var to: Vector3 = t.global_position - global_position
	var d = to.length()
	if d > vision * (1.6 if aware() else 1.0):
		return false
	to.y = 0
	if on_watch() and state not in [S.ALERT,S.COMBAT]:
		if facing().dot(to.normalized()) < (0.05 if state == S.SEARCH else 0.32): return false
	elif not aware() and facing().dot(to.normalized()) < 0.35 and d > 4.0:
		return false
	return _los(t)

func _pick_target():
	if team == "enemy":
		var best = null
		var bd = 1e9
		for c in level.players_list() + level.squad_list():     # t96u: co-op partner too -> nearest visible player
			if on_watch() and not level.stealth.compromised and c in level.squad: continue
			if c == null or c.dead or ("is_puppet" in c and not c.has_data): continue
			# A visible player takes priority over AI companions for patrols.
			if (street_pair or retake_wave > 0) and best != null and best not in level.squad and c in level.squad: break
			var d: float = c.global_position.distance_to(global_position) * (1.0 if (c == level.player or "is_puppet" in c) else 1.35)
			if d < bd and _can_see(c):
				bd = d; best = c
		return best
	var bt = null
	var bdist = 1e9
	for n in level.npcs:
		if n.team != "enemy" or n.dead or n.is_dummy: continue
		if n.lookout and level.stealth.active and not level.stealth.compromised: continue
		var d: float = n.global_position.distance_to(global_position)
		if _rm() and level.cam:
			# split fire: squadmates take the hostile the player ISN'T already looking at (their own sector)
			var toe: Vector3 = (n.global_position + Vector3(0, 1.2, 0) - level.cam.global_position).normalized()
			if (-level.cam.global_transform.basis.z).dot(toe) > 0.985: d *= 1.7
		if d < bdist and _can_see(n):
			bdist = d; bt = n
	return bt

# ------------------------------------------------------------------ brain (physics tick)
func _physics_process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_physics_process_x(dt)
	PROF.add("npc_phys", _pt0)

func _physics_process_x(dt: float) -> void:
	if team == "squad" and level.world and level.world.transit.party_train>=0: return
	clock += dt
	if _still < 3 or Engine.get_physics_frames() % 4 == 0: _update_hitboxes()   # standing guards: hit boxes at 15 Hz
	if dead:
		if respawn_t > 0.0:
			respawn_t -= dt
			if respawn_t <= 0.0:
				level.respawn_dummy(self)
		return
	if not is_instance_valid(target): target = null
	var wish = Vector3.ZERO
	var spd = 0.0
	var aim_at = null
	think -= dt
	if is_dummy:
		wish = _dummy(dt)
		spd = 2.6
		if level.dummies_fight:
			_combat_fire(dt)
	elif team == "squad":
		var r = _squad(dt)
		wish = r[0]; spd = r[1]
	elif not run_path.is_empty():
		var r = _runner()
		wish = r[0]; spd = r[1]
	else:
		var r = _enemy(dt)
		wish = Vector3.ZERO if arch == "sniper" else r[0]; spd = r[1]
	# steering with simple obstacle feelers
	if wish.length() > 0.01:
		wish = _avoid(wish.normalized())
	var hv = Vector3(velocity.x, 0, velocity.z).move_toward(wish * spd * speed_mul, 20.0 * dt)
	velocity.x = hv.x; velocity.z = hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 24.0 * dt
	if (_rm() or (level.world and team == "enemy" and state == S.PATROL)) and hv.length() < 0.01 and is_on_floor() and (state == S.IDLE or state == S.SEARCH or state == S.PATROL):
		_still += 1
	else:
		_still = 0
	if _still < 3:      # guards standing still on their post skip the character sweep
		move_and_slide()
	# facing
	var face = body_yaw
	if window_aim.is_finite():
		var toward := window_aim - global_position
		face = atan2(toward.x, toward.z)
	elif target and (state == S.COMBAT or state == S.ALERT) and not target.dead:
		var to: Vector3 = _aim_point() - global_position
		face = atan2(to.x, to.z)
	elif hv.length() > 0.4:
		face = atan2(hv.x, hv.z)
	elif (_rm() or lookout or arch == "sniper") and state == S.SEARCH:
		var tl: Vector3 = last_seen - global_position
		if tl.length() > 0.5: face = atan2(tl.x, tl.z)
	elif team == "squad" and idle_face < 1e8:
		face = idle_face
	var prev = body_yaw
	body_yaw = lerp_angle(body_yaw, face, 1.0 - exp(-dt * (10.0 if aware() else 5.0)))
	actor.turn_rate = wrapf(body_yaw - prev, -PI, PI) / dt
	actor.rotation.y = body_yaw
	actor.vel_local = actor.global_transform.basis.inverse() * hv
	actor.grounded = is_on_floor()
	var combat = state == S.COMBAT or state == S.ALERT
	actor.raise_target = 1.0 if (combat and target and _target_visible_cached) else (0.0 if state == S.PATROL or state == S.FOLLOW else 0.4)
	if team == "squad" and _rm() and state == S.FOLLOW and level.raid.phase >= 1:
		actor.raise_target = 0.75        # CQB: gun up, muzzle low
	if window_aim.is_finite():
		actor.raise_target = 1.0
		var aim := window_aim - chest()
		actor.aim_pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
	elif target and combat:
		var tp: Vector3 = _aim_point() + Vector3(0, 1.2, 0)
		var a = chest()
		actor.aim_pitch = atan2(tp.y - a.y, Vector2(tp.x - a.x, tp.z - a.z).length())
	else:
		actor.aim_pitch = lerpf(actor.aim_pitch, 0.0, dt * 4.0)
	# distance LOD for the animation
	if level.cam:
		var cd = level.cam.global_position.distance_to(global_position)
		actor.lod = cd > 28.0
		actor.lod_div = 1 if cd <= 28.0 else (2 if cd <= 42.0 else 3)
		if not visible:
			# raid: hidden by room visibility (other floor / closed room) -> cheapest animation tier
			actor.lod = true
			actor.lod_div = 4   # fog no longer hides 40 m+: animate them at 20 Hz

var _target_visible_cached := false
var sus := 0.0                    # t161u stealth: how sure this guard is that he saw a player (1 = spotted)
var _sus_clock := -1.0
var angle_until := 0.0
var blocked_until := 0.0
var danger_pos := Vector3.ZERO
var danger_until := 0.0
var duck_ready := 0.0

func _aim_point() -> Vector3:
	return last_seen if team == "enemy" and not _target_visible_cached else target.global_position

## t109u pursuit: the lieutenant runs a fixed route (no fighting), xz only so ramps / the scaffold just work
var run_path: Array = []
var run_i := 0
var run_spd := 5.3
var run_done := false
func _runner() -> Array:
	state = S.PATROL; target = null
	if run_i >= run_path.size():
		run_done = true
		return [Vector3.ZERO, 0.0]
	var to: Vector3 = run_path[run_i] - global_position; to.y = 0
	if to.length() < 1.3:
		run_i += 1
		return [to.normalized(), run_spd]
	return [to.normalized(), run_spd]

func _update_hitboxes() -> void:
	if not actor.skel or dead:
		return
	var sk: Skeleton3D = actor.skel
	var hp_ = sk.global_transform * sk.get_bone_global_pose(actor.bones["head"]).origin
	head_box.global_position = hp_ + Vector3(0, 0.08, 0)
	var ch = sk.global_transform * sk.get_bone_global_pose(actor.bones["chest"]).origin
	var hips = sk.global_transform * sk.get_bone_global_pose(actor.bones["hips"]).origin
	body_box.global_transform = Transform3D(Basis(Vector3.UP, body_yaw), (ch + hips) * 0.5 + Vector3(0, -0.1, 0))

var _av_dir := Vector3.ZERO
var _av_in := Vector3.ZERO
var _av_t := 0.0
func _avoid(d: Vector3) -> Vector3:
	# obstacle feelers are the main AI cost: reuse the last answer for 0.15 s while the wish is unchanged
	_av_t -= get_physics_process_delta_time()
	if _av_t > 0.0 and d.dot(_av_in) > 0.97:
		return _av_dir
	_av_t = 0.15
	_av_in = d
	_av_dir = _avoid_now(d)
	return _av_dir

func _avoid_now(d: Vector3) -> Vector3:
	var space = get_world_3d().direct_space_state
	var o = global_position + Vector3(0, 0.6, 0)
	for ang in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
		var dd = d.rotated(Vector3.UP, ang)
		var q = PhysicsRayQueryParameters3D.create(o, o + dd * 1.1, 1)
		if space.intersect_ray(q).is_empty():
			return dd
	return d

func _go(p: Vector3) -> Vector3:
	if _rm():
		var tf = p - global_position; tf.y = 0
		if tf.length() <= 0.4:
			return Vector3.ZERO
		p = level.raid.nav_step(self, global_position, p)
		var ts = p - global_position; ts.y = 0
		return ts.normalized() if ts.length() > 0.05 else tf.normalized()
	var to = p - global_position; to.y = 0
	return to.normalized() if to.length() > 0.4 else Vector3.ZERO

# ------------------------------------------------------------------ AI v2 (shared by the street mission and the raid)
# state added in c16
var cov = null                    # cover entry (level.cover_list) this NPC owns, or null
var cov_mode := 0                 # 0 moving to it, 1 hiding (crouched, blind-fire), 2 peeking (steps out / stands, shoots)
var cov_t := 0.0
var cov_side := 1.0
var cov_blind := false
var cov_search_t := 0.0
var retreat_t := 0.0
var retreat_cd := 0.0
var push_t := 0.0
var push_cd := 0.0
var flank := false
var _last_vis := -10.0
var hurt_flag := false
var _stuck_t := 0.0
var _stuck_best := 1e9

func _clear(a: Vector3, b: Vector3) -> bool:
	var q = PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _under_fire(at: Vector3) -> void:
	if arch in ["sniper", "dog"] or not run_path.is_empty(): return
	danger_pos = Vector3(at.x, global_position.y, at.z)
	danger_until = clock + 4.0
	cov_search_t = 0.0
	if clock < duck_ready: return
	duck_ready = clock + 1.8
	if cov != null and cov_mode == 2:
		_hide(randf_range(0.55, 0.95))
		repath = cov_t
	elif cov == null and clock >= angle_until:
		repath = 0.0

func _hide(seconds: float) -> void:
	cov_mode = 1
	cov_t = seconds
	actor.crouch_target = 1.0
	actor.blind = 0
	actor.lean = 0.0

## find a cover entry near `origin` that hides me from `threat` and still lets me shoot at it from the peek spot
func _find_cover(origin: Vector3, threat: Vector3, max_d: float, min_td: float, max_td: float, prefer_td := 9.0):
	if level.ai_cover_q >= 3:
		return null
	level.ai_cover_q += 1
	var cands: Array = []
	for c in level.cover_list:
		var p: Vector3 = c.p
		if abs(p.y - global_position.y) > 1.3: continue
		var d = Vector2(p.x - origin.x, p.z - origin.z).length()
		if d > max_d: continue
		var td = Vector2(p.x - threat.x, p.z - threat.z).length()
		if td < min_td or td > max_td: continue
		if clock < danger_until and p.distance_squared_to(danger_pos) < 2.25: continue
		var ow = c.owner
		if ow != null and ow != self and is_instance_valid(ow) and not ow.dead and ow.cov == c: continue
		cands.append([d + Vector2(p.x - global_position.x, p.z - global_position.z).length() * 0.5, c])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var eye: Vector3 = threat + Vector3(0, 1.4, 0)
	var best = null
	var bs := 1e9
	var tried := 0
	for e in cands:
		if tried >= 7: break
		var c: Dictionary = e[1]
		if not level.cover_ok(c): continue
		tried += 1
		var p: Vector3 = c.p
		if _clear(eye, p + Vector3(0, 0.6 if c.low else 1.3, 0)): continue      # not actually hidden
		var q: Vector3 = p
		if c.low:
			# A usable low position hides a crouched guard but has a clear standing shot.
			if not _clear(eye, p + Vector3(0, 1.45, 0)): continue
		else:
			var side = Vector3(-c.n.z, 0, c.n.x)
			q = Vector3.ZERO
			for s in [strafe, -strafe]:
				var qq: Vector3 = p + side * s * 0.85
				if clock < danger_until and qq.distance_squared_to(danger_pos) < 1.0: continue
				if _clear(eye, qq + Vector3(0, 1.45, 0)) and _clear(p + Vector3(0, 0.9, 0), qq + Vector3(0, 0.9, 0)):
					q = qq
					break
			if q == Vector3.ZERO: continue
		var sc: float = e[0] + abs(sqrt(pow(p.x - threat.x, 2) + pow(p.z - threat.z, 2)) - prefer_td) * 0.35 + randf() * 1.2
		if sc < bs:
			bs = sc; best = c; best["q"] = q
	return best

func _take_cover(c) -> void:
	if cov != null and cov.owner == self:
		cov.owner = null
	cov = c
	if c != null:
		c.owner = self
		cov_mode = 0
		cov_blind = randf() < 0.5
		cov_t = 0.0

func _release_cover() -> void:
	if cov != null and cov.owner == self:
		cov.owner = null
	cov = null

# One shooter holds the lane while a nearby teammate opens a second one.
# Both need the same contact. A guard who lost sight uses the last report.
func _supporting_guard():
	var best = null
	var nearest := 144.0
	for mate in level.npcs:
		if mate == self or mate.dead or mate.team != "enemy" or mate.is_dummy or mate.arch == "dog": continue
		if mate.state != S.COMBAT or mate.target != target or not mate._target_visible_cached: continue
		if mate._rm() != _rm() or mate.angle_until > mate.clock or mate.retreat_t > 0 or mate.push_t > 0: continue
		if mate.entry_goal != Vector3.INF or mate.stun_t > 0 or mate.actor.reloading() or absf(mate.global_position.y - global_position.y) > 1.3: continue
		if mate.cov != null and mate.cov_mode != 2: continue
		var dist := global_position.distance_squared_to(mate.global_position)
		if dist < nearest and _los(mate):
			nearest = dist
			best = mate
	return best

# Short, reachable side steps only. Never pick the far side of a wall or a
# stair void just because it would give a good firing line.
func _angle_goal(tp: Vector3, anchor: Vector3) -> Vector3:
	var forward := (tp - global_position) * Vector3(1, 0, 1)
	var distance := forward.length()
	if distance < 3.0 or absf(tp.y - global_position.y) > 1.4: return Vector3.INF
	forward /= distance
	var side := Vector3(-forward.z, 0, forward.x)
	if side.dot(anchor - global_position) > 0: side = -side
	var space := get_world_3d().direct_space_state
	var path := PhysicsShapeQueryParameters3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.31
	shape.height = 1.5
	path.shape = shape
	path.collision_mask = 1
	path.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP)
	var stride := clampf(distance * 0.45, 1.75, 5.0)
	var advance := forward * clampf(distance - 4.0, 0.0, 2.0)
	for offset in [stride, -stride, 1.35, -1.35]:
		var point: Vector3 = global_position + side * offset + advance
		if (point - anchor).length_squared() < 2.25: continue
		if clock < danger_until and point.distance_squared_to(danger_pos) < 2.25: continue
		if not _clear(point + Vector3.UP * 1.4, tp + Vector3.UP * 1.25): continue
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.35, point - Vector3.UP * 0.45, 1))
		if floor_hit.is_empty() or floor_hit.normal.y < 0.85: continue
		point.y = floor_hit.position.y
		if _rm() and level.raid.room_of(level.raid.LP(point)) != level.raid.room_of(level.raid.lp(self)): continue
		path.motion = point - global_position
		if space.cast_motion(path)[0] >= 1.0: return point
	return Vector3.INF

func _try_crossfire(tp: Vector3) -> bool:
	if entry_goal != Vector3.INF: return false
	if arch == "heavy" or actor.reloading() or clock < angle_until or level.flank_until > level.ai_clock: return false
	if target != level.player and not "is_puppet" in target: return false
	if clock - seen_t > 3.5 or (cov != null and cov_mode == 1): return false
	var mate = _supporting_guard()
	var lost_contact := not _target_visible_cached and clock - _last_vis > 1.0
	if clock >= blocked_until and mate == null and not lost_contact: return false
	# Let a mobile teammate take the wide route while a covered rifle holds.
	if clock >= blocked_until and mate != null and arch != "rusher" and mate.arch == "rusher" and _target_visible_cached: return false
	var point := _angle_goal(tp, mate.global_position if mate != null else global_position)
	if point == Vector3.INF or not level.try_flank(): return false
	_release_cover()
	goal = point
	repath = clampf(global_position.distance_to(goal) / 3.4 + 0.55, 1.2, 2.4)
	angle_until = clock + repath
	return true

# Nearby allies who lost sight of the same target follow a confirmed report.
# Share a position only. Each ally must regain visibility before firing.
func _share_contact(t) -> void:
	if clock < next_report or (t != level.player and not "is_puppet" in t): return
	next_report = clock + 1.0
	for mate in level.npcs:
		if mate == self or mate.dead or mate.team != "enemy" or mate.is_dummy: continue
		if mate._target_visible_cached or mate._rm() != _rm() or not mate.aware(): continue
		if mate.global_position.distance_squared_to(global_position) > 225.0: continue
		if absf(mate.global_position.y - global_position.y) > 1.5: continue
		if mate.target != null and mate.target != t: continue
		mate.last_seen = t.global_position
		if mate.state == S.SEARCH and (not _rm() or mate.arch == "rusher"):
			mate.goal = mate.last_seen
			mate.search_started = mate.clock

# Give the guard ahead room to cross the doorway. Bound the wait so a
# stalled teammate can never lock the rest of the wave outside.
func _yield_at_entry(guards: Array, dt: float) -> bool:
	if entry_wait >= 1.0: return false
	var distance := global_position.distance_squared_to(entry_goal)
	for mate in guards:
		if mate == self or mate.dead or mate.entry_goal != entry_goal: continue
		if global_position.distance_squared_to(mate.global_position) > 3.24: continue
		if mate.global_position.distance_squared_to(entry_goal) >= distance: continue
		entry_wait += dt
		return true
	return false

func _enemy(dt: float) -> Array:
	var wish = Vector3.ZERO
	var spd = 1.6
	if stun_t > 0.0:
		window_aim = Vector3.INF
		# flashbanged: blind, staggering, no shooting
		stun_t -= dt
		actor.crouch_target = 0.5
		_target_visible_cached = false
		if stun_t <= 0.0 and level.player and _los(level.player):
			_spot(level.player, 0.25)
		return [Vector3(sin(clock * 3.0), 0, cos(clock * 2.3)) * 0.3, 0.8]
	if think <= 0.0:
		think = 0.12 + randf() * 0.05      # staggered perception ticks
		if level.world and not aware() and state != S.SEARCH: think = 0.28 + randf() * 0.08   # 1B.2: relaxed (non-engaged) guards look around ~3.5x/s
		var t = _pick_target()
		var sdt: float = clampf(clock - _sus_clock, 0.0, 0.5) if _sus_clock >= 0.0 else 0.0
		_sus_clock = clock
		var quiet_watch: bool = on_watch() and not level.stealth.compromised
		if t and (not aware() or quiet_watch) and state != S.ALERT and state != S.COMBAT:
			# t161u stealth: a relaxed guard needs a moment to be sure (distance, stance, speed, edge of vision)
			sus = minf(1.0, sus + sdt * _sus_rate(t))
			if not quiet_watch:
				level.sus_max = maxf(level.sus_max, sus); level.sus_t = level.ai_clock
			if sus < 1.0:
				if sus > 0.45 and state != S.SEARCH:
					state = S.SEARCH; search_started = clock; last_seen = t.global_position
					goal = post if _rm() and arch != "rusher" else t.global_position
					if quiet_watch: level.stealth.investigate(self, last_seen, false)
				t = null            # not sure yet
			elif quiet_watch:
				level.stealth.report(self, t)
				t = null
			glimpse = clock
		elif not t:
			sus = maxf(0.0, sus - sdt * 0.22)
		var vis_now: bool = t != null
		if vis_now and not _target_visible_cached and clock - _last_vis > 1.2:
			next_burst = max(next_burst, clock + react * randf_range(0.6, 1.0))     # re-acquire delay
		_target_visible_cached = vis_now
		if t:
			_last_vis = clock
			if state != S.COMBAT and state != S.ALERT:
				_spot(t)
			target = t
			last_seen = t.global_position
			seen_t = clock
			if arch == "sniper": _sniper_sighting(t)
			_share_contact(t)
	if window_until > 0:
		if clock < window_until and level.raid and level.raid.extracting and level.raid.firing_window.suppress(level.raid, self):
			return [Vector3.ZERO, 0.0]
		if window_aim.is_finite() or clock >= window_until:
			window_until = 0.0
			window_aim = Vector3.INF
			pin_until = 0.0
	# A contact report or sight line through an open door must not pull a
	# flanker back to the street. Use the room graph even while searching.
	if entry_goal != Vector3.INF and _rm():
		var raid = level.raid
		var pos: Vector3 = raid.lp(self)
		var rear := retake_entry != "front"
		var remaining: float = (raid.LP(entry_goal).z - pos.z) * (1.0 if rear else -1.0)
		if remaining > 0.45:
			var door = raid.door_by[retake_entry]
			var distance: float = pos.distance_to(raid._dc(door))
			var waiting: bool = not door.open and distance < 1.85 and not raid.force_entry(door, global_position)
			if retake_wave > 0 and raid.retake.wait_at_door(raid, self, distance): waiting = true
			# The point man covers a crossing from outside, but only with an
			# actual shot. Lose the angle or finish the burst and move in.
			if retake_wave > 0 and arch == "rifleman" and _target_visible_cached and target and not target.actor.reloading() and distance < 6.5:
				if pin_until < 0: pin_until = clock + 1.35
				if clock < pin_until and blocked_until <= clock: waiting = true
			if not waiting and not _yield_at_entry(raid.guards, dt): wish = _go(entry_goal)
			spd = 3.1
		else:
			entry_goal = Vector3.INF
			if retake_wave > 0: post = global_position
			if sweep_goal.is_finite(): sweep_until = clock + 5.0
			repath = 0.0
	# A flanker keeps moving past the first squadmate while firing. Give
	# the normal combat brain control as soon as a player is in sight.
	if entry_goal == Vector3.INF and sweep_goal.is_finite():
		if clock >= sweep_until or global_position.distance_squared_to(sweep_goal) < 1.5 or (_target_visible_cached and target and target not in level.squad):
			sweep_goal = Vector3.INF
			repath = 0.0
		else:
			wish = _go(sweep_goal)
			spd = 3.4
	var crossing := entry_goal.is_finite() or sweep_goal.is_finite()
	match state:
		S.IDLE:
			if returning:
				wish = _go(post)
				if wish == Vector3.ZERO: returning = false
		S.PATROL:
			actor.crouch_target = 0.0
			if patrol.size() > 0:
				if wait > 0.0:
					wait -= dt
				else:
					wish = _go(patrol[pi_])
					if wish == Vector3.ZERO:
						pi_ = (pi_ + 1) % patrol.size()
						wait = 1.25 if street_pair else randf_range(1.5, 3.5)
			spd = 1.4
		S.SEARCH:
			_release_cover()
			actor.blind = 0; actor.lean = 0.0
			if street_pair and clock - search_started > 14.0:
				state = S.PATROL
				wait = 0.0
				sus = 0.0
				pi_ = 0 if global_position.distance_to(patrol[0]) < global_position.distance_to(patrol[1]) else 1
				return [Vector3.ZERO, 0.0]
			if arch == "sniper": return [Vector3.ZERO, 0.0]
			if crossing: return [wish, spd]
			wish = _go(goal)
			# Search the house deliberately. Keep the original pursuit
			# speeds once contact is made and on the street.
			spd = 1.65 if _rm() and retake_wave == 0 and level.in_raid_room(global_position) else 2.2
			if wish == Vector3.ZERO:
				wait += dt
				if wait > 4.0:
					wait = 0.0
					goal = last_seen + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
					if _rm() or lookout:
						goal = post if arch != "rusher" else last_seen + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		S.ALERT:
			alert_t -= dt
			actor.crouch_target = 0.0
			if alert_t <= 0.0:
				state = S.COMBAT
				combat_t = clock
				next_burst = clock + randf_range(0.0, 0.3)
				cov_search_t = 0.0
				if arch != "sniper" and not crossing: _choose_goal()
		S.COMBAT:
			var lose: float = 7.0 if _rm() else 6.0      # t161u: hunts longer (was 6 / 4.5)
			if target == null or target.dead or clock - seen_t > lose:
				target = null
				state = S.SEARCH
				search_started = clock
				goal = last_seen if not _rm() or arch == "rusher" or flank else post
				_release_cover()
				actor.blind = 0; actor.lean = 0.0
				return [wish, spd]
			if arch == "sniper":
				if _target_visible_cached: _combat_fire(dt)
				return [Vector3.ZERO, 0.0]
			if crossing:
				if _target_visible_cached: _combat_fire(dt, 0.7)
				return [wish, spd]
			return _combat_ai(dt)
	return [wish, spd]

func _start_retreat(tp: Vector3) -> void:
	hurt_flag = true
	level.ai_shots.retreats += 1
	retreat_t = randf_range(3.0, 4.5)
	_release_cover()
	var away = global_position - tp; away.y = 0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	var best = null
	if _rm():
		# fall back toward the nearest ally that is farther from the threat, else deeper toward the post
		var bd := 1e9
		for n in level.npcs:
			if n == self or n.dead or n.team != "enemy" or n.is_dummy: continue
			if abs(n.global_position.y - global_position.y) > 1.3: continue
			var dd: float = n.global_position.distance_to(global_position)
			if dd < bd and n.global_position.distance_to(tp) > global_position.distance_to(tp) and dd > 1.5 and dd < 12.0:
				bd = dd; best = n.global_position
		goal = best if best != null else (post if post.distance_to(tp) > global_position.distance_to(tp) else global_position + away * 3.0)
	else:
		var c = _find_cover(global_position, tp, 18.0, global_position.distance_to(tp) + 2.0, 40.0, 24.0)
		if c != null:
			_take_cover(c)
			goal = c.p
		else:
			goal = global_position + away * 9.0

func _combat_ai(dt: float) -> Array:
	var wish = Vector3.ZERO
	var spd = 2.8
	var vis: bool = _target_visible_cached
	var tp: Vector3 = target.global_position if vis else last_seen
	var to: Vector3 = tp - global_position; to.y = 0
	var d = to.length()
	var raid: bool = _rm()
	retreat_cd -= dt; push_cd -= dt; cov_search_t -= dt
	var plr = level.player
	# ---- hurt: fall back and regroup, blind-fire from the rear
	if retreat_t > 0.0:
		retreat_t -= dt
		wish = _go(goal)
		spd = 4.4
		actor.blind = 0; actor.lean = 0.0
		var at_goal = wish == Vector3.ZERO or (cov != null and (cov.p as Vector3).distance_to(global_position) < 0.5)
		actor.crouch_target = 1.0 if at_goal else 0.0
		if retreat_t <= 0.0:
			retreat_cd = 12.0; _release_cover(); repath = 0.0
		elif vis and (d < 4.5 or at_goal):
			wish = Vector3.ZERO if at_goal else wish
			_combat_fire(dt, 0.7 if d < 4.5 else 0.35)
		return [wish, spd]
	if hp < max_hp * 0.34 and cov == null and arch != "heavy" and retreat_cd <= 0.0 and vis:
		_start_retreat(tp)
		return [wish, spd]
	# ---- the player is reloading: one enemy pushes
	if push_t > 0.0:
		push_t -= dt
		goal = tp - to.normalized() * max(3.2, d - 5.5) if d > 0.1 else global_position
		wish = _go(goal)
		spd = 4.0
		actor.crouch_target = 0.0
		actor.blind = 0; actor.lean = 0.0
		if vis: _combat_fire(dt, 0.65)
		if push_t <= 0.0:
			push_cd = 7.0; _release_cover(); repath = 0.0
		return [wish, spd]
	if arch != "heavy" and push_cd <= 0.0 and vis and d > 3.5 and d < 17.0 and hp > max_hp * 0.55 \
			and (target == plr or "is_puppet" in target) and target.actor.reloading() and not actor.reloading() \
			and (arch == "rusher" or randf() < 0.012 * 60.0 * dt * 4.0):
		if level.try_push(self):
			_release_cover()
			level.ai_shots.pushes += 1
			push_t = 2.2
			return [wish, spd]
	# ---- positioning
	repath -= dt
	if repath <= 0.0:
		_choose_goal()
	if arch == "rusher" or arch == "heavy" or cov == null:
		if clock < angle_until:
			spd = 3.8
		elif arch == "rusher":
			spd = 4.2
		elif arch == "heavy":
			spd = 2.0
		wish = _go(goal)
		if wish == Vector3.ZERO and clock >= angle_until and arch != "heavy" and not (raid and arch != "rusher"):
			wish = Vector3(-to.z, 0, to.x).normalized() * strafe
			spd = 1.3
		elif wish == Vector3.ZERO and clock >= angle_until and raid and arch != "rusher" and vis:
			# holder at its post: tiny side-steps keep it from standing like a statue
			wish = Vector3(-to.z, 0, to.x).normalized() * strafe * 0.5
			spd = 0.9
		actor.crouch_target = 1.0 if (arch == "rifleman" and wish.length() < 0.1 and not raid) else 0.0
		actor.blind = 0; actor.lean = 0.0
		if vis:
			_combat_fire(dt, 0.7 if wish.length() > 0.1 and spd > 2.5 else 1.0)
		return [wish, spd]
	# ---- cover: move in, then hide / peek / blind-fire cycles
	return _cover_step(dt, vis, d)

## hide (crouched, blind-fire) <-> peek (stand / step out of cover and shoot); used by enemies and squadmates
func _cover_step(dt: float, vis: bool, d: float) -> Array:
	var wish = Vector3.ZERO
	var spd = 2.8
	var p: Vector3 = cov.p
	if cov_mode == 0:
		wish = _go(p)
		spd = 3.6
		actor.crouch_target = 0.0
		actor.blind = 0; actor.lean = 0.0
		if Vector2(p.x - global_position.x, p.z - global_position.z).length() < 0.4:
			cov_mode = 1; cov_t = randf_range(0.5, 1.1)
		elif vis and d < 6.0 and team == "enemy":
			_combat_fire(dt, 0.6)       # caught in the open: shoot while moving
		return [wish, spd]
	cov_t -= dt
	if team == "enemy" and actor.reloading():
		_hide(maxf(cov_t if cov_mode == 1 else 0.0, 0.15))
	if cov_mode == 1:
		actor.crouch_target = 1.0
		actor.lean = 0.0
		wish = _go(p) if (p - global_position).length() > 0.25 else Vector3.ZERO
		spd = 2.4
		if cov_blind and not actor.reloading() and (clock - seen_t) < 3.5 and cov_t > 0.2 and cov_t < 0.8 and clock - seen_t > 0.05 and team == "enemy":
			actor.blind = 1 if cov.low else 2
			_combat_fire(dt, 0.25, true)
		else:
			actor.blind = 0
		if cov_t <= 0.0 and (team != "enemy" or next_burst <= clock + 0.25):
			cov_mode = 2
			level.ai_shots.peeks += 1
			cov_t = randf_range(1.0, 2.0) * (0.55 if hp < max_hp * 0.5 else 1.0)
			cov_side = 1.0 if randf() < 0.5 else -1.0
			cov_blind = randf() < 0.5
	else:
		actor.crouch_target = 0.0
		actor.blind = 0
		var q: Vector3 = cov.get("q", p)
		wish = _go(q) if (q - global_position).length() > 0.2 else Vector3.ZERO
		spd = 2.4
		var side = Vector3(-cov.n.z, 0, cov.n.x)
		actor.lean = 0.0 if cov.low else clamp(side.dot((q - p).normalized()), -1.0, 1.0)
		if vis: _combat_fire(dt)
		if team == "enemy" and (actor.reloading() or (burst_left == 0 and next_burst > clock + 0.4)):
			_hide(randf_range(0.55, 0.95))
		elif cov_t <= 0.0 or (not vis and cov_t < 1.2 and clock - seen_t > 1.0):
			_hide(randf_range(0.8, 1.9))
	return [wish, spd]

func _choose_goal() -> void:
	repath = randf_range(1.8, 3.2)
	strafe = -strafe if randf() < 0.5 else strafe
	if target == null:
		return
	var vis: bool = _target_visible_cached
	var tp: Vector3 = target.global_position if vis else last_seen      # no wall-hack: blind targets are chased to where they were last seen
	var to = tp - global_position; to.y = 0
	var d = to.length()
	var raid: bool = _rm()
	if _try_crossfire(tp): return
	if raid and retake_wave > 0 and not vis and d > 1.4:
		# Don't stop short in the next room after a teammate's contact report.
		_release_cover()
		goal = last_seen
		repath = 0.5
		return
	# On the street, pursue the last confirmed position instead of strafing
	# behind an obstruction until the target timer expires.
	if not raid and not vis and clock - _last_vis > 0.8 and d > 3.0 and arch != "heavy":
		_release_cover()
		goal = last_seen
		repath = 0.6
		return
	if arch == "rusher" or flank:
		_release_cover()
		if raid:
			var fg = level.raid.flank_goal(self, tp) if flank else null
			if fg != null:
				goal = fg; repath = 1.0
			else:
				goal = tp - to.normalized() * 3.5
				repath = 0.8
		else:
			var side = Vector3(-to.z, 0, to.x).normalized() * strafe
			goal = tp - to.normalized() * 6.0 + side * 4.0
			repath = 1.2
		return
	if arch == "heavy":
		goal = global_position + to.normalized() * min(2.0, max(0.0, d - (7.0 if raid else 14.0)))
		if raid: goal = post
		return
	# riflemen + pistols: take cover (raid: near the post, street: anywhere useful)
	if cov_search_t <= 0.0 or cov == null:
		cov_search_t = randf_range(1.5, 3.0)
		var c = null
		if raid:
			c = _find_cover(global_position if clock < danger_until else post, tp, 5.5, 2.0, 18.0, 7.0)
		else:
			c = _find_cover(global_position, tp, 16.0, 7.0, 32.0, 16.0)
		if c != null:
			if c != cov: _take_cover(c)
			goal = c.p
			return
		elif cov != null and (vis or clock - seen_t < 1.0):
			return          # keep the current spot
		_release_cover()
	if clock < danger_until:
		var safer := _angle_goal(tp, danger_pos)
		if safer != Vector3.INF:
			goal = safer
			repath = 1.6
			angle_until = clock + repath
			return
	if raid:
		goal = post + Vector3(-to.z, 0, to.x).normalized() * strafe * randf_range(0.3, 0.8)
		return
	if arch == "pistol":
		goal = global_position + Vector3(-to.z, 0, to.x).normalized() * strafe * 3.0 + to.normalized() * (2.5 if d > 14.0 else -1.0)
	else:
		goal = global_position + Vector3(-to.z, 0, to.x).normalized() * strafe * 2.0
		if d > 24.0:
			goal = global_position + to.normalized() * 6.0 + Vector3(-to.z, 0, to.x).normalized() * strafe * 1.5   # advance

## one burst at a time per shooter; enemies also need an attack token so no more than 2-3 fire at once
func _combat_fire(dt: float, acc_scale := 1.0, blind := false) -> void:
	var tgt = target if not is_dummy else level.player
	if tgt == null or tgt.dead:
		return
	if clock < next_burst or actor.reloading():
		return
	if clock < next_shot: return
	# Eyes can see over a barrier while the muzzle is still behind it.
	# Suppression can hit cover, but even blind fire should wait for friends.
	if team == "enemy" and not is_dummy:
		var aim: Vector3 = last_seen + Vector3.UP * 1.1 if blind else tgt.global_position + Vector3.UP * 1.25
		var lane := PhysicsRayQueryParameters3D.create(gun.muzzle_pos(), aim,
			2 if blind else 3, [get_rid(), tgt.get_rid()])
		var blocker := get_world_3d().direct_space_state.intersect_ray(lane)
		if blocker and (not blocker.collider is CharacterBody3D or blocker.collider.get("team") == team):
			next_shot = clock + 0.15
			if not blind and clock >= angle_until and clock >= blocked_until:
				blocked_until = clock + 1.0
				repath = minf(repath, 0.25)
			return
		if not blind: blocked_until = 0.0
	if _commit_round(blind): _fire_at(tgt, acc_scale, blind)

# Window bursts share the same ammo, burst limits and attack tokens.
func _commit_round(blind: bool) -> bool:
	if burst_left <= 0:
		var b: Array = gun.d.npc_burst
		burst_left = 1 if arch == "sniper" else randi_range(int(b[0]), int(b[1]))
		if team == "enemy" and not is_dummy:
			if not level.attack_ok(self, float(burst_left) * 60.0 / float(gun.d.npc_rpm) + 0.35):
				burst_left = 0
				next_burst = clock + randf_range(0.25, 0.5)
				return false
	next_shot = clock + 60.0 / float(gun.d.npc_rpm)
	burst_left -= 1
	if burst_left <= 0:
		next_burst = clock + randf_range(2.5, 3.5) if arch == "sniper" else clock + randf_range(0.8, 1.9) * (0.6 if arch == "rusher" else 1.0) * (0.6 if team == "squad" else 1.0)
	gun.ammo -= 1
	if gun.ammo <= 0:
		actor.start_reload(true)
		gun.ammo = int(gun.d.mag)
		next_burst = clock + float(gun.d.reload_empty)
	if team in level.ai_shots: level.ai_shots[team] += 1
	if blind: level.ai_shots.blind += 1
	return true

func _fire_at(tgt, acc_scale := 1.0, blind := false) -> void:
	var mz: Vector3 = gun.muzzle_pos()
	var tp: Vector3 = tgt.global_position + Vector3(0, 1.25, 0)
	if blind:
		tp = last_seen + Vector3(0, 1.1, 0)       # suppressing / blind fire goes where the target WAS
	var d = mz.distance_to(tp)
	# hit chance: distance falloff, shooter + target motion, target crouch/cover, time-on-target ramp
	var p = 0.58 * acc_mul * acc_scale      # t161u: was 0.5
	if team == "squad" and _rm(): p *= 1.8      # trained entry team: tight indoor shooting
	p *= clamp(1.1 - d / 34.0, 0.12, 1.0)
	var sv := Vector2(velocity.x, velocity.z).length()
	if sv > 2.5: p *= 0.65
	elif sv > 1.0: p *= 0.85
	var tv: Vector3 = tgt.velocity if "velocity" in tgt else Vector3.ZERO
	if tv.length() > 3.0: p *= 0.55
	elif tv.length() > 1.0: p *= 0.8
	if blind:
		var live: Vector3 = tgt.global_position + Vector3(0, 1.1, 0)
		if live.distance_to(tp) > 1.3: p = 0.0
	var tpl: bool = tgt == level.player or "is_puppet" in tgt
	if tpl:
		if tgt.crouched or tgt.in_cover: p *= 0.6
		if tgt.vault_t >= 0.0 or tgt.slide_t >= 0.0: p *= 0.4
		if "lean_amt" in tgt and tgt.lean_amt > 0.3: p *= 0.7       # t161u: only a shoulder and an eye show round the corner
	p *= clamp((clock - combat_t + 0.4) / 1.2, 0.3, 1.0)      # t161u: settles on target faster (was / 1.6)
	var hit = randf() < p
	var end = tp
	if not hit:
		var cb = Basis.looking_at((tp - mz).normalized())
		end = tp + cb.x * randf_range(-1.2, 1.2) + cb.y * randf_range(-0.4, 1.0)
		end = mz + (end - mz).normalized() * (d + 12.0)
	var q = PhysicsRayQueryParameters3D.create(mz, end, 1)
	var r = get_world_3d().direct_space_state.intersect_ray(q)
	if r:
		end = r.position
		hit = false
	_shot_effects(mz, end, r)
	if hit:
		_round_hit(tgt, mz, tp)
	elif tgt == level.player:
		_whiz(mz, end)

func _shot_effects(mz: Vector3, end: Vector3, r: Dictionary) -> void:
	if r:
		level.fx.puff(end, "spark", r.normal)
		level.fx.hole(end, r.normal)
		level.audio.impact(r, -9.0)
	level.fx.tracer(mz, end, 0.07)
	gun.show_flash()
	actor.kick(0.8)
	if level.net and level.net.role == "host": level.net.npc_shot(self, mz, end, gun.d.sfx)
	var far = level.cam.global_position.distance_to(mz) > 22.0 if level.cam else false
	level.audio.play3d(gun.d.sfx + ("_shot_far" if far else "_shot"), mz, -2.0 if not far else 0.0, 0.08)
	if team == "enemy":
		level.notify_shot(global_position, 30.0, self)
		if retake_wave > 0:
			for mate in level.squad:
				mate._duck_under_fire(mz, end)

func _round_hit(tgt, mz: Vector3, tp: Vector3) -> void:
	if team in level.ai_shots: level.ai_shots[team + "_hit"] += 1
	var dmg = float(gun.d.npc_dmg) * ((4.0 if _rm() else 1.9) if team == "squad" else 1.0)
	if tgt == level.player or "is_puppet" in tgt:
		tgt.take_damage(dmg, mz)
	else:
		tgt.take_damage(dmg, (tp - mz).normalized(), false, self)
		level.fx.puff(tp, "blood", -(tp - mz).normalized())

func _whiz(mz: Vector3, end: Vector3) -> void:
	if not level.cam or mz.is_equal_approx(end): return
	var cp: Vector3 = level.cam.global_position
	var near := Geometry3D.get_closest_point_to_segment(cp, mz, end)
	if near.distance_to(cp) < 3.0: level.audio.play3d("whiz", near, -4.0, 0.15)

# ------------------------------------------------------------------ squad
var idle_face := 1e9
var sq_idx := 0
var _sq_hv_t := 0.0
var duck_until := 0.0
var squad_duck_ready := 0.0

# Use the actual segment clipped to the first wall. A short recovery
# interval lets squadmates return fire even against overlapping bursts.
func _duck_under_fire(muzzle: Vector3, impact: Vector3) -> void:
	if dead or clock < squad_duck_ready or muzzle.is_equal_approx(impact): return
	var centre := chest()
	var near := Geometry3D.get_closest_point_to_segment(centre, muzzle, impact)
	if centre.distance_squared_to(near) > 0.85 * 0.85 or not _clear(near, centre): return
	duck_until = clock + 1.4
	squad_duck_ready = clock + 4.5

func _squad(dt: float) -> Array:
	if stun_t > 0.0 or clock < duck_until:
		stun_t = maxf(0.0, stun_t - dt)
		_target_visible_cached = false
		actor.crouch_target = 1.0
		think = 0.0
		return [Vector3.ZERO, 0.0]
	var pl = level.player
	var wish = Vector3.ZERO
	var spd = 4.6
	var raid: bool = _rm()
	if think <= 0.0:
		think = 0.12 + randf() * 0.05
		var t = null if raid and level.raid.weapons_hold() else _pick_target()
		var vis_now: bool = t != null
		if vis_now and not _target_visible_cached and clock - _last_vis > 1.0:
			next_burst = max(next_burst, clock + react * randf_range(0.5, 0.9))
		_target_visible_cached = vis_now
		target = t
		if t:
			seen_t = clock; _last_vis = clock; last_seen = t.global_position
	cov_search_t -= dt
	# slots are relative to the CAMERA heading (behind + out to the side) so squadmates never park in the
	# player's line of fire; if one drifts into the view centre anyway, it side-steps out of it
	var fwd = -level.cam.global_transform.basis.z; fwd.y = 0; fwd = fwd.normalized()
	var right = Vector3(-fwd.z, 0, fwd.x)
	var slot: Vector3 = pl.global_position - fwd * (follow_slot.z + 0.6) + right * follow_slot.x * 1.35
	var rel = global_position - pl.global_position
	var ahead = rel.dot(fwd)
	var lat = rel.dot(right)
	var hold := false
	idle_face = 1e9
	if raid:
		var task: Dictionary = level.raid.squad_task(self)    # stack points, entry sectors, then the player's breadcrumb trail
		slot = task.pos
		hold = task.get("hold", false)
		if task.has("face"): idle_face = task.face
		# stay out of doorways and out of the player's firing line
		slot = level.raid.clear_of_doors(slot, 1.35)
		if not hold and not task.get("fixed", false):
			var sr = slot - pl.global_position
			var sa = sr.dot(fwd); var sl = sr.dot(right)
			if sa > -0.4 and sa < 10.0 and abs(sl) < 0.85:
				slot += right * (1.15 if lat >= 0.0 else -1.15) - fwd * 0.8
	elif ahead > -0.5 and ahead < 9.0 and abs(lat) < 1.6:
		slot = global_position + right * (2.2 if lat >= 0.0 else -2.2) - fwd * 1.5
	if not raid and level.world:
		slot = level.world.transit.stair_slot(self,slot)
	var to = slot - global_position; to.y = 0
	var d = to.length()
	if raid:
		d = slot.distance_to(global_position)
	# ---- fight: take cover that is out of the player's way, peek and shoot; keep up when the player moves on
	var fighting: bool = target != null and not target.dead
	if fighting and _target_visible_cached and not hold:
		if cov != null and (cov.p as Vector3).distance_to(pl.global_position) > 7.5:
			_release_cover()
		if (cov == null or cov_search_t <= 0.0) and cov_search_t <= 0.0:
			cov_search_t = randf_range(1.2, 2.2)
			var c = _find_cover(global_position, target.global_position, 4.0, 3.0, 28.0, 9.0)
			if c != null and (c.p as Vector3).distance_to(pl.global_position) < 7.0:
				var cr = (c.p as Vector3) - pl.global_position
				if not (cr.dot(fwd) > -0.4 and cr.dot(fwd) < 10.0 and abs(cr.dot(right)) < 0.8):
					if c != cov: _take_cover(c)
	elif not fighting and cov != null and clock - seen_t > 2.0:
		_release_cover()
	if cov != null and fighting and not hold:
		var rr = _cover_step(dt, _target_visible_cached, global_position.distance_to(target.global_position))
		wish = rr[0]; spd = rr[1]
		state = S.COMBAT
		return [wish, spd]
	if d > (0.5 if raid else 1.2):
		wish = _go(slot) if raid else to.normalized()
		spd = clamp(d * (1.8 if raid else 1.6), 1.6 if raid else 2.0, 6.0 if raid else 6.4)
		if raid and not fighting and d < 4.5 and level.in_raid_room(global_position):
			spd = minf(spd, 2.65)
	elif d <= 0.5 and fighting and _target_visible_cached:
		pass
	actor.crouch_target = 1.0 if (pl.crouched and d < 2.5) else 0.0
	actor.blind = 0; actor.lean = 0.0
	if fighting:
		state = S.COMBAT
		if _target_visible_cached and clock >= next_burst:
			_combat_fire(dt)
	else:
		state = S.FOLLOW
	# stuck on furniture / a doorframe: side-step, then (far, off-screen) catch up
	var moving: bool = wish.length() > 0.1 and d > 1.0
	if moving and Vector2(velocity.x, velocity.z).length() < 0.3:
		_sq_hv_t += dt
	else:
		_sq_hv_t = 0.0
	if _sq_hv_t > 1.1:
		wish = wish.rotated(Vector3.UP, PI * 0.5 * (1.0 if int(clock) % 2 == 0 else -1.0))
	if d > 25.0 and not raid:
		global_position = slot
	return [wish, spd]

# ------------------------------------------------------------------ range dummy
func _dummy(dt: float) -> Vector3:
	if dummy_move > 0.0:
		var x = sin(clock * 0.9) * dummy_move
		var tgt = dummy_home + Vector3(x, 0, 0)
		var to = tgt - global_position; to.y = 0
		return to.normalized() if to.length() > 0.1 else Vector3.ZERO
	return Vector3.ZERO
