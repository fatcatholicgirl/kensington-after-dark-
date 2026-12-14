## Procedural, layered animation for the shared 17-bone UTE rig (rest pose = identity, faces +Z, left = +X).
## Layers (all blended every frame, no canned clips):
##   locomotion  : stance/duty-cycle leg model driven by real ground speed -> feet stay planted (no sliding),
##                 8-way strafing via the body-local move direction, walk/jog/sprint by speed, crouch walk,
##                 turn-in-place stepping, airborne tuck, slide, vault tuck; footstep signal at foot contact
##   upper body  : low-ready <-> shouldered blend, aim pitch offset (spine/chest/neck/head share it, weapon
##                 pivots at the shoulder), sprint port-arms, blind-fire over/side, cover lean
##   additive    : recoil kick (spring), hit flinch, idle breathing/sway
##   actions     : reload (tactical / empty, per-weapon timing, real mag drop + charge/slide parts),
##                 weapon switch, melee jab, death (2 variants)
##   hands       : 2-bone IK of both arms onto the weapon every frame (per-gun hand offsets)
extends "res://scripts/char_rig.gd"
const PROF = preload("res://scripts/game/prof.gd")

signal footstep(side: int)
signal anim_event(ev: String)

const DB = preload("res://scripts/game/weapons_db.gd")

const UPPER := {"spine": Vector3(5, -8, 0), "chest": Vector3(3, -10, 0), "neck": Vector3(3, 8, 0), "head": Vector3(3, 9, 0)}
const UPPER_PISTOL := {"spine": Vector3(5, -2, 0), "chest": Vector3(3, -3, 0), "neck": Vector3(2, 3, 0), "head": Vector3(3, 2, 0)}
const STANCE := {"thigh_L": Vector3(-8, 0, 4), "shin_L": Vector3(12, 0, 0), "foot_L": Vector3(-4, 0, 0),
	"thigh_R": Vector3(6, -10, -5), "shin_R": Vector3(10, 0, 0), "foot_R": Vector3(-14, 0, 0)}
const KNEEL := {"spine": Vector3(16, 0, 0), "chest": Vector3(4, 0, 0), "neck": Vector3(-12, 0, 0), "head": Vector3(-8, 0, 0),
	"thigh_L": Vector3(-85, 0, 6), "shin_L": Vector3(110, 0, 0), "foot_L": Vector3(-25, 0, 0),
	"thigh_R": Vector3(-20, 0, -8), "shin_R": Vector3(105, 0, 0), "foot_R": Vector3(0, 0, 0)}
const CROUCH_WALK := {"spine": Vector3(14, 0, 0), "chest": Vector3(4, 0, 0), "neck": Vector3(-10, 0, 0), "head": Vector3(-8, 0, 0),
	"thigh_L": Vector3(-50, 0, 7), "shin_L": Vector3(85, 0, 0), "foot_L": Vector3(-35, 0, 0),
	"thigh_R": Vector3(-50, 0, -7), "shin_R": Vector3(85, 0, 0), "foot_R": Vector3(-35, 0, 0)}
const SLIDE := {"spine": Vector3(-14, 0, 0), "chest": Vector3(-4, 0, 0), "neck": Vector3(14, 0, 0), "head": Vector3(8, 0, 0),
	"thigh_L": Vector3(-78, 0, 4), "shin_L": Vector3(8, 0, 0), "foot_L": Vector3(-10, 0, 0),
	"thigh_R": Vector3(-25, 0, -10), "shin_R": Vector3(115, 0, 0), "foot_R": Vector3(10, 0, 0)}
const AIR := {"thigh_L": Vector3(-38, 0, 4), "shin_L": Vector3(55, 0, 0), "thigh_R": Vector3(-12, 0, -4), "shin_R": Vector3(70, 0, 0)}
const TUCK := {"thigh_L": Vector3(-95, 0, 10), "shin_L": Vector3(120, 0, 0), "thigh_R": Vector3(-80, 0, -10), "shin_R": Vector3(115, 0, 0),
	"spine": Vector3(25, 0, 0)}

# ---- inputs (set by the controller every frame)
var vel_local := Vector3.ZERO
var grounded := true
var crouch_target := 0.0
var raise_target := 0.0
var sprint_target := 0.0
var slide_target := 0.0
var aim_pitch := 0.0
var turn_rate := 0.0
var blind := 0               # 0 none, 1 over, 2 side
var lean := 0.0              # -1 right .. +1 left (cover peeks)
var vault_hand := Vector3.ZERO
var raise_speed := 14.0

