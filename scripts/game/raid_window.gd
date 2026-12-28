## One street-facing firing lane. The plywood remains solid during the
## approach and breach. Only the retake gunner can knock it out.
extends RefCounted

const HALF := 0.50
const SILL := 1.21
const TOP := 2.16
var x := INF
var board_x := INF
var room := ""
var boards := []
var panel: MeshInstance3D
var opened := false

func choose(raid) -> void:
	var layout: Dictionary = raid.LAY
	if layout.is_empty():
		x = 1.0
		board_x = x
		room = "front"
		return
	# Prefer the window nearest the door. Keep clear of the adjoining
	# building on narrow lots. Both peers use the same layout geometry.
	var min_x := -0.25
	if raid.mtype in ["trap_house", "hvt"]: min_x = 1.6
	if raid.mtype == "chop_shop": min_x = 3.8
	for wn in layout.windows:
		if wn[4] != "ext" or wn[1] != 1.5 or absf(wn[2]) > 0.2 or wn[0] >= layout.X1 or wn[0] < min_x: continue
		for offset in [0.0, -0.4, 0.4, -0.2, 0.2, -0.6, 0.6, 0.8]:
			var cx: float = wn[0] + offset
			if cx < min_x or not _usable(layout, cx): continue
			var inside: String = raid.room_of(Vector3(cx, 1.0, -0.5))
			if inside in raid.OUTSIDE: continue
			board_x = wn[0]
			x = cx
			room = inside
			return

func _usable(layout: Dictionary, cx: float) -> bool:
	# Keep cabinets, shelves and fridges as cover. Pick another angle.
	for pr in layout.props:
		var b = pr[7]
		if not b or b[1] >= 1.6 or b[1] + b[4] <= 1.32: continue
		if b[2] + b[5]*0.5 > -0.55 and absf(b[0] - cx) < b[3]*0.5 + 0.10: return false
	var layers := 0
	for w in layout.walls:
		if w[0] != "x" or w[4] > SILL or w[5] < TOP: continue
		if w[2] > cx - HALF - 0.03 or w[3] < cx + HALF + 0.03: continue
		if w[1] == 0 and w[11]: layers |= 1
		if is_equal_approx(w[1], 0.13) and w[6] == "brick": layers |= 2
	return layers == 3

func install(raid) -> void:
	if not is_finite(x): return
	var mid := (SILL + TOP) * 0.5
	var h := TOP - SILL
	panel = raid.box(raid.interior, Vector3(x, mid, 0), Vector3(2*HALF, h, 0.2), raid.M.wood)
	panel.name = "WindowBoards"
	# Trim stays flush with the collision opening. Keep the aperture too
	# short for a crouched character to pass through.
	for side in [-1.0, 1.0]:
		raid.box(raid.exterior, Vector3(x + side*(HALF+0.045), mid, 0.06), Vector3(0.09, h, 0.38), raid.M.wood, false).layers = 3
		raid.box(raid.exterior, Vector3(x, mid + side*(h+0.10)*0.5, 0.06), Vector3(2*HALF+0.23, 0.1, 0.42), raid.M.wood, false).layers = 3

func open(raid) -> void:
	if opened or not panel: return
	opened = true
	(panel.get_child(0) as StaticBody3D).collision_layer = 0
	panel.hide()
	for board in boards: board.hide()
	if raid.inworld:
		raid.L.world.open_raid_window(Rect2(x - HALF, SILL, 2*HALF, TOP - SILL))
	var point: Vector3 = raid.G(Vector3(x, 1.5, 0))
	raid.L.audio.play3d("door_kick", point, 0.0)
	raid.L.fx.puff(point, "dust", raid.GD(Vector3.FORWARD))

# A gunner gets a few seconds on the street. If the sightline never
# opens or a defender is already outside, resume the normal door push.
func suppress(raid, n) -> bool:
	var pos: Vector3 = raid.lp(n)
	if pos.z < 2.7 or pos.z > 10.0 or absf(pos.x - x) > pos.z: return false
	if n._target_visible_cached and n.target and raid.lp(n.target).z > 0.25: return false
	if n.window_bursts >= 2 and n.burst_left <= 0: return false
	if not n.window_aim.is_finite():
		var approach: Vector3 = raid.G(Vector3(x, 1.48, 0.28))
		if not n._clear(n._eyes(), approach): return false
		n.window_aim = raid.G(Vector3(x, 1.48, 0.05))
		n.next_shot = maxf(n.next_shot, n.clock + 0.38)
		n.window_until = minf(n.window_until, n.clock + 3.65)
		if n.retake_wave == raid.retake.wave: raid.retake.ready_front = true
		return true
	if n.clock < n.next_shot or n.clock < n.next_burst or n.actor.reloading(): return true
	var mz: Vector3 = n.gun.muzzle_pos()
	var local: Vector3 = raid.LP(mz)
	if local.z < 1.5: return false
	var aim := Vector3(x, 1.48, 0.05)
	if opened:
		# Only bias the burst towards a visible defender when their line
		# actually passes through this opening. Otherwise sweep the pane.
		if n._target_visible_cached and n.target and n._los(n.target):
			var to: Vector3 = raid.lp(n.target) + Vector3.UP * 1.4
			if to.z < -0.2:
				var crossing := local.lerp(to, (local.z - aim.z) / (local.z - to.z))
				if absf(crossing.x - x) < HALF and crossing.y > SILL and crossing.y < TOP:
					aim.x = clampf(crossing.x, x - 0.22, x + 0.22)
					aim.y = clampf(crossing.y, 1.37, 1.7)
		aim.x += randf_range(-0.26, 0.26)
		aim.y += randf_range(-0.12, 0.14)
	n.window_aim = raid.G(aim)
	return fire(raid, n, mz, n.window_aim)

func fire(raid, n, mz: Vector3, aim: Vector3) -> bool:
	var end := aim + (aim - mz).normalized() * 16.0
	var query := PhysicsRayQueryParameters3D.create(mz, end, 3, [n.get_rid()])
	var hit: Dictionary = n.get_world_3d().direct_space_state.intersect_ray(query)
	var victim = null
	if hit:
		end = hit.position
		if hit.collider == raid.L.player or hit.collider in raid.L.squad:
			victim = hit.collider
			hit = {}
		elif hit.collider is CharacterBody3D:
			# Friendly crossing the lane. Keep the round in the magazine.
			n.next_shot = n.clock + 0.12
			return true
		elif raid.LP(end).z > 0.26: return false
	# A co-op partner has no physics layer. Test their capsule against the
	# clipped segment, never the continuation past the first obstruction.
	if raid.coop:
		for pl in raid.L.net.puppet_list():
			if pl.dead or not pl.has_data: continue
			var feet: Vector3 = pl.global_position
			var pair := Geometry3D.get_closest_points_between_segments(mz, end, feet + Vector3.UP * 0.32, feet + Vector3.UP * (0.88 if pl.crouched else 1.48))
			if pair[0].distance_to(pair[1]) < 0.32 and n._clear(pair[0], pair[1]):
				victim = pl
				end = pair[0]
				hit = {}
	if not opened and (not hit or hit.collider != panel.get_child(0)): return false
	var new_burst: bool = n.burst_left == 0
	if not n._commit_round(true): return true
	if new_burst: n.window_bursts += 1
	n._shot_effects(mz, end, hit)
	if not opened:
		open(raid)
		raid._say("WINDOW  /  GET LOW", 1.4)
		n.next_shot = maxf(n.next_shot, n.clock + 0.65)
	elif victim and not victim.dead:
		n._round_hit(victim, mz, end)
	else:
		n._whiz(mz, end)
	return true
