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
var push_entry := false        # counterattack rusher still crossing the threshold
var raid_npc := false           # t130u: one of the crew inside an on-block raid house (raid AI rules)
## raid AI rules: the stand-alone raid scene, or (seamless on-block raid) the house crew + Choi / Miller + the hostage
func _rm() -> bool:
	return level.mode == "raid" or (level.raid != null and (raid_npc or team == "squad" or team == "hostage"))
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
		state = S.FOLLOW
		combat_t = -10.0
	actor.footstep.connect(func(_s): level.audio.play3d("step_%d" % (randi() % 3), global_position, -12.0, 0.1))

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
	if team == "hostage":       # t108u: Hong Shing rounds don't count (they want him alive), ours do
		if from != null and "team" in from and from.team == "enemy": return false
		hp -= dmg
		actor.hit(actor.global_transform.basis.inverse() * dir, 0.9)
		if from != null and level.raid: level.raid.on_hostage_hit(dmg)
		if hp <= 0.0:
			_die(dir, head)
			return true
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
	return false

func _die(dir: Vector3, head: bool) -> void:
	dead = true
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
		# t161u callout: guards close by that can see this one (or share the room) are told where the shooter is
		if relay and was_calm:
			for n in level.npcs:
				if n == self or n.dead or n.team != "enemy" or n.is_dummy or n.aware(): continue
				var dd: float = n.global_position.distance_to(global_position)
				if dd < 14.0 and absf(n.global_position.y - global_position.y) < 2.0 and (dd < 5.0 or n._los(self)):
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
	if state == S.SEARCH: r *= 2.5             # already looking for you
	if _rm() and level.raid != null and level.raid.phase >= 2: r *= 4.0     # the breach went off: everyone inside is on edge
	return r

func hear(pos: Vector3, src) -> void:
	if dead or team != "enemy" or is_dummy and not level.dummies_fight:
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

# ------------------------------------------------------------------ perception
func _eyes() -> Vector3:
	return global_position + Vector3.UP * (1.55 - 0.4 * actor.crouch)

func _los(t) -> bool:
	var b: Vector3 = t.global_position + Vector3(0, 1.3, 0)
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
	if not aware() and facing().dot(to.normalized()) < 0.35 and d > 4.0:
		return false
	return _los(t)

func _pick_target():
	if team == "enemy":
		var best = null
		var bd = 1e9
		for c in level.players_list() + level.squad_list():     # t96u: co-op partner too -> nearest visible player
			if c == null or c.dead or ("is_puppet" in c and not c.has_data): continue
			# A visible player takes priority over AI companions for patrols.
			if street_pair and best != null and best not in level.squad and c in level.squad: break
			var d: float = c.global_position.distance_to(global_position) * (1.0 if (c == level.player or "is_puppet" in c) else 1.35)
			if d < bd and _can_see(c):
				bd = d; best = c
		return best
	var bt = null
	var bdist = 1e9
	for n in level.npcs:
		if n.team != "enemy" or n.dead or n.is_dummy: continue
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
	clock += dt
	if _still < 3 or Engine.get_physics_frames() % 4 == 0: _update_hitboxes()   # standing guards: hit boxes at 15 Hz
	if dead:
		if respawn_t > 0.0:
			respawn_t -= dt
			if respawn_t <= 0.0:
				level.respawn_dummy(self)
		return
	if not is_instance_valid(target): target = null
	if team == "hostage":
		_hostage(dt)
		return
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
	if target and (state == S.COMBAT or state == S.ALERT) and not target.dead:
		var to: Vector3 = target.global_position - global_position
		face = atan2(to.x, to.z)
	elif hv.length() > 0.4:
		face = atan2(hv.x, hv.z)
	elif (_rm() or arch == "sniper") and state == S.SEARCH:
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
	if target and combat:
		var tp: Vector3 = target.global_position + Vector3(0, 1.2, 0)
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
var flank_t := 0.0                # t161u: >0 while this guard is going round the player's cover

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

