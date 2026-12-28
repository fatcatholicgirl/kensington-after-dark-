## AF-5: close-quarters indoor raid (--mode=raid). Kensington trap house under the El.
## Street start (c14 night lighting) -> stack up on the front door with Choi + Miller -> breach (charge + flashbang,
## slow-mo) or kick -> clear: narrow hallway, front room, kitchen, back room, stairs, 2nd-floor bedrooms, basement
## stash room (HVT + evidence). Side routes: the open neighbour row home (House B) with a hole knocked through the
## party wall into the kitchen, and the side alley -> back alley -> back door.
## Rooms + portals give the (navmesh-free) AI a route through doors and stairs; rooms also drive visibility
## (props / bulbs / NPCs of rooms that can't be seen are hidden) and bulb light culling (<= 4 omni lights live).
extends Node

const AS = preload("res://scripts/assets.gd")

var L                                  # level
var interior: Node3D
var exterior: Node3D
var rnodes := {}
var fgroups := {}                      # floor shell groups: ground / up / base
var ext_shell: Node3D = null                       # room -> Node3D holding that room's props + bulbs
var bulbs: Array = []                  # [OmniLight3D, room, base_energy]
var street_lights: Array = []
var tv_light: OmniLight3D
var doors: Array = []                  # Dictionary per door
var door_by := {}
var guards: Array = []
const JOB = preload("res://scripts/game/raid_job.gd")
const CLUB = preload("res://scripts/game/club_layout.gd")
var job
var hvt = null
var stash_pos := Vector3(1.0, -2.8, -2.4)
var phase := 0                         # 0 approach, 1 stacked, 2 inside / clearing, 3 complete
var entry := ""
var secured := false
var extracting := false       # still phase 2 so doors, traps and combat remain live on the way out
var wave_index := 0
var wave_timer := 0.0
var countdown_shown := -1
var prior_objective := ""
const RETAKE = preload("res://scripts/game/retake.gd")
const YARD_DEPTH := 2.4
var retake = RETAKE.new()
var firing_window = preload("res://scripts/game/raid_window.gd").new()
const WAVE_COUNT := 3
var counter_total := WAVE_COUNT * RETAKE.WAVE_SIZE
var blocked_time := 0.0
var roof_y := INF
var roof_return := Vector3.INF
const CHARGE_FUSE := 2.25
const INTERIOR_PUSH := 1.1
var breach_stage := 0
var compromised := false
var listen_t := 0.0
var listening_at := ""
var listen_hint := ""
var breach_t := 0.0
var slow_real := 0.0                   # remaining real seconds of slow motion
var slow_scale := 1.0
var crumbs: Array = []
var vis_t := 0.0
var vis_rooms := {}
var nav_mem := {}
var squad_wait := 0.0
var _tv_t := 0.0
var _flash := 0.0
var _log_t := 0.0
var _sq_stuck := [0.0, 0.0]
var _sq_best := [1e9, 1e9]
var _pf := {}
var _pf_last := 0
var _spikes: Array = []
var shadow_spot: SpotLight3D = null
## t91u open-world row-house raids: set by main.enter_raid() (or --raidblock=K-0xx for tests) before build().
## {id, tier, boss: stash|bed2|back, wall, dead: [guard idx], how: BREACH|KICK, world: true when entered from the open world}
static var cfg := {}
var cfg_t := 0.0
var cfg_done_t := -1.0
var cfg_left := false
var gi_of := {}                        # guard node -> index in the 18-slot table (dead guards are remembered)
## t92u: every raid house has its own floor plan (data/raid_layouts.json, built by tools/build_layouts.py).
## LAY is the current house's layout ({} = the original hand-built AF-5 house, used by K-063 and the stand-alone raid).
var LAY := {}
var room_floor := {}
## t98u CO-OP raids: the host runs the guards + squad + phase / doors / breach; the client ("netc") builds the same house,
## gets no AI (guards / Choi / Miller are replicated ghosts), sends its [G] use / [F] kick to the host (net.gd) and mirrors
## the host's phase, doors, objective and breach effects. Both players start in the stack on the front door.
var netc := false
var coop := false
## Block mission type. An empty string identifies a row house.
var mtype := ""
var flush_t := -1.0
var failed := false
var edoor := "front"                   # t109u: the door the stack goes in through (front / back0 / fire)
var flush_safe := false                # stash apartment: stash room cleared before the clock ran out
var traps = null                       # trap house: scripts/game/traps.gd
## t130u SEAMLESS ON-BLOCK RAIDS: main.enter_raid() no longer fade-loads a separate raid scene. The house is built right
## behind the real doorway on the block (inworld): every raid coordinate stays in this file's local house frame (door
## centre at (-1.6, 0, 0), +z out to the street) and XF carries it onto the block. Positions of players / NPCs come in
## through lp() / LP() and go out through G(); the public calls npc.gd / bot.gd / net.gd make take + return world positions.
var inworld := false
var XF := Transform3D.IDENTITY
var XFI := Transform3D.IDENTITY
var fyaw := 0.0
var won := false
var base_env := {}
var cov0 := 0
var pk0 := 0
func G(v: Vector3) -> Vector3: return XF * v
func GD(v: Vector3) -> Vector3: return XF.basis * v
func LP(v: Vector3) -> Vector3: return XFI * v
func LD(v: Vector3) -> Vector3: return XFI.basis * v
func lp(n) -> Vector3: return XFI * ((n as Node3D).global_position)
const MS_GD = preload("res://scripts/game/missions.gd")
const CLIENT_STACK := Vector3(0.2, 0.02, 1.75)

func _say(t: String, d := 3.0) -> void:
	L.hud.say(t, d)
	if coop and not netc and L.net: L.net.say_all(t, d)
static var _LAYS := {}

static func layouts() -> Dictionary:
	if _LAYS.is_empty():
		var f = FileAccess.open(AS.res_or_exe("data/raid_layouts.json"), FileAccess.READ)
		if f:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary: _LAYS = d.get("layouts", {})
		# t108u: block-mission interiors, keyed by mission id
		var f2 = FileAccess.open(AS.res_or_exe("data/mission_layouts.json"), FileAccess.READ)
		if f2:
			var d2 = JSON.parse_string(f2.get_as_text())
			if d2 is Dictionary: _LAYS.merge(d2.get("layouts", {}))
		_LAYS[CLUB.ID] = CLUB.new().layout()
	return _LAYS

## layout version of a house: "orig" for the hand-built house, else "v2-<hash>"; a saved raid whose version differs
## had its dead-guard ids from another floor plan -> they are reset (raids.gd)
static func layout_ver(id: String) -> String:
	var l: Dictionary = layouts().get(id, {})
	if l.is_empty() or l.get("orig", false): return "orig"
	return String(l.get("ver", ""))

func perf_report() -> Dictionary:
	var out := {}
	for k in _pf:
		var a: Array = _pf[k]
		var fr: Array = (a[3] as Array).duplicate()
		fr.sort()
		var p99: float = fr[int(fr.size() * 0.99)] if fr.size() > 0 else 0.0
		var p95: float = fr[int(fr.size() * 0.95)] if fr.size() > 0 else 0.0
		out[k] = {"frames": a[1], "avg_ms": a[0] / max(1, a[1]), "fps_avg": 1000.0 / max(0.01, a[0] / max(1, a[1])), "p95_ms": p95, "p99_ms": p99, "max_ms": a[2]}
	out["spikes_over_50ms"] = _spikes
	return out
var stack_pts := [Vector3(-0.1, 0, 0.75), Vector3(0.6, 0, 0.95)]
var front_door_pos := Vector3(-1.6, 0, 0.0)

# ---------------------------------------------------------------- rooms / portals
# room: [x0, x1, z0, z1, y0, y1]   (floors: basement y<-1.4, ground -1.4..1.5, upstairs >= 1.5)
const GF = [-1.4, 1.5]
var ROOMS := {
	"hall": [-2.5, -0.7, -6.0, 0.0, -1.4, 1.5],
	"front": [-0.7, 3.5, -6.0, 0.0, -1.4, 1.5],
	"kitchen": [-2.5, 3.5, -11.0, -6.0, -1.4, 1.5],
	"back": [-2.5, 3.5, -15.5, -11.0, -1.4, 1.5],
	"houseb": [3.5, 7.6, -8.0, 0.0, -1.4, 1.5],
	"sidealley": [7.5, 9.7, -15.5, 0.0, -1.4, 6.0],
	"backalley": [-2.6, 9.7, -18.0, -15.5, -1.4, 6.0],
	"up_hall": [1.5, 3.5, -15.5, 0.0, 1.5, 6.0],
	"bed1": [-2.5, 1.5, -6.5, 0.0, 1.5, 6.0],
	"bed2": [-2.5, 1.5, -15.5, -6.5, 1.5, 6.0],
	"stash": [-2.5, 3.5, -5.5, 0.0, -4.0, -1.4],
	"base": [-2.5, 3.5, -15.5, -5.5, -4.0, -1.4],
}
# [roomA, roomB, points A->B, door name or ""]
var PORTALS := [
	["street", "hall", [Vector3(-1.6, 0, 1.0), Vector3(-1.6, 0, -0.9)], "front"],
	["hall", "front", [Vector3(-1.6, 0, -1.9), Vector3(0.1, 0, -1.9)], ""],
	["hall", "kitchen", [Vector3(-1.6, 0, -5.2), Vector3(-1.6, 0, -6.8)], ""],
	["front", "kitchen", [Vector3(0.0, 0, -5.2), Vector3(0.0, 0, -6.8)], ""],
	["kitchen", "houseb", [Vector3(2.8, 0, -7.1), Vector3(4.3, 0, -7.1)], ""],
	["street", "houseb", [Vector3(5.4, 0, 1.0), Vector3(5.4, 0, -0.9)], ""],
	["kitchen", "back", [Vector3(0.0, 0, -10.3), Vector3(0.0, 0, -11.8)], "kitchen"],
	["back", "up_hall", [Vector3(1.4, 0, -13.9), Vector3(2.7, 0, -14.9), Vector3(2.7, 3.0, -10.5)], ""],
	["up_hall", "bed1", [Vector3(2.4, 3.0, -2.6), Vector3(0.7, 3.0, -2.6)], "bed1"],
	["up_hall", "bed2", [Vector3(2.4, 3.0, -8.2), Vector3(0.7, 3.0, -8.2)], "bed2"],
	["back", "base", [Vector3(-0.6, 0, -15.0), Vector3(-1.85, 0, -15.0), Vector3(-1.85, -2.8, -10.9)], ""],
	["base", "stash", [Vector3(0.6, -2.8, -6.5), Vector3(0.6, -2.8, -4.5)], "stash"],
	["base", "stash", [Vector3(-1.6, -2.8, -6.5), Vector3(-1.6, -2.8, -4.5)], ""],
	["back", "backalley", [Vector3(0.0, 0, -14.9), Vector3(0.0, 0, -16.2)], "back"],
	["street", "sidealley", [Vector3(8.6, 0, 0.8), Vector3(8.6, 0, -0.6)], ""],
	["sidealley", "backalley", [Vector3(8.6, 0, -14.9), Vector3(8.6, 0, -16.4)], ""],
]
var adj := {}

func room_of(p: Vector3) -> String:
	if on_roof(p): return "street"
	for k in ROOMS:
		var r: Array = ROOMS[k]
		if p.x >= r[0] and p.x <= r[1] and p.z >= r[2] and p.z <= r[3] and p.y >= r[4] and p.y < r[5]:
			return k
	return "street"

const OUTSIDE := ["street", "sidealley", "backalley", "yard", "fire_landing"]

func _room_path(a: String, b: String) -> Array:
	# t109u phase 3: indoors -> indoors stays indoors (stairs, not out the fire escape and round the alley)
	if a != b and not (a in OUTSIDE) and not (b in OUTSIDE):
		var p_in: Array = _room_bfs(a, b, true)
		if p_in.size() > 0: return p_in
	return _room_bfs(a, b, false)

func _room_bfs(a: String, b: String, indoor: bool) -> Array:
	# BFS over rooms; returns [[portal_index, forward?], ...]
	if a == b: return []
	var prev := {a: null}
	var q := [a]
	while q.size() > 0:
		var r = q.pop_front()
		if r == b: break
		for e in adj.get(r, []):
			if indoor and e[0] in OUTSIDE: continue
			if not prev.has(e[0]):
				prev[e[0]] = [r, e[1], e[2]]
				q.append(e[0])
	if not prev.has(b): return []
	var out := []
	var c = b
	while prev[c] != null:
		out.push_front([prev[c][1], prev[c][2]])
		c = prev[c][0]
	return out

func nav_step(who, from: Vector3, to: Vector3) -> Vector3:
	if not inworld: return _nav_step(who, from, to)
	return G(_nav_step(who, LP(from), LP(to)))

# t146u: true when `from` is part-way along the stair flight pts[i] -> pts[i+1] (between their heights, near the
# segment in plan) -- the bot/squad then walks to the far end instead of turning round for the near end it missed
func _on_flight(pts: Array, i: int, from: Vector3) -> bool:
	if i >= pts.size() - 1: return false
	var a: Vector3 = pts[i]; var b: Vector3 = pts[i + 1]
	if abs(a.y - b.y) < 1.0: return false
	var lo: float = min(a.y, b.y) + 0.15; var hi: float = max(a.y, b.y) - 0.15
	if from.y < lo or from.y > hi: return false
	var a2 := Vector2(a.x, a.z); var b2 := Vector2(b.x, b.z); var f2 := Vector2(from.x, from.z)
	var ab := b2 - a2
	var tt: float = clampf((f2 - a2).dot(ab) / max(ab.length_squared(), 0.0001), 0.0, 1.0)
	return f2.distance_to(a2 + ab * tt) < 1.3
func _nav_step(who, from: Vector3, to: Vector3) -> Vector3:
	var ra = room_of(from)
	var rb = room_of(to)
	# t92u: part-way up/down a flight, room_of() flips to the far floor mid-ramp; finish the flight first instead of
	# turning round on the steps (the far room's next doorway is often right above the stair foot)
	var sm = nav_mem.get(who.get_instance_id())
	if sm != null and sm[0] >= 0 and sm[0] < PORTALS.size() and PORTALS[sm[0]][2].size() >= 3 and sm[2] > 0:
		var sp: Array = PORTALS[sm[0]][2].duplicate()
		if not sm[1]: sp.reverse()
		var s0: Vector3 = sp[0]; var s1: Vector3 = sp[sp.size() - 1]
		# t130u: keep on the flight until the landing is actually reached (top step is level with the landing but still
		# inside the stairwell -> heading straight for the next doorway walked back down the steps: BOTOUT loop)
		if (abs(s1.y - from.y) > 0.35 or Vector2(s1.x - from.x, s1.z - from.z).length() > 0.6) and abs(to.y - s1.y) < abs(to.y - s0.y):
			var si: int = sm[2]
			while si < sp.size() - 1 and ((Vector2(sp[si].x - from.x, sp[si].z - from.z).length() < 0.5 and abs(sp[si].y - from.y) < 1.0) or _on_flight(sp, si, from)):
				si += 1
			sm[2] = si
			return sp[si]
	if ra == rb:
		nav_mem.erase(who.get_instance_id())
		return _detour(ra, from, to, -1)
	var path = _room_path(ra, rb)
	if path.is_empty():
		return to
	var pi_: int = path[0][0]
	var fwd: bool = path[0][1]
	# The club has parallel aisles. Stay on the near side of the stage or
	# card table instead of steering across it toward the first doorway.
	if mtype == "players_club":
		var next_room: String = PORTALS[pi_][1 if fwd else 0]
		var nearest := INF
		for edge in adj[ra]:
			if edge[0] != next_room: continue
			var approach: Vector3 = PORTALS[edge[1]][2][0 if edge[2] else -1]
			var dist := from.distance_squared_to(approach)
			if dist < nearest:
				nearest = dist
				pi_ = edge[1]
				fwd = edge[2]
	var pts: Array = PORTALS[pi_][2].duplicate()
	if not fwd: pts.reverse()
	var key = who.get_instance_id()
	var m = nav_mem.get(key, [-1, false, 0])
	if m[0] != pi_ or m[1] != fwd:
		m = [pi_, fwd, 0]
		# already part-way through (e.g. halfway up the stairs)? continue from the nearest point
		var bd = 1e9
		for i in pts.size():
			var q: Vector3 = pts[i]
			var dd = Vector2(q.x - from.x, q.z - from.z).length() + 2.5 * abs(q.y - from.y)
			if dd < bd: bd = dd; m[2] = i
	var idx: int = m[2]
	while idx < pts.size():
		var p: Vector3 = pts[idx]
		if Vector2(p.x - from.x, p.z - from.z).length() < 0.5 and abs(p.y - from.y) < 1.0:
			idx += 1
		elif _on_flight(pts, idx, from):
			idx += 1      # t146u: already on the flight past this end (rail kept us >0.5 m off its centre) -> head for the far end
		else:
			break
	if idx >= pts.size():
		idx = pts.size() - 1
	m[2] = idx
	nav_mem[key] = m
	return _detour(ra, from, pts[idx], pi_)

# ---------------------------------------------------------------- materials / geometry helpers
var M := {}
func _mat(tex: String, tile_m: float, rough := 0.9, col := Color.WHITE) -> StandardMaterial3D:
	var m = L._tile(tex, Vector3.ONE, rough, col)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tile_m
	m.metallic_specular = 0.2
	return m

func box(parent: Node3D, c: Vector3, s: Vector3, mat: Material, collide := true) -> MeshInstance3D:
	# interior shell pieces go into per-floor groups so whole floors can be hidden (no occlusion culling in GLES3)
	if parent == interior and fgroups.size() > 0:
		if not LAY.is_empty():
			parent = fgroups["f%d" % (-1 if c.y < -0.12 else clampi(int(floor((c.y + 0.12) / 3.0)), 0, 2))]
		else:
			parent = fgroups["base"] if c.y < -0.12 else (fgroups["up"] if c.y > 2.88 else fgroups["ground"])
	elif parent == exterior and ext_shell:
		parent = ext_shell
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new(); bm.size = s
	mi.mesh = bm; mi.material_override = mat; mi.position = c
	parent.add_child(mi)
	if collide:
		var sb = StaticBody3D.new()
		var cs = CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = s
		cs.shape = bs; sb.add_child(cs); mi.add_child(sb)
		if mat == M.get("wood") or mat == M.get("trim"): sb.set_meta("surface", "wood")
		if mat == M.get("alu") or mat == M.get("brass") or mat == M.get("metal"): sb.set_meta("surface", "metal")
	return mi

## wall running along X at constant z. holes: [x0, x1, top_y(, bottom_y)]
func wx(par: Node3D, z: float, x0: float, x1: float, y0: float, y1: float, mat: Material, holes := [], th := 0.2, collide := true) -> void:
	var x = x0
	var hs: Array = holes.duplicate()
	var pane = firing_window
	if (z == 0.0 or is_equal_approx(z, 0.13)) and y0 <= pane.SILL and y1 >= pane.TOP and x0 <= pane.x - pane.HALF and x1 >= pane.x + pane.HALF:
		hs.append([pane.x - pane.HALF, pane.x + pane.HALF, pane.TOP, pane.SILL])
	hs.sort_custom(func(a, b): return a[0] < b[0])
	for h in hs:
		if h[0] > x + 0.001: box(par, Vector3((x + h[0]) * 0.5, (y0 + y1) * 0.5, z), Vector3(h[0] - x, y1 - y0, th), mat, collide)
		if h[2] < y1: box(par, Vector3((h[0] + h[1]) * 0.5, (h[2] + y1) * 0.5, z), Vector3(h[1] - h[0], y1 - h[2], th), mat, collide)
		var hb: float = h[3] if h.size() > 3 else y0
		if hb > y0: box(par, Vector3((h[0] + h[1]) * 0.5, (y0 + hb) * 0.5, z), Vector3(h[1] - h[0], hb - y0, th), mat, collide)
		x = h[1]
	if x1 > x + 0.001: box(par, Vector3((x + x1) * 0.5, (y0 + y1) * 0.5, z), Vector3(x1 - x, y1 - y0, th), mat, collide)

## wall running along Z at constant x (z0 > z1 or z0 < z1; holes in z)
func wz(par: Node3D, x: float, z0: float, z1: float, y0: float, y1: float, mat: Material, holes := [], th := 0.2, collide := true) -> void:
	var a = min(z0, z1); var b = max(z0, z1)
	var z = a
	var hs: Array = []
	for h0 in holes:
		var h: Array = (h0 as Array).duplicate()
		var lo = min(h[0], h[1]); var hi = max(h[0], h[1])
		h[0] = lo; h[1] = hi
		hs.append(h)
	hs.sort_custom(func(p, q): return p[0] < q[0])
	for h in hs:
		if h[0] > z + 0.001: box(par, Vector3(x, (y0 + y1) * 0.5, (z + h[0]) * 0.5), Vector3(th, y1 - y0, h[0] - z), mat, collide)
		if h[2] < y1: box(par, Vector3(x, (h[2] + y1) * 0.5, (h[0] + h[1]) * 0.5), Vector3(th, y1 - h[2], h[1] - h[0]), mat, collide)
		var hb: float = h[3] if h.size() > 3 else y0
		if hb > y0: box(par, Vector3(x, (y0 + hb) * 0.5, (h[0] + h[1]) * 0.5), Vector3(th, hb - y0, h[1] - h[0]), mat, collide)
		z = h[1]
	if b > z + 0.001: box(par, Vector3(x, (y0 + y1) * 0.5, (z + b) * 0.5), Vector3(th, y1 - y0, b - z), mat, collide)

## floor slab (top at y) over rect x0..x1, z0..z1 with an optional ceiling skin underneath
func slab(par: Node3D, x0: float, x1: float, z0: float, z1: float, y: float, top: Material, ceil_mat: Material = null, th := 0.15) -> void:
	box(par, Vector3((x0 + x1) * 0.5, y - th * 0.5, (z0 + z1) * 0.5), Vector3(abs(x1 - x0), th, abs(z1 - z0)), top)
	if ceil_mat:
		box(par, Vector3((x0 + x1) * 0.5, y - th - 0.012, (z0 + z1) * 0.5), Vector3(abs(x1 - x0), 0.02, abs(z1 - z0)), ceil_mat, false)

func ramp(par: Node3D, x: float, w: float, za: float, ya: float, zb: float, yb: float) -> void:
	var a = Vector3(x, ya, za); var b = Vector3(x, yb, zb)
	var fz = (b - a).normalized()
	var bx = Vector3.RIGHT
	var by = fz.cross(bx)
	if by.y < 0.0:
		bx = -bx; by = -by
	var sb = StaticBody3D.new()
	var cs = CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(w, 0.2, (b - a).length())
	cs.shape = bs; sb.add_child(cs)
	sb.transform = Transform3D(Basis(bx, by, fz), (a + b) * 0.5 - by * 0.1)
	par.add_child(sb)

func prop(room: String, n: String, p: Vector3, ry: float, collide := true) -> Node3D:
	var a = L.place("indoor/" + n, p, ry, collide)
	a.get_parent().remove_child(a)
	rnodes[room].add_child(a)
	return a

func bulb(room: String, p: Vector3, col := Color(1.0, 0.78, 0.5), e := 1.5, rng := 5.0, mesh := true) -> OmniLight3D:
	if mesh:
		prop(room, "in_bulb", p + Vector3(0, 0.55, 0), 0, false)
	var l = OmniLight3D.new()
	l.position = p; l.light_color = col; l.light_energy = e; l.omni_range = rng; l.omni_attenuation = 1.35
	rnodes[room].add_child(l)
	bulbs.append([l, room, e])
	return l

# ---------------------------------------------------------------- doors
func door(name: String, hinge: Vector3, base_ry: float, glb: String, room: String, swing := 1.0, w := 0.9, start_open := false) -> Dictionary:
	if inworld and name in [rear_entry(), "back1", "fire"]: swing = -1.0
	var piv = Node3D.new()
	piv.position = hinge
	piv.rotation.y = base_ry
	interior.add_child(piv)
	if glb == "front_proc":
		if inworld: _street_leaf(piv, w)
		else: _front_leaf(piv, w)
	else:
		var a = AS.load_glb("assets/env/indoor/%s.glb" % glb)
		a.scale.x = w / 0.9
		piv.add_child(a)
	var sb = StaticBody3D.new()
	var cs = CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(w - 0.02, 2.04, 0.07)
	cs.shape = bs; cs.position = Vector3(w * 0.5, 1.025, 0); sb.add_child(cs)
	sb.set_meta("surface", "wood")
	sb.add_to_group(&"raid_door")
	sb.add_to_group(&"cover_excluded")  # A swinging leaf is never a stable wall.
	piv.add_child(sb)
	var d = {"name": name, "piv": piv, "base": base_ry, "ang": 0.0, "target": 0.0, "speed": 2.4, "open": false, "room": room, "blown": false, "swing": swing, "w": w}
	d.body = sb
	d.ajar = false
	d.destroyed = false
	if start_open:
		d.ang = float(swing) * deg_to_rad(98.0); d.target = d.ang; d.open = true
		piv.rotation.y = base_ry + d.ang
	doors.append(d)
	door_by[name] = d
	return d

