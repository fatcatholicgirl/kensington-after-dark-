## Host-owned sidewalk patrols. Their guards use normal enemy AI, hitboxes and
## co-op replication, but never count toward a stronghold or interior objective.
extends RefCounted

const PAIR_LIMIT := 2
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

func tick() -> void:
	if w.play_time < next_scan or L.finished: return
	next_scan = w.play_time + SCAN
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
