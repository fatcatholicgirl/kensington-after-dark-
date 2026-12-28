## Host-side counterattack. Plan one wave at a time so losses at the door
## can change the next attack. Navigation and gunfire still belong to the NPCs.
extends RefCounted

const WAVE_SIZE := 4
const PREP_SECONDS := 8.0
const REGROUP_MIN := 8.0
const REGROUP_MAX := 13.0
const RESET_SECONDS := 3.5
var regroup_elapsed := 0.0
var reset_elapsed := 0.0
const FRONT := "front"
const REAR := "rear"
const FLASH = preload("res://scripts/game/retake_flash.gd")
const STACK_TIMEOUT := 4.2
var flash = FLASH.new()
var next_flash := 0.0
var flash_wave := -1
var reported := Vector3.INF
var report_until := 0.0
var start_wave := 0.0
var wave := 0
var forming_until := 0.0
var ready_front := false
var ready_rear := false
var cover_assigned := false
var rear_lead := false
var held := {}
var scan_left := 0.0
var orders: Array = []
var attackers: Array = []
var losses := {}
var side := 1.0
var next_slot := 0
var next_flank := 0

func _plan(now: float) -> void:
	# Count casualties once, even when an earlier attacker outlives their wave.
	losses.clear()
	var rear_losses := 0
	var guarded := 0
	for i in range(attackers.size() - 1, -1, -1):
		var n = attackers[i]
		if is_instance_valid(n):
			if not n.dead: continue
			var route: String = n.retake_entry
			losses[route] = losses.get(route, 0) + 1
			if route != FRONT: rear_losses += 1
			if n.killer_team == "player": guarded += 1 if route == FRONT else -1
		attackers.remove_at(i)
	var front_losses: int = losses.get(FRONT, 0)
	# Send both approaches early. The second pair reinforces the lane
	# where the previous attack survived instead of repeating a wipe.
	if wave == 0: side = 1.0 if randf() < 0.5 else -1.0
	else: side = -side
	# If both lanes were wiped, break the tie by avoiding the player's
	# stronger sector. Don't send the identical formation into a wipe.
	if front_losses == rear_losses and front_losses >= 2 and guarded == 0:
		guarded = 1 if randf() < 0.5 else -1
	if front_losses > rear_losses or (front_losses == rear_losses and guarded > 0):
		orders = [REAR, FRONT, REAR, REAR]
	elif rear_losses > front_losses or (front_losses == rear_losses and guarded < 0):
		orders = [FRONT, REAR, FRONT, FRONT]
	else:
		orders = [FRONT, REAR, REAR, FRONT] if randf() < 0.5 else [REAR, FRONT, FRONT, REAR]
	next_slot = 0
	wave += 1
	start_wave = now
	forming_until = now + STACK_TIMEOUT
	ready_front = false
	ready_rear = false
	cover_assigned = false
	rear_lead = false

func _rear_routes(raid) -> Array:
	var routes := [raid.rear_entry()]
	if raid.inworld and raid.ROOMS.has("fire_landing"): routes.append("fire")
	if raid.door_by.has("back1"): routes.append("back1")
	# Rotate equally safe doors. Keep the risky ones as fallbacks if the yard is blocked.
	var safe := []
	var exposed := []
	for i in routes.size():
		var route: String = routes[(next_flank + i) % routes.size()]
		if losses.has(route): exposed.append(route)
		else: safe.append(route)
	return safe + exposed

func next_delay() -> float:
	if next_slot == WAVE_SIZE:
		regroup_elapsed = 0.0
		reset_elapsed = 0.0
		return REGROUP_MIN
	# The second pair follows the first through the breach.
	if next_slot == 2: return randf_range(1.5, 2.0)
	return randf_range(0.4, 0.6)

# Give the defenders time to move after breaking up a push. Don't let
# a straggler or an inaccessible yard hold the next wave indefinitely.
func countdown(timer: float, dt: float) -> float:
	if next_slot != WAVE_SIZE: return maxf(timer - dt, 0.0)
	regroup_elapsed += dt
	reset_elapsed += dt
	var alive := 0
	for n in attackers:
		if not is_instance_valid(n) or n.dead or n.retake_wave != wave: continue
		alive += 1
		if alive >= 2:
			reset_elapsed = 0.0
			break
	var remaining := maxf(REGROUP_MIN - regroup_elapsed, RESET_SECONDS - reset_elapsed)
	return maxf(0.0, minf(remaining, REGROUP_MAX - regroup_elapsed))

