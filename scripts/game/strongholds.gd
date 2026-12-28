## AF-7 Phase 1B: Hong Shing Triad strongholds, one per block (data/strongholds.json from tools/build_strongholds.py).
## Streaming (1B fix, t73u-t75u): branding (sign + flags + duffel) within 150 m; cover props (collision + AI cover) within 90 m;
##   far LOD "puppet" guards (pooled actors, idle anim at 7-15 Hz, no AI / physics) at every un-cleared stronghold within 150 m;
##   full-AI crews for the 4 nearest within 70 m, spawned one guard per frame where the puppet stood (no 15-guard hitch).
##   A crew is released past 120 m, alarm or not (the 1B bug: an alarmed crew was never released, so the 2 slots filled
##   at spawn and every other stronghold stayed empty). Guards killed stay dead for the session (dead_idx).
## Clear all guards, then grab the 三合會 duffel (walk onto it) -> block LIBERATED (blocks.status + save + maps).
## Stealth hooks: lookout with long vision; any guard that spots/hears you raises the stronghold ALARM (all guards alerted).
extends RefCounted

const R_SHOW := 150.0
const R_PROPS := 90.0
const R_MAN := 70.0
const R_UNMAN := 120.0
const MAX_MANNED := 3
const R_PUP := 150.0
const R_GUNLESS := 100.0
const MAX_PUPPETS := 32
const MAX_AWAKE := 2          # crews running full AI at once (HD 630 CPU budget)
const R_WAKE := 45.0         # an un-alarmed crew further than this is paused (no AI / physics / anim)
# 7 design-doc classes -> 3 sheet looks (reference/sheet_enemy_faction.jpg)
const ROLE := {
	"sniper": ["hst_boss", "fn_fal", "sniper"],
	"lookout": ["hst_dealer", "glock17", "pistol"], "dealer": ["hst_dealer", "glock17", "pistol"],
	"gunman": ["hst_enforcer", "mp5", "rifleman"], "enforcer": ["hst_enforcer", "mp5", "rusher"],
	"lieutenant": ["hst_boss", "fn_fal", "heavy"], "commander": ["hst_boss", "fn_fal", "heavy"]}

var w                      # world.gd
var L                      # level
var F: Dictionary = {}     # faction
var list: Array = []
var by_id := {}
var st := {}               # id -> {nodes: Node3D|null, props: Node3D|null, guards: [], manned: bool, alarm: bool, killed: int}
var mats := {}
var t_scan := 0.0
var near_id := ""          # stronghold shown on the HUD
var log: Array = []
var dbg := "--shdebug" in OS.get_cmdline_user_args()
var dbg_t := 0.0
const ACTOR = preload("res://scripts/game/actor.gd")
const WEAPON = preload("res://scripts/game/weapon.gd")
var pool := {}             # model -> [idle puppet actors]
var n_pup := 0
var queue: Array = []      # [id, guard index] waiting to be spawned (one per frame)
var spawn_ms_max := 0.0
var frz: Array = []        # puppets to freeze once posed (static idle stance = zero anim cost)
var remote_manned := {}    # t96u co-op client: id -> [alive, alarm] of the host's manned crews
var route_on := Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--shroute="))

func setup(world, level) -> void:
	w = world; L = level
	var d = JSON.parse_string(FileAccess.get_file_as_string(preload("res://scripts/assets.gd").res_or_exe("data/strongholds.json")))
	if d == null: return
	F = d.faction
	list = d.strongholds
	for s in list:
		_add_sniper(s)
		by_id[s.id] = s
		st[s.id] = {"vis": null, "props": null, "guards": [], "manned": false, "alarm": false, "pups": [], "dead_idx": {}, "ground": []}
	for k in ["sign", "flag", "duffel"]:
		var m := StandardMaterial3D.new()
		m.albedo_texture = w._tex_rel("assets/kad/triad_%s.png" % k)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.emission_enabled = k == "sign"
		m.emission = Color(1, 1, 1); m.emission_texture = m.albedo_texture if k == "sign" else null
		m.emission_energy_multiplier = 0.3
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if k == "flag" else BaseMaterial3D.CULL_BACK
		mats[k] = m
	var ladder_mat := StandardMaterial3D.new()
	ladder_mat.albedo_color = Color("eab440")
	ladder_mat.emission_enabled = true
	ladder_mat.emission = Color("744920")
	mats.ladder = ladder_mat
	_tmpl_start()

