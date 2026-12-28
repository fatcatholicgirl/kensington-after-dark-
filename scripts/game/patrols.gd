## Host-owned sidewalk patrols. Their guards use normal enemy AI, hitboxes and
## co-op replication, but never count toward a stronghold or interior objective.
extends RefCounted

const PAIR_LIMIT := 2
const WATCH_LIMIT := 3
const BACKUP_DELAY := 4.0
const SCAN := 0.25
var L
var w
var routes := {}
var pairs := {}
var rest_until := {}
var next_scan := 0.0
var next_spawn := 3.0
var backup_ready := 0.0
var capsule := CapsuleShape3D.new()
var watches := {}
var doors := []
var next_watch := 0.0
var retry_watch := {}

func setup(world, level) -> void:
	w = world
	L = level
	capsule.radius = 0.34
	capsule.height = 1.8
	# These are continuous, prevalidated sidewalk runs, spaced every 2.5 m.
	var runs: Dictionary = w.pop.runs if w.pop else w._json("data/population.json").blocks
	for id in runs:
		routes[id] = []
		for run in runs[id]:
			for first in range(0, run.size() - 6, 12):
				var last := mini(first + 14, run.size() - 1)
				var a := Vector3(run[first][0], 0, run[first][1])
				var b := Vector3(run[last][0], 0, run[last][1])
				if a.distance_to(b) >= 14.0: routes[id].append([a, b])

func _distance(point: Vector3) -> float:
	var best := INF
	for p in w.foci: best = minf(best, point.distance_to(p))
	return best

func _free_spot(point: Vector3) -> Vector3:
	var space = L.get_world_3d().direct_space_state
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.1, point - Vector3.UP, 1))
	if hit.is_empty() or hit.normal.y < 0.85 or hit.position.y > 0.45: return Vector3.INF
	var feet: Vector3 = hit.position + Vector3.UP * 0.06
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = 1 | 2
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * 0.9)
	return feet if space.intersect_shape(q, 1).is_empty() else Vector3.INF

func _positions(a: Vector3, b: Vector3, min_range: float) -> Array:
	var second := a + a.direction_to(b) * 2.5
	if _distance(a) < min_range or _distance(second) < min_range: return []
	var p := _free_spot(a)
	if p == Vector3.INF: return []
	var q := _free_spot(second)
	return [p, q] if q != Vector3.INF else []

func _spawn_pair(points: Array, toward: Vector3) -> Array:
	var members := []
	for i in 2:
		var dir: Vector3 = toward - points[i]
		var n = L.spawn_npc("hst_enforcer" if i == 0 else "hst_dealer", "mp5" if i == 0 else "glock17",
			"enemy", "rifleman" if i == 0 else "rusher", points[i], atan2(dir.x, dir.z))
		n.street_pair = true
		n.post = points[i]
		n.vision = 32.0
		members.append(n)
	return members

func _recruit() -> void:
	var options := []
	for id in routes:
		if pairs.has(id) or rest_until.get(id, 0.0) > w.play_time or w.strong.cleared(id): continue
		for route in routes[id]:
			for i in 2:
				var a: Vector3 = route[i]
				var b: Vector3 = route[1 - i]
				var d := _distance(a)
				if d < 33.0 or d > 59.0 or _distance(b) > d: continue
				options.append([d + randf_range(0, 12), id, a, b])
	options.sort_custom(func(a, b): return a[0] < b[0])
	for opt in options:
		var points := _positions(opt[2], opt[3], 30.0)
		if points.is_empty(): continue
		var members := _spawn_pair(points, opt[3])
		pairs[opt[1]] = {"members": members, "backup": [],
			"called": false, "due": -1.0, "contact": Vector3.ZERO, "quiet": w.play_time}
		_route(members, opt[2], opt[3])
		return

# Mirror the two endpoints so the rear guard leads on the return trip.
func _route(members: Array, a: Vector3, b: Vector3) -> void:
	var step := a.direction_to(b) * 2.5
	for i in members.size():
		var n = members[i]
		n.patrol = [b - step * (1 - i), a + step * i]
		n.pi_ = 0
		n.wait = 0.0