## t108u: tied-up hostage - kneels on the spot (stands once cut loose), no AI, no gun
func _hostage(_dt: float) -> void:
	velocity = Vector3.ZERO
	actor.crouch_target = 0.0 if has_meta("freed") else 1.0
	actor.raise_target = 0.0
	actor.vel_local = Vector3.BACK * float(get_meta("walk_speed", 0.0))
	actor.turn_rate = 0.0
	actor.grounded = true
	if level.cam:
		actor.lod = level.cam.global_position.distance_to(global_position) > 28.0 or not visible
		actor.lod_div = 1 if not actor.lod else 4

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
			if not _clear(eye, p + Vector3(0, 1.45, 0)): pass
			else: continue                                                # standing up must see the threat
		else:
			var side = Vector3(-c.n.z, 0, c.n.x)
			q = Vector3.ZERO
			for s in [1.0, -1.0]:
				var qq: Vector3 = p + side * s * 0.85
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

func _enemy(dt: float) -> Array:
	var wish = Vector3.ZERO
	var spd = 1.6
	if stun_t > 0.0:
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
		if t and not aware() and state != S.ALERT and state != S.COMBAT:
			# t161u stealth: a relaxed guard needs a moment to be sure (distance, stance, speed, edge of vision)
			sus = minf(1.0, sus + sdt * _sus_rate(t))
			level.sus_max = maxf(level.sus_max, sus); level.sus_t = level.ai_clock
			if sus < 1.0:
				if sus > 0.45 and state != S.SEARCH:
					state = S.SEARCH; search_started = clock; last_seen = t.global_position
					goal = post if _rm() and arch != "rusher" else t.global_position
				t = null            # not sure yet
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
	match state:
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
			wish = _go(goal)
			spd = 2.2
			if wish == Vector3.ZERO:
				wait += dt
				if wait > 4.0:
					wait = 0.0
					goal = last_seen + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
					if _rm():
						goal = post if arch != "rusher" else last_seen + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		S.ALERT:
			alert_t -= dt
			actor.crouch_target = 0.0
			if alert_t <= 0.0:
				state = S.COMBAT
				combat_t = clock
				next_burst = clock + randf_range(0.0, 0.3)
				cov_search_t = 0.0
				if arch != "sniper": _choose_goal()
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
	if hp < max_hp * 0.34 and arch != "heavy" and retreat_cd <= 0.0 and vis:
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
	if arch != "heavy" and push_cd <= 0.0 and vis and d > 3.5 and d < 17.0 and hp > max_hp * 0.55 and plr and plr.actor.reloading() \
			and (arch == "rusher" or randf() < 0.012 * 60.0 * dt * 4.0):
		if level.try_push(self):
			level.ai_shots.pushes += 1
			push_t = 2.2
			return [wish, spd]
	# ---- t161u: the player has been sitting behind cover out of sight -> one guard at a time goes round him
	if flank_t > 0.0:
		flank_t -= dt
		if flank_t <= 0.0: flank = false
	elif not flank and arch in ["rifleman", "pistol"] and target != null and (target == plr or "is_puppet" in target) and "in_cover" in target and target.in_cover and clock - _last_vis > 2.5 and clock - combat_t > 4.0 and level.try_flank():
		flank = true; flank_t = 9.0
		_release_cover(); repath = 0.0
	# ---- positioning
	repath -= dt
	if repath <= 0.0:
		_choose_goal()
	if arch == "rusher" or arch == "heavy" or cov == null:
		if arch == "rusher":
			spd = 4.2
		elif arch == "heavy":
			spd = 2.0
		wish = _go(goal)
		if wish == Vector3.ZERO and arch != "heavy" and not (raid and arch != "rusher"):
			wish = Vector3(-to.z, 0, to.x).normalized() * strafe
			spd = 1.3
		elif wish == Vector3.ZERO and raid and arch != "rusher" and vis:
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
	if cov_mode == 1:
		actor.crouch_target = 1.0
		actor.lean = 0.0
		wish = _go(p) if (p - global_position).length() > 0.25 else Vector3.ZERO
		spd = 2.4
		if cov_blind and (clock - seen_t) < 3.5 and cov_t > 0.2 and cov_t < 0.8 and clock - seen_t > 0.05 and team == "enemy":
			actor.blind = 1 if cov.low else 2
			_combat_fire(dt, 0.25, true)
		else:
			actor.blind = 0
		if cov_t <= 0.0:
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
		if cov_t <= 0.0 or (not vis and cov_t < 1.2 and clock - seen_t > 1.0):
			cov_mode = 1; cov_t = randf_range(0.8, 1.9)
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
	# On the street, pursue the last confirmed position instead of strafing
	# behind an obstruction until the target timer expires.
	if not raid and not vis and clock - _last_vis > 0.8 and d > 3.0 and arch != "heavy":
		_release_cover()
		goal = last_seen
		repath = 0.6
		return
	# A defender visible through the door can already be within stopping
	# distance. Finish crossing the threshold before normal combat spacing.
	if push_entry and raid:
		if level.raid.lp(self).z > -0.6 and (level.raid.LP(tp).z < 0.0 or level.raid.on_roof(level.raid.LP(tp))):
			goal = level.raid.G(Vector3(-1.6, 0, -1.2))
			repath = 0.25
			return
		push_entry = false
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
			c = _find_cover(post, tp, 5.5, 2.0, 18.0, 7.0)
		else:
			c = _find_cover(global_position, tp, 16.0, 7.0, 32.0, 16.0)
		if c != null:
			if c != cov: _take_cover(c)
			goal = c.p
			return
		elif cov != null and (vis or clock - seen_t < 1.0):
			return          # keep the current spot
		_release_cover()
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
	if burst_left <= 0:
		var b: Array = gun.d.npc_burst
		burst_left = 1 if arch == "sniper" else randi_range(int(b[0]), int(b[1]))
		if team == "enemy" and not is_dummy:
			if not level.attack_ok(self, float(burst_left) * 60.0 / float(gun.d.npc_rpm) + 0.35):
				burst_left = 0
				next_burst = clock + randf_range(0.25, 0.5)
				return
	if clock < next_shot:
		return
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
	_fire_at(tgt, acc_scale, blind)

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
		level.fx.puff(end, "spark", r.normal)
		level.fx.hole(end, r.normal)
	level.fx.tracer(mz, end, 0.07)
	gun.show_flash()
	actor.kick(0.8)
	if level.net and level.net.role == "host": level.net.npc_shot(self, mz, end, gun.d.sfx)
	var far = level.cam.global_position.distance_to(mz) > 22.0 if level.cam else false
	level.audio.play3d(gun.d.sfx + ("_shot_far" if far else "_shot"), mz, -2.0 if not far else 0.0, 0.08)
	if team == "enemy":
		level.notify_shot(global_position, 30.0, self)
	if hit:
		if team in level.ai_shots: level.ai_shots[team + "_hit"] += 1
		var dmg = float(gun.d.npc_dmg) * ((4.0 if _rm() else 1.9) if team == "squad" else 1.0)     # squad rounds are real man-stoppers vs the K&A (player-comparable ~13-22 per hit)
		if tpl:
			tgt.take_damage(dmg, mz)
		else:
			tgt.take_damage(dmg, (tp - mz).normalized(), false, self)
			level.fx.puff(tp, "blood", -(tp - mz).normalized())
	elif tgt == level.player:
		# near miss: whiz past the player's head
		var cp = level.cam.global_position if level.cam else tp
		var seg = end - mz
		var tt: float = clamp((cp - mz).dot(seg) / seg.length_squared(), 0.0, 1.0)
		if (mz + seg * tt).distance_to(cp) < 3.0:
			level.audio.play3d("whiz", mz + seg * tt, -4.0, 0.15)

# ------------------------------------------------------------------ squad
var idle_face := 1e9
var sq_idx := 0
var _sq_hv_t := 0.0

func _squad(dt: float) -> Array:
	var pl = level.player
	var wish = Vector3.ZERO
	var spd = 4.6
	var raid: bool = _rm()
	if think <= 0.0:
		think = 0.12 + randf() * 0.05
		var t = _pick_target()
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
