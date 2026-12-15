## t108u BLOCK MISSIONS (phase 1). data/block_missions.json (tools/build_missions.py) gives every one of the 72 blocks
## 2-4 raid-style missions from 8 types. Three new types are playable now, in single-player and co-op:
##   BODEGA BUST  - lit DELI GROCERY sign + green awning over a glass door. [G] breach + bang / [F] kick -> fade-load into a
##                  parametric corner-store interior (data/mission_layouts.json, raid.gd runs it like a row-house raid).
##   HOSTAGE      - white door, POLICE LINE tape, flashing blue/white light bar. Same entry; a clock starts at the breach,
##                  cut the hostage loose ([G]) once his room is clear. Friendly fire on the hostage counts. Fail = retry later.
##   COURIER STOP - a Hong Shing car at the curb with amber hazards + an orange roof beacon. Open world: the crew spawns
##                  when you roll up (co-op: both of you within 40 m), drop the bag man + crew, walk onto the package.
## Nothing of an interior exists in the open world (door + sign only). A courier crew only exists while someone is near.
## Done missions thin the block's stronghold crew (they were the same crew); liberation rules are unchanged.
## Saved in kad_save_v3 under "missions" (old saves simply have no key).
extends RefCounted

const R_SHOW := 140.0
const R_SPAWN := 55.0       # courier: crew rolls up when the nearest player is this close
const R_DROP := 115.0       # courier: crew released when every player is further than this (dead stay dead)
const JOIN_R := 40.0        # co-op: both players within this of the door / car to start
const LIVE := ["bodega", "hostage", "courier", "stash_apt", "chop_shop", "trap_house", "pursuit", "intel", "sabotage", "hvt", "escort", "defend"]
const INDOOR := ["bodega", "hostage", "stash_apt", "chop_shop", "trap_house", "intel", "sabotage", "hvt", "escort", "defend"]      # these run in the raid scene
const KIT := {1: ["hst_dealer", "glock17"], 2: ["hst_dealer", "glock17"], 3: ["hst_enforcer", "mp5"], 4: ["hst_enforcer", "mp5"], 5: ["hst_enforcer", "fn_fal"]}
var w
var L
var D := {}                 # whole design file
var list: Array = []        # playable missions (bodega / hostage / courier)
var by_id := {}
var by_block := {}          # block -> [all missions incl. design-only]
var state := {}             # id -> {"done": bool, "dead": [crew idx], "fails": int}
var vis := {}
var mats := {}
var near := ""
var t_scan := 0.0
var clock := 0.0
var blink := false
# courier encounter (host / single-player)
var cur := ""
var crew: Array = []
var queue: Array = []
var alarm := false
var pkg_ready := false
var remote := {}            # co-op client: id -> crew alive (from the host)
var gate_t := 0.0
var log_t := 0.0
var covered := {}
# t109u phase 2: courier drive-off + lieutenant pursuit
var shots0 := 0
var escaped := false
var drives := {}            # key -> {"n": Node3D, "dir": Vector3, "d": float, "v": float, "max": float, "st": "go"|"stop"|"gone", "hp": int, "wait": float}
var cool := {}              # id -> true until every player walks off (no instant restart after a fail)
var pcur := ""              # active pursuit
var bot_ri := 0
var pcrew: Array = []
var lt = null               # the lieutenant
var lt_run := false
var p_q: Array = []
var remote_lt := -1         # co-op client: the fleeing lieutenant's ghost id (from the host)
var remote_drive := {}      # co-op client: key -> distance driven (from the host)

func setup(world, level) -> void:
	w = world; L = level
	var d = JSON.parse_string(FileAccess.get_file_as_string(preload("res://scripts/assets.gd").res_or_exe("data/block_missions.json")))
	if typeof(d) != TYPE_DICTIONARY: return
	D = d
	for bid in d.blocks:
		by_block[bid] = d.blocks[bid]
		for m in d.blocks[bid]:
			if m.live and String(m.type) in LIVE:
				list.append(m); by_id[m.id] = m
				state[m.id] = {"done": false, "dead": [], "fails": 0}
	mats = make_mats()

static func make_mats() -> Dictionary:
	var M := {}
	var f := func(c: Color, e := 0.0, ec := Color.BLACK) -> StandardMaterial3D:
		var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = 0.7
		if e > 0.0: m.emission_enabled = true; m.emission = ec; m.emission_energy_multiplier = e
		return m
	M.trim = f.call(Color(0.8, 0.78, 0.72))
	M.alu = f.call(Color(0.62, 0.64, 0.66)); M.alu.metallic = 0.6; M.alu.roughness = 0.4
	M.glass = f.call(Color(0.12, 0.2, 0.28), 0.6, Color(0.35, 0.55, 0.75))
	M.awning = f.call(Color(0.1, 0.42, 0.18), 0.12, Color(0.1, 0.42, 0.18))
	M.white = f.call(Color(0.86, 0.86, 0.82))
	M.hole = f.call(Color(0.02, 0.02, 0.02)); M.hole.roughness = 1.0
	M.blue = f.call(Color(0.1, 0.25, 0.9), 2.2, Color(0.15, 0.35, 1.0))
	M.wlite = f.call(Color(0.9, 0.9, 1.0), 0.3, Color(0.9, 0.9, 1.0))
	M.amber = f.call(Color(1.0, 0.55, 0.05), 2.0, Color(1.0, 0.55, 0.05))
	M.orange = f.call(Color(1.0, 0.4, 0.05), 2.4, Color(1.0, 0.38, 0.04))
	# courier beacon halo: one unshaded additive billboard (no real light - the HD 630 budget)
	M.glow = StandardMaterial3D.new(); M.glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	M.glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; M.glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	M.glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; M.glow.no_depth_test = false
	var gi := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for yy in 32:
		for xx in 32:
			var rr := Vector2(xx - 15.5, yy - 15.5).length() / 15.5
			var a := clampf(1.0 - rr, 0.0, 1.0); a = a * a
			gi.set_pixel(xx, yy, Color(1.0, 0.5, 0.08, a))
	M.glow.albedo_texture = ImageTexture.create_from_image(gi)
	M.box = f.call(Color(0.45, 0.32, 0.18), 0.35, Color(0.9, 0.7, 0.2))
	M.green = f.call(Color(0.2, 0.9, 0.35), 0.8, Color(0.2, 0.9, 0.35))
	M.post = f.call(Color(0.85, 0.55, 0.1))
	M.ply = f.call(Color(0.58, 0.46, 0.3)); M.ply.roughness = 0.95
	M.gate = f.call(Color(0.42, 0.44, 0.46)); M.gate.metallic = 0.5; M.gate.roughness = 0.55
	M.dkdoor = f.call(Color(0.12, 0.22, 0.15))
	M.buzz = f.call(Color(0.9, 0.75, 0.3), 1.6, Color(1.0, 0.8, 0.3))
	M.red = f.call(Color(0.9, 0.08, 0.06), 2.6, Color(1.0, 0.1, 0.06))
	M.strip = f.call(Color(1.0, 0.75, 0.4), 1.4, Color(1.0, 0.72, 0.38))
	M.glow_b = M.glow.duplicate(); M.glow_r = M.glow.duplicate()
	var gb := Image.create(32, 32, false, Image.FORMAT_RGBA8); var gr := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for yy in 32:
		for xx in 32:
			var rr2 := Vector2(xx - 15.5, yy - 15.5).length() / 15.5
			var a2 := clampf(1.0 - rr2, 0.0, 1.0); a2 = a2 * a2
			gb.set_pixel(xx, yy, Color(0.25, 0.45, 1.0, a2)); gr.set_pixel(xx, yy, Color(1.0, 0.12, 0.08, a2))
	M.glow_b.albedo_texture = ImageTexture.create_from_image(gb); M.glow_r.albedo_texture = ImageTexture.create_from_image(gr)
	for k in [["deli", "assets/kad/mis_deli.png", 0.22], ["tape", "assets/kad/mis_tape.png", 0.35], ["atm", "assets/kad/mis_atm.png", 0.3],
			["rent", "assets/kad/mis_rent.png", 0.25], ["auto", "assets/kad/mis_auto.png", 0.35], ["xmark", "assets/kad/mis_x.png", 0.3], ["noloiter", "assets/kad/mis_noloiter.png", 0.15]]:
		var m := StandardMaterial3D.new()
		var img := Image.load_from_file(preload("res://scripts/assets.gd").path_abs(k[1])); img.generate_mipmaps()
		m.albedo_texture = ImageTexture.create_from_image(img); m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.emission_enabled = true; m.emission_texture = m.albedo_texture; m.emission = Color(1, 1, 1); m.emission_energy_multiplier = k[2]
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if k[0] == "xmark": m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; m.alpha_scissor_threshold = 0.4
		M[k[0]] = m
	return M