# ---- state
var gun = null
var wd: Dictionary = {}
var kind := "rifle"
var magm := Vector3(0, -0.1, 0.07)
var crouch := 0.0
var raise := 0.0
var sprint := 0.0
var slide := 0.0
var air := 0.0
var phase := 0.0
var gait_amp := 0.0
var turn_step := 0.0
var move_dir := Vector2(0, 1)
var bob := 0.0
var recoil := 0.0
var flinch := Vector3.ZERO
var reload_t := -1.0
var reload_len := 1.0
var reload_empty := false
var reload_fired := {}
var switch_t := -1.0
var switch_len := 0.34
var switch_fired := false
var throw_t := -1.0
var melee_t := -1.0
var melee_fired := false
var vault_t := -1.0
var vault_len := 0.5
var dead := false
var death_t := 0.0
var death_var := 0
var clock := 0.0
var last_contact := [true, true]
var frozen := false
var lod := false
var lod_tick := 0
var lod_div := 2
var lh_free := false
# FLUID (c9): spring state for every blended layer
var sv := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])   # spring velocities (index per layer)
var blind_o := 0.0           # eased blind-fire weights
var blind_s := 0.0
var recoil_v := 0.0
var sway := 0.0              # turn follow-through (rad/s, lagged)
var sway_v := 0.0
var vel_s := Vector3.ZERO    # lagged velocity -> gun/arms overlap on starts/stops
var spd_s := 0.0
var duty_s := 0.62
var hand_lag := 0.0
var tl_s := Vector3.ZERO
var tr_s := Vector3.ZERO
var hl_s := Quaternion.IDENTITY
var hr_s := Quaternion.IDENTITY
var _dt := 0.016

func _spr(n: int, x: float, target: float, w: float, dt: float, z := 1.0) -> float:
	var v: float = sv[n]
	v = (v + w * w * (target - x) * dt) / (1.0 + 2.0 * z * w * dt + w * w * dt * dt)   # implicit Euler: stable at any dt
	sv[n] = v
	return x + v * dt

func snap_up() -> void:
	# fire from low-ready: push the raise spring hard (eased, reaches ~0.9 in ~70 ms) instead of setting it
	sv[1] = max(sv[1], (1.0 - raise) * 22.0)

func _ease_pulse(u: float) -> float:
	# 0 -> 1 -> 0 with zero velocity at both ends (switch / melee / vault arcs)
	u = clamp(u, 0.0, 1.0)
	return 0.5 - 0.5 * cos(TAU * u)

func equip(w) -> void:
	# the previous gun has already been stow()ed onto a bone; only detach it if it is still in the hands
	if gun and gun != w and gun.get_parent() == skel:
		skel.remove_child(gun)
	# the new gun may be sitting in a back/hip BoneAttachment: take it out (and drop the empty attachment)
	var par = w.get_parent()
	if par:
		par.remove_child(w)
		if par is BoneAttachment3D and par.get_child_count() == 0:
			par.queue_free()
	gun = w
	wd = w.d
	kind = wd.kind
	skel.add_child(w)
	w.transform = Transform3D.IDENTITY
	grip_l = w.grip_l()
	var m = AS.find_node(w.model, "mag")
	magm = (m as Node3D).position if m else Vector3(0, -0.1, 0.07)
	weapon = w

func stow(w, where: String) -> void:
	if w.get_parent():
		w.get_parent().remove_child(w)
	var xf = Transform3D.IDENTITY
	var bone = "chest"
	if where == "back":
		var b = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5).rotated(Vector3(0, 0, 1), deg_to_rad(-58))
		xf = Transform3D(b, Vector3(0.02, 0.02, -0.19))
	elif where == "back2":   # SMG slung muzzle-down across the lower back, opposite diagonal
		var b2 = Basis.IDENTITY.rotated(Vector3.UP, -PI * 0.5).rotated(Vector3(0, 0, 1), deg_to_rad(-62))
		xf = Transform3D(b2, Vector3(0.0, -0.16, -0.2))
	else:
		bone = "thigh_R"
		xf = Transform3D(Basis.from_euler(Vector3(deg_to_rad(95), 0, 0)), Vector3(-0.14, -0.1, 0.0))
	attach(w, bone, xf)
	w.part_offset("mag", Vector3.ZERO, true)

