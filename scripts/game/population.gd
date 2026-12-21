## AF-7 Phase 1D: neighbourhood residents + the Afflicted, streamed per block around the player.
## Counts follow block status (design doc §7): OCCUPIED = few residents, more Afflicted (more on higher tiers);
## LIBERATED = residents come out, fewer Afflicted (some RECOVERING); RESTORED = most residents, Afflicted recovering.
## When a block flips (stronghold cleared) its people are re-rolled at once, so the change is visible immediately.
## Budget (HD 630): blocks within 50 m spawn, past 75 m despawn; at most 10 residents + 8 Afflicted alive; one person
## spawned per frame (models pre-parsed at start, one per frame); AI + animation throttled by distance (civ.gd).
## Voice: residents speak the user's voice pack (voice.gd) by context: NPC<->NPC conversations, the player walking up,
## Afflicted nearby, gunfire, block just liberated, plus ambient complaints / SEPTA / Eagles / cartel talk by block status.
extends RefCounted
const CIV = preload("res://scripts/game/civ.gd")
const VOICE = preload("res://scripts/game/voice.gd")
const AS = preload("res://scripts/assets.gd")

const R_IN := 50.0
const R_OUT := 75.0
const MAX_RES := 10
const MAX_AFL := 8
# model -> [speaker label, female, personality category weights (added to the block-status weights)]
const WHO := {
	"cit_eagles": ["Eagles fan", false, {"eagles": 6, "slang": 2}], "cit_neighbor": ["Neighbor", true, {"complaints": 3, "politics": 2}],
	"cit_youngguy": ["Young guy", false, {"slang": 3, "everyday": 2}], "cit_corner": ["Corner regular", false, {"slang": 2, "cartel": 3}],
	"cit_grandma": ["Grandmom", true, {"complaints": 4, "cartel": 2}], "cit_worker": ["City worker", false, {"everyday": 3, "politics": 2}],
	"cit_commuter": ["SEPTA commuter", false, {"septa": 6}], "cit_youngwoman": ["Young woman", true, {"everyday": 3, "slang": 2}]}
const MEN := ["Big Mike", "Joey", "Frankie", "Sal", "Ray", "Tommy", "Dougie", "Vinny", "Lou", "Danny", "Marcus", "Hector", "Kev", "Bobby"]
const WOMEN := ["Dolores", "Rosemarie", "Tina", "Denise", "Carmen", "Patty", "Shonda", "Maria", "Linda", "Gina", "Theresa", "Keisha"]
const RES_MODELS := ["cit_eagles", "cit_neighbor", "cit_youngguy", "cit_corner", "cit_grandma", "cit_worker", "cit_commuter", "cit_youngwoman"]
const AFL_MODELS := ["afl_canvas", "afl_crop", "afl_hood", "afl_flannel", "afl_puffer", "afl_track", "afl_oldwoman", "afl_puffer2"]
# design doc initial weights: DORMANT 28 / WANDERING 25 / DISORIENTED 20 / CURIOUS 12 / AGGRESSIVE 10 / FRIGHTENED 5 (+ VOCAL from wandering)
const AFL_W := [[CIV.S.DORMANT, 28], [CIV.S.WANDERING, 21], [CIV.S.VOCAL, 4], [CIV.S.DISORIENTED, 20], [CIV.S.CURIOUS, 12], [CIV.S.AGITATED, 10], [CIV.S.FRIGHTENED, 5]]
# Fictional characters' lines, heavy working-class Philly delivery (design doc §9). Shown as subtitles.
const LINES := {
	"occupied": ["Youse gotta be careful round here, hon. Them Hong Shing boys own this whole block now.",
		"I been on this block forty years. Never seen it this bad. Friggin' shame.",
		"Can't even walk to the Wawa no more without some jawn followin' ya.",
		"My mom-mom used to sit on that stoop. Now look at it.",
		"Keep ya head down. They got lookouts on every corner, I'm tellin' ya.",
		"El's runnin' late again. SEPTA, man. Some things never change.",
		"They shuttered Rosie's. Thirty years that store was there.",
		"Don't go by that house with the red flags. I'm serious, jawn."],
	"liberated": ["Yo! Youse actually ran 'em off? Get outta here!",
		"First time in a year I let the kids play out front.",
		"I'm gonna sweep this whole pavement tonight, watch.",
		"Somebody call the city, tell 'em to send a truck for this trash.",
		"Bless you, hon. Bless you. My door stays unlocked tonight.",
		"Go Birds! ...Sorry, I'm just happy, that's all."],
	"restored": ["Shop's open again! Hoagies are on me, I mean it.",
		"Block party Saturday. Youse better come down.",
		"Look at this street. Looks like when I was a kid.",
		"My cousin's movin' back from down the shore, can ya believe it?"],
	"flee": ["Aw jeez! Get inside, get inside!", "Not again! Somebody call nine-one-one!", "Down! Get down!", "I'm outta here, I'm outta here!"],
	"afl_wake": ["...Huh? Leave me 'lone...", "Wha... who's there?"],
	"afl_curious": ["You got a dollar? Just a dollar...", "Hey... hey, you a cop? You look like a cop.", "You seen my sister? She was right here..."],
	"afl_vocal": ["THEY'RE IN THE WALLS! THE LOTUS IS IN THE WALLS!", "Don't touch me! Nobody touch me!", "It's crawlin'... it's all crawlin'..."],
	"afl_agitated": ["Back up! BACK UP!", "Get away from me, man!", "Whatchoo lookin' at?!"],
	"afl_attack": ["AAAH!", "I said BACK OFF!"],
	"afl_help": ["...Thank you. I... I'm gonna sit a minute.", "Okay... okay. I'm okay. Thanks, man."],
	"civ_down": ["CIVILIAN DOWN"], "afl_down": ["AFFLICTED DOWN - THEY'RE RESIDENTS TOO. SHOVE (F) OR HELP (G)"],
}