static func _box(par: Node3D, c: Vector3, s: Vector3, m: Material, rng := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = s
	mi.mesh = bm; mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rng > 0.0: mi.visibility_range_end = rng
	par.add_child(mi); mi.position = c
	return mi

static func _quad(par: Node3D, c: Vector3, s: Vector2, m: Material, ry := 0.0, rz := 0.0, rng := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = s
	mi.mesh = q; mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rng > 0.0: mi.visibility_range_end = rng
	par.add_child(mi); mi.position = c; mi.rotation = Vector3(0, ry, rz)
	return mi

## door-front dressing, local frame: door centre at x 0, facade z 0, street +z. Shared by the open world and raid.gd.
static func build_door(par: Node3D, ty: String, M: Dictionary, done: bool, rng := 0.0, leaf := true) -> void:
	if leaf: _door_leaf(par, ty, M, done, rng)
	_door_deco(par, ty, M, done, rng)
	_deco2(par, ty, M, done, rng)

static func _door_leaf(par: Node3D, ty: String, M: Dictionary, done: bool, rng: float) -> void:
	_box(par, Vector3(-0.62, 1.2, 0.03), Vector3(0.12, 2.4, 0.1), M.alu if ty == "bodega" else M.trim, rng)
	_box(par, Vector3(0.62, 1.2, 0.03), Vector3(0.12, 2.4, 0.1), M.alu if ty == "bodega" else M.trim, rng)
	_box(par, Vector3(0, 2.44, 0.03), Vector3(1.36, 0.12, 0.1), M.alu if ty == "bodega" else M.trim, rng)
	if done:
		_box(par, Vector3(0, 1.22, 0.0), Vector3(1.1, 2.2, 0.06), M.hole, rng)
	elif ty == "stash_apt":
		_box(par, Vector3(0, 1.22, 0.02), Vector3(1.1, 2.2, 0.07), M.dkdoor, rng)
		_box(par, Vector3(0.38, 1.1, 0.07), Vector3(0.07, 0.07, 0.07), M.alu, rng)
	elif ty == "chop_shop":
		_box(par, Vector3(0, 1.22, 0.02), Vector3(1.1, 2.2, 0.07), M.gate, rng)
		_box(par, Vector3(0, 1.5, 0.07), Vector3(0.6, 0.4, 0.02), M.glass, rng)
	elif ty == "trap_house":
		_box(par, Vector3(0, 1.22, 0.02), Vector3(1.1, 2.2, 0.07), M.hole, rng)
		for yy in [0.45, 1.1, 1.75]: _box(par, Vector3(0, yy, 0.09), Vector3(1.3, 0.28, 0.04), M.ply, rng).rotation.z = 0.12 if yy > 1.0 else -0.1
	elif ty == "bodega":
		_box(par, Vector3(0, 1.22, 0.02), Vector3(1.1, 2.2, 0.05), M.glass, rng)
		_box(par, Vector3(0, 1.05, 0.06), Vector3(0.9, 0.05, 0.03), M.alu, rng)        # push bar
		_quad(par, Vector3(0.95, 1.6, 0.06), Vector2(0.4, 0.2), M.atm, 0.0, 0.0, rng)
	else:
		_box(par, Vector3(0, 1.22, 0.02), Vector3(1.1, 2.2, 0.07), M.white, rng)
		_box(par, Vector3(0.38, 1.1, 0.07), Vector3(0.07, 0.07, 0.07), M.alu, rng)

static func _door_deco(par: Node3D, ty: String, M: Dictionary, done: bool, rng: float) -> void:
	if ty == "bodega":
		# green awning over the store front + the lit sign above it
		var aw := _box(par, Vector3(0.6, 2.75, 0.55), Vector3(3.4, 0.08, 1.2), M.awning, rng)
		aw.rotation.x = -0.28
		_box(par, Vector3(0.6, 2.52, 1.12), Vector3(3.4, 0.36, 0.04), M.awning, rng)
		_quad(par, Vector3(0.6, 3.35, 0.08), Vector2(2.9, 0.72), M.deli, 0.0, 0.0, rng)
	elif ty == "hostage" and not done:
		# POLICE LINE tape across the stoop + a light bar on a sawhorse on the sidewalk
		_quad(par, Vector3(0, 1.0, 0.9), Vector2(2.4, 0.12), M.tape, 0.0, 0.18, rng)
		_quad(par, Vector3(0, 1.25, 0.95), Vector2(2.4, 0.12), M.tape, 0.0, -0.16, rng)
		for sx in [-1.25, 1.25]: _box(par, Vector3(sx, 0.55, 0.92), Vector3(0.08, 1.1, 0.08), M.post, rng)
		_box(par, Vector3(1.9, 0.5, 2.3), Vector3(1.2, 0.08, 0.1), M.white, rng)
		for sx in [1.4, 2.4]: _box(par, Vector3(sx, 0.25, 2.3), Vector3(0.06, 0.5, 0.3), M.white, rng)
		_box(par, Vector3(1.65, 0.62, 2.3), Vector3(0.42, 0.14, 0.16), M.blue, rng).name = "lb_a"
		_box(par, Vector3(2.15, 0.62, 2.3), Vector3(0.42, 0.14, 0.16), M.wlite, rng).name = "lb_b"
		# t109u: reads from down the block - a light bar up on a pole + a blue halo (billboard, no light)
		_box(par, Vector3(2.6, 1.5, 2.3), Vector3(0.08, 3.0, 0.08), M.post, rng)
		_box(par, Vector3(2.35, 3.05, 2.3), Vector3(0.5, 0.16, 0.2), M.blue, rng)
		_box(par, Vector3(2.85, 3.05, 2.3), Vector3(0.5, 0.16, 0.2), M.wlite, rng)
		var hb := MeshInstance3D.new(); var qb := QuadMesh.new(); qb.size = Vector2(3.4, 3.4); hb.mesh = qb
		hb.material_override = M.glow_b; hb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if rng > 0.0: hb.visibility_range_end = rng
		par.add_child(hb); hb.position = Vector3(2.6, 3.1, 2.3)

## t109u: extra marker dressing for the phase-2 indoor types (shared with raid.gd's facade)
static func _deco2(par: Node3D, ty: String, M: Dictionary, done: bool, rng: float) -> void:
	if ty == "stash_apt":
		# lit buzzer panel + ROOMS FOR RENT card over a boarded store window to the right
		_box(par, Vector3(-0.85, 1.35, 0.06), Vector3(0.16, 0.3, 0.05), M.buzz, rng)
		_quad(par, Vector3(0, 2.75, 0.07), Vector2(1.5, 0.56), M.rent, 0.0, 0.0, rng)
		_box(par, Vector3(2.1, 1.45, 0.06), Vector3(2.0, 1.7, 0.06), M.ply, rng)
		_quad(par, Vector3(2.1, 1.5, 0.1), Vector2(1.0, 1.0), M.xmark, 0.0, 0.0, rng)
	elif ty == "chop_shop":
		# roll-up garage gate beside the office door, AUTO BODY sign + a warm strip light over the gate
		_box(par, Vector3(2.75, 1.5, 0.06), Vector3(3.2, 3.0, 0.08), M.gate, rng)
		for i in 10: _box(par, Vector3(2.75, 0.2 + i * 0.29, 0.11), Vector3(3.2, 0.03, 0.02), M.alu, rng)
		_quad(par, Vector3(1.6, 3.55, 0.08), Vector2(4.2, 0.8), M.auto, 0.0, 0.0, rng)
		_box(par, Vector3(2.75, 3.08, 0.2), Vector3(3.0, 0.06, 0.08), M.strip, rng)
	elif ty == "trap_house" and not done:
		# boarded windows either side with spray-painted X's
		for sx in [-1.9, 1.9]:
			_box(par, Vector3(sx, 1.5, 0.06), Vector3(1.1, 1.5, 0.05), M.ply, rng)
			_quad(par, Vector3(sx, 1.5, 0.1), Vector2(1.0, 1.0), M.xmark, 0.0, 0.0, rng)
		_quad(par, Vector3(0, 2.55, 0.1), Vector2(0.7, 0.7), M.xmark, 0.0, 0.0, rng)
	elif ty == "intel":
		_quad(par, Vector3(0, 2.7, 0.08), Vector2(1.6, 0.46), M.rent, 0.0, 0.0, rng)
		_box(par, Vector3(0.9, 1.4, 0.08), Vector3(0.34, 0.42, 0.04), M.box, rng)
	elif ty == "sabotage":
		_box(par, Vector3(1.5, 0.45, 0.4), Vector3(0.55, 0.7, 0.55), M.red, rng)
		_quad(par, Vector3(0, 2.65, 0.08), Vector2(0.8, 0.8), M.xmark, 0.0, 0.0, rng)
	elif ty == "hvt":
		_box(par, Vector3(0, 2.7, 0.08), Vector3(0.28, 0.28, 0.06), M.amber, rng)
		_quad(par, Vector3(1.7, 2.2, 0.08), Vector2(0.7, 0.7), M.xmark, 0.0, 0.0, rng)
	elif ty == "escort" and not done:
		_quad(par, Vector3(0, 1.15, 0.9), Vector2(2.2, 0.12), M.tape, 0.0, 0.1, rng)
		_box(par, Vector3(-1.3, 0.7, 0.5), Vector3(0.16, 1.3, 0.16), M.blue, rng)
	elif ty == "defend":
		_box(par, Vector3(-1.3, 0.45, 0.7), Vector3(0.7, 0.7, 0.45), M.ply, rng)
		_box(par, Vector3(1.35, 0.45, 0.7), Vector3(0.7, 0.7, 0.45), M.ply, rng)

## t109u: which ways in a mission house has (front always; back door + fire escape when the layout has them)
const ENTRY_NAME := {"front": "FRONT DOOR", "back": "BACK DOOR (ALLEY)", "fire": "FIRE ESCAPE (2ND FLOOR)"}
var entry_sel := {}
var _ents := {}
func entries_of(id: String) -> Array:
	if _ents.has(id): return _ents[id]
	var out := ["front"]
	var lay: Dictionary = load("res://scripts/game/raid.gd").layouts().get(id, {})
	for d in lay.get("doors", []):
		if String(d[0]) == "back0" and not out.has("back"): out.append("back")
		if String(d[0]) == "fire" and not out.has("fire"): out.append("fire")
	_ents[id] = out
	return out

func has(id: String) -> bool: return by_id.has(id)
func is_cleared(id: String) -> bool: return state.has(id) and state[id].done
func n_done() -> int:
	var c := 0
	for id in state: if state[id].done: c += 1
	return c
func n_live() -> int: return list.size()
func n_total() -> int:
	var c := 0
	for b in by_block: c += by_block[b].size()
	return c

func _f(m) -> Vector3:
	var a: float = float(m.door[2]) if m.has("door") else float(m.car[2])
	return Vector3(sin(a), 0, cos(a))
func door_pos(m) -> Vector3:
	if m.has("door"): return Vector3(m.door[0], 0, m.door[1])
	return Vector3(m.car[0], 0, m.car[1])
func kind_name(ty: String) -> String:
	return {"bodega": "BODEGA BUST", "hostage": "HOSTAGE RESCUE", "courier": "COURIER STOP", "stash_apt": "STASH APARTMENT",
		"chop_shop": "CHOP SHOP", "trap_house": "TRAP HOUSE", "pursuit": "LIEUTENANT RUN",
		"intel": "EVIDENCE GRAB", "sabotage": "STASH SABOTAGE", "hvt": "HVT TAKEDOWN",
		"escort": "ESCORT", "defend": "HOLD THE CORNER"}.get(ty, ty.to_upper())

func crew_left(id: String) -> int:
	return max(0, int(by_id[id].crew) - state[id].dead.size())

# ---------------------------------------------------------------- open-world visuals
func _show(m) -> Node3D:
	var n := Node3D.new(); n.name = "mis_" + String(m.id)
	L.add_child(n)
	var done := is_cleared(m.id)
	if m.type == "courier":
		n.global_position = Vector3(m.car[0], 0, m.car[1])
		# vehicle length runs along its local x (same as the parked cars); build un-rotated, then turn the whole group
		var car = L.place(String(m.vehicle), n.global_position, 0.0, true, false)
		car.reparent(n)
		for sb in car.find_children("*", "StaticBody3D", true, false): sb.set_meta("veh", String(m.id))
		var bb: AABB = L._aabb(car)
		var hx: float = bb.size.x * 0.5; var hz: float = bb.size.z * 0.5
		var lc: Vector3 = bb.get_center() - n.global_position
		var top: float = bb.end.y
		if not done:
			var lights := Node3D.new(); lights.name = "haz"; n.add_child(lights)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					_box(lights, Vector3(lc.x + sx * (hx - 0.03), 0.78, lc.z + sz * (hz - 0.2)), Vector3(0.1, 0.14, 0.3), mats.amber, R_SHOW)
			_box(lights, Vector3(lc.x, top + 0.09, lc.z), Vector3(0.9, 0.16, 0.3), mats.orange, R_SHOW)      # roof light bar
			var halo := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(2.6, 2.6); halo.mesh = qm
			halo.material_override = mats.glow; halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			halo.visibility_range_end = R_SHOW; halo.position = Vector3(lc.x, top + 0.2, lc.z); lights.add_child(halo)
		n.rotation.y = float(m.car[2])
		if not covered.has(m.id):
			covered[m.id] = true
			var wb: AABB = L._aabb(car)
			L._cover_around(wb.get_center(), wb.size)
		# the package: a taped-up box on the curb side of the car (walk onto it once the crew is down)
		var f2 := Vector3(m.out[0], 0, m.out[1])
		var bx := _box(L, Vector3.ZERO, Vector3(0.5, 0.36, 0.4), mats.green if done else mats.box, R_SHOW)
		bx.reparent(n)
		bx.global_position = n.global_position + lc.rotated(Vector3.UP, n.rotation.y) * Vector3(1, 0, 1) - f2 * (hz + 0.6) + Vector3(0, 0.18, 0)
		bx.name = "pkg"; bx.visible = not done
		if not done: bx.add_child(preload("res://scripts/game/objmark.gd").make(1.3, -0.16))     # t138u: glowing arrow over the package
		return n
	if m.type == "pursuit":
		_show_pursuit(n, m, done)
		return n
	var f := _f(m)
	n.global_position = door_pos(m) + f * 0.02
	n.rotation.y = atan2(f.x, f.z)
	var sy: float = w.stoop_at(door_pos(m), float(m.door[2])) if w and w.has_method("stoop_at") else -9.0
	if sy > -1.0: n.global_position.y = sy + w.STOOP_H        # t160u: on top of its stoop, like the raid house door
	build_door(n, String(m.type), mats, done, R_SHOW + 10.0)
	return n

func refresh(id: String) -> void:
	if vis.has(id):
		if is_instance_valid(vis[id]): vis[id].queue_free()
		vis.erase(id)

func _foci() -> Array:
	var a: Array = [L.player.global_position]
	if L.net and L.net.role != "":
		for pp in L.net.puppet_list():
			if pp.has_data: a.append(pp.global_position)
	return a

func _dmin(p: Vector3, foci: Array) -> float:
	var d := 1e9
	for q in foci: d = minf(d, Vector2(q.x - p.x, q.z - p.z).length())
	return d

func tick(dt: float, p: Vector3) -> void:
	if list.is_empty() or L.player == null: return
	clock += dt
	var foci := _foci()
	t_scan -= dt
	if t_scan <= 0.0:
		t_scan = 0.5
		for m in list:
			var d := _dmin(door_pos(m), foci)
			if L.raid != null and String(preload("res://scripts/game/raid.gd").cfg.get("id", "")) == String(m.id): continue      # t130u: open right now
			if d < R_SHOW and not vis.has(m.id): vis[m.id] = _show(m)
			elif d > R_SHOW + 20.0 and vis.has(m.id) and m.id != pcur and not drives.has(m.id): refresh(m.id)
			if cool.has(m.id) and d > R_DROP: cool.erase(m.id)
	# blinkers: two shared materials, 2.5 Hz (no lights, emission only)
	var b := fmod(clock, 0.4) < 0.2
	if b != blink:
		blink = b
		mats.blue.emission_energy_multiplier = 2.4 if b else 0.15
		mats.wlite.emission_energy_multiplier = 0.15 if b else 2.0
		mats.amber.emission_energy_multiplier = 2.6 if b else 0.5
	if not w.net_client:
		_courier_tick(dt, foci)
		_pursuit_tick(dt, foci)
		_drive_tick(dt)
	else:
		_client_tick()
		_client_drive(dt)
	# door in reach (bodega / hostage): same stance as the red doors
	near = ""
	var pl = L.player
	if pl.dead or L.finished or L.raid != null: return
	for m in list:
		if not (String(m.type) in INDOOR) or is_cleared(m.id): continue
		var spot: Vector3 = door_pos(m) + _f(m) * 0.9
		var to: Vector3 = spot - pl.global_position; to.y = 0
		if to.length() < 2.0 and abs(pl.global_position.y) < 1.5:
			near = m.id; break
	if near == "": return
	var m2 = by_id[near]
	var what := "%s %s  T%d  ~%d INSIDE" % [kind_name(m2.type), near, int(m2.tier), crew_left(near)]
	if m2.type == "hostage": what += "  %d S CLOCK" % int(m2.timer)
	if m2.type == "stash_apt": what += "  %d S TO FLUSH" % int(m2.get("timer", 90))
	if m2.type == "trap_house": what += "  RIGGED"
	var ents := entries_of(near)
	var esel: String = String(entry_sel.get(near, "front"))
	var etxt := ("    [T] ENTRY: %s" % ENTRY_NAME[esel]) if ents.size() > 1 else ""
	L.hud.prompt = "[G] BREACH + BANG    [F] KICK%s      %s" % [etxt, what]
	if L.net and L.net.coop_live(): L.hud.prompt = "[G] / [F] STACK UP WITH %s%s      %s" % [L.net.partner.to_upper(), etxt, what]
	if L.main and not L.main.raid_busy and pl.input_enabled and pl.bot == null:
		if Input.is_action_just_pressed("toggle_fight") and ents.size() > 1:
			entry_sel[near] = ents[(ents.find(esel) + 1) % ents.size()]
			L.hud.say("ENTRY: %s" % ENTRY_NAME[entry_sel[near]], 1.4)
		elif Input.is_action_just_pressed("use"): L.main.enter_raid(near, "BREACH")
		elif Input.is_action_just_pressed("melee"): L.main.enter_raid(near, "KICK")

## HUD line when nothing else is close: the nearest mission within 60 m
func hint(p: Vector3) -> String:
	var best = null; var bd := 60.0
	for m in list:
		if is_cleared(m.id): continue
		var d := Vector2(p.x, p.z).distance_to(Vector2(door_pos(m).x, door_pos(m).z))
		if d < bd: bd = d; best = m
	if best == null: return ""
	var mk: String = {"bodega": "DELI SIGN", "hostage": "BLUE LIGHTS", "courier": "AMBER HAZARDS", "stash_apt": "ROOMS FOR RENT",
		"chop_shop": "AUTO BODY GATE", "trap_house": "BOARDED + RED X", "pursuit": "RED LAMP ON THE CORNER",
		"intel": "CASE FILE", "sabotage": "RED DRUM", "hvt": "GOLD MARK", "escort": "BLUE RIBBON", "defend": "SANDBAGS"}.get(String(best.type), "")
	var left := crew_left(best.id)
	if best.type == "courier" and cur == best.id: left = _alive()
	if best.type == "courier" and remote.has(best.id): left = int(remote[best.id])
	if best.type == "pursuit" and pcur == best.id: left = _p_alive()
	return "%s %s  T%d  %s  ~%d CREW  -  %s" % [kind_name(best.type), best.id, int(best.tier), mk, left, String(best.get("street", "")).to_upper()]

# ---------------------------------------------------------------- courier encounter (host / single-player runs the AI)
func _alive() -> int:
	var c := 0
	for n in crew: if is_instance_valid(n) and not n.dead: c += 1
	return c + queue.size()

func _say(t: String, d := 3.0) -> void:
	L.hud.say(t, d)
	if L.net and L.net.coop_live() and L.net.is_host(): L.net.say_all(t, d)

func _courier_tick(dt: float, foci: Array) -> void:
	if cur == "":
		gate_t -= dt
		for m in list:
			if m.type != "courier" or is_cleared(m.id) or cool.has(m.id): continue
			var cp := door_pos(m)
			if _dmin(cp, foci) > R_SPAWN: continue
			# co-op: both alive + within 40 m of the car (same rule as the stack-up), else tell both screens
			if L.net and L.net.coop_live():
				var why := _gate(cp)
				if why != "":
					if gate_t <= 0.0: gate_t = 4.0; _say(why, 2.5)
					continue
			_start(m)
			break
		return
	var m = by_id[cur]
	var cp2 := door_pos(m)
	# spawn one per frame (no 7-guard hitch)
	if not queue.is_empty():
		var q = queue.pop_front()
		_spawn_one(m, int(q))
	var alive := 0
	for n in crew:
		if not is_instance_valid(n): continue
		if n.dead:
			var gi := int(n.get_meta("mi", -1))
			if gi >= 0 and not state[cur].dead.has(gi): state[cur].dead.append(gi)
			continue
		alive += 1
		if not alarm and n.aware():
			alarm = true
			# t109u: spotted before anybody fired -> the car pulls off with the package
			if L.player.stats.shots == shots0 and not drives.has(cur) and vis.has(cur):
				_drive_start(cur, vis[cur], _drive_dir(m), 8 + 2 * int(m.tier), 1.8)
				_say("THEY MADE YOU - THE CAR'S PULLIN' OFF WITH THE PACKAGE. LIGHT IT UP!", 3.0)
			else:
				_say("COURIER %s - THEY MADE YOU" % cur, 2.0)
			for k in crew:
				if is_instance_valid(k) and not k.dead: k.hear(L.player.global_position, L.player)
	alive += queue.size()
	if drives.has(cur) and drives[cur].st == "gone" and not escaped:
		escaped = true
		state[cur].fails += 1
		_say("COURIER GOT AWAY - THE PACKAGE IS GONE. %s FAILED" % cur, 3.5)
		print("MISFAIL %s courier escaped" % cur)
	if escaped and alive == 0:
		_fail_reset(cur); return
	if alive == 0 and not pkg_ready and not escaped:
		pkg_ready = true
		_say("CREW DOWN - GRAB THE PACKAGE OFF THE CURB", 3.0)
	if pkg_ready:
		var pk := _pkg_pos(m)
		for q2 in foci:
			if Vector2(q2.x - pk.x, q2.z - pk.z).length() < 1.6 and abs(q2.y - pk.y) < 1.5:
				complete(cur)
				return
	# everyone walked off: release the crew (dead stay dead)
	if _dmin(cp2, foci) > (R_DROP + (40.0 if alarm else 0.0)):
		if escaped: _fail_reset(cur); return
		_release()

func _gate(cp: Vector3) -> String:
	var mate = L.net._mate()
	if mate == null: return ""
	if L.player.dead or mate.dead: return "NOBODY HITS THE COURIER WHILE ONE OF YOU IS DOWN"
	var dh := Vector2(L.player.global_position.x - cp.x, L.player.global_position.z - cp.z).length()
	var dm := Vector2(mate.global_position.x - cp.x, mate.global_position.z - cp.z).length()
	if dh > JOIN_R: return "%s: GET WITHIN %d M OF THE COURIER CAR (%d M OUT)" % [L.net.my_name.to_upper(), int(JOIN_R), int(dh)]
	if dm > JOIN_R: return "%s: GET WITHIN %d M OF THE COURIER CAR (%d M OUT)" % [L.net.partner.to_upper(), int(JOIN_R), int(dm)]
	return ""

func _pkg_pos(m) -> Vector3:
	if vis.has(m.id) and is_instance_valid(vis[m.id]) and vis[m.id].has_node("pkg"):
		return (vis[m.id].get_node("pkg") as Node3D).global_position
	return door_pos(m) - Vector3(m.out[0], 0, m.out[1]) * 1.6

func _start(m) -> void:
	cur = m.id; crew = []; queue = []; alarm = false; pkg_ready = false; escaped = false
	shots0 = L.player.stats.shots
	if not vis.has(m.id): vis[m.id] = _show(m)
	for i in int(m.crew):
		if not state[m.id].dead.has(i): queue.append(i)
	print("MISSTART %s courier T%d crew=%d left=%d" % [m.id, int(m.tier), int(m.crew), queue.size()])
	_say("HONG SHING COURIER %s  T%d  -  %d CREW ON THE CAR" % [m.id, int(m.tier), queue.size()], 3.0)

func _slot(m, i: int) -> Vector3:
	var c := door_pos(m)
	var ya := float(m.car[2])
	var along := Vector3(cos(ya), 0, -sin(ya))
	var out := Vector3(m.out[0], 0, m.out[1])
	var S := [-out * 2.0 + along * 0.6, -out * 2.1 - along * 1.6, along * 3.4, -along * 3.4, -out * 2.4 + along * 2.8,
		out * 2.1, -out * 3.0 - along * 3.2, out * 2.2 + along * 2.6, -out * 3.2]
	var ss = L.get_world_3d().direct_space_state
	for k in S.size():
		var cand: Vector3 = c + S[(i + k) % S.size()]
		var q := PhysicsPointQueryParameters3D.new(); q.position = cand + Vector3(0, 0.9, 0); q.collision_mask = 1
		if ss.intersect_point(q, 1).is_empty():
			var hit: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(cand + Vector3(0, 3, 0), cand + Vector3(0, -1, 0), 1))
			return Vector3(cand.x, (hit.position.y if not hit.is_empty() else 0.0) + 0.05, cand.z)
	return c + S[i % S.size()] + Vector3(0, 0.05, 0)

func _spawn_one(m, i: int) -> void:
	var t := int(m.tier)
	var arch: String = String(m.crew_arch[i]) if i < m.crew_arch.size() else "pistol"
	var kit: Array = KIT[t]
	var gun: String = "mp5" if arch == "heavy" else (String(kit[1]) if arch != "rifleman" or t < 4 else "fn_fal")
	if arch == "pistol": gun = "glock17"
	var pos := _slot(m, i)
	var face: Vector3 = door_pos(m) - pos
	var n = L.spawn_npc(String(kit[0]), gun, "enemy", arch, pos, atan2(-face.x, -face.z))
	n.post = pos
	n.state = n.S.IDLE
	n.set_meta("mi", i)
	if arch == "heavy":
		var hp: float = [160.0, 180.0, 200.0, 230.0, 260.0][clampi(t, 1, 5) - 1]
		n.hp = hp; n.max_hp = hp
	if alarm: n.hear(L.player.global_position, L.player)
	crew.append(n)

func _release() -> void:
	print("MISRELEASE %s dead=%d" % [cur, state[cur].dead.size()])
	for n in crew:
		if is_instance_valid(n):
			L.npcs.erase(n)
			n.queue_free()
	crew = []; queue = []; cur = ""; alarm = false; pkg_ready = false
	w.save_game()

func complete(id: String) -> void:
	if not state.has(id) or state[id].done: return
	var m = by_id[id]
	state[id].done = true
	w.career.sync(w, true)
	state[id].dead = range(int(m.crew))
	if id == cur:
		cur = ""; crew = []; queue = []; alarm = false; pkg_ready = false     # the dead stay where they fell
	if id == pcur:
		pcur = ""; pcrew = []; p_q = []; lt = null; lt_run = false
	drives.erase(id); drives.erase("ride:" + id)
	refresh(id)
	var thin := apply_thin(String(m.block))
	var msg := "%s %s DONE" % [kind_name(m.type), id]
	if m.type == "courier": msg = "PACKAGE SECURED - " + msg
	if m.type == "pursuit": msg = "LIEUTENANT DOWN - " + msg
	if thin > 0 and w.strong and not w.strong.cleared(String(m.block)): msg += "  -  STRONGHOLD %s DOWN %d MEN" % [m.block, thin]
	_say(msg, 3.5)
	print("MISDONE %s type=%s block=%s thin=%d done=%d/%d" % [id, m.type, m.block, thin, n_done(), list.size()])
	L.hud.mm_seen = -1
	w.save_game()

## a done mission on a block takes part of its stronghold crew with it (never the last man: the stash still needs taking)
func thin_count(bid: String) -> int:
	if w.strong == null or not w.strong.by_id.has(bid): return 0
	var ms: Array = by_block.get(bid, []).filter(func(x): return by_id.has(x.id))
	if ms.is_empty(): return 0
	var done := ms.filter(func(x): return is_cleared(x.id)).size()
	if done == 0: return 0
	var g: int = w.strong.by_id[bid].guards.size()
	return mini(g - 1, maxi(1, int(round(float(g - 1) * 0.6 * float(done) / float(ms.size())))))

func apply_thin(bid: String) -> int:
	var k := thin_count(bid)
	if k <= 0 or w.strong == null: return 0
	var e: Dictionary = w.strong.st[bid]
	var gl: Array = w.strong.by_id[bid].guards
	var c := 0
	for i in gl.size() - 1:       # the last post (lieutenant / commander) always stays
		if c >= k: break
		if String(gl[i][0]) == "lookout" and k < gl.size() - 1: continue
		e.dead_idx[i] = true; c += 1
	return k

func apply_all_thin() -> void:
	for bid in by_block: apply_thin(bid)

# ---------------------------------------------------------------- interiors (bodega / hostage) -> raid.gd
func cfg_for(id: String, how: String, coop: bool) -> Dictionary:
	var m = by_id[id]
	return {"id": id, "lay_id": id, "mtype": String(m.type), "tier": int(m.tier), "wall": String(m.get("wall", "wp_green")),
		"dead": state[id].dead.duplicate(), "how": how, "world": true, "coop": coop, "timer": float(m.get("timer", 0.0)),
		"hostage_model": String(m.get("hostage_model", "cit_commuter")), "title": String(m.get("building", "")), "street": String(m.get("street", "")),
		"entry_door": String(entry_sel.get(id, "front")) if entries_of(id).has(String(entry_sel.get(id, "front"))) else "front",
		"traps": m.get("traps", {})}

func park(id: String) -> void:
	var m = by_id[id]
	var f := _f(m)
	var pl = L.player
	pl.global_position = door_pos(m) + f * 2.2 + Vector3(0, 0.05, 0)
	pl.yaw = atan2(-f.x, -f.z); pl.snap_face()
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
		complete(id)
	elif res.get("failed", false):
		state[id].fails += 1; state[id].dead = []
		var reason: String = {"escort":"WITNESS LOST", "stash_apt":"STASH FLUSHED"}.get(by_id[id].type, "HOSTAGE LOST")
		L.hud.say("%s - %s IS BACK AT FULL STRENGTH" % [reason, id], 3.5)
		w.save_game()
	elif res.get("died", false):
		L.hud.say("PULLED OUT OF %s - %d STILL INSIDE" % [id, crew_left(id)], 3.0); w.save_game()
	else:
		L.hud.say("LEFT %s - %d STILL INSIDE" % [id, crew_left(id)], 3.0); w.save_game()
	L.hud.mm_seen = -1

# ---------------------------------------------------------------- co-op client + bots
func _client_tick() -> void:
	# t109u phase 3: the partner can tackle the lieutenant too (host checks the puppet's distance)
	var lg = client_lt()
	if lg != null and not L.player.dead:
		if L.player.global_position.distance_to(lg.global_position) < P_TACKLE + 0.3:
			L.hud.prompt = "[G] TACKLE HIM"
			if (L.player.bot != null or (L.player.input_enabled and Input.is_action_just_pressed("use"))) and log_t <= 0.0:
				log_t = 0.5
				print("MISTACKLE_CLAIM nid=%d" % remote_lt)
				L.net.mis_claim("TACKLE")
	# the host runs the crew; the client only sees the car / doors and claims the package
	for id in remote:
		if not by_id.has(id) or is_cleared(id) or int(remote[id]) > 0: continue
		var m = by_id[id]
		var pk := _pkg_pos(m)
		var pp: Vector3 = L.player.global_position
		if Vector2(pp.x - pk.x, pp.z - pk.z).length() < 1.6 and L.net and log_t <= 0.0:
			log_t = 1.0
			L.net.mis_claim(id)
	log_t -= 0.016

## host: the partner says it stands on the package
func claim_from(id: String, who: Vector3) -> void:
	if id == "TACKLE":
		claim_tackle(who); return
	if cur != id or not pkg_ready: return
	var pk := _pkg_pos(by_id[id])
	if Vector2(who.x - pk.x, who.z - pk.z).length() < 2.6: complete(id)

func lt_info() -> int:
	if pcur != "" and lt != null and is_instance_valid(lt) and not lt.dead and lt_run and L.net: return L.net._nid(lt)
	return -1

func client_lt():
	if remote_lt < 0 or L.net == null: return null
	var g = L.net.ghosts.get(remote_lt)
	return g if g != null and is_instance_valid(g) and not g.dead else null

func live_info() -> Dictionary:
	var o := {}
	if cur != "": o[cur] = _alive()
	if pcur != "": o[pcur] = _p_alive()
	return o

## bot (--demo=stronghold): the active courier's crew first, then the package
func bot_goal():
	if pcur != "":
		if lt and is_instance_valid(lt) and not lt.dead and lt_run:
			# follow his route (the bot can't path round buildings); straight at him once he's in sight
			var bp0: Vector3 = L.player.global_position
			var path: Array = lt.run_path
			while bot_ri < path.size() - 1 and Vector2(bp0.x - path[bot_ri].x, bp0.z - path[bot_ri].z).length() < 2.2: bot_ri += 1
			var ss = L.get_world_3d().direct_space_state
			var seen: bool = ss.intersect_ray(PhysicsRayQueryParameters3D.create(bp0 + Vector3(0, 1.4, 0), lt.global_position + Vector3(0, 1.2, 0), 1)).is_empty()
			if seen or bot_ri >= lt.run_i: return lt.global_position
			return path[bot_ri]
		var bp = null; var bdp := 1e9
		for n in pcrew + ([lt] if lt else []):
			if is_instance_valid(n) and not n.dead:
				var d: float = n.global_position.distance_to(L.player.global_position)
				if d < bdp: bdp = d; bp = n.global_position
		if bp != null: return bp
	if cur == "": return null
	var best = null; var bd := 1e9
	for n in crew:
		if is_instance_valid(n) and not n.dead:
			var d: float = n.global_position.distance_to(L.player.global_position)
			if d < bd: bd = d; best = n.global_position
	if best != null: return best
	if pkg_ready: return _pkg_pos(by_id[cur])
	return null

func to_save() -> Dictionary:
	var s := {}
	for id in state:
		var e: Dictionary = state[id]
		if e.done or not e.dead.is_empty() or e.fails > 0: s[id] = {"done": e.done, "dead": e.dead, "fails": e.fails}
	return {"v": 1, "state": s}

func from_save(d: Dictionary, payout := false) -> void:
	var s: Dictionary = d.get("state", {})
	for id in state:
		state[id] = {"done": false, "dead": [], "fails": 0}
	for id in s:
		if state.has(id):
			var e: Dictionary = s[id]
			state[id] = {"done": bool(e.get("done", false)), "dead": Array(e.get("dead", [])).map(func(x): return int(x)), "fails": int(e.get("fails", 0))}
	for id in vis.keys(): refresh(id)
	apply_all_thin()
	w.career.sync(w, payout)

# ---------------------------------------------------------------- t109u phase 2: lieutenant pursuit (open world, host runs it)
const P_SPAWN := 50.0       # crew + lieutenant show up when a player is this close to the corner
const P_BOLT := 24.0        # he runs when a player gets this close (or the corner gets loud)
const P_TACKLE := 1.9

func _show_pursuit(n: Node3D, m, done: bool) -> void:
	var f := _f(m)
	n.global_position = door_pos(m)
	n.rotation.y = atan2(f.x, f.z)
	# corner marker: red lamp pole + red halo + NO LOITERING sign (no real light)
	_box(n, Vector3(0, 1.6, 0), Vector3(0.1, 3.2, 0.1), mats.alu, R_SHOW)
	if not done:
		_box(n, Vector3(0, 3.28, 0), Vector3(0.3, 0.22, 0.3), mats.red, R_SHOW)
		var halo := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(3.2, 3.2); halo.mesh = qm
		halo.material_override = mats.glow_r; halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.visibility_range_end = R_SHOW + 40.0; halo.position = Vector3(0, 3.3, 0); n.add_child(halo)
	else:
		_box(n, Vector3(0, 3.28, 0), Vector3(0.3, 0.22, 0.3), mats.green, R_SHOW)
	_quad(n, Vector3(0, 2.25, 0.07), Vector2(0.9, 0.6), mats.noloiter, 0.0, 0.0, 60.0)
	# the ride: a sedan idling at the end of the route
	if m.get("ride") != null and not done:
		var rp := Vector3(m.ride[0], 0, m.ride[1])
		var rn := Node3D.new(); rn.name = "ride"; L.add_child(rn); rn.global_position = rp
		var car = L.place("veh_sedan", rp, 0.0, true, false)
		car.reparent(rn)
		rn.rotation.y = float(m.ride[2])
		for sb in rn.find_children("*", "StaticBody3D", true, false): sb.set_meta("veh", "ride:" + String(m.id))
		rn.reparent(n)
	if m.get("roof") != null:
		_scaffold(n, m.roof)

static func _mbox(st: SurfaceTool, xf: Transform3D, s: Vector3) -> void:
	var h := s * 0.5
	var F := [[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)]]
	for fc in F:
		var nn: Vector3 = fc[0]; var a: Vector3 = fc[1]; var b: Vector3 = fc[2]
		var c0: Vector3 = nn * h; var ea: Vector3 = a * h; var eb: Vector3 = b * h
		var q := [c0 - ea - eb, c0 + ea - eb, c0 + ea + eb, c0 - ea + eb]
		var wn: Vector3 = (xf.basis * nn).normalized()
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(wn); st.add_vertex(xf * q[k])