# A lot has no roof of its own. Prefer the original house so existing
# encounters keep their ladder, facing and sniper positions.
func _lot_roof(s) -> Array:
	var center := Vector2(s.front[0], s.front[1])
	var nearest := 25.0
	var roof := []
	for chunk in w.chunks.values():
		for h in chunk.get("houses", []):
			var distance := center.distance_to(Vector2(h[0], h[1]))
			if distance < nearest:
				nearest = distance
				roof = h
	if not roof.is_empty(): return roof
	# The Philadelphia layout replaced some rows with mapped buildings.
	# Stacked panels share an origin in XZ. Use the highest top edge on
	# the nearest facade wide enough for the pair and the ladder.
	for chunk in w.chunks.values():
		for bay in chunk.get("panels", []):
			var pos := Vector2(bay[0], bay[1])
			var distance := center.distance_to(pos)
			if distance > nearest or bay[3] < 3.0: continue
			if w.blocks.block_at(pos) != s.id: continue
			var height: float = bay[8] + bay[4]
			if distance == nearest and not roof.is_empty() and height <= roof[4]: continue
			nearest = distance
			roof = [bay[0], bay[1], bay[2], bay[3], height]
	return roof

# Append both snipers so existing guard indices remain stable.
func _add_sniper(s) -> void:
	var roof: Array = _lot_roof(s) if s.lot else s.front
	if roof.is_empty(): return
	# Leave room for the 0.30 m capsule, with the torso visible from street level.
	var inset := Vector2(sin(roof[2]), cos(roof[2])) * 0.42
	var front := Vector3(sin(roof[2]), 0, cos(roof[2]))
	s.ladder = Vector3(roof[0], roof[4], roof[1]) + front * 0.26
	s.ladder_yaw = roof[2]
	var across := Vector2(cos(roof[2]), -sin(roof[2]))
	var spacing := minf(3.0, roof[3] * 0.31)
	var offsets := [-spacing, spacing]
	# The taller building opposite K-071 screens the right end of this
	# roof from the playable street. Keep the second guard left of the ladder.
	if w.city.enabled and s.id == "K-071": offsets[1] = -1.25
	for offset in offsets:
		var point: Vector2 = Vector2(roof[0], roof[1]) - inset + across * offset
		s.guards.append(["sniper", point.x, point.y, roof[4], roof[2]])

func cleared(id: String) -> bool:
	var s = w.blocks.status.get(id, "occupied")
	if w.raids and w.raids.sh_done.has(id): return true     # t91u: stronghold done, block waits for its row house
	return s == "liberated" or s == "restored"

func _front(s) -> Array:   # [origin Vector3, f (out of the facade), side]
	var fr: Array = s.front
	var f := Vector3(sin(fr[2]), 0, cos(fr[2]))
	return [Vector3(fr[0], 0, fr[1]), f, Vector3(f.z, 0, -f.x)]