func _say(message: String) -> void:
	L.hud.say(message, 2.5)
	if L.net: L.net.say_all(message, 2.5)

func _call(pair: Dictionary, spotter) -> void:
	pair.called = true
	pair.contact = spotter.last_seen
	pair.due = w.play_time + BACKUP_DELAY
	backup_ready = pair.due + 25.0
	for mate in pair.members:
		if mate != spotter and not mate.dead: mate.hear(pair.contact, null)
	_say("PATROL SPOTTED YOU  -  BACKUP INBOUND")

func _reinforce(id: String, pair: Dictionary) -> void:
	# Prefer a clear sidewalk approach to the last report. Never spawn on
	# top of either player or inside the raid house.
	var options := []
	for route in routes[id]:
		for i in 2:
			var a: Vector3 = route[i]
			var b: Vector3 = route[1 - i]
			for point in [a, a.lerp(b, 0.5)]:
				var d: float = point.distance_to(pair.contact)
				if d < 15 or d >= 55: continue
				var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP, pair.contact + Vector3.UP, 1)
				if not L.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): d += 40
				options.append([d, point, b, a])
	options.sort_custom(func(a, b): return a[0] < b[0])
	for opt in options:
		var points := _positions(opt[1], opt[2], 14.0)
		if points.is_empty(): continue
		pair.backup = _spawn_pair(points, pair.contact)
		_route(pair.backup, opt[3], opt[2])
		for n in pair.backup:
			n.hear(pair.contact, null)
		pair.due = -1.0
		_say("BACKUP ARRIVED")
		return
	if w.play_time - pair.due > 5.0: pair.due = -1.0

func _release(id: String) -> void:
	var pair: Dictionary = pairs[id]
	for n in pair.members + pair.backup:
		if not is_instance_valid(n): continue
		n._release_cover()
		L.npcs.erase(n)
		n.queue_free()
	pairs.erase(id)
	rest_until[id] = w.play_time + 90.0

# Adjacent addresses share a street watch. Keep these guards separate from
# the interior roster so opening a house never erases the pair on the street.
func _post(door: Vector3, forward: Vector3, side: Vector3, sign_: float) -> bool:
	var space = L.get_world_3d().direct_space_state
	# A parked car or tall stoop may screen the door. In that case watch
	# the pavement leading to it instead, still with a clear sight line.
	var offsets := [15.0, 19.0, 11.0, 7.0, 4.0] if sign_ > 0 else [11.0, 7.0, 15.0, 4.0, 19.0]
	var street := door + Vector3.UP * 1.35
	var candidates := []
	for depth in [2.6, 3.6, 1.9, 4.6, 5.6]:
		for offset in offsets:
			var p: Vector3 = door + forward * depth + side * sign_ * offset
			if _distance(p) < 8.0: continue
			candidates.append([p, offset, false])
	var sights := [street + forward * 0.85, street + forward * 3.6,
		street + forward * 2.6 + side * sign_ * 6.0, street + forward * 3.6 + side * sign_ * 10.0]
	for aim in sights:
		for option in candidates:
			if not option[2]:
				option[0] = _free_spot(option[0])
				option[2] = true
			var p: Vector3 = option[0]
			if p == Vector3.INF: continue
			var offset: float = option[1]
			var eye := p + Vector3.UP * 1.35
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, aim, 1)): continue
			var route := []
			for span in [7.0, 4.0, -4.0]:
				if offset - span < 3.0: continue
				var q := _free_spot(p - side * sign_ * span)
				if q == Vector3.INF: continue
				var path := PhysicsShapeQueryParameters3D.new()
				path.shape = capsule
				path.collision_mask = 1
				path.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP)
				path.motion = q - p
				if space.cast_motion(path)[0] < 1.0: continue
				route = [q, p]
				break
			var look := side * sign_ + forward * 0.4
			var n = L.spawn_npc("hst_enforcer", "mp5", "enemy", "rifleman", p, atan2(look.x, look.z), route)
			n.post = p
			n.lookout = true
			n.wait = 2.2 if sign_ > 0 else 4.1
			n.vision = 31.0
			L.stealth.watch.append(n)
			return true
	return false