## rooftop run: 3.2 m scaffold deck with a ramp up and down, built along the route leg (collision for players + NPCs)
func _scaffold(n: Node3D, r) -> void:
	var a := Vector3(r.a[0], 0, r.a[1]); var b := Vector3(r.b[0], 0, r.b[1])
	var ln := a.distance_to(b); var h := float(r.h); var wd := float(r.w); var rl := minf(float(r.ramp), ln * 0.4)
	var sc := Node3D.new(); sc.name = "scaffold"; L.add_child(sc)
	sc.global_position = a; sc.rotation.y = atan2(b.x - a.x, b.z - a.z)   # local +z runs a -> b
	var th := atan2(h, rl); var rlen := sqrt(rl * rl + h * h)
	var parts := [   # [transform, size, deck?]
		[Transform3D(Basis(Vector3.RIGHT, -th), Vector3(0, h * 0.5 - 0.06, rl * 0.5)), Vector3(wd, 0.12, rlen), true],
		[Transform3D(Basis(), Vector3(0, h - 0.06, ln * 0.5)), Vector3(wd, 0.12, ln - rl * 2.0 + 0.1), true],
		[Transform3D(Basis(Vector3.RIGHT, th), Vector3(0, h * 0.5 - 0.06, ln - rl * 0.5)), Vector3(wd, 0.12, rlen), true]]
	var sb := StaticBody3D.new(); sc.add_child(sb)
	var st_d := SurfaceTool.new(); st_d.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_p := SurfaceTool.new(); st_p.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		_mbox(st_d, p[0], p[1])
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = p[1]; cs.shape = bs; cs.transform = p[0]; sb.add_child(cs)
	# pipe frame: posts every ~2.4 m under the deck + hand rails both sides
	var z := rl
	while z <= ln - rl + 0.01:
		for sx in [-1.0, 1.0]:
			_mbox(st_p, Transform3D(Basis(), Vector3(sx * (wd * 0.5 - 0.05), h * 0.5, z)), Vector3(0.07, h, 0.07))
			_mbox(st_p, Transform3D(Basis(), Vector3(sx * (wd * 0.5 - 0.05), h + 0.5, z)), Vector3(0.06, 1.0, 0.06))
		_mbox(st_p, Transform3D(Basis(Vector3.FORWARD, 0.9), Vector3(0, h * 0.5, z)), Vector3(0.05, h * 1.25, 0.05))
		z += 2.4
	for sx in [-1.0, 1.0]:
		var rx: float = sx * (wd * 0.5 - 0.05)
		_mbox(st_p, Transform3D(Basis(), Vector3(rx, h + 1.0, ln * 0.5)), Vector3(0.06, 0.06, ln - rl * 2.0))
		_mbox(st_p, Transform3D(Basis(Vector3.RIGHT, -th), Vector3(rx, h * 0.5 + 0.95, rl * 0.5)), Vector3(0.06, 0.06, rlen))
		_mbox(st_p, Transform3D(Basis(Vector3.RIGHT, th), Vector3(rx, h * 0.5 + 0.95, ln - rl * 0.5)), Vector3(0.06, 0.06, rlen))
		# rail collision on the flat deck only (keeps the runner and you up top)
		var cs2 := CollisionShape3D.new(); var b2 := BoxShape3D.new(); b2.size = Vector3(0.08, 1.0, ln - rl * 2.0); cs2.shape = b2
		cs2.position = Vector3(rx, h + 0.5, ln * 0.5); sb.add_child(cs2)
	for pr in [[st_d, mats.ply], [st_p, mats.post]]:
		var mi := MeshInstance3D.new(); mi.mesh = pr[0].commit(); mi.material_override = pr[1]
		mi.visibility_range_end = R_SHOW; sc.add_child(mi)
	sc.reparent(n)

