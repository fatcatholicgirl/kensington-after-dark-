## t96u co-op (client only): one host NPC / resident, replicated. No AI here - pose + position come from the host
## snapshots (15 Hz, played back 150 ms late, interpolated). Hit boxes on layer 4 like a real NPC, so the client's
## own player.gd ray hits it; take_damage() only CLAIMS the hit, the host validates and applies it (net.gd c_hit).
extends Node3D
const ACTOR = preload("res://scripts/game/actor.gd")
const WEAPON = preload("res://scripts/game/weapon.gd")
const CIV = preload("res://scripts/game/civ.gd")
const DELAY := 0.15

var level
var nid := 0
var kind := 0                # 0 npc (guard / squad), 1 civ (resident / Afflicted)
var model_name := ""
var team := "enemy"
var is_dummy := false
var dead := false
var is_ghost := true
var actor
var gun = null
var body_yaw := 0.0
var aware_f := false
var lookout := false
var raid_npc := false
var ambushable := false
var buf: Array = []
var head_b: StaticBody3D
var body_b: StaticBody3D
var sleeping := false
var velocity := Vector3.ZERO
var room_hidden := false     # t98u raid room culling (raid.gd _visibility)
var _target_visible_cached := false     # t98u: HUD marker test (level.gd), same name as npc.gd
var vis_t := 0.0
var is_dog := false

func setup(lv, id: int, k: int, model: String, wid: String, tm: String) -> void:
	level = lv; nid = id; kind = k; model_name = model; team = tm
	name = "Ghost_%d" % id
	if model == "dog":       # t109u phase 3: trap-house dog
		is_dog = true
		print("NETGHOST_DOG")
		actor = preload("res://scripts/game/dog.gd").DogVis.new()
		add_child(actor)
		body_b = StaticBody3D.new(); body_b.collision_layer = 4; body_b.collision_mask = 0
		var c := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(0.42, 0.62, 1.05); c.shape = bs; c.position.y = 0.42
		body_b.add_child(c); body_b.set_meta("npc", self); body_b.set_meta("part", "body"); actor.add_child(body_b)
		head_b = body_b
		visible = false
		return
	actor = ACTOR.new()
	add_child(actor)
	actor.setup("assets/characters/%s.glb" % model)
	if wid != "":
		gun = WEAPON.new()
		gun.setup(wid)
		actor.equip(gun)
		actor.raise_speed = 9.0
	if kind == 1:
		actor.lod = true; actor.lod_div = 2
	actor.footstep.connect(func(_s): if not actor.lod: level.audio.footstep(global_position, -12.0))
	body_b = _box("body", 0.0)
	head_b = _box("head", 0.15)
	visible = false              # until the first snapshot places it

func _box(part: String, r: float) -> StaticBody3D:
	var b := StaticBody3D.new(); b.collision_layer = 4; b.collision_mask = 0
	var c := CollisionShape3D.new()
	if r > 0.0:
		var s := SphereShape3D.new(); s.radius = r; c.shape = s; c.position.y = 1.62
	else:
		var cp := CapsuleShape3D.new(); cp.radius = 0.26; cp.height = 1.25; c.shape = cp; c.position.y = 0.85
	b.add_child(c); b.set_meta("npc", self); b.set_meta("part", part); add_child(b)
	return b

func facing() -> Vector3: return Vector3(sin(body_yaw), 0, cos(body_yaw))
func aware() -> bool: return aware_f
func can_ambush() -> bool: return ambushable
func chest() -> Vector3: return global_position + Vector3(0, 0.5 if is_dog else 1.3 - 0.4 * actor.crouch, 0)
func muzzle(def: Vector3) -> Vector3: return gun.muzzle_pos() if gun else def

func show_shot() -> void:
	if gun: gun.show_flash()
	actor.kick(0.8)

## the client's bullet / melee landed on this ghost -> ask the host
func take_damage(dmg: float, dir: Vector3, head: bool, _from, melee := false, quiet := false) -> bool:
	if dead: return false
	actor.hit(actor.global_transform.basis.inverse() * dir, 1.3 if head else 0.9)
	level.net.claim_hit(nid, dmg, dir, head, melee, quiet)
	return false

func push(t: float, r: PackedFloat32Array) -> void:
	buf.append([t, r])
	if buf.size() > 12: buf.pop_front()

func _process(dt: float) -> void:
	if buf.is_empty(): return
	var rt: float = Time.get_ticks_msec() / 1000.0 - DELAY
	var a: Array = buf[0]
	var b: Array = buf[buf.size() - 1]
	for i in range(buf.size() - 1):
		if buf[i][0] <= rt and buf[i + 1][0] >= rt:
			a = buf[i]; b = buf[i + 1]; break
	var u := 1.0
	if b[0] > a[0]: u = clampf((rt - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	elif rt < a[0]: u = 0.0
	var A: PackedFloat32Array = a[1]
	var B: PackedFloat32Array = b[1]
	# r: x y z yaw vx vz crouch raise aim flags extra
	var pa := Vector3(A[0], A[1], A[2]); var pb := Vector3(B[0], B[1], B[2])
	global_position = pa.lerp(pb, u) if pa.distance_to(pb) < 4.0 else pb
	visible = not room_hidden
	var ny: float = lerp_angle(A[3], B[3], u)
	actor.turn_rate = wrapf(ny - body_yaw, -PI, PI) / maxf(dt, 0.001)
	body_yaw = ny
	actor.rotation.y = body_yaw
	velocity = Vector3(lerpf(A[4], B[4], u), 0, lerpf(A[5], B[5], u))
	actor.vel_local = actor.global_transform.basis.inverse() * velocity
	actor.grounded = true
	actor.crouch_target = B[6]
	actor.raise_target = B[7]
	actor.aim_pitch = lerpf(A[8], B[8], u)
	var flags := int(B[9])
	aware_f = flags & 2 != 0
	lookout = flags & 64 != 0
	raid_npc = flags & 128 != 0
	ambushable = flags & 256 != 0
	actor.blind = (flags >> 3) & 3
	if kind == 1:
		var pi_ := int(B[10])
		var all := [{}, CIV.HUNCH, CIV.REACH, CIV.FLAIL, CIV.COWERP, CIV.SITP, CIV.TALK]
		actor.civ_pose = all[clampi(pi_, 0, all.size() - 1)]
		if level.cam: actor.lod = level.cam.global_position.distance_to(global_position) > 14.0
	else:
		actor.lean = B[10]
	var dd := flags & 1 != 0
	if dd and not actor.dead:
		actor.die(randi() % 2)
		if kind == 1 and flags & 32 == 0: actor.death_t = 0.9     # a sleeping Afflicted, not a body
	elif not dd and actor.dead and not is_dog:
		actor.dead = false; actor.frozen = false
		actor.model.rotation = Vector3.ZERO; actor.model.position = Vector3.ZERO
	# a real kill (not a dormant Afflicted curled up) switches the hit boxes off
	var killed := flags & 32 != 0
	if killed != dead:
		dead = killed
		head_b.get_child(0).disabled = dead
		body_b.get_child(0).disabled = dead
	if not is_dog: head_b.get_child(0).position.y = 1.62 - 0.45 * actor.crouch
	vis_t -= dt
	if vis_t <= 0.0:
		vis_t = 0.25 + randf() * 0.1
		_target_visible_cached = false
		if aware_f and not dead and team == "enemy" and level.cam and level.cam.global_position.distance_to(global_position) < 46.0:
			var q := PhysicsRayQueryParameters3D.create(level.cam.global_position, chest(), 1)
			_target_visible_cached = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
