## t109u trap-house guard dog. A box-built pit mix on the NPC base class so the squad, the bot and the HUD treat it as a
## hostile (L.npcs + raid.guards). Lies by a guard post; a noise or a sight within 14 m and it runs you down and bites.
## t109u phase 3: co-op too - the host runs it, the client sees a DogVis ghost (net_ghost.gd) from the same snapshots.
extends "res://scripts/game/npc.gd"

const DOGBODY = preload("res://scripts/game/dog_body.gd")

class DogBody extends Node3D:
	var crouch := 0.0
	# fields the co-op snapshot packs for every NPC actor (net.gd)
	var dead := false
	var frozen := false
	var blind := 0
	var crouch_target := 0.0
	var raise_target := 0.0
	var aim_pitch := 0.0
	var lean := 0.0
	func hit(_a, _b) -> void: pass
	func die(_i) -> void: pass
	func reloading() -> bool: return false

## client-side look of a host dog (net_ghost.gd uses it in place of the humanoid actor)
class DogVis extends Node3D:
	var crouch := 0.0
	var dead := false
	var frozen := false
	var blind := 0
	var crouch_target := 0.0
	var raise_target := 0.0
	var aim_pitch := 0.0
	var lean := 0.0
	var turn_rate := 0.0
	var vel_local := Vector3.ZERO
	var grounded := true
	var lod := false
	var lod_div := 1
	var civ_pose := {}
	var death_t := 0.0
	var model: Node3D
	var legs: Array = []
	var gait := 0.0
	signal footstep(s)
	func _init() -> void:
		model = Node3D.new(); add_child(model)
		legs = preload("res://scripts/game/dog_body.gd").build_body(model)
	func hit(_a, _b) -> void: pass
	func kick(_a) -> void: pass
	func reloading() -> bool: return false
	func die(_i) -> void:
		dead = true; model.rotation.z = PI * 0.5; model.position.y = 0.12
	func _process(dt: float) -> void:
		if dead: return
		var sp := Vector2(vel_local.x, vel_local.z).length()
		gait += dt * (15.0 if sp > 1.0 else 4.0)
		for i in legs.size():
			(legs[i] as Node3D).rotation.x = sin(gait + (PI if i % 3 == 0 else 0.0)) * (0.6 if sp > 1.0 else 0.1)

var R
var body: DogBody
var legs: Array = []
var hb: StaticBody3D
var bite_t := 0.0
var run := false
var gait := 0.0
var bark_t := 0.0
var hunt = null

func setup_dog(lv, raid) -> void:
	level = lv; R = raid; team = "enemy"; arch = "dog"; model_name = "dog"; gun_id = ""
	hp = 45.0; max_hp = 45.0
	collision_layer = 2; collision_mask = 1
	var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.22; cap.height = 0.6
	cs.shape = cap; cs.position.y = 0.32; add_child(cs)
	body = DogBody.new(); add_child(body)
	actor = body
	legs = DOGBODY.build_body(body)
	hb = StaticBody3D.new(); hb.collision_layer = 4; hb.collision_mask = 0
	var hc := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(0.42, 0.62, 1.05); hc.shape = bs; hb.add_child(hc)
	hb.set_meta("npc", self); hb.set_meta("part", "body")
	add_child(hb); hb.top_level = true
	head_box = hb; body_box = hb
	body_yaw = randf() * TAU
	state = S.IDLE
	post = global_position