func _p_alive() -> int:
	var c := p_q.size()
	for k in pcrew: if is_instance_valid(k) and not k.dead: c += 1
	if lt and is_instance_valid(lt) and not lt.dead: c += 1
	return c

func _p_start(m) -> void:
	pcur = m.id; pcrew = []; p_q = []; lt = null; lt_run = false; bot_ri = 0
	if not vis.has(m.id): vis[m.id] = _show(m)
	for i in mini(int(m.crew), 6):
		if not state[m.id].dead.has(i): p_q.append(i)
	var t := int(m.tier)
	var sp := Vector3(m.start[0], 0, m.start[1])
	lt = L.spawn_npc("hst_boss", "glock17", "enemy", "heavy", _ground(sp), 0.0)
	lt.speed_mul = 1.0
	var hp: float = 110.0 + 20.0 * t
	lt.hp = hp; lt.max_hp = hp
	lt.post = lt.global_position; lt.state = lt.S.IDLE
	lt.set_meta("mi", 99)
	print("MISSTART %s pursuit T%d crew=%d route=%.0fm roof=%s" % [m.id, t, p_q.size(), float(m.get("route_len", 0.0)), str(m.get("roof") != null)])
	_say("LIEUTENANT RUN %s  T%d  -  HE'S ON THE CORNER. DON'T LET HIM GET TO HIS RIDE" % [m.id, t], 3.5)