func _release_watch(id: String) -> void:
	for n in watches[id].members:
		if n.dead: retry_watch[id] = w.play_time + 90.0
		L.stealth.watch.erase(n)
		L.stealth.reports.erase(n)
		L.stealth.tags.erase(n)
		L.npcs.erase(n)
		n._release_cover()
		n.queue_free()
	watches.erase(id)

func _watch_tick() -> void:
	if w.net_client or not w.raids or not w.missions or L.player.riding or L.cam_override: return
	if doors.is_empty():
		for provider in [w.raids,w.missions]:
			for row in provider.list:
				if provider == w.missions and row.type not in w.missions.INDOOR: continue
				doors.append([row.id, provider.door_pos(row), provider._f(row)])
	for id in watches.keys():
		var post: Dictionary = watches[id]
		if L.raid and id == L.raid.cfg.get("id"): continue
		if _distance(post.pos) < 64.0 and not (w.prov(id).is_cleared(id) and _distance(post.pos) > 36.0): continue
		_release_watch(id)
	if L.raid: return
	var nearest = null
	var radius := 54.0
	for row in doors:
		var dist := _distance(row[1])
		if dist >= radius or watches.has(row[0]) or w.prov(row[0]).is_cleared(row[0]) or retry_watch.get(row[0], 0.0) > w.play_time: continue
		var shared := false
		for post in watches.values():
			if post.pos.distance_squared_to(row[1]) < 22.0 * 22.0 and post.fwd.dot(row[2]) > 0.5:
				shared = true
				break
		if not shared:
			nearest = row
			radius = dist
	if nearest == null: return
	# Walking down a dense block should not leave all three pairs behind
	# the player. Rotate out a distant idle watch, never a nearby fight.
	if watches.size() >= WATCH_LIMIT:
		var release := ""
		var far := maxf(32.0, radius + 12.0)
		for id in watches:
			var d := _distance(watches[id].pos)
			if d <= far: continue
			var busy := false
			for n in watches[id].members:
				if not n.dead and (n.aware() or n.sus > 0 or _distance(n.global_position) < 28.0):
					busy = true
					break
			if not busy:
				far = d
				release = id
		if release == "": return
		_release_watch(release)
	var fwd: Vector3 = nearest[2]
	var side := Vector3(fwd.z,0,-fwd.x)
	var first: int = L.stealth.watch.size()
	for sign_ in [1.0,-1.0]: _post(nearest[1],fwd,side,sign_)
	if first == L.stealth.watch.size():
		retry_watch[nearest[0]] = w.play_time + 5.0
		return
	watches[nearest[0]] = {"pos":nearest[1], "fwd":fwd, "members":L.stealth.watch.slice(first)}

func tick() -> void:
	if w.play_time < next_scan or L.finished: return
	next_scan = w.play_time + SCAN
	if w.play_time >= next_watch:
		next_watch = w.play_time + 0.5
		_watch_tick()
	for id in pairs.keys():
		var pair: Dictionary = pairs[id]
		var near := false
		var alive := false
		for n in pair.members + pair.backup:
			if _distance(n.global_position) < 90.0: near = true
			if n.dead: continue
			alive = true
			if n.state in [n.S.COMBAT, n.S.ALERT] or n._target_visible_cached: pair.quiet = w.play_time
		if not near or w.strong.cleared(id) or (not alive and pair.due < 0.0 and w.play_time - pair.quiet > 8.0):
			_release(id)
			continue
		if L.raid: continue
		if not pair.called and w.play_time >= backup_ready:
			for n in pair.members:
				# Noise or an ally's report alone cannot trigger the radio.
				if n.dead or not n._target_visible_cached: continue
				var t = n.target
				if not is_instance_valid(t) or t.dead: continue
				if t != L.player and not ("is_puppet" in t and t.has_data): continue
				if n._can_see(t):
					_call(pair, n)
					break
		if pair.due >= 0.0 and w.play_time >= pair.due: _reinforce(id, pair)
	if not L.raid and pairs.size() < PAIR_LIMIT and w.play_time >= next_spawn:
		next_spawn = w.play_time + 3.0
		_recruit()
