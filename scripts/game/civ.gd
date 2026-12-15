## AF-7 Phase 1D: one resident or Afflicted on the shared rig (driven by population.gd).
## Cheap on purpose: no CharacterBody sweep, no navmesh. Walkers move only along precomputed clear sidewalk runs
## (data/population.json); only an AGGRESSIVE Afflicted leaves the run, and only with a clear line to the player.
## Residents : WALK / CHAT / FLEE (gunfire) / COWER (gunfire close).
## Afflicted : DORMANT 28 / WANDERING 25 / DISORIENTED 20 / CURIOUS 12 / AGGRESSIVE 10 / FRIGHTENED 5 (design doc weights)
##             + VOCAL, AGITATED (transitional), RECOVERING (helped with G / liberated blocks).
extends Node3D
const ACTOR = preload("res://scripts/game/actor.gd")

enum S { WALK, CHAT, FLEE, COWER, DORMANT, WANDERING, DISORIENTED, CURIOUS, VOCAL, AGITATED, AGGRESSIVE, FRIGHTENED, RECOVERING, DEAD }
const NAMES := ["WALK", "CHAT", "FLEE", "COWER", "DORMANT", "WANDERING", "DISORIENTED", "CURIOUS", "VOCAL", "AGITATED", "AGGRESSIVE", "FRIGHTENED", "RECOVERING", "DEAD"]
const Y := 0.15
const HUNCH := {"spine": Vector3(22, 0, 0), "chest": Vector3(8, 0, 0), "neck": Vector3(-6, 0, 0), "head": Vector3(-14, 0, 0),
	"upperarm_L": Vector3(8, 0, 6), "upperarm_R": Vector3(8, 0, -6)}
const REACH := {"spine": Vector3(10, 0, 0), "upperarm_L": Vector3(-55, 0, 8), "upperarm_R": Vector3(-48, 0, -8), "forearm_L": Vector3(-25, 0, 0), "forearm_R": Vector3(-20, 0, 0)}
const FLAIL := {"spine": Vector3(-6, 0, 0), "upperarm_L": Vector3(-30, 0, 70), "upperarm_R": Vector3(-30, 0, -70), "forearm_L": Vector3(-60, 0, 0), "forearm_R": Vector3(-60, 0, 0)}
const COWERP := {"spine": Vector3(30, 0, 0), "neck": Vector3(10, 0, 0), "upperarm_L": Vector3(-70, 0, 30), "upperarm_R": Vector3(-70, 0, -30), "forearm_L": Vector3(-110, 0, 0), "forearm_R": Vector3(-110, 0, 0)}
const SITP := {"spine": Vector3(26, 0, 0), "neck": Vector3(-8, 0, 0), "head": Vector3(-18, 0, 0), "upperarm_L": Vector3(-25, 0, 10), "upperarm_R": Vector3(-25, 0, -10), "forearm_L": Vector3(-40, 0, 0), "forearm_R": Vector3(-40, 0, 0)}
const TALK := {"upperarm_R": Vector3(-30, 0, -15), "forearm_R": Vector3(-50, 0, 0)}

var P                    # population.gd
var L                    # level
var team := "civilian"   # player.gd reads .team / .is_dummy / .dead on a hit
var is_dummy := false
var kind := "resident"   # resident | afflicted
var model_name := ""
var block := ""
var actor
var hp := 60.0
var max_hp := 60.0
var dead := false
var state := S.WALK
var st_t := 0.0          # time left in the state
var run: Array = []
var ri := 0
var rdir := 1
var spd := 1.2
var yaw := 0.0
var vel := Vector3.ZERO
var threat := Vector3.ZERO
var atk_t := 0.0
var talk_t := 0.0
var clock := 0.0
var buddy = null
var lod_far := false
var line_t := 0.0
var bodyb: StaticBody3D
var y0 := Y
var hold := false        # --popshow lineup: stand still in a fixed pose facing the camera
var hold_pose := {}
# voice (voice.gd): one fixed voice per resident for its whole life
var voice := "voice_02"
var female := false
var vpitch := 1.0
var speaker := ""
var vplayer = null
var talk_cd := 0.0
var talking := 0.0
var met := false
# AI throttle (1B.2 style): far people think less often
var acc := 0.0
var skip := 0