func _ground(p: Vector3) -> Vector3:
	var ss = L.get_world_3d().direct_space_state
	var hit: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.5, 0), p + Vector3(0, -1, 0), 1))
	return Vector3(p.x, (hit.position.y if not hit.is_empty() else 0.0) + 0.05, p.z)

func _p_slot(m, i: int) -> Vector3:
	var sp := Vector3(m.start[0], 0, m.start[1])
	var ss = L.get_world_3d().direct_space_state
	for k in 10:
		var a := float(i * 2 + k) * 1.13 + float(hash(String(m.id)) % 7)
		var cand := sp + Vector3(cos(a), 0, sin(a)) * (2.5 + float((i + k) % 3) * 1.4)
		var q := PhysicsPointQueryParameters3D.new(); q.position = cand + Vector3(0, 0.9, 0); q.collision_mask = 1
		if ss.intersect_point(q, 1).is_empty(): return _ground(cand)
	return _ground(sp)

func _pursuit_tick(dt: float, foci: Array) -> void:
	if pcur == "":
		for m in list:
			if m.type != "pursuit" or is_cleared(m.id) or cool.has(m.id) or not m.has("start"): continue
			var sp := Vector3(m.start[0], 0, m.start[1])
			if _dmin(sp, foci) > P_SPAWN: continue
			if L.net and L.net.coop_live():
				var why := _gate(sp)
				if why != "":
					if gate_t <= 0.0: gate_t = 4.0; _say(why, 2.5)
					continue
			_p_start(m)
			break
		return
	var m = by_id[pcur]
	if not p_q.is_empty():
		var i := int(p_q.pop_front())
		var t := int(m.tier)
		var arch: String = String(m.crew_arch[i]) if i < m.crew_arch.size() else "pistol"
		var kit: Array = KIT[t]
		var gun: String = "glock17" if arch == "pistol" else ("fn_fal" if arch == "rifleman" and t >= 4 else String(kit[1]))
		var pos := _p_slot(m, i)
		var n = L.spawn_npc(String(kit[0]), gun, "enemy", arch, pos, randf() * TAU)
		n.post = pos; n.state = n.S.IDLE; n.set_meta("mi", i)
		if lt_run: n.hear(L.player.global_position, L.player)
		pcrew.append(n)
	for n in pcrew:
		if is_instance_valid(n) and n.dead:
			var gi := int(n.get_meta("mi", -1))
			if gi >= 0 and not state[pcur].dead.has(gi): state[pcur].dead.append(gi)
	if lt == null or not is_instance_valid(lt):
		return
	if lt.dead:
		print("MISCLEAR %s pursuit lieutenant down" % pcur)
		complete(pcur); return
	var sp2 := Vector3(m.start[0], 0, m.start[1])
	if not lt_run:
		var loud: bool = lt.aware() or lt.hp < lt.max_hp
		for k in pcrew: if is_instance_valid(k) and not k.dead and k.aware(): loud = true
		if loud or _dmin(lt.global_position, foci) < P_BOLT:
			lt_run = true
			var path: Array = []
			for q in m.route: path.append(Vector3(q[0], 0, q[1]))
			if m.get("ride") != null: path.append(Vector3(m.ride[0], 0, m.ride[1]))
			lt.run_path = path; lt.run_i = 1; lt.run_spd = 5.3
			lt.state = lt.S.PATROL; lt.target = null
			for k in pcrew: if is_instance_valid(k) and not k.dead: k.hear(L.player.global_position, L.player)
			print("MISRUN %s lieutenant bolts (%d pts, %.0f m)%s" % [pcur, path.size(), float(m.get("route_len", 0.0)), " roof" if m.get("roof") != null else ""])
			_say("HE'S RABBITIN'! %s - RUN HIM DOWN BEFORE HE HITS THE CAR" % ("UP OVER THE SCAFFOLD" if m.get("roof") != null else "THROUGH THE ALLEY"), 3.0)
	else:
		# tackle: [G] (or a bot) within reach
		var pl = L.player
		if not pl.dead and pl.global_position.distance_to(lt.global_position) < P_TACKLE:
			var want: bool = pl.bot != null or (pl.input_enabled and Input.is_action_just_pressed("use"))
			if want: _tackle(); return
			L.hud.prompt = "[G] TACKLE HIM"
		if lt.run_done:
			_p_escape(m); return
	if _dmin(sp2, foci) > R_DROP + 60.0 and _dmin(lt.global_position, foci) > R_DROP:
		_p_release()