# ------------------------------------------------------------------ actions
func start_reload(empty: bool) -> void:
	reload_empty = empty
	reload_len = float(wd.reload_empty if empty else wd.reload)
	reload_t = 0.0
	reload_fired = {}

func cancel_reload() -> void:
	if reload_t >= 0.0:
		reload_t = -1.0
		if gun:
			gun.part_offset("mag", Vector3.ZERO, true)
			gun.part_offset("charge", Vector3.ZERO, true)
			gun.part_offset("slide", Vector3.ZERO, true)

func reloading() -> bool:
	return reload_t >= 0.0

func start_switch() -> void:
	cancel_reload()
	switch_t = 0.0
	switch_fired = false

func start_melee() -> void:
	melee_t = 0.0
	melee_fired = false

func start_vault(dur: float) -> void:
	vault_len = dur
	vault_t = 0.0

func kick(amount: float) -> void:
	# impulse into an under-damped spring: eased kick-back, small overshoot on the return (follow-through)
	if recoil < 1.6:
		recoil_v += amount * 34.0 * 2.2

func hit(dir_local: Vector3, strength := 1.0) -> void:
	flinch += Vector3(-dir_local.z * 10.0 - 4.0, dir_local.x * 12.0, -dir_local.x * 8.0) * strength

func die(variant: int) -> void:
	dead = true
	death_var = variant
	death_t = 0.0
	throw_t = -1.0
	cancel_reload()

# ------------------------------------------------------------------ helpers
static func _leg(u: float, duty: float) -> Vector2:
	u = fposmod(u, 1.0)
	if u < duty:
		return Vector2(1.0 - 2.0 * u / duty, 0.0)
	var w = (u - duty) / (1.0 - duty)
	return Vector2(-1.0 + 2.0 * smoothstep(0.0, 1.0, w), sin(PI * w))

static func _acc(P: Dictionary, b: String, v: Vector3) -> void:
	P[b] = P.get(b, Vector3.ZERO) + v

static func _accd(P: Dictionary, d: Dictionary, w: float) -> void:
	if w <= 0.0001:
		return
	for b in d:
		P[b] = P.get(b, Vector3.ZERO) + d[b] * w

static func _env(u: float, a: float, b: float) -> float:
	return smoothstep(a, b, u)

func _hold(n: String) -> Array:
	return DB.HOLD[kind][n]

# ------------------------------------------------------------------ main update
func _process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_process_x(dt)
	PROF.add("actor", _pt0)

