## Arcade throwable. The host simulates damage. Clients animate a matching
## throw and reconcile the effect at the host's final position.
extends CharacterBody3D

const CAPACITY := 5
const FUSE := 1.9
const RADIUS := 11.0
const SELF_RADIUS := 5.5
const BALL_RADIUS := 0.09

# Sweep the actual grenade, including its width, before spending one.
# Closed raid doors are intentional targets. A nearby wall or ledge is not.
static func can_release(space: PhysicsDirectSpaceState3D, start: Vector3, motion: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = BALL_RADIUS
	query.shape = ball
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, start)
	if not space.intersect_shape(query, 1).is_empty(): return false
	query.motion = motion.normalized() * 1.6
	var sweep := space.cast_motion(query)
	if sweep[0] >= 1.0: return true
	query.transform.origin += query.motion * sweep[1]
	query.motion = Vector3.ZERO
	query.margin = 0.01
	var hits := space.intersect_shape(query, 4)
	for hit in hits:
		if not hit.collider.is_in_group(&"raid_door"): return false
	return not hits.is_empty()

var L
var source
var serial: int
var remaining := FUSE
var replica := false
var resting := false
var marker: MeshInstance3D
var glow: StandardMaterial3D

func launch(level, who, id: int, start: Vector3, motion: Vector3, remote: bool) -> void:
	L = level
	source = who
	serial = id
	replica = remote
	collision_layer = 0
	collision_mask = 1
	global_position = start
	velocity = motion
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = BALL_RADIUS
	shape.shape = ball
	add_child(shape)
	marker = MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.095
	mesh.height = 0.19
	mesh.radial_segments = 12
	mesh.rings = 6
	marker.mesh = mesh
	glow = StandardMaterial3D.new()
	glow.albedo_color = Color("584c2b")
	glow.emission_enabled = true
	glow.emission = Color("ff7926")
	marker.material_override = glow
	marker.layers = 3
	add_child(marker)
	if who == level.player: add_to_group(&"own_frag")
	reset_physics_interpolation()

func _physics_process(dt: float) -> void:
	remaining -= dt
	glow.emission_energy_multiplier = 0.4 + 3.0 * pow(sin(remaining * (19 if remaining < 0.55 else 10)), 2)
	if remaining <= 0.0:
		if not replica:
			detonate()
		elif remaining < -2.0:
			queue_free()
		return
	if resting: return
	velocity.y -= 16.0 * dt
	var time := dt
	for bounce in 3:
		var motion := velocity * time
		if motion.is_zero_approx(): break
		var hit := move_and_collide(motion)
		if not hit: break
		var normal := hit.get_normal()
		var impact := maxf(0.0, -velocity.dot(normal))
		time *= clampf(hit.get_remainder().length() / motion.length(), 0.0, 1.0)
		# A wooden door absorbs the impact. In a room, lose speed on the
		# first bounce instead of ricocheting all the way back to the thrower.
		if hit.get_collider().is_in_group(&"raid_door"):
			velocity = velocity.slide(normal) * 0.18
		elif L.in_raid_room(global_position):
			velocity = velocity.slide(normal) * 0.44 + normal * impact * 0.12
		else:
			velocity = velocity.slide(normal) * 0.78 + normal * impact * 0.46
		if impact > 2.0: L.audio.play3d("frag_bounce", global_position, clampf(impact - 13.0, -11.0, -2.0))
		if normal.y > 0.65 and velocity.length() < 1.5:
			resting = true
			velocity = Vector3.ZERO
			break

## Enemies take the blast through cover. Walls still stop it for the thrower.
func _damage(at: Vector3) -> float:
	var d := global_position.distance_to(at)
	if d >= RADIUS: return 0.0
	return 260.0 * (1.0 - smoothstep(4.0, RADIUS, d))

func _self_damage(at: Vector3) -> float:
	var harm := 64.0 * (1.0 - smoothstep(1.0, SELF_RADIUS, global_position.distance_to(at)))
	if harm <= 0.0: return 0.0
	var ray := PhysicsRayQueryParameters3D.create(global_position, at, 1)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return 0.0
	return harm

func detonate() -> void:
	if replica or is_queued_for_deletion(): return
	var hits := []
	var thrower = source if is_instance_valid(source) else null
	var exposed: Array = L.raid.exposed_doors(global_position) if L.raid else []
	# Only enemies and the thrower are affected. Damage may trigger wave
	# spawns, so iterate a snapshot and keep raid and stronghold callbacks.
	for n in L.npcs.duplicate():
		if not is_instance_valid(n) or n.dead or n.team != "enemy": continue
		var at: Vector3 = n.chest()
		var damage := _damage(at)
		if damage <= 0.0: continue
		var killed: bool = n.take_damage(damage, global_position.direction_to(at), false, thrower)
		hits.append([at, damage, killed])
	if thrower and not thrower.dead:
		var harm := _self_damage(thrower.global_position + Vector3.UP)
		if harm > 0.0: thrower.take_damage(harm, global_position)
	if thrower == L.player: credit(L, hits)
	# Resolve shielding before removing the door. A new room's guards must
	# not take damage from the blast that first unlocked their encounter.
	if L.raid: L.raid.blast_doors(exposed)
	L.notify_shot(global_position, 38.0, thrower)
	if L.net and L.net.is_host(): L.net.frag_burst(serial, global_position, hits if thrower and thrower != L.player else [])
	effect(L, global_position)
	queue_free()

static func credit(level, hits: Array) -> void:
	for h in hits:
		level.hud.hitmark(h[0], h[1], false, h[2])
		level.player.stats.dmg += h[1]
		if h[2]: level.player.stats.kills += 1

static func effect(level, pos: Vector3) -> void:
	level.audio.play3d("grenade_boom", pos, 0.0, 0.04)
	level.fx.flash_light(pos, 16.0)
	for i in 10:
		var normal := Vector3(1, 0.45, 0).rotated(Vector3.UP, TAU * i / 10.0)
		level.fx.puff(pos + normal * 0.25, "spark", normal)
		level.fx.puff(pos + normal * 1.4, "dust", normal)
	var dist: float = level.player.global_position.distance_to(pos)
	if dist < 18.0: level.player.shake = maxf(level.player.shake, 1.0 - dist / 18.0)