func _quad(parent: Node3D, mat: Material, size: Vector2, pos: Vector3, f: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = size
	mi.mesh = q; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.look_at(pos - f, Vector3.UP)      # quad faces +z -> turn its front out of the facade
	mi.visibility_range_end = R_SHOW + 10.0

func _show_ladder(parent: Node3D, ladder: Vector3, yaw: float) -> void:
	var mesh := BoxMesh.new()
	mesh.material = mats.ladder
	var bars := MultiMesh.new()
	bars.transform_format = MultiMesh.TRANSFORM_3D
	bars.mesh = mesh
	var count := floori((ladder.y - 0.7) / 0.34)
	bars.instance_count = count + 2
	for i in 2:
		var size := Vector3(0.06, ladder.y - 0.16, 0.075)
		bars.set_instance_transform(i, Transform3D(Basis.from_scale(size), Vector3(0.62 * i - 0.31, -ladder.y * 0.5 + 0.38, 0)))
	for i in count:
		bars.set_instance_transform(i + 2, Transform3D(Basis.from_scale(Vector3(0.6, 0.05, 0.06)), Vector3(0, -0.07 - 0.34 * i, 0)))
	var rail := MultiMeshInstance3D.new()
	rail.multimesh = bars
	rail.name = "RoofLadder"
	rail.visibility_range_end = R_PROPS
	parent.add_child(rail)
	rail.global_position = ladder
	rail.rotation.y = yaw

func ladder_tick() -> void:
	var pl = L.player
	if L.raid or L.finished or pl.dead or pl.bot or not pl.input_enabled or L.hud.prompt != "": return
	for s in list:
		if not s.has("ladder"): continue
		var delta: Vector3 = pl.global_position - s.ladder
		if delta.x * delta.x + delta.z * delta.z > 2.5 * 2.5: continue
		var up: bool = pl.global_position.y < 1.6
		if not up and absf(delta.y) > 0.85: continue
		L.hud.prompt = "[G] CLIMB TO ROOF" if up else "[G] CLIMB DOWN"
		if Input.is_action_just_pressed("use"): _use_ladder(s, up)
		return

func _use_ladder(s, up: bool) -> void:
	var spots := []
	var basis := Basis(Vector3.UP, s.ladder_yaw)
	var origin: Vector3 = s.ladder
	if not up: origin.y = 0.3
	for z in ([-0.8, -1.7] if up else [1.0, 1.6, 2.0]):
		for x in [0.0, -0.85, 0.85]:
			spots.append(origin + basis * Vector3(x, 0, z))
	L.player.climb_to(spots, s.ladder_yaw + PI, -0.4 if up else 0.0)

func _show(s) -> Node3D:
	var n := Node3D.new(); L.add_child(n)
	if s.has("ladder"): _show_ladder(n, s.ladder, s.ladder_yaw)
	var a: Array = _front(s)
	var o: Vector3 = a[0]; var f: Vector3 = a[1]; var sd: Vector3 = a[2]
	var lot: bool = s.get("lot", false)
	if lot:
		_quad(n, mats.sign, Vector2(3.6, 0.9), o + f * 0.12 + Vector3.UP * 2.1, f)
	else:
		# Shift the sign off the yellow ladder at the facade centre.
		var width := minf(2.4, s.front[3] * 0.5 - 0.54)
		var sign_pos: Vector3 = o + f * 0.12 + Vector3.UP * 3.3 - sd * (0.46 + width * 0.5)
		_quad(n, mats.sign, Vector2(width, width * 0.25), sign_pos, f)
		for sx in [-1.0, 1.0]:
			_quad(n, mats.flag, Vector2(0.7, 1.4), o + f * 0.1 + sd * (sx * 1.9) + Vector3(0, 5.2, 0), f)
	# 三合會 duffel = the stash (loot); low box, no collision (it is picked up)
	var du := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.75, 0.34, 0.36)
	du.mesh = bm; du.material_override = mats.duffel
	n.add_child(du)
	du.global_position = Vector3(s.stash[0], 0.17 + 0.15, s.stash[1])
	du.rotation.y = s.front[2]
	du.name = "duffel"
	du.add_child(preload("res://scripts/game/objmark.gd").make(1.35, -0.15))     # t138u: glowing arrow over the grab (hides with the duffel)
	return n

func _props(s) -> Node3D:
	var n := Node3D.new(); L.add_child(n)
	for p in s.props:
		var a = L.place(p[0], Vector3(p[1], 0.15, p[2]), p[3], true, true)
		a.reparent(n)
	return n

## ---------------------------------------------------------------- far LOD puppets (pooled)
func _ground(s) -> Array:
	var e: Dictionary = st[s.id]
	if e.ground.is_empty():
		var ss = L.get_world_3d().direct_space_state
		for q in s.guards:
			if q[0] == "sniper":
				e.ground.append(q[3])
				continue
			var hit: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q[1], 3.0, q[2]), Vector3(q[1], -1.0, q[2]), 1))
			e.ground.append(hit.position.y if not hit.is_empty() else 0.15)
	return e.ground

## 1B.2: far stand-ins are static meshes baked once from a posed low-poly actor (no skeleton, no skinning, no
## per-frame work at all). Templates: 3 looks x (armed | unarmed past 100 m), baked ~1 s after the world loads.
var tmpl := {}             # key -> [[mesh, rel_xform, [surface materials]]]
var tmpl_src := {}         # key -> posing actor (freed after baking)
var tmpl_t := -1.0

func _tmpl_start() -> void:
	var k := 0
	for look in [["hst_dealer", "glock17"], ["hst_enforcer", "mp5"], ["hst_boss", "fn_fal"]]:
		for wid in [look[1], ""]:
			var ac = ACTOR.new(); L.add_child(ac)
			ac.setup("assets/characters/%s_lod.glb" % look[0])
			if wid != "":
				var g = WEAPON.new(); g.setup(wid); ac.equip(g)
			ac.grounded = true
			ac.global_position = Vector3(k * 3.0, -60.0, 0.0); k += 1
			tmpl_src[look[0] + "|" + wid] = ac
	tmpl_t = 1.2

func _tmpl_bake() -> void:
	for key in tmpl_src:
		var ac = tmpl_src[key]
		var inv: Transform3D = ac.global_transform.affine_inverse()
		var parts: Array = []
		for mi in ac.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree() or mi.mesh == null: continue
			var mesh: Mesh = mi.mesh
			if mi.skin != null or String(mi.skeleton) != "":
				var bk: ArrayMesh = null
				if DisplayServer.get_name() != "headless": bk = mi.bake_mesh_from_current_skeleton_pose()
				mesh = bk if bk != null else mi.mesh     # headless (dummy renderer) cannot bake: rest pose
			var mats: Array = []
			for si in mesh.get_surface_count():
				var mt = mi.get_active_material(si)
				mats.append(mt)
			parts.append([mesh, inv * mi.global_transform, mats])
		tmpl[key] = parts
		ac.queue_free()
	tmpl_src.clear()