## c16: front door leaf built from plain colours, merged into ONE mesh (vertex colours) so it costs 1 draw call
func _pbox(par: Node3D, c: Vector3, sz: Vector3, col: Color, rough := 0.7, metal := 0.0, emit := 0.0, st: SurfaceTool = null) -> void:
	if st != null:
		var bm0 = BoxMesh.new(); bm0.size = sz
		var arr = bm0.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for k in idx:
			st.set_color(col); st.set_normal(ns[k]); st.add_vertex(vs[k] + c)
		return
	var mi = MeshInstance3D.new(); var bm = BoxMesh.new(); bm.size = sz; mi.mesh = bm
	var m = StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = emit
	mi.material_override = m; mi.position = c
	par.add_child(mi)

func _merged(par: Node3D, st: SurfaceTool, pos := Vector3.ZERO) -> void:
	var mi = MeshInstance3D.new(); mi.mesh = st.commit()
	var m = StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.65
	mi.material_override = m; mi.position = pos
	par.add_child(mi)

func _front_leaf(piv: Node3D, w: float) -> void:
	var red := Color(0.36, 0.06, 0.05); var dark := Color(0.22, 0.035, 0.03); var brass := Color(0.85, 0.66, 0.25)
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pbox(piv, Vector3(w * 0.5, 1.025, 0), Vector3(w, 2.05, 0.05), red, 0.6, 0.0, 0.0, st)
	for side in [1.0, -1.0]:
		var z: float = 0.029 * side
		for col in [0.27, 0.73]:
			for r in [[1.62, 0.62], [0.97, 0.36], [0.38, 0.62]]:
				_pbox(piv, Vector3(w * col, r[0], z), Vector3(w * 0.36, r[1], 0.012), dark, 0.8, 0.0, 0.0, st)
				_pbox(piv, Vector3(w * col, r[0], z * 1.12), Vector3(w * 0.28, r[1] * 0.78, 0.006), Color(0.29, 0.05, 0.04), 0.8, 0.0, 0.0, st)
		_pbox(piv, Vector3(w - 0.14, 1.0, 0.055 * side), Vector3(0.08, 0.08, 0.05), brass, 0.3, 0.0, 0.0, st)
		_pbox(piv, Vector3(w - 0.14, 1.2, 0.045 * side), Vector3(0.06, 0.11, 0.04), brass, 0.3, 0.0, 0.0, st)
		_pbox(piv, Vector3(w * 0.5, 1.55, 0.034 * side), Vector3(0.04, 0.04, 0.02), Color(0.9, 0.85, 0.6), 0.3, 0.0, 0.0, st)
		_pbox(piv, Vector3(w * 0.5, 1.82, 0.034 * side), Vector3(0.24, 0.09, 0.02), brass, 0.3, 0.0, 0.0, st)
	_merged(piv, st)

func _front_frame(c: Vector3) -> void:
	var wd := Color(0.2, 0.13, 0.08)
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pbox(exterior, Vector3(-0.58, 1.1, 0), Vector3(0.1, 2.2, 0.28), wd, 0.8, 0.0, 0.0, st)
	_pbox(exterior, Vector3(0.58, 1.1, 0), Vector3(0.1, 2.2, 0.28), wd, 0.8, 0.0, 0.0, st)
	_pbox(exterior, Vector3(0, 2.2, 0), Vector3(1.3, 0.13, 0.28), wd, 0.8, 0.0, 0.0, st)
	_pbox(exterior, Vector3(0, 0.02, 0), Vector3(1.1, 0.04, 0.28), Color(0.45, 0.45, 0.47), 0.4, 0.0, 0.0, st)
	_merged(exterior, st, c)

func door_center(d: Dictionary) -> Vector3:
	return G(_dc(d))

func _dc(d: Dictionary) -> Vector3:
	return (d.piv as Node3D).position + Basis(Vector3.UP, d.base) * Vector3(float(d.w) * 0.5, 0, 0)

# Test the actual swinging leaf before resolving any kills. A blast cannot
# unlock a new floor and break its gate in the same frame.
func exposed_doors(at: Vector3) -> Array:
	var result := []
	var space = L.get_world_3d().direct_space_state
	for d in doors:
		if d.destroyed or d.get("locked", false): continue
		var pivot: Node3D = d.piv
		var local := pivot.to_local(at)
		if local.y < -0.2 or local.y > 2.4: continue
		var nearest := pivot.to_global(Vector3(clampf(local.x, 0.04, d.w - 0.04), clampf(local.y, 0.2, 1.95), 0))
		if at.distance_squared_to(nearest) > 2.6 * 2.6: continue
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at, nearest, 1))
		if hit.is_empty() or hit.collider == d.body: result.append(d)
	return result

func blast_doors(exposed: Array) -> void:
	if netc: return
	for d in exposed:
		if d.destroyed or d.get("locked", false): continue
		if traps and traps.door_rigged(d.name): traps.blow_door(d.name)
		open_door(d, _dc(d), 30.0)
		_destroy_leaf(d)
		if phase < 2 and d.name in ["front", edoor]:
			breach_stage = 2
			_enter("FRAG")

func _destroy_leaf(d: Dictionary) -> void:
	if d.destroyed: return
	d.destroyed = true
	d.blown = true
	d.ajar = false
	d.open = true
	d.body.collision_layer = 0
	d.piv.hide()
	L.fx.splinters(d.piv.global_transform, d.w)

func _peek_door(d: Dictionary) -> void:
	if d.get("locked", false) or d.blown: return
	d.ajar = true
	d.open = false
	d.target = d.swing * deg_to_rad(30.0)
	d.speed = 0.74
	L.audio.play3d("door_creak", door_center(d) + Vector3.UP, -17.0, 0.05)

func weapons_hold() -> bool:
	return not compromised and not extracting and phase < 3

# A short, stationary listen gives one local clue, never a count or marker.
func _listen(d, pl, dt: float) -> String:
	if d == null or d.open or d.get("locked", false) or not pl.crouched or pl.velocity.length_squared() > 0.16:
		listening_at = ""
		return ""
	if listening_at != d.name:
		listening_at = d.name
		listen_t = 0.65
		listen_hint = "LISTENING"
	listen_t -= dt
	if listen_t <= 0.0:
		listen_t = 0.65
		listen_hint = "NO SOUND"
		var center: Vector3 = door_center(d)
		var normal: Vector3 = GD(Basis(Vector3.UP, d.base).z)
		var side: float = normal.dot(pl.global_position - center)
		var crew: Array = L.net.ghost_list() if netc else guards
		for n in crew:
			if n.dead or n.team != "enemy": continue
			var offset: Vector3 = n.global_position - center
			if absf(offset.y) > 1.3 or offset.length_squared() > 3.8 * 3.8 or normal.dot(offset) * side >= 0: continue
			listen_hint = "MOVEMENT"
			break
	return "    /    " + listen_hint

func open_door(d: Dictionary, from: Vector3, speed := 2.6) -> void:
	if d.open or d.get("locked", false): return
	d.erase("pushing")
	d.used = true
	d.ajar = false
	var piv: Node3D = d.piv
	var c = _dc(d)
	# real doors swing one way only (into the room / out to the alley) so an opened door never blocks a hallway
	d.target = float(d.swing) * deg_to_rad(98.0)
	d.speed = speed
	d.open = true
	if mtype == "players_club" and job and not netc: job.opened(d.name)
	if speed < 6.0:
		L.audio.play3d("door_creak", G(c + Vector3(0, 1, 0)), -8.0, 0.1)

func close_door(d: Dictionary) -> void:
	if not d.open or d.blown: return
	d.target = 0.0; d.speed = 2.6; d.open = false
	d.erase("force_at")
	L.audio.play3d("door_creak", G(_dc(d) + Vector3(0, 1, 0)), -10.0, 0.1)

# A guard has to reach the door and stay on it through the warning.
# Checking here also handles guards whose velocity drops to zero at the leaf.
func _finish_push(d: Dictionary) -> void:
	var guard = d.pushing
	if not is_instance_valid(guard) or guard.dead or guard.stun_t > 0.0 or d.open or d.get("locked", false) or lp(guard).distance_squared_to(_dc(d)) > 1.4 * 1.4:
		d.erase("pushing")
		return
	if entry_clock >= d.push_at:
		open_door(d, lp(guard), 2.6)

func _ai_door(n, d: Dictionary) -> void:
	if d.open or d.get("manual", false) or d.get("locked", false): return
	var outside: bool = d.name in ["front", rear_entry(), "back1", "fire"]
	if extracting and outside: return  # handled by force_entry
	if n.team == "squad":
		# The player decides when to expose a new room. Squadmates can
		# still follow through a door that closed behind the player.
		if weapons_hold() or d.ajar or not d.get("used", false): return
		if room_of(lp(n)) == room_of(lp(L.player)): return
		open_door(d, lp(n), 2.6)
		return
	if n.team != "enemy" or n.stun_t > 0.0 or (inworld and not n.raid_npc): return
	if d.ajar and n.state != n.S.COMBAT: return
	if n.entry_goal == Vector3.INF and n.sweep_goal == Vector3.INF and n.state != n.S.COMBAT: return
	if outside:
		open_door(d, lp(n), 3.2)
		return
	if d.has("pushing"): return
	var toward: Vector3 = door_center(d) - n.global_position
	toward.y = 0.0
	if toward.dot(n.velocity) <= 0.0: return
	d.pushing = n
	d.push_at = entry_clock + INTERIOR_PUSH
	L.audio.play3d("door_creak", door_center(d) + Vector3.UP, -5.0)

# Intact doors can buy defenders time. The next attacker at this door can
# finish the push, but a door never flies open after the whole team falls.
func force_entry(d: Dictionary, from: Vector3) -> bool:
	if d.open: return true
	if d.get("locked", false): return false
	if not d.has("force_at") or entry_clock > d.force_at + 0.35:
		d.force_at = entry_clock + 1.3
		var route := "FRONT DOOR" if d.name == "front" else retake.warning(d.name)
		L.audio.play3d("door_kick", door_center(d) + Vector3.UP, -7.0)
		_say("FORCING THE " + route, 1.25)
		return false
	if entry_clock < d.force_at: return false
	kick_door(d, from)
	return d.open

func kick_door(d: Dictionary, from: Vector3) -> void:
	if d.get("locked", false): return
	if breach_stage == 1 and d.name == edoor: return
	L.stealth.alarm()
	if coop and not netc and L.net: L.net.raid_fx("KICK", doors.find(d))
	open_door(d, from, 16.0)
	var c = _dc(d) + Vector3(0, 1.0, 0)
	L.audio.play3d("door_kick", G(c), 2.0, 0.05)
	L.fx.puff(G(c), "dust", GD(Vector3.UP))
	L.notify_noise(G(c), 16.0)
	if traps and traps.door_rigged(d.name) and not netc:
		traps.blow_door(d.name)
	if (d.name == "front" or d.name == edoor) and phase < 2:
		_enter("KICK" if d.name == "front" else ("KICK - FIRE ESCAPE" if d.name == "fire" else "KICK - BACK DOOR"))
		_slowmo(0.9, 0.45)
	if from.distance_to(L.player.global_position) < 6.0: L.player.shake = max(L.player.shake, 0.6)

## client: the host kicked / breached -> same sound, dust, slow-mo and flash here (the door state follows in h_raidst)
func fx_kick(i: int) -> void:
	if i < 0 or i >= doors.size(): return
	var d: Dictionary = doors[i]
	var c = _dc(d) + Vector3(0, 1.0, 0)
	if not d.open: open_door(d, c, 16.0)
	L.audio.play3d("door_kick", G(c), 2.0, 0.05)
	L.fx.puff(G(c), "dust", GD(Vector3.UP))
	if phase < 2 and (d.name == "front" or d.name == edoor): _slowmo(0.9, 0.45)
	if c.distance_to(lp(L.player)) < 6.0: L.player.shake = max(L.player.shake, 0.6)

func fx_trap(i: int) -> void:
	if traps: traps.client_fx(i)

func fx_boom(di := -1) -> void:
	var d = doors[di] if di >= 0 and di < doors.size() else door_by["front"]
	open_door(d, Vector3(-1.6, 0, 3.0), 30.0)
	d.blown = true
	var inward := Vector3.FORWARD if d.name == "front" else Vector3.BACK
	var c := _dc(d) + Vector3.UP * 1.2 + inward * 0.3
	L.audio.play3d("breach_boom", G(c), 4.0, 0.02)
	L.audio.play3d("flashbang", G(c + inward * 1.8), 2.0, 0.02)
	for i in 4:
		L.fx.puff(G(c + Vector3(randf_range(-0.4, 0.4), randf_range(-0.6, 0.6), 0)), "dust", GD(Vector3(0, 0.3, 1)))
	L.fx.flash_light(G(c + inward * 1.6), 9.0)
	_flash = 0.55
	L.player.shake = 1.0
	_slowmo(1.5, 0.3)

## client -> host: pack / apply the shared raid state (5 Hz)
func pack_state() -> Dictionary:
	var ds := PackedByteArray()
	for d in doors:
		ds.append(int(d.open) | (int(d.blown) << 1) | (int(d.ajar) << 2) | (int(d.destroyed) << 3) | (int(d.has("pushing")) << 4))
	return {"job": job.snapshot() if job else [], "ph": phase, "bs": breach_stage, "loud": compromised, "sec": secured, "extract": extracting, "d": ds, "obj": L.hud.objective, "left": hostiles_left(),
		"hvt": hvt != null and hvt.dead, "entry": entry, "tr": traps.mask() if traps else 0, "window": firing_window.opened,
		"charge": breach_t if breach_stage == 1 else 0.0}

var remote_left := -1
func apply_state(st: Dictionary) -> void:
	var ph: int = int(st.get("ph", phase))
	if ph >= 2 and phase < 2: entry_clock = 0.0
	phase = ph
	if job: job.apply(st.get("job", []))
	breach_stage = int(st.get("bs", breach_stage))
	if breach_stage == 1: breach_t = float(st.get("charge", 0.0))
	compromised = st.get("loud", false)
	secured = bool(st.get("sec", secured))
	extracting = bool(st.get("extract", false))
	if st.get("window", false): firing_window.open(self)
	entry = String(st.get("entry", entry))
	remote_left = int(st.get("left", -1))
	if traps: traps.apply_mask(int(st.get("tr", 0)))
	if String(st.get("obj", "")) != "": L.hud.objective = String(st.obj)
	var ds: PackedByteArray = st.get("d", PackedByteArray())
	for i in mini(ds.size(), doors.size()):
		var d: Dictionary = doors[i]
		var warning := bool(ds[i] & 16)
		if warning and not d.get("heard_push", false):
			L.audio.play3d("door_creak", door_center(d) + Vector3.UP, -5.0)
		d.heard_push = warning
		if ds[i] & 8:
			_destroy_leaf(d)
			continue
		if ds[i] & 4:
			if not d.ajar: _peek_door(d)
			continue
		var o: bool = ds[i] & 1 != 0
		if ds[i] & 2 != 0: d.blown = true
		if o and not d.open: open_door(d, _dc(d), 6.0 if d.blown else 3.2)
		elif not o and d.open: close_door(d)

func near_door(p: Vector3, maxd := 1.7):
	return _nd(LP(p), maxd)

func _nd(p: Vector3, maxd := 1.7):
	var best = null; var bd = maxd
	for d in doors:
		if d.blown: continue
		var c = _dc(d)
		if abs(c.y - p.y) > 1.2: continue
		var dd = Vector2(c.x - p.x, c.z - p.z).length()
		if dd < bd: bd = dd; best = d
	return best

## player melee on a closed door = kick it open (called from player._melee_hit)
func try_kick(p: Vector3, fwd: Vector3) -> bool:
	var pw := p
	p = LP(p); var fw := fwd
	fwd = LD(fwd)
	var d = _nd(p, 1.8)
	if d == null or d.open or d.get("locked", false): return false
	var to = _dc(d) - p; to.y = 0
	if to.length() > 0.3 and fwd.dot(to.normalized()) < 0.2: return false
	if netc:
		L.net.raid_input("KICK", pw, fw)
		return true
	kick_door(d, pw)
	return true

## [G] use: breach the front door (charge + flashbang) / open-close a door / secure the stash
func use(p: Vector3, peek := false) -> void:
	if phase >= 3: return
	if netc:
		L.net.raid_input("PEEK" if peek else "USE", p, Vector3.ZERO)
		return
	p = LP(p)
	if traps and traps.use_at(p): return
	if job and job.use(p): return
	if not job and p.distance_to(stash_pos) < 2.0 and room_of(p) == room_of(stash_pos) and not secured and phase >= 2:
		if _room_alive(room_of(stash_pos)) > 0:
			_say("CLEAR THE ROOM FIRST", 1.6)
			return
		secured = true
		L.audio.play("ui", 0)
		flush_t = -1.0
		if mtype == "bodega": _say("REGISTER CASH SECURED" if (hvt and not hvt.dead) == false else "CASH SECURED - STORE BOSS STILL ACTIVE", 2.5)
		elif mtype == "chop_shop": _say("VIN BOOK BAGGED - THAT'S HALF THE STOLEN CARS IN THE CITY" if (hvt and not hvt.dead) == false else "VIN BOOK BAGGED - SHOP BOSS STILL ACTIVE", 2.5)
		elif mtype == "stash_apt": _say("STASH BAGGED BEFORE THE FLUSH - JAWN'S EVIDENCE NOW" if (hvt and not hvt.dead) == false else "STASH BAGGED - CREW BOSS STILL ACTIVE", 2.5)
		else: _say("EVIDENCE SECURED" if (hvt and not hvt.dead) == false else "STASH SECURED - HVT STILL ACTIVE", 2.5)
		_check_done()
		return
	var d = _nd(p, 1.7)
	if d == null or d.get("locked", false): return
	if breach_stage == 1 and d.name == edoor: return
	if traps and not d.open and traps.door_rigged(d.name):
		traps.blow_door(d.name); return
	if d.ajar:
		open_door(d, p, 1.65)
		if phase < 2 and d.name == edoor: _enter("QUIET")
		return
	if peek and not d.open and not d.get("manual", false):
		if phase < 2 and d.name == edoor: cfg.fired = true
		_peek_door(d)
		return
	if d.name == edoor and not d.open and phase < 2 and breach_stage == 0:
		breach_stage = 1; breach_t = 0.0
		L.audio.play("mag_in", -2)
		_say("CHARGE SET   /   STAND CLEAR", CHARGE_FUSE)
		return
	if d.open: close_door(d)
	else:
		open_door(d, p)
		L.notify_noise(door_center(d), 3.5)

## t109u: where the bang goes off / which way is "into the house" for the entry door
func _edoor_frame() -> Array:
	var d: Dictionary = door_by.get(edoor, door_by["front"])
	if edoor == "front" or not door_by.has(edoor): return [Vector3(-1.6, 0, 0), Vector3(0, 0, -1)]
	var c: Vector3 = _dc(d)
	return [Vector3(c.x, c.y, c.z), Vector3(0, 0, 1)]        # back door / fire-escape door: the house is +z of the back wall

func _breach_boom() -> void:
	if coop and L.net: L.net.raid_fx("BOOM", doors.find(door_by.get(edoor, door_by["front"])))
	var d = door_by.get(edoor, door_by["front"])
	var ef: Array = _edoor_frame()
	var dc: Vector3 = ef[0]; var inn: Vector3 = ef[1]
	open_door(d, dc - inn * 3.0, 30.0)
	d.blown = true
	var c = dc + Vector3(0, 1.2, 0) + inn * 0.3
	L.audio.play3d("breach_boom", G(c), 4.0, 0.02)
	L.audio.play3d("flashbang", G(c + inn * 1.5), 2.0, 0.02)
	for i in 4:
		L.fx.puff(G(c + Vector3(randf_range(-0.4, 0.4), randf_range(-0.6, 0.6), 0)), "dust", GD(Vector3(0, 0.3, 1)))
	L.fx.flash_light(G(c + inn * 1.3), 9.0)
	_flash = 0.55
	L.player.shake = 1.0 if lp(L.player).distance_to(c) < 8.0 else 0.3
	# flashbang: stun everyone with a line of sight to the bang inside ~7.5 m; everyone in the house hears it
	var bang = dc + Vector3(0, 1.2, 0) + inn * 1.8
	var space = L.get_world_3d().direct_space_state
	for n in guards:
		if n.dead: continue
		var hp: Vector3 = lp(n) + Vector3(0, 1.4, 0)
		var dd = hp.distance_to(bang)
		var q = PhysicsRayQueryParameters3D.create(G(bang), G(hp), 1)
		if dd < 7.5 and space.intersect_ray(q).is_empty():
			n.stun_t = 2.8 - dd * 0.12
	L.notify_noise(G(bang), 22.0)
	_enter("BREACH")
	_slowmo(1.5, 0.3)

func _slowmo(real_s: float, sc: float) -> void:
	slow_real = real_s
	slow_scale = sc
	Engine.time_scale = sc

func _enter(how: String) -> void:
	if phase >= 2: return
	phase = 2
	entry_clock = 0.0
	entry = how
	if how != "QUIET": L.stealth.alarm()
	squad_wait = 0.9 if how != "" else 0.0
	if mtype == "stash_apt":
		flush_t = float(cfg.get("timer", 90.0))
		L.hud.objective = _flush_obj()
		_say("THEY'RE FLUSHING IT - MOVE", 1.6)
	elif mtype == "chop_shop":
		L.hud.objective = "Clear the bay. Drop the shop boss (%s), grab the VIN book (%s)." % [_where(LAY.hvt_room), _where(LAY.stash_room)]
	elif mtype == "trap_house":
		L.hud.objective = "Check every doorway. Cut the wires [G], clear the house, take the stash (%s)." % _where(LAY.stash_room)
	elif mtype == "bodega":
		L.hud.objective = "Clear the store. Drop the boss (%s), take the register cash (%s)." % [_where(LAY.hvt_room), _where(LAY.stash_room)]
	elif job:
		L.hud.objective = job.label()
	elif not LAY.is_empty():
		L.hud.objective = "Clear the house. Find the stash (%s) + HVT (%s)." % [_where(LAY.stash_room), _where(LAY.hvt_room)]
	else:
		L.hud.objective = "Clear the house. Find the stash (basement) + HVT (%s)." % {"bed2": "upstairs", "back": "back room"}.get(String(cfg.get("boss", "stash")), "basement")
	if how == "BREACH" and mtype == "stash_apt": pass
	elif how == "BREACH": _say("BREACH BREACH BREACH", 1.6)
	elif how == "KICK": _say("LOUD ENTRY   /   WATCH THE ANGLES", 1.4)
	elif how == "QUIET" and weapons_hold(): _say("QUIET ENTRY   /   SQUAD HOLDING FIRE", 1.8)

# ---------------------------------------------------------------- squad
func squad_slot(n) -> Vector3:
	var pl = L.player
	if phase < 2 and lp(pl).distance_to(front_door_pos) < 6.0:
		return stack_pts[0 if n.model_name.contains("choi") else 1]
	if squad_wait > 0.0:
		return stack_pts[0 if n.model_name.contains("choi") else 1]
	var back = 1.9 if n.model_name.contains("choi") else 3.4
	# walk back along the breadcrumb trail
	var acc = 0.0
	var prev: Vector3 = lp(pl)
	if on_roof(prev): prev = roof_return if roof_return != Vector3.INF else stash_pos
	for i in range(crumbs.size() - 1, -1, -1):
		var c: Vector3 = crumbs[i]
		acc += c.distance_to(prev)
		prev = c
		if acc >= back:
			return c
	return crumbs[0] if crumbs.size() > 0 else prev

var entry_clock := 0.0
## c16: what a squadmate should do right now: {pos, face?, hold?, fixed?}
## stack on the right of the door -> after the breach Choi takes the LEFT sector (hall wall), Miller goes right through the arch
## into the front room -> both release and follow the breadcrumb trail once the player has pushed past the sectors
func squad_task(n) -> Dictionary:
	var t := _squad_task(n)
	if not inworld: return t
	t["pos"] = G(t.pos)
	if t.has("face"): t["face"] = float(t.face) + fyaw
	return t