func setup(pop, lv, model: String, k: String, blk: String, r: Array, i: int) -> void:
	P = pop; L = lv; kind = k; model_name = model; block = blk; run = r; ri = i
	team = "afflicted" if k == "afflicted" else "civilian"
	actor = ACTOR.new(); add_child(actor)
	actor.setup("assets/characters/%s.glb" % model)
	actor.lod = true; actor.lod_div = 2
	P.assign_voice(self)
	talk_cd = randf_range(2.0, 12.0)
	clock = randf() * 10.0
	position = _pt(ri)
	rdir = 1 if randf() < 0.5 else -1
	var nx := _pt(_nxt())
	yaw = atan2(nx.x - position.x, nx.z - position.z) if nx.distance_to(position) > 0.1 else randf() * TAU
	actor.rotation.y = yaw
	# solid body (player can't walk through people) + hit boxes for bullets / melee
	bodyb = StaticBody3D.new(); bodyb.collision_layer = 2; bodyb.collision_mask = 0
	var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.28; cap.height = 1.75
	cs.shape = cap; cs.position.y = 0.88; bodyb.add_child(cs); add_child(bodyb)
	_hitbox("body", 0.0); _hitbox("head", 0.15)
	if kind == "resident":
		hp = 60.0; spd = randf_range(1.05, 1.45); state = S.WALK; st_t = randf_range(6, 20)
	else:
		hp = 80.0; spd = randf_range(0.55, 0.85)
	max_hp = hp

func _hitbox(part: String, r: float) -> void:
	var b := StaticBody3D.new(); b.collision_layer = 4; b.collision_mask = 0
	var c := CollisionShape3D.new()
	if r > 0.0:
		var s := SphereShape3D.new(); s.radius = r; c.shape = s; c.position.y = 1.62
	else:
		var cp := CapsuleShape3D.new(); cp.radius = 0.26; cp.height = 1.25; c.shape = cp; c.position.y = 0.85
	b.add_child(c); b.set_meta("npc", self); b.set_meta("part", part); add_child(b)

func _pt(i: int) -> Vector3:
	var q: Array = run[clampi(i, 0, run.size() - 1)]
	return Vector3(q[0], Y, q[1])

func _nxt() -> int:
	var n := run.size()
	var j := ri + rdir
	if j < 0 or j >= n:
		rdir = -rdir; j = clampi(ri + rdir, 0, n - 1)
	return j

func sname() -> String:
	return NAMES[state]

func go(s: int, t := -1.0) -> void:
	if state == S.DORMANT and s != S.DORMANT: _wake()
	state = s
	st_t = t if t > 0.0 else randf_range(5.0, 14.0)
	actor.crouch_target = 0.0
	if s == S.DORMANT: _sleep()
	if s == S.RECOVERING: actor.crouch_target = 0.85
	if s == S.COWER: actor.crouch_target = 1.0

func _sleep() -> void:          # curled up on the sidewalk (reuses the fall pose, then frozen = free)
	actor.die(randi() % 2)
	actor.death_t = 0.9

func _wake() -> void:
	actor.dead = false; actor.frozen = false
	actor.model.rotation.x = 0.0; actor.model.position.y = 0.0

func aware() -> bool:
	return state == S.AGGRESSIVE or state == S.AGITATED

func facing() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func chest() -> Vector3:
	return global_position + Vector3(0, 1.3, 0)

# ------------------------------------------------------------------ damage / reactions
func take_damage(dmg: float, dir: Vector3, head: bool, from, melee := false, _quiet := false) -> bool:
	if dead: return false
	if melee and kind == "afflicted" and dmg < 500.0:      # shove: nonlethal, knocks the fight out of them
		threat = global_position - dir * 2.0
		go(S.FRIGHTENED, 5.0)
		actor.hit(actor.global_transform.basis.inverse() * dir, 1.4)
		P.on_shove(self)
		return false
	hp -= dmg
	actor.hit(actor.global_transform.basis.inverse() * dir, 1.2)
	if hp <= 0.0:
		_die(dir, head)
		return true
	if kind == "resident": threat = from.global_position if from else global_position - dir; go(S.FLEE, 8.0)
	else: threat = from.global_position if from else global_position - dir; go(S.FRIGHTENED, 6.0)
	return false

func _die(dir: Vector3, head: bool) -> void:
	if state == S.DORMANT: _wake()
	dead = true; state = S.DEAD
	actor.die(1 if dir.dot(facing()) < 0.0 or head else 0)
	for c in get_children():
		if c is StaticBody3D: (c.get_child(0) as CollisionShape3D).disabled = true
	P.on_dead(self)

func hear_shot(pos: Vector3) -> void:
	if dead: return
	var d := global_position.distance_to(pos)
	threat = pos
	if kind == "resident":
		var was := state
		if d < 9.0 and randf() < 0.5: go(S.COWER, randf_range(3.0, 5.0))
		elif state != S.FLEE: go(S.FLEE, randf_range(6.0, 10.0))
		if was != S.FLEE and was != S.COWER: P.talk(self, "combat", true)
	else:
		match state:
			S.RECOVERING, S.AGGRESSIVE: pass
			S.DORMANT: if d < 14.0: go(S.FRIGHTENED, 6.0)
			_: go(S.FRIGHTENED if randf() < 0.65 else S.AGITATED, randf_range(4.0, 7.0))