func _tackle(by := "host") -> void:
	print("MISTACKLE %s by=%s" % [pcur, by])
	_say("TACKLED HIM ON THE PAVEMENT - CUFFS ON, JAWN", 2.5)
	lt.take_damage(9999.0, Vector3(0, -1, 0), false, L.player)
	if pcur != "": complete(pcur)

func claim_tackle(who: Vector3) -> void:
	if pcur != "" and lt and is_instance_valid(lt) and not lt.dead and lt_run and who.distance_to(lt.global_position) < P_TACKLE + 1.4: _tackle("partner")      # +1.4: both ends see the other a snapshot late
	else: print("MISTACKLE_REJECT d=%.1f" % (who.distance_to(lt.global_position) if lt and is_instance_valid(lt) else -1.0))

func _p_escape(m) -> void:
	var id: String = pcur
	print("MISFAIL %s pursuit escaped" % id)
	state[id].fails += 1; state[id].dead = []
	_say("HE MADE THE CAR - LIEUTENANT GOT AWAY. %s FAILED" % id, 3.5)
	if is_instance_valid(lt):
		L.npcs.erase(lt); lt.queue_free()
	lt = null
	var vn = vis.get(id)
	if vn and is_instance_valid(vn) and vn.has_node("ride"):
		var rn: Node3D = vn.get_node("ride")
		var ya := float(m.ride[2])
		_drive_start("ride:" + id, rn, Vector3(cos(ya), 0, -sin(ya)), 999, 0.4)
	_p_release(); cool[id] = true
	w.save_game()

