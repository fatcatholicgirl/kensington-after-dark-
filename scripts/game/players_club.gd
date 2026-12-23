## King and his floor crews only enter play when a player opens their gate.
## Previous kills are restored by the normal raid guard indices.
extends "res://scripts/game/raid_job.gd"

const CLUB = preload("res://scripts/game/club_layout.gd")
const AREAS := ["01   MAIN STAGE", "02   VIP", "03   SECURITY", "03   KING'S OFFICE"]
const NEXT := ["Open the VIP stairs at the box office.", "Take the gold stairs by the card room.",
	"Open King's office across from the monitors.", "Take King's ledger from the desk."]
var left := 0
var boss_health := 0.0
var moved := false
var last_room := ""
var indicators: Array[MeshInstance3D] = []

func setup(r) -> void:
	raid = r
	kind = r.mtype
	for gate in CLUB.GATES:
		# Mark the approach side, clear of the swinging leaf.
		var approach := Vector3.FORWARD if gate == "office" else Vector3.BACK
		var center: Vector3 = r._dc(r.door_by[gate])
		sites.append(center + approach * .8)
		indicators.append(CLUB._trim(r.interior, center + approach * .11 + Vector3.UP * 2.12,
			Vector3(1.5,.065,.04),Color.RED,true))
	sites.append(r.stash_pos)
	_refresh()

func _locks() -> void:
	for i in CLUB.GATES.size():
		var d = raid.door_by[CLUB.GATES[i]]
		d.locked = i > stage or (i == stage and left > 0)
		d.manual = i >= stage
		var color := Color("ff2848") if d.locked else Color("2efb9b")
		indicators[i].material_override.albedo_color = color
		indicators[i].material_override.emission = color

func _refresh() -> void:
	left = raid.hostiles_left()
	_locks()
	if raid.phase == 2: raid.L.hud.objective = label()

func opened(key: String) -> void:
	if raid.phase != 2 or left > 0 or stage >= CLUB.GATES.size() or key != CLUB.GATES[stage]: return
	stage += 1
	last_room = ""
	raid._spawn_lay(stage)
	if stage == 3 and raid.hvt: boss_health = 1.0
	_refresh()
	if stage == 3 and raid.hvt:
		raid._say("KING   /   HOUSE BOSS",2)
	else:
		raid._say(AREAS[stage],1.6)

func guard_down(n) -> void:
	if n == raid.hvt: boss_health = 0.0
	_refresh()
	if left == 0 and stage < CLUB.GATES.size():
		raid.L.audio.play("ui",0)
		raid._say("FLOOR CLEAR   /   %s UNLOCKED" % CLUB.GATES[stage].to_upper(),2)

func label() -> String:
	if left == 0: return "%s   /   %s" % [AREAS[stage],NEXT[stage]]
	if stage == 3 and boss_health > 0: return "KING   /   Clear the office   /   %d left" % left
	var hint := "   /   " + last_room if last_room != "" else ""
	return "%s   /   Clear the crew   /   %d left%s" % [AREAS[stage],left,hint]

func tick(_dt: float) -> void:
	if raid.phase != 2 or raid.secured: return
	# Help the player find the last roaming guard without revealing a position.
	if left == 1:
		for n in raid.guards:
			if n.dead: continue
			var room: String = raid.room_of(raid.lp(n))
			var name: String = raid.LAY.room_t.get(room,room)
			if name != last_room:
				last_room = name
				raid.L.hud.objective = label()
			break
	var king = raid.hvt
	if not king or king.dead: return
	boss_health = king.hp / king.max_hp
	# At half health King leaves his desk to push around the player's side of the office.
	if not moved and boss_health <= .5:
		moved = true
		var side := 6.1 if raid.lp(raid.L.player).x < 3.7 else 1.45
		king.post = raid.G(Vector3(side,6,-5))
		king.goal = king.post
		king.speed_mul = 1.15
		raid._say("KING'S ON THE MOVE",1.4)

func prompt(p: Vector3) -> String:
	if raid.phase != 2 or raid.secured or stage != 3 or left != 0: return ""
	if raid.room_of(p) != "office" or p.distance_to(raid.stash_pos) > 1.9: return ""
	return "[G] TAKE KING'S LEDGER"

func use(p: Vector3) -> bool:
	if prompt(p).is_empty(): return false
	if raid.dead_idx().size() != raid.LAY.guards.size(): return false
	raid.secured = true
	raid.L.audio.play("ui",0)
	raid._check_done()
	return true

func snapshot() -> Array:
	return [stage,left,boss_health]

func apply(data: Array) -> void:
	if data.size() != 3: return
	stage = int(data[0])
	left = int(data[1])
	boss_health = float(data[2])
	_locks()
