## Scripted input driver for verification captures and automated feel/perf tests. Drives the real player
## controller through the same entry points the keyboard/mouse/gamepad use (press_fire, mv, yaw, ...).
extends RefCounted

var t := 0.0
var steps: Array = []        # [t_start, dict]
var si := 0
var cur := {}
var aimbot := false
var aim_target = null
var last_best = null
var react_t := 0.0
var last_hp := 100.0
var retreat_t := 0.0
var done := false
var name := ""

func _init(n: String) -> void:
	name = n
	var S = steps
	match n:
		"loco":
			S.append_array([[0.0, {}], [1.2, {"mv": Vector2(0, 0.45)}], [3.4, {"mv": Vector2(0, 1)}], [5.6, {"mv": Vector2(0, 1), "sprint": true}],
				[8.0, {}], [9.0, {"mv": Vector2(1, 0)}], [10.6, {"mv": Vector2(-1, 0)}], [12.2, {"mv": Vector2(0, -1)}], [13.8, {"mv": Vector2(0.7, 0.7)}],
				[15.2, {"mv": Vector2(-0.7, -0.7)}], [16.6, {"press": "crouch"}], [16.7, {"mv": Vector2(0, 0.8)}], [18.6, {"mv": Vector2(1, 0)}],
				[19.8, {"press": "crouch"}], [20.0, {"turn": 2.4}], [21.6, {"turn": -2.4}], [23.2, {}], [23.8, {"end": true}]])
		"vault":
			S.append_array([[0.0, {}], [0.5, {"mv": Vector2(0, 1)}], [1.25, {"press": "jump", "mv": Vector2(0, 1)}], [2.6, {"mv": Vector2(0, 1), "sprint": true}],
				[3.6, {"press": "crouch", "mv": Vector2(0, 1)}], [4.6, {}], [5.2, {"press": "jump"}], [6.4, {"end": true}]])
		"aim_fire":
			S.append_array([[0.0, {"aimbot": true}], [0.6, {"aim": true}], [1.1, {"aim": true, "fire": true}], [1.6, {"aim": true}], [2.0, {"aim": true, "fire": true}],
				[2.6, {}], [3.0, {"fire": true}], [3.8, {"press": "w2"}], [4.4, {"aim": true}], [4.8, {"aim": true, "fire": true}], [6.0, {}],
				[6.3, {"fire": true}], [7.0, {"press": "w3"}], [7.6, {"aim": true}], [7.9, {"aim": true, "tap": 0.16}], [9.6, {"tap": 0.2}],
				[10.6, {"press": "w1"}], [11.2, {"mv": Vector2(1, 0), "fire": true}], [12.4, {"mv": Vector2(-1, 0), "aim": true, "fire": true}], [13.6, {}], [14.2, {"end": true}]])
		"reload":
			S.append_array([[0.0, {"aimbot": true}], [0.5, {"aim": true, "fire": true}], [0.9, {}], [1.1, {"press": "reload"}], [3.4, {"aim": true, "fire": true}],
				[6.2, {}], [8.6, {"press": "w2"}], [9.2, {"aim": true, "fire": true}], [12.0, {}], [14.6, {"press": "w3"}], [15.2, {"aim": true, "tap": 0.15}],
				[18.3, {}], [20.2, {"end": true}]])
		"cover":
			S.append_array([[0.0, {}], [0.3, {"mv": Vector2(0, 1)}], [1.2, {"press": "cover"}], [2.2, {}], [2.6, {"aimbot": true}], [2.8, {"fire": true}],
				[4.0, {}], [4.4, {"aim": true}], [4.8, {"aim": true, "fire": true}], [6.0, {}], [6.6, {"mv": Vector2(1, 0)}], [7.6, {}], [8.0, {"press": "cover"}],
				[8.6, {"mv": Vector2(0, -1)}], [9.6, {"end": true}]])
		"melee":
			S.append_array([[0.0, {"mv": Vector2(0, 1), "aimbot": true}], [1.0, {}], [1.2, {"press": "melee"}], [2.0, {"press": "melee"}], [3.0, {"end": true}]])
		"fluid":
			# smoothness benchmark: every state change the player makes, in one deterministic run (range, cover start)
			S.append_array([[0.0, {}], [0.3, {"mv": Vector2(0, 1)}], [0.9, {"press": "cover"}], [1.8, {"aim": true}], [2.2, {"aim": true, "fire": true}],
				[2.9, {"aim": true}], [3.2, {}], [3.5, {"fire": true}], [4.3, {}], [4.6, {"mv": Vector2(1, 0)}], [5.4, {}], [5.7, {"press": "cover"}],
				[5.8, {"mv": Vector2(0, -1)}], [6.8, {}], [7.4, {"turn": 3.2}], [8.4, {}], [8.9, {"mv": Vector2(0, 1)}], [9.9, {}],
				[10.5, {"mv": Vector2(1, 0), "aim": true, "fire": true}], [11.7, {"mv": Vector2(-1, 0), "aim": true, "fire": true}], [12.9, {}],
				[13.4, {"mv": Vector2(0, 1), "sprint": true}], [15.0, {"mv": Vector2(0, 1), "aim": true}], [15.8, {}], [16.3, {"press": "shoulder"}],
				[17.0, {"press": "shoulder"}], [17.5, {"press": "crouch"}], [18.0, {"mv": Vector2(0, 1)}], [19.0, {}], [19.3, {"press": "crouch"}],
				[19.8, {"press": "reload"}], [22.6, {"press": "w2"}], [23.4, {"press": "w3"}], [24.2, {"press": "w1"}], [25.0, {"turn": -2.4}],
				[26.0, {"mv": Vector2(0.7, -0.7)}], [27.2, {}], [27.6, {"press": "melee"}], [28.4, {}], [29.0, {"end": true}]])
		"mission", "stronghold":
			S.append_array([[0.0, {"aimbot": true, "hunt": true}], [300.0, {"end": true}]])
		"dps":
			S.append_array([[0.0, {"aimbot": true, "aim": true}], [0.6, {"aim": true, "fire": true, "tap": 0.0}]])
		"raid":
			# AF-5 full raid run: follows raid.BOT_ROUTE (stack, breach, clear room by room, stairs, basement, secure)
			S.append_array([[0.0, {"aimbot": true, "raid": true}], [600.0, {"end": true}]])