func tmpl_ready() -> bool:
	return not tmpl.is_empty()

func _pup_get(model: String, wid: String):
	var key := model + "|" + wid
	var a: Array = pool.get(key, [])
	if not a.is_empty():
		var x = a.pop_back()
		x.visible = true
		return x
	var n := Node3D.new(); L.add_child(n)
	for pt in tmpl[key]:
		var mi := MeshInstance3D.new(); mi.mesh = pt[0]; mi.transform = pt[1]
		for si in pt[2].size(): mi.set_surface_override_material(si, pt[2][si])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = R_PUP
		n.add_child(mi)
	n.set_meta("key", key)
	return n

func _pup_put(ac) -> void:
	ac.visible = false
	var k: String = ac.get_meta("key")
	if not pool.has(k): pool[k] = []
	pool[k].append(ac)
	n_pup -= 1

func _pup_show(s, d: float) -> void:
	var e: Dictionary = st[s.id]
	var gy: Array = _ground(s)
	var f: Vector3 = _front(s)[1]
	var rng := RandomNumberGenerator.new(); rng.seed = hash(s.id)
	e.pups = []
	for i in s.guards.size():
		var q: Array = s.guards[i]
		# A decorative puppet has no hitboxes. Only show a real, damageable sniper.
		if q[0] == "sniper" or e.dead_idx.has(i) or n_pup >= MAX_PUPPETS:
			e.pups.append(null); continue
		var r: Array = ROLE[q[0]]
		var ac = _pup_get(r[0], r[1] if d < R_GUNLESS else "")    # past 100 m: no gun (cheapest LOD)
		ac.global_position = Vector3(q[1], gy[i], q[2])
		ac.rotation.y = atan2(f.x, f.z) + rng.randf_range(-0.9, 0.9)
		e.pups.append(ac); n_pup += 1
	e.pup_far = d >= R_GUNLESS

func _pup_hide(id: String, i := -1) -> void:
	var e: Dictionary = st[id]
	for k in e.pups.size():
		if (i < 0 or k == i) and e.pups[k] != null:
			_pup_put(e.pups[k]); e.pups[k] = null
	if i < 0: e.pups = []

func pups_visible(id: String) -> int:
	var c := 0
	for a in st[id].pups:
		if a != null: c += 1
	return c

## ---------------------------------------------------------------- full-AI crews (streamed, staggered)
func _man(s) -> void:
	var e: Dictionary = st[s.id]
	e.guards = []; e.manned = true; e.alarm = false; e.told = false
	for i in s.guards.size():
		if not e.dead_idx.has(i): queue.append([s.id, i])

func _spawn_one(id: String, i: int, retries := 0) -> void:
	var t0 := Time.get_ticks_usec()
	var s = by_id[id]; var e: Dictionary = st[id]
	var q: Array = s.guards[i]
	var r: Array = ROLE[q[0]]
	var face: Vector3 = _front(s)[1]
	var yaw := atan2(face.x, face.z) + randf_range(-0.6, 0.6)
	if i < e.pups.size() and e.pups[i] != null: yaw = e.pups[i].rotation.y
	var gy: Array = _ground(s)
	if q[0] == "sniper":
		# Check streamed collision at activation, including rebuilt raid houses.
		var feet := Vector3(q[1], q[3], q[2])
		var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 2.0, feet - Vector3.UP * 0.6, 1)
		var hit: Dictionary = L.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or absf(hit.position.y - feet.y) > 0.6:
			# A fast arrival can beat the streamed collision by several frames.
			# A missing roof is never a kill. Try again on the next activation.
			if retries < 16: queue.append([id, i, retries + 1])
			return
		gy[i] = hit.position.y
		yaw = q[4]
	var n = L.spawn_npc(r[0], r[1], "enemy", r[2], Vector3(q[1], gy[i] + 0.05, q[2]), yaw)
	_stats(n, q[0])
	if q[0] == "sniper":
		# Distant crews sleep with PROCESS_MODE_DISABLED. Their visible sniper
		# must still take damage until the whole crew streams out.
		n.head_box.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		n.body_box.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		n._update_hitboxes()
	n.set_meta("sh", id); n.set_meta("gi", i); n.set_meta("t0", w.play_time)
	if e.alarm: n.hear(L.player.global_position, L.player)
	e.guards.append(n)
	_pup_hide(id, i)
	spawn_ms_max = maxf(spawn_ms_max, (Time.get_ticks_usec() - t0) / 1000.0)