func _process_x(dt: float) -> void:
	if not skel or frozen:
		return
	if lod and lod_div > 1:
		lod_tick += 1
		if lod_tick % lod_div != 0:
			return
		dt *= float(lod_div)
	clock += dt
	if dead:
		_death(dt)
		return
	_dt = dt
	crouch = clamp(_spr(0, crouch, crouch_target, 13.0, dt), -0.05, 1.05)
	raise = _spr(1, raise, raise_target, raise_speed * 1.6, dt)
	if raise > 1.0 or raise < 0.0:
		raise = clamp(raise, 0.0, 1.0); sv[1] = 0.0
	# Bring the arms out of the sprint pose as the player raises them to aim.
	var sprint_rate := 30.0 if sprint_target == 0.0 and raise_target > 0.5 else 10.0
	sprint = clamp(_spr(2, sprint, sprint_target, sprint_rate, dt), 0.0, 1.0)
	slide = clamp(_spr(3, slide, slide_target, 14.0, dt), 0.0, 1.0)
	air = clamp(_spr(4, air, 0.0 if grounded else 1.0, 11.0, dt), 0.0, 1.0)
	blind_o = clamp(_spr(5, blind_o, 1.0 if blind == 1 else 0.0, 18.0, dt), 0.0, 1.0)
	blind_s = clamp(_spr(6, blind_s, 1.0 if blind == 2 else 0.0, 18.0, dt), 0.0, 1.0)
	recoil_v = (recoil_v - 34.0 * 34.0 * recoil * dt) / (1.0 + 2.0 * 0.62 * 34.0 * dt + 34.0 * 34.0 * dt * dt)
	recoil = recoil + recoil_v * dt
	var sw = Vector2(_spr(7, sway, clamp(turn_rate, -8.0, 8.0), 11.0, dt), 0)
	sway = sw.x
	vel_s = vel_s.lerp(vel_local, 1.0 - exp(-dt * 7.0))
	hand_lag = move_toward(hand_lag, 0.0, dt * 3.5)
	flinch *= exp(-dt * 9.0)
	var P = {}
	# ---- locomotion
	_locomotion(P, dt)
	# ---- upper body
	var up_w = 1.0 - slide * 0.5
	if gun:
		_accd(P, UPPER_PISTOL if kind == "pistol" else UPPER, up_w * (1.0 - sprint * 0.6))
	else:     # 1D residents / Afflicted: unarmed arm swing + an additive body-language pose (civ.gd)
		var asw: float = sin(phase * TAU) * (18.0 + 22.0 * sprint) * gait_amp
		_acc(P, "upperarm_L", Vector3(asw, 0, 0)); _acc(P, "upperarm_R", Vector3(-asw, 0, 0))
		_acc(P, "forearm_L", Vector3(-10.0 - 30.0 * sprint, 0, 0)); _acc(P, "forearm_R", Vector3(-10.0 - 30.0 * sprint, 0, 0))
		if not civ_pose.is_empty(): _accd(P, civ_pose, 1.0)
	var pitch_deg = rad_to_deg(aim_pitch) * (0.35 + 0.65 * raise) * (1.0 - sprint)
	_acc(P, "spine", Vector3(-pitch_deg * 0.22 + sprint * 12.0 + clamp(vel_local.length(), 0.0, 5.0) * 1.2 * (1.0 - crouch), 0, 0))
	_acc(P, "chest", Vector3(-pitch_deg * 0.22 - recoil * 5.0, 0, lean * 8.0))
	_acc(P, "neck", Vector3(-pitch_deg * 0.2, 0, 0))
	_acc(P, "head", Vector3(-pitch_deg * 0.25, 0, -lean * 6.0))
	_acc(P, "spine", Vector3(0, 0, lean * 10.0) + flinch * 0.6)
	_acc(P, "chest", flinch * 0.4 + Vector3(sin(clock * 1.7) * 1.0 * (1.0 - gait_amp), 0, 0))
	# overlap: the upper body trails body turns and speed changes a little, then settles
	_acc(P, "spine", Vector3(0, -sway * 1.6, 0))
	_acc(P, "chest", Vector3(clamp((vel_s - vel_local).z, -3.0, 3.0) * 1.8, -sway * 1.2, 0))
	_acc(P, "head", Vector3(0, sway * 1.4, 0))
	if melee_t >= 0.0:
		var mk = _ease_pulse(melee_t / 0.42)
		_acc(P, "chest", Vector3(6.0 * mk, -18.0 * mk, 0))
	if vault_t >= 0.0:
		_accd(P, TUCK, _ease_pulse(vault_t / vault_len))
	# ---- apply
	for b in bones:
		skel.set_bone_pose_rotation(bones[b], Quaternion.IDENTITY)
	for b in P:
		_rot(b, P[b])
	var drop = lerpf(0.03, lerpf(0.42, 0.34, gait_amp), crouch)
	drop = lerpf(drop, 0.62, slide)
	if vault_t >= 0.0:
		drop -= 0.25 * _ease_pulse(vault_t / vault_len)
	if bones.has("hips"):
		var rest = skel.get_bone_rest(bones["hips"]).origin
		skel.set_bone_pose_position(bones["hips"], rest - Vector3(0, drop - bob, 0) + Vector3(lean * 0.12, 0, 0))
	_actions(dt)
	_weapon_and_hands()

var hip_twist := 0.0
var civ_pose := {}          # 1D: additive bone pose (degrees) for unarmed civilians / Afflicted