func drive(p, dt: float) -> void:
	t += dt
	while si < steps.size() and t >= steps[si][0]:
		cur = steps[si][1].duplicate()
		si += 1
		if cur.has("press"):
			_press(p, cur.press)
		if cur.has("aimbot"):
			aimbot = cur.aimbot
		if cur.get("end", false):
			done = true
	p.mv = cur.get("mv", Vector2.ZERO)
	p.want_sprint = cur.get("sprint", false)
	p.want_aim = cur.get("aim", false)
	if cur.has("turn"):
		p.yaw += float(cur.turn) * dt
	var fire: bool = cur.get("fire", false)
	if cur.has("tap"):
		var per: float = cur.tap
		if per <= 0.0 and not p.gun().d.auto:
			per = 60.0 / float(p.gun().d.rpm) * 1.25   # semi-auto: click at ~80% of max rate
		fire = per <= 0.0 or fmod(t, per) < per * 0.5
		if per <= 0.0: fire = true
	if aimbot:
		_aim(p, dt)
	if cur.get("raid", false):
		fire = _raid(p, dt)
	elif cur.get("hunt", false):
		fire = _hunt(p)
	elif aimbot and name == "dps":
		# measure honestly: only shoot while a live target is under the crosshair
		if aim_target == null:
			fire = false
		else:
			var cam: Camera3D = p.cam
			var to: Vector3 = (aim_target.chest() + Vector3(0, 0.12, 0) - cam.global_position).normalized()
			if rad_to_deg((-cam.global_transform.basis.z).angle_to(to)) > 1.5:
				fire = false
	if fire and not p.want_fire:
		p.want_fire = true
		p.press_fire()
	elif not fire:
		p.want_fire = false

func _press(p, a: String) -> void:
	match a:
		"crouch": p.press_crouch()
		"jump": p.buf_jump = p.clock
		"reload": p.press_reload()
		"cover": p.press_cover()
		"melee": p.press_melee()
		"shoulder": p.shoulder = -p.shoulder
		"w1": p.press_switch(0)
		"w2": p.press_switch(1)
		"w3": p.press_switch(2)

