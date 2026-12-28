## Third-person player controller: tight Fortnite-style gunplay on a PS2-era tactical body.
## Fixed 60 Hz physics with interpolation for movement; aiming/firing are processed straight from input
## events (not on the next physics tick) for minimum input-to-shot latency.
extends CharacterBody3D
const FRAG = preload("res://scripts/game/frag.gd")
const PROF = preload("res://scripts/game/prof.gd")

const ACTOR = preload("res://scripts/game/actor.gd")
const WEAPON = preload("res://scripts/game/weapon.gd")
const DB = preload("res://scripts/game/weapons_db.gd")

# ---- tuning
const RUN := 4.7
const RAID_WALK := 2.25
const RAID_SPRINT := 3.65
const RAID_CROUCH := 1.5
const SPRINT := 6.6
const WALK_ADS := 2.6
const CROUCH := 2.3
const COVER_PROBE := 0.66
const COVER_GAP := 0.37
const COVER_SPEED := 2.75
const COVER_AUTO_REACH := 0.53
const COVER_AUTO_HOLD := 0.095
const COVER_APPROACH_SPEED := 3.25
const DECEL := 52.0
# Ground velocity eases up to speed, with a shorter response on braking and turns.
const RUN_RESPONSE := 27.0
const STOP_RESPONSE := 39.0
const TURN_RESPONSE := 34.0
const AIR_K := 2.4
const RECOIL_RESPONSE := 40.0
const FIRE_BUFFER := 0.11
const GRAVITY := 24.0
const JUMP_V := 7.2
const STANDING_HEIGHT := 1.8
const SENS := 0.0024
const FOV := 72.0   # vertical degrees; Hor+ via Camera3D.KEEP_HEIGHT (same vFOV, wider hFOV at 16:9)

var level = null
var cam: Camera3D
var actor
var guns: Array = []
var frags := FRAG.CAPACITY
var gi := 0
var pending_gi := -1

# ---- input intent (filled from devices or from a scripted bot)
var bot = null
var mv := Vector2.ZERO
var riding := false
var rail_view := 0.
var want_fire := false
var want_aim := false
var want_sprint := false
var crouched := false
var buf_jump := -1.0
var buf_fire := -1.0
var buf_reload := -1.0

# ---- state
var clock := 0.0
var yaw := 0.0
var pitch := 0.0
var body_yaw := 0.0
var ads := 0.0
var bloom := 0.0
var shot_blocked := false
var last_shot := -10.0
var rec_vis := Vector2.ZERO        # recoil view offset (pitch, yaw) degrees, springs back
var shake := 0.0
var shoulder := 1.0
var cam_dist := 2.9
var cam_y := 1.55
var hp := 100.0
var last_hurt := -10.0
var dead := false
var coyote := 0.0
var slide_t := -1.0
var slide_dir := Vector3.ZERO
var vault_t := -1.0
var vault_from := Vector3.ZERO
var vault_top := Vector3.ZERO
var vault_to := Vector3.ZERO
var vault_len := 0.45
var in_cover := false
var cover_n := Vector3.ZERO
var cover_low := false
var cover_rid := RID()          # the body we took cover on
var cover_point := Vector3.ZERO # the face we are tucked against
var cover_peek := 0.0
var cover_enter_t := -1.0
var cover_press_t := 0.0
var cover_press_n := Vector3.ZERO
var cover_cooldown := 0.0
var cover_ignore := Vector3.ZERO
var cover_override := 0.0
var cover_lift := 0.0
var cover_turn := Vector3.ZERO
var cover_turn_t := 0.0
var cover_follow := Vector3.ZERO
var melee_cd := 0.0
var noise_t := 0.0
var ready_at := 0.0
var shape: CollisionShape3D
var spread_now := 0.0
var last_spread := 0.0
var lat_samples: Array = []
var lat_pending := -1
var stats := {"shots": 0, "hits": 0, "heads": 0, "kills": 0, "dmg": 0.0}
var dmg_log: Array = []            # [time, dmg] for DPS
var first_hit_t := {}              # npc -> time of first hit (TTK)
var ttk_last := 0.0
var input_enabled := true
# FLUID (c9) state
var acc_s := Vector3.ZERO           # filtered acceleration (jerk limit)
var body_yaw_v := 0.0               # turn-to-face spring velocity
var shoulder_vis := 1.0             # eased shoulder side
var shoulder_v := 0.0
var piv_s := Vector3.ZERO           # critically damped camera pivot
var piv_v := Vector3.ZERO
var rec_v := Vector2.ZERO           # camera recoil spring velocity
var lean_s := 0.0
var lean_in := 0.0                  # t161u: manual lean input (-1 left .. +1 right, held Z / X)
var lean_amt := 0.0                 # how far out we are leaning right now (0..1, enemies read it: less of you shows)
var ads_e := 0.0                    # eased ADS for camera/FOV (gameplay 'ads' unchanged -> same spread/TTK)
var cam_hidden: Array = []
var aim_accel := false              # optional mouse acceleration (F7 toggles)
var pad_hold := 0.0                 # gamepad full-deflection time (turn boost)

static func spring(x: float, v: float, target: float, w: float, dt: float) -> Vector2:
	# Exact critically damped response for a fixed target over this frame.
	var offset := x - target
	var step := (v + w * offset) * dt
	var decay := exp(-w * dt)
	return Vector2(target + (offset + step) * decay, (v - w * step) * decay)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 2 | 32 | 128 # station rails and train cabins
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	shape = CollisionShape3D.new()
	var cs = CapsuleShape3D.new(); cs.radius = 0.32; cs.height = STANDING_HEIGHT
	shape.shape = cs; shape.position.y = STANDING_HEIGHT * 0.5
	add_child(shape)
	actor = ACTOR.new()
	add_child(actor)
	actor.setup("assets/characters/v3_reid.glb")
	actor.raise_speed = 19.0
	actor.footstep.connect(_on_step)
	actor.anim_event.connect(_on_anim)
	for wid in DB.ORDER:
		var w = WEAPON.new()
		w.setup(wid, true)
		guns.append(w)
	actor.equip(guns[0])
	actor.stow(guns[1], "back2")
	actor.stow(guns[2], "hip")
	body_yaw = rotation.y
	yaw = rotation.y + PI
	rotation.y = 0.0

func gun():
	return guns[gi]

## t130u: snap the body to face where the camera looks (yaw is the camera yaw; the body faces yaw + PI). Call after any
## code sets yaw directly (spawn, save load, teleport hooks, co-op join, raid stack-up) so nobody starts out backwards.
func snap_face() -> void:
	if in_cover or cover_enter_t >= 0.0: _leave_cover()
	rotation.y = 0.0
	body_yaw = wrapf(yaw + PI, -PI, PI)
	body_yaw_v = 0.0
	if actor: actor.rotation.y = body_yaw

## First clear landing in the list. Used by roof ladders and the raid roof hatch.
func _climb_landing(spots: Array) -> Vector3:
	var space = get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape.shape
	q.exclude = [get_rid()]
	q.collision_mask = 1 | 2
	for candidate in spots:
		var feet: Vector3 = candidate
		var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.45, feet - Vector3.UP * 0.95, 1)
		var floor_hit: Dictionary = space.intersect_ray(ray)
		if floor_hit.is_empty() or floor_hit.normal.y < 0.75: continue
		feet = floor_hit.position + Vector3.UP * 0.04
		q.transform = Transform3D(Basis.IDENTITY, feet + shape.position)
		if space.intersect_shape(q, 1).is_empty(): return feet
	return Vector3.INF

