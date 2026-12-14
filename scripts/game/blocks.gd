## AF-7 block data layer: every block of the map with id, tier, status, district, kind (+ discovery / POIs).
## Status: "occupied" (all, Phase 1A) | "contested" | "liberated" | "restored" (strongholds/liberation = Phase 1B).
extends RefCounted

const CELL := 96.0
var list: Array = []          # block dicts from world.json
var by_id := {}
var polys := {}               # id -> PackedVector2Array (largest part)
var parts := {}               # id -> [PackedVector2Array] (all curb parcels: little streets split a block)
var grid := {}                # "i,j" -> [ids]
var status := {}              # id -> String
var seen := {}                # id -> true (discovered on the territory map)
var pois: Array = []          # [{p: Vector2, found: bool}]
var cur := ""
var tri_ok := {}              # id -> polygon triangulates (map fill)
# 1A.3 street banner: real OSM street centrelines, bucketed per cell
var sgrid := {}               # "i,j" -> [[a: Vector2, b: Vector2, name]]
var wide := {}                # street name -> half width (m)
var street := ""              # current street / intersection label
var bounds := PackedVector2Array()

func setup(W: Dictionary) -> void:
	list = W.blocks
	for b in list:
		var id: String = b.id
		by_id[id] = b
		var pv := PackedVector2Array()
		for p in b.poly: pv.append(Vector2(p[0], p[1]))
		polys[id] = pv
		parts[id] = []
		for part in b.get("parts", [b.poly]):
			var qv := PackedVector2Array()
			for p in part: qv.append(Vector2(p[0], p[1]))
			if not Geometry2D.triangulate_polygon(qv).is_empty(): parts[id].append(qv)
		tri_ok[id] = not Geometry2D.triangulate_polygon(pv).is_empty()
		status[id] = b.get("status", "occupied")
		var r = Rect2(pv[0], Vector2.ZERO)
		for qv in parts[id]:
			for q in qv: r = r.expand(q)
		for i in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			for j in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
				var k = "%d,%d" % [i, j]
				if not grid.has(k): grid[k] = []
				grid[k].append(id)
	for p in W.pois:
		pois.append({"p": Vector2(p[0], p[1]), "found": false})
	wide = W.get("wide", {})
	for p in W.get("bounds", []): bounds.append(Vector2(p[0], p[1]))
	for st in W.get("streets", []):
		var pts: Array = st.pts
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1]); var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var r := Rect2(a, Vector2.ZERO).expand(b).grow(12.0)
			for ci in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
				for cj in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
					var k := "%d,%d" % [ci, cj]
					if not sgrid.has(k): sgrid[k] = []
					sgrid[k].append([a, b, String(st.name)])

## street (or "X & Y" intersection) under p; "" on a sidewalk mid-block far from any centreline
func street_at(p: Vector2) -> String:
	var best := {}      # name -> distance
	for seg in sgrid.get("%d,%d" % [floori(p.x / CELL), floori(p.y / CELL)], []):
		var q := Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])
		var d := p.distance_to(q)
		var nm: String = seg[2]
		if d < best.get(nm, 1e9): best[nm] = d
	var names := []
	for nm in best:
		var half: float = float(wide.get(nm, 4.0))
		if best[nm] < half + 4.5: names.append([best[nm] - half, nm])
	if names.is_empty(): return ""
	names.sort_custom(func(x, y): return x[0] < y[0])
	if names.size() >= 2 and names[1][0] < 3.5:
		var a: String = names[0][1]
		var b: String = names[1][1]
		if b.ends_with("Ave") and not a.ends_with("Ave"):     # "Kensington Ave & Allegheny Ave", avenues first
			var t := a
			a = b
			b = t
		return "%s & %s" % [a, b]
	return names[0][1]

func block_at(p: Vector2) -> String:
	for id in grid.get("%d,%d" % [floori(p.x / CELL), floori(p.y / CELL)], []):
		for qv in parts[id]:
			if Geometry2D.is_point_in_polygon(p, qv):
				return id
	return ""

## street position -> nearest block (for "you are on the K-xxx frontage")
func nearest(p: Vector2) -> String:
	var best := ""; var bd := 1e9
	for di in [-1, 0, 1]:
		for dj in [-1, 0, 1]:
			for id in grid.get("%d,%d" % [floori(p.x / CELL) + di, floori(p.y / CELL) + dj], []):
				var c: Array = by_id[id].c
				var d = p.distance_to(Vector2(c[0], c[1]))
				if d < bd: bd = d; best = id
	return best

## marks blocks/POIs near the player as discovered; returns a banner for a new district or POI
func discover(p: Vector2) -> String:
	var msg := ""
	var id := block_at(p)
	if id == "": id = nearest(p)
	if id != cur and id != "":
		if cur == "" or by_id[cur].district != by_id[id].district:
			msg = by_id[id].district.to_upper()
		cur = id
	for di in [-1, 0, 1]:
		for dj in [-1, 0, 1]:
			for bid in grid.get("%d,%d" % [floori(p.x / CELL) + di, floori(p.y / CELL) + dj], []):
				if seen.has(bid): continue
				var c: Array = by_id[bid].c
				if p.distance_to(Vector2(c[0], c[1])) < 70.0 or bid == id:
					seen[bid] = true
	for q in pois:
		if not q.found and p.distance_to(q.p) < 30.0:
			q.found = true
			msg = "POINT OF INTEREST FOUND"
	return msg

## t98u co-op: the host marks blocks the partner walks past as discovered (no banner / no current-block change)
func mark_seen(p: Vector2) -> void:
	for di in [-1, 0, 1]:
		for dj in [-1, 0, 1]:
			for bid in grid.get("%d,%d" % [floori(p.x / CELL) + di, floori(p.y / CELL) + dj], []):
				if seen.has(bid): continue
				var c: Array = by_id[bid].c
				if p.distance_to(Vector2(c[0], c[1])) < 70.0: seen[bid] = true

func counts() -> Dictionary:
	var r = {"total": list.size(), "liberated": 0, "occupied": 0, "discovered": seen.size(), "pois": pois.size(), "pois_found": 0, "tiers": {}}
	for id in status:
		if status[id] == "liberated" or status[id] == "restored": r.liberated += 1
		else: r.occupied += 1
	for q in pois:
		if q.found: r.pois_found += 1
	var dist := {}
	for b in list:
		var d: String = b.district
		if not dist.has(d): dist[d] = [0, 0.0]
		dist[d][0] += 1; dist[d][1] += float(b.tier)
	r["districts"] = dist
	r["pct"] = 100.0 * r.liberated / max(1, r.total)
	return r

func to_save() -> Dictionary:
	var f: Array = []
	for i in pois.size():
		if pois[i].found: f.append(i)
	return {"status": status, "seen": seen.keys(), "pois_found": f}

func from_save(d: Dictionary) -> void:
	var st: Dictionary = d.get("status", {})
	for id in st:
		if status.has(id): status[id] = st[id]
	seen.clear()
	for id in d.get("seen", []): seen[id] = true
	for i in d.get("pois_found", []):
		if int(i) < pois.size(): pois[int(i)].found = true