func _locomotion(P: Dictionary, dt: float) -> void:
	var v = Vector2(vel_local.x, vel_local.z)
	var spd = v.length()
	gait_amp = _spr(8, gait_amp, clamp(spd / 1.1, 0.0, 1.0) * (1.0 - air) * (1.0 - slide), 12.0, dt)
	gait_amp = clamp(gait_amp, 0.0, 1.0)
	spd_s = lerpf(spd_s, spd, 1.0 - exp(-dt * 6.0))   # gait style (duty, swing height) follows speed smoothly
	if spd > 0.15:
		var nd = v / spd
		var ang = move_dir.angle_to(nd)
		move_dir = move_dir.rotated(ang * min(1.0, dt * 14.0))
	var stance_w = (1.0 - gait_amp) * (1.0 - air) * (1.0 - slide)
	_accd(P, STANCE, stance_w * (1.0 - crouch))
	_accd(P, KNEEL, crouch * (1.0 - gait_amp) * (1.0 - slide))
	_accd(P, CROUCH_WALK, crouch * gait_amp * (1.0 - slide))
	_accd(P, SLIDE, slide)
	_accd(P, AIR, air * (1.0 - slide))
	var stride: float = lerpf(1.0, 0.8, crouch) * (0.85 + 0.38 * spd)
	duty_s = lerpf(duty_s, lerpf(0.62, 0.38, clamp((spd_s - 4.0) / 2.5, 0.0, 1.0)), 1.0 - exp(-dt * 5.0))
	var duty: float = duty_s
	var stepping = 1.0 if (spd < 0.3 and abs(turn_rate) > 1.3 and grounded) else 0.0
	turn_step = move_toward(turn_step, stepping, dt * 6.0)
	if spd > 0.05:
		phase += spd * dt / stride
	elif turn_step > 0.01:
		phase += dt * 1.9 * turn_step
	var a = duty * stride * 0.5
	var L = lerpf(0.86, 0.62, crouch)
	# strafing: twist the pelvis toward the travel direction (legs run "forward" in the hip frame) and
	# counter-twist the spine so the torso/gun keep facing the aim -> no splayed scissor-legs when strafe-firing
	var md = move_dir
	var back = md.y < -0.2
	var tw = atan2(md.x, md.y) if not back else atan2(-md.x, -md.y)
	tw = clamp(tw, deg_to_rad(-58.0), deg_to_rad(58.0)) * gait_amp * (1.0 - slide)
	hip_twist = lerp_angle(hip_twist, tw, 1.0 - exp(-dt * 10.0))
	var twd = rad_to_deg(hip_twist)
	_acc(P, "hips", Vector3(0, twd, 0))
	_acc(P, "spine", Vector3(0, -twd * 0.6, 0))
	_acc(P, "chest", Vector3(0, -twd * 0.4, 0))
	var mdh = md.rotated(hip_twist)   # travel direction expressed in the twisted hip frame
	var sp6: float = clamp(spd_s / 6.0, 0.0, 1.0)
	for side in 2:
		var u = phase + (0.5 if side == 1 else 0.0)
		var c = _leg(u, duty)
		var contact = fposmod(u, 1.0) < duty
		if contact and not last_contact[side] and grounded and (gait_amp > 0.35 or turn_step > 0.5):
			footstep.emit(side)
		last_contact[side] = contact
		var amp = gait_amp
		var off = mdh * (c.x * a)
		off.x *= 0.5   # residual sideways swing stays narrow
		var sfx = "_L" if side == 0 else "_R"
		var tx = -rad_to_deg(atan2(off.y, L)) * amp - c.y * amp * lerpf(18.0, 34.0, sp6) - c.y * turn_step * 14.0
		var tz = rad_to_deg(atan2(off.x, L)) * amp
		var sx = c.y * amp * lerpf(42.0, 80.0, sp6) + c.y * turn_step * 30.0
		_acc(P, "thigh" + sfx, Vector3(tx, 0, tz))
		_acc(P, "shin" + sfx, Vector3(sx, 0, 0))
		_acc(P, "foot" + sfx, Vector3(-sx * 0.35 + c.x * 8.0 * amp, 0, 0))
	bob = 0.022 * gait_amp * cos(phase * TAU * 2.0) * (0.6 + sp6)
	_acc(P, "spine", Vector3(0, sin(phase * TAU) * 5.0 * gait_amp * (1.0 - raise * 0.7), 0))
	_acc(P, "hips", Vector3(0, -sin(phase * TAU) * 6.0 * gait_amp, 0))

func _actions(dt: float) -> void:
	if throw_t >= 0.0:
		var before := throw_t
		throw_t += dt
		if before < 0.24 and throw_t >= 0.24: anim_event.emit("release_frag")
		if throw_t >= 0.52: throw_t = -1.0
	if reload_t >= 0.0:
		reload_t += dt
		var u = reload_t / reload_len
		var ev: Array = _reload_events()
		for e in ev:
			if u >= e[0] and not reload_fired.has(e[1]):
				reload_fired[e[1]] = true
				anim_event.emit(e[1])
		_reload_parts(u)
		if u >= 1.0:
			reload_t = -1.0
			anim_event.emit("reload_done")
	if switch_t >= 0.0:
		switch_t += dt
		if switch_t >= switch_len * 0.42 and not switch_fired:
			switch_fired = true
			hand_lag = 1.0          # hands glide onto the new gun's grips instead of snapping
			anim_event.emit("swap")
		if switch_t >= switch_len:
			switch_t = -1.0
			anim_event.emit("switch_done")
	if melee_t >= 0.0:
		melee_t += dt
		if melee_t >= 0.14 and not melee_fired:
			melee_fired = true
			anim_event.emit("melee_hit")
		if melee_t >= 0.5:
			melee_t = -1.0
	if vault_t >= 0.0:
		vault_t += dt
		if vault_t >= vault_len:
			vault_t = -1.0

