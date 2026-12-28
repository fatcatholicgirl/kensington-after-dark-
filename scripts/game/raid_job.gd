## Mission-specific stages. The raid still owns entry, the counterattack, and extraction.
## Only the host advances a stage. Clients read the same room list in the same order.
extends RefCounted

const KINDS := ["intel", "sabotage", "hvt", "defend"]
const LINK_SECONDS := 35.0
const HOLD_SECONDS := 15.0

var raid
var kind: String
var stage := 0
var remaining := 0.0
var sites: Array[Vector3] = []
var props: Array[Node3D] = []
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
		"defend": return "Claim the post in the %s. Hold the room for 15s." % room
	return ""

func prompt(p: Vector3) -> String:
	if raid.phase != 2 or raid.secured or p.distance_to(target()) >= 2.0: return ""
	if raid.room_of(p) != raid.room_of(target()): return ""
	if raid._room_alive(raid.room_of(p)) > 0: return "CLEAR THE ROOM FIRST"
	match kind:
		"intel": return "[G] BAG FILE  %d / 3" % (stage + 1)
		"sabotage": return "[G] START BYPASS" if stage == 0 else "[G] DISABLE STASH"
		"hvt": return "[G] RECOVER ID" if target_down else ""
		"defend": return "[G] CLAIM POST"
	return ""

func dropped(p: Vector3) -> void:
	target_down = true
	if raid.room_floor.has(raid.room_of(p)): proof = p
	raid.L.hud.objective = label()

func use(p: Vector3) -> bool:
	if prompt(p) == "": return false
	if raid._room_alive(raid.room_of(p)) > 0:
		raid._say("CLEAR THE ROOM FIRST", 1.5)
		return true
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

func tick(dt: float) -> void:
	if raid.phase != 2 or raid.failed: return
	if kind == "sabotage" and stage == 1:
		remaining = maxf(0, remaining - dt)
		if remaining <= 0:
			stage = 0
			_refresh_props()
			raid._say("BYPASS EXPIRED   /   RETRY AT THE PANEL", 2)
		raid.L.hud.objective = label()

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
	return kind != "defend" or remaining <= 0