func climb_to(spots: Array, face: float, tilt: float) -> bool:
	var spot := _climb_landing(spots)
	if spot == Vector3.INF:
		level.hud.say("LANDING BLOCKED", 1.2)
		return false
	_leave_cover()
	vault_t = -1.0
	slide_t = -1.0
	velocity = Vector3.ZERO
	acc_s = Vector3.ZERO
	global_position = spot
	yaw = face
	pitch = tilt
	snap_face()
	reset_physics_interpolation()
	piv_s = Vector3.ZERO
	level.audio.play("door_creak", -4.0)
	return true

# ------------------------------------------------------------------ input
func set_riding(active: bool) -> void:
	riding = active
	# Keep heading, walk input and velocity across the sill. The carriage
	# transports the body, while the player's own velocity remains relative.
	collision_mask = 128 if active else 1 | 2 | 32 | 128
	_leave_cover()
	buf_fire = -1.
	buf_reload = -1.
	buf_jump = -1.
	want_fire = false
	want_aim = false
	ads = 0.
	ads_e = 0.
	slide_t = -1.
	vault_t = -1.
	if not active: piv_s = Vector3.ZERO

func _unhandled_input(ev: InputEvent) -> void:
	if not input_enabled or bot != null or dead:
		return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s = SENS * lerpf(1.0, float(gun().d.ads_fov) / FOV, ads)
		if aim_accel:   # optional: gentle acceleration for fast flicks (1:1 for slow tracking), no smoothing/buffering
			s *= 1.0 + clamp((ev.relative.length() - 4.0) * 0.012, 0.0, 0.6)
		yaw -= ev.relative.x * s
		pitch = clamp(pitch - ev.relative.y * s, deg_to_rad(-70), deg_to_rad(75))
	if riding: return
	# A trigger sends many motion events during one squeeze.
	if ev.is_action_pressed("fire") and not want_fire:
		want_fire = true
		press_fire()
	elif ev.is_action_released("fire") and not Input.is_action_pressed("fire"):
		want_fire = false
	if ev.is_action_pressed("frag"): press_frag()
	if ev.is_action_pressed("lure") and level.stealth.active and not level.finished and _can_shoot():
		var direction := -cam.global_basis.z
		if level.stealth.client: level.net.raid_input("LURE", global_position, direction)
		elif not level.stealth.lure(self, direction):
			level.hud.say("AIM AT A NEARBY SURFACE" if level.stealth.lure_left <= 0 and not level.stealth.compromised else "DISTRACTION UNAVAILABLE", 1.0)
	if ev.is_action_pressed("reload"): press_reload()
	if ev.is_action_pressed("jump"): buf_jump = clock
	if ev.is_action_pressed("crouch"): press_crouch()
	if ev.is_action_pressed("cover"): press_cover()
	if ev.is_action_pressed("shoulder"):
		if in_cover: cover_override = -_cover_shoulder()
		else: shoulder = -shoulder
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_F7:
		aim_accel = not aim_accel
		level.hud.say("AIM ACCELERATION " + ("ON" if aim_accel else "OFF"), 1.0)
	if ev.is_action_pressed("melee"): press_melee()
	for i in 3:
		if ev.is_action_pressed("w%d" % (i + 1)): press_switch(i)
	if ev.is_action_pressed("wnext"): press_switch((gi + 1) % 3)
	if ev.is_action_pressed("wprev"): press_switch((gi + 2) % 3)

func _poll_movement() -> void:
	if not input_enabled or dead:
		mv = Vector2.ZERO
		want_sprint = false
		lean_in = 0.0
		return
	mv = Input.get_vector("left", "right", "back", "fwd")
	want_sprint = Input.is_action_pressed("sprint")
	lean_in = Input.get_action_strength("lean_r") - Input.get_action_strength("lean_l")
	if level.main and level.main.args.has("leantest"): lean_in = 1.0 if fmod(clock, 4.0) < 2.0 else 0.0

func _poll_devices(dt: float) -> void:
	if bot != null:
		bot.drive(self, dt)
		return
	if not input_enabled or dead:
		mv = Vector2.ZERO; want_fire = false; want_aim = false; want_sprint = false
		buf_fire = -1.0; buf_jump = -1.0; buf_reload = -1.0
		pad_hold = 0.0
		return
	want_aim = Input.is_action_pressed("aim")
	var rs = Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var m := clampf((rs.length() - 0.15) / 0.85, 0.0, 1.0)
	pad_hold = pad_hold + dt if m > 0.92 else 0.0
	if m > 0.0:
		var boost = 1.0 + 0.7 * smoothstep(0.15, 0.45, pad_hold) * (1.0 - ads)   # Fortnite-style turn boost at full tilt
		rs = rs.normalized() * m * m * 4.2 * lerpf(1.0, 0.5, ads) * boost
		yaw -= rs.x * dt
		pitch = clamp(pitch - rs.y * dt * 0.75, deg_to_rad(-70), deg_to_rad(75))
	if want_fire and not Input.is_action_pressed("fire"): want_fire = false

# ------------------------------------------------------------------ actions
func press_fire() -> void:
	buf_fire = -1.0 if _try_fire() else maxf(clock, ready_at)

func press_reload() -> void:
	if not _try_reload():
		buf_reload = clock

func press_crouch() -> void:
	if actor.sprint > 0.5 and is_on_floor() and velocity.length() > 5.0:
		_start_slide()
	else:
		crouched = not crouched

func press_frag() -> void:
	if not _can_shoot() or actor.reloading() or level.finished: return
	if frags <= 0:
		level.hud.say("NO FRAGS  -  FIND AN AMMO CRATE", 1.5)
		return
	actor.throw_t = 0.0
	level.audio.play("frag_pin", -4)

func press_switch(i: int) -> void:
	if i == gi or actor.throw_t >= 0.0 or actor.switch_t >= 0.0 or dead:
		return
	pending_gi = i
	actor.start_switch()
	level.audio.play("switch", -6)

func press_melee() -> void:
	if melee_cd > 0.0 or actor.throw_t >= 0.0 or actor.switch_t >= 0.0 or dead:
		return
	melee_cd = 0.55
	actor.cancel_reload()
	actor.start_melee()