func _squad_task(n) -> Dictionary:
	var pl = L.player
	var choi: bool = n.model_name.contains("choi")
	var sp: Vector3 = lp(pl)
	if phase < 2 and sp.distance_to(front_door_pos) < 6.0:
		return {"pos": stack_pts[0 if choi else 1], "face": PI, "hold": true}
	var srooms: Array = ["hall", "front", "street"]
	var cpos := Vector3(-2.15, 0, -1.4); var mpos := Vector3(0.9, 0, -1.0)
	if not LAY.is_empty():
		srooms = (LAY.sectors.rooms as Array) + ["street"]
		cpos = _v(LAY.sectors.choi); mpos = _v(LAY.sectors.miller)
	if phase >= 2 and not weapons_hold() and sp.y > -1.0 and sp.y < 1.5 and sp.z > -3.4 and entry_clock < 14.0 and room_of(sp) in srooms:
		# sector hold: cover angles the player isn't looking down
		if squad_wait > 0.0:
			return {"pos": stack_pts[0 if choi else 1], "face": PI, "fixed": true}
		if choi:
			return {"pos": cpos, "face": PI, "fixed": true}
		return {"pos": mpos, "face": PI * 0.75, "fixed": true}
	var slot: Vector3 = squad_slot(n)
	var out := {"pos": slot}
	if pl.velocity.length() < 0.4 and entry_clock > 3.0:
		# player stopped: watch the angles he isn't (left / right of his view)
		var fwd = LD(-L.cam.global_transform.basis.z); fwd.y = 0
		if fwd.length() > 0.1:
			var yaw = atan2(fwd.x, fwd.z)
			out["face"] = yaw + (0.9 if choi else -0.9)
	return out

## push a slot out of the swing / threshold of any door so squadmates never plug a doorway
func clear_of_doors(p: Vector3, r: float) -> Vector3:
	if not inworld: return _cod(p, r)
	return G(_cod(LP(p), r))

func _cod(p: Vector3, r: float) -> Vector3:
	for d in doors:
		var c: Vector3 = _dc(d)
		if abs(c.y - p.y) > 1.2: continue
		var v = Vector2(p.x - c.x, p.z - c.z)
		if v.length() < r:
			var k = v.normalized() if v.length() > 0.05 else Vector2(0, 1)
			p = Vector3(c.x + k.x * r, p.y, c.z + k.y * r)
	return p

## side routes for flankers: House B guard comes through the party-wall hole into the kitchen, alley men through the back door
func flank_goal(n, tp: Vector3):
	if not LAY.is_empty() or inworld: return null     # layout / on-block houses: flankers just route through the room graph
	var rn = room_of(lp(n))
	var rt = room_of(tp)
	if rt in ["hall", "front"] and rn in ["houseb", "street", "sidealley"]:
		return Vector3(2.8, 0, -7.0)
	if rn in ["backalley", "sidealley", "street"] and rt in ["hall", "front", "kitchen", "back"]:
		return Vector3(0.0, 0, -12.3) if rn != "street" else Vector3(-1.6, 0, -1.2)
	return null

func _update_crumbs() -> void:
	var p: Vector3 = lp(L.player)
	if on_roof(p): return
	if L.player.is_on_floor() or abs(L.player.velocity.y) < 2.0:
		if crumbs.is_empty() or (crumbs[-1] as Vector3).distance_to(p) > 0.5:
			crumbs.append(p)
			if crumbs.size() > 40: crumbs.pop_front()

# ---------------------------------------------------------------- build
func build(lv) -> void:
	L = lv
	Engine.time_scale = 1.0
	coop = bool(cfg.get("coop", false))
	netc = coop and L.net != null and L.net.is_client()
	if not cfg.is_empty():
		var lay0: Dictionary = layouts().get(String(cfg.get("lay_id", cfg.get("id", ""))), {})
		mtype = String(cfg.get("mtype", ""))
		if not lay0.is_empty() and not lay0.get("orig", false): _load_lay(lay0)
		edoor = {"back": rear_entry(), "back1": "back1", "fire": "fire"}.get(String(cfg.get("entry_door", "front")), "front")
	inworld = bool(cfg.get("inworld", false)) and L.world != null
	if inworld:
		var xa: Array = cfg.get("xf", [0, 0, 0, 0])
		fyaw = float(xa[3])
		XF = Transform3D(Basis(Vector3.UP, fyaw), Vector3(float(xa[0]), float(xa[1]), float(xa[2])))
		XFI = XF.affine_inverse()
		_inworld_rooms()
		prior_objective = L.hud.objective
		cov0 = L.cover_list.size(); pk0 = L.pickups.size()
		L.mission_time = 0.0
	for k in ROOMS: adj[k] = []
	adj["street"] = []
	for i in PORTALS.size():
		var pr: Array = PORTALS[i]
		adj[pr[0]].append([pr[1], i, true])
		adj[pr[1]].append([pr[0], i, false])
	if inworld:
		# same sky / fog / rain as the block outside: only the indoor blend (tick) moves, from the world's own values
		base_env = {"fog": L.env.fog_density, "amb_c": L.env.ambient_light_color, "amb_e": L.env.ambient_light_energy}
	else:
		L._environment(true)
		# c16 BRIGHTNESS (raid): still a dark night sky, but street + rooms read much better
		L.env.tonemap_exposure = 1.3
		L.env.adjustment_brightness = 1.08
		L.env.fog_light_color = Color(0.26, 0.23, 0.33)
	interior = Node3D.new(); interior.name = "interior"; L.add_child(interior)
	exterior = Node3D.new(); exterior.name = "exterior"; L.add_child(exterior)
	interior.transform = XF; exterior.transform = XF
	for k in (["ground", "up", "base"] if LAY.is_empty() else ["f-1", "f0", "f1", "f2"]):
		var g = Node3D.new(); g.name = "floor_" + k
		interior.add_child(g)
		fgroups[k] = g
	ext_shell = Node3D.new(); ext_shell.name = "ext_shell"; exterior.add_child(ext_shell)
	for k in ROOMS.keys() + ["street"]:
		var n = Node3D.new(); n.name = "r_" + k
		(exterior if k in OUTSIDE else interior).add_child(n)
		rnodes[k] = n
	M = {
		"wp_green": _mat("indoor/tile_in_wallpaper_green", 1.5),
		"wp_rose": _mat("indoor/tile_in_wallpaper_rose", 1.5),
		"wp_cream": _mat("indoor/tile_in_wallpaper_cream", 1.5),
		"wood": _mat("indoor/tile_in_floor_wood", 2.0, 0.75),
		"lino": _mat("indoor/tile_in_floor_lino", 1.6, 0.7),
		"ceil": _mat("indoor/tile_in_ceiling", 2.6),
		"carpet": _mat("indoor/tile_in_carpet", 2.0),
		"plaster": _mat("indoor/tile_in_plaster", 2.4),
		"base": _mat("indoor/tile_in_basement", 2.8),
		"basefloor": _mat("tile_ug_concrete", 2.5, 0.85, Color(0.7, 0.7, 0.7)),
		"brick": _mat("tile_rh_brick", 2.2, 0.85, Color(0.9, 0.85, 0.85)),
		"asphalt": _mat("tile_rh_asphalt", 3.0, 0.62, Color(0.42, 0.42, 0.46)),
		"walk": _mat("tile_rh_sidewalk", 2.0, 0.78, Color(0.62, 0.62, 0.64)),
		"concrete": _mat("tile_rh_concrete", 2.5, 0.85, Color(0.55, 0.55, 0.57)),
	}
	if not LAY.is_empty():
		M["ply"] = _mat("indoor/tile_in_floor_wood", 1.2, 0.85, Color(0.66, 0.52, 0.36))
		M["rail"] = _mat("indoor/tile_in_floor_wood", 1.0, 0.8, Color(0.6, 0.5, 0.45))
		M["sandbag"] = _mat("tile_ug_concrete", 0.8, 0.95, Color(0.62, 0.55, 0.4))
		M["metal"] = _flat(Color(0.16, 0.16, 0.18), 0.5)
		M["roof"] = _flat(Color(0.1, 0.1, 0.11), 0.95)
	if not cfg.is_empty():
		# cheap per-house variation: rotate the three wallpapers
		var wp := [M.wp_green, M.wp_rose, M.wp_cream]
		var k := {"wp_green": 0, "wp_rose": 1, "wp_cream": 2}.get(String(cfg.get("wall", "wp_green")), 0)
		M.wp_green = wp[k % 3]; M.wp_rose = wp[(k + 1) % 3]; M.wp_cream = wp[(k + 2) % 3]
	if not inworld: _build_street()
	firing_window.choose(self)
	if LAY.is_empty():
		_build_house()
		if not inworld:
			_build_houseb()
			_build_alleys()
		else: _lock_dead_doors()
	else:
		if mtype == "players_club": CLUB.materials(self)
		_build_lay()
		if mtype == "players_club": CLUB.dress(self)
		if mtype != "":       # t108u: match the outdoor mission marker
			var dn := Node3D.new(); dn.name = "mis_deco"; exterior.add_child(dn); dn.position = Vector3(-1.6, 0, FACE_Z if inworld else 0.02)     # t160u: on the redrawn facade, like on the street
			preload("res://scripts/game/missions.gd").build_door(dn, mtype, preload("res://scripts/game/missions.gd").make_mats(), false, 0.0, false)
			if dn.has_node("ApartmentBoards") and firing_window.x < 2.0:
				firing_window.boards.append(dn.get_node("ApartmentBoards"))
	firing_window.install(self)
	if inworld and ROOMS.has("yard"): _build_yard()
	if tv_light: L.audio.television(tv_light)
	_build_roof()
	if not door_by.has(edoor): edoor = "front"
	if mtype == "trap_house":
		traps = preload("res://scripts/game/traps.gd").new()
		traps.setup(self, cfg.get("traps", {}), String(cfg.get("id", "")))
	_spawn()
	if inworld and not netc and L.stealth.warned(door_center(door_by.front)): warn_entry()
	if mtype == "players_club":
		job = preload("res://scripts/game/players_club.gd").new()
		job.setup(self)
	elif mtype in JOB.KINDS:
		job = JOB.new()
		job.setup(self)
	var mc := {}
	for n in guards: mc[n.model_name] = int(mc.get(n.model_name, 0)) + 1
	print("RAIDMODELS %s %s" % [cfg.get("id", "?"), str(mc)])
	# interior meshes on render layer 2: the moon + street sodium lights (cull mask 1) don't leak through roofs
	for mi in interior.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).layers = 2
	# the front door is seen from the street too: render on layers 1+2 so the moon, sodium lamps and porch light hit it
	for mi in (door_by["front"].piv as Node3D).find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).layers = 3
	_prewarm()
	print("RAIDCOVER objects=%d spots=%d" % [cover_objs, L.cover_list.size()])
	if L.main and L.main.args.has("covdump"):
		var spots := []
		for c in L.cover_list: spots.append([snappedf(c.p.x, 0.01), snappedf(c.p.y, 0.01), snappedf(c.p.z, 0.01), c.low])
		var boxes := []
		for b in L.cover_boxes: boxes.append([snappedf(b[0].x, 0.01), snappedf(b[0].y, 0.01), snappedf(b[0].z, 0.01), snappedf(b[1].x, 0.01), snappedf(b[1].y, 0.01), snappedf(b[1].z, 0.01), b[2]])
		var f = FileAccess.open(ProjectSettings.globalize_path("res://shots/cover_dump.json"), FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"spots": spots, "boxes": boxes, "objects": cover_objs}))
			f.close()
	if not inworld:
		_say("RAID 02 - THE ROW HOUSE ON E. HAGERT ST", 4.0)
		L.hud.objective = "Stack up on the front door with Choi and Miller."
		L.phase = 1
	if not cfg.is_empty():
		if mtype != "":
			_say("%s  %s  T%d  -  %s" % [mission_title(), cfg.id, int(cfg.tier), String(cfg.get("street", "")).to_upper()], 3.0)
		else:
			_say("HONG SHING ROW HOUSE  %s  T%d%s" % [cfg.id, int(cfg.tier), ("  -  " + String(LAY.name).to_upper()) if not LAY.is_empty() else ""], 3.0)
		if inworld:
			# Front entry stays seamless. Only an explicit alternate selection
			# stages the squad around the back, in the same open-world scene.
			if edoor != "front":
				_alt_stack(L.player)
				for i in L.squad.size():
					L.squad[i].global_position = G(stack_pts[i])
					L.squad[i].velocity = Vector3.ZERO
					L.squad[i].reset_physics_interpolation()
			phase = 1
			L.hud.objective = "Lookouts warned the house. Watch the entry." if compromised else "[G] breach charge + bang    [F] kick the door"
			if coop: L.hud.objective = "Two-man stack. Either of you: [G] breach + bang   [F] kick"
		elif cfg.get("world", false):
			# entered from the open world: already stacked on the door, the breach the player chose goes off right away
			var pl = L.player
			pl.global_position = Vector3(-0.75, 0.02, 1.15)
			pl.yaw = -0.32; pl.snap_face()     # looking at the door, right of the frame
			if netc:
				pl.global_position = CLIENT_STACK
				pl.yaw = -0.2; pl.snap_face()
			if edoor != "front": _alt_stack(pl)
			pl.reset_physics_interpolation()
			for i in L.squad.size():
				L.squad[i].global_position = stack_pts[0 if L.squad[i].model_name.contains("choi") else 1] + Vector3(0, 0.02, 0)
				L.squad[i].reset_physics_interpolation()
			phase = 1
			L.hud.objective = "[G] breach charge + bang    [F] kick the door"
			if coop: L.hud.objective = "Two-man stack. Either of you: [G] breach + bang   [F] kick"

## On the block, replace the standalone scene's alleys with a small enclosed
## yard and a fire escape landing confined to this house’s width.
func _inworld_rooms() -> void:
	var drop := ["houseb", "sidealley", "backalley"]
	if not LAY.is_empty():
		for k in ROOMS.keys():
			if k != "street" and not room_floor.has(k): drop.append(k)
	for k in drop: ROOMS.erase(k)
	var keep: Array = []
	for pr in PORTALS:
		if pr[1] == "backalley" and pr[3] in [rear_entry(), "back1", "fire"]:
			var z := -float(LAY.get("D", 15.5))
			var upper: bool = pr[3] == "fire"
			var outside := "fire_landing" if upper else "yard"
			ROOMS[outside] = [float(LAY.get("X0", -2.5)), float(LAY.get("X1", 3.5)), z - YARD_DEPTH, z, 1.5 if upper else -1.4, 5.5 if upper else 1.5]
			# Only the first two points cross the threshold. The standalone
			# staircase can extend several metres into the adjacent house.
			keep.append([pr[0], outside, pr[2].slice(0, 2), pr[3]])
		if String(pr[0]) in drop or String(pr[1]) in drop: continue
		keep.append(pr)
	PORTALS = keep
	var br: Array = []
	for w in BOT_ROUTE:
		if room_of((w[0] as Vector3) + Vector3(0, 0.1, 0)) != "street" or (w[0] as Vector3).z > 0.3: br.append(w)
	BOT_ROUTE = br

func rear_entry() -> String:
	return "back" if LAY.is_empty() else "back0"

func _build_yard() -> void:
	var yard: Node3D = rnodes.yard
	var r: Array = ROOMS.yard
	var x: float = (r[0] + r[1]) * 0.5
	var z: float = (r[2] + r[3]) * 0.5
	var w: float = r[1] - r[0]
	box(yard, Vector3(x, -0.1, z), Vector3(w + 0.28, 0.2, YARD_DEPTH + 0.26), M.concrete)
	for side in [r[0], r[1]]:
		box(yard, Vector3(side, 1.65, z), Vector3(0.2, 3.3, YARD_DEPTH), M.brick)
	box(yard, Vector3(x, 1.65, r[2]), Vector3(w, 3.3, 0.2), M.brick)
	# Metal service gate opposite the door. The yard is not a second extraction.
	var gate_x := clampf(_dc(door_by[rear_entry()]).x, r[0] + 1.0, r[1] - 1.0)
	for side in [-1, 1]:
		_pbox(yard, Vector3(gate_x + side * 0.45, 1.15, r[2] + 0.12), Vector3(0.88, 2.3, 0.045), Color(0.14, 0.18, 0.21))
		_pbox(yard, Vector3(gate_x + side * 0.09, 1.15, r[2] + 0.18), Vector3(0.04, 0.35, 0.07), Color(0.4, 0.42, 0.4))
	bulb("yard", Vector3(gate_x, 2.7, r[2] + 0.55), Color(1.0, 0.78, 0.48), 1.25, 4.0, false)

	if not ROOMS.has("fire_landing"): return
	var landing: Node3D = rnodes.fire_landing
	# Steel fire escape with the ladder on the end away from the door.
	box(landing, Vector3(x, 2.92, z), Vector3(w, 0.16, YARD_DEPTH), M.metal)
	for side in [r[0], r[1]]:
		box(landing, Vector3(side, 3.52, z), Vector3(0.11, 1.05, YARD_DEPTH), M.metal)
	box(landing, Vector3(x, 3.52, r[2]), Vector3(w, 1.05, 0.11), M.metal)
	ladder = Vector3(r[1] - 0.74 if _dc(door_by.fire).x < x else r[0] + 0.74, 0, r[2] + 0.76)
	for side in [-1, 1]:
		_pbox(yard, ladder + Vector3(0.28 * side, 1.5, -0.51), Vector3(0.055, 3.0, 0.06), Color(0.95, 0.65, 0.1))
	for i in 9:
		_pbox(yard, ladder + Vector3(0, (i+1)*0.3, -0.51), Vector3(0.56, 0.04, 0.06), Color(0.95, 0.65, 0.1))
	bulb("fire_landing", Vector3(ladder.x, 3.9, ladder.z), Color(1.0, 0.78, 0.48), 1.1, 3.5, false)

var ladder := Vector3.INF

func _at_ladder(p: Vector3) -> bool:
	return ladder != Vector3.INF and room_of(p) in ["yard", "fire_landing"] and Vector2(p.x - ladder.x, p.z - ladder.z).length() < 1.0

func _use_ladder() -> void:
	var up := room_of(lp(L.player)) == "yard"
	var dest := ladder + Vector3.UP * (3.0 if up else 0.0)
	L.player.climb_to([G(dest), G(dest + Vector3.BACK * 0.75)], fyaw + PI, 0.0)

## t109u: stacked on the back door (alley) or up on the fire-escape landing instead of the front stoop
func _alt_stack(pl) -> void:
	var c: Vector3 = _dc(door_by[edoor])
	var pts: Array = []
	for pr in PORTALS:
		if String(pr[3]) == edoor: pts = pr[2]
	var me: Vector3; var mate: Vector3; var sq: Array
	if inworld:
		var side := 1.0 if c.x < (ROOMS.yard[0] + ROOMS.yard[1]) * 0.5 else -1.0
		me = c + Vector3(0, 0.04, -1.37)
		mate = me + Vector3(side * 0.82, 0, 0)
		sq = [me + Vector3(1.64 * side, 0, 0), me + Vector3(2.46 * side, 0, 0)]
	elif edoor == "fire" and pts.size() >= 4:
		var land: Vector3 = pts[1]; var top: Vector3 = pts[2]; var foot: Vector3 = pts[3]
		me = Vector3(land.x, land.y + 0.03, land.z - 0.05)
		mate = top.lerp(foot, 0.18) + Vector3(0, 0.25, 0)
		sq = [top.lerp(foot, 0.38) + Vector3(0, 0.15, 0), top.lerp(foot, 0.55) + Vector3(0, 0.1, 0)]
	else:
		me = c + Vector3(0.6, 0.02, -1.0)
		mate = c + Vector3(-0.6, 0.02, -1.1)
		sq = [c + Vector3(-0.7, 0.02, -1.6), c + Vector3(1.3, 0.02, -1.7)]
	var p0: Vector3 = mate if netc else me
	pl.global_position = G(p0)
	pl.velocity = Vector3.ZERO
	pl.acc_s = Vector3.ZERO
	pl.piv_s = Vector3.ZERO
	var d := GD(c - p0)
	pl.yaw = atan2(-d.x, -d.z)
	pl.pitch = 0.0
	pl.snap_face()
	pl.reset_physics_interpolation()
	stack_pts = [sq[0], sq[1]]
	front_door_pos = c
	if inworld: crumbs = [p0]
	# t109u: stack + breach on the side door, step through it, then the normal room-by-room clear (nav_step re-routes from there)
	var rest: Array = BOT_ROUTE.slice(2) if BOT_ROUTE.size() > 2 else []
	# t109u phase 3: from the fire escape the front-door route walks the bot into the kitchen door from the wrong side (the
	# kicked leaf pins it in the corner) -> skip it and hunt room to room (indoor-only path, kicks closed doors as it meets them)
	if edoor == "fire": rest = []
	var inside: Array = []
	if pts.size() >= 2:
		var p_in: Vector3 = pts[0]
		var p_out: Vector3 = pts[1]
		var dv: Vector3 = p_in - p_out; dv.y = 0
		inside = [[p_in, "", 0.2], [p_in + dv.normalized() * 1.2, "", 0.4]]
	BOT_ROUTE = [[me, "wait", 2.2], [me, "breach", 2.4]] + inside + rest

## Flat deck over the objective so the counterattack can be fought from the roof.
func _build_roof() -> void:
	roof_y = 6.7
	if not LAY.is_empty():
		roof_y = 0.0
		for b in LAY.boxes:
			if b[9] and b[4] <= 0 and b[2] >= LAY.X0 and b[2] <= LAY.X1:
				roof_y = maxf(roof_y, b[3] + b[6] * 0.5)
		for wall in LAY.walls:
			if wall[11]: roof_y = maxf(roof_y, wall[5])
	if inworld:
		for key in L.world.chunks:
			if not L.world._cut_hits_chunk(key): continue
			for h in L.world.chunks[key].get("houses", []):
				var center := LP(Vector3(h[0], h[4], h[1]))
				if absf(center.x - 0.5) < h[3] * 0.5 + 3.0 and absf(center.z) < 1.1:
					roof_y = maxf(roof_y, center.y)
	roof_y += 0.14
	var deck := Node3D.new()
	deck.name = "RoofAccess"
	exterior.add_child(deck)
	deck.position.y = roof_y
	box(deck, Vector3(0.5, -0.12, -1.9), Vector3(6.0, 0.24, 5.6), M.asphalt)
	for x in [-2.41, 3.41]:
		box(deck, Vector3(x, 0.42, -1.9), Vector3(0.18, 0.84, 5.6), M.brick)
	box(deck, Vector3(0.5, 0.42, -4.62), Vector3(6.0, 0.84, 0.16), M.brick)
	box(deck, Vector3(2.62, 0.48, 0.61), Vector3(1.36, 0.96, 0.54), M.concrete)
	var stripe := _flat(Color("e6ac32"))
	stripe.emission_enabled = true
	stripe.emission = Color("87591c")
	box(deck, Vector3(0.5, 0.008, 0.79), Vector3(5.6, 0.016, 0.08), stripe, false)
	box(deck, Vector3(0, 0.02, -1.55), Vector3(1.5, 0.04, 1.7), stripe, false)
	box(deck, Vector3(0, 0.045, -1.55), Vector3(1.35, 0.03, 1.55), _flat(Color("353c42")), false)
	for z in [-1.9, -1.55, -1.2]:
		box(deck, Vector3(0, 0.07, z), Vector3(0.88, 0.03, 0.05), M.concrete, false)

func on_roof(p: Vector3) -> bool:
	return p.y >= roof_y - 0.15 and p.x > -2.8 and p.x < 3.8 and p.z > -5.0 and p.z < 1.3

func _roof_prompt(p: Vector3) -> String:
	if not extracting: return ""
	if on_roof(p): return "[G] RETURN INSIDE"
	if p.distance_to(stash_pos) < 2.0: return "[G] TAKE THE ROOF"
	return ""

func _use_roof() -> void:
	var pl = L.player
	var p := lp(pl)
	var up := not on_roof(p)
	var spots := []
	if up:
		for x in ([1, 0, -1] if netc else [0, 1, -1]):
			spots.append(Vector3(x, roof_y, 0.44))
		spots.append(Vector3(0, roof_y, -1.55))
	else:
		if roof_return != Vector3.INF: spots.append(roof_return)
		for radius in [1.25, 1.65, 0.8, 1.9]:
			for i in 16:
				var candidate: Vector3 = stash_pos + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 16.0) * radius
				if room_of(candidate) == room_of(stash_pos): spots.append(candidate)
	for i in spots.size(): spots[i] = G(spots[i])
	if pl.climb_to(spots, fyaw + PI, -atan2(roof_y + 0.5, 10.0) if up else 0.0):
		if up: roof_return = p
		vis_t = 0.0

