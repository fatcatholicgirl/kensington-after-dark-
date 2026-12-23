## Host-side counterattack. Plan one wave at a time so losses at the door
## can change the next attack. Navigation and gunfire still belong to the NPCs.
extends RefCounted

const WAVE_SIZE := 4
const FRONT := "front"
const REAR := "rear"
const SUPPORT := "support"
var orders: Array = []
var last_wave: Array = []
var side := 1.0
var next_slot := 0
var next_flank := 0

func _plan() -> void:
	var front_losses := 0
	for n in last_wave:
		if is_instance_valid(n) and n.dead and n.retake_entry == FRONT:
			front_losses += 1
	# Send a second pair around the back if the street push was wiped.
	if last_wave.is_empty():
		side = 1.0 if randf() < 0.5 else -1.0
		orders = [FRONT, REAR, SUPPORT, FRONT] if randf() < 0.5 else [FRONT, SUPPORT, REAR, FRONT]
	else:
		side = -side
		if front_losses >= 2:
			orders = [REAR, SUPPORT, FRONT, REAR]
		elif randf() < 0.5:
			orders = [SUPPORT, FRONT, FRONT, REAR]
		else:
			orders = [REAR, FRONT, SUPPORT, FRONT]
	next_slot = 0
	last_wave.clear()

func next_delay() -> float:
	if next_slot == WAVE_SIZE: return randf_range(2.7, 4.2)
	# Two quick arrivals, then a beat before the second pair.
	return randf_range(1.05, 1.85) if next_slot == 2 else randf_range(0.4, 0.8)

func send(raid) -> bool:
	if orders.is_empty() or next_slot == WAVE_SIZE: _plan()
	var order: String = orders[next_slot]
	var lane := side if next_slot < 2 else -side
	var feet := Vector3.INF
	var entry := FRONT
	if order != REAR:
		feet = _street_spawn(raid, -side if order == SUPPORT else lane)
	if feet == Vector3.INF:
		# A blocked curb shouldn't cancel the whole wave. Alternate levels
		# when a fire escape actually exists at this address.
		var routes := [raid.rear_entry()]
		if raid.inworld and raid.ROOMS.has("fire_landing"): routes.append("fire")
		if raid.door_by.has("back1"): routes.append("back1")
		for i in routes.size():
			var candidate: String = routes[(next_flank + i) % routes.size()]
			feet = _rear_spawn(raid, candidate, lane)
			if feet != Vector3.INF:
				entry = candidate
				next_flank += i + 1
				order = REAR
				break
	if feet == Vector3.INF and order == REAR:
		order = FRONT
		feet = _street_spawn(raid, lane)
	if feet == Vector3.INF: return false
	var arch := "rifleman" if order == SUPPORT else "rusher"
	var kit: Array = raid._lay_kit(int(raid.cfg.get("tier", 3)), arch, raid.wave_index)
	var n = raid.L.spawn_npc(kit[0], kit[1], "enemy", arch, feet, raid.fyaw + (0.0 if order == REAR else PI))
	n.raid_npc = true
	n.post = feet
	n.retake_entry = entry if order == REAR else order
	# Rear rushers sweep toward the front room. Street rushers go for the
	# objective. They can only fire on contact, never on a guessed position.
	var sweep: Vector3 = raid.stash_pos
	if order == REAR:
		var door = raid.door_by[entry]
		n.entry_goal = raid.G(raid._dc(door) + Vector3.BACK * 1.25)
		sweep = Vector3(-1.6, 0, -2.6)
		if next_slot != 0: raid._say("RETAKE  /  " + warning(entry), 1.6)
	elif order == FRONT:
		n.entry_goal = raid.G(Vector3(-1.6, 0, -1.25))
	n.hear(raid.G(sweep), null)
	raid.guards.append(n)
	last_wave.append(n)
	next_slot += 1
	return true

func warning(entry: String) -> String:
	return "FIRE ESCAPE" if entry == "fire" else "REAR DOOR"