func _b(par: Node3D, c: Vector3, s: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = s; mi.mesh = bm; mi.material_override = m
	par.add_child(mi); mi.position = c
	mi.layers = 2 | 1
	return mi

func chest() -> Vector3: return global_position + Vector3(0, 0.5, 0)
func aware() -> bool: return run
func _los(t) -> bool:
	var a := global_position + Vector3(0, 0.6, 0)
	var b: Vector3 = t.global_position + Vector3(0, 1.0, 0)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()

func hear(pos: Vector3, src) -> void:
	if dead: return
	if pos.distance_to(global_position) < 16.0: _wake(src)

func _wake(src) -> void:
	if run: return
	run = true; state = S.COMBAT
	hunt = src if src != null and "global_position" in src else level.player
	level.audio.play3d("dog_growl", global_position + Vector3(0, 0.5, 0), 2.0, 0.08)
	if level.net: level.net.sfx_at("dog_growl", global_position + Vector3(0, 0.5, 0), 2.0)
	bark_t = 0.9
	print("DOGWAKE at=(%.1f,%.1f)" % [global_position.x, global_position.z])

func take_damage(dmg: float, dir: Vector3, head: bool, from, melee := false, quiet := false) -> bool:
	if dead: return false
	hp -= dmg
	if hp <= 0.0:
		killer_team = "squad" if (from and from != level.player and "team" in from and from.team == "squad") else "player"
		_die(dir, head)
		return true
	if not quiet:
		_wake(from if from != null else level.player)
	return false

func _die(dir: Vector3, _head: bool) -> void:
	dead = true; state = S.DEAD; run = false; body.dead = true
	body.rotation.z = PI * 0.5; body.position.y = 0.12
	hc_off()
	level.on_npc_dead(self)

func hc_off() -> void:
	(get_child(0) as CollisionShape3D).disabled = true
	(hb.get_child(0) as CollisionShape3D).disabled = true

func _physics_process_x(dt: float) -> void:
	clock += dt
	if dead: return
	hb.global_position = global_position + Vector3(0, 0.42, 0)
	hb.rotation.y = body_yaw
	if not is_on_floor(): velocity.y -= 14.0 * dt
	else: velocity.y = 0.0
	if not run:
		think -= dt
		if think <= 0.0:
			think = 0.3
			for c in level.players_list():
				if c != null and not c.dead and c.global_position.distance_to(global_position) < 14.0 and _los(c): _wake(c); break
		velocity.x = 0.0; velocity.z = 0.0
		move_and_slide()
		return
	if hunt == null or not is_instance_valid(hunt) or hunt.dead:
		hunt = null
		var bd := 1e9
		for c in level.players_list():
			if c != null and not c.dead and c.global_position.distance_to(global_position) < bd: bd = c.global_position.distance_to(global_position); hunt = c
		if hunt == null:
			run = false; return
	var tp: Vector3 = hunt.global_position
	var d := tp - global_position; d.y = 0
	var step: Vector3 = R.nav_step(self, global_position, tp) if R else tp
	var mv := step - global_position; mv.y = 0
	if d.length() > 1.0 and mv.length() > 0.05:
		mv = mv.normalized()
		velocity.x = mv.x * 6.2; velocity.z = mv.z * 6.2
		body_yaw = lerp_angle(body_yaw, atan2(-mv.x, -mv.z), 1.0 - exp(-dt * 10.0))
		gait += dt * 15.0
	else:
		velocity.x = 0.0; velocity.z = 0.0
		if d.length() > 0.05: body_yaw = lerp_angle(body_yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 10.0))
		gait += dt * 4.0
	move_and_slide()
	body.rotation.y = body_yaw
	for i in legs.size():
		(legs[i] as Node3D).rotation.x = sin(gait + (PI if i % 3 == 0 else 0.0)) * 0.6
	bite_t -= dt
	bark_t -= dt
	if bark_t <= 0.0:
		bark_t = randf_range(1.6, 2.8)
		level.audio.play3d("dog_bark", global_position + Vector3(0, 0.55, 0), 3.0, 0.1)
		if level.net: level.net.sfx_at("dog_bark", global_position + Vector3(0, 0.55, 0), 3.0)
	if d.length() < 1.15 and absf(tp.y - global_position.y) < 1.0 and bite_t <= 0.0:
		bite_t = 0.75
		level.audio.play3d("hit_body", global_position + Vector3(0, 0.5, 0), -2.0, 0.1)
		if hunt == level.player: level.player.take_damage(11.0, global_position)
		elif "is_puppet" in hunt: hunt.take_damage(11.0, global_position)     # co-op partner: net.hurt_peer
		elif "team" in hunt and hunt.team == "squad": hunt.take_damage(8.0, (hunt.global_position - global_position).normalized(), false, self)