var w
var L
var runs := {}            # block id -> [run arrays]
var centers := {}         # block id -> [Vector2 centre, radius]
var spawned := {}         # block id -> {status, people: []}
var people: Array = []
var t_scan := 0.0
var say_t := 0.0
var stats := {"spawned_res": 0, "spawned_afl": 0, "helped": 0, "shoved": 0, "civ_dead": 0, "afl_dead": 0, "max_alive": 0}
var attacks := 0
var show_mode := _show_mode()          # "" | both | res | afl
var show_pending := show_mode != ""
static func _show_mode() -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--popshow": return "both"
		if a.begins_with("--popshow="): return a.get_slice("=", 1)
	return ""

## --popshow: the 8 residents (sheet_citizens order) and the 8 Afflicted in the 8 sheet states, lined up for a screenshot
func _popshow() -> void:
	show_pending = false
	var f: Vector3 = -L.cam.global_transform.basis.z; f.y = 0.0; f = f.normalized()
	var sd := Vector3(f.z, 0, -f.x)
	var c0: Vector3 = L.cam.global_position + f * 11.0
	c0.y = 0.0
	L.cam_hold = true
	if L.player: L.player.visible = false
	var camp: Vector3 = c0 - f * 5.2 + Vector3(0, 1.7, 0)
	L.cam.global_transform = Transform3D(Basis.IDENTITY, camp).looking_at(c0 + f * 1.1 + Vector3(0, 0.9, 0), Vector3.UP)
	var lt := OmniLight3D.new(); L.add_child(lt); lt.global_position = c0 - f * 2.5 + Vector3(0, 3.5, 0)
	lt.light_energy = 2.2; lt.omni_range = 14.0; lt.light_color = Color(1.0, 0.85, 0.65)
	var st := [CIV.S.DORMANT, CIV.S.WANDERING, CIV.S.DISORIENTED, CIV.S.CURIOUS, CIV.S.AGITATED, CIV.S.AGGRESSIVE, CIV.S.FRIGHTENED, CIV.S.RECOVERING]
	var poses := [{}, CIV.HUNCH, CIV.HUNCH, CIV.REACH, CIV.FLAIL, CIV.REACH, CIV.COWERP, CIV.SITP]
	var rows: Array = [0, 1] if show_mode == "both" else ([1] if show_mode == "afl" else [0])
	for row in rows:
		for i in 8:
			var p: Vector3 = c0 + f * (2.2 * row if show_mode == "both" else 0.0) + sd * ((3.5 - i) * 1.15 + (0.55 if row == 1 and show_mode == "both" else 0.0))
			var n = CIV.new(); L.add_child(n)
			n.setup(self, L, (RES_MODELS if row == 0 else AFL_MODELS)[i], "resident" if row == 0 else "afflicted", "", [[p.x, p.z], [p.x + 0.01, p.z]], 0)
			n.hold = true
			if row == 1:
				n.go(st[i], 1e6); n.hold_pose = poses[i]
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 3.0, p.z), Vector3(p.x, -1.0, p.z), 1)
			var hit: Dictionary = L.get_world_3d().direct_space_state.intersect_ray(q)
			n.y0 = hit.position.y if not hit.is_empty() else 0.0
			n.position = Vector3(p.x, n.y0, p.z)
			n.yaw = atan2(camp.x - p.x, camp.z - p.z) + (PI * 0.75 if n.state == CIV.S.FRIGHTENED else 0.0)
			n.actor.rotation.y = n.yaw
			n.actor.civ_pose = n.hold_pose
			people.append(n)