# Avoid spawning in a defender's face or in view through an already open
# rear door. A guarded yard redirects that attacker to the street instead.
func _rear_spawn(raid, entry: String, lane: float) -> Vector3:
	var d = raid.door_by.get(entry)
	if not d: return Vector3.INF
	var c: Vector3 = raid._dc(d)
	var space = raid.L.get_world_3d().direct_space_state
	var body := _capsule(1.8, 3)
	var path := _capsule(1.25, 1)
	var outside := "fire_landing" if entry == "fire" else ("yard" if raid.inworld else "backalley")
	var approach: Vector3 = raid.G(c + Vector3(0, 1.0, -1.36))
	# Use the width of the yard if the first few positions are occupied.
	# The second rank leaves enough room for a capsule to pass the first.
	var bounds: Array = raid.ROOMS[outside]
	var ranks := ceili(maxf(bounds[1] - c.x, c.x - bounds[0]))
	for i in 2 * (ranks * 2 + 1):
		var j := i % (ranks * 2 + 1)
		var offset := (ranks - floori(j / 2.0)) * (lane if j % 2 == 0 else -lane)
		var local := c + Vector3(offset, 0.05, -1.67 if i <= ranks * 2 else -0.8)
		if local.x < bounds[0] + 0.5 or local.x > bounds[1] - 0.5: continue
		if raid.room_of(local) != outside: continue
		var feet: Vector3 = raid.G(local)
		var support: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.1, feet - Vector3.UP * 0.28, 1))
		if support.is_empty() or support.normal.y < 0.85: continue
		body.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * 0.9)
		if not space.intersect_shape(body, 1).is_empty(): continue
		if not _clear_path(space, path, feet + Vector3.UP, approach): continue
		var exposed := false
		for pl in raid.L.players_list():
			if pl.dead or ("has_data" in pl and not pl.has_data): continue
			if raid.room_of(raid.lp(pl)) == outside or pl.global_position.distance_to(feet) < 3.0:
				exposed = true
				break
			if d.open and space.intersect_ray(PhysicsRayQueryParameters3D.create(pl.global_position + Vector3.UP * 1.5, feet + Vector3.UP * 1.3, 1)).is_empty():
				exposed = true
				break
		if not exposed: return feet
	return Vector3.INF

func _capsule(height: float, mask: int) -> PhysicsShapeQueryParameters3D:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = mask
	return query

func _clear_path(space, query, start: Vector3, end: Vector3) -> bool:
	query.transform = Transform3D(Basis.IDENTITY, start)
	query.motion = end - start
	return space.cast_motion(query)[0] >= 1.0

# Probe both ends of the street, preferring the assigned side. Keep the
# narrow-stoop fallback when even the last few feet graze a railing.
func _street_spawn(raid, lane: float) -> Vector3:
	var space = raid.L.get_world_3d().direct_space_state
	var body := _capsule(1.8, 3)
	var path := _capsule(1.25, 1)
	var door_pos: Vector3 = raid._dc(raid.door_by.front)
	var approach: Vector3 = raid.G(door_pos + Vector3(0, 1.05, 1.0))
	var fallback := Vector3.INF
	for depth in [11.0, 9.0, 7.0, 5.0, 3.0, 2.0, 1.45]:
		for offset in [6.4, 4.8, 3.2, 1.6, -6.4, -4.8, -3.2, -1.6, 0.85, -0.85, 0.0]:
			var point: Vector3 = raid.G(door_pos + Vector3(offset * lane, 0, depth))
			var floor_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.9, point - Vector3.UP * 2.0, 1))
			if floor_hit.is_empty() or floor_hit.normal.y < 0.8 or floor_hit.position.y > point.y + 0.35: continue
			var feet: Vector3 = floor_hit.position + Vector3.UP * 0.05
			body.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * 0.9)
			if not space.intersect_shape(body, 1).is_empty(): continue
			if _clear_path(space, path, feet + Vector3.UP, approach): return feet
			if fallback == Vector3.INF and space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP, approach, 1)).is_empty():
				fallback = feet
	return fallback
