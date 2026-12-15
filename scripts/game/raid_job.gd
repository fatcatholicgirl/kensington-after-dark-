## Mission-specific stages. The raid still owns entry, the counterattack, and extraction.
## Only the host advances a stage. Clients read the same room list in the same order.
extends RefCounted

const KINDS := ["intel", "sabotage", "hvt", "escort", "defend"]
const LINK_SECONDS := 35.0
const HOLD_SECONDS := 15.0

var raid
var kind: String
var stage := 0
var remaining := 0.0
var sites: Array[Vector3] = []
var props: Array[Node3D] = []
var guide
var trail: Array[Vector3] = []
var target_down := false
var proof := Vector3.ZERO

func setup(r) -> void:
	raid = r
	kind = r.mtype
	proof = r.stash_pos
	if kind == "hvt":
		target_down = not r.netc and (r.hvt == null or r.hvt.dead)
	elif kind == "defend":
		remaining = HOLD_SECONDS
	elif kind in ["intel", "sabotage"]:
		# Use floor hubs already reserved by the layout builder for unobstructed travel.
		for floor_index in ([0, 1] if kind == "intel" else [0]):
			var room := ""
			var best := -1.0
			for n in r.room_floor:
				if r.room_floor[n] != floor_index or n in [r.LAY.entry, r.LAY.stash_room]: continue
				var point: Vector3 = r._v(r.LAY.hubs[n])
				var distance := point.distance_to(r.stash_pos)
				if distance > best:
					best = distance
					room = n
			assert(room != "")
			var at: Vector3 = r._v(r.LAY.hubs[room])
			sites.append(at)
			_add_prop(room, at)
	sites.append(r.stash_pos)

func _add_prop(room: String, at: Vector3) -> void:
	var root := Node3D.new()
	raid.rnodes[room].add_child(root)
	root.position = at
	props.append(root)
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color("242d30")
	var accent := StandardMaterial3D.new()
	accent.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	accent.albedo_color = Color("ffcb55") if kind == "intel" else Color("68e5e0")
	if kind == "intel":
		raid.box(root, Vector3(0,.12,0), Vector3(.5,.24,.32), shell, false)
		raid.box(root, Vector3(0,.25,0), Vector3(.34,.025,.23), accent, false)
		raid.box(root, Vector3(-.12,.25,-.125), Vector3(.1,.025,.04), accent, false)
	else:
		raid.box(root, Vector3(0,.34,0), Vector3(.42,.68,.31), shell, false)
		raid.box(root, Vector3(0,.62,0), Vector3(.43,.065,.32), accent, false)
		for x in [-.12,0,.12]:
			raid.box(root, Vector3(x,.71,0), Vector3(.065,.06,.14), accent, false)

func _refresh_props() -> void:
	for i in props.size(): props[i].visible = i >= stage

func snapshot() -> Array:
	return [stage, remaining, target_down, proof]

func apply(data: Array) -> void:
	if data.size() != 4: return
	stage = int(data[0])
	remaining = float(data[1])
	target_down = data[2]
	proof = data[3]
	_refresh_props()

func target() -> Vector3:
	if kind == "hvt" and target_down and not raid.secured: return proof
	return sites[mini(stage, sites.size()-1)]

func label() -> String:
	var room: String = raid._where(raid.room_of(target()))
	match kind:
		"intel": return "Evidence %d/3   /   Find the file in the %s." % [stage + 1, room]
		"sabotage":
			if stage == 0: return "Start the bypass in the %s. You have 35s to reach the stash." % room
			return "Bypass active   /   %ds   /   Disable the stash in the %s." % [ceili(remaining), room]
		"hvt":
			if target_down: return "Target down. Recover the marked ID in the %s." % room
			return "Find the target in the %s. Recover their ID." % raid._where(raid.LAY.hvt_room)
		"escort": return "Clear the %s and free the witness. Bring them to the street." % room
		"defend": return "Claim the post in the %s. Hold the room for 15s." % room
	return ""

func prompt(p: Vector3) -> String:
	if raid.phase != 2 or raid.secured or p.distance_to(target()) >= 2.0: return ""
	if raid.room_of(p) != raid.room_of(target()): return ""
	match kind:
		"intel": return "[G] BAG FILE  %d / 3" % (stage + 1)
		"sabotage": return "[G] START BYPASS" if stage == 0 else "[G] DISABLE STASH"
		"hvt": return "[G] RECOVER ID" if target_down else ""
		"escort": return "[G] FREE WITNESS"
		"defend": return "[G] CLAIM POST"
	return ""