# Share only a confirmed, stationary sighting. A flanker can throw at
# that fixed point after contact is lost, even if the defender has left.
func tick(raid, dt: float) -> void:
	flash.tick(raid, dt)
	if raid.netc or not raid.extracting: return
	scan_left -= dt
	if scan_left > 0: return
	scan_left = 0.1
	var now: float = raid.entry_clock
	for pl in raid.L.players_list() + raid.L.squad_list():
		if pl.dead or ("has_data" in pl and not pl.has_data): continue
		if not held.has(pl) or pl.global_position.distance_squared_to(held[pl].at) > 1.65 * 1.65:
			held[pl] = {"at":pl.global_position, "since":now}
	var squad_mark := Vector3.INF
	for n in attackers:
		if n.dead or n.stun_t > 0 or not n._target_visible_cached: continue
		var target = n.target
		if not is_instance_valid(target) or target.dead or not held.has(target): continue
		if now - held[target].since < 2.2 or not n._los(target): continue
		if target in raid.L.squad:
			squad_mark = target.global_position
			continue
		reported = target.global_position
		report_until = now + 8.0
		break
	if wave == flash_wave or now < next_flash or flash.left > 0: return
	var mark := reported if now < report_until else squad_mark
	if not mark.is_finite() or (now >= report_until and now - start_wave < 4.4): return
	for n in attackers:
		if n.dead or n.stun_t > 0 or n.actor.reloading(): continue
		if flash.try_throw(raid, n, mark):
			flash_wave = wave
			next_flash = now + 10.0
			n.actor.throw_t = 0.2
			n.next_shot = maxf(n.next_shot, n.clock + 0.6)
			break

# Stack on the assigned approach. A blocked yard or a dead partner can
# delay a push, never permanently lock an attacker outside.
func wait_at_door(raid, n, distance: float) -> bool:
	var front: bool = n.retake_entry == FRONT
	if n.retake_wave == wave and distance < (3.4 if front else 1.9):
		if front: ready_front = true
		else: ready_rear = true
		if ready_front and ready_rear: forming_until = 0.0
	if flash.left > 0 and n.global_position.distance_squared_to(flash.end) < 36.0: return true
	if n.retake_wave != wave or raid.entry_clock >= forming_until: return false
	if n._target_visible_cached and n.target and n.target.actor.reloading():
		forming_until = 0.0
		return false
	return distance < (3.4 if front else 1.9) and not (ready_front and ready_rear)

func send(raid) -> bool:
	if orders.is_empty() or next_slot == WAVE_SIZE: _plan(raid.entry_clock)
	var order: String = orders[next_slot]
	var lane := side if next_slot < 2 else -side
	var feet := Vector3.INF
	var entry := FRONT
	if order != REAR:
		# Approach from the window side to cover the entry team's crossing.
		feet = _street_spawn(raid, 1.0 if not cover_assigned and raid.firing_window.panel else lane)
	if feet == Vector3.INF:
		# A blocked curb shouldn't cancel the whole wave. Alternate levels
		# when a fire escape actually exists at this address.
		for candidate in _rear_routes(raid):
			feet = _rear_spawn(raid, candidate, lane)
			if feet != Vector3.INF:
				entry = candidate
				next_flank += 1
				order = REAR
				break
	if feet == Vector3.INF and order == REAR:
		order = FRONT
		feet = _street_spawn(raid, lane)
	if feet == Vector3.INF: return false
	# A support guard is a mobile point man, not a separate spawn route.
	var point := order == FRONT and not cover_assigned
	if point: cover_assigned = true
	var arch := "rifleman" if point else "rusher"
	var kit: Array = raid._lay_kit(int(raid.cfg.get("tier", 3)), arch, raid.wave_index)
	if point and raid.firing_window.panel and kit[1] == "glock17": kit[1] = "mp5"
	var n = raid.L.spawn_npc(kit[0], kit[1], "enemy", arch, feet, raid.fyaw + (0.0 if order == REAR else PI))
	n.raid_npc = true
	n.retake_entry = entry
	n.retake_wave = wave
	if point and raid.firing_window.panel: n.window_until = n.clock + 4.8
	var door: Dictionary = raid.door_by[entry]
	var inside := Vector3.BACK if order == REAR else Vector3.FORWARD
	n.entry_goal = raid.G(raid._dc(door) + inside * 1.25)
	n.post = n.entry_goal
	var sweep: Vector3 = raid.stash_pos
	if order == REAR:
		sweep = raid._dc(raid.door_by.front) + Vector3.FORWARD * 2.6
		if next_slot != 0: raid._say("RETAKE  /  " + warning(entry), 1.6)
		# Lead goes through the back rooms, the next shooter engages the
		# defenders there. The destination comes from the floor plan.
		if not rear_lead: n.sweep_goal = raid.G(sweep)
		rear_lead = true
	elif not point:
		n.sweep_goal = raid.G(sweep)
	n.hear(raid.G(sweep), null)
	n.goal = raid.G(sweep)
	raid.guards.append(n)
	attackers.append(n)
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