var dbg := "--popdebug" in OS.get_cmdline_user_args()
var V                        # voice.gd
var warm: Array = []         # models still to pre-parse (one per frame, no first-spawn hitch)
var queue: Array = []        # people waiting to spawn: [id, kind, model, run, ix, recovering]
var convo := {}              # {a, b, cat, left, turn}
var lib_t := {}              # block id -> play_time it was liberated
var stat_t := 0.0
var last_res = null
var refill_t := 0.0
var perf_on := Array(OS.get_cmdline_user_args()).any(func(x): return String(x).begins_with("--perftest"))
var cheer: Array = []        # residents of a just-liberated block: first one in earshot cheers at once
var combat_t := 0.0
var near_station := {}       # block id -> bool (SEPTA talk weight)

func setup(world, level) -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--popfocus="): pfocus = String(a).get_slice("=", 1)
	w = world; L = level
	V = VOICE.new()
	warm = RES_MODELS + AFL_MODELS
	var d = JSON.parse_string(FileAccess.get_file_as_string(AS.res_or_exe("data/population.json")))
	if d == null: return
	runs = d.blocks
	for id in runs:
		var mn := Vector2(1e9, 1e9); var mx := Vector2(-1e9, -1e9)
		for r in runs[id]:
			for q in r:
				mn = mn.min(Vector2(q[0], q[1])); mx = mx.max(Vector2(q[0], q[1]))
		centers[id] = [(mn + mx) * 0.5, (mx - mn).length() * 0.5]
		near_station[id] = false
		for st in w.W.get("stations", []):
			if Vector2(float(st[0]), float(st[1])).distance_to(centers[id][0]) < 160.0:
				near_station[id] = true

func _status(id: String) -> String:
	return w.blocks.status.get(id, "occupied")

func _tier(id: String) -> int:
	var b = w.blocks.by_id.get(id, {})
	return int(b.get("tier", 1))

func counts_for(id: String) -> Array:
	var st := _status(id); var t := _tier(id)
	match st:
		"liberated": return [5, 2, 1]        # residents, afflicted, of which recovering
		"restored": return [7, 1, 1]
	return [maxi(1, 3 - t / 2), 2 + int(ceil(t * 0.6)), 0]