func help() -> bool:
	if dead or kind != "afflicted" or state == S.RECOVERING or state == S.AGGRESSIVE: return false
	go(S.RECOVERING, 1e6)
	return true

func _line(pool: String) -> void:
	if line_t > 0.0: return
	line_t = 9.0
	if kind == "resident": P.talk(self, pool)
	else: P.say(self, pool)

# ------------------------------------------------------------------ per frame (called by population.gd)
var tgt_pl = null           # t98u co-op: nearest living player (null = the local player)
func step(dt: float, pp: Vector3, cam: Vector3) -> void:
	if dead: return
	var cd := cam.distance_to(global_position)
	# throttle: near = every frame, 22-40 m every 2nd, past 40 m every 4th (dt accumulates, so speeds stay right)
	acc += dt; skip += 1
	var div := 1 if cd < 22.0 or aware() else (2 if cd < 40.0 else 4)
	if skip % div != 0 and not hold: return
	dt = acc; acc = 0.0
	clock += dt; st_t -= dt; line_t -= dt; atk_t -= dt; talk_cd -= dt; talking -= dt
	actor.lod = cd > 14.0
	actor.lod_div = 1 if cd <= 14.0 else (2 if cd <= 28.0 else (3 if cd <= 45.0 else 4))
	actor.visible = cd < 64.0
	var dp := Vector2(pp.x - position.x, pp.z - position.z).length()
	if kind == "resident" and not hold: _voice_triggers(dt, dp)
	if hold:
		if state == S.DORMANT: return
		var fc := atan2(cam.x - position.x, cam.z - position.z)
		if state == S.FRIGHTENED: fc += PI * 0.75
		_move(dt, Vector3.ZERO, 0.0, fc, hold_pose)
		return
	var wish := Vector3.ZERO
	var s := 0.0
	var face := yaw
	var pose := {}
	match state:
		S.WALK:
			wish = _follow(); s = spd
			if st_t <= 0.0: _resident_pick()
		S.CHAT:
			if buddy and is_instance_valid(buddy) and not buddy.dead:
				var to: Vector3 = buddy.position - position; face = atan2(to.x, to.z)
			pose = TALK if talking > 0.0 and fmod(clock, 1.6) < 1.0 else {}
			if dp < 12.0: P.start_convo(self, buddy)
			if st_t <= 0.0 and not P.in_convo(self): go(S.WALK); buddy = null
		S.FLEE:
			wish = _follow(true); s = 4.2
			if st_t <= 0.0: go(S.WALK)
		S.COWER:
			pose = COWERP
			if st_t <= 0.0: go(S.FLEE, 6.0)
		S.DORMANT:
			if dp < 1.6 and randf() < dt * 0.5: go(S.AGITATED, 3.0); _line("afl_wake")
			elif st_t <= 0.0:
				if randf() < 0.35: _afl_pick(dp)
				else: st_t = randf_range(8.0, 20.0)
			return
		S.WANDERING:
			wish = _follow(); s = spd * (0.5 if fmod(clock, 7.0) < 2.0 else 1.0); pose = HUNCH
			if st_t <= 0.0: _afl_pick(dp)
		S.DISORIENTED:
			pose = HUNCH.duplicate()
			pose["chest"] = Vector3(8, 0, sin(clock * 1.3) * 12.0); pose["head"] = Vector3(-10, sin(clock * 0.7) * 25.0, 0)
			face = yaw + sin(clock * 0.4) * 0.8 * dt * 10.0
			if fmod(clock, 6.0) < 1.5: wish = _follow(); s = 0.4
			if st_t <= 0.0: _afl_pick(dp)
		S.CURIOUS:
			pose = REACH
			if dp < 16.0:
				if dp > 2.6: wish = _toward_player(pp); s = spd
				else: face = atan2(pp.x - position.x, pp.z - position.z)
				if dp < 6.0: _line("afl_curious")
			if st_t <= 0.0 or dp > 22.0: _afl_pick(dp)
		S.VOCAL:
			pose = FLAIL if fmod(clock, 2.0) < 0.6 else HUNCH
			if dp < 12.0: face = atan2(pp.x - position.x, pp.z - position.z); _line("afl_vocal")
			if st_t <= 0.0: _afl_pick(dp)
		S.AGITATED:
			pose = FLAIL; face = atan2(pp.x - position.x, pp.z - position.z)
			if dp < 10.0: _line("afl_agitated")
			if st_t <= 0.0:
				if dp < 7.0 and randf() < 0.5: go(S.AGGRESSIVE, 14.0); _line("afl_attack")
				else: _afl_pick(dp)
		S.AGGRESSIVE:
			pose = REACH
			if dp > 1.25: wish = _chase(pp); s = 3.3
			else:
				face = atan2(pp.x - position.x, pp.z - position.z)
				if atk_t <= 0.0:
					atk_t = 1.4
					pose = FLAIL
					(tgt_pl if tgt_pl != null and is_instance_valid(tgt_pl) else L.player).take_damage(8.0, global_position)
					P.attacks += 1
			if st_t <= 0.0 or dp > 26.0: go(S.WANDERING)
		S.FRIGHTENED:
			wish = _follow(true); s = 3.4; pose = COWERP if fmod(clock, 1.0) < 0.3 else {}
			if st_t <= 0.0: go(S.WANDERING)
		S.RECOVERING:
			pose = SITP
	_move(dt, wish, s, face, pose)