func _aim(p, dt: float) -> void:
	var best = null
	var bd = 1e9
	for n in p.level.npcs:
		if n.dead or n.team == "squad" or n.team == "hostage": continue
		var d: float = n.global_position.distance_to(p.global_position)
		var to: Vector3 = (n.global_position - p.global_position).normalized()
		var f: Vector3 = p._flat_fwd()
		var score = d * (1.0 + (1.0 - f.dot(to)) * 2.0)
		if score < bd and n._los(p):
			bd = score; best = n
	# human reaction time: a new target is "noticed" 0.3-0.55 s after it shows up (nogod validation must not be superhuman)
	if best != last_best:
		last_best = best
		react_t = randf_range(0.3, 0.55) if best != null else 0.0
	if react_t > 0.0:
		react_t -= dt
		best = null
	aim_target = best
	if best == null:
		return
	var cam: Camera3D = p.cam
	var tp: Vector3 = best.chest() + Vector3(0, 0.12, 0)
	var dir = (tp - cam.global_position).normalized()
	var ty = atan2(-dir.x, -dir.z)
	var tpch = asin(clamp(dir.y, -1.0, 1.0))
	p.yaw = lerp_angle(p.yaw, ty, 1.0 - exp(-dt * 9.0))
	p.pitch = lerpf(p.pitch, tpch, 1.0 - exp(-dt * 9.0))

var hold_fire := -1.0
func _hunt(p) -> bool:
	# walk the street north, stop and fight whatever is visible, reload in lulls
	if p.level.finished:
		return false
	# t109u test hook --botholdfire=S: hold fire (and stand) for S s so a courier crew can spot you first
	if hold_fire < 0.0:
		hold_fire = 0.0
		for ua in OS.get_cmdline_user_args():
			if ua.begins_with("--botholdfire="): hold_fire = float(ua.split("=")[1])
	# t109u: a mission car pulling off -> shoot the car
	var MSc = p.level.world.missions if p.level.get("world") and p.level.world else null
	var cp = MSc.bot_car() if MSc else null
	if cp != null:
		var camc: Camera3D = p.cam
		var dc: Vector3 = (cp - camc.global_position).normalized()
		p.yaw = atan2(-dc.x, -dc.z)      # overrides the aimbot (it locks onto the crew otherwise)
		p.pitch = asin(clamp(dc.y, -1.0, 1.0))
		p.want_aim = true; p.mv = Vector2.ZERO
		return rad_to_deg((-camc.global_transform.basis.z).angle_to(dc)) < 4.0 and fmod(t, 0.3) < 0.15
	if t < hold_fire:
		p.mv = Vector2.ZERO
		return false
	var tgt = aim_target
	if tgt:
		var d: float = tgt.global_position.distance_to(p.global_position)
		p.want_aim = d > 6.0
		p.mv = Vector2(sin(t * 1.3) * 0.8, 0.0)
		if p.hp < 45.0 and not p.level.god:
			p.mv = Vector2(sin(t * 1.3) * 0.6, -0.9)      # hurt: back off while firing, let the regen kick in
		var cam: Camera3D = p.cam
		var to: Vector3 = (tgt.chest() + Vector3(0, 0.12, 0) - cam.global_position).normalized()
		var err = rad_to_deg((-cam.global_transform.basis.z).angle_to(to))
		# fire only when the crosshair is on the body (allowed error shrinks with range); FAL fires in short bursts
		var ok = err < clamp(atan2(0.35, d) * 57.3, 0.7, 4.0)
		if p.gun().id == "fn_fal" and d > 15.0 and fmod(t, 0.7) > 0.45:
			ok = false
		return ok
	p.want_aim = false
	var goal: Vector3 = p.level.extract if p.level.phase >= 4 else Vector3(-1.0, 0, -30.0)
	var SH = p.level.world.strong if p.level.get("world") and p.level.world else null
	var MS = p.level.world.missions if p.level.get("world") and p.level.world else null
	var mg = MS.bot_goal() if MS else null
	if mg != null:      # t108u: an active courier stop - its crew first, then the package
		goal = mg
	elif SH:      # 1B --demo=stronghold: push to the nearest held stronghold's duffel (fight whatever shows up on the way)
		if SH.near_id != "" and not SH.cleared(SH.near_id):
			var sd = SH.by_id[SH.near_id].stash
			goal = Vector3(sd[0], 0, sd[1])
		else:
			goal = p.global_position
	var to2: Vector3 = goal - p.global_position
	to2.y = 0
	if to2.length() > 1.0:
		var ty = atan2(-to2.x, -to2.z)
		p.yaw = lerp_angle(p.yaw, ty, 0.05)
		p.pitch = lerpf(p.pitch, -0.08, 0.05)
		p.mv = Vector2(0, 1)
		if MS and MS.pcur != "" and MS.lt_run: p.want_sprint = true      # t109u: run the lieutenant down
	if p.gun().ammo < int(p.gun().d.mag) / 2 and not p.actor.reloading():
		p.press_reload()
	# low on everything: detour to the nearest ammo pickup
	var tot = 0
	for g in p.guns: tot += g.ammo + g.reserve
	if tot < 60 and p.level.pickups.size() > 0:
		var best = null; var bd = 1e9
		for pk in p.level.pickups:
			var dd = (pk[1] as Vector3).distance_to(p.global_position)
			if dd < bd: bd = dd; best = pk[1]
		if best != null and bd < 25.0:
			var to3: Vector3 = best - p.global_position
			p.yaw = lerp_angle(p.yaw, atan2(-to3.x, -to3.z), 0.08)
			p.mv = Vector2(0, 1)
	return false