func tick(dt: float, p: Vector3) -> void:
	if runs.is_empty(): return
	say_t -= dt
	V.tick(dt)
	if not warm.is_empty():                       # pre-parse one model per frame
		AS.load_glb("assets/characters/%s.glb" % warm.pop_front()).queue_free()
	if not queue.is_empty() and warm.is_empty():  # one person per frame
		_spawn_one(queue.pop_front())
	_convo_tick()
	combat_t -= dt
	if not cheer.is_empty() and V.free_now():
		cheer = cheer.filter(func(c): return is_instance_valid(c) and not c.dead and lib_t.has(c.block) and w.play_time - lib_t[c.block] < 120.0)
		for c in cheer:
			if talk(c, "liberation", true) > 0.0:
				c.met = true; cheer.clear(); stats.cheers = stats.get("cheers", 0) + 1
				break
	if vtest: _vtest(dt)
	if pfocus != "" and w.play_time > 7.0: _pfocus()
	if Input.is_action_just_pressed("use") and L.player and not L.player.dead and not (w.raids and w.raids.near != ""): try_help(L.player.global_position)
	var cam: Vector3 = L.cam.global_position if L.cam else p
	# t98u co-op host: each person reacts to the NEAREST living player (Afflicted chase / bite the partner too)
	var pls: Array = L.players_list() if (L.net and L.net.role == "host" and not L.net.puppet_list().is_empty()) else []
	for c in people:
		if not is_instance_valid(c): continue
		if pls.is_empty():
			c.step(dt, p, cam)
			continue
		var pp: Vector3 = p
		var tn = null
		var bd := 1e18
		for q in pls:
			if q == null or not is_instance_valid(q) or q.dead: continue
			var dd: float = q.global_position.distance_squared_to(c.global_position)
			if dd < bd: bd = dd; pp = q.global_position; tn = q
		c.tgt_pl = tn
		c.step(dt, pp, cam)
	if show_pending and w.play_time > 1.0 and L.cam: _popshow()
	t_scan -= dt
	if t_scan > 0.0 or show_mode != "": return
	t_scan = 0.5
	var p2 := Vector2(p.x, p.z)
	var fs: Array = [p2]
	if w.foci.size() > 1:
		fs = []
		for f in w.foci: fs.append(Vector2(f.x, f.z))
	for id in centers:
		var c: Array = centers[id]
		var d: float = 1e9
		for f in fs:
			var df: float = (f as Vector2).distance_to(c[0]) - c[1]
			if df < d: d = df; p2 = f
		var sp = spawned.get(id)
		if sp != null and (d > R_OUT or sp.status != _status(id)):
			if sp.status == "occupied" and _status(id) != "occupied": lib_t[id] = w.play_time
			_despawn(id)
			sp = null
		if sp == null and d < R_IN:
			_spawn(id, p2)
		elif sp != null and d < R_IN and refill_t <= 0.0:
			_fill(id, p2, 22.0)
	if refill_t <= 0.0: refill_t = 2.0; _cull(p, fs)
	refill_t -= 0.5
	people = people.filter(func(n): return is_instance_valid(n))
	if people.size() > stats.max_alive: stats.max_alive = people.size()
	stat_t -= 0.5
	if stat_t <= 0.0 and (dbg or vtest or perf_on):
		stat_t = 5.0
		_write_stats()
	if dbg and fmod(w.play_time, 5.0) < 0.5:
		var tally := {}
		for n in people: tally[n.kind + ":" + n.sname()] = tally.get(n.kind + ":" + n.sname(), 0) + 1
		print("POPDBG t=%.0f alive=%d blocks=%d %s" % [w.play_time, people.size(), spawned.size(), tally])

func _alive(k: String) -> int:
	var c := 0
	for n in people:
		if is_instance_valid(n) and not n.dead and n.kind == k: c += 1
	return c

func _spawn(id: String, p2: Vector2) -> void:
	spawned[id] = {"status": _status(id), "people": []}
	_fill(id, p2, 9.0)

## top a block up to its status counts, only on sidewalk points 9-52 m from the player (refills use 22 m, out of your face)
func _fill(id: String, p2: Vector2, dmin: float) -> void:
	var rr: Array = runs[id]
	if rr.is_empty(): return
	var cnt := counts_for(id)
	var have := {"resident": 0, "afflicted": 0}
	var used: Array = []
	for n in spawned[id].people:
		if is_instance_valid(n) and not n.dead: have[n.kind] += 1; used.append(Vector2(n.position.x, n.position.z))
	for e in queue:
		if e[0] == id: have[e[1]] += 1
	var rng := RandomNumberGenerator.new(); rng.seed = hash(id + _status(id)) ^ int(w.play_time * 10.0)
	for k in 2:
		var kind := "resident" if k == 0 else "afflicted"
		var want: int = cnt[k] - have[kind]
		var rec_left: int = cnt[2] if k == 1 and have[kind] == 0 else 0
		for i in want:
			var pair := false
			var r: Array = []; var ix := 0; var q := Vector2.ZERO
			if k == 0 and i > 0 and not queue.is_empty() and queue.back()[0] == id and queue.back()[1] == "resident" and not queue.back()[6] and rng.randf() < 0.4:
				r = queue.back()[3]; ix = clampi(int(queue.back()[4]) + 1, 0, r.size() - 1); pair = true   # chatting pair on the stoop
				q = Vector2(r[ix][0], r[ix][1])
			else:
				var ok := false
				for t in 10:
					r = rr[rng.randi() % rr.size()]
					if r.size() < 3: continue
					ix = rng.randi() % r.size()
					q = Vector2(r[ix][0], r[ix][1])
					var dq := q.distance_to(p2)
					if dq < dmin or dq > 52.0: continue
					var close := false
					for u in used: if u.distance_to(q) < 2.2: close = true
					if not close: ok = true; break
				if not ok: continue
			used.append(q)
			var models: Array = RES_MODELS if k == 0 else AFL_MODELS
			queue.append([id, kind, models[rng.randi() % models.size()], r, ix, i < rec_left, pair])