## sheet stats: dealer HP100/AR10/SPD110, enforcer HP150/AR50/SPD100, boss HP200/AR100/SPD80
func _stats(n, role: String) -> void:
	match role:
		"sniper":
			n.hp = 100.0; n.armor = 10.0; n.vision = 45.0; n.react = 0.9
		"lookout", "dealer":
			n.hp = 100.0; n.armor = 10.0; n.speed_mul = 1.1
			if role == "lookout": n.vision = 36.0
		"gunman", "enforcer":
			n.hp = 150.0; n.armor = 50.0; n.speed_mul = 1.0
		_:
			n.hp = 200.0; n.armor = 100.0; n.speed_mul = 0.8
	n.max_hp = n.hp

func _unman(id: String) -> void:
	var e: Dictionary = st[id]
	for n in e.guards:
		if is_instance_valid(n):
			if n.dead: e.dead_idx[int(n.get_meta("gi"))] = true
			L.npcs.erase(n); n.queue_free()
	queue = queue.filter(func(x): return x[0] != id)
	e.guards = []; e.manned = false; e.alarm = false; e.told = false

func alive(id: String) -> int:
	var c := 0
	for n in st[id].guards:
		if is_instance_valid(n) and not n.dead: c += 1
	for x in queue:
		if x[0] == id: c += 1
	return c

## guards an observer would see at this stronghold right now (live crew + far puppets)
func visible_guards(id: String) -> int:
	var c := pups_visible(id)
	for n in st[id].guards:
		if is_instance_valid(n) and not n.dead: c += 1
	return c

## --shroute=N test hook: move the player at 7 m/s through the fronts of N strongholds (nearest-neighbour order from the
## start, skipping the 2 nearest to spawn), wait 3 s at each and log what a player would see. Writes shots/shroute.json.
var rt := {}
func _route(dt: float) -> void:
	if rt.is_empty():
		var n := int(String(Array(OS.get_cmdline_user_args()).filter(func(a): return a.begins_with("--shroute="))[0]).split("=")[1])
		var at: Vector3 = L.player.global_position
		var left: Array = list.duplicate()
		left.sort_custom(func(a, b): return at.distance_to(_fp(a)) < at.distance_to(_fp(b)))
		var tele := "--shteleport" in OS.get_cmdline_user_args()
		if not tele: left = left.slice(2)
		var order: Array = []
		var cur := at
		while order.size() < n and not left.is_empty():
			left.sort_custom(func(a, b): return cur.distance_to(_fp(a)) < cur.distance_to(_fp(b)))
			var nx = left.pop_front(); order.append(nx); cur = _fp(nx)
		L.player.collision_mask = 0          # glide through blocks between stops (streaming is distance-based)
		rt = {"tele": tele, "order": order, "i": 0, "wait": -1.0, "log": [], "t_max": 0.0, "seen": {}}
	rt.t_max = maxf(rt.t_max, dt * 1000.0) if w.play_time > 3.0 else 0.0
	var pl = L.player
	for s in list:          # everything a player would see on the way: un-cleared strongholds within 150 m
		var d: float = Vector2(pl.global_position.x, pl.global_position.z).distance_to(Vector2(s.anchor[0], s.anchor[1]))
		if d < R_PUP and not cleared(s.id):
			var r: Dictionary = rt.seen.get(s.id, {"min_seen": 99, "max_seen": 0, "samples": 0})
			if rt.i > 0 or d < 60.0:
				var v := visible_guards(s.id)
				r.min_seen = mini(r.min_seen, v) if r.samples > 4 else r.min_seen
				r.max_seen = maxi(r.max_seen, v); r.samples += 1
			rt.seen[s.id] = r
	if rt.i >= rt.order.size():
		if not rt.get("done", false):
			rt.done = true
			var with := 0
			for k in rt.seen: if rt.seen[k].max_seen > 0: with += 1
			var out := {"route": rt.log, "seen_in_view": rt.seen, "strongholds_seen": rt.seen.size(), "seen_with_guards": with, "frame_ms_max": rt.t_max,
				"spawn_ms_max": spawn_ms_max, "puppets_pooled": n_pup}
			var f = FileAccess.open("res://shots/shroute.json", FileAccess.WRITE); f.store_string(JSON.stringify(out, " ")); f.close()
			print("SHROUTE done: %d stops, %d strongholds seen within 150 m, %d with guards visible, spawn max %.1f ms" % [rt.log.size(), rt.seen.size(), with, spawn_ms_max])
			L.main.get_tree().quit()
		return
	var s = rt.order[rt.i]
	var goal := _fp(s)
	rt.pt = rt.get("pt", 0.0) + dt
	if rt.pt > 2.0:
		rt.pt = 0.0
		_rlog("DBG i=%d goal=%s pos=%s dt=%.3f wait=%.1f t=%.1f" % [rt.i, goal, pl.global_position, dt, rt.wait, w.play_time])
	var to: Vector3 = goal - pl.global_position; to.y = 0.0
	if rt.wait < 0.0:
		if to.length() < 1.0 or rt.tele:
			rt.wait = 3.0
		else:
			var stp := minf(7.0 * dt, to.length())
			pl.global_position = Vector3(pl.global_position.x, 0.3, pl.global_position.z) + to.normalized() * stp
			pl.velocity = Vector3.ZERO
	else:
		rt.wait -= dt
		pl.global_position = Vector3(goal.x, 0.3, goal.z); pl.velocity = Vector3.ZERO
		if rt.wait <= 0.0:
			var e: Dictionary = st[s.id]
			rt.log.append({"id": s.id, "tier": int(s.tier), "guards_total": s.guards.size(), "visible": visible_guards(s.id), "ai_alive": alive(s.id),
				"puppets": pups_visible(s.id), "manned": e.manned, "alarm": e.alarm, "crews_manned": st.keys().filter(func(k): return st[k].manned).size(),
				"t": snappedf(w.play_time, 0.1)})
			_rlog("SHROUTE %s T%d visible=%d ai=%d puppets=%d manned=%s" % [s.id, int(s.tier), visible_guards(s.id), alive(s.id), pups_visible(s.id), e.manned])
			rt.i += 1; rt.wait = -1.0