func _build_street() -> void:
	var S: Node3D = rnodes["street"]
	box(S, Vector3(0, -0.05, 12.0), Vector3(64, 0.1, 24.0), M.asphalt)
	box(S, Vector3(0, 0.04, 1.55), Vector3(64, 0.08, 2.9), M.walk)
	box(S, Vector3(0, 0.04, 20.4), Vector3(64, 0.08, 2.8), M.walk)
	var endm = StandardMaterial3D.new(); endm.albedo_color = Color(0.07, 0.065, 0.075); endm.roughness = 1.0
	box(S, Vector3(-31.5, 3, 11), Vector3(0.4, 6, 24), endm)
	box(S, Vector3(31.5, 3, 11), Vector3(0.4, 6, 24), endm)
	var puddle = StandardMaterial3D.new(); puddle.albedo_color = Color(0.11, 0.1, 0.13); puddle.roughness = 0.42; puddle.metallic_specular = 0.35
	for pp in [Vector3(-6.0, 0.006, 7.5), Vector3(3.0, 0.006, 11.0), Vector3(-1.0, 0.09, 1.6)]:
		var mi = MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(2.2, 1.6); mi.mesh = pm
		mi.material_override = puddle; mi.position = pp; S.add_child(mi)
	# neighbouring row houses (facade line z ~ 0), across the street (facade z ~ 22)
	_put(S, "rh_row3", Vector3(-10.2, 0, -6.1), 0, true)
	_put(S, "rh_abandoned", Vector3(-20.5, 0, -6.1), 0, true)
	_put(S, "rh_row3", Vector3(-30.9, 0, -6.1), 0, true)
	_put(S, "rh_narrow", Vector3(12.1, 0, -6.1), 0, true)
	_put(S, "rh_row3", Vector3(22.1, 0, -6.1), 0, true)
	_put(S, "rh_row3", Vector3(-14.0, 0, 28.4), 180, true)
	_put(S, "rh_abandoned", Vector3(-3.6, 0, 28.4), 180, true)
	_put(S, "rh_row3", Vector3(7.0, 0, 28.4), 180, true)
	_put(S, "rh_corner", Vector3(18.6, 0, 28.4), 180, true)
	for k in 4:
		_put(S, "el_section", Vector3(-24.0 + k * 16.0, 0, 10.5), 0, true)
	_put(S, "rh_sedan", Vector3(-7.4, 0, 5.4), 0, true, true)
	_put(S, "rh_sedan", Vector3(-17.5, 0, 8.6), 12, true, true)
	_put(S, "rh_barrier_jersey", Vector3(-4.0, 0, 9.5), 8, true, true)
	_put(S, "rh_barrier_jersey", Vector3(2.8, 0, 7.4), -12, true, true)
	_put(S, "rh_crate_wood", Vector3(-9.8, 0.08, 2.2), 15, true, true)
	_put(S, "rh_sedan", Vector3(11.5, 0, 17.0), 180, true, true)
	_put(S, "rh_trash_can", Vector3(3.0, 0.08, 0.7), 0, true, true)
	_put(S, "rh_trash_bag", Vector3(3.5, 0.08, 0.6), 0, false)
	_put(S, "rh_trash_bag", Vector3(-4.2, 0.08, 0.6), 40, false)
	_put(S, "rh_utility_pole", Vector3(-12.0, 0.08, 2.6), 0, true, true)
	_put(S, "rh_utility_pole", Vector3(14.0, 0.08, 19.6), 0, true)
	_put(S, "rh_poster_missing", Vector3(-3.4, 1.5, 0.15), 0, true)
	_put(S, "rh_decal_graffiti_1", Vector3(6.4, 1.1, 0.15), 0, true)
	_put(S, "rh_decal_kensington", Vector3(-6.0, 1.3, 0.16), 0, true)
	var lamp_pos = [Vector3(-6.0, 0.08, 2.4), Vector3(12.0, 0.08, 2.4)]
	for i in lamp_pos.size():
		_put(S, "rh_street_lamp", lamp_pos[i], -90, true)
		_street_spot(lamp_pos[i] + Vector3(0, 6.2, 1.4), Vector3(0, -1, 0.15), 10.8, i == 0)
	_put(S, "rh_street_lamp", Vector3(3.0, 0.08, 20.4), 90, true)
	_street_spot(Vector3(3.0, 6.2, 19.0), Vector3(0, -1, -0.15), 9.0, false)
	var moon = DirectionalLight3D.new()
	moon.light_color = Color(0.58, 0.63, 0.95); moon.light_energy = 0.64
	moon.rotation_degrees = Vector3(-35, -160, 0)
	moon.light_cull_mask = 1
	L.add_child(moon)
	var fill = OmniLight3D.new()
	fill.position = Vector3(-9.0, 2.6, 7.0); fill.light_color = Color(0.55, 0.6, 0.85); fill.light_energy = 1.5; fill.omni_range = 8.0
	fill.omni_attenuation = 1.2; fill.light_cull_mask = 1
	S.add_child(fill)
	street_lights.append(fill)

func _put(par: Node3D, n: String, p: Vector3, ry: float, col: bool, cov := false) -> Node3D:
	var a = L.place(n, p, ry, col, cov and not inworld)
	if cov: cover_objs += 1
	a.get_parent().remove_child(a)
	par.add_child(a)
	if cov and inworld:      # t130u: cover spots are world positions -> register the prop's box in the house frame
		var bb: AABB = L._aabb(a)
		var lc: Vector3 = LP(bb.get_center())
		_cov(Vector3(lc.x, lc.y - bb.size.y * 0.5, lc.z), bb.size, bb.size.y < 1.35)
	return a

func _street_spot(pos: Vector3, dir: Vector3, e: float, shadow: bool) -> void:
	var l = SpotLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.36); l.light_energy = e; l.spot_range = 18.0; l.spot_angle = 66.0
	l.shadow_enabled = shadow
	if shadow: shadow_spot = l
	l.light_cull_mask = 1
	rnodes["street"].add_child(l)
	l.position = pos
	l.look_at(pos + dir, Vector3.RIGHT)
	street_lights.append(l)

# ---------------------------------------------------------------- c16 cover helpers
var cover_objs := 0
func _flat(col: Color, rough := 0.85) -> StandardMaterial3D:
	var m = StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough
	return m

## solid box prop that is also AI cover. c.y = floor height under it; low = player crouch cover (< 1.35 m), else peek cover
## t130u: AI cover spots are world positions (npc.gd) -> register in the house frame, then carry them onto the block
func _cov(c: Vector3, s: Vector3, low: bool, sides := 15) -> void:
	var i0: int = L.cover_list.size(); var b0: int = L.cover_boxes.size()
	L.add_cover(c, s, low, sides)
	if not inworld: return
	for i in range(i0, L.cover_list.size()):
		L.cover_list[i].p = G(L.cover_list[i].p); L.cover_list[i].n = GD(L.cover_list[i].n)
	for i in range(b0, L.cover_boxes.size()):
		L.cover_boxes[i][0] = G(L.cover_boxes[i][0])

func cbox(c: Vector3, s: Vector3, mat: Material, low: bool, sides := 15) -> void:
	box(interior, Vector3(c.x, c.y + s.y * 0.5, c.z), s, mat)
	_cov(c, s, low, sides)
	cover_objs += 1

## GLB prop with collision that is registered as cover (sz = footprint+height before rotation)
func pc(room: String, n: String, p: Vector3, ry: float, sz: Vector3, low: bool, sides := 15, off := Vector3.ZERO) -> Node3D:
	var a = prop(room, n, p, ry, false)
	var c: Vector3 = p + Basis(Vector3.UP, deg_to_rad(ry)) * off
	var s2 = sz
	if abs(sin(deg_to_rad(ry))) > 0.5:
		s2 = Vector3(sz.z, sz.y, sz.x)
	# solid box collision (thin trimesh shells let a capsule slip inside a prop)
	var sb = StaticBody3D.new(); var cs = CollisionShape3D.new(); var bs := BoxShape3D.new()
	bs.size = Vector3(s2.x, s2.y, s2.z)
	if abs(sin(deg_to_rad(ry * 2.0))) > 0.2:      # off-axis rotation: rotate the box with the prop
		sb.rotation.y = deg_to_rad(ry); bs.size = sz
	cs.shape = bs; sb.add_child(cs)
	sb.position = Vector3(c.x, c.y + s2.y * 0.5, c.z)
	rnodes[room].add_child(sb)
	_cov(c, s2, low, sides)
	cover_objs += 1
	return a

func _build_house() -> void:
	var I := interior
	var g0 := 0.0; var c0 := 2.85; var g1 := 3.0; var c1 := 5.8; var gb := -2.8; var cb := -0.15
	var rail = _mat("indoor/tile_in_floor_wood", 1.0, 0.8, Color(0.6, 0.5, 0.45))
	var cardboard = _flat(Color(0.4, 0.3, 0.2))
	# ---- facade (z = 0): brick skin outside (door hole x -2.15..-1.05), wallpaper inside
	if inworld:     # on the block: just this house's front (the neighbours are the real ones)
		wx(exterior, 0.13, -2.6, 3.6, 0.0, 6.4, M.brick, [[-2.15, -1.05, 2.15]], 0.06, false)
		box(exterior, Vector3(0.5, 6.0, -7.75), Vector3(6.2, 0.2, 15.7), M.concrete, false)    # roof deck
	else:
		wx(exterior, 0.13, -2.6, 7.6, 0.0, 6.4, M.brick, [[-2.15, -1.05, 2.15], [4.8, 6.0, 2.15]], 0.06, false)
		box(exterior, Vector3(2.5, 6.55, 0.2), Vector3(10.2, 0.3, 0.4), M.concrete, false)
	wx(I, 0.0, -2.5, 3.5, g0, c0, M.wp_cream, [[-2.15, -1.05, 2.15]])
	wx(I, 0.0, -2.5, 3.5, c0, c1 + 0.15, M.wp_rose, [])
	for w in [[1.0, 1.5], [2.6, 1.5], [-1.0, 4.5], [1.2, 4.5], [2.8, 4.5]]:
		var a = L.place("indoor/in_window_boarded", Vector3(w[0], w[1], 0.165), 0, false)
		a.get_parent().remove_child(a); exterior.add_child(a)
		if w[0] == firing_window.x and w[1] == 1.5: firing_window.boards.append(a)
	firing_window.boards.append(prop("front", "in_window_boarded", Vector3(1.0, 1.5, -0.11), 180, false))
	prop("front", "in_window_boarded", Vector3(2.6, 1.5, -0.11), 180, false)
	prop("bed1", "in_window_boarded", Vector3(-1.0, 4.5, -0.11), 180, false)
	# ---- outer side walls (party walls), full height, 3 floors
	for f in [[gb, cb, M.base], [g0, c0, M.wp_green], [g1, c1, M.wp_cream]]:
		wz(I, -2.5, 0.0, -15.5, f[0], f[1], f[2], [])
	wz(I, 3.5, 0.0, -15.5, gb, cb, M.base, [])
	wz(I, 3.5, 0.0, -15.5, g0, c0, M.wp_green, [] if inworld else [[-6.4, -7.8, 2.0]])        # hole knocked into House B
	wz(I, 3.5, 0.0, -15.5, g1, c1, M.wp_cream, [])
	wx(I, 0.0, -2.5, 3.5, gb, cb, M.base, [])
	# ---- back wall (z = -15.5), back door opening x -0.55..0.55
	wx(I, -15.5, -2.5, 3.5, gb, cb + 0.15, M.base, [])
	wx(I, -15.5, -2.5, 3.5, g0, c0, M.plaster, [[-0.55, 0.55, 2.1]])
	wx(I, -15.5, -2.5, 3.5, c0, c1 + 0.15, M.wp_green, [])
	wx(exterior, -15.63, -2.6, 3.6, 0.0, 6.4, M.brick, [[-0.55, 0.55, 2.1]], 0.06, false)
	# ---- ground floor: 1.8 m hall | front room (two wide arches) ; hall + kitchen run straight into each other
	wz(I, -0.7, 0.0, -6.0, g0, c0, M.wp_cream, [[-0.9, -2.9, 2.15], [-3.7, -5.5, 2.15]], 0.14)
	wx(I, -11.0, -2.5, 3.5, g0, c0, M.plaster, [[-0.6, 0.6, 2.15]], 0.14)      # kitchen | back room (1.2 m door)
	# half wall / pass-through between the front room and the kitchen (counter height, cover)
	cbox(Vector3(2.05, 0.0, -6.0), Vector3(2.9, 1.05, 0.3), M.plaster, true, 12)
	# ---- floors / ceilings
	slab(I, -2.5, 3.5, 0.0, -6.0, g0, M.wood)
	slab(I, -2.5, 3.5, -6.0, -11.0, g0, M.lino)
	slab(I, -1.2, 3.5, -11.0, -15.5, g0, M.wood)
	slab(I, -2.5, -1.2, -14.7, -15.5, g0, M.wood)
	box(I, Vector3(0.5, cb - 0.012, -5.5), Vector3(6.0, 0.02, 11.0), M.plaster, false)           # basement ceiling skins (open over the stairs)
	box(I, Vector3(1.15, cb - 0.012, -13.25), Vector3(4.7, 0.02, 4.5), M.plaster, false)
	box(I, Vector3(-1.85, cb - 0.012, -15.1), Vector3(1.3, 0.02, 0.8), M.plaster, false)
	slab(I, -2.5, 2.0, 0.0, -15.5, g1, M.carpet, M.ceil)                                         # 2F floor, stairwell hole x 2.0..3.5 z -11.3..-15.0
	slab(I, 2.0, 3.5, 0.0, -10.9, g1, M.wood, M.ceil)
	slab(I, 2.0, 3.5, -14.6, -15.5, g1, M.wood, M.ceil)
	slab(I, -2.5, 3.5, 0.0, -15.5, c1 + 0.15, M.plaster, M.ceil)
	slab(I, -2.5, 3.5, 0.0, -15.5, gb, M.basefloor)
	# ---- stairs up (x 2.7, bottom z -15.0 -> top z -11.3), closet under them
	var st = L.place("indoor/in_stairs_up", Vector3(2.7, 0.0, -14.6), 180, false)
	st.scale = Vector3(1.0, 1.0, 3.7 / 3.4)
	st.get_parent().remove_child(st); I.add_child(st)
	ramp(I, 2.7, 1.2, -14.6, 0.0, -10.9, 3.0)
	box(I, Vector3(2.7, 0.5, -12.2), Vector3(1.2, 1.0, 2.0), M.plaster)
	# ---- stairs down (x -1.85, top z -14.7 y 0 -> bottom z -10.5 y -2.8), rail along the open side
	var sd = L.place("indoor/in_stairs_up", Vector3(-1.85, gb, -10.5), 0, false)
	sd.scale = Vector3(1.0, 2.8 / 3.0, 4.2 / 3.4)
	sd.get_parent().remove_child(sd); I.add_child(sd)
	ramp(I, -1.85, 1.2, -10.5, gb, -14.7, 0.0)
	cbox(Vector3(-1.2, 0.0, -12.85), Vector3(0.08, 1.0, 3.7), rail, true, 1)
	# ---- upstairs: 2 m hall (x 1.5..3.5) | bedrooms; sill pass-throughs let you see into both rooms from the hall
	wz(I, 1.5, 0.0, -15.5, g1, c1, M.wp_cream, [[-2.0, -3.2, g1 + 2.1], [-4.2, -5.8, g1 + 2.1, g1 + 1.0], [-7.6, -8.8, g1 + 2.1], [-9.6, -11.6, g1 + 2.1, g1 + 1.0]], 0.14)
	wx(I, -6.5, -2.5, 1.5, g1, c1, M.wp_rose, [], 0.14)
	_cov(Vector3(1.5, g1, -5.0), Vector3(0.14, 1.0, 1.6), true, 3); cover_objs += 1
	_cov(Vector3(1.5, g1, -10.6), Vector3(0.14, 1.0, 2.0), true, 3); cover_objs += 1
	cbox(Vector3(2.0, g1, -12.75), Vector3(0.08, 1.0, 3.7), rail, true, 0)           # rail round the stairwell
	# ---- basement: stash room wall z = -5.5 (door x 0..1.2, arch x -2.2..-1.0)
	wx(I, -5.5, -2.5, 3.5, gb, cb, M.base, [[0.0, 1.2, gb + 2.1], [-2.2, -1.0, gb + 2.1]], 0.2)
	# ---- doorways at the three arch piers are cover too
	for pz in [[-0.45, 0.9], [-3.3, 0.8], [-5.75, 0.5]]:
		_cov(Vector3(-0.7, 0.0, pz[0]), Vector3(0.14, 2.85, pz[1]), false, 3); cover_objs += 1
	_build_front_entry()
	door("kitchen", Vector3(-0.6, 0.0, -11.0), 0.0, "in_door_white", "kitchen", 1.0, 1.2, true)
	door("back", Vector3(-0.55, 0.0, -15.5), 0.0, "in_door_green", "back", 1.0, 1.1)
	door("bed1", Vector3(1.5, g1, -2.0), PI * 0.5, "in_door_white", "bed1", 1.0, 1.2)
	door("bed2", Vector3(1.5, g1, -7.6), PI * 0.5, "in_door_white", "bed2", 1.0, 1.2, true)
	door("stash", Vector3(0.0, gb, -5.5), 0.0, "in_door_green", "stash", -1.0, 1.2)
	# ---------------------------------------------------------------- props + cover
	# hall
	pc("hall", "in_dresser", Vector3(-2.2, 0, -2.4), 90, Vector3(1.0, 0.9, 0.45), true)
	pc("hall", "in_boxes", Vector3(-2.15, 0, -4.0), 90, Vector3(0.8, 0.9, 0.8), true)
	prop("hall", "in_trash", Vector3(-2.0, 0, -5.4), 30, false)
	# front room
	pc("front", "in_couch", Vector3(0.45, 0, -2.7), 90, Vector3(2.0, 0.87, 0.85), true)
	prop("front", "in_tv_crate", Vector3(3.2, 0, -2.7), -90)
	prop("front", "in_coffee_table", Vector3(1.8, 0, -2.7), 90)
	pc("front", "in_dresser", Vector3(1.3, 0, -0.4), 180, Vector3(1.0, 0.9, 0.45), true)
	pc("front", "in_boxes", Vector3(3.05, 0, -0.9), 0, Vector3(0.8, 0.9, 0.8), true)
	pc("front", "in_table_flip", Vector3(2.0, 0, -4.7), 0, Vector3(1.2, 0.8, 0.65), true, 15, Vector3(0, 0, 0.29))
	var cr = L.place("rh_crate_wood", Vector3(3.0, 0, -5.2), 0, true)
	cr.get_parent().remove_child(cr); rnodes["front"].add_child(cr)
	_cov(Vector3(3.0, 0, -5.2), Vector3(0.9, 0.75, 0.9), true); cover_objs += 1
	prop("front", "in_mattress", Vector3(2.9, 0, -3.9), 90, false)
	prop("front", "in_trash", Vector3(0.8, 0, -5.3), 0, false)
	prop("front", "in_lamp", Vector3(0.1, 0, -0.4), 0, false)
	# kitchen
	pc("kitchen", "in_counter", Vector3(-2.15, 0, -7.9), 90, Vector3(2.4, 0.92, 0.6), true)
	pc("kitchen", "in_fridge", Vector3(-2.1, 0, -10.5), 90, Vector3(0.72, 1.7, 0.7), false)
	pc("kitchen", "in_counter", Vector3(1.6, 0, -8.7), 0, Vector3(2.4, 0.92, 0.6), true)
	pc("kitchen", "in_table_flip", Vector3(0.5, 0, -7.0), 20, Vector3(1.2, 0.8, 0.65), true, 15, Vector3(0, 0, 0.29))
	pc("kitchen", "in_boxes", Vector3(3.0, 0, -9.9), 0, Vector3(0.8, 0.9, 0.8), true)
	pc("kitchen", "in_rubble", Vector3(3.05, 0, -6.5), 0, Vector3(0.9, 0.55, 0.8), true)
	prop("kitchen", "in_chair", Vector3(2.3, 0, -10.3), 200)
	prop("kitchen", "in_trash", Vector3(-1.2, 0, -10.4), 70, false)
	prop("kitchen", "in_lamp", Vector3(3.1, 0, -7.9), 0, false)
	# back room
	pc("back", "in_washer", Vector3(0.95, 0, -11.4), 180, Vector3(0.7, 0.86, 0.7), true, 8)
	pc("back", "in_washer", Vector3(1.65, 0, -11.4), 180, Vector3(0.7, 0.86, 0.7), true, 9)
	pc("back", "in_boxes", Vector3(-0.8, 0, -13.4), 0, Vector3(0.8, 0.9, 0.8), true)
	pc("back", "in_table_flip", Vector3(1.0, 0, -12.6), -15, Vector3(1.2, 0.8, 0.65), true, 15, Vector3(0, 0, 0.29))
	prop("back", "in_trash", Vector3(0.4, 0, -14.0), 140, false)
	# upstairs hall
	pc("up_hall", "in_dresser", Vector3(3.25, g1, -5.6), -90, Vector3(1.0, 0.9, 0.45), true)
	pc("up_hall", "in_boxes", Vector3(2.95, g1, -1.0), 0, Vector3(0.8, 0.9, 0.8), true)
	prop("up_hall", "in_trash", Vector3(2.0, g1, -7.0), 0, false)
	# bedroom 1
	pc("bed1", "in_bedframe", Vector3(-1.3, g1, -1.3), 90, Vector3(2.0, 0.55, 1.0), true)
	pc("bed1", "in_wardrobe", Vector3(-2.15, g1, -5.5), 90, Vector3(1.0, 1.9, 0.55), false)
	pc("bed1", "in_dresser", Vector3(0.2, g1, -0.4), 180, Vector3(1.0, 0.9, 0.45), true)
	pc("bed1", "in_boxes", Vector3(0.9, g1, -5.7), 0, Vector3(0.8, 0.9, 0.8), true)
	pc("bed1", "in_table_flip", Vector3(-0.4, g1, -3.6), 30, Vector3(1.2, 0.8, 0.65), true, 15, Vector3(0, 0, 0.29))
	prop("bed1", "in_mattress", Vector3(-1.4, g1, -4.4), 10, false)
	prop("bed1", "in_lamp", Vector3(-2.1, g1, -0.5), 0, false)
	# bedroom 2
	pc("bed2", "in_bedframe", Vector3(-1.4, g1, -8.0), 90, Vector3(2.0, 0.55, 1.0), true)
	pc("bed2", "in_bedframe", Vector3(-1.4, g1, -13.8), 90, Vector3(2.0, 0.55, 1.0), true)
	pc("bed2", "in_wardrobe", Vector3(-2.15, g1, -10.8), 90, Vector3(1.0, 1.9, 0.55), false)
	pc("bed2", "in_dresser", Vector3(1.2, g1, -13.5), -90, Vector3(1.0, 0.9, 0.45), true)
	pc("bed2", "in_table_flip", Vector3(-0.2, g1, -11.2), 0, Vector3(1.2, 0.8, 0.65), true, 15, Vector3(0, 0, 0.29))
	pc("bed2", "in_boxes", Vector3(0.6, g1, -14.9), 0, Vector3(0.8, 0.9, 0.8), true)
	prop("bed2", "in_chair", Vector3(0.3, g1, -9.6), 120)
	prop("bed2", "in_trash", Vector3(-0.5, g1, -7.2), 0, false)
	# basement: big open room with pillars, stash room behind a door + an arch
	for px in [0.6, 2.4]:
		for pz in [-8.5, -11.5, -14.0]:
			cbox(Vector3(px, gb, pz), Vector3(0.55, 2.65, 0.55), M.concrete, false)
	pc("base", "in_furnace", Vector3(3.0, gb, -14.8), 0, Vector3(0.95, 2.6, 0.8), false)
	pc("base", "in_shelf", Vector3(3.25, gb, -8.0), -90, Vector3(1.2, 1.8, 0.4), false)
	var bcr = L.place("rh_crate_wood", Vector3(-1.0, gb, -7.8), 0, true)
	bcr.get_parent().remove_child(bcr); rnodes["base"].add_child(bcr)
	_cov(Vector3(-1.0, gb, -7.8), Vector3(0.9, 0.75, 0.9), true); cover_objs += 1
	pc("base", "in_boxes", Vector3(1.6, gb, -6.6), 0, Vector3(0.8, 0.9, 0.8), true)
	pc("base", "in_table_flip", Vector3(1.5, gb, -9.9), 90, Vector3(1.2, 0.8, 0.65), true, 15, Vector3(0, 0, 0.29))
	prop("base", "in_mattress", Vector3(-0.6, gb, -13.0), 90, false)
	prop("base", "in_trash", Vector3(-0.6, gb, -6.3), 0, false)
	prop("stash", "in_stash_table", stash_pos, 0)
	_cov(stash_pos, Vector3(1.4, 0.92, 0.8), true); cover_objs += 1
	pc("stash", "in_shelf", Vector3(-2.25, gb, -3.0), 90, Vector3(1.2, 1.8, 0.4), false)
	pc("stash", "in_shelf", Vector3(3.25, gb, -1.6), -90, Vector3(1.2, 1.8, 0.4), false)
	var b1 = L.place("rh_crate_wood", Vector3(2.4, gb, -4.8), 0, true)
	b1.scale = Vector3.ONE * 0.6; b1.get_parent().remove_child(b1); rnodes["stash"].add_child(b1)
	pc("stash", "in_boxes", Vector3(-1.8, gb, -1.0), 0, Vector3(0.8, 0.9, 0.8), true)
	cbox(Vector3(-0.6, gb, -4.2), Vector3(0.5, 2.65, 0.5), M.concrete, false)
	cbox(Vector3(2.3, gb, -3.4), Vector3(0.5, 2.65, 0.5), M.concrete, false)
	prop("stash", "in_chair", Vector3(0.4, gb, -1.3), 170)
	prop("stash", "in_mattress", Vector3(1.0, gb, -4.7), 90, false)
	# ---- lights: more + brighter bare bulbs (the 4 nearest lit rooms render), floor lamps glow, TV
	bulb("hall", Vector3(-1.6, 2.25, -1.4), Color(1.0, 0.8, 0.52), 1.9, 5.2)
	bulb("hall", Vector3(-1.6, 2.25, -4.6), Color(1.0, 0.78, 0.5), 1.7, 5.2)
	bulb("front", Vector3(1.4, 2.25, -1.8), Color(1.0, 0.78, 0.5), 1.8, 5.8)
	bulb("front", Vector3(1.4, 2.25, -4.6), Color(1.0, 0.76, 0.48), 1.5, 5.4)
	tv_light = bulb("front", Vector3(3.0, 0.95, -2.7), Color(0.45, 0.6, 1.0), 1.5, 4.6, false)
	bulb("kitchen", Vector3(-0.8, 2.25, -8.0), Color(1.0, 0.84, 0.58), 2.2, 6.0)
	bulb("kitchen", Vector3(2.0, 2.25, -9.6), Color(1.0, 0.82, 0.55), 1.7, 5.6)
	bulb("back", Vector3(0.5, 2.25, -13.2), Color(1.0, 0.78, 0.52), 1.9, 6.0)
	bulb("up_hall", Vector3(2.5, 5.2, -3.0), Color(1.0, 0.8, 0.52), 1.7, 5.4)
	bulb("up_hall", Vector3(2.5, 5.2, -8.4), Color(1.0, 0.8, 0.52), 1.7, 5.4)
	bulb("bed1", Vector3(-0.5, 5.2, -3.2), Color(1.0, 0.74, 0.46), 1.9, 6.0)
	bulb("bed2", Vector3(-0.5, 5.2, -9.4), Color(1.0, 0.74, 0.46), 1.9, 6.0)
	bulb("bed2", Vector3(-0.5, 5.2, -13.4), Color(1.0, 0.74, 0.46), 1.7, 5.6)
	bulb("base", Vector3(0.9, -0.75, -8.4), Color(1.0, 0.82, 0.55), 2.0, 6.5)
	bulb("base", Vector3(1.5, -0.75, -12.8), Color(1.0, 0.8, 0.52), 1.8, 6.2)
	bulb("stash", Vector3(0.6, -0.75, -2.0), Color(1.0, 0.66, 0.4), 2.0, 5.6)
	bulb("stash", Vector3(-1.4, -0.75, -4.4), Color(1.0, 0.7, 0.44), 1.5, 5.0)
	_pk(Vector3(-1.0, 0.14, -6.9))
	_pk(Vector3(2.8, g1 + 0.14, -6.5))
	_pk(Vector3(-1.0, gb + 0.14, -6.7))

