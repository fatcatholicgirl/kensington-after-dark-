## Raid-only awareness. Guards own their perception and navigation, the host
## owns alarms and diversions, and each player keeps their own observations.
extends RefCounted

const REPORT := 1.1
const CONTACT := 3.2
const SWEEP := 9.0
const TAG_TIME := 0.45
const MEMORY := 12.0
const LURE_DELAY := 6.0
var L
var watch := []
var street_slow := 0.0
var warnings := {}
var remote_active := false
var remote_warned := false
var raid:
	get: return L.raid
var crew: Array:
	get: return watch + raid.guards if raid else watch
var active: bool:
	get:
		if raid: return not raid.extracting and raid.phase < 3
		if client: return remote_active
		for n in watch:
			if not n.dead: return true
		return false
var client: bool:
	get: return L.net != null and L.net.is_client()
var compromised: bool:
	get: return contact_left > 0.0 or (raid != null and raid.compromised) or (client and status == "ALERT")
var reports := {}
var contact_left := 0.0
var sweep_left := 0.0
var reflex_ready := 0.0
var lure_left := 0.0
var status := "HIDDEN"
var progress := 0.0
var bearing := Vector3.INF
var focus
var scan := 0.0
var tags := {}
var refresh := 0.0

func _init(owner) -> void:
	L = owner

func warned(door: Vector3) -> bool:
	if client: return remote_warned
	for pos in warnings:
		if L.ai_clock < warnings[pos] and door.distance_squared_to(pos) < 36.0 * 36.0:
			return true
	return false

func alarm(source := Vector3.INF) -> void:
	if client or not active: return
	if source.is_finite():
		# A relay from the next block must not erase the first caller's warning.
		for pos in warnings.keys():
			if L.ai_clock >= warnings[pos] or pos.distance_squared_to(source) < 4.0:
				warnings.erase(pos)
		warnings[source] = L.ai_clock + 35.0
	if raid: raid.compromised = true
	contact_left = CONTACT
	sweep_left = SWEEP
	reports.clear()

func investigate(n, pos: Vector3, approach: bool) -> void:
	n.state = n.S.SEARCH
	n.target = null
	n._target_visible_cached = false
	n._release_cover()
	n.search_started = n.clock
	n.glimpse = -10.0
	n.last_seen = pos
	n.goal = pos if approach else n.global_position
	n.sus = minf(n.sus, 0.55)
	n.wait = 0.0
	n.push_t = 0.0
	n.retreat_t = 0.0
	n.actor.lean = 0.0
	n.actor.blind = 0
	sweep_left = SWEEP

# A sighting has to survive the radio call. Shooting unsuppressed, a kick
# or an explosion raises the alarm immediately, including during this window.
func report(n, seen) -> void:
	if reports.has(n): return
	investigate(n, seen.global_position, false)
	n.sus = 1.0
	reports[n] = {"seen":seen, "left":REPORT}
	if reports.size() == 1:
		L.audio.play("ui", -6)
		if not (L.net and L.net.coop_live()) and reflex_ready <= 0 and (not raid or raid.slow_real <= 0):
			if raid: raid._slowmo(REPORT, 0.38)
			else:
				street_slow = REPORT
				Engine.time_scale = 0.38
			reflex_ready = 14.0

func _calls(real_dt: float) -> void:
	for n in reports.keys():
		var call: Dictionary = reports[n]
		var seen = call.seen
		if not is_instance_valid(n) or n.dead:
			reports.erase(n)
			continue
		if not is_instance_valid(seen) or seen.dead or n.stun_t > 0 or not n._can_see(seen):
			reports.erase(n)
			investigate(n, n.last_seen, true)
			continue
		call.left -= real_dt
		if call.left <= 0.0:
			if n.lookout and raid: raid.warn_entry()
			n._spot(seen)
			break
		if status != "CALLING" or progress < 1.0 - call.left / REPORT:
			status = "CALLING"
			progress = 1.0 - call.left / REPORT
			bearing = n.global_position

func _stand_down() -> void:
	for n in crew:
		if n.dead or n.arch == "dog" or n.state != n.S.SEARCH: continue
		n.state = n.S.IDLE if n.patrol.is_empty() else n.S.PATROL
		n.returning = n.patrol.is_empty()
		n.sus = 0
		n.wait = 0

func leave_house() -> void:
	for n in raid.guards:
		reports.erase(n)
		tags.erase(n)
	if focus in raid.guards:
		focus = null
		scan = 0
	if watch.is_empty():
		contact_left = 0
		sweep_left = 0
	for n in watch: n.visible = true