# Use the live collision surfaces, including streamed cars and raid furniture.
# All positions passed to these probes are at foot level.
func _cover_face(at: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var start := at + Vector3.UP * COVER_PROBE
	var hit := _ray(start, start + dir * reach, 1)
	if not hit or not hit.collider is StaticBody3D or hit.collider.is_in_group(&"cover_excluded"):
		return {}
	var n: Vector3 = hit.normal
	if absf(n.y) > 0.25: return {}
	hit.normal = Vector3(n.x, 0.0, n.z).normalized()
	return hit

# The player needs a body-width section of wall. A post, thin door jamb or
# glancing contact with the far end of a wall should not catch a passing player.
func _cover_candidate(dir: Vector3, reach: float) -> Dictionary:
	var hit := _cover_face(global_position, dir, reach)
	if not hit or dir.dot(hit.normal) > -0.55: return {}
	var n: Vector3 = hit.normal
	var tangent := n.cross(Vector3.UP)
	var base: Vector3 = hit.position - Vector3.UP * COVER_PROBE + n * COVER_GAP
	for offset in [0.44, -0.44]:
		var side := _cover_face(base + tangent * offset, -n, COVER_GAP + 0.1)
		if side and n.dot(side.normal) > 0.94:
			return hit
	return {}

func press_cover() -> void:
	if in_cover or cover_enter_t >= 0.0:
		cover_ignore = cover_n
		_leave_cover()
		return
	if dead or vault_t >= 0.0 or slide_t >= 0.0: return
	var dir := _move_dir_world() if mv.length() > 0.2 else _flat_fwd()
	var hit := _cover_candidate(dir, 2.2)
	if not hit: return
	cover_n = hit.normal
	cover_point = hit.position
	cover_enter_t = 0.0
	cover_ignore = Vector3.ZERO

func _leave_cover() -> void:
	in_cover = false
	cover_enter_t = -1.0
	cover_press_t = 0.0
	cover_cooldown = 0.16
	cover_n = Vector3.ZERO
	cover_rid = RID()
	cover_point = Vector3.ZERO
	cover_low = false
	cover_peek = 0.0
	cover_override = 0.0
	cover_turn = Vector3.ZERO
	cover_follow = Vector3.ZERO
	actor.blind = 0

func _cover_shoulder() -> float:
	if in_cover and absf(lean_in) > 0.2: return signf(lean_in)
	if cover_override != 0.0: return cover_override
	# Keep the view steady while simply passing an edge.
	if cover_peek != 0.0 and (want_aim or ads > 0.1): return cover_peek
	return shoulder

func _crouch_weight() -> float:
	if in_cover and cover_low:
		return 0.0 if actor.blind == 1 else 1.0 - smoothstep(0.0, 0.65, ads)
	return 1.0 if crouched else 0.0

func _open_edge(side: Vector3) -> bool:
	var chest := global_position + Vector3.UP * 1.32
	var corner := chest + side * 0.74
	return not _ray(chest, corner, 1) and not _ray(corner, corner - cover_n * 0.92, 1)

func _track_cover(hit: Dictionary) -> void:
	cover_n = hit.normal
	cover_point = hit.position
	cover_rid = hit.rid
	in_cover = true
	cover_enter_t = -1.0
	cover_press_t = 0.0
	var gap := (global_position - cover_point).dot(cover_n)
	var high := cover_point + cover_n * gap + Vector3.UP * (1.45 - COVER_PROBE)
	cover_low = not _ray(high, high - cover_n * (gap + 0.22), 1)
	cover_peek = 0.0
	# Only lean when looking towards the face and beside a real opening.
	if cover_low or _flat_fwd().dot(cover_n) > -0.2: return
	var preferred := cover_override if cover_override != 0.0 else shoulder
	var side := Vector3.UP.cross(cover_n) * preferred
	if _open_edge(side):
		cover_peek = preferred
	elif cover_override == 0.0 and _open_edge(-side):
		cover_peek = -preferred

# A convex corner requires pressure both along and into the old face. Only
# round a deep return, so a normal strafe or a thin doorway always lets go.
func _begin_cover_turn(out: Vector3) -> bool:
	var gap := (global_position - cover_point).dot(cover_n)
	var start := global_position - cover_n * (gap + 0.48) + out * 0.6
	var side := _cover_face(start, -out, 0.84)
	if not side or out.dot(side.normal) < 0.96: return false
	var delta: Vector3 = side.position - cover_point
	if absf(delta.dot(out)) > 0.14: return false
	var near := _cover_face(start + cover_n * 0.38, -out, 0.84)
	if not near or out.dot(near.normal) < 0.96: return false
	cover_point += out * delta.dot(out)
	cover_turn = out
	cover_turn_t = 0.0
	cover_peek = 0.0
	return true

# Follow a quarter circle with ordinary swept character movement. Never
# teleport around an obstruction, and give control back on release/reversal.
func _turn_velocity(wish: Vector3, dt: float) -> Vector3:
	cover_turn_t += dt
	var radial := global_position - cover_point
	radial.y = 0.0
	if (cover_turn_t > 0.65 or radial.length() > 0.85
			or wish.dot(cover_n) > -0.18 or wish.dot(cover_turn) < -0.18):
		_leave_cover()
		return Vector3.ZERO
	if radial.dot(cover_n) <= 0.0:
		var next := _cover_face(global_position, -cover_turn, 0.72)
		if not next or cover_turn.dot(next.normal) < 0.94:
			_leave_cover()
			return Vector3.ZERO
		var forward := -cover_n
		cover_follow = wish.normalized()
		cover_turn = Vector3.ZERO
		_track_cover(next)
		return forward * COVER_SPEED * wish.length()
	var dir := radial.normalized()
	var tangent := cover_turn * dir.dot(cover_n) - cover_n * dir.dot(cover_turn)
	return tangent * COVER_SPEED * wish.length() + dir * (COVER_GAP - radial.length()) * 12.0

func _cover_velocity(wish: Vector3, dt: float, grounded: bool, jumping: bool) -> Vector3:
	cover_cooldown = maxf(0.0, cover_cooldown - dt)
	var dir := wish.normalized()
	if dir.dot(cover_ignore) > -0.35: cover_ignore = Vector3.ZERO
	if not grounded or jumping or slide_t >= 0.0 or (want_sprint and wish.length() > 0.1):
		if in_cover or cover_enter_t >= 0.0: _leave_cover()
		cover_press_t = 0.0
		return Vector3.ZERO
	if not in_cover and cover_enter_t < 0.0:
		# Require a sustained push into the same face. Glancing diagonals
		# stay free, but still round corners once cover has been taken.
		if bot != null or not input_enabled or cover_cooldown > 0.0 or wish.length() < 0.42:
			cover_press_t = 0.0
			return Vector3.ZERO
		var candidate := _cover_candidate(dir, COVER_AUTO_REACH)
		if not candidate or dir.dot(candidate.normal) > -0.76 or cover_ignore.dot(candidate.normal) > 0.9:
			cover_press_t = 0.0
			return Vector3.ZERO
		if cover_press_n.dot(candidate.normal) < 0.94:
			cover_press_t = 0.0
		cover_press_n = candidate.normal
		cover_press_t += dt
		if cover_press_t < COVER_AUTO_HOLD: return Vector3.ZERO
		cover_n = candidate.normal
	if cover_turn != Vector3.ZERO: return _turn_velocity(wish, dt)
	# A held diagonal continues down the new wall until the stick changes.
	if cover_follow != Vector3.ZERO and dir.dot(cover_follow) < 0.97:
		cover_follow = Vector3.ZERO
	var pulling_away := dir.dot(cover_n) > 0.22
	var steering_past := cover_enter_t >= 0.0 and absf(dir.dot(cover_n)) < 0.2 and wish.length() > 0.3
	if cover_follow == Vector3.ZERO and (pulling_away or steering_past):
		_leave_cover()
		return Vector3.ZERO
	if cover_enter_t >= 0.0:
		cover_enter_t += dt
		var to := cover_point + cover_n * COVER_GAP - global_position
		to.y = 0.0
		var approach := _cover_face(global_position, (to - cover_n * COVER_GAP).normalized(), 2.35)
		if cover_enter_t > 1.1 or not approach or cover_n.dot(approach.normal) < 0.94:
			_leave_cover()
			return Vector3.ZERO
		# Q/LB eases in from rest and brakes over the final half metre.
		if to.length() > 0.11:
			var limit := COVER_APPROACH_SPEED * smoothstep(0.0, 0.14, cover_enter_t)
			return (to * 5.5).limit_length(limit)
	var tangent := cover_n.cross(Vector3.UP)
	var along := wish.dot(tangent)
	var out := tangent * signf(along)
	var face := _cover_face(global_position, -cover_n, 0.74)
	# Bridge the narrow seams between neighbouring panels, never a doorway.
	if not face and in_cover and absf(along) > 0.1:
		var adjacent := _cover_face(global_position + out * 0.12, -cover_n, 0.74)
		if adjacent and absf(cover_n.dot(adjacent.position - cover_point)) < 0.09:
			face = adjacent
	if not face or cover_n.dot(face.normal) < 0.88:
		if in_cover and absf(along) > 0.32 and wish.dot(cover_n) < -0.32 and _begin_cover_turn(out):
			return _turn_velocity(wish, dt)
		_leave_cover()
		return Vector3.ZERO
	# At an inside corner follow the stronger input. Equal diagonal pressure
	# must not flip between the two faces every tick.
	if absf(along) > maxf(0.35, -wish.dot(cover_n) + 0.12):
		var side := _cover_candidate(out, 0.5)
		if side and out.dot(side.normal) < -0.95:
			face = side
			cover_follow = Vector3.ZERO
	_track_cover(face)
	tangent = cover_n.cross(Vector3.UP)
	along = clampf(wish.dot(tangent) * 1.35, -wish.length(), wish.length())
	var gap := (global_position - cover_point).dot(cover_n)
	var speed := 1.85 if want_aim or crouched else COVER_SPEED
	# Ignore small changes in wall depth so a seam cannot tug the player
	# sideways. Keep the correction independent of the strafe speed.
	var error := move_toward(COVER_GAP - gap, 0.0, 0.01)
	return tangent * along * speed + cover_n * clampf(error * 7.5, -0.85, 0.35)

## Lean (Z/X or an aimed corner peek) or an aimed stand-up over low cover.
## Blind fire stays behind the lip, so it can still strike the cover.
func _cover_clearing() -> bool:
	if not in_cover: return false
	if absf(lean_s) >= 0.45: return true
	if cover_low and ads >= 0.4: return true
	return false

## First muzzle position that has actually stepped past the cover being used.
## A candidate inside any solid, or whose barrel still meets that cover, is rejected.
## Anything else in the way is a real obstruction and is left for the shot trace.
static func cleared_origin(space: PhysicsDirectSpaceState3D, chest: Vector3, aim: Vector3, cover_n: Vector3, cover_low: bool, lean: float, ads: float, exclude: Array, cover_rid: RID, face_yaw: float) -> Vector3:
	var clearing := absf(lean) >= 0.45 or (cover_low and ads >= 0.4)
	var n := Vector3(cover_n.x, 0.0, cover_n.z)
	if space == null or not clearing or n.length_squared() < 0.01: return chest
	n = n.normalized()
	var lean_dir := Vector3.ZERO
	if absf(lean) >= 0.2:
		lean_dir = Basis(Vector3.UP, face_yaw).x * (-signf(lean))
	var wish := Vector3(aim.x, 0.0, aim.z)
	if wish.length_squared() < 0.01: wish = -n
	else: wish = wish.normalized()
	var rid := cover_rid
	if not rid.is_valid():
		var back := PhysicsRayQueryParameters3D.create(chest, chest - n * 1.6, 1)
		back.exclude = exclude
		var found: Dictionary = space.intersect_ray(back)
		if not found.is_empty(): rid = found.rid
	var lifts: Array = [0.0, 0.2]
	if cover_low and ads >= 0.4: lifts = [0.2, 0.5, 0.8, 1.15]
	var alongs: Array = [0.0]
	if lean_dir != Vector3.ZERO: alongs = [0.0, 0.4, 0.75, 1.1, 1.45]
	for lift in lifts:
		for dist in alongs:
			var candidate: Vector3 = chest + lean_dir * float(dist) + Vector3.UP * float(lift) + n * 0.14
			if _solid_at(space, candidate, exclude): continue
			var q := PhysicsRayQueryParameters3D.create(candidate, candidate + wish * 3.2, 1)
			q.exclude = exclude
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty() and rid.is_valid() and hit.rid == rid: continue
			return candidate
	return chest

static func _solid_at(space: PhysicsDirectSpaceState3D, point: Vector3, exclude: Array) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = point
	q.collision_mask = 1
	q.exclude = exclude
	return not space.intersect_point(q, 4).is_empty()

func _cleared_origin(chest: Vector3, aim: Vector3) -> Vector3:
	if not _cover_clearing(): return chest
	return cleared_origin(get_world_3d().direct_space_state, chest, aim, cover_n, cover_low, lean_s, ads, [get_rid()], cover_rid, yaw)

# ------------------------------------------------------------------ firing
func _can_shoot() -> bool:
	return not dead and actor.throw_t < 0.0 and actor.switch_t < 0.0 and actor.melee_t < 0.0 and vault_t < 0.0

func spread_deg() -> float:
	var d: Dictionary = gun().d
	var s = lerpf(float(d.spread_hip), float(d.spread_ads), ads)
	var hv = Vector2(velocity.x, velocity.z).length()
	s *= lerpf(1.0, 1.6 - 0.35 * ads, smoothstep(0.5, RUN, hv))
	if crouched: s *= 0.8
	if not is_on_floor(): s *= 2.5
	if in_cover and actor.blind > 0: s *= 3.0
	s += bloom * lerpf(1.0, 0.35, ads)       # ADS keeps sprays tight (Fortnite-style), hip fire blooms
	# Let the reticle settle continuously when braking or finishing a burst.
	var settled := smoothstep(0.20, 0.32, clock - last_shot) * (1.0 - smoothstep(0.1, 0.85, hv))
	var dazzle: float = level.raid.retake.flash.disoriented if level.raid else 0.0
	return s * lerpf(1.0, lerpf(0.3, 0.12, ads), settled) + 3.5 * dazzle

func _try_fire() -> bool:
	if level.raid and clock < ready_at: return false
	if not _can_shoot():
		return false
	var g = gun()
	if actor.reloading():
		return false
	if g.ammo <= 0:
		level.audio.play("dry_fire", -4)
		if g.reserve <= 0:
			# dry: hop straight to the next gun that still has rounds (keeps the fight flowing)
			for k in range(1, guns.size()):
				var j = (gi + k) % guns.size()
				if guns[j].ammo + guns[j].reserve > 0:
					level.hud.say("OUT OF AMMO - " + str(guns[j].d.name), 1.0)
					press_switch(j)
					break
			g.next_shot = clock + 0.3
			return true
		_try_reload()
		return true
	if clock + 0.0001 < g.next_shot:
		return false
	if g.next_shot < clock - 0.05:
		g.next_shot = clock
	g.next_shot += g.interval()
	_shoot()
	return true

# Both the reticle (centre, no spread) and actual shots use the shoulder camera
# and the same second ray. While leaned or peeked, that ray starts where the
# muzzle has cleared the cover being used, so the lip you are shooting around
# is not a hit. Any other solid between that muzzle and the aim point still blocks.
func _shot_trace(forward: Vector3, dir: Vector3) -> Dictionary:
	var eye := global_position + Vector3.UP * 1.4
	var start := cam.global_position + forward * maxf(0.0, (eye - cam.global_position).dot(forward))
	var hit := _ray(start, start + dir * 220.0, 1 | 4)
	var point: Vector3 = hit.position if hit else start + dir * 220.0
	var chest := global_position + Vector3.UP * (1.35 - 0.4 * float(actor.crouch))
	if in_cover and cover_low and ads >= 0.4:
		chest.y = maxf(chest.y, global_position.y + 1.5)
	var origin := _cleared_origin(chest, dir)
	var direction := (point - origin).normalized()
	if direction.length_squared() < 0.01: direction = dir.normalized()
	var block := _ray(origin, point + direction * 0.05, 1 | 4)
	var intercepted := not block.is_empty() and point.distance_to(block.position) > 0.25
	if intercepted:
		hit = block
		point = block.position
	# A wall right in front can also be the camera's first hit. Distant
	# scenery that the player aimed directly at is a valid aim point.
	var blocked: bool = not hit.is_empty() and not hit.collider.has_meta("npc") and (intercepted or chest.distance_to(point) < 2.5)
	return {"hit": hit, "point": point, "direction": direction, "blocked": blocked}

func _shoot() -> void:
	var g = gun()
	var d: Dictionary = g.d
	g.ammo -= 1
	actor.sprint_target = 0.0
	actor.snap_up()                           # fast eased raise (velocity impulse, no pop)
	var sp = spread_deg()
	last_spread = sp
	var cb = Basis(Vector3.UP, yaw + deg_to_rad(rec_vis.y)) * Basis(Vector3.RIGHT, pitch + deg_to_rad(rec_vis.x))
	# A flick and a click can arrive before the next render update. Align the
	# shoulder origin with the new aim without advancing the camera twice.
	if cb.z.dot(cam.global_basis.z) < 0.999999: _camera(0.0)
	var r = sqrt(randf()) * deg_to_rad(sp)
	var a = randf() * TAU
	var dir = (-cb.z).rotated(cb.x, r * sin(a)).rotated(cb.y, r * cos(a)).normalized()
	var trace := _shot_trace(-cb.z, dir)
	var aimp: Vector3 = trace.point
	var mz: Vector3 = g.muzzle_pos()
	if trace.hit:
		_apply_hit(trace.hit, trace.direction, d)
	if level.net and level.net.role != "": level.net.local_shot(mz, aimp, d.sfx)     # t96u co-op
	if g.suppressed:
		level.audio.play(d.sfx + "_quiet", -9.0, 0.018)
	else:
		level.fx.tracer(mz, aimp, 0.05)
		g.show_flash()
		level.fx.flash_light(mz, 1.3)
		level.audio.play(d.sfx + "_shot", 0.0, 0.018)
	if g.eject:
		level.fx.casing(g.eject.global_position, actor.global_transform.basis * Vector3(-2.2, 1.6, -0.4) + velocity, g.id == "fn_fal")
	# recoil: most of the kick returns (Fortnite-style), a little stays (pattern climbs slightly)
	var kp = float(d.kick) * lerpf(1.0, 0.7, ads) * (0.8 if crouched else 1.0)
	var ky = randf_range(-1.0, 1.0) * float(d.kick_yaw)
	var ret = float(d.kick_return)
	pitch = clamp(pitch + deg_to_rad(kp * (1.0 - ret)), deg_to_rad(-70), deg_to_rad(75))
	yaw += deg_to_rad(ky * (1.0 - ret))
	rec_v += Vector2(kp, ky) * ret * RECOIL_RESPONSE * exp(1.0) * lerpf(0.72, 0.60, ads)
	shake = min(shake + float(d.shake) * lerpf(0.8, 0.6, ads), 1.5)
	bloom = min(bloom + float(d.bloom), float(d.bloom_max))
	last_shot = clock
	actor.kick(1.0 if d.kind == "rifle" else 0.8)
	stats.shots += 1
	if lat_pending >= 0:
		lat_samples.append(Time.get_ticks_usec() - lat_pending)   # input -> shot issued (frame time added by main.gd)
		lat_pending = -1
	if not g.suppressed: level.notify_shot(global_position, 45.0, self, mz, aimp)

func _apply_hit(hit: Dictionary, dir: Vector3, d: Dictionary) -> void:
	var col = hit.collider
	var dist = global_position.distance_to(hit.position)
	var rg: Array = d.range
	var fall = 1.0 if dist <= rg[0] else lerpf(1.0, rg[2], clamp((dist - rg[0]) / (rg[1] - rg[0]), 0.0, 1.0))
	if col and col.has_meta("npc"):
		var npc = col.get_meta("npc")
		var head: bool = col.get_meta("part", "") == "head"
		var dmg = float(d.dmg) * fall * (float(d.head) if head else 1.0)
		if npc.dead:
			return
		var killed: bool = npc.take_damage(dmg, dir, head, self, false, d.sfx in DB.SUPPRESSED_SFX)
		level.fx.puff(hit.position, "blood", -dir)
		level.audio.play3d("hit_body", hit.position, -7.0)
		if npc.team == "enemy" or npc.is_dummy:
			stats.hits += 1
			if head: stats.heads += 1
			stats.dmg += dmg
			dmg_log.append([clock, dmg])
			if not first_hit_t.has(npc): first_hit_t[npc] = Time.get_ticks_usec() / 1e6
			level.hud.hitmark(hit.position, dmg, head, killed)
			level.audio.play("headshot" if head else "hitmarker", -2 if head else -5)
			if killed:
				stats.kills += 1
				ttk_last = Time.get_ticks_usec() / 1e6 - float(first_hit_t.get(npc, Time.get_ticks_usec() / 1e6))
				first_hit_t.erase(npc)
				level.audio.play("kill", -3)
	else:
		if col and col.has_meta("veh") and level.world and level.world.missions: level.world.missions.car_hit(String(col.get_meta("veh")))
		level.fx.puff(hit.position, "spark", hit.normal)
		level.fx.puff(hit.position, "dust", hit.normal)
		level.fx.hole(hit.position, hit.normal)
		level.audio.impact(hit, -6.0)

func _try_reload() -> bool:
	var g = gun()
	if actor.reloading() or g.ammo >= int(g.d.mag) or g.reserve <= 0 or not _can_shoot():
		return false
	actor.start_reload(g.ammo == 0)
	return true

func _on_anim(ev: String) -> void:
	var g = gun()
	match ev:
		"release_frag":
			if dead or level.finished or frags <= 0: return
			var dir := -cam.global_basis.z
			# Converge from the throwing shoulder onto the camera's aim point.
			var aim := _shot_trace(dir, dir)
			if aim.hit and (not aim.blocked or aim.hit.collider.is_in_group(&"raid_door")): dir = aim.direction
			if level.net and level.net.is_client(): level.net.request_frag(dir)
			elif level.throw_frag(self, dir) and not level.infinite_ammo: frags -= 1
		"mag_out":
			level.audio.play("glock_mag_out" if g.d.sfx == "glock" else "mag_out", -4)
			if g.parts.has("mag"):
				var m: Node3D = g.parts["mag"]
				var mi = m as MeshInstance3D
				if mi == null and m.get_child_count() > 0:
					mi = m.get_child(0) as MeshInstance3D
				if mi:
					level.fx.drop(mi, m.global_transform, actor.global_transform.basis * Vector3(0.3, -1.0, 0.4) + velocity * 0.5)
		"mag_in":
			level.audio.play("glock_mag_in" if g.d.sfx == "glock" else "mag_in", -3)
			var need: int = int(g.d.mag) - g.ammo
			var take: int = min(need, g.reserve)
			g.ammo += take
			if not level.infinite_ammo:
				g.reserve -= take
		"charge":
			level.audio.play("hk_slap" if g.d.charge == "hk" else ("slide_rack" if g.d.charge == "slide" else "charge"), -3)
		"swap":
			actor.stow(guns[gi], "hip" if guns[gi].d.kind == "pistol" else ("back2" if guns[gi].id == "mp5" else "back"))
			gi = pending_gi
			actor.equip(guns[gi])
			level.hud.set_weapon(gun())
			if OS.is_debug_build() and level.main and level.main.args.has("dbg"):
				get_tree().create_timer(0.4).timeout.connect(_dbg_guns)
		"melee_hit":
			level.audio.play("melee", -4)
			_melee_hit()

func _melee_hit() -> void:
	var fwd = actor.global_transform.basis.z
	if level.raid != null and is_instance_valid(level.raid) and level.raid.try_kick(global_position, fwd):
		shake = 0.7
		return
	# t92u: [F] at a raid door is the KICK breach - it never also shoves the residents on the stoop
	if level.world and level.world.raids and (level.world.raids.near != "" or (level.main and level.main.raid_busy)):
		return
	if level.world and level.world.pop and level.world.pop.shove(global_position, fwd):
		shake = 0.5
		return
	for npc in (level.net.ghost_list() if level.net and level.net.role == "client" else level.npcs):     # t96u: client melee claims on host ghosts
		if npc.dead or npc.team != "enemy" and not npc.is_dummy:
			continue
		var to: Vector3 = npc.global_position - global_position
		to.y = 0
		if to.length() < 2.0 and fwd.dot(to.normalized()) > 0.5 and absf(global_position.y - npc.global_position.y) < 1.2:
			if not _ray(global_position + Vector3.UP, npc.chest(), 1).is_empty(): continue
			var behind: bool = npc.facing().dot(to.normalized()) > 0.3 and npc.can_ambush()
			var dmg = 999.0 if behind else 55.0
			var killed: bool = npc.take_damage(dmg, to.normalized(), false, self, true)
			level.hud.hitmark(npc.global_position + Vector3(0, 1.5, 0), dmg if not behind else 100.0, false, killed)
			level.audio.play("kill" if killed else "hit_body", -3)
			stats.hits += 1
			if killed: stats.kills += 1
			shake = 0.8
			return

func take_damage(dmg: float, from: Vector3) -> void:
	if dead:
		return
	level.dmg_taken += dmg            # telemetry (also counted in god mode)
	if level.god:
		return
	hp -= dmg
	level.hp_min = min(level.hp_min, hp)
	last_hurt = clock
	shake = min(shake + 0.4, 1.2)
	level.audio.play("hurt", -6)
	level.hud.hurt(from)
	actor.hit(actor.global_transform.basis.inverse() * (global_position - from).normalized(), 0.5)
	if hp <= 0.0:
		hp = 0.0
		dead = true
		actor.die(randi() % 2)
		level.on_player_dead()

# ------------------------------------------------------------------ movement (fixed 60 Hz)
func _flat_fwd() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func _move_dir_world() -> Vector3:
	var f = _flat_fwd()
	var r = Vector3(-f.z, 0, f.x)
	var v = r * mv.x + f * mv.y
	return v.normalized() if v.length() > 0.01 else Vector3.ZERO

func _start_slide() -> void:
	slide_t = 0.0
	acc_s = Vector3.ZERO
	var hv = Vector3(velocity.x, 0, velocity.z)
	slide_dir = hv.normalized() if hv.length() > 0.5 else _flat_fwd()
	velocity = slide_dir * 8.2 + Vector3(0, velocity.y, 0)
	crouched = true

func _physics_process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_physics_process_x(dt)
	PROF.add("player_phys", _pt0)

func _physics_process_x(dt: float) -> void:
	# Sample before the sweep, even when several physics ticks share a render frame.
	if bot == null: _poll_movement()
	if dead:
		if in_cover or cover_enter_t >= 0.0: _leave_cover()
		velocity.x = move_toward(velocity.x, 0, DECEL * dt)
		velocity.z = move_toward(velocity.z, 0, DECEL * dt)
		velocity.y -= GRAVITY * dt
		move_and_slide()
		return
	if vault_t >= 0.0:
		_vault_step(dt)
		return
	if riding:
		_walk_train(dt)
		return
	var on_floor = is_on_floor()
	coyote = 0.12 if on_floor else coyote - dt
	var wish := _move_dir_world() * minf(1.0, mv.length())
	var jumping := buf_jump >= 0.0 and clock - buf_jump < 0.15
	var cover_motion := _cover_velocity(wish, dt, on_floor, jumping)
	var indoors: bool = level.in_raid_room(global_position)
	var sprinting: bool = (want_sprint and mv.y > 0.3 and not want_aim and ads < 0.2
		and not crouched and not want_fire and clock - last_shot > 0.25
		and (not indoors or buf_fire < 0.0)
		and not in_cover and absf(lean_in) < 0.3)
	var speed = RUN
	if sprinting: speed = SPRINT
	if crouched: speed = CROUCH
	speed = lerpf(speed, WALK_ADS if not crouched else 1.7, ads)
	if indoors:
		# Shorter steps between rooms. Keep aimed movement and stopping
		# response intact so the same peeks still work in a fight.
		speed = lerpf(RAID_CROUCH, 1.35, ads) if crouched else lerpf(RAID_WALK, 2.05, ads)
		if sprinting:
			speed = RAID_SPRINT
			if on_floor and Vector2(velocity.x, velocity.z).length() > 3.3: ready_at = clock + 0.18
	speed *= float(gun().d.move_mult) if not sprinting else 1.0
	if absf(lean_in) > 0.3: speed *= 0.55       # t161u: leaning = slow, careful steps
	if actor.reloading(): speed = min(speed, RUN)
	var target: Vector3 = cover_motion if in_cover or cover_enter_t >= 0.0 else wish * speed
	var hv = Vector3(velocity.x, 0, velocity.z)
	if slide_t >= 0.0:
		slide_t += dt
		hv = hv.move_toward(Vector3.ZERO, 9.0 * dt)
		if slide_t > 0.75 or hv.length() < 2.0:
			slide_t = -1.0
	elif not on_floor:
		acc_s = Vector3.ZERO
		hv = hv.lerp(target, 1.0 - exp(-AIR_K * dt))
	else:
		hv = _ground_velocity(hv, target, dt)
	velocity.x = hv.x; velocity.z = hv.z
	if on_floor:
		velocity.y = min(velocity.y, 0.0)
	velocity.y -= GRAVITY * dt
	if jumping:
		if _try_vault():
			buf_jump = -1.0
			return
		if coyote > 0.0 and not in_cover:
			velocity.y = JUMP_V
			coyote = 0.0
			buf_jump = -1.0
			if crouched: crouched = false
	var fall_speed := -velocity.y
	move_and_slide()
	if not on_floor and is_on_floor() and fall_speed > 3.2:
		level.audio.play3d("land", global_position, clampf(fall_speed - 11.0, -8.0, 0.0))
	# crouch capsule
	var cs = shape.shape as CapsuleShape3D
	var hgt := lerpf(STANDING_HEIGHT, 1.2, _crouch_weight())
	cs.height = move_toward(cs.height, hgt, dt * 6.0)
	shape.position.y = cs.height * 0.5
	actor.sprint_target = 1.0 if sprinting else 0.0
	if noise_t > 0.0: noise_t -= dt
	if sprinting and noise_t <= 0.0 and hv.length_squared() > 1.0:
		level.notify_noise(global_position, 13.0 if indoors else 9.0)
		noise_t = 0.4

func _walk_train(dt: float) -> void:
	var wish := _move_dir_world()*minf(1.,mv.length())
	var hv := _ground_velocity(Vector3(velocity.x,0,velocity.z),wish*(3.65 if want_sprint else 2.45),dt)
	velocity = Vector3(hv.x,-1. if is_on_floor() else minf(velocity.y,0.)-GRAVITY*dt,hv.z)
	move_and_slide()
	actor.sprint_target = 0.

func _ground_velocity(current: Vector3, target: Vector3, dt: float) -> Vector3:
	var offset := current - target
	if offset.length_squared() < 0.0016:
		acc_s = Vector3.ZERO
		return target
	var response := RUN_RESPONSE
	if target.is_zero_approx():
		response = STOP_RESPONSE
	elif current.dot(target) < 0.0 or current.length_squared() > target.length_squared():
		response = TURN_RESPONSE
	# Discard acceleration that would keep pushing us away from the new input.
	if acc_s.dot(offset) > 0.0: acc_s = Vector3.ZERO
	var step := (acc_s + offset * response) * dt
	var decay := exp(-response * dt)
	acc_s = (acc_s - step * response) * decay
	return target + (offset + step) * decay

# Vault animation sets global_position directly, so the slide solver cannot
# keep us out of a gap between the far edge of a prop and a stair rail.
func _vault_landing(hit: Vector3, dir: Vector3) -> Vector3:
	var feet := Vector3.INF
	for k in 12:
		var probe := hit + dir * (0.3 + k * 0.2)
		var floor_hit := _ray(probe + Vector3.UP * 1.6, probe - Vector3.UP, 1)
		if not floor_hit or floor_hit.position.y - global_position.y >= 0.25: continue
		# Test the final position beyond the lip, not the first bare floor pixel.
		var end := probe + dir * 0.35
		var support := _ray(end, end - Vector3.UP, 1)
		if not support or support.normal.y < cos(floor_max_angle) or support.position.y - global_position.y >= 0.25:
			return Vector3.INF
		feet = support.position
		break
	if feet == Vector3.INF: return feet

	# Even a crouched player needs room to stand when the vault ends.
	var body := CapsuleShape3D.new()
	body.radius = (shape.shape as CapsuleShape3D).radius + 0.025
	body.height = STANDING_HEIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (body.height * 0.5 + 0.025))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty(): return Vector3.INF
	# A capsule can fit inside an enclosed pocket with no way out. Require
	# at least one clear step, including sideways along a narrow landing.
	for i in 8:
		query.motion = dir.rotated(Vector3.UP, i * PI / 4.0) * 0.6
		if space.cast_motion(query)[0] >= 1.0: return feet
	return Vector3.INF