func _rlog(t: String) -> void:
	print(t)
	var f = FileAccess.open("res://shots/shroute_log.txt", FileAccess.READ_WRITE if FileAccess.file_exists("res://shots/shroute_log.txt") else FileAccess.WRITE)
	f.seek_end(); f.store_line(t); f.close()

func _fp(s) -> Vector3:          # a street spot 14 m out from the stronghold front
	var a: Array = _front(s)
	return a[0] + a[1] * 14.0

## t96u: distance from the nearest player (single-player: just the focus)
func _dist(p2: Vector2, a: Array) -> float:
	var d := p2.distance_to(Vector2(a[0], a[1]))
	if w.foci.size() > 1:
		for f in w.foci:
			d = minf(d, Vector2(f.x, f.z).distance_to(Vector2(a[0], a[1])))
	return d

## t96u co-op client: signage, props, duffels and far stand-ins only; the host owns the crews (ghosts)
func _client_tick(dt: float, p: Vector3) -> void:
	if tmpl_t > 0.0:
		tmpl_t -= dt
		if tmpl_t <= 0.0: _tmpl_bake()
	if not frz.is_empty():
		var keep: Array = []
		for a in frz:
			if not is_instance_valid(a) or not a.visible: continue
			if w.play_time >= a.get_meta("freeze_at"): a.frozen = true
			else: keep.append(a)
		frz = keep
	t_scan -= dt
	if t_scan > 0.0: return
	t_scan = 0.5
	var p2 := Vector2(p.x, p.z)
	var best := ""; var bd := 1e9
	var pup_want: Array = []
	var dist := {}
	for s in list:
		var id: String = s.id
		var d := p2.distance_to(Vector2(s.anchor[0], s.anchor[1]))
		dist[id] = d
		var e: Dictionary = st[id]
		var done := cleared(id)
		if d < R_SHOW and e.vis == null: e.vis = _show(s)
		elif d > R_SHOW + 20.0 and e.vis != null: e.vis.queue_free(); e.vis = null
		if e.vis != null and done and e.vis.has_node("duffel"): e.vis.get_node("duffel").visible = false
		if d < R_PROPS and e.props == null: e.props = _props(s)
		var live: bool = remote_manned.has(id)
		if done or live or d > R_PUP + 15.0:
			if not e.pups.is_empty(): _pup_hide(id)
		elif d < R_PUP and e.pups.is_empty() and tmpl_ready(): pup_want.append(s)
		elif not e.pups.is_empty() and e.get("pup_far", false) and d < R_GUNLESS - 10.0:
			_pup_hide(id); pup_want.append(s)
		if d < bd: bd = d; best = id
	pup_want.sort_custom(func(a, b): return dist[a.id] < dist[b.id])
	for s in pup_want:
		if n_pup + s.guards.size() - st[s.id].dead_idx.size() > MAX_PUPPETS: break
		_pup_show(s, dist[s.id])
	near_id = best if bd < 70.0 else ""