func _p_release() -> void:
	print("MISRELEASE %s pursuit" % pcur)
	for n in pcrew + [lt]:
		if n and is_instance_valid(n) and not n.dead:
			L.npcs.erase(n); n.queue_free()
	pcrew = []; p_q = []; lt = null; lt_run = false; pcur = ""

func _fail_reset(id: String) -> void:
	print("MISRESET %s" % id)
	state[id].dead = []
	_release()
	cool[id] = true
	drives.erase(id)
	refresh(id)

# ---------------------------------------------------------------- vehicles that pull off (courier car / lieutenant's ride)
func _drive_dir(m) -> Vector3:
	var ya := float(m.car[2])
	var along := Vector3(cos(ya), 0, -sin(ya))
	var ss = L.get_world_3d().direct_space_state
	var c := door_pos(m) + Vector3(0, 0.8, 0)
	var best := along; var bd := -1.0
	for s in [1.0, -1.0]:
		var dd: Vector3 = along * s
		var hit: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(c + dd * 3.2, c + dd * 60.0, 1))
		var fd: float = 60.0 if hit.is_empty() else (c + dd * 3.2).distance_to(hit.position)
		if fd > bd: bd = fd; best = dd
	return best

func _drive_start(key: String, n: Node3D, dir: Vector3, hp: int, wait: float) -> void:
	var ss = L.get_world_3d().direct_space_state
	var c := n.global_position + Vector3(0, 0.8, 0)
	var hit: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(c + dir * 3.2, c + dir * 55.0, 1))
	var mx: float = 50.0 if hit.is_empty() else maxf(6.0, (c + dir * 3.2).distance_to(hit.position) - 2.0)
	drives[key] = {"n": n, "dir": dir, "d": 0.0, "v": 0.0, "max": mx, "st": "go", "hp": hp, "wait": wait, "o": n.global_position}
	print("MISDRIVE %s max=%.0f hp=%d t=%.1f" % [key, mx, hp, clock])