func _build_front_entry() -> void:
	if inworld:
		_build_front_inworld()
		return
	var I := interior
	# ---- front door: frame, stoop (steps + ramped collision), screen door hanging open, porch light
	_front_frame(Vector3(-1.6, 0.0, 0.0))
	box(exterior, Vector3(-1.6, 0.07, 0.55), Vector3(1.7, 0.14, 0.9), M.concrete, true)           # landing (top 0.14: a 6 cm lip the capsule walks over)
	box(exterior, Vector3(-1.6, 0.06, 1.2), Vector3(1.5, 0.12, 0.5), M.concrete, false)           # lower step (visual)
	ramp(exterior, -1.6, 1.5, 1.5, 0.08, 1.0, 0.14)
	ramp(I, -1.6, 1.1, 0.1, 0.14, -0.5, 0.0)
	box(I, Vector3(-1.6, -0.075, 0.0), Vector3(1.1, 0.15, 0.2), M.wood)
	var sdr = AS.load_glb("assets/env/indoor/in_screen_door.glb")
	sdr.position = Vector3(-2.15, 0.14, 0.34); sdr.rotation.y = deg_to_rad(-100.0)
	exterior.add_child(sdr)
	var pl_ = AS.load_glb("assets/env/indoor/in_bulb.glb")
	pl_.position = Vector3(-1.0, 2.75, 0.4)
	exterior.add_child(pl_)
	var porch = OmniLight3D.new()
	porch.position = Vector3(-1.0, 2.4, 0.9); porch.light_color = Color(1.0, 0.82, 0.5); porch.light_energy = 2.1
	porch.omni_range = 6.5; porch.omni_attenuation = 1.2; porch.light_cull_mask = 1
	rnodes["street"].add_child(porch)
	street_lights.append(porch)
	door("front", Vector3(-2.15, 0.0, 0.0), 0.0, "front_proc", "hall" if LAY.is_empty() else String(LAY.entry), 1.0, 1.1)

## t160u: on the real block the front must look exactly like it did before the door went in: no extra stoop slab,
## screen door or porch lamp; the house's own stoop (if any) stays and the floor sits at its sill; the door is the same
## door the street showed (the Hong Shing red door + lantern, or the mission's glass / white / steel / boarded door).
## Everything that faces the street sits on the redrawn facade plane (world.gd draws it >= 0.19 m out).
const FACE_Z := 0.215
func _build_front_inworld() -> void:
	var I := interior
	var stoop: bool = bool(cfg.get("stoop", false))
	_front_frame(Vector3(-1.6, 0.0, 0.0))      # the reveal behind the street frame
	# threshold, flush with the floor. On a stoop it must not stick out past the facade: the stoop's slope only reaches the
	# sill at z ~ 0, a box front at z 0.1 left a 7 cm lip on the slope that the capsule could not walk over (you had to jump)
	if stoop:
		# t160u: one continuous walkable slope from the sidewalk over the kept stoop and into the hall (the stoop's own ramp
		# tops out at the sill; nothing left to catch the capsule, so you walk in instead of having to jump)
		ramp(exterior, -1.6, 1.25, 0.95, -0.54, 0.30, 0.0)      # sidewalk -> sill, roughly over the visual steps
		box(exterior, Vector3(-1.6, -0.1, -0.15), Vector3(1.1, 0.2, 0.9), M.concrete)     # flat sill plate into the hall
	else: box(I, Vector3(-1.6, -0.075, 0.0), Vector3(1.1, 0.15, 0.2), M.wood)
	if not stoop:
		# sidewalk -> threshold: the plateau is at floor height; a flat strip under the doorway closes the facade gap
		box(exterior, Vector3(-1.6, -0.075, 0.2), Vector3(1.1, 0.15, 0.24), M.concrete)
		# At tight curb returns the bevel can start under the sill itself.
		# Continue the collision down to asphalt, buried if the walk is wider.
		if L.world.city.enabled and XF.origin.y > .01:
			ramp(exterior, -1.6, 1.1, .79, -XF.origin.y, .32, 0.)
	var MSg = preload("res://scripts/game/missions.gd")
	var fr := Node3D.new(); fr.name = "street_door"; exterior.add_child(fr); fr.position = Vector3(-1.6, 0.0, FACE_Z)
	if mtype == "":
		var RM: Dictionary = L.world.raids.mats if L.world and L.world.raids else {}
		if not RM.is_empty():
			MSg._box(fr, Vector3(-0.62, 1.2, 0.0), Vector3(0.14, 2.4, 0.1), RM.trim)
			MSg._box(fr, Vector3(0.62, 1.2, 0.0), Vector3(0.14, 2.4, 0.1), RM.trim)
			MSg._box(fr, Vector3(0, 2.46, 0.0), Vector3(1.38, 0.14, 0.1), RM.trim)
			MSg._box(fr, Vector3(0.9, 2.25, 0.29), Vector3(0.26, 0.34, 0.26), RM.red)       # red paper lantern
			MSg._box(fr, Vector3(0.9, 2.45, 0.29), Vector3(0.1, 0.06, 0.1), RM.brass)
	else:
		var MM: Dictionary = MSg.make_mats()
		var fm = MM.alu if mtype == "bodega" else MM.trim
		MSg._box(fr, Vector3(-0.62, 1.2, 0.0), Vector3(0.12, 2.4, 0.1), fm)
		MSg._box(fr, Vector3(0.62, 1.2, 0.0), Vector3(0.12, 2.4, 0.1), fm)
		MSg._box(fr, Vector3(0, 2.44, 0.0), Vector3(1.36, 0.12, 0.1), fm)
	door("front", Vector3(-2.15, 0.0, 0.0), 0.0, "front_proc", "hall" if LAY.is_empty() else String(LAY.entry), 1.0, 1.1)

## t160u: the leaf the street showed, on the swinging pivot (leaf spans x 0..w)
func _street_leaf(piv: Node3D, w: float) -> void:
	var MSg = preload("res://scripts/game/missions.gd")
	var n := Node3D.new(); n.name = "leaf"; piv.add_child(n); n.position = Vector3(w * 0.5, 0.0, 0.0)
	if mtype == "":
		var RM: Dictionary = L.world.raids.mats if L.world and L.world.raids else {}
		if RM.is_empty():
			n.free(); _front_leaf(piv, w); return
		MSg._box(n, Vector3(0, 1.07, 0.0), Vector3(1.1, 2.12, 0.07), RM.red)
		for yy in [0.45, 1.15, 1.85]:
			for xx in [-0.24, 0.24]:
				MSg._box(n, Vector3(xx, yy, 0.04), Vector3(0.34, 0.5, 0.02), RM.red)
		MSg._box(n, Vector3(0.4, 1.0, 0.07), Vector3(0.07, 0.07, 0.07), RM.brass)
		var mi := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.92, 0.23)
		mi.mesh = q; mi.material_override = RM.seal; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi); mi.position = Vector3(0, 1.68, 0.055)
		return
	var M2: Dictionary = MSg.make_mats()
	if mtype == "stash_apt":
		MSg._box(n, Vector3(0, 1.07, 0.0), Vector3(1.1, 2.12, 0.07), M2.dkdoor)
		MSg._box(n, Vector3(0.38, 1.0, 0.05), Vector3(0.07, 0.07, 0.07), M2.alu)
	elif mtype == "chop_shop":
		MSg._box(n, Vector3(0, 1.07, 0.0), Vector3(1.1, 2.12, 0.07), M2.gate)
		MSg._box(n, Vector3(0, 1.4, 0.05), Vector3(0.6, 0.4, 0.02), M2.glass)
	elif mtype == "trap_house":
		MSg._box(n, Vector3(0, 1.07, 0.0), Vector3(1.1, 2.12, 0.07), M2.hole)
		for yy in [0.35, 1.0, 1.65]: MSg._box(n, Vector3(0, yy, 0.06), Vector3(1.04, 0.28, 0.04), M2.ply).rotation.z = 0.08 if yy > 0.9 else -0.07
	elif mtype == "bodega":
		MSg._box(n, Vector3(0, 1.07, 0.0), Vector3(1.1, 2.12, 0.05), M2.glass)
		MSg._box(n, Vector3(0, 0.95, 0.04), Vector3(0.9, 0.05, 0.03), M2.alu)        # push bar
	else:
		MSg._box(n, Vector3(0, 1.07, 0.0), Vector3(1.1, 2.12, 0.07), M2.white)
		MSg._box(n, Vector3(0.38, 1.0, 0.05), Vector3(0.07, 0.07, 0.07), M2.alu)

## t160u test hook (--stoopprobe): drop rays down the doorway line from the sidewalk into the hall (local y of each hit)
var _sp_done := false
func _stoop_probe() -> void:
	_sp_done = true
	var ss = L.get_world_3d().direct_space_state
	var out := []
	for i in 16:
		var z := 1.6 - i * 0.15
		var a: Vector3 = G(Vector3(-1.6, 2.0, z)); var b: Vector3 = G(Vector3(-1.6, -1.5, z))
		var h: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
		out.append("z%.2f:%s" % [z, ("%.2f" % lp_v(h.position).y) if not h.is_empty() else "MISS"])
	print("STOOPPROBE stoop=%s %s" % [str(cfg.get("stoop", false)), " ".join(out)])
	for hy in [-0.05, 0.15, 0.4, 0.9, 1.6]:
		for hx in [-1.6, -1.95, -1.25]:
			var h2: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(G(Vector3(hx, hy, 1.2)), G(Vector3(hx, hy, -0.6))))
			if not h2.is_empty():
				var co = h2.collider
				var path := ""
				if co is Node: path = str((co as Node).get_path()).right(70)
				print("STOOPRAY y=%.2f x=%.2f hit z=%.3f %s shape=%d" % [hy, hx, (XFI * h2.position).z, path, int(h2.shape)])
	# ray test with the player out of the way: what is in the doorway at capsule heights?
	var d0: Dictionary = door_by["front"]
	var pl = L.player
	pl.global_position = G(Vector3(-1.6, 0.0, -6.0)); pl.reset_physics_interpolation()
	if not d0.open: open_door(d0, Vector3(-1.6, 0, 3.0), 30.0)
	await L.get_tree().create_timer(0.8).timeout
	var ss2 = L.get_world_3d().direct_space_state
	for hy in [0.05, 0.4, 1.0, 1.6]:
		var q2 = PhysicsRayQueryParameters3D.create(G(Vector3(-1.6, hy, 1.2)), G(Vector3(-1.6, hy, -0.9)))
		var r2: Dictionary = ss2.intersect_ray(q2)
		if r2.is_empty(): print("  DOOR y=%.2f clear" % hy)
		else:
			var cn = r2.collider
			print("  DOOR y=%.2f hit z=%.3f %s" % [hy, (XFI * r2.position).z, str((cn as Node).get_path()).right(75) if cn is Node else "?"])
	pl.global_position = G(Vector3(-1.6, -0.45, 2.2)); pl.reset_physics_interpolation()
	var wb := _SPWalk.new(); wb.R = self; pl.bot = wb

class _SPWalk:
	var R; var t := 0.0; var done := false; var log_t := 0.0
	func drive(p, dt: float) -> void:
		t += dt; log_t -= dt
		var tgt: Vector3 = R.G(Vector3(-1.6, 0.0, -3.0)); var d: Vector3 = tgt - p.global_position; d.y = 0
		p.yaw = atan2(-d.x, -d.z); p.mv = Vector2(0, 1.0) if t < 4.0 else Vector2.ZERO
		p.want_fire = false; p.want_aim = false; p.want_sprint = false
		if log_t <= 0.0 and t < 5.0:
			log_t = 0.5
			print("STOOPWALK t=%.1f local=%s" % [t, str((R.XFI * p.global_position).snapped(Vector3(0.01, 0.01, 0.01)))])
			var nc: int = p.get_slide_collision_count()
			var cs := []
			for ci in nc:
				var c = p.get_slide_collision(ci)
				var o = c.get_collider()
				cs.append(str((o as Node).get_path()).right(60) + " n=" + str(c.get_normal().snapped(Vector3(0.1, 0.1, 0.1))) if o is Node else "?")
			print("   hits %d %s" % [nc, ", ".join(cs)])

func lp_v(w: Vector3) -> Vector3: return XFI * w

func _build_houseb() -> void:
	var I := interior
	var R: Node3D = rnodes["houseb"]
	wx(I, 0.0, 3.5, 7.5, 0.0, 2.85, M.wp_rose, [[4.8, 6.0, 2.1]])
	wx(I, -8.0, 3.5, 7.5, 0.0, 2.85, M.plaster, [])
	wz(I, 7.5, 0.0, -8.0, 0.0, 2.85, M.wp_rose, [])
	slab(I, 3.5, 7.5, 0.0, -8.0, 0.0, M.wood)
	slab(I, 3.5, 7.5, 0.0, -8.0, 3.0, M.plaster, M.ceil)
	# rest of the B block is solid (brick outside)
	box(exterior, Vector3(5.55, 3.2, -11.8), Vector3(4.1, 6.4, 7.4), M.brick)
	box(exterior, Vector3(7.56, 3.2, -4.0), Vector3(0.08, 6.4, 8.0), M.brick, false)
	box(exterior, Vector3(5.5, 4.7, -4.0), Vector3(4.0, 3.4, 8.0), M.brick, false)   # upper floors (sealed)
	var a = L.place("indoor/in_window_boarded", Vector3(7.0, 1.5, 0.165), 0, false)
	a.get_parent().remove_child(a); exterior.add_child(a)
	var d = AS.load_glb("assets/env/indoor/in_door_green.glb")
	d.scale.x = 1.2 / 0.9
	d.position = Vector3(4.8, 0, 0.0); d.rotation.y = deg_to_rad(-105.0)
	R.add_child(d)   # kicked in long ago, hanging open
	prop("houseb", "in_mattress", Vector3(6.4, 0, -2.0), 90, false)
	prop("houseb", "in_trash", Vector3(4.0, 0, -1.0), 0, false)
	prop("houseb", "in_trash", Vector3(7.0, 0, -6.8), 50, false)
	pc("houseb", "in_couch", Vector3(5.6, 0, -7.4), 0, Vector3(2.0, 0.87, 0.85), true)
	pc("houseb", "in_table_flip", Vector3(4.7, 0, -4.4), 20, Vector3(1.2, 0.8, 0.65), true, 15, Vector3(0, 0, 0.29))
	pc("houseb", "in_boxes", Vector3(7.0, 0, -5.0), 0, Vector3(0.8, 0.9, 0.8), true)
	pc("houseb", "in_dresser", Vector3(6.3, 0, -0.4), 180, Vector3(1.0, 0.9, 0.45), true)
	bulb("houseb", Vector3(5.5, 2.25, -4.0), Color(1.0, 0.72, 0.46), 1.6, 5.4)

func _build_alleys() -> void:
	var S: Node3D = rnodes["sidealley"]
	var B: Node3D = rnodes["backalley"]
	box(S, Vector3(8.6, -0.05, -7.8), Vector3(2.2, 0.1, 15.6), M.concrete)
	box(S, Vector3(9.65, 3.2, -8.8), Vector3(0.2, 6.4, 17.6), M.brick)
	box(B, Vector3(3.55, -0.05, -16.6), Vector3(12.3, 0.1, 2.2), M.concrete)
	box(B, Vector3(3.55, 1.8, -17.8), Vector3(12.5, 3.6, 0.2), M.brick)
	box(B, Vector3(-2.65, 1.8, -16.6), Vector3(0.2, 3.6, 2.2), M.brick)
	_put(B, "rh_dumpster", Vector3(4.6, 0, -17.0), 180, true, true)
	_put(B, "rh_trash_bag", Vector3(2.4, 0, -17.2), 0, false)
	_put(B, "rh_crate_wood", Vector3(6.4, 0, -17.0), 20, true, true)
	_put(B, "rh_crate_wood", Vector3(-1.4, 0, -17.0), 0, true, true)
	_put(B, "rh_pallets", Vector3(7.6, 0, -16.9), 0, true, true)
	_put(S, "rh_pallets", Vector3(9.0, 0, -6.0), 90, true, true)
	_put(S, "rh_trash_can", Vector3(8.0, 0, -11.0), 0, true, true)
	_put(S, "rh_dumpster", Vector3(8.8, 0, -3.0), 90, true, true)
	_put(S, "rh_crate_wood", Vector3(8.2, 0, -13.5), 0, true, true)
	# stoop-side low wall + crates on the sidewalk = cover for the stack-up
	cover_street_box(Vector3(1.9, 0.08, 2.3), Vector3(1.8, 1.0, 0.35))
	cover_street_box(Vector3(-3.6, 0.08, 2.6), Vector3(1.0, 0.8, 0.9))
	var l = bulb("backalley", Vector3(1.0, 2.6, -16.2), Color(0.6, 0.85, 0.7), 1.2, 6.0, false)
	l.light_cull_mask = 1 | 2

func cover_street_box(c: Vector3, s: Vector3) -> void:
	var mi = box(rnodes["street"], Vector3(c.x, c.y + s.y * 0.5, c.z), s, M.concrete)
	_cov(c, s, s.y < 1.35)
	cover_objs += 1

func warn_entry() -> void:
	# A street lookout knows the address, not which entrance will be used.
	L.stealth.alarm()
	for n in guards:
		if not n.dead and n.arch != "dog" and n.state not in [n.S.COMBAT,n.S.ALERT]:
			L.stealth.investigate(n, door_center(door_by.front), false)
	squad_wait = 0.0

func _spawn() -> void:
	if inworld:
		# the player + Choi / Miller are the ones already standing on the block; only the crew inside is new
		for s2 in L.squad: s2.collision_layer = 0
		if not netc:
			if not LAY.is_empty(): _spawn_lay()
			else: _spawn_orig()
			for g in guards: g.raid_npc = true
		L.player.press_switch(1)
		return
	L._spawn_player(Vector3(-11.0, 0, 7.0), PI * 0.5)
	if netc:          # co-op client: guards + Choi / Miller are the host's (ghosts)
		L.player.press_switch(1)
		return
	var choi = L.spawn_npc("v3_choi", "mp5", "squad", "squad", Vector3(-12.6, 0, 6.0), PI * 0.5)
	choi.follow_slot = Vector3(-1.6, 0, 1.8)
	var miller = L.spawn_npc("v3_miller", "fn_fal", "squad", "squad", Vector3(-13.0, 0, 7.6), PI * 0.5)
	miller.follow_slot = Vector3(1.7, 0, 2.4)
	for s in [choi, miller]:
		s.collision_layer = 0     # squad never body-blocks the player in 1 m hallways
	if not LAY.is_empty():
		_spawn_lay()
		L.player.press_switch(1)
		return
	_spawn_orig()
	L.player.press_switch(1)      # MP5 up for the house