func _reload_events() -> Array:
	if kind == "pistol":
		return [[0.06, "mag_out"], [0.58, "mag_in"], [0.8, "charge"]] if reload_empty else [[0.06, "mag_out"], [0.7, "mag_in"]]
	return [[0.17, "mag_out"], [0.6, "mag_in"], [0.8, "charge"]] if reload_empty else [[0.22, "mag_out"], [0.76, "mag_in"]]

func _magdir() -> Vector3:
	return Vector3(0, -1, -0.35).normalized() if kind == "pistol" else Vector3(0, -1, 0.12).normalized()

func _reload_parts(u: float) -> void:
	if not gun:
		return
	var md = _magdir()
	var e = reload_empty
	if kind == "pistol":
		var t_in = 0.58 if e else 0.7
		if u < 0.06:
			gun.part_offset("mag", md * 0.03 * (u / 0.06), true)
		elif u < 0.30:
			gun.part_offset("mag", Vector3.ZERO, false)
		elif u < t_in:
			gun.part_offset("mag", md * lerpf(0.09, 0.0, smoothstep(0.42 if e else 0.5, t_in, u)), true)
		else:
			gun.part_offset("mag", Vector3.ZERO, true)
		var sb = 0.0
		if e:
			sb = 0.032 if u < 0.8 else 0.0   # slide locked back when empty, racked at 0.8
			if u > 0.72 and u < 0.8:
				sb = 0.032 + 0.01 * sin(PI * (u - 0.72) / 0.08)
		gun.part_offset("slide", Vector3(0, 0, -sb), true)
		return
	var t_out = 0.17 if e else 0.22
	var t_show = 0.40 if e else 0.50
	var t_in2 = 0.6 if e else 0.76
	var t_grab = 0.11 if e else 0.14
	if u < t_grab:
		gun.part_offset("mag", Vector3.ZERO, true)
	elif u < t_out:
		gun.part_offset("mag", md * 0.09 * smoothstep(t_grab, t_out, u), true)
	elif u < t_show:
		gun.part_offset("mag", Vector3.ZERO, false)
	elif u < t_in2:
		gun.part_offset("mag", md * lerpf(0.26, 0.0, smoothstep(t_show, t_in2, u)), true)
	else:
		gun.part_offset("mag", Vector3.ZERO, true)
	if e:
		var cb = 0.0
		if u > 0.7 and u < 0.8:
			cb = 0.085 * smoothstep(0.7, 0.78, u)
		gun.part_offset("charge", Vector3(0, 0, -cb), true)

func _lh_reload_target(W: Transform3D, hip: Vector3) -> Vector3:
	var u = reload_t / reload_len
	var md = _magdir()
	var e = reload_empty
	var belt = Vector3(0.17, 1.0, 0.1) + hip
	var grip = W * (grip_l + Vector3(wd.lh))
	var mag = W * (magm + md * 0.02)
	var magdown = W * (magm + md * 0.11)
	var wellb = W * (magm + md * 0.22)
	var well = W * magm
	var cpos = Vector3(0.035, 0.034, 0.13)
	if wd.charge == "hk":
		cpos = Vector3(0.03, 0.044, 0.30)
	elif wd.charge == "slide":
		cpos = Vector3(0.0, 0.05, -0.03)
	var ch = W * cpos
	var chb = W * (cpos + Vector3(0, 0, -0.09))
	var keys: Array
	if kind == "pistol":
		keys = [[0.0, grip], [0.08, grip], [0.3, belt], [0.38, belt], [0.5, wellb], [0.58, well], [0.66, grip], [0.72, ch], [0.79, chb], [0.86, grip], [1.0, grip]] if e \
			else [[0.0, grip], [0.08, grip], [0.33, belt], [0.42, belt], [0.6, wellb], [0.7, well], [0.86, grip], [1.0, grip]]
	elif e:
		keys = [[0.0, grip], [0.11, mag], [0.17, magdown], [0.32, belt], [0.40, belt], [0.52, wellb], [0.6, well], [0.7, ch], [0.78, chb], [0.82, ch], [0.92, grip], [1.0, grip]]
	else:
		keys = [[0.0, grip], [0.14, mag], [0.22, magdown], [0.42, belt], [0.5, belt], [0.66, wellb], [0.76, well], [0.9, grip], [1.0, grip]]
	# Catmull-Rom through the keys (C1 arcs: the hand flows through intermediate keys instead of stopping at each)
	for i in range(keys.size() - 1):
		if u <= keys[i + 1][0]:
			var s = clamp((u - keys[i][0]) / max(0.0001, keys[i + 1][0] - keys[i][0]), 0.0, 1.0)
			var p0: Vector3 = keys[max(i - 1, 0)][1]
			var p1: Vector3 = keys[i][1]
			var p2: Vector3 = keys[i + 1][1]
			var p3: Vector3 = keys[min(i + 2, keys.size() - 1)][1]
			if p1.is_equal_approx(p2):
				return p1
			if i == 0 or i == keys.size() - 2:
				s = smoothstep(0.0, 1.0, s)   # ease out of / into the grip
			return p1.cubic_interpolate(p2, p0, p3, s)
	return grip