## people who drifted (or were left) past 70 m are recycled so the budget stays around the player
func _cull(pp: Vector3, fs: Array = []) -> void:
	for n in people.duplicate():
		if not is_instance_valid(n) or n.aware() or in_convo(n): continue
		var dn: float = n.global_position.distance_to(pp)
		for f in fs: dn = minf(dn, Vector2(n.global_position.x, n.global_position.z).distance_to(f))
		if dn > 70.0:
			if spawned.has(n.block): spawned[n.block].people.erase(n)
			people.erase(n); cheer.erase(n)
			n.queue_free()
			stats.culled = stats.get("culled", 0) + 1

func _spawn_one(e: Array) -> void:
	var id: String = e[0]
	if not spawned.has(id): return
	if _alive(e[1]) >= (MAX_RES if e[1] == "resident" else MAX_AFL) and not _make_room(e): return
	var n = CIV.new()
	L.add_child(n)
	n.setup(self, L, e[2], e[1], id, e[3], e[4])
	if e[1] == "afflicted":
		if e[5]: n.go(CIV.S.RECOVERING, 1e6)
		else: n.go(afl_state(99.0, id))
	spawned[id].people.append(n)
	people.append(n)
	stats["spawned_res" if e[1] == "resident" else "spawned_afl"] += 1
	if e[1] == "resident":
		if e[6] and last_res != null and is_instance_valid(last_res) and not last_res.dead and last_res.block == id:
			var m = last_res                       # face each other ~1.3 m apart and talk
			var dv: Vector3 = n.position - m.position; dv.y = 0.0
			if dv.length() < 0.8: dv = Vector3(cos(m.yaw), 0, -sin(m.yaw))     # same run point: stand beside
			n.position = m.position + dv.normalized() * 1.3
			n.buddy = m; m.buddy = n
			if n.voice == m.voice:                 # a pair never shares a voice
				var alt: Array = ["voice_02", "voice_03"] if n.female else ["voice_01", "voice_02", "voice_03"]
				alt.erase(m.voice); n.voice = alt[randi() % alt.size()]
			var t := randf_range(25.0, 45.0)
			m.go(CIV.S.CHAT, t); n.go(CIV.S.CHAT, t)
			stats.pairs = stats.get("pairs", 0) + 1
		last_res = n
		if lib_t.has(id) and w.play_time - lib_t[id] < 120.0:
			cheer.append(n)

## cap reached: a nearer spawn (or a just-liberated block) takes the slot of the farthest person of that kind past 30 m
func _make_room(e: Array) -> bool:
	if L.player == null: return false
	var pp: Vector3 = L.player.global_position
	var q: Array = e[3][clampi(int(e[4]), 0, e[3].size() - 1)]
	var dn := Vector2(q[0] - pp.x, q[1] - pp.z).length()
	var far = null; var fd := 0.0
	for n in people:
		if not is_instance_valid(n) or n.kind != e[1] or n.aware(): continue
		var d: float = n.global_position.distance_to(pp)
		if d > fd: fd = d; far = n
	var lib: bool = lib_t.has(e[0]) and w.play_time - lib_t[e[0]] < 120.0
	if far == null or fd < 30.0 or (fd < dn + 10.0 and not lib): return false
	if spawned.has(far.block): spawned[far.block].people.erase(far)
	people.erase(far); cheer.erase(far)
	if convo.get("a") == far or convo.get("b") == far: convo = {}
	far.queue_free()
	stats.swapped = stats.get("swapped", 0) + 1
	return true