func _try_vault() -> bool:
	if not is_on_floor() and coyote <= 0.0:
		return false
	var dir = _move_dir_world()
	if dir == Vector3.ZERO:
		dir = _flat_fwd()
	var p = global_position
	var low = _ray(p + Vector3(0, 0.45, 0), p + Vector3(0, 0.45, 0) + dir * 1.3, 1)
	if not low:
		return false
	if _ray(p + Vector3(0, 1.55, 0), p + Vector3(0, 1.55, 0) + dir * 1.6, 1):
		return false
	var hp_: Vector3 = low.position
	var top = _ray(hp_ + dir * 0.12 + Vector3(0, 1.6, 0), hp_ + dir * 0.12 + Vector3(0, -0.2, 0), 1)
	if not top:
		return false
	var th: float = top.position.y - p.y
	if th < 0.35 or th > 1.35:
		return false
	var land := _vault_landing(hp_, dir)
	if land == Vector3.INF: return false
	vault_from = p
	vault_top = Vector3(top.position.x, top.position.y, top.position.z)
	vault_to = land
	vault_len = clamp(0.32 + vault_from.distance_to(vault_to) * 0.08, 0.38, 0.6)
	vault_t = 0.0
	acc_s = Vector3.ZERO
	actor.start_vault(vault_len)
	actor.vault_hand = actor.global_transform.affine_inverse() * (vault_top + Vector3(0, 0.03, 0))
	level.audio.footstep(global_position, -2.0)
	_leave_cover()
	return true