func tick(dt: float, p: Vector3) -> void:
	if list.is_empty(): return
	if w.net_client:
		_client_tick(dt, p)
		return
	if route_on: _route(dt)
	var p2 := Vector2(p.x, p.z)
	if tmpl_t > 0.0:
		tmpl_t -= dt
		if tmpl_t <= 0.0:
			_tmpl_bake()
			if "--pupshow" in OS.get_cmdline_user_args():     # debug: the 6 baked stand-ins in a row in front of the camera
				var c: Transform3D = L.cam.global_transform
				var f := -c.basis.z; f.y = 0; f = f.normalized(); var sd := Vector3(f.z, 0, -f.x)
				var k := 0
				for key in tmpl:
					var pp = _pup_get(key.split("|")[0], key.split("|")[1])
					pp.global_position = Vector3(c.origin.x, L.player.global_position.y, c.origin.z) + f * 6.0 + sd * ((k - 2.5) * 1.1)
					pp.rotation.y = atan2(-f.x, -f.z); k += 1
					print("PUP ", key, " parts=", tmpl[key].size())
	if not frz.is_empty():
		var keep: Array = []
		for a in frz:
			if not is_instance_valid(a) or not a.visible: continue
			if w.play_time >= a.get_meta("freeze_at"): a.frozen = true
			else: keep.append(a)
		frz = keep
	if not queue.is_empty():                 # one guard per frame
		var x: Array = queue.pop_front()
		if st[x[0]].manned and not cleared(x[0]): _spawn_one(x[0], x[1], x[2] if x.size() > 2 else 0)
	if dbg:
		dbg_t -= dt
		if dbg_t <= 0.0:
			dbg_t = 10.0
			for id in st:
				if not st[id].manned: continue
				var g := []
				for n in st[id].guards:
					if is_instance_valid(n) and not n.dead: g.append("%s(%.0f,%.0f,%.1f) s%d hp%.0f" % [n.model_name, n.global_position.x, n.global_position.z, n.global_position.y, n.state, n.hp])
				print("SHDBG t=%.0f %s alarm=%s player=(%.0f,%.0f) hp=%.0f alive: %s" % [w.play_time, id, st[id].alarm, p.x, p.z, L.player.hp, ", ".join(g)])
	t_scan -= dt
	if t_scan <= 0.0:
		t_scan = 0.5
		var best := ""; var bd := 1e9
		var want: Array = []
		var pup_want: Array = []
		var dist := {}
		for s in list:
			var id: String = s.id
			var d := _dist(p2, s.anchor)
			dist[id] = d
			var e: Dictionary = st[id]
			var done := cleared(id)
			if d < R_SHOW and e.vis == null: e.vis = _show(s)
			elif d > R_SHOW + 20.0 and e.vis != null: e.vis.queue_free(); e.vis = null
			if e.vis != null and done and e.vis.has_node("duffel"): e.vis.get_node("duffel").visible = false
			if d < R_PROPS and e.props == null: e.props = _props(s)
			if done:
				if not e.pups.is_empty(): _pup_hide(id)
				if e.manned: _unman(id)
			else:
				# release: past R_UNMAN, alarmed or not (1B bug fix)
				if e.alarm and w.play_time - float(e.get("last_aware", 0.0)) > 30.0 and d > R_MAN: e.alarm = false   # alarm cools down
				if e.manned and d > (170.0 if e.alarm else R_UNMAN): _unman(id)
				if not e.manned and d < R_MAN and e.props != null: want.append(id)
				# far LOD puppets
				if not e.manned and d < R_PUP and e.pups.is_empty() and tmpl_ready(): pup_want.append(s)
				elif not e.manned and d > R_PUP + 15.0 and not e.pups.is_empty(): _pup_hide(id)
				elif not e.manned and not e.pups.is_empty() and e.get("pup_far", false) and d < R_GUNLESS - 10.0:
					_pup_hide(id); pup_want.append(s)        # coming closer: swap to armed stand-ins
			if d < bd: bd = d; best = id
		# puppets nearest first; a stronghold that doesn't fit under MAX_PUPPETS waits (retried next scan)
		pup_want.sort_custom(func(a, b): return dist[a.id] < dist[b.id])
		for s in pup_want:
			if n_pup + s.guards.size() - st[s.id].dead_idx.size() > MAX_PUPPETS: break
			_pup_show(s, dist[s.id])
		# crews: nearest first; a nearer stronghold takes the slot of the farthest un-alarmed crew
		want.sort_custom(func(a, b): return dist[a] < dist[b])
		for id in want:
			var manned: Array = []
			for k in st:
				if st[k].manned: manned.append(k)
			if manned.size() >= MAX_MANNED:
				manned.sort_custom(func(a, b): return dist[a] > dist[b])
				var far: String = manned[0]
				if dist[far] > dist[id] + 15.0 and (not st[far].alarm or dist[far] > R_UNMAN): _unman(far)
				else: continue
			_man(by_id[id])
		near_id = best if bd < 70.0 else ""
	# alarm + clear + loot for the manned ones (every frame: cheap, <= 4 strongholds)
	# at most MAX_AWAKE crews run AI at once (nearest first); the rest hold still where they stand
	var awake := {}
	var cand: Array = []
	for id in st:
		if st[id].manned and not cleared(id):
			var sa = by_id[id].anchor
			var dd: float = _dist(p2, sa)
			if dd <= (75.0 if st[id].alarm else R_WAKE): cand.append([dd, id])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(MAX_AWAKE, cand.size()): awake[cand[k][1]] = true
	for id in st:
		var e: Dictionary = st[id]
		if not e.manned or cleared(id): continue
		var sleep: bool = not awake.has(id)
		for n in e.guards:
			if is_instance_valid(n) and not n.dead and w.play_time - float(n.get_meta("t0", 0.0)) > 0.6:
				var pm := Node.PROCESS_MODE_DISABLED if sleep else Node.PROCESS_MODE_INHERIT
				if n.process_mode != pm: n.process_mode = pm
		var n_alive := 0
		for n in e.guards:
			if not is_instance_valid(n): continue
			if n.dead: e.dead_idx[int(n.get_meta("gi"))] = true
			else: n_alive += 1
			if not n.dead and n.aware(): e.last_aware = w.play_time
			if not e.alarm and n.aware():
				e.alarm = true
				L.hud.say("ALARM - HONG SHING STRONGHOLD %s" % id, 2.0)
				for m in e.guards:
					if is_instance_valid(m) and not m.dead: m.hear(p, L.player)
		for x in queue:
			if x[0] == id: n_alive += 1
		if n_alive == 0:
			var s = by_id[id]
			var bag := Vector2(s.stash[0], s.stash[1])
			# A player on the roof is not standing on the duffel.
			if w.foci.any(func(pos): return pos.y < 1.6 and Vector2(pos.x, pos.z).distance_to(bag) < 1.8):
				_liberate(id)
			elif not e.get("told", false):
				e.told = true
				L.hud.say("STRONGHOLD %s CLEARED - SECURE THE DUFFEL" % id, 3.0)