func tick(dt: float, real_dt: float) -> void:
	_update_tags(dt)
	if client: return
	reflex_ready = maxf(0, reflex_ready - real_dt)
	lure_left = maxf(0, lure_left - dt)
	status = "HIDDEN"
	bearing = Vector3.INF
	progress = 0
	if street_slow > 0:
		street_slow -= real_dt
		if street_slow <= 0 or raid or L.finished or L.player.dead:
			street_slow = 0
			if not raid or raid.slow_real <= 0: Engine.time_scale = 1.0
	if not active or L.finished or L.player.dead:
		reports.clear()
		contact_left = 0
		sweep_left = 0
		return
	_calls(real_dt)
	if compromised:
		contact_left -= dt
		for n in crew:
			if not n.dead and n.state in [n.S.COMBAT, n.S.ALERT] and n._target_visible_cached and n.target not in L.squad:
				contact_left = CONTACT
				break
		if contact_left > 0:
			status = "ALERT"
			progress = contact_left / CONTACT
			return
		# Break contact as a group. Only the last confirmed sighting survives.
		if raid: raid.compromised = false
		contact_left = 0.0
		sweep_left = SWEEP
		var scout := false
		for n in crew:
			if n.dead or n.arch == "dog" or n.state not in [n.S.COMBAT,n.S.ALERT]: continue
			var go: bool = not scout and n.arch != "heavy" and (not raid or n != raid.hvt)
			investigate(n, n.last_seen, go)
			scout = scout or go
	if not reports.is_empty(): return
	if sweep_left > 0:
		sweep_left = maxf(0, sweep_left - dt)
		if sweep_left == 0: _stand_down()
		else:
			status = "SEARCH"
			progress = sweep_left / SWEEP
	var highest := 0.04
	for n in crew:
		if n.dead or n.sus <= highest or n.clock - n.glimpse > 0.35: continue
		highest = n.sus
		status = "SUSPICIOUS"
		bearing = n.global_position
		progress = highest

# One investigator follows the sound. Do not give away the thrower or
# route through sealed doors, up a floor, or into the boss encounter.
func lure(who, direction: Vector3) -> bool:
	if client or not active or compromised or lure_left > 0 or not reports.is_empty(): return false
	if not direction.is_finite() or not direction.is_normalized() or who.dead: return false
	var start: Vector3 = who.global_position + Vector3.UP * (1.0 if who.crouched else 1.4)
	var space = L.get_world_3d().direct_space_state
	var end := start + direction * 11.0
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(start,end,1))
	if hit: end = hit.position + hit.normal * 0.2
	if start.distance_squared_to(end) < 1.0 or absf(end.y - start.y) > 2.0: return false
	var floor_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(end, end - Vector3.UP * 2.5, 1))
	if not floor_hit or floor_hit.normal.y < 0.8: return false
	var pos: Vector3 = floor_hit.position
	var best = null
	var distance := 9.0
	for n in crew:
		if n.dead or (raid and n == raid.hvt) or n.arch in ["dog","heavy","sniper"] or n.stun_t > 0: continue
		if n.state in [n.S.COMBAT,n.S.ALERT] or absf(n.global_position.y - pos.y) > 0.65: continue
		var d: float = n.global_position.distance_to(pos)
		if d < distance and n._clear(n.chest(), pos + Vector3.UP * 0.55):
			best = n
			distance = d
	lure_left = LURE_DELAY
	L.fx.casing(pos + Vector3.UP * 0.1, Vector3.UP * 1.1)
	L.audio.play3d("frag_bounce", pos, -2)
	if L.net: L.net.sfx_at("frag_bounce",pos,-2)
	if best: investigate(best, pos, true)
	return true

func observe(n, dt: float) -> void:
	if n == null or n.dead or n.team != "enemy" or not (n.lookout or n.raid_npc or L.mode == "raid") or L.player.ads < 0.65:
		focus = null
		scan = 0.0
		return
	if n != focus:
		focus = n
		scan = 0.0
	scan = minf(TAG_TIME, scan + dt)
	if scan >= TAG_TIME and not tags.has(n):
		tags[n] = {"at":n.global_position, "left":MEMORY, "visible":true}
		L.audio.play("ui", -11)

func _update_tags(dt: float) -> void:
	if tags.is_empty(): return
	refresh -= dt
	if refresh > 0: return
	var elapsed := 0.12 - refresh
	refresh = 0.12
	var camera = L.cam
	var space = L.get_world_3d().direct_space_state
	for n in tags.keys():
		if not is_instance_valid(n) or n.dead:
			tags.erase(n)
			continue
		var tag: Dictionary = tags[n]
		var chest: Vector3 = n.chest()
		tag.visible = camera.is_position_in_frustum(chest) and space.intersect_ray(
			PhysicsRayQueryParameters3D.create(camera.global_position, chest, 1)).is_empty()
		if tag.visible:
			tag.at = n.global_position
			tag.left = MEMORY
		else:
			tag.left -= elapsed
			if tag.left <= 0: tags.erase(n)