func dropped(p: Vector3) -> void:
	target_down = true
	if raid.room_floor.has(raid.room_of(p)): proof = p
	raid.L.hud.objective = label()

func use(p: Vector3) -> bool:
	if prompt(p) == "": return false
	if kind == "escort":
		if not raid.hostage or raid.hostage.dead: return true
		if raid._room_alive(raid.LAY.stash_room) > 0:
			raid._say("CLEAR THE WITNESS ROOM FIRST", 1.6)
			return true
		raid.hostage.set_meta("freed", true)
		guide = _nearest_guide(p)
		trail.append(p)
	raid.L.audio.play("ui", 0)
	stage += 1
	_refresh_props()
	if stage < sites.size():
		if kind == "sabotage": remaining = LINK_SECONDS
		raid.L.hud.objective = label()
		raid._say("BYPASS ACTIVE" if kind == "sabotage" else "FILE SECURED   /   %d OF 3" % stage, 1.4)
		return true
	raid.secured = true
	raid.L.hud.objective = "Objective secured. Find the crew boss."
	raid._check_done()
	return true

func _nearest_guide(p: Vector3):
	var best = null
	var dist := INF
	for pl in raid.L.players_list():
		if pl.dead or ("has_data" in pl and not pl.has_data): continue
		var d: float = raid.lp(pl).distance_squared_to(p)
		if d < dist:
			best = pl
			dist = d
	return best

func _follow(dt: float) -> void:
	# Follow actual footsteps through doorways and stairs. A roof visit leaves
	# the witness inside at the access point until the guide comes back down.
	var witness = raid.hostage
	if not is_instance_valid(witness) or witness.dead: return
	if not is_instance_valid(guide) or guide.dead or ("has_data" in guide and not guide.has_data):
		guide = _nearest_guide(raid.lp(witness))
		if guide == null: return
	var p: Vector3 = raid.lp(guide)
	if raid.on_roof(p):
		witness.set_meta("walk_speed", 0.0)
		return
	var here: Vector3 = raid.lp(witness)
	var last: Vector3 = trail.back() if not trail.is_empty() else here
	if last.distance_to(p) > .3 and trail.size() < 256:
		trail.append(p)
	while not trail.is_empty() and trail.front().distance_to(here) < .12:
		trail.pop_front()
	var next := here
	if not trail.is_empty() and (trail.size() > 2 or raid._out(p)):
		next = here.move_toward(trail.front(), 4.4 * dt)
	var move: Vector3 = raid.G(next) - witness.global_position
	witness.global_position = raid.G(next)
	if move.length_squared() > 0.00001:
		witness.body_yaw = atan2(move.x, move.z)
		witness.actor.rotation.y = witness.body_yaw
	witness.set_meta("walk_speed", move.length() / maxf(dt,.001))

func tick(dt: float) -> void:
	if raid.phase != 2 or raid.failed: return
	if kind == "sabotage" and stage == 1:
		remaining = maxf(0, remaining - dt)
		if remaining <= 0:
			stage = 0
			_refresh_props()
			raid._say("BYPASS EXPIRED   /   RETRY AT THE PANEL", 2)
		raid.L.hud.objective = label()
	if kind == "escort" and raid.secured: _follow(dt)

func hold(dt: float) -> void:
	if kind != "defend" or remaining <= 0: return
	var inside := false
	for pl in raid.L.players_list():
		if pl.dead or ("has_data" in pl and not pl.has_data): continue
		if raid.room_of(raid.lp(pl)) == raid.LAY.stash_room: inside = true
	var blocked: bool = raid._room_alive(raid.LAY.stash_room) > 0
	if inside and not blocked: remaining = maxf(0, remaining - dt)
	var action := "CLEAR THE ROOM" if blocked else ("HOLD" if inside else "RETURN TO POST")
	if remaining > 0:
		raid.L.hud.objective = "%s   /   %ds left   /   %s" % [action, ceili(remaining), raid._where(raid.LAY.stash_room)]
	else:
		raid.L.hud.objective = "Post secured. Fight back to the street." if raid.wave_index >= raid.counter_total else "Post secured. Hold through the retake."

func can_leave() -> bool:
	if kind == "defend": return remaining <= 0
	if kind == "escort":
		var safe: bool = is_instance_valid(raid.hostage) and not raid.hostage.dead and raid._out(raid.lp(raid.hostage))
		if not safe: raid.L.hud.objective = "Escort the witness through the front door to the street."
		return safe
	return true
