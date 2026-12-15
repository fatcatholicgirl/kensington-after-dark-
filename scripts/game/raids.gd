## t91u: row-house raids in the open world. 10 blocks (2 per tier, data/raids.json from tools/build_raids.py) each have
## one Hong Shing row house with a marked red door. Walk up to it: [G] breach charge + bang / [F] kick -> short fade-load
## into the original AF-5 breach raid (raid.gd), with that block's tier crew, boss room and wallpaper. Nothing of the
## interior exists in the open world: here it is only a door, a seal and a map icon (zero AI, zero lights).
## Liberation: a raid block needs BOTH its stronghold (duffel) and its row house cleared, in either order.
## Saved in kad_save_v3 under "raids": cleared houses + the guards already dropped inside.
extends RefCounted

const R_SHOW := 140.0
const CREW := [8, 10, 12, 15, 18]
const RAIDG = preload("res://scripts/game/raid.gd")
var w
var L
var list: Array = []
var by_id := {}
var state := {}            # id -> {"cleared": bool, "dead": [guard idx], "lay": layout version the dead ids belong to}
var sh_done := {}          # id -> true: stronghold cleared + duffel secured, waiting for the row house
var vis := {}              # id -> Node3D (door, seal)
var near := ""             # raid door in reach (prompt shown)
var mats := {}
var t_scan := 0.0

static func entry(id: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(preload("res://scripts/assets.gd").res_or_exe("data/raids.json")))
	if typeof(d) != TYPE_DICTIONARY: return {}
	for r in d.raids:
		if r.id == id: return r
	return {}

func setup(world, level) -> void:
	w = world; L = level
	var d = JSON.parse_string(FileAccess.get_file_as_string(preload("res://scripts/assets.gd").res_or_exe("data/raids.json")))
	if typeof(d) != TYPE_DICTIONARY: return
	list = d.raids
	for r in list:
		by_id[r.id] = r
		state[r.id] = {"cleared": false, "dead": [], "lay": RAIDG.layout_ver(String(r.id))}
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.55, 0.06, 0.05); red.roughness = 0.6
	red.emission_enabled = true; red.emission = Color(0.9, 0.12, 0.08); red.emission_energy_multiplier = 0.35
	mats.red = red
	var trim := StandardMaterial3D.new(); trim.albedo_color = Color(0.82, 0.8, 0.74); trim.roughness = 0.8
	mats.trim = trim
	var brass := StandardMaterial3D.new(); brass.albedo_color = Color(0.85, 0.66, 0.24); brass.metallic = 0.6; brass.roughness = 0.35
	brass.emission_enabled = true; brass.emission = Color(0.85, 0.66, 0.24); brass.emission_energy_multiplier = 0.2
	mats.brass = brass
	var hole := StandardMaterial3D.new(); hole.albedo_color = Color(0.02, 0.02, 0.02); hole.roughness = 1.0
	mats.hole = hole
	var seal := StandardMaterial3D.new()
	seal.albedo_texture = w._tex_rel("assets/kad/triad_sign.png")
	seal.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	seal.emission_enabled = true; seal.emission_texture = seal.albedo_texture; seal.emission = Color(1, 1, 1); seal.emission_energy_multiplier = 0.45
	mats.seal = seal

func has(id: String) -> bool:
	return by_id.has(id)

func is_cleared(id: String) -> bool:
	return state.has(id) and state[id].cleared

func n_cleared() -> int:
	var c := 0
	for id in state:
		if state[id].cleared: c += 1
	return c

func crew_left(id: String) -> int:
	return max(0, CREW[clampi(int(by_id[id].tier), 1, 5) - 1] - state[id].dead.size())

func _f(r) -> Vector3:
	return Vector3(sin(float(r.door[2])), 0, cos(float(r.door[2])))

func door_pos(r) -> Vector3:
	return Vector3(r.door[0], 0, r.door[1])