func _despawn(id: String) -> void:
	if vtest: print("VTEST despawn %s (%d people) -> %s" % [id, spawned[id].people.size(), _status(id)])
	for n in spawned[id].people:
		if is_instance_valid(n): n.queue_free()
	spawned.erase(id)
	queue = queue.filter(func(e): return e[0] != id)

func afl_state(dp: float, id: String) -> int:
	var st := _status(id)
	if st != "occupied" and randf() < 0.5: return CIV.S.RECOVERING
	var tot := 0
	for e in AFL_W: tot += e[1]
	var r := randi() % tot
	for e in AFL_W:
		r -= e[1]
		if r < 0:
			if e[0] == CIV.S.CURIOUS and dp > 20.0: return CIV.S.WANDERING
			return e[0]
	return CIV.S.WANDERING

func buddy_for(n):
	for m in people:
		if m != n and is_instance_valid(m) and not m.dead and m.kind == "resident" and m.state == CIV.S.WALK and m.position.distance_to(n.position) < 5.0:
			return m
	return null

func pool_for(id: String) -> String:
	return _status(id) if LINES.has(_status(id)) else "occupied"

## Afflicted mumbles (no voice-pack category for them): subtitle only
func say(n, pool: String) -> void:
	if say_t > 0.0 or not LINES.has(pool) or not V.free_now(): return
	if L.player and n.global_position.distance_to(L.player.global_position) > 14.0: return
	say_t = 6.0
	var a: Array = LINES[pool]
	if pool.begins_with("afl_"): L.hud.subtitle("Afflicted", a[randi() % a.size()], 3.0)
	else: L.hud.say("\"%s\"" % a[randi() % a.size()], 3.2)

# ------------------------------------------------------------------ voice (user's voice pack)
func assign_voice(n) -> void:
	var who: Array = WHO.get(n.model_name, ["Resident", false, {}])
	var h: int = abs(hash(str(n.get_instance_id()) + n.model_name))
	n.female = who[1]
	if n.female: n.voice = ["voice_02", "voice_03"][h % 2]
	elif n.model_name in ["cit_eagles", "cit_corner", "cit_worker"]: n.voice = "voice_01" if h % 10 < 7 else ["voice_02", "voice_03"][h % 2]
	else: n.voice = ["voice_01", "voice_02", "voice_03"][h % 3]
	n.vpitch = 0.97 + float(h % 7) * 0.01
	var nm: Array = WOMEN if n.female else MEN
	var taken := {}
	for m in people:
		if is_instance_valid(m) and m.kind == "resident": taken[m.speaker.get_slice(" (", 0)] = true
	var k0: int = (h / 7) % nm.size()
	for j in nm.size():
		if not taken.has(nm[(k0 + j) % nm.size()]): k0 = (k0 + j) % nm.size(); break
	n.speaker = "%s (%s)" % [nm[k0], who[0]]

func ambient_cat(n) -> String:
	var st := _status(n.block)
	var wt := {}
	if lib_t.has(n.block) and w.play_time - lib_t[n.block] < 120.0: return "liberation"
	match st:
		"occupied": wt = {"complaints": 3, "cartel": 3, "politics": 2, "everyday": 2, "slang": 2, "septa": 1, "eagles": 1}
		"liberated": wt = {"everyday": 3, "slang": 2, "eagles": 2, "politics": 1, "septa": 1, "complaints": 1}
		_: wt = {"everyday": 3, "eagles": 3, "slang": 3, "septa": 1}
	if near_station.get(n.block, false): wt["septa"] = wt.get("septa", 0) + 3
	var pers: Dictionary = WHO.get(n.model_name, ["", false, {}])[2]
	for k in pers:
		if st != "occupied" and k == "cartel": continue
		wt[k] = wt.get(k, 0) + pers[k]
	var tot := 0
	for k in wt: tot += wt[k]
	var r := randi() % tot
	for k in wt:
		r -= wt[k]
		if r < 0: return k
	return "everyday"