func _spawn_orig() -> void:
	# 17 K&A: [model, gun, arch, pos, facing]  (yaw 0 = +z, PI = -z, PI/2 = +x). c16: posted so they are visible on entry
	var GG = [
		["enemy_hoodie", "glock17", "pistol", Vector3(-1.6, 0, -4.9), 0.0],           # 0 hall end (boxes to his left)
		["v3_ka_guard", "mp5", "rifleman", Vector3(2.6, 0, -3.5), -PI * 0.5],         # 1 front room by the TV
		["enemy_cap", "glock17", "pistol", Vector3(0.9, 0, -1.2), -PI * 0.5],         # 2 front room, behind the arch pier
		["v3_ka_guard", "mp5", "rifleman", Vector3(-1.2, 0, -7.2), 0.0],              # 3 kitchen counter
		["enemy_jacket", "glock17", "pistol", Vector3(1.6, 0, -9.6), 0.0],            # 4 kitchen island
		["enemy_hoodie", "mp5", "rusher", Vector3(1.0, 0, -10.3), 0.0],               # 5 kitchen rusher
		["v3_ka_guard", "fn_fal", "rifleman", Vector3(0.2, 0, -13.8), 0.0],           # 6 back room
		["enemy_cap", "mp5", "rifleman", Vector3(2.7, 1.4, -12.9), PI],               # 7 on the stairs
		["v3_ka_guard", "glock17", "pistol", Vector3(2.7, 3.0, -9.4), PI],            # 8 top of the stairs
		["enemy_jacket", "mp5", "rifleman", Vector3(-1.4, 3.0, -3.0), PI * 0.5],      # 9 bedroom 1
		["v3_ka_guard", "mp5", "rifleman", Vector3(-1.6, 3.0, -12.1), 0.78],          # 10 bedroom 2
		["enemy_hoodie", "glock17", "rusher", Vector3(-0.2, 3.0, -9.2), PI * 0.5],    # 11 bedroom 2 rusher
		["v3_ka_guard", "fn_fal", "rifleman", Vector3(-0.4, -2.8, -7.4), PI],    # 12 basement, watching the stairs
		["enemy_cap", "mp5", "rifleman", Vector3(2.9, -2.8, -13.0), -PI * 0.5],       # 13 basement by the furnace
		["enemy_jacket", "mp5", "heavy", Vector3(-1.4, -2.8, -2.6), PI],              # 14 HVT (stash room)
		["v3_ka_guard", "glock17", "pistol", Vector3(2.4, -2.8, -1.6), PI],           # 15 stash room guard
		["enemy_cap", "mp5", "rifleman", Vector3(6.0, 0, -5.6), 0.0],                 # 16 House B
	]
	var keep := range(18)
	var dead := {}
	if not cfg.is_empty():
		var tier := int(cfg.get("tier", 5))
		# tier sets the crew size (every floor + the basement HVT always manned): T1 8, T2 10, T3 12, T4 15, T5 18 (original)
		keep = [[0, 2, 3, 4, 6, 8, 12, 14], [0, 1, 2, 3, 4, 6, 8, 10, 12, 14], [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 12, 14],
			[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15], range(18)][clampi(tier, 1, 5) - 1]
		for i in cfg.get("dead", []): dead[int(i)] = true
		# boss room: the HVT swaps posts with a guard upstairs (bed2) or in the back room
		var boss := String(cfg.get("boss", "stash"))
		var sw := {"bed2": 10, "back": 6}.get(boss, -1)
		if sw >= 0:
			var a = GG[14][3]; var af = GG[14][4]
			GG[14][3] = GG[sw][3]; GG[14][4] = GG[sw][4]; GG[sw][3] = a; GG[sw][4] = af
			if not keep.has(sw): keep = keep + [sw]
		# Triad looks + guns by tier: corner crews carry Glocks, the HQ crews carry FALs
		for i in GG.size():
			if i == 14: continue
			if tier <= 1: GG[i][1] = "glock17"; GG[i][0] = "enemy_hoodie"
			elif tier == 2: GG[i][1] = "glock17" if GG[i][1] == "fn_fal" else GG[i][1]; GG[i][0] = "enemy_cap" if GG[i][2] != "rifleman" else GG[i][0]
			elif tier == 3 and GG[i][1] == "fn_fal": GG[i][1] = "mp5"
			elif tier >= 5 and GG[i][2] == "rifleman": GG[i][1] = "fn_fal" if i % 2 == 0 else "mp5"; GG[i][0] = "enemy_jacket"
	for i in GG.size():
		if not keep.has(i) or dead.has(i): continue
		if inworld and i == 16: continue        # House B is somebody else's house on the real block
		var g: Array = GG[i]
		var n = L.spawn_npc(g[0], g[1], "enemy", g[2], XF * g[3], float(g[4]) + fyaw)
		n.post = XF * g[3]
		n.state = n.S.IDLE
		guards.append(n)
		gi_of[n] = i
		if i == 16: n.flank = true
		if i == 14:
			hvt = n
			hvt.hp = 300.0; hvt.max_hp = 300.0
	# back alley lookout walks the alley
	if keep.has(17) and not dead.has(17) and not inworld:
		var t = L.spawn_npc("enemy_hoodie", "glock17", "enemy", "pistol", Vector3(1.0, 0, -16.6), PI * 0.5,
			[Vector3(7.5, 0, -16.6), Vector3(8.6, 0, -12.0), Vector3(1.0, 0, -16.6)])
		t.post = Vector3(1.0, 0, -16.6)
		t.flank = true
		guards.append(t)
		gi_of[t] = 17
	if not cfg.is_empty(): print("RAIDSPAWN %s T%d guards=%d dead=%s hvt=%s" % [cfg.get("id", "?"), int(cfg.get("tier", 5)), guards.size(), str(dead.keys()), str(hvt != null)])

## GLES3 compiles a material's shader the first time it is drawn under a given light setup -> the first look into
## each room hitched (100-500 ms at the breach). Draw every interior material + prop once, 1 cm big, right in front of
## the camera for the first frames, lit like the interior (omni, layer 2) and like the street (layer 1).
var _pw: Node3D = null
var _pw_frames := 0
func _prewarm() -> void:
	_pw = Node3D.new(); _pw.name = "prewarm"
	L.add_child(_pw)
	var i := 0
	var mats: Array = M.values()
	for lay in [2, 1]:
		for m in mats:
			var mi = MeshInstance3D.new()
			var bm = BoxMesh.new(); bm.size = Vector3.ONE * 0.01
			mi.mesh = bm; mi.material_override = m; mi.layers = lay
			mi.position = Vector3((i % 12) * 0.012 - 0.07, (i / 12) * 0.012 - 0.03, 0)
			_pw.add_child(mi)
			i += 1
	var pwl: Array = ["in_door_white", "in_couch", "in_bulb", "in_stairs_up", "in_window_boarded", "in_stash_table", "in_dresser", "in_wardrobe", "in_washer", "in_boxes", "in_bedframe", "in_table_flip", "in_lamp", "in_screen_door", "in_door_frame", "in_rubble", "in_door_front"]
	if not LAY.is_empty():
		for pr in LAY.props:
			if String(pr[1]).begins_with("in_") and not pwl.has(pr[1]): pwl.append(pr[1])
		for dr in LAY.doors:
			if not pwl.has(dr[5]): pwl.append(dr[5])
	for n in pwl:
		var a = AS.load_glb("assets/env/indoor/%s.glb" % n)
		a.scale = Vector3.ONE * 0.005
		a.position = Vector3((i % 12) * 0.012 - 0.07, (i / 12) * 0.012 - 0.03, 0)
		_pw.add_child(a)
		for g in a.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).layers = 2
		i += 1
	# characters + guns as they look indoors (moon + an omni bulb, no spot)
	for n in ["characters/hst_dealer", "characters/hst_enforcer", "characters/hst_boss", "characters/v3_choi",
			"characters/v3_miller", "characters/v3_reid", "guns/fn_fal", "guns/mp5", "guns/glock17", "guns/muzzle_flash_1", "env/rh_crate_wood"]:
		var c = AS.load_glb("assets/%s.glb" % n)
		c.scale = Vector3.ONE * 0.004
		c.position = Vector3((i % 12) * 0.012 - 0.07, (i / 12) * 0.012 - 0.03, 0)
		_pw.add_child(c)
		i += 1
	var l = OmniLight3D.new(); l.omni_range = 1.0; l.light_energy = 0.01; l.position = Vector3(0, 0, 0.2)
	_pw.add_child(l)

func _prewarm_tick() -> void:
	if _pw == null: return
	_pw_frames += 1
	_pw.global_transform = L.cam.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.3))
	if _pw_frames > 8:
		_pw.queue_free()
		_pw = null

func hostiles_left() -> int:
	var c = 0
	for n in guards:
		if not n.dead: c += 1
	return c

# ---------------------------------------------------------------- per frame
func tick(dt: float) -> void:
	var real_dt = dt / max(Engine.time_scale, 0.01)
	var pl = L.player
	_prewarm_tick()
	if L.main and L.main.args.has("raidaudit"): _audit_tick()
	if L.main and L.main.args.has("raidtp") and not _tp_done and L.mission_time > 0.4: _raid_tp()
	if L.main and L.main.args.has("floorprobe") and not _fp_done and L.mission_time > 1.2: _floor_probe()
	if L.main and L.main.args.has("stoopprobe") and not _sp_done and L.mission_time > 1.0: _stoop_probe()
	if L.main and L.main.args.has("floorwalk") and not _fw_done and L.mission_time > 1.5: _floor_walk()
	if not L.finished:
		L.mission_time += dt
	_update_crumbs()
	# t130u fall-forever safety net: anything below the basement floor is out of the world -> back to the last floor crumb
	if lp(pl).y < -7.0 and not pl.dead:
		var back: Vector3 = crumbs[-1] if not crumbs.is_empty() else front_door_pos + Vector3(0, 0.05, 1.2)
		print("FALLCATCH %s at=%s -> %s" % [cfg.get("id", "?"), str(lp(pl)), str(back)])
		pl.global_position = G(back + Vector3(0, 0.1, 0)); pl.velocity = Vector3.ZERO; pl.reset_physics_interpolation()
	# slow motion (breach moment): hold, then ease back to 1.0 over 0.4 s real time
	if slow_real > 0.0:
		slow_real -= real_dt
		Engine.time_scale = slow_scale if slow_real > 0.4 else lerpf(1.0, slow_scale, clamp(slow_real / 0.4, 0.0, 1.0))
		if slow_real <= 0.0: Engine.time_scale = 1.0
	_flash = max(0.0, _flash - real_dt * 0.9)
	if extracting or retake.flash.left > 0 or retake.flash.disoriented > 0: retake.tick(self, dt)
	L.hud.flash_a = _flash
	if squad_wait > 0.0: squad_wait -= dt
	if phase >= 2: entry_clock += dt
	# squad unstick: a squadmate that has made no progress toward its slot for 3 s (furniture, doorframe) and
	# is well out of the player's way pops to its slot (classic squad-AI catch-up, only when off-screen or far)
	for i in L.squad.size():
		var sq = L.squad[i]
		var slot = squad_slot(sq)
		var dsl = (lp(sq) as Vector3).distance_to(slot)
		# progress check: best distance to the slot must keep shrinking
		if dsl > 2.5 and dsl > _sq_best[i] - 0.4:
			_sq_stuck[i] += dt
		else:
			_sq_stuck[i] = 0.0
			_sq_best[i] = dsl
		if dsl <= 2.5: _sq_best[i] = dsl
		if _sq_stuck[i] > 3.0:
			var on_screen = L.cam.is_position_in_frustum(sq.global_position + Vector3(0, 1, 0)) and sq.global_position.distance_to(L.cam.global_position) < 12.0
			if not on_screen or _sq_stuck[i] > 6.0:
				sq.global_position = G(slot + Vector3(0, 0.05, 0))
				sq.reset_physics_interpolation()
				_sq_stuck[i] = 0.0
				_sq_best[i] = 0.0
	if not netc:
		if job: job.tick(dt)
		if extracting: _counter_tick(dt)
		elif cfg.get("world", false): _world_tick(real_dt)
		if cfg_left or L.finished: return
	# breach charge fuse
	if breach_stage == 1:
		breach_t += dt
		if breach_t >= CHARGE_FUSE and not netc:
			breach_stage = 2
			_breach_boom()
	# doors swing
	for d in doors:
		if not netc and d.has("pushing"): _finish_push(d)
		if d.ang != d.target:
			d.ang = move_toward(d.ang, d.target, d.speed * dt)
			(d.piv as Node3D).rotation.y = d.base + d.ang
	if not netc and phase == 2:
		for n in L.npcs:
			if n.dead or n.velocity.length_squared() < 0.16: continue
			var d = _nd(lp(n), 1.05)
			if d: _ai_door(n, d)
	# phase logic
	var pr = room_of(lp(pl))
	if netc: pass       # co-op client: phase / objective come from the host (apply_state)
	elif phase == 0 and lp(pl).distance_to(front_door_pos) < 4.5:
		phase = 1
		L.hud.objective = "[G] breach charge + bang    [F] kick the door"
		_say("STACKED UP", 1.2)
	var pin: String = pr
	if coop and not netc and phase < 2:      # co-op host: the partner slipping in a side way starts the raid too
		for pp in L.net.puppet_list():
			if pp.has_data and not pp.dead:
				var r2: String = room_of(lp(pp))
				if r2 not in OUTSIDE: pin = r2
	if not netc and phase < 2 and pin not in OUTSIDE:
		_enter("")
		if entry == "": entry = "SIDE ROUTE (" + pin + ")"
	if not netc and mtype == "stash_apt" and phase == 2 and not secured and not failed and flush_t >= 0.0:
		flush_t -= dt
		if not flush_safe and _room_alive(LAY.stash_room) == 0 and (room_of(lp(pl)) == LAY.stash_room or _puppet_in(LAY.stash_room)):
			flush_safe = true; flush_t = -1.0
			_say("STASH ROOM CLEAR - THEY NEVER GOT IT DOWN THE TOILET", 2.4)
			L.hud.objective = "Stash is safe (%s). Bag it [G]%s." % [_where(LAY.stash_room), ", drop the crew boss" if hvt and not hvt.dead else ""]
		else:
			L.hud.objective = _flush_obj()
			if flush_t <= 0.0:
				_say("TOO SLOW - THEY FLUSHED THE STASH", 3.0)
				_fail("flush")
	if traps and not netc: traps.tick(dt)
	if not netc and phase == 2 and hvt and hvt.dead and not secured and mtype in ["chop_shop", "trap_house"] and L.hud.objective.begins_with("C"):
		L.hud.objective = ("Shop boss down. Grab the VIN book in the %s [G]." if mtype == "chop_shop" else "Trap boss down. Take the stash in the %s [G].") % _where(LAY.stash_room)
		_say("SHOP BOSS DOWN" if mtype == "chop_shop" else "TRAP BOSS DOWN", 1.6)
	if not netc and phase == 2 and hvt and hvt.dead and not secured and mtype == "bodega" and L.hud.objective.begins_with("Clear"):
		L.hud.objective = "Store boss down. Take the register cash in the %s [G]." % _where(LAY.stash_room)
		_say("STORE BOSS DOWN", 1.6)
	elif not netc and phase == 2 and hvt and hvt.dead and not secured and mtype == "" and L.hud.objective.begins_with("Clear"):
		L.hud.objective = "HVT down. Secure the stash in the %s [G]." % (_where(LAY.stash_room) if not LAY.is_empty() else "basement")
		_say("HVT DOWN", 1.6)
	# prompt: roof access wins over the stash grab once the counterattack starts
	var roof_prompt := _roof_prompt(lp(pl))
	var prompt := ""
	var d2 = _nd(lp(pl), 1.6)
	var clue := _listen(d2, pl, dt)
	if _at_ladder(lp(pl)): prompt = "[G] CLIMB FIRE ESCAPE" if pr == "yard" else "[G] CLIMB DOWN"
	elif roof_prompt != "": prompt = roof_prompt
	elif job and not job.prompt(lp(pl)).is_empty(): prompt = job.prompt(lp(pl))
	elif not job and phase >= 2 and phase < 3 and not secured and lp(pl).distance_to(stash_pos) < 2.0 and pr == room_of(stash_pos):
		prompt = {"bodega": "[G] TAKE THE REGISTER CASH", "chop_shop": "[G] GRAB THE VIN BOOK", "stash_apt": "[G] BAG THE STASH"}.get(mtype, "[G] SECURE STASH")
		if _room_alive(pr) > 0: prompt = "CLEAR THE ROOM FIRST"
	elif traps and traps.prompt_at(lp(pl)) != "":
		prompt = traps.prompt_at(lp(pl))
	elif d2:
		if d2.name == edoor and breach_stage == 1:
			prompt = "CHARGE SET   /   %.1f" % maxf(0, CHARGE_FUSE - breach_t)
		elif d2.ajar:
			prompt = "[G] EASE OPEN    [F] KICK" + clue
		elif not d2.open and pl.crouched and not d2.get("locked", false) and not d2.get("manual", false):
			prompt = "[G] PEEK    [F] KICK" + clue
		elif d2.name == edoor and not d2.open and phase < 2 and breach_stage == 0:
			prompt = "[G] BREACH + BANG    [F] KICK"
		elif d2.get("locked", false):
			prompt = "LOCKED   /   CLEAR THE FLOOR" if mtype == "players_club" else ""
		elif not d2.open:
			prompt = "[G] OPEN    [F] KICK" + ("" if d2.get("manual", false) else "    [C] LISTEN")
		elif not d2.blown:
			prompt = "[G] CLOSE"
	if not inworld or prompt != "" or room_of(lp(pl)) != "street" or lp(pl).length() < 6.0: L.hud.prompt = prompt
	if Input.is_action_just_pressed("use") and pl.bot == null and not pl.dead:
		if _at_ladder(lp(pl)): _use_ladder()
		elif roof_prompt != "": _use_roof()
		else: use(pl.global_position, pl.crouched)
	# indoor blend: tighter camera, fog mostly off, warmer + lower ambient
	var inside = pr not in OUTSIDE
	L.indoor_k = move_toward(L.indoor_k, 1.0 if inside else 0.0, dt * 2.2)
	var k: float = smoothstep(0.0, 1.0, L.indoor_k)
	if inworld:      # t130u: from the block's own sky / fog (day or night) to the indoor look
		L.env.fog_density = lerpf(float(base_env.fog), 0.12, k)
		L.env.ambient_light_color = (base_env.amb_c as Color).lerp(Color(0.60, 0.55, 0.53), k)
		L.env.ambient_light_energy = lerpf(float(base_env.amb_e), 0.98, k)
		_beacon_tick()
	else:
		L.env.fog_density = lerpf(0.85, 0.12, k)
		L.env.ambient_light_color = Color(0.54, 0.56, 0.72).lerp(Color(0.60, 0.55, 0.53), k)
		L.env.ambient_light_energy = lerpf(1.18, 0.98, k)
	# TV flicker
	_tv_t -= dt
	if _tv_t <= 0.0 and tv_light:
		_tv_t = randf_range(0.05, 0.16)
		tv_light.light_energy = randf_range(1.0, 1.9)
		tv_light.light_color = Color(0.45, 0.6, 1.0).lerp(Color(0.85, 0.85, 1.0), randf() * 0.4)
	if L.main and L.main.args.has("raidlog"):
		_log_t -= real_dt
		if _log_t <= 0.0:
			_log_t = 2.0
			var b = pl.bot
			if b and not ("aim_target" in b): b = null     # co-op test bot (CoopBot) has no raid route state
			var tg = b.aim_target if b else null
			if b: print("   bot mv=%s aim=%s tgt=%s wp=%s" % [str(pl.mv), str(pl.want_aim), (tg.model_name + str(lp(tg).snapped(Vector3(0.1, 0.1, 0.1)))) if tg else "-", str(BOT_ROUTE[min(b.ri, BOT_ROUTE.size() - 1)][0]) + (" hunt=" + str(b.hunt_wp) + " mem=" + str(nav_mem.get(b.get_instance_id())) if b.ri >= BOT_ROUTE.size() else "")])
			print("RAIDLOG t=%.1f ph=%d ri=%d left=%d pos=%s room=%s hp=%.0f kills=%d choi=%s miller=%s" % [L.mission_time, phase, b.ri if b else -1, hostiles_left(),
				str(lp(pl).snapped(Vector3(0.1, 0.1, 0.1))), pr, pl.hp, pl.stats.kills, room_of(lp(L.squad[0])), room_of(lp(L.squad[1]))])
			if hostiles_left() <= 3:
				for g in guards:
					if not g.dead: print("   alive %s at %s room=%s" % [g.name, str(lp(g).snapped(Vector3(0.1, 0.1, 0.1))), room_of(lp(g))])
	# per-area frame time (perf report): street / ground / upstairs / basement
	var now_us = Time.get_ticks_usec()
	if _pf_last > 0 and L.main and L.main.t_run > 3.0:
		var fm = (now_us - _pf_last) / 1000.0
		var area = "street" if not inside else ("upstairs" if lp(pl).y > 1.5 else ("basement" if lp(pl).y < -1.4 else "ground"))
		var a: Array = _pf.get(area, [0.0, 0, 0.0, []])
		a[0] += fm; a[1] += 1; a[2] = max(a[2], fm); (a[3] as Array).append(fm)
		_pf[area] = a
		if fm > 50.0 and _spikes.size() < 20:
			_spikes.append([snappedf(L.mission_time, 0.01), snappedf(fm, 0.1), area, room_of(lp(pl))])
	_pf_last = now_us
	vis_t -= real_dt
	if vis_t <= 0.0:
		vis_t = 0.1
		_visibility()

func _visibility() -> void:
	var cp: Vector3 = LP(L.cam.global_position)
	var pr = room_of(lp(L.player))
	var cr = room_of(cp)
	var vis := {pr: true, cr: true}
	# 2 portal hops (straight-through doorways), rooms are tiny
	for start in [pr, cr]:
		for e in adj.get(start, []):
			vis[e[0]] = true
			for e2 in adj.get(e[0], []):
				if PORTALS[e2[1]][3] == "" or door_by.has(PORTALS[e2[1]][3]) and door_by[PORTALS[e2[1]][3]].open:
					vis[e2[0]] = true
	if not LAY.is_empty():
		for vl in LAY.vislinks:
			if vis.has(vl[0]): vis[vl[1]] = true
			elif vis.has(vl[1]): vis[vl[0]] = true
		# outdoors is visible through any open doorway of a visible room
		for sr in OUTSIDE:
			if vis.has(sr): continue
			for e in adj.get(sr, []):
				var dn: String = PORTALS[e[1]][3]
				if vis.has(e[0]) and (dn == "" or (door_by.has(dn) and door_by[dn].open)):
					vis[sr] = true
					break
	# street is visible from the yard rooms and through the front door / House B doorway
	elif vis.has("hall") or vis.has("houseb") or vis.has("front"):
		vis["street"] = true
	if firing_window.opened:
		if vis.has(firing_window.room): vis.street = true
		if vis.has("street"): vis[firing_window.room] = true
	if vis.has("yard") and ROOMS.has("fire_landing"): vis.fire_landing = true
	if vis.has("fire_landing"): vis.yard = true
	vis_rooms = vis
	for r in rnodes:
		(rnodes[r] as Node3D).visible = vis.has(r)
	for sl in street_lights:
		sl.visible = vis.has("street")
	var outdoors = vis.has("street") or vis.has("sidealley") or vis.has("backalley") or vis.has("yard")
	ext_shell.visible = outdoors
	if not LAY.is_empty():
		var fv := {0: outdoors}
		for r in vis:
			if room_floor.has(r): fv[room_floor[r]] = true
		# The club's slabs serve as both floors and ceilings over open stairs.
		if mtype == "players_club":
			if fv.has(1): fv[2] = true
			if fv.has(0): fv[1] = true
		for f in [-1, 0, 1, 2]:
			(fgroups["f%d" % f] as Node3D).visible = fv.get(f, false)
	else:
		fgroups["ground"].visible = vis.has("hall") or vis.has("front") or vis.has("kitchen") or vis.has("back") or vis.has("houseb") or outdoors
		fgroups["up"].visible = vis.has("up_hall") or vis.has("bed1") or vis.has("bed2")
		fgroups["base"].visible = vis.has("base") or vis.has("stash")
	# bulbs: the 4 nearest lit rooms only
	var cand: Array = []
	for b in bulbs:
		var l: OmniLight3D = b[0]
		if vis.has(b[1]):
			cand.append([lp(l).distance_to(cp), l])
		else:
			l.visible = false
	cand.sort_custom(func(a, b): return a[0] < b[0])
	for i in cand.size():
		(cand[i][1] as OmniLight3D).visible = i < 4 and cand[i][0] < 11.0
	for n in L.npcs:
		if n.dead and lp(n).distance_to(cp) > 14.0:
			n.visible = vis.has(room_of(lp(n)))
		elif not n.dead:
			n.visible = vis.has(room_of(lp(n))) or n.team == "squad"
	if coop and L.net:      # t98u: replicated guards / partner follow the same room culling
		for g in L.net.ghost_list():
			g.room_hidden = not (vis.has(room_of(lp(g))) or g.team == "squad" or (g.dead and lp(g).distance_to(cp) <= 14.0))

func on_npc_dead(n) -> void:
	if mtype == "players_club" and job and gi_of.has(n): job.guard_down(n)
	if n == hvt:
		_say({"bodega": "STORE BOSS DOWN", "chop_shop": "SHOP BOSS DOWN", "stash_apt": "CREW BOSS DOWN", "trap_house": "TRAP BOSS DOWN", "hvt": "TARGET DOWN", "players_club": "KING DOWN"}.get(mtype, "HVT DOWN"), 1.6)
		if job and mtype == "hvt" and not secured: job.dropped(lp(n))
	_check_done()

func mission_title() -> String:
	if mtype == "": return "HONG SHING ROW HOUSE"
	return MS_GD.new().kind_name(mtype)

func _flush_obj() -> String:
	var t: float = maxf(0.0, flush_t)
	return "Get to the stash (%s) before they flush it  -  %d:%02d LEFT" % [_where(LAY.stash_room), int(t) / 60, int(t) % 60]

func _puppet_in(room: String) -> bool:
	if not coop or L.net == null: return false
	for pp in L.net.puppet_list():
		if pp.has_data and not pp.dead and room_of(lp(pp)) == room: return true
	return false