func _box(par: Node3D, c: Vector3, s: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = s
	mi.mesh = bm; mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	par.add_child(mi); mi.position = c

func _show(r) -> Node3D:
	var n := Node3D.new(); n.name = "raid_" + String(r.id)
	L.add_child(n)
	var f := _f(r)
	n.global_position = door_pos(r) + f * 0.02
	n.rotation.y = atan2(f.x, f.z)          # local +z = out of the facade
	var sy: float = w.stoop_at(door_pos(r), float(r.door[2])) if w and w.has_method("stoop_at") else -9.0
	if sy > -1.0: n.global_position.y = sy + w.STOOP_H        # t160u: door on top of its stoop, where the facade paints it (and where the raid house's door is)
	var done := is_cleared(r.id)
	# frame + step, then the red 6-panel leaf (or a dark doorway once it has been blown)
	_box(n, Vector3(-0.62, 1.2, 0.03), Vector3(0.14, 2.4, 0.1), mats.trim)
	_box(n, Vector3(0.62, 1.2, 0.03), Vector3(0.14, 2.4, 0.1), mats.trim)
	_box(n, Vector3(0, 2.46, 0.03), Vector3(1.38, 0.14, 0.1), mats.trim)
	if done:
		_box(n, Vector3(0, 1.24, 0.0), Vector3(1.1, 2.2, 0.06), mats.hole)
	else:
		_box(n, Vector3(0, 1.24, 0.02), Vector3(1.1, 2.2, 0.07), mats.red)
		for yy in [0.55, 1.25, 1.95]:
			for xx in [-0.24, 0.24]:
				_box(n, Vector3(xx, yy, 0.06), Vector3(0.34, 0.5, 0.02), mats.red)
		_box(n, Vector3(0.4, 1.1, 0.09), Vector3(0.07, 0.07, 0.07), mats.brass)
		# red paper lantern by the door: reads from down the block at night (emissive only, no light)
		_box(n, Vector3(0.9, 2.25, 0.32), Vector3(0.26, 0.34, 0.26), mats.red)
		_box(n, Vector3(0.9, 2.45, 0.32), Vector3(0.1, 0.06, 0.1), mats.brass)
		var mi := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.92, 0.23)
		mi.mesh = q; mi.material_override = mats.seal
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi); mi.position = Vector3(0, 1.78, 0.075)
	for c in n.get_children():
		(c as GeometryInstance3D).visibility_range_end = R_SHOW + 10.0
	return n

func refresh(id: String) -> void:
	if vis.has(id):
		vis[id].queue_free(); vis.erase(id)

func tick(dt: float, p: Vector3) -> void:
	if list.is_empty(): return
	t_scan -= dt
	if t_scan <= 0.0:
		t_scan = 0.5
		for r in list:
			var d := Vector2(p.x, p.z).distance_to(Vector2(r.door[0], r.door[1]))
			if L.raid != null and String(RAIDG.cfg.get("id", "")) == String(r.id): continue      # t130u: that house is open right now
			if d < R_SHOW and not vis.has(r.id): vis[r.id] = _show(r)
			elif d > R_SHOW + 20.0 and vis.has(r.id): vis[r.id].queue_free(); vis.erase(r.id)
	# door in reach: in front of it, facing it roughly
	near = ""
	var pl = L.player
	if pl == null or pl.dead or L.finished: L.hud.prompt = ""; return
	if L.raid != null: return          # t130u: inside / beside an open raid house: its own prompts run
	for r in list:
		if is_cleared(r.id): continue
		var spot: Vector3 = door_pos(r) + _f(r) * 0.9
		var to: Vector3 = spot - pl.global_position; to.y = 0
		if to.length() < 2.0 and abs(pl.global_position.y) < 1.5:
			near = r.id
			break
	if near == "":
		L.hud.prompt = ""
		return
	var r2 = by_id[near]
	L.hud.prompt = "[G] BREACH + BANG    [F] KICK      ROW HOUSE %s  T%d  ~%d INSIDE" % [near, int(r2.tier), crew_left(near)]
	if L.net and L.net.coop_live(): L.hud.prompt = "[G] / [F] STACK UP WITH %s      ROW HOUSE %s  T%d  ~%d INSIDE" % [L.net.partner.to_upper(), near, int(r2.tier), crew_left(near)]
	if L.main and not L.main.raid_busy and pl.input_enabled and pl.bot == null:
		if Input.is_action_just_pressed("use"): L.main.enter_raid(near, "BREACH")
		elif Input.is_action_just_pressed("melee"): L.main.enter_raid(near, "KICK")