func _liberate(id: String) -> void:
	if w.raids and w.raids.has(id) and not w.raids.is_cleared(id):
		# t91u: this block also has a Hong Shing row house - the stash is ours, the block flips once the house is cleared
		w.raids.sh_done[id] = true
		var e0: Dictionary = st[id]
		if e0.vis != null and e0.vis.has_node("duffel"): e0.vis.get_node("duffel").visible = false
		L.hud.say("STASH SECURED - RAID THE ROW HOUSE (RED DOOR) TO LIBERATE %s" % id, 4.0)
		L.hud.mm_seen = -1
		w.save_game()
		return
	w.blocks.status[id] = "liberated"
	w.blocks.seen[id] = true
	var e: Dictionary = st[id]
	if e.vis != null and e.vis.has_node("duffel"): e.vis.get_node("duffel").visible = false
	var c: Dictionary = w.blocks.counts()
	L.hud.say("BLOCK %s LIBERATED  -  %d / %d" % [id, c.liberated, c.total], 3.5)
	L.hud.mm_seen = -1        # rebuild minimap colours
	w.save_game()
	log.append({"id": id, "tier": int(by_id[id].tier), "t": snappedf(w.play_time, 0.1), "guards": by_id[id].guards.size(), "player_hp": snappedf(L.player.hp, 0.1)})
	var f = FileAccess.open("res://shots/strongholds_log.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"liberated": log, "counts": c})); f.close()

func hud_line() -> String:
	if near_id == "" or cleared(near_id): return ""
	var s = by_id[near_id]; var e: Dictionary = st[near_id]
	var g: String = ("%d/%d GUARDS" % [alive(near_id), s.guards.size()]) if e.manned else "%d GUARDS" % (s.guards.size() - e.dead_idx.size())
	if w.net_client and remote_manned.has(near_id):
		var rm: Array = remote_manned[near_id]
		g = "%d/%d GUARDS%s" % [int(rm[0]), s.guards.size(), "  [ALARM]" if rm[1] else ""]
		return "HONG SHING STRONGHOLD %s  T%d %s  %s" % [near_id, int(s.tier), String(s.kind).to_upper(), g]
	return "HONG SHING STRONGHOLD %s  T%d %s  %s%s" % [near_id, int(s.tier), String(s.kind).to_upper(), g, "  [ALARM]" if e.alarm else ""]