func talk(n, cat: String, urgent := false) -> float:
	if not is_instance_valid(n) or n.dead or L.player == null or L.player.riding: return 0.0
	if n.global_position.distance_to(L.player.global_position) > V.HEAR: return 0.0
	if n.talk_cd > 0.0 and not urgent: return 0.0
	if cat == "combat":
		if combat_t > 0.0: return 0.0
		combat_t = 3.5
	var d: float = V.speak(n, cat, L.hud, urgent)
	if d > 0.0:
		n.talk_cd = randf_range(18.0, 30.0) + d
		n.talking = d
	return d

func greet_cat(n) -> String:
	if lib_t.has(n.block) and w.play_time - lib_t[n.block] < 120.0: return "liberation"
	return "player"

func afl_near(n, r: float) -> bool:
	for m in people:
		if is_instance_valid(m) and not m.dead and m.kind == "afflicted" and m.position.distance_to(n.position) < r:
			return true
	return false

## NPC<->NPC: two chatting residents trade 2-4 lines on one topic (same category, each in their own voice)
func start_convo(a, b) -> void:
	if not convo.is_empty() or b == null or not is_instance_valid(b) or a.talk_cd > 0.0 or b.talk_cd > 0.0: return
	if L.player == null or a.global_position.distance_to(L.player.global_position) > V.HEAR - 2.0: return
	convo = {"a": a, "b": b, "cat": ambient_cat(a), "left": randi_range(2, 4), "turn": 0}

func in_convo(n) -> bool:
	return not convo.is_empty() and (convo.a == n or convo.b == n)

func _convo_tick() -> void:
	if convo.is_empty() or not V.free_now(): return
	var a = convo.a; var b = convo.b
	if not is_instance_valid(a) or not is_instance_valid(b) or a.dead or b.dead or a.state != CIV.S.CHAT or convo.left <= 0:
		if is_instance_valid(a): a.talk_cd = randf_range(28.0, 40.0)
		if is_instance_valid(b): b.talk_cd = randf_range(28.0, 40.0)
		convo = {}
		return
	var sp = a if convo.turn % 2 == 0 else b
	sp.talk_cd = 0.0
	if talk(sp, convo.cat) > 0.0:
		convo.turn += 1; convo.left -= 1
		a.st_t = max(a.st_t, 3.0); b.st_t = max(b.st_t, 3.0)
	else:
		convo.left = 0

## --voicetest (box only): walk the player up to residents one after another, fire a shot at 45 s, flip the nearest
## block to LIBERATED at 60 s (status only, no save), so every trigger fires; voice_log lands in shots/pop_stats.json.
var vtest := "--voicetest" in OS.get_cmdline_user_args()
var vt_t := 4.0
var vt_seen: Array = []
var vt_phase := 0
var vt_lib := ""
func _vtest(dt: float) -> void:
	vt_t -= dt
	if vt_t > 0.0 or L.player == null: return
	vt_t = 6.0
	var pp: Vector3 = L.player.global_position
	if vt_phase == 0 and w.play_time > 45.0:
		vt_phase = 1; print("VTEST shot"); on_shot(pp, 40.0); return
	if vt_phase == 1 and w.play_time > 60.0:
		vt_phase = 2
		var best = null
		for n in people:
			if is_instance_valid(n) and n.kind == "resident" and (best == null or n.position.distance_to(pp) < best.position.distance_to(pp)): best = n
		if best and best.block != "":
			print("VTEST liberate ", best.block); w.blocks.status[best.block] = "liberated"; vt_lib = best.block
			vt_seen.clear()
		return
	var tgt = null
	for n in people:
		if not is_instance_valid(n) or n.dead or n.kind != "resident" or vt_seen.has(n): continue
		if vt_lib != "" and n.block != vt_lib and w.play_time < 80.0: continue
		if tgt == null or n.position.distance_to(pp) < tgt.position.distance_to(pp): tgt = n
	if tgt == null: vt_t = 1.0; return
	if tgt.state == CIV.S.CHAT: vt_t = 12.0
	vt_seen.append(tgt)
	var f: Vector3 = tgt.facing()
	L.player.global_position = tgt.global_position + f * 2.6 + Vector3(0, 0.1, 0)
	print("VTEST visit %s %s %s at %s" % [tgt.speaker, tgt.block, tgt.sname(), tgt.global_position])