func _vault_step(dt: float) -> void:
	vault_t += dt
	var u: float = clamp(vault_t / vault_len, 0.0, 1.0)
	var flat = vault_from.lerp(vault_to, smoothstep(0.0, 1.0, u))
	var hgt: float = max(vault_top.y + 0.08 - vault_from.y, 0.0) * sin(PI * min(1.0, u * 1.25))
	var y = lerpf(vault_from.y, vault_to.y, u) + hgt
	velocity = (Vector3(flat.x, y, flat.z) - global_position) / max(dt, 0.001)
	global_position = Vector3(flat.x, y, flat.z)
	if u >= 1.0:
		vault_t = -1.0
		velocity = (vault_to - vault_from).normalized() * RUN
		velocity.y = 0.0

func _ray(a: Vector3, b: Vector3, mask: int, ex: Array = []) -> Dictionary:
	var q = PhysicsRayQueryParameters3D.create(a, b, mask)
	q.exclude = ex if ex.size() > 0 else [get_rid()]
	q.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(q)

# ------------------------------------------------------------------ per-frame (render rate): aim, body, anim, camera
func _process(dt: float) -> void:
	var _pt0 = Time.get_ticks_usec()
	_process_x(dt)
	PROF.add("player_proc", _pt0)

func _process_x(dt: float) -> void:
	clock += dt
	_poll_devices(dt)
	if riding: want_aim = false
	if dead:
		_camera(dt)
		return
	var g = gun()
	if melee_cd > 0.0: melee_cd -= dt
	# buffered inputs
	if buf_fire >= 0.0:
		if clock - buf_fire > FIRE_BUFFER: buf_fire = -1.0
		elif _try_fire(): buf_fire = -1.0
	if buf_reload >= 0.0:
		if clock - buf_reload > 0.3: buf_reload = -1.0
		elif _try_reload(): buf_reload = -1.0
	# automatic fire: catch up every shot due this frame (holds RPM even at low FPS)
	if want_fire and g.d.auto:
		var n = 0
		# (BUGFIX 18:55: this used to call _shoot() directly without advancing next_shot -> up to 4 rounds/frame)
		while want_fire and _can_shoot() and not actor.reloading() and g.ammo > 0 and clock + 0.0001 >= g.next_shot and n < 3:
			if not _try_fire():
				break
			n += 1
		if g.ammo <= 0 and not actor.reloading() and clock - last_shot > 0.15:
			_try_reload()
	# ADS + bloom
	var ads_t = 1.0 if (want_aim and actor.switch_t < 0.0 and vault_t < 0.0) else 0.0
	ads = move_toward(ads, ads_t, dt * 1.1 / float(g.d.ads_time))
	var recovery_dt := clampf(clock - last_shot - 0.08, 0.0, dt)
	bloom = move_toward(bloom, 0.0, float(g.d.bloom_recover) * recovery_dt)
	# recoil view: critically damped spring (kick arrives as velocity -> eased kick + smooth return)
	var rx = spring(rec_vis.x, rec_v.x, 0.0, RECOIL_RESPONSE, dt)
	var ry = spring(rec_vis.y, rec_v.y, 0.0, RECOIL_RESPONSE, dt)
	rec_vis = Vector2(rx.x, ry.x); rec_v = Vector2(rx.y, ry.y)
	shake = move_toward(shake, 0.0, dt * 3.5)
	if hp < 100.0:
		var career = level.world.career if level.world else null
		if clock - last_hurt > (career.recovery_delay() if career else 5.0):
			hp = minf(100.0, hp + (career.recovery_rate() if career else 22.0) * dt)
	# body facing: strafe toward the camera (Fortnite-style), sprint faces travel, idle lags (turn-in-place)
	var combat: bool = ads > 0.05 or clock - last_shot < 1.2 or want_fire or actor.reloading()
	var hv = Vector3(velocity.x, 0, velocity.z)
	var cam_face = yaw + PI
	var target_yaw = body_yaw
	if actor.sprint_target > 0.5 and hv.length() > 1.0:
		target_yaw = atan2(hv.x, hv.z)
	elif in_cover and not combat:
		# Stay facing a low barrier as the knees rise. On tall cover, turn the
		# back to the wall and follow the curve before reaching the next face.
		var facing := global_position - cover_point if cover_turn != Vector3.ZERO else cover_n
		if cover_low: facing = -facing
		target_yaw = atan2(facing.x, facing.z)
	elif hv.length() > 0.6 or combat:
		target_yaw = cam_face
	elif abs(wrapf(cam_face - body_yaw, -PI, PI)) > deg_to_rad(70):
		target_yaw = cam_face
	# critically damped turn-to-face (no instant angular velocity -> no hip/leg pops)
	var w := 30.0 if combat else 16.0
	if not combat and actor.sprint_target < 0.5 and (in_cover or cover_cooldown > 0.0):
		w = 10.0
	var err = wrapf(target_yaw - body_yaw, -PI, PI)
	var st = spring(0.0, body_yaw_v, err, w, dt)
	body_yaw = wrapf(body_yaw + st.x, -PI, PI)
	body_yaw_v = st.y
	actor.turn_rate = body_yaw_v
	actor.rotation.y = body_yaw
	# cover peek / blind fire
	actor.blind = 0
	actor.lean = 0.0
	var peeking = in_cover and (ads > 0.1)
	if in_cover and want_fire and ads < 0.1:
		actor.blind = 1 if cover_low else 2
	var lean_t := -cover_peek * 0.8 * ads if peeking else 0.0
	if absf(lean_in) > 0.2 and not dead and vault_t < 0.0 and slide_t < 0.0:
		lean_t = -signf(lean_in)           # t161u: manual lean wins (actor: +1 = left)
	lean_s = lerpf(lean_s, lean_t, 1.0 - exp(-dt * 12.0))
	actor.lean = lean_s
	lean_amt = absf(lean_s) if absf(lean_in) > 0.2 else absf(lean_s) * 0.6
	# animation inputs
	actor.vel_local = actor.global_transform.basis.inverse() * hv
	actor.grounded = is_on_floor() or vault_t >= 0.0
	actor.crouch_target = _crouch_weight()
	actor.slide_target = 1.0 if slide_t >= 0.0 else 0.0
	actor.raise_target = 1.0 if (ads > 0.0 or clock - last_shot < 0.9 or want_fire or actor.blind > 0) else 0.0
	if actor.reloading(): actor.raise_target = 0.35
	actor.aim_pitch = pitch + deg_to_rad(rec_vis.x) * 0.5
	_camera(dt)
	var forward := -cam.global_basis.z
	if riding:
		shot_blocked = false
	else:
		var view := _shot_trace(forward, forward)
		shot_blocked = view.blocked
		if level.stealth.active:
			var seen = view.hit.collider.get_meta("npc", null) if view.hit and view.hit.collider.has_meta("npc") else null
			level.stealth.observe(seen, dt)