func _room_alive(room: String) -> int:
	var c := 0
	for g in guards:
		if not g.dead and room_of(lp(g)) == room: c += 1
	return c

func _fail(why: String) -> void:
	if failed: return
	failed = true
	extracting = false
	phase = 3
	Engine.time_scale = 1.0
	_say("STASH IS GONE - THEY FLUSHED IT. FALL BACK.", 3.0)
	L.hud.objective = "Mission failed. Pulling back out to the block..."
	print("MISFAIL %s why=%s t=%.1f" % [cfg.get("id", "?"), why, L.mission_time])
	if inworld:
		L.hud.objective = "Mission failed. Walk back out to the block."
		_world_result({"id": cfg.id, "cleared": false, "failed": true, "dead": []})
	elif cfg.get("world", false): cfg_done_t = 0.0

func _check_done() -> void:
	if netc or extracting or phase >= 3 or not secured or (hvt and not hvt.dead):
		return
	if L.main and L.main.args.has("clearall") and hostiles_left() > 0:
		return          # verification runs: every guard in the house has to go down
	extracting = true
	_leave_t = 0.0
	wave_timer = RETAKE.PREP_SECONDS
	_show_regroup()
	_say("COUNTERATTACK  /  CLOSE DOORS TO SLOW THEM DOWN", 3.5)

func _show_regroup() -> void:
	if job and not job.can_leave(): return
	var seconds := ceili(wave_timer)
	if seconds < 1 or seconds == countdown_shown: return
	if wave_index > 0:
		if retake.next_slot != RETAKE.WAVE_SIZE: return
		# The arrival time is uncertain while the last pair is still up.
		if retake.reset_elapsed == 0.0 and retake.regroup_elapsed < RETAKE.REGROUP_MAX - RETAKE.RESET_SECONDS: return
	countdown_shown = seconds
	var next := 1 + floori(float(wave_index) / RETAKE.WAVE_SIZE)
	L.hud.objective = "Regroup  •  Wave %d / %d in %ds  •  [G] roof at objective" % [next, WAVE_COUNT, seconds]

func _counter_tick(dt: float) -> void:
	if L.finished or failed: return
	if job: job.hold(dt)
	if wave_index < counter_total:
		wave_timer = retake.countdown(wave_timer, dt)
		if wave_timer > 0.0:
			_show_regroup()
			return
		if retake.send(self):
			blocked_time = 0.0
			if wave_index % RETAKE.WAVE_SIZE == 0:
				countdown_shown = -1
				var wave := 1 + floori(float(wave_index) / RETAKE.WAVE_SIZE)
				if not job or mtype != "defend" or job.remaining <= 0:
					L.hud.objective = "Hold the house  •  Wave %d / %d  •  [G] roof at objective" % [wave, WAVE_COUNT]
				var route: String = guards[-1].retake_entry
				var alert: String = "" if route == RETAKE.FRONT else "  /  " + retake.warning(route)
				_say("RETAKE  /  WAVE %d OF %d%s" % [wave, WAVE_COUNT, alert], 1.6)
			wave_index += 1
			wave_timer = retake.next_delay()
		else:
			wave_timer = 0.5
			blocked_time += wave_timer
			if blocked_time >= 6.0: wave_index = counter_total
		if wave_index == counter_total and (not job or job.can_leave()):
			L.hud.objective = "Fight back out. Reach the street together." if coop else "Fight your way out to the street."
		return
	if job and not job.can_leave():
		_leave_t = 0.0
		return
	# Living partners must make it back together. A wiped team never wins.
	var survivors := 0
	for pl in L.players_list():
		if pl.dead or ("has_data" in pl and not pl.has_data): continue
		if not _out(lp(pl)):
			_leave_t = 0.0
			return
		survivors += 1
	if survivors == 0:
		_leave_t = 0.0
		return
	_leave_t += dt
	if _leave_t >= 0.6: _finish_raid()

func _finish_raid() -> void:
	extracting = false
	phase = 3
	if cfg.get("world", false):
		Engine.time_scale = 1.0
		if mtype == "bodega": _say("BODEGA BUSTED - %s CLEAR" % cfg.id, 3.0)
		elif mtype != "": _say("%s %s CLEAR - GOOD WORK" % [mission_title(), cfg.id], 3.0)
		else: _say("ROW HOUSE CLEARED - HONG SHING %s" % cfg.id, 3.0)
		print("MISCLEAR %s type=%s t=%.1f left=%d" % [cfg.id, mtype if mtype != "" else "rowhouse", L.mission_time, hostiles_left()])
		if inworld:
			cfg_left = true
			L.main.exit_raid({"id": cfg.id, "cleared": true, "dead": dead_idx()})
			return
		L.hud.objective = "Clear. Heading back out to the block..."
		cfg_done_t = 0.0
		return
	L.finished = true
	var st: Dictionary = L.player.stats
	var total = guards.size()
	var sk = 0
	for n in guards:
		if n.dead and n.killer_team == "squad": sk += 1
	L.hud.end_title = "RAID COMPLETE"
	L.hud.end_lines = ["Time  %s     Entry  %s" % [L.hud._fmt_time(L.mission_time), entry],
		"Kills  %d  (squad %d)     Headshots  %d" % [st.kills, sk, st.heads],
		"Accuracy  %.0f%%   (%d / %d)" % [100.0 * st.hits / max(1, st.shots), st.hits, st.shots],
		"Hostiles neutralized  %d / %d     HVT  KIA     Stash  SECURED" % [total - hostiles_left(), total],
		"", "ENTER / R / START  -  raid again        F9  -  street mission"]
	L.player.input_enabled = false
	_say("", 0.1)

# ---------------------------------------------------------------- bot route (verification run)
var BOT_ROUTE := [
	[Vector3(-0.75, 0, 1.15), "wait", 2.2], [Vector3(-0.75, 0, 1.15), "breach", 2.4],
	[Vector3(-1.6, 0, -1.4), "", 0.0], [Vector3(-1.6, 0, -3.2), "", 0.3], [Vector3(0.3, 0, -1.9), "", 0.3], [Vector3(1.4, 0, -3.6), "", 0.4],
	[Vector3(0.0, 0, -5.4), "", 0.3], [Vector3(0.0, 0, -7.0), "", 0.4], [Vector3(0.0, 0, -8.6), "", 0.4], [Vector3(0.0, 0, -10.0), "", 0.0],
	[Vector3(0.0, 0, -12.2), "", 0.5],
	[Vector3(2.7, 0, -14.9), "", 0.0], [Vector3(2.7, 3.0, -10.5), "", 0.4], [Vector3(2.4, 3.0, -8.2), "", 0.4], [Vector3(0.6, 3.0, -8.2), "", 0.4],
	[Vector3(-0.6, 3.0, -10.0), "", 0.5], [Vector3(2.4, 3.0, -8.2), "", 0.0],
	[Vector3(2.4, 3.0, -2.6), "kick:bed1", 0.8], [Vector3(0.6, 3.0, -2.6), "", 0.4], [Vector3(-0.5, 3.0, -3.0), "", 0.6], [Vector3(2.4, 3.0, -2.6), "", 0.0],
	[Vector3(2.7, 3.0, -10.5), "", 0.0], [Vector3(2.7, 0, -14.9), "", 0.0], [Vector3(-0.6, 0, -15.0), "", 0.0],
	[Vector3(-1.85, -2.8, -10.9), "", 0.4], [Vector3(-0.7, -2.8, -9.0), "", 0.5], [Vector3(1.0, -2.8, -7.0), "", 0.5],
	[Vector3(0.6, -2.8, -6.2), "kick:stash", 0.9], [Vector3(0.6, -2.8, -4.0), "", 0.6], [Vector3(1.0, -2.8, -3.3), "secure", 1.0],
]

# ---------------------------------------------------------------- t91u open-world raid glue
func dead_idx() -> Array:
	var out: Array = []
	for i in cfg.get("dead", []): out.append(int(i))
	for n in guards:
		if n.dead and gi_of.has(n) and not out.has(gi_of[n]): out.append(gi_of[n])
	return out

func _world_tick(real_dt: float) -> void:
	cfg_t += real_dt
	if inworld:
		_inworld_tick(real_dt)
		return
	if cfg_t > 0.55 and phase == 1 and breach_stage == 0 and not cfg.has("fired") and not coop:     # co-op: either player fires it from the stack
		cfg.fired = true
		if String(cfg.get("how", "BREACH")) == "KICK":
			kick_door(door_by[edoor], L.player.global_position)
		else:
			use(L.player.global_position)
	if cfg_done_t >= 0.0:
		cfg_done_t += real_dt
		if cfg_done_t > 3.2 and not cfg_left:
			cfg_left = true
			if failed: L.main.exit_raid({"id": cfg.id, "cleared": false, "failed": true, "dead": []})
			else: L.main.exit_raid({"id": cfg.id, "cleared": true, "dead": dead_idx()})
		return
	# walking back out the front onto the street = leave (guards you dropped stay dead)
	if phase >= 2 and not cfg_left and lp(L.player).z > 5.0 and room_of(lp(L.player)) == "street":
		if coop and L.net.coop_live():
			# co-op: the raid ends when BOTH of you are back out on the street (a downed partner counts as out)
			for pp in L.net.puppet_list():
				if pp.has_data and not pp.dead and not (lp(pp).z > 5.0 and room_of(lp(pp)) == "street"):
					_wait_t -= real_dt
					if _wait_t <= 0.0:
						_wait_t = 4.0
						_say("WAITING ON %s - BOTH OUT ON THE STREET TO LEAVE" % L.net.partner.to_upper(), 2.5)
					return
		cfg_left = true
		L.main.exit_raid({"id": cfg.id, "cleared": false, "dead": dead_idx()})
var _wait_t := 0.0
func _noop() -> void:
	pass

# ---------------------------------------------------------------- t92u data-driven house layouts
func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

# Some furnished halls leave less than a capsule's width beside the banister.
# Keep a walking lane for the player and AI without changing the saved layout.
func _clear_stair_halls(layout: Dictionary) -> Dictionary:
	var result := layout.duplicate()
	result.props = layout.props.duplicate()
	result.obst = layout.obst.duplicate(true)
	for pr in layout.props:
		var room: String = pr[0]
		var cb = pr[7]
		if layout.room_t.get(room) != "hall" or not cb or pr[8]: continue
		var bounds: Array = layout.rooms[room]
		for rail in layout.boxes:
			if rail[8] != "rail" or not rail[9] or absf(rail[3] - cb[1] - 0.5) > 0.01: continue
			if rail[2] < bounds[0] or rail[2] > bounds[1] or rail[4] < bounds[2] or rail[4] > bounds[3]: continue
			var dx: float = absf(rail[2] - cb[0]) - (rail[5] + cb[3]) * 0.5
			var dz: float = absf(rail[4] - cb[2]) - (rail[7] + cb[5]) * 0.5
			if Vector2(maxf(dx, 0), maxf(dz, 0)).length() >= 0.75: continue
			result.props.erase(pr)
			# The generated path obstacles include 30 cm of padding on each side.
			var obstacles: Array = result.obst[room]
			for i in obstacles.size():
				var obstacle: Array = obstacles[i]
				if obstacle[4] != -1: continue
				var center := Vector2(obstacle[0] + obstacle[1], obstacle[2] + obstacle[3]) * 0.5
				if center.distance_to(Vector2(cb[0], cb[2])) < 0.002:
					obstacles.remove_at(i)
					break
			break
	return result

func _load_lay(l: Dictionary) -> void:
	LAY = _clear_stair_halls(l)
	ROOMS = {}
	for k in l.rooms:
		var r: Array = l.rooms[k]
		ROOMS[k] = [float(r[0]), float(r[1]), float(r[2]), float(r[3]), float(r[4]), float(r[5])]
	room_floor = {}
	for k in l.room_f: room_floor[k] = int(l.room_f[k])
	PORTALS = []
	for pr in l.portals:
		var pts := []
		for q in pr[2]: pts.append(_v(q))
		PORTALS.append([String(pr[0]), String(pr[1]), pts, String(pr[3]) if pr[3] != null else ""])
	stash_pos = _v(l.stash)
	BOT_ROUTE = []
	for w in l.route:
		BOT_ROUTE.append([_v(w[0]), String(w[1]), float(w[2])])

## "basement" / "ground floor" / "2nd floor" / "3rd floor" (+ room type for the HUD)
func _where(room: String) -> String:
	var f: int = room_floor.get(room, 0)
	var fl: String = ["basement", "ground floor", "2nd floor", "3rd floor"][clampi(f + 1, 0, 3)]
	var t := String(LAY.get("room_t", {}).get(room, ""))
	var nice := {"bed": "bedroom", "lab": "lab", "stock": "stock room", "office": "office", "kitchen": "kitchen", "annex": "annex",
		"count": "count room", "base": "basement", "living": "front room", "dining": "middle room", "bath": "bathroom", "shop": "shop"}
	if t == "base" or t == "": return fl
	return "%s, %s" % [nice.get(t, t), fl]

func _lpar(par: String, g: String, room: String) -> Node3D:
	if par == "ext": return exterior
	if par == "room" and rnodes.has(room): return rnodes[room]
	if fgroups.has(g): return fgroups[g]
	return interior

## oriented box a->b (centre line), size (w, th, |b-a|); collision and/or a visual mesh
func obox(par: Node3D, a: Vector3, b: Vector3, w: float, th: float, mat: Material, collide := true, sink := 0.0) -> void:
	var fz: Vector3 = (b - a).normalized()
	var bx: Vector3 = Vector3.UP.cross(fz)
	if bx.length() < 0.01: bx = Vector3.RIGHT
	bx = bx.normalized()
	var by: Vector3 = fz.cross(bx)
	if by.y < 0.0:
		bx = -bx; by = -by
	var xf := Transform3D(Basis(bx, by, fz), (a + b) * 0.5 - by * sink)
	var ln: float = (b - a).length()
	if mat:
		var mi = MeshInstance3D.new(); var bm = BoxMesh.new(); bm.size = Vector3(w, th, ln)
		mi.mesh = bm; mi.material_override = mat; mi.transform = xf
		par.add_child(mi)
	if collide:
		var sb = StaticBody3D.new(); var cs = CollisionShape3D.new(); var bs := BoxShape3D.new()
		bs.size = Vector3(w, th, ln); cs.shape = bs; sb.add_child(cs)
		sb.transform = xf
		par.add_child(sb)

func _build_lay() -> void:
	var l := LAY
	var xa := float(l.X0) - 0.12; var xb := float(l.X1) + 0.12       # t130u on the block: only this house, no fake neighbours / alleys
	for w in l.walls:
		var par := _lpar(String(w[10]), String(w[9]), String(w[12]))
		var m = M.get(String(w[6]), M.plaster)
		var w2: float = float(w[3]); var w1: float = float(w[2])
		if inworld:
			if String(w[10]) == "room" and not rnodes.has(String(w[12])): continue
			if w[0] == "x": w1 = maxf(w1, xa); w2 = minf(w2, xb)
			elif float(w[1]) < xa - 0.05 or float(w[1]) > xb + 0.05: continue
			if w[0] == "x" and w2 - w1 < 0.05: continue
		if w[0] == "x": wx(par, float(w[1]), w1, w2, float(w[4]), float(w[5]), m, (w[7] as Array).filter(func(h): return float(h[1]) > w1 and float(h[0]) < w2), float(w[8]), bool(w[11]))
		else: wz(par, float(w[1]), float(w[2]), float(w[3]), float(w[4]), float(w[5]), m, w[7], float(w[8]), bool(w[11]))
	for b in l.boxes:
		var c := Vector3(float(b[2]), float(b[3]), float(b[4])); var sz := Vector3(float(b[5]), float(b[6]), float(b[7]))
		if inworld:
			if String(b[12]) == "room" and not rnodes.has(String(b[0])): continue
			if String(b[12]) == "ext":
				if c.x > xb or c.x < xa: continue
				if c.z > 0.05 and c.y > 6.0 and not bool(b[9]): continue     # t152u: cornice would poke out of the kept real facade
				var bx0: float = maxf(c.x - sz.x * 0.5, xa); var bx1: float = minf(c.x + sz.x * 0.5, xb)
				c.x = (bx0 + bx1) * 0.5; sz.x = bx1 - bx0
		# The 1.2 m cross rail ends on the centre of each side rail. Carry
		# it to the outside faces so the capsule sees a flush corner.
		if b[8] == "rail" and b[9]:
			if is_equal_approx(sz.x, 1.2): sz.x += sz.z
			elif is_equal_approx(sz.z, 1.2): sz.z += sz.x
		var cov := int(b[10])
		if String(b[12]) == "covonly":
			_cov(c, sz, cov == 1, int(b[11])); cover_objs += 1
			continue
		box(_lpar(String(b[12]), String(b[1]), String(b[0])), c, sz, M.get(String(b[8]), M.plaster), bool(b[9]))
		if cov >= 0:
			_cov(Vector3(c.x, c.y - sz.y * 0.5, c.z), sz, cov == 1, int(b[11])); cover_objs += 1
	for r in l.ramps:
		if inworld and String(r[8]) != "" and not rnodes.has(String(r[8])): continue
		var a := Vector3(float(r[0]), float(r[1]), float(r[2])); var b2 := Vector3(float(r[3]), float(r[4]), float(r[5]))
		var vm = M.get(String(r[7]), null) if String(r[7]) != "" else null
		var par: Node3D = rnodes[String(r[8])] if String(r[8]) != "" and rnodes.has(String(r[8])) else (fgroups.get(String(r[9]), interior) as Node3D)
		obox(par, a, b2, float(r[6]), 0.2 if vm == null else 0.12, vm, true, 0.1 if vm == null else 0.06)
	for r in l.orails:
		if inworld: break       # fire-escape steel hangs off the back wall into the real yard: not on the block
		var par2: Node3D = rnodes.get(String(r[9]), exterior)
		obox(par2, Vector3(float(r[0]), float(r[1]), float(r[2])), Vector3(float(r[3]), float(r[4]), float(r[5])), float(r[6]), float(r[7]), M.get(String(r[8]), M.plaster), true)
	for sv in l.stairvis:
		var st = L.place("indoor/in_stairs_up", Vector3(float(sv[0]), float(sv[1]), float(sv[2])), float(sv[3]), false)
		st.scale = Vector3(float(sv[4]), float(sv[5]), float(sv[6]))
		st.get_parent().remove_child(st)
		(fgroups.get(String(sv[7]), interior) as Node3D).add_child(st)
	_build_front_entry()
	for d in l.doors:
		door(String(d[0]), Vector3(float(d[1]), float(d[2]), float(d[3])), float(d[4]), String(d[5]), String(d[6]), float(d[7]), float(d[8]), bool(d[9]))
	for pr in l.props:
		var room := String(pr[0]); var glb := String(pr[1])
		var pos := Vector3(float(pr[2]), float(pr[3]), float(pr[4]))
		var cb = pr[7]
		var a2: Node3D
		if glb == "car_lift":
			a2 = _car_lift(room, pos, float(pr[5]))
		elif glb == "veh_sedan":
			a2 = L.place("veh_sedan", pos, float(pr[5]) + 90.0, false)
			a2.get_parent().remove_child(a2); rnodes[room].add_child(a2)
		elif glb.begins_with("rh_"):
			a2 = L.place(glb, pos, float(pr[5]), cb == null and bool(pr[6]))
			a2.get_parent().remove_child(a2); rnodes[room].add_child(a2)
		else:
			a2 = prop(room, glb, pos, float(pr[5]), cb == null and bool(pr[6]))
		if cb != null:
			var cc := Vector3(float(cb[0]), float(cb[1]), float(cb[2])); var cs := Vector3(float(cb[3]), float(cb[4]), float(cb[5]))
			var sb = StaticBody3D.new(); var sh = CollisionShape3D.new(); var bs := BoxShape3D.new()
			bs.size = cs; sh.shape = bs; sb.add_child(sh)
			sb.position = Vector3(cc.x, cc.y + cs.y * 0.5, cc.z)
			rnodes[room].add_child(sb)
			_cov(cc, cs, bool(cb[6]), int(cb[7])); cover_objs += 1
	for bl in l.bulbs:
		var col := Color(float(bl[4]), float(bl[5]), float(bl[6]))
		var bp := Vector3(float(bl[1]), float(bl[2]), float(bl[3]))
		if bool(bl[9]):
			tv_light = bulb(String(bl[0]), bp, col, float(bl[7]), float(bl[8]), false)
		else:
			bulb(String(bl[0]), bp, col, float(bl[7]), float(bl[8]))
	for wn in l.windows:
		if inworld and (float(wn[0]) > xb or float(wn[0]) < xa): continue
		var a3 = L.place("indoor/in_window_boarded", Vector3(float(wn[0]), float(wn[1]), float(wn[2])), float(wn[3]), false)
		if wn[0] == firing_window.board_x and wn[1] == 1.5 and absf(wn[2]) < 0.2:
			a3.position.x = firing_window.x
			firing_window.boards.append(a3)
		a3.get_parent().remove_child(a3)
		(exterior if String(wn[4]) == "ext" or not rnodes.has(String(wn[4])) else rnodes[String(wn[4])]).add_child(a3)
	for ep in l.eprops:
		var room2 := String(ep[0])
		if inworld and room2 != "annexdoor" and not rnodes.has(room2): continue
		if room2 == "annexdoor":
			var dg = AS.load_glb("assets/env/indoor/%s.glb" % String(ep[1]))
			dg.scale.x = 1.2 / 0.9
			dg.position = Vector3(float(ep[2]), float(ep[3]), float(ep[4])); dg.rotation.y = deg_to_rad(float(ep[5]))
			(rnodes["annex"] if rnodes.has("annex") else exterior).add_child(dg)      # kicked in long ago, hanging open
			continue
		_put(rnodes.get(room2, rnodes["street"]), String(ep[1]), Vector3(float(ep[2]), float(ep[3]), float(ep[4])), float(ep[5]), bool(ep[6]), bool(ep[6]))
	for pk in l.pickups:
		_pk(_v(pk))
	if inworld:
		_lock_dead_doors()
		return
	cover_street_box(Vector3(1.9, 0.08, 2.3), Vector3(1.8, 1.0, 0.35))
	cover_street_box(Vector3(-3.6, 0.08, 2.6), Vector3(1.0, 0.8, 0.9))
	var bk = bulb("backalley", Vector3(1.0, 2.6, -float(l.D) - 0.7), Color(0.6, 0.85, 0.7), 1.2, 6.0, false)
	bk.light_cull_mask = 1 | 2

func _lock_dead_doors() -> void:
	var used := {"front": true}
	for pr in PORTALS:
		if String(pr[3]) != "": used[String(pr[3])] = true
	for d in doors:
		if not used.has(d.name):
			d["locked"] = true
			if d.open:
				d.open = false; d.ang = 0.0; d.target = 0.0; (d.piv as Node3D).rotation.y = d.base

## t109u chop shop: two-post car lift with a stripped sedan up on the arms (collision = the layout's cover box)
func _car_lift(room: String, pos: Vector3, rdeg: float) -> Node3D:
	var n := Node3D.new(); rnodes[room].add_child(n)
	n.position = pos; n.rotation_degrees.y = rdeg
	var y := Color(0.85, 0.65, 0.1); var g := Color(0.22, 0.23, 0.25)
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.15, 1.15]:
		_pbox(n, Vector3(sx, 1.3, 0), Vector3(0.24, 2.6, 0.3), y, 0.6, 0.0, 0.0, st)
		_pbox(n, Vector3(sx * 0.55, 1.62, 0), Vector3(1.05, 0.08, 0.16), g, 0.5, 0.0, 0.0, st)
		_pbox(n, Vector3(sx * 0.55, 1.62, 1.2), Vector3(0.16, 0.08, 1.4), g, 0.5, 0.0, 0.0, st)
		_pbox(n, Vector3(sx * 0.55, 1.62, -1.2), Vector3(0.16, 0.08, 1.4), g, 0.5, 0.0, 0.0, st)
	_pbox(n, Vector3(0, 2.62, 0), Vector3(2.6, 0.12, 0.3), y, 0.6, 0.0, 0.0, st)
	_pbox(n, Vector3(0, 0.02, 1.9), Vector3(1.2, 0.04, 0.6), Color(0.08, 0.08, 0.09), 0.9, 0.0, 0.0, st)     # oil stain
	_merged(n, st)
	var car = L.place("veh_sedan", pos + Vector3(0, 1.68, 0), rdeg + 90.0, false)
	car.get_parent().remove_child(car); n.add_child(car)
	car.position = Vector3(0, 1.68, 0); car.rotation_degrees = Vector3(0, 90.0, 0)
	return n