func _move(dt: float, wish: Vector3, s: float, face: float, pose: Dictionary) -> void:
	var tv := wish * s
	vel = vel.move_toward(tv, 9.0 * dt)
	position += vel * dt
	position.y = y0
	if vel.length() > 0.3: face = atan2(vel.x, vel.z)
	var prev := yaw
	yaw = lerp_angle(yaw, face, 1.0 - exp(-dt * 6.0))
	actor.turn_rate = wrapf(yaw - prev, -PI, PI) / max(dt, 0.001)
	actor.rotation.y = yaw
	actor.vel_local = actor.global_transform.basis.inverse() * vel
	actor.grounded = true
	actor.civ_pose = pose

## along the sidewalk run; away=true walks the direction that increases distance to the threat
func _follow(away := false) -> Vector3:
	if run.size() < 2: return Vector3.ZERO
	var tgt := _pt(ri)
	if Vector2(tgt.x - position.x, tgt.z - position.z).length() < 0.6:
		if away:
			var a := _pt(clampi(ri + 1, 0, run.size() - 1)); var b := _pt(clampi(ri - 1, 0, run.size() - 1))
			rdir = 1 if a.distance_to(threat) >= b.distance_to(threat) else -1
		ri = _nxt(); tgt = _pt(ri)
	var d := tgt - position; d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.ZERO

func _toward_player(pp: Vector3) -> Vector3:
	var a := _pt(clampi(ri + 1, 0, run.size() - 1)); var b := _pt(clampi(ri - 1, 0, run.size() - 1))
	rdir = 1 if a.distance_to(pp) <= b.distance_to(pp) else -1
	if _pt(ri).distance_to(pp) > position.distance_to(pp) + 0.3 and Vector2(_pt(ri).x - position.x, _pt(ri).z - position.z).length() < 0.6:
		return Vector3.ZERO
	return _follow()

func _chase(pp: Vector3) -> Vector3:
	if fmod(clock, 0.3) < 0.05 or not has_meta("los"):
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.0, 0), pp + Vector3(0, 1.0, 0), 1)
		set_meta("los", get_world_3d().direct_space_state.intersect_ray(q).is_empty())
	if get_meta("los"):
		var d := pp - position; d.y = 0.0
		return d.normalized()
	return _toward_player(pp)

## context-triggered voice lines (population.gd picks the category; voice.gd plays it with a subtitle)
func _voice_triggers(dt: float, dp: float) -> void:
	if state == S.FLEE or state == S.COWER: return
	if dp < 3.2 and not met:
		talk_cd = 0.0
		if P.talk(self, P.greet_cat(self)) > 0.0:
			met = true
			talk_cd = randf_range(7.0, 11.0)
			var tp: Vector3 = L.player.global_position; yaw = lerp_angle(yaw, atan2(tp.x - position.x, tp.z - position.z), 0.7)
		return
	if talk_cd > 0.0 or state == S.CHAT or dp > 11.0: return
	if randf() < dt * 0.45 and P.afl_near(self, 9.0):
		P.talk(self, "afflicted"); return
	if randf() < dt * 0.12:
		P.talk(self, P.ambient_cat(self))

func _resident_pick() -> void:
	buddy = P.buddy_for(self)
	if buddy:
		go(S.CHAT, randf_range(5.0, 9.0))
		buddy.buddy = self; buddy.go(S.CHAT, st_t)
	else:
		if randf() < 0.3: rdir = -rdir
		go(S.WALK, randf_range(8.0, 20.0))

func _afl_pick(dp: float) -> void:
	go(P.afl_state(dp, block))