## --popfocus=resident|afflicted[:STATE] (screenshots): once at 7 s put the player 4.5 m from the nearest such person, facing them
var pfocus := ""
var pfocus_done := false
func _pfocus() -> void:
	if pfocus_done or L.player == null: return
	var want := pfocus.get_slice(":", 0); var wst := pfocus.get_slice(":", 1) if ":" in pfocus else ""
	var pp: Vector3 = L.player.global_position
	var best = null
	for n in people:
		if not is_instance_valid(n) or n.dead or n.kind != want: continue
		if wst != "" and n.sname() != wst: continue
		if wst == "" and n.state == CIV.S.DORMANT: continue
		if best == null or n.position.distance_to(pp) < best.position.distance_to(pp): best = n
	if best == null: return
	pfocus_done = true
	var f: Vector3 = best.facing()
	var at: Vector3 = best.global_position + f * 4.5
	L.player.global_position = Vector3(at.x, best.global_position.y + 0.05, at.z)
	var to: Vector3 = best.global_position - at
	L.player.yaw = atan2(to.x, to.z)
	L.player.reset_physics_interpolation()
	best.hold = false
	print("POPFOCUS %s %s at %s" % [best.speaker if best.kind == "resident" else best.model_name, best.sname(), best.global_position])

func _write_stats() -> void:
	var tally := {}
	var nres := 0; var nafl := 0; var vis := 0
	for n in people:
		if not is_instance_valid(n) or n.dead: continue
		tally[n.kind + ":" + n.sname()] = tally.get(n.kind + ":" + n.sname(), 0) + 1
		if n.kind == "resident": nres += 1
		else: nafl += 1
		if n.actor.visible: vis += 1
		if L.player:
			var dd: float = n.global_position.distance_to(L.player.global_position)
			var bk := "d<20" if dd < 20.0 else ("d<40" if dd < 40.0 else ("d<64" if dd < 64.0 else "d>64"))
			tally[bk] = tally.get(bk, 0) + 1
	var voices := {}
	for n in people:
		if is_instance_valid(n) and n.kind == "resident": voices[n.speaker] = n.voice + ("/F" if n.female else "")
	var o := {"t": snappedf(w.play_time, 0.1), "residents": nres, "afflicted": nafl, "visible": vis, "blocks": spawned.size(),
		"queue": queue.size(), "states": tally, "stats": stats, "attacks": attacks, "voice_played": V.played, "voice_by_cat": V.played_by_cat,
		"voice_missing": V.missing, "voice_log": V.log_lines, "voices": voices}
	var f = FileAccess.open("res://shots/pop_stats.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(o, " ")); f.close()

func on_shot(pos: Vector3, radius: float) -> void:
	for n in people:
		if is_instance_valid(n) and not n.dead and n.global_position.distance_to(pos) < radius * 1.2:
			n.hear_shot(pos)

func shove(from: Vector3, fwd: Vector3) -> bool:
	for n in people:
		if not is_instance_valid(n) or n.dead or n.kind != "afflicted": continue
		var to: Vector3 = n.global_position - from; to.y = 0.0
		if to.length() < 2.0 and fwd.dot(to.normalized()) > 0.4:
			n.take_damage(10.0, to.normalized(), false, L.player, true)
			L.hud.say("SHOVED", 1.0)
			return true
	return false

func on_shove(_n) -> void:
	stats.shoved += 1

func try_help(from: Vector3) -> bool:
	for n in people:
		if is_instance_valid(n) and n.kind == "afflicted" and n.global_position.distance_to(from) < 2.2 and n.help():
			stats.helped += 1
			L.hud.say("HELPED - RECOVERING", 1.6)
			say_t = 0.0; say(n, "afl_help")
			return true
	return false

func on_dead(n) -> void:
	if n.kind == "resident": stats.civ_dead += 1; L.hud.say(LINES.civ_down[0], 2.0)
	else: stats.afl_dead += 1; L.hud.say(LINES.afl_down[0], 2.5)

func help_hint(p: Vector3) -> String:
	for n in people:
		if is_instance_valid(n) and not n.dead and n.kind == "afflicted" and n.state != CIV.S.RECOVERING and n.state != CIV.S.AGGRESSIVE and n.global_position.distance_to(p) < 2.2:
			return "G  HELP"
	return ""