## HUD line when no stronghold is in range: the nearest raid house within 60 m
func hint(p: Vector3) -> String:
	var best := ""; var bd := 60.0
	for r in list:
		if is_cleared(r.id): continue
		var d := Vector2(p.x, p.z).distance_to(Vector2(r.door[0], r.door[1]))
		if d < bd: bd = d; best = r.id
	if best == "": return ""
	return "HONG SHING ROW HOUSE %s  T%d  RED DOOR  ~%d INSIDE%s" % [best, int(by_id[best].tier), crew_left(best), "  (STASH SECURED)" if sh_done.has(best) else ""]

## where the player stands outside the door (on the way in, and on the way back out)
func park(id: String) -> void:
	var r = by_id[id]
	var f := _f(r)
	var pos := door_pos(r) + f * 2.2 + Vector3(0, 0.05, 0)
	var pl = L.player
	pl.global_position = pos
	pl.yaw = atan2(-f.x, -f.z); pl.snap_face()     # facing out to the street
	pl.reset_physics_interpolation()

func apply_result(res: Dictionary) -> void:
	var id: String = res.get("id", "")
	if not state.has(id): return
	state[id].dead = res.get("dead", state[id].dead)
	if not res.get("inworld", false):      # t130u seamless raids: nobody is moved
		park(id)
		var k := 0
		for s in L.squad:
			s.global_position = L.player.global_position + Vector3(1.4 * (k * 2 - 1), 0, 0) + _f(by_id[id]) * 1.2
			s.reset_physics_interpolation(); k += 1
		w.focus = L.player.global_position
		w._stream(true)
	refresh(id)
	if res.get("cleared", false):
		state[id].cleared = true
		w.career.sync(w, true)
		if w.strong and sh_done.has(id):
			w.strong._liberate(id)
		elif w.strong == null:
			w.blocks.status[id] = "liberated"
		else:
			L.hud.say("ROW HOUSE %s CLEARED - NOW TAKE THE STRONGHOLD" % id, 3.5)
	elif res.get("died", false):
		L.hud.say("PULLED OUT OF %s - %d STILL INSIDE" % [id, crew_left(id)], 3.0)
	else:
		L.hud.say("LEFT ROW HOUSE %s - %d STILL INSIDE" % [id, crew_left(id)], 3.0)
	L.hud.mm_seen = -1
	w.save_game()

func to_save() -> Dictionary:
	return {"state": state, "sh_done": sh_done.keys()}

func from_save(d: Dictionary) -> void:
	var s: Dictionary = d.get("state", {})
	var reset := []
	for id in s:
		if state.has(id):
			var cur: String = RAIDG.layout_ver(String(id))
			# saves from before t92u have no "lay": their dead ids index the original 18-slot house ("orig")
			var was := String(s[id].get("lay", "orig"))
			var dead := Array(s[id].get("dead", []))
			if was != cur and not dead.is_empty() and not bool(s[id].get("cleared", false)):
				reset.append(id); dead = []      # the house got a new floor plan: its crew is back at full strength
			state[id] = {"cleared": bool(s[id].get("cleared", false)), "dead": dead, "lay": cur}
	if not reset.is_empty(): print("RAIDS layout changed, crews reset: ", reset)
	sh_done.clear()
	for id in d.get("sh_done", []): sh_done[String(id)] = true
	for id in vis.keys(): refresh(id)