# ------------------------------------------------------------------ AF-5 raid route
var ri := 0
var r_wait := 0.0
var r_clear := 0.0
var r_acted := false
var fin_t := 0.0
var r_stuck := 0.0
var hunt_wp := Vector3.ZERO
var r_last := Vector3.ZERO
var r_nofire := 0.0
var r_best := 1e9
var r_best_t := 0.0

func _walk(p, to: Vector3, dt: float) -> void:
	var d: Vector3 = to - p.global_position
	d.y = 0
	if d.length() < 0.05:
		p.mv = Vector2.ZERO
		return
	p.yaw = lerp_angle(p.yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
	p.pitch = lerpf(p.pitch, -0.06, 1.0 - exp(-dt * 4.0))
	p.mv = Vector2(0, 1.0 if d.length() > 1.2 else 0.6)

func _raid(p, dt: float) -> bool:
	var R = p.level.raid
	if R == null or not is_instance_valid(R):
		p.mv = Vector2.ZERO; return false
	if R.inworld and R.result_sent and not p.level.finished:       # t130u: house done -> walk back out the front door onto the street
		var outp: Vector3 = R.G(Vector3(-1.6, 0, 4.2))
		var ns: Vector3 = R.nav_step(self, p.global_position, outp)
		_walk(p, ns, dt)
		return false
	if p.level.finished:
		p.mv = Vector2.ZERO
		fin_t += dt
		if fin_t > 3.5:
			done = true
		return false
	var pos: Vector3 = p.global_position
	if R.traps and R.phase >= 2 and R.traps.near_armed(pos, 1.5): R.use(pos)      # t109u: check every doorway
	var tgt = aim_target
	if p.hp < last_hp - 0.01 and p.hp < 52.0 and not p.level.god:
		retreat_t = 2.6
	last_hp = p.hp
	if retreat_t > 0.0 and R.phase >= 2:
		# hurt: fall back toward where we came from (previous waypoint), keep shooting only what is close, regen
		retreat_t -= dt
		p.want_aim = false
		var rt: Array = R.BOT_ROUTE
		var back: Vector3 = R.G(rt[max(ri - 1, 0)][0])
		if tgt and tgt.global_position.distance_to(pos) < 9.0:
			p.mv = Vector2(sin(t * 2.0) * 0.5, -1.0)
			var cam2: Camera3D = p.cam
			var to2: Vector3 = (tgt.chest() + Vector3(0, 0.12, 0) - cam2.global_position).normalized()
			return rad_to_deg((-cam2.global_transform.basis.z).angle_to(to2)) < 3.0
		_walk(p, R.nav_step(self, pos, back), dt)
		return false
	if tgt and tgt.global_position.distance_to(pos) < 24.0 and R.breach_stage != 1:
		var d: float = tgt.global_position.distance_to(pos)
		p.want_aim = d > 5.0
		p.mv = Vector2(sin(t * 1.7) * 0.5, 0.0)
		var cam: Camera3D = p.cam
		var to: Vector3 = (tgt.chest() + Vector3(0, 0.12, 0) - cam.global_position).normalized()
		var err = rad_to_deg((-cam.global_transform.basis.z).angle_to(to))
		r_clear = 0.0
		var ok = err < clamp(atan2(0.35, d) * 57.3, 0.9, 6.0)
		r_nofire = 0.0 if ok else r_nofire + dt
		if tgt.stun_t > 0.0 and ri < R.BOT_ROUTE.size():
			# flashbanged room: flow through the door while shooting (don't wait at the threshold)
			var sw: Vector3 = R.nav_step(self, pos, R.G(R.BOT_ROUTE[ri][0])) - pos
			sw.y = 0
			var f2: Vector3 = p._flat_fwd()
			var rg2 = Vector3(-f2.z, 0, f2.x)
			if sw.length() > 0.3:
				sw = sw.normalized()
				p.mv = Vector2(sw.dot(rg2), sw.dot(f2)) * 0.7
		if r_nofire > 2.0:
			# can't get a clean shot (corner / doorframe in the way): close in on it through the rooms
			var st: Vector3 = R.nav_step(self, pos, tgt.global_position) - pos
			st.y = 0
			var f: Vector3 = p._flat_fwd()
			var rgt = Vector3(-f.z, 0, f.x)
			if st.length() > 0.05:
				st = st.normalized()
				p.mv = Vector2(st.dot(rgt), st.dot(f)) * 0.8
		return ok
	if R.extracting and R.mtype == "defend" and R.job.remaining > 0:
		if R.room_of(R.LP(pos)) != R.LAY.stash_room:
			_walk(p, R.nav_step(self, pos, R.G(R.stash_pos)), dt)
		else: p.mv = Vector2.ZERO
		return false
	if R.extracting:
		var street: Vector3 = R.G(Vector3(-1.6, 0, 4.2))
		_walk(p, R.nav_step(self, pos, street), dt)
		var door = R.near_door(pos, 1.3)
		if door and not door.open: R.kick_door(door, pos)
		return false
	r_clear += dt
	p.want_aim = false
	if p.gun().ammo < int(p.gun().d.mag) / 2 and not p.actor.reloading() and r_clear > 0.2:
		p.press_reload()
	var route: Array = R.BOT_ROUTE
	if ri >= route.size():
		# route done: hunt whatever is left (HVT first)
		var best = null
		var bd = 1e9
		for n in R.guards:
			if n.dead: continue
			var dd: float = n.global_position.distance_to(pos) * (0.2 if n == R.hvt else 1.0)
			if dd < bd: bd = dd; best = n
		if best:
			hunt_wp = R.nav_step(self, pos, best.global_position)
			_walk(p, hunt_wp, dt)
			var dn = R.near_door(pos, 1.3)
			if dn and not dn.open: R.kick_door(dn, pos)
			# hunting: never stall against furniture - side-step like on the route
			r_stuck = r_stuck + dt if pos.distance_to(r_last) < 0.6 * dt else 0.0
			r_last = pos
			if r_stuck > 1.2:
				p.mv = Vector2(1.0 if fmod(t, 2.0) < 1.0 else -1.0, 0.3)
		elif not R.secured:
			var goal: Vector3 = R.G(R.job.target() if R.job else R.stash_pos)
			_walk(p, R.nav_step(self, pos, goal), dt)
			var door = R.near_door(pos, 1.3)
			if door and not door.open: R.kick_door(door, pos)
			if pos.distance_to(goal) < 2.0: R.use(pos)
		return false
	var w: Array = route[ri]
	var wp: Vector3 = R.G(w[0])
	var act: String = w[1]
	var hd = Vector2(wp.x - pos.x, wp.z - pos.z).length()
	if hd > 0.45 or abs(wp.y - pos.y) > 1.2:
		_walk(p, R.nav_step(self, pos, wp), dt)
		r_wait = 0.0
		# never stall on a closed door that is in the way
		r_stuck = r_stuck + dt if pos.distance_to(r_last) < 0.6 * dt else 0.0
		r_last = pos
		if r_stuck > 1.2:
			var dn = R.near_door(pos, 1.6)
			if dn and not dn.open: R.kick_door(dn, pos)
			p.mv = Vector2(1.0 if fmod(t, 2.0) < 1.0 else -1.0, 0.3)   # side-step off whatever is in the way
		# no progress toward the waypoint for 4 s: give up on it, the next one re-routes
		var wd = Vector2(wp.x - pos.x, wp.z - pos.z).length() + abs(wp.y - pos.y)
		if wd < r_best - 0.3:
			r_best = wd; r_best_t = 0.0
		else:
			r_best_t += dt
		if r_best_t > 4.0:
			ri += 1
			r_best = 1e9; r_best_t = 0.0
		return false
	p.mv = Vector2.ZERO
	if not r_acted:
		r_acted = true
		if act == "breach" or act == "secure":
			R.use(pos)
		elif act.begins_with("kick:"):
			var dd = R.door_by[act.substr(5)]
			if not dd.open:
				var c: Vector3 = R.door_center(dd) - pos
				p.yaw = atan2(-c.x, -c.z)
				p.press_melee()
	r_wait += dt
	if act.begins_with("kick:") and r_wait > 0.6:
		var dd2 = R.door_by[act.substr(5)]
		if not dd2.open: R.kick_door(dd2, pos)
	if r_wait >= float(w[2]) and r_clear > 0.35:
		r_best = 1e9; r_best_t = 0.0
		ri += 1
		r_acted = false
		r_wait = 0.0
	return false