func _xf_lerp(a: Array, b: Array, t: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector3).lerp(b[1], t)]

func _weapon_and_hands() -> void:
	if not gun:
		return
	var hip = skel.get_bone_global_pose(bones["hips"]).origin - _rest("hips")
	var low: Array = _hold("low")
	var aim: Array = _hold("aim")
	if kind == "rifle":
		aim = [aim[0] + Vector3(0, 0.09 - float(wd.sight_y), -0.345 - float(wd.butt)), aim[1]]
	var h = _xf_lerp(low, aim, smoothstep(0.0, 1.0, raise))
	h = _xf_lerp(h, _hold("sprint"), sprint)
	if blind_o > 0.001:
		h = _xf_lerp(h, _hold("blind_over"), smoothstep(0.0, 1.0, blind_o))
	if blind_s > 0.001:
		h = _xf_lerp(h, _hold("blind_side"), smoothstep(0.0, 1.0, blind_s))
	var o: Vector3 = h[0] + hip
	var e: Vector3 = h[1]
	# reload tilt / switch lower / melee jab
	if reload_t >= 0.0:
		var u = reload_t / reload_len
		var tk = smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.86, 1.0, u))
		e += Vector3(12, -8, 28 if kind == "rifle" else 15) * tk
		o += Vector3(0.03, -0.05, -0.03) * tk
	if switch_t >= 0.0:
		var sk = switch_t / switch_len
		var lk = _ease_pulse(sk)
		e += Vector3(55, 10, 0) * lk
		o += Vector3(0.02, -0.25, -0.05) * lk
	if melee_t >= 0.0:
		var mk = _ease_pulse(melee_t / 0.42)
		o += Vector3(0.05, 0.02, 0.3) * mk
		e += Vector3(-14, 18, 0) * mk
	# follow-through: the gun trails body turns and speed changes
	e += Vector3(0, -sway * 2.0, -sway * 1.2) * (1.0 - 0.6 * raise)
	o += Vector3(clamp((vel_s - vel_local).x, -3.0, 3.0) * 0.006, 0, clamp((vel_s - vel_local).z, -3.0, 3.0) * 0.006)
	var W = Transform3D(Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))), o)
	# aim pitch: pivot about the shoulder
	var pitch = aim_pitch * (0.35 + 0.65 * raise) * (1.0 - sprint) * (1.0 - 0.6 * blind_o)
	var piv = Vector3(-0.08, 1.45, 0.05) + hip
	W = Transform3D(Basis(Vector3.RIGHT, -pitch), piv) * Transform3D(Basis.IDENTITY, -piv) * W
	# recoil (gun-local: kick back + muzzle climb), idle sway
	W = W * Transform3D(Basis(Vector3.RIGHT, -recoil * 0.14), Vector3(0, 0.006, -0.055) * recoil)
	W.origin += Vector3(sin(clock * 1.3), sin(clock * 1.9), 0) * 0.003 * (1.0 - gait_amp)
	gun.transform = W
	# right hand on the grip
	var hr = W.basis * Basis.from_euler(Vector3(deg_to_rad(-12), 0, deg_to_rad(4)))
	var tr = W * Vector3(wd.rh) - hr * Vector3(0, -0.055, 0)
	if hand_lag > 0.0:
		var k = 1.0 - exp(-_dt * lerpf(60.0, 14.0, hand_lag))
		tr_s = tr_s.lerp(tr, k); hr_s = hr_s.slerp(hr.get_rotation_quaternion(), k)
		tr = tr_s; hr = Basis(hr_s)
	else:
		tr_s = tr; hr_s = hr.get_rotation_quaternion()
	_ik_arm("R", tr, hr, Vector3(-0.8, -0.6, -0.2))
	# left hand: support grip, or reload / vault targets
	var hl = W.basis * Basis.from_euler(Vector3(deg_to_rad(10), deg_to_rad(-90), deg_to_rad(80)))
	if kind == "pistol":
		hl = W.basis * Basis.from_euler(Vector3(deg_to_rad(-12), deg_to_rad(-10), deg_to_rad(-30)))
	var tl = W * (grip_l + Vector3(wd.lh)) - hl * Vector3(0, -0.055, 0)
	if reload_t >= 0.0:
		tl = _lh_reload_target(W, hip) - hl * Vector3(0, -0.055, 0)
	if vault_t >= 0.0 and vault_t < vault_len * 0.5:
		tl = tl.lerp(vault_hand, sin(PI * vault_t / (vault_len * 0.5)))
	if lh_free:
		tl = Vector3(0.22, 1.05, 0.05) + hip
	if throw_t >= 0.0:
		var toss := Vector3(0.46, 1.77, -0.12).lerp(Vector3(0.28, 1.56, 0.68), smoothstep(0.12, 0.27, throw_t))
		toss.y += 0.14 * sin(PI * smoothstep(0.10, 0.29, throw_t))
		tl = tl.lerp(hip + toss, smoothstep(0.0, 0.12, throw_t) * (1.0 - smoothstep(0.28, 0.52, throw_t)))
	if hand_lag > 0.0:
		var k2 = 1.0 - exp(-_dt * lerpf(60.0, 14.0, hand_lag))
		tl_s = tl_s.lerp(tl, k2); hl_s = hl_s.slerp(hl.get_rotation_quaternion(), k2)
		tl = tl_s; hl = Basis(hl_s)
	else:
		tl_s = tl; hl_s = hl.get_rotation_quaternion()
	_ik_arm("L", tl, hl, Vector3(0.7, -0.7, -0.1))