func _camera(dt: float) -> void:
	if (level.main and level.main.side_cam) or level.cam_override or level.cam_hold:
		return
	var xf = get_global_transform_interpolated()
	var rail_target: float = level.world.transit.camera_weight(xf.origin) if level.world else 0.
	rail_view = move_toward(rail_view,rail_target,dt*6.0)
	actor.visible = rail_view<.73
	var eye: Vector3 = xf.origin+Vector3.UP*(1.57-.44*actor.crouch)
	if rail_view>=.999:
		_hide_near(eye)
		cam.global_transform = Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch),eye)
		cam.fov = FOV
		return
	var crouch_k: float = actor.crouch
	cam_y = lerpf(cam_y, 1.62 - 0.5 * crouch_k + (0.0 if not dead else -1.0), 1.0 - exp(-dt * 10.0))
	# Follow strafes closely while smoothing vertical steps and vault arcs.
	var tgt = xf.origin
	if piv_s == Vector3.ZERO or (tgt - piv_s).length() > 3.0:
		piv_s = tgt; piv_v = Vector3.ZERO
	for i in 3:
		var wv = 16.0 if i == 1 else lerpf(32.0, 40.0, ads)
		var r = spring(piv_s[i], piv_v[i], tgt[i], wv, dt)
		piv_s[i] = r.x; piv_v[i] = r.y
	var pivot = piv_s + Vector3(0, cam_y, 0)
	var p = pitch + deg_to_rad(rec_vis.x)
	var y = yaw + deg_to_rad(rec_vis.y)
	var basis = Basis(Vector3.UP, y) * Basis(Vector3.RIGHT, p)
	var sw = spring(shoulder_vis, shoulder_v, _cover_shoulder(), 19.0, dt)
	shoulder_vis = sw.x; shoulder_v = sw.y
	ads_e = smoothstep(0.0, 1.0, ads)
	var side = basis.x * shoulder_vis * lerpf(0.62, 0.74, ads_e)
	var dist = lerpf(2.75, 2.05, ads_e)
	if level.indoor_k > 0.0:
		# AF-5 CQB: tighter over-the-shoulder offset indoors (eased with the room blend)
		var ik: float = smoothstep(0.0, 1.0, level.indoor_k)
		dist *= lerpf(1.0, 0.7, ik)
		side *= lerpf(1.0, 0.84, ik)
	# t161u lean: the camera (and with it the shot line, which starts on the camera ray) slides out past the corner and rolls a little
	if absf(lean_s) > 0.01:
		# Far enough past the corner that the view and the muzzle clear the same edge.
		side += basis.x * (-lean_s) * 0.9
		basis = basis * Basis(Vector3.BACK, lean_s * 0.09)
	cover_lift = lerpf(cover_lift, 0.45 * ads_e if in_cover and cover_low else 0.0, 1.0 - exp(-dt * 17.0))
	pivot.y += cover_lift
	var want = pivot + side + basis.z * dist + Vector3(0, lerpf(0.08, 0.02, ads_e), 0)
	# camera collision: sphere-cast pivot -> shoulder -> camera, pull in instantly, ease back out
	var space = get_world_3d().direct_space_state
	var sph = SphereShape3D.new(); sph.radius = 0.18
	var q = PhysicsShapeQueryParameters3D.new()
	q.shape = sph
	q.collision_mask = 1 | 64 | 128  # station boundaries and cabins
	q.exclude = [get_rid()]
	q.transform = Transform3D(Basis.IDENTITY, pivot)
	q.motion = want - pivot
	var res = space.cast_motion(q)
	var frac: float = res[0] if res.size() > 0 else 1.0
	var full = (want - pivot).length()
	var target_d = full * frac
	# characters: soft push-in (eased) with a 1.1 m floor; anything still inside the near sphere is hidden
	var ex = [get_rid()]
	for sq in level.squad:
		ex.append(sq.get_rid())
	q.collision_mask = 2
	q.exclude = ex
	var res2 = space.cast_motion(q)
	var frac2: float = res2[0] if res2.size() > 0 else 1.0
	var target_c = max(full * frac2, 1.1)
	var td = min(target_d, target_c)
	var rate = 7.0
	if td < cam_dist:
		rate = 40.0 if target_d < cam_dist else 9.0
	cam_dist = lerpf(cam_dist, td, 1.0 - exp(-dt * rate))
	cam_dist = min(cam_dist, target_d + 0.05)
	var cpos = pivot + (want - pivot).normalized() * cam_dist
	_hide_near(cpos)
	# smooth (continuous) shake instead of per-frame white noise
	var sh = Vector3(sin(clock * 47.0) + 0.5 * sin(clock * 83.0), cos(clock * 53.0) + 0.5 * sin(clock * 71.0), 0) * shake * shake * 0.024
	cam.global_transform = Transform3D(basis, (cpos + basis * sh).lerp(eye,smoothstep(0.,1.,rail_view)))
	cam.keep_aspect = Camera3D.KEEP_HEIGHT  # Hor+ also for ADS and indoor (same Camera3D, tighter shoulder only)
	cam.fov = lerpf(FOV, float(gun().d.ads_fov), ads_e)

func _hide_near(cpos: Vector3) -> void:
	for a in cam_hidden:
		if is_instance_valid(a): a.visible = true
	cam_hidden.clear()
	for n in level.npcs:
		if n.dead or not n.actor: continue
		var hp_: Vector3 = n.global_position + Vector3(0, 1.0, 0)
		var dd = Vector2(cpos.x - hp_.x, cpos.z - hp_.z).length()
		if dd < 0.55 and cpos.y > n.global_position.y - 0.1 and cpos.y < n.global_position.y + 2.0:
			n.actor.visible = false
			cam_hidden.append(n.actor)

func _on_step(side: int) -> void:
	var p: Vector3 = actor.global_position
	level.audio.footstep(p, -12.0 if crouched else (-1.0 if actor.sprint > 0.5 else -5.0))

func _dbg_guns() -> void:
	for g in guns:
		print("DBG gun ", g.id, " parent=", g.get_parent().name if g.get_parent() else "none", " rel=", g.global_position - actor.global_position, " vis=", g.is_visible_in_tree())
