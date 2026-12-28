## t96u co-op: the OTHER player as seen on this machine (host: the client's player; client: the host's player).
## Kinematic body on layer 2 (NPCs + you bump into it), Reid rig + the 3 guns, Philly name over the head.
## State arrives at 30 Hz (net.gd x_pstate) and is played back 100 ms late with interpolation.
## Host NPCs target it like the local player (level.players_list) and hurt it through net.hurt_peer.
extends CharacterBody3D
const FRAG = preload("res://scripts/game/frag.gd")
const ACTOR = preload("res://scripts/game/actor.gd")
const WEAPON = preload("res://scripts/game/weapon.gd")
const DB = preload("res://scripts/game/weapons_db.gd")
const DELAY := 0.1

var is_puppet := true
var team := "player"
var is_dummy := false
var level
var peer_id := 0
var pname := ""
var actor
var guns: Array = []
var gi := 0
var frags := FRAG.CAPACITY
var frag_ready := 0.0
var noise_t := 0.0
var dead := false
var crouched := false
var in_cover := false
var cover_n := Vector3.ZERO
var cover_low := false
var ads := 0.0
var vault_t := -1.0
var slide_t := -1.0
var hp := 100.0
var yaw := 0.0
var pitch := 0.0
var has_data := false
var buf: Array = []          # [t_local, PackedFloat32Array]
var label: Label3D
var was_reload := false
var shape: CollisionShape3D

func setup(lv, id: int, nm: String, pos: Vector3) -> void:
	level = lv; peer_id = id; pname = nm
	name = "Partner_%d" % id
	collision_layer = 0          # players pass through each other (no depenetration launches on respawn / overlap)
	collision_mask = 0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	shape = CollisionShape3D.new()
	var cs := CapsuleShape3D.new(); cs.radius = 0.32; cs.height = 1.8
	shape.shape = cs; shape.position.y = 0.9
	add_child(shape)
	actor = ACTOR.new()
	add_child(actor)
	actor.setup("assets/characters/v3_reid.glb")
	actor.footstep.connect(func(_s): level.audio.footstep(global_position, -10.0))
	for wid in DB.ORDER:
		var w = WEAPON.new()
		w.setup(wid, true)
		guns.append(w)
	actor.equip(guns[0])
	actor.stow(guns[1], "back2")
	actor.stow(guns[2], "hip")
	label = Label3D.new()
	label.text = nm
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0016
	label.font_size = 22
	label.outline_size = 6
	label.modulate = Color(1.0, 0.86, 0.35)
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.position = Vector3(0, 2.15, 0)
	add_child(label)
	global_position = pos
	print("NETPUPPET %s (peer %d)" % [nm, id])

func push(d: PackedFloat32Array) -> void:
	if d.size() < 19: return
	var sc: int = int(d[19]) if d.size() > 19 else 0
	if sc != level.net.scene_code():      # t98u: partner is still in the other scene (raid fade-load in progress)
		visible = false; buf.clear(); has_data = false
		return
	visible = true
	buf.append([Time.get_ticks_msec() / 1000.0, d])
	if buf.size() > 24: buf.pop_front()
	has_data = true

func muzzle() -> Vector3:
	return guns[gi].muzzle_pos()

func show_shot(quiet: bool) -> void:
	if not quiet: guns[gi].show_flash()
	actor.kick(0.9)

## host NPC hit this puppet -> the real player lives on the other machine
func take_damage(dmg: float, from: Vector3) -> void:
	if dead: return
	level.net.hurt_peer(peer_id, dmg, from)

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
	var pa := Vector3(A[0], A[1], A[2]); var pb := Vector3(B[0], B[1], B[2])
	var pos := pa.lerp(pb, u) if pa.distance_to(pb) < 4.0 else pb      # respawn / regroup teleports snap
	global_position = pos
	yaw = lerp_angle(A[3], B[3], u)
	var by: float = lerp_angle(A[4], B[4], u)
	pitch = lerpf(A[5], B[5], u)
	velocity = Vector3(lerpf(A[6], B[6], u), lerpf(A[7], B[7], u), lerpf(A[8], B[8], u))
	var flags := int(B[16])
	# The host keeps its own count for validating remote throws.
	if level.net.is_client(): frags = (flags >> 8) & 7
	crouched = flags & 2 != 0
	in_cover = flags & 4 != 0
	ads = 1.0 if flags & 64 else 0.0
	if B.size() > 22:
		cover_n = Vector3(B[20], 0.0, B[21])
		cover_low = B[22] > 0.5
	vault_t = 0.0 if flags & 8 != 0 else -1.0
	slide_t = 0.0 if flags & 16 != 0 else -1.0
	hp = B[15]
	actor.turn_rate = wrapf(by - actor.rotation.y, -PI, PI) / maxf(dt, 0.001)
	actor.rotation.y = by
	actor.vel_local = actor.global_transform.basis.inverse() * Vector3(velocity.x, 0, velocity.z)
	actor.grounded = flags & 128 != 0 or vault_t >= 0.0
	actor.crouch_target = B[9]
	actor.raise_target = B[10]
	actor.sprint_target = B[11]
	noise_t -= dt
	if level.net.is_host() and not dead and actor.sprint_target > 0.5 and noise_t <= 0.0:
		level.notify_noise(global_position, 13.0 if level.in_raid_room(global_position) else 9.0, self)
		noise_t = 0.4
	actor.slide_target = B[12]
	actor.aim_pitch = lerpf(A[13], B[13], u)
	actor.blind = int(B[17])
	actor.lean = B[18]
	var ng := int(B[14])
	if ng != gi and ng >= 0 and ng < guns.size():
		actor.stow(guns[gi], "hip" if guns[gi].d.kind == "pistol" else ("back2" if guns[gi].id == "mp5" else "back"))
		gi = ng
		actor.equip(guns[gi])
	var rl := flags & 32 != 0
	if rl and not was_reload and not actor.reloading(): actor.start_reload(guns[gi].ammo <= 0)
	was_reload = rl
	var dd := flags & 1 != 0
	if dd and not dead:
		dead = true
		actor.die(randi() % 2)
		shape.disabled = true
		label.modulate = Color(0.9, 0.25, 0.2)
		label.text = pname + "  (DOWN)"
	elif not dd and dead:
		if level.net.is_host() and hp >= 99.0: frags = FRAG.CAPACITY   # full respawn only
		dead = false
		actor.dead = false; actor.frozen = false
		actor.model.rotation = Vector3.ZERO; actor.model.position = Vector3.ZERO
		shape.disabled = false
		label.modulate = Color(1.0, 0.86, 0.35)
		label.text = pname