func _drive_tick(dt: float) -> void:
	for key in drives.keys():
		var e: Dictionary = drives[key]
		if e.st != "go" or not is_instance_valid(e.n): continue
		e.wait -= dt
		if e.wait > 0.0: continue
		e.v = minf(e.v + 4.0 * dt, 8.5)
		e.d += e.v * dt
		e.n.global_position = e.o + e.dir * e.d
		if e.d >= e.max:
			e.st = "gone"; e.n.visible = false
			for sb in e.n.find_children("*", "CollisionShape3D", true, false): sb.disabled = true
			print("MISDRIVE %s gone d=%.0f t=%.1f" % [key, e.d, clock])

## bullet hit a mission car (player._apply_hit, meta "veh")
func car_hit(key: String) -> void:
	if w.net_client:
		if L.net: L.net.mis_carhit(key)
		return
	if not drives.has(key): return
	var e: Dictionary = drives[key]
	if e.st != "go": return
	e.hp -= 1
	if e.hp % 4 == 0: print("MISCARHIT %s hp=%d d=%.0f" % [key, e.hp, e.d])
	if e.hp <= 0:
		e.st = "stop"; e.v = 0.0
		print("MISDRIVE %s stopped d=%.0f t=%.1f" % [key, e.d, clock])
		_say("CAR'S DEAD IN THE STREET - PACKAGE IS STILL IN IT", 3.0)
		if is_instance_valid(e.n):
			for k in 3: L.fx.puff(e.n.global_position + Vector3(randf() - 0.5, 1.0, randf() - 0.5), "dust")

func bot_car():
	if L.net and L.net.role == "client":
		# t109u phase 3: the partner's view - the host says which car is driving off (rs.mv), we aim at our copy of it
		for key in remote_drive:
			if String(key).begins_with("ride:") or String(remote_drive[key][1]) != "go": continue
			if vis.has(key) and is_instance_valid(vis[key]): return (vis[key] as Node3D).global_position + Vector3(0, 0.9, 0)
		return null
	for key in drives:
		var e: Dictionary = drives[key]
		if e.st == "go" and e.wait <= 0.0 and is_instance_valid(e.n) and not String(key).begins_with("ride:"):
			return e.n.global_position + Vector3(0, 0.9, 0)
	return null

func car_info() -> Dictionary:
	var o := {}
	for key in drives: o[key] = [snappedf(drives[key].d, 0.01), drives[key].st]
	return o

func _client_drive(dt: float) -> void:
	for key in remote_drive:
		var id: String = String(key).trim_prefix("ride:")
		if not vis.has(id) or not is_instance_valid(vis[id]): continue
		var n: Node3D = vis[id] if not String(key).begins_with("ride:") else (vis[id].get_node_or_null("ride") as Node3D)
		if n == null: continue
		var m = by_id[id]
		if not n.has_meta("o"):
			n.set_meta("o", n.global_position)
			var ya := float(m.ride[2]) if String(key).begins_with("ride:") else float(m.car[2])
			var along := Vector3(cos(ya), 0, -sin(ya))
			n.set_meta("dir", along if String(key).begins_with("ride:") else _drive_dir(m))
			n.set_meta("d", 0.0)
		var tgt := float(remote_drive[key][0]); var st := String(remote_drive[key][1])
		var d := lerpf(float(n.get_meta("d")), tgt + (2.0 if st == "go" else 0.0), 1.0 - exp(-dt * 3.0))
		n.set_meta("d", d)
		n.global_position = n.get_meta("o") + n.get_meta("dir") * d
		if st == "gone": n.visible = false