func _death(dt: float) -> void:
	death_t += dt
	var t = death_t
	var P = {}
	var knee: float = smoothstep(0.0, 0.35, t)
	var fall: float = smoothstep(0.15, 0.75, t)
	fall = fall * fall
	if death_var == 0:
		_accd(P, {"thigh_L": Vector3(-70, 0, 6), "shin_L": Vector3(100, 0, 0), "thigh_R": Vector3(-40, 0, -6), "shin_R": Vector3(90, 0, 0),
			"spine": Vector3(25, 10, 0), "chest": Vector3(15, 0, 0), "head": Vector3(-20, 25, 0),
			"upperarm_L": Vector3(-30, 0, 40), "upperarm_R": Vector3(-20, 0, -50), "forearm_L": Vector3(-30, 0, 0), "forearm_R": Vector3(-40, 0, 0)}, knee)
		model.rotation.x = deg_to_rad(82.0) * fall
		model.position.y = -0.38 * knee * (1.0 - fall) + 0.12 * fall
	else:
		_accd(P, {"thigh_L": Vector3(-35, 0, 10), "shin_L": Vector3(40, 0, 0), "thigh_R": Vector3(-10, 0, -10), "shin_R": Vector3(20, 0, 0),
			"spine": Vector3(-20, -10, 0), "chest": Vector3(-10, 0, 0), "head": Vector3(25, -20, 0),
			"upperarm_L": Vector3(0, 0, 80), "upperarm_R": Vector3(0, 0, -85), "forearm_L": Vector3(-20, 0, 0), "forearm_R": Vector3(-25, 0, 0)}, knee)
		model.rotation.x = deg_to_rad(-84.0) * fall
		model.position.y = 0.12 * fall
	for b in bones:
		skel.set_bone_pose_rotation(bones[b], Quaternion.IDENTITY)
	for b in P:
		_rot(b, P[b])
	if bones.has("hips"):
		skel.set_bone_pose_position(bones["hips"], skel.get_bone_rest(bones["hips"]).origin)
	if t > 1.0:
		frozen = true