## crew looks + guns by tier (same flavour as the original house: corner crews carry Glocks, the HQ crews FALs)
func _lay_kit(tier: int, arch: String, i: int) -> Array:
	if arch == "heavy": return ["enemy_jacket", "mp5"]
	if mtype == "chop_shop":       # t109u: chop crews carry long guns
		if arch == "rifleman": return ["v3_ka_guard", "fn_fal" if tier >= 3 and i % 2 == 0 else "mp5"]
		return ["enemy_jacket", "mp5"]
	match tier:
		1: return ["enemy_hoodie", "glock17"]
		2:
			if arch == "rifleman": return ["v3_ka_guard", "mp5"]
			return ["enemy_cap", "mp5" if arch == "rusher" else "glock17"]
		3:
			if arch == "rifleman": return ["v3_ka_guard", "mp5"]
			if arch == "rusher": return ["enemy_hoodie", "mp5"]
			return ["enemy_jacket", "glock17"]
		4:
			if arch == "rifleman": return ["v3_ka_guard", "fn_fal" if i % 3 == 0 else "mp5"]
			if arch == "rusher": return ["enemy_hoodie", "mp5"]
			return ["enemy_cap", "glock17"]
	if arch == "rifleman": return ["enemy_jacket", "fn_fal" if i % 2 == 0 else "mp5"]
	if arch == "rusher": return ["enemy_hoodie", "mp5"]
	return ["v3_ka_guard", "glock17"]

func _spawn_lay(zone := 0) -> void:
	var tier := int(LAY.tier)
	var dead := {}
	for i in cfg.get("dead", []): dead[int(i)] = true
	for g in LAY.guards:
		# Keep closed floors out of combat, including blast damage through walls.
		if mtype == "players_club" and g[1] not in CLUB.ZONES[zone]: continue
		var i := int(g[0])
		if dead.has(i): continue
		var arch := String(g[2])
		var kit := _lay_kit(tier, arch, i)
		var pos := Vector3(float(g[3]), float(g[4]), float(g[5]))
		if inworld and not room_floor.has(String(g[1])): continue     # alley lookouts: no fake alley on the real block
		var patrol := []
		for q in g[9]: patrol.append(G(_v(q)))
		var n = L.spawn_npc(kit[0], kit[1], "enemy", arch, G(pos), float(g[6]) + fyaw, patrol)
		n.raid_npc = inworld
		n.post = G(pos)
		if patrol.is_empty(): n.state = n.S.IDLE
		if bool(g[8]): n.flank = true
		guards.append(n)
		gi_of[n] = i
		if bool(g[7]):
			hvt = n
			var hp: float = [220.0, 240.0, 260.0, 280.0, 300.0][clampi(tier, 1, 5) - 1]
			if mtype == "players_club":
				hp = 360.0
				hvt.armor = 35.0
			hvt.hp = hp; hvt.max_hp = hp
	if traps: traps.spawn_dogs()
	print("RAIDSPAWN %s T%d layout=%s (%s) guards=%d/%d dead=%s hvt=%s" % [cfg.get("id", "?"), tier, LAY.ver, LAY.name, guards.size(), LAY.guards.size(), str(dead.keys()), str(hvt != null)])

func _hitname(h: Dictionary) -> String:
	var c = h.get("collider")
	if c == null: return "?"
	var n: Node = c
	var path := []
	for i in 3:
		if n == null: break
		path.push_front(String(n.name)); n = n.get_parent()
	return "/".join(path) + "@" + str((c as Node3D).global_position.snapped(Vector3(0.01, 0.01, 0.01)))

# ---------------------------------------------------------------- t92u layout audit (--raidaudit): reachability + collision
var _au_f := 0
var _au := {}
func _audit_tick() -> void:
	_au_f += 1
	if _au_f == 6:
		for d in doors:          # every door open (as the player / AI would leave them)
			d.ang = float(d.swing) * deg_to_rad(98.0); d.target = d.ang; d.open = true
			(d.piv as Node3D).rotation.y = d.base + d.ang
		return
	if _au_f != 10: return
	var space = L.get_world_3d().direct_space_state
	var ex := []
	for n in L.npcs: ex.append(n.get_rid())
	ex.append(L.player.get_rid())
	var issues := []
	# 1. every room reachable from the street through the portal graph
	var seen := {"street": true}; var q := ["street"]
	while q.size() > 0:
		var r = q.pop_front()
		for e in adj.get(r, []):
			if not seen.has(e[0]): seen[e[0]] = true; q.append(e[0])
	for k in ROOMS:
		if not seen.has(k): issues.append("room %s unreachable" % k)
	# 2. guards: in their room, capsule free, standing on a floor
	var cap := CapsuleShape3D.new(); cap.radius = 0.3; cap.height = 1.7
	var gq := PhysicsShapeQueryParameters3D.new(); gq.shape = cap; gq.collision_mask = 1; gq.exclude = ex
	var gl := []
	for g in (LAY.guards if not LAY.is_empty() else []):
		var pos := Vector3(float(g[3]), float(g[4]), float(g[5]))
		var rn := room_of(pos + Vector3(0, 0.1, 0))
		if rn != String(g[1]): issues.append("guard %d in %s, expected %s" % [int(g[0]), rn, g[1]])
		gq.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0, 1.0, 0))
		var hits = space.intersect_shape(gq, 4)
		if hits.size() > 0: issues.append("guard %d capsule overlaps %s at %s" % [int(g[0]), _hitname(hits[0]), str(pos)])
		var rq = PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.6, 0), pos - Vector3(0, 0.6, 0), 1, ex)
		if space.intersect_ray(rq).is_empty(): issues.append("guard %d has no floor under him" % int(g[0]))
		gl.append([int(g[0]), String(g[1]), rn])
	# 3. portal paths: a 0.26 m sphere at knee (0.55), chest (1.1) and head (1.55) height sweeps every portal segment
	var sph := SphereShape3D.new(); sph.radius = 0.26
	var sq := PhysicsShapeQueryParameters3D.new(); sq.shape = sph; sq.collision_mask = 1; sq.exclude = ex
	var nseg := 0
	for pi_ in PORTALS.size():
		var pts: Array = PORTALS[pi_][2]
		for k in pts.size() - 1:
			var a: Vector3 = pts[k]; var b: Vector3 = pts[k + 1]
			for hh in ([0.55, 1.1, 1.55] if abs(b.y - a.y) < 0.3 else [0.95, 1.25, 1.55]):
				sq.transform = Transform3D(Basis.IDENTITY, a + Vector3(0, hh, 0))
				sq.motion = b - a
				var res = space.cast_motion(sq)
				nseg += 1
				if res.size() > 0 and res[0] < 0.999:
					issues.append("portal %s->%s seg %d blocked at h%.2f (%.0f%%)" % [PORTALS[pi_][0], PORTALS[pi_][1], k, hh, res[0] * 100.0])
	# 4. bot route + clear points free, and each clear point reachable (room known)
	var cap2 := CapsuleShape3D.new(); cap2.radius = 0.28; cap2.height = 1.6
	var rq2 := PhysicsShapeQueryParameters3D.new(); rq2.shape = cap2; rq2.collision_mask = 1; rq2.exclude = ex
	for w in BOT_ROUTE:
		var p: Vector3 = w[0]
		if p.z > 0.5: continue
		rq2.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
		var rh = space.intersect_shape(rq2, 1)
		if rh.size() > 0: issues.append("route point %s blocked by %s" % [str(p), _hitname(rh[0])])
		if room_of(p + Vector3(0, 0.1, 0)) == "street" and p.z < -0.3: issues.append("route point %s outside every room" % str(p))
	# 5. squad sector points
	if not LAY.is_empty():
		for k in ["choi", "miller"]:
			var p2 := _v(LAY.sectors[k])
			rq2.transform = Transform3D(Basis.IDENTITY, p2 + Vector3(0, 0.95, 0))
			if space.intersect_shape(rq2, 1).size() > 0: issues.append("squad sector %s blocked" % k)
	# 6. cover spots usable
	var cov_ok := 0
	for c in L.cover_list:
		if L.cover_ok(c): cov_ok += 1
	_au = {"id": cfg.get("id", "?"), "layout": LAY.get("name", "orig"), "ver": LAY.get("ver", "orig"), "rooms": ROOMS.size(),
		"portals": PORTALS.size(), "segments_swept": nseg, "guards": guards.size(), "guard_rooms": gl, "doors": doors.size(),
		"cover_objects": cover_objs, "cover_spots": L.cover_list.size(), "cover_spots_free": cov_ok, "route_points": BOT_ROUTE.size(),
		"issues": issues, "ok": issues.is_empty()}
	var f = FileAccess.open(ProjectSettings.globalize_path("res://shots/raidaudit_%s.json" % cfg.get("id", "x")), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_au, "  ")); f.close()
	print("RAIDAUDIT %s %s ok=%s rooms=%d portals=%d segs=%d guards=%d cover=%d/%d issues=%d" % [_au.id, _au.layout, str(_au.ok), _au.rooms, _au.portals, nseg, guards.size(), cov_ok, L.cover_list.size(), issues.size()])
	for it in issues: print("   AUDIT-ISSUE ", it)
	L.get_tree().quit()

## t130u test hook (--floorprobe): drop rays every 0.3 m over every indoor room + the cut-out footprint. A miss that
## finds nothing for 12 m below = a fall-forever hole (VOID); a miss that lands on a lower floor = stairwell (drop).
var _fp_done := false
func _floor_probe() -> void:
	_fp_done = true
	var space = L.get_world_3d().direct_space_state
	var ex := []
	for n in L.npcs: ex.append(n.get_rid())
	ex.append(L.player.get_rid())
	var voids := []; var drops := 0; var n := 0
	var areas := []
	for k in ROOMS:
		if k in OUTSIDE and inworld: continue
		var r: Array = ROOMS[k]
		areas.append([k, r[0], r[1], r[2], r[3], float(r[4]) + 1.4])
	# the strip from the facade out to the street (on the block its ground was cut round the house footprint)
	areas.append(["frontstrip", -2.5, 3.5, 0.0, 3.0, 0.0])
	for a in areas:
		var x: float = float(a[1]) + 0.15
		while x < float(a[2]) - 0.1:
			var z: float = float(a[3]) + 0.15
			while z < float(a[4]) - 0.1:
				var fy: float = a[5]
				var top := G(Vector3(x, fy + 1.0, z))
				var hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 2.6, 0), 1, ex))
				n += 1
				if hit.is_empty():
					var h2 = space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 14.0, 0), 1, ex))
					if h2.is_empty(): voids.append([a[0], snappedf(x, 0.01), snappedf(fy, 0.01), snappedf(z, 0.01)])
					else: drops += 1
				z += 0.3
			x += 0.3
	print("FLOORPROBE %s type=%s inworld=%s rays=%d voids=%d stairwell_drops=%d" % [cfg.get("id", "?"), mtype if mtype != "" else "rowhouse", str(inworld), n, voids.size(), drops])
	for i in mini(voids.size(), 12): print("   VOID ", voids[i])
	if L.main.args.has("floorprobe_quit"): L.get_tree().quit()

## t130u walk test (--floorwalk): the real player capsule is dropped 0.3 m above the floor every 0.6 m over every indoor room
## and lets physics run; then it walks each room's long axis with the move input. Any end height > 1.2 m under that floor = FALL.
var _fw_done := false
func _floor_walk() -> void:
	_fw_done = true
	var pl = L.player
	L.god = true
	var pts := []
	for k in ROOMS:
		if k in OUTSIDE: continue
		var r: Array = ROOMS[k]
		var fy: float = float(r[4]) + 1.4
		var x: float = float(r[0]) + 0.35
		while x < float(r[1]) - 0.3:
			var z: float = float(r[2]) + 0.35
			while z < float(r[3]) - 0.3:
				pts.append([k, x, fy, z]); z += 0.6
			x += 0.6
	var falls := 0; var blocked := 0; var miny := 1e9; var ok := 0
	for q in pts:
		pl.global_position = G(Vector3(q[1], float(q[2]) + 0.3, q[3])); pl.velocity = Vector3.ZERO
		pl.reset_physics_interpolation()
		for i in 4: await L.get_tree().physics_frame
		var ly: float = lp(pl).y
		miny = minf(miny, ly - float(q[2]))
		if ly < float(q[2]) - 1.2:
			falls += 1
			if falls <= 8: print("   FALL at ", q, " -> y=", snappedf(ly, 0.01))
		else: ok += 1
	print("FLOORWALK %s type=%s drops=%d stood=%d falls=%d min_dy=%.2f" % [cfg.get("id", "?"), mtype if mtype != "" else "rowhouse", pts.size(), ok, falls, miny])
	# continuous walk: hold forward for 3 s down the middle of every ground / upper room along z
	var wf := 0
	for k in ROOMS:
		if k in OUTSIDE: continue
		var r: Array = ROOMS[k]
		var fy: float = float(r[4]) + 1.4
		pl.global_position = G(Vector3((float(r[0]) + float(r[1])) * 0.5, fy + 0.2, float(r[3]) - 0.4)); pl.velocity = Vector3.ZERO
		pl.yaw = fyaw; pl.snap_face(); pl.reset_physics_interpolation()
		var t0 := 0
		Input.action_press("fwd")
		while t0 < 50:
			t0 += 1
			await L.get_tree().physics_frame
			if lp(pl).y < fy - 1.2: wf += 1; print("   WALKFALL ", k, " ", lp(pl)); break
		Input.action_release("fwd")
	print("FLOORWALK_RUN %s rooms_walked=%d walk_falls=%d" % [cfg.get("id", "?"), ROOMS.size(), wf])
	if L.main.args.has("floorprobe_quit"): L.get_tree().quit()

## test hook (--raidtp=x,y,z,yaw_deg[,pitch_deg]): drop the player inside the house (screenshots / perf of one room)
var _tp_done := false
func _raid_tp() -> void:
	_tp_done = true
	var a: PackedStringArray = String(L.main._arg("raidtp")).split(",")
	var pl = L.player
	pl.global_position = G(Vector3(float(a[0]), float(a[1]) + 0.05, float(a[2])))      # house frame -> block (t130u)
	pl.yaw = deg_to_rad(float(a[3])) + (fyaw if inworld else 0.0); pl.snap_face()
	if a.size() > 4: pl.pitch = deg_to_rad(float(a[4]))
	pl.reset_physics_interpolation()
	_enter("")
	for i in L.squad.size():
		var off := Basis(Vector3.UP, pl.yaw) * Vector3(0.8 * (i * 2 - 1), 0, 0.2)
		L.squad[i].global_position = pl.global_position + off if not L.main.args.has("tpnosquad") else G(stack_pts[i] + Vector3(0, 0.02, 2.0))
		L.squad[i].reset_physics_interpolation()
	crumbs = [lp(pl)]

# ---------------------------------------------------------------- t92u in-room detours (layout houses)
## rooms are not empty boxes: furniture + stairwells sit between a guard's post and the doorway he wants. The layout
## lists every in-room obstacle (padded by a capsule radius) and a hub per room with clear straight legs to all of the
## room's doorways; a blocked straight move goes via the hub, or round the corner of whatever is in the way.
func _seg_hits(a: Vector2, b: Vector2, r: Array) -> bool:
	var d := b - a
	var t0 := 0.0; var t1 := 1.0
	for ax in 2:
		var p: float = a.x if ax == 0 else a.y
		var dd: float = d.x if ax == 0 else d.y
		var lo := float(r[0 if ax == 0 else 2]); var hi := float(r[1 if ax == 0 else 3])
		if abs(dd) < 1e-6:
			if p <= lo or p >= hi: return false
		else:
			var ta := (lo - p) / dd; var tb := (hi - p) / dd
			if ta > tb:
				var tt := ta; ta = tb; tb = tt
			t0 = max(t0, ta); t1 = min(t1, tb)
			if t0 >= t1: return false
	return true

func _in_r(p: Vector2, r: Array) -> bool:
	return p.x > float(r[0]) and p.x < float(r[1]) and p.y > float(r[2]) and p.y < float(r[3])

## standing inside an obstacle's capsule padding (pressed up against it): test against the bare obstacle instead
func _core(o: Array) -> Array:
	return [float(o[0]) + 0.27, float(o[1]) - 0.27, float(o[2]) + 0.27, float(o[3]) - 0.27, o[4]]

func _blocks(a: Vector2, b: Vector2, o: Array) -> bool:
	if _in_r(b, o): return false
	if _in_r(a, o):
		var c := _core(o)
		if c[0] >= c[1] or c[2] >= c[3] or _in_r(a, c): return false
		return _seg_hits(a, b, c)
	return _seg_hits(a, b, o)

func _leg_free(obs: Array, a: Vector2, b: Vector2, skip: int) -> bool:
	for o in obs:
		if skip >= 0 and int(o[4]) == skip: continue
		if _blocks(a, b, o): return false
	return true

func _detour(room: String, from: Vector3, t: Vector3, skip: int) -> Vector3:
	if LAY.is_empty(): return t
	var obs: Array = LAY.get("obst", {}).get(room, [])
	if obs.is_empty(): return t
	var a := Vector2(from.x, from.z); var b := Vector2(t.x, t.z)
	if a.distance_to(b) < 0.05: return t
	# standing in (or over) a stairwell we are not meant to use: leave it by the end of the flight we are level with,
	# never by walking along the ramp (that walks you back down / off the landing)
	for o in obs:
		var tg := int(o[4])
		if tg < 0 or tg == skip or tg >= PORTALS.size() or not _in_r(a, o) or _in_r(b, o): continue
		var sp: Array = PORTALS[tg][2]
		var e: Vector3 = sp[0] if abs(sp[0].y - from.y) < abs(sp[sp.size() - 1].y - from.y) else sp[sp.size() - 1]
		if Vector2(e.x, e.z).distance_to(a) > 0.4: return e
	var blk = null; var bt := 1e9

	for o in obs:
		if skip >= 0 and int(o[4]) == skip: continue
		if _blocks(a, b, o):
			var dd := a.distance_to(Vector2((float(o[0]) + float(o[1])) * 0.5, (float(o[2]) + float(o[3])) * 0.5))
			if dd < bt: bt = dd; blk = o
	if blk == null: return t
	# candidates: the room hub (clear legs to every doorway) or a corner of the blocker; take the cheaper total path so a
	# bot past the hub never turns back to it
	var hub = LAY.get("hubs", {}).get(room)
	var hbest = null; var hc := 1e9
	if hub != null:
		var h := Vector2(float(hub[0]), float(hub[2]))
		if a.distance_to(h) > 0.35 and _leg_free(obs, a, h, skip):
			hbest = Vector3(h.x, float(hub[1]), h.y)
			hc = a.distance_to(h) + h.distance_to(b) + (0.0 if _leg_free(obs, h, b, skip) else 3.0)
	# round the corner of the blocking rect that is reachable from here and shortest overall
	var x0 := float(blk[0]) - 0.15; var x1 := float(blk[1]) + 0.15; var z0 := float(blk[2]) - 0.15; var z1 := float(blk[3]) + 0.15
	var inner: Array = _core(blk) if _in_r(a, blk) else [float(blk[0]) + 0.03, float(blk[1]) - 0.03, float(blk[2]) + 0.03, float(blk[3]) - 0.03, -1]
	var best := t; var bc := 1e9
	for c: Vector2 in [Vector2(x0, z0), Vector2(x0, z1), Vector2(x1, z0), Vector2(x1, z1)]:
		if a.distance_to(c) < 0.2: continue
		if _seg_hits(a, c, inner): continue
		var r: Array = ROOMS.get(room, [])
		if r.size() > 3 and (c.x < float(r[0]) + 0.25 or c.x > float(r[1]) - 0.25 or c.y < float(r[2]) + 0.25 or c.y > float(r[3]) - 0.25): continue
		var cost := a.distance_to(c) + c.distance_to(b)
		if cost < bc: bc = cost; best = Vector3(c.x, from.y, c.y)
	if hbest != null and (hc <= bc + 0.5 or bc >= 1e8): return hbest
	return best

# ---------------------------------------------------------------- t130u seamless on-block raid glue
var result_sent := false
var _leave_t := 0.0
var beacon: Node3D = null

## host / single-player: the house is cleared (or failed) -> apply it to the block right away (main.raid_result)
func _world_result(res: Dictionary) -> void:
	if result_sent or netc: return
	result_sent = true
	Engine.time_scale = 1.0
	L.main.raid_result(res)

func _out(p: Vector3) -> bool:
	return p.z > 2.6 and p.y < 1.5 and room_of(p) == "street"

## breach fires from the stoop right away; the house closes up again once everybody is back out on the street
var _been_in := false

func _inworld_tick(real_dt: float) -> void:
	# A solo wipe waits for Restart. Closing on the walk-out timer instead
	# would remove the floor under the player and bypass _raid_down_out().
	if L.finished: return
	if cfg_t > 0.15 and phase == 1 and breach_stage == 0 and not cfg.has("fired") and not coop:
		cfg.fired = true
		if String(cfg.get("how", "BREACH")) == "KICK": kick_door(door_by[edoor], L.player.global_position)
		elif cfg.get("how") == "QUIET": use(door_center(door_by[edoor]), true)
		elif edoor != "front": use(G(front_door_pos + Vector3.FORWARD * 0.65))
		else: use(L.player.global_position)
	if cfg_left: return
	if phase < 2:
		# Backing away from an uncommitted front-door peek leaves the raid.
		if edoor == "front" and door_by.front.ajar and not coop and lp(L.player).distance_to(front_door_pos) > 7.0 and _out(lp(L.player)):
			cfg_left = true
			L.main.exit_raid({"id": cfg.id, "cleared": false, "dead": dead_idx()})
		return
	var lpp := lp(L.player)
	var far: bool = Vector2(lpp.x, lpp.z).length() > 45.0
	if not _been_in and lpp.z < -0.4 and not _out(lpp): _been_in = true      # leaving only counts once you've actually gone in
	if not _been_in and not far: return
	if not (_out(lpp) or far or L.player.dead): _leave_t = 0.0; return
	if coop and L.net and L.net.coop_live():
		for pp in L.net.puppet_list():
			var q := lp(pp)
			if pp.has_data and not pp.dead and not (_out(q) or Vector2(q.x, q.z).length() > 45.0):
				_wait_t -= real_dt
				if _wait_t <= 0.0:
					_wait_t = 4.0
					_say("WAITING ON %s - BOTH OUT ON THE STREET TO LEAVE" % L.net.partner.to_upper(), 2.5)
				return
	_leave_t += real_dt
	if _leave_t < 0.6 and not far: return
	cfg_left = true
	L.main.exit_raid({"id": cfg.id, "cleared": false, "dead": dead_idx()})

## glowing objective arrow over the stash / register cash / VIN book (both players build their own)
func _beacon_tick() -> void:
	if beacon == null:
		beacon = preload("res://scripts/game/objmark.gd").make(1.35, 0.03)
		L.add_child(beacon)
		beacon.global_position = G(stash_pos)
		beacon.rotation.y = fyaw
	var show := phase >= 1 and phase < 3 and not secured and not failed
	if job:
		beacon.global_position = G(job.target() if show else stash_pos)
		if mtype == "hvt" and not job.target_down: show = false
		if mtype == "players_club" and job.left > 0: show = false
	beacon.visible = show or (extracting and not on_roof(lp(L.player)))

## everything this house put into the open world goes again: rooms, crew, dogs, cover spots, its ammo crates
func teardown() -> void:
	Engine.time_scale = 1.0
	L.stealth.leave_house()
	for n in guards:
		if is_instance_valid(n):
			L.npcs.erase(n)
			n.queue_free()
	guards.clear(); hvt = null
	for s2 in L.squad: s2.collision_layer = 2
	if L.cover_list.size() > cov0: L.cover_list.resize(cov0)
	var keep: Array = []
	for i in L.pickups.size():
		var pk = L.pickups[i]
		if pk[3] in my_pk:
			if is_instance_valid(pk[0]): (pk[0] as Node3D).queue_free()
			if L.net and L.net.is_host(): L.net.pickup_gone(pk[3])
		else: keep.append(pk)
	L.pickups = keep
	for nd in [interior, exterior, _pw, beacon]:
		if nd != null and is_instance_valid(nd): nd.queue_free()
	_pw = null; beacon = null
	if not base_env.is_empty():
		L.env.fog_density = float(base_env.fog); L.env.ambient_light_color = base_env.amb_c; L.env.ambient_light_energy = float(base_env.amb_e)
	L.indoor_k = 0.0
	L.hud.flash_a = 0.0
	L.hud.objective = prior_objective
	L.hud.prompt = ""
	queue_free()
var my_pk: Array = []
func _pk(p: Vector3) -> void:
	L._pickup(G(p), "ammo_crate")
	my_pk.append(L.pickups[-1][3])
