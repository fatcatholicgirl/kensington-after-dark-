"""t92u: expand tools/layout_specs.py into data/raid_layouts.json - every wall, slab, stair, door, prop, cover box, bulb,
nav portal, guard post and the verification bot route for each Hong Shing row house. raid.gd only interprets the result.
Also validates the plans (tiling, openings, stair clearances, reachability, nothing placed in a doorway / stair lane /
nav corridor, guards in free floor) and exits non-zero on any problem.   python3 tools/build_layouts.py
"""
import json, math, random, hashlib, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from layout_specs import SPECS, X0

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CREW = [8, 10, 12, 15, 18]
def fy(f): return -2.8 if f == -1 else 3.0 * f
def yrange(f): return {-1: [-4.0, -1.4], 0: [-1.4, 1.5], 1: [1.5, 4.5], 2: [4.5, 7.5]}[f]
def grp(f): return "f%d" % f
def r2(v): return round(v, 3)
def v3(x, y, z): return [r2(x), r2(y), r2(z)]

# glb: (w, h, d, cover 'low'/'high'/None, off_z, trimesh_collide)  (footprint before rotation; local -z = back)
PROPS = {
 "in_dresser": (1.0, 0.9, 0.45, "low", 0.0, False), "in_boxes": (0.8, 0.9, 0.8, "low", 0.0, False),
 "in_couch": (2.0, 0.87, 0.85, "low", 0.0, False), "in_table_flip": (1.2, 0.8, 0.65, "low", 0.29, False),
 "in_counter": (2.4, 0.92, 0.6, "low", 0.0, False), "in_fridge": (0.72, 1.7, 0.7, "high", 0.0, False),
 "in_washer": (0.7, 0.86, 0.7, "low", 0.0, False), "in_bedframe": (2.0, 0.55, 1.0, "low", 0.0, False),
 "in_wardrobe": (1.0, 1.9, 0.55, "high", 0.0, False), "in_shelf": (1.2, 1.8, 0.4, "high", 0.0, False),
 "in_furnace": (0.95, 2.6, 0.8, "high", 0.0, False), "in_rubble": (0.9, 0.55, 0.8, "low", 0.0, False),
 "in_stash_table": (1.4, 0.92, 0.8, "low", 0.0, False), "rh_crate_wood": (0.9, 0.75, 0.9, "low", 0.0, False),
 "in_tv_crate": (0.9, 0.6, 0.5, None, 0.0, True), "in_coffee_table": (1.0, 0.45, 0.6, None, 0.0, True),
 "in_chair": (0.55, 0.9, 0.55, None, 0.0, True), "in_lamp": (0.4, 1.5, 0.4, None, 0.0, False),
 "in_trash": (0.6, 0.4, 0.6, None, 0.0, False), "in_mattress": (2.0, 0.2, 1.0, None, 0.0, False),
 "barricade": (1.7, 1.05, 0.45, "low", 0.0, False), "sandbags": (1.3, 0.95, 0.6, "low", 0.0, False),
 "pillar": (0.55, 2.65, 0.55, "high", 0.0, False),
 # t109u chop shop: procedural car lift (posts = high cover, car up on the arms) + a stripped sedan on the floor (low cover)
 "car_lift": (2.5, 2.6, 4.9, "high", 0.0, False), "veh_sedan": (4.7, 1.42, 1.9, "low", 0.0, False),
}
DECOR = {"in_lamp", "in_trash", "in_mattress"}
# t160u CQB cover pass (spec key "cqb": 0 off / 1 / 2): extra cover-capable pieces per room type, tried after the room's
# normal furniture. "center" pieces make the islands you fight around (flipped tables, kitchen islands, shelf aisles, crates).
CQB = {
 "living": [("in_table_flip", "center"), ("in_couch", "center"), ("rh_crate_wood", "center"), ("in_boxes", "wall"), ("in_dresser", "wall"), ("in_table_flip", "center")],
 "dining": [("in_table_flip", "center"), ("rh_crate_wood", "center"), ("in_boxes", "center"), ("in_shelf", "wall"), ("in_dresser", "wall"), ("in_table_flip", "center")],
 "kitchen": [("in_counter", "center"), ("in_table_flip", "center"), ("in_boxes", "wall"), ("in_fridge", "wall"), ("rh_crate_wood", "center")],
 "bed": [("in_dresser", "center"), ("in_boxes", "center"), ("in_table_flip", "center"), ("in_wardrobe", "wall"), ("in_boxes", "wall")],
 "bath": [("in_boxes", "wall")],
 "hall": [("in_boxes", "wall"), ("in_dresser", "wall"), ("rh_crate_wood", "wall"), ("in_boxes", "wall")],
 "shop": [("in_shelf", "center"), ("in_counter", "center"), ("rh_crate_wood", "center"), ("in_boxes", "center"), ("in_shelf", "center")],
 "stock": [("in_shelf", "center"), ("rh_crate_wood", "center"), ("in_boxes", "center"), ("in_shelf", "center"), ("rh_crate_wood", "center")],
 "count": [("in_table_flip", "center"), ("rh_crate_wood", "center"), ("in_couch", "center"), ("in_boxes", "wall"), ("in_table_flip", "center")],
 "office": [("in_table_flip", "center"), ("in_dresser", "center"), ("in_boxes", "wall"), ("rh_crate_wood", "center")],
 "annex": [("in_rubble", "center"), ("in_rubble", "center"), ("in_boxes", "center")],
 "base": [("rh_crate_wood", "center"), ("in_boxes", "center"), ("pillar", "center"), ("rh_crate_wood", "center"), ("in_boxes", "center")],
 "lab": [("rh_crate_wood", "center"), ("in_boxes", "center"), ("in_table_flip", "center"), ("rh_crate_wood", "center")],
 "garage": [("rh_crate_wood", "center"), ("barricade", "center"), ("in_boxes", "center"), ("sandbags", "center"), ("rh_crate_wood", "center")],
}
# (glb, where)  where: wall / center / decor
FURN = {
 "living": [("in_couch", "wall"), ("in_tv_crate", "wall"), ("in_dresser", "wall"), ("in_boxes", "wall"), ("in_table_flip", "center"),
            ("in_coffee_table", "center"), ("rh_crate_wood", "center"), ("in_lamp", "decor"), ("in_trash", "decor"), ("in_mattress", "decor")],
 "dining": [("in_table_flip", "center"), ("in_dresser", "wall"), ("in_boxes", "wall"), ("in_shelf", "wall"), ("in_chair", "center"), ("in_trash", "decor")],
 "kitchen": [("in_counter", "wall"), ("in_fridge", "wall"), ("in_counter", "wall"), ("in_table_flip", "center"), ("in_boxes", "wall"),
             ("in_chair", "center"), ("in_trash", "decor")],
 "bed": [("in_bedframe", "wall"), ("in_wardrobe", "wall"), ("in_dresser", "wall"), ("in_boxes", "wall"), ("in_table_flip", "center"),
         ("in_mattress", "decor"), ("in_lamp", "decor")],
 "bath": [("in_washer", "wall"), ("in_washer", "wall"), ("in_boxes", "wall"), ("in_trash", "decor")],
 "hall": [("in_dresser", "wall"), ("in_boxes", "wall"), ("in_trash", "decor")],
 "shop": [("in_counter", "wall"), ("in_shelf", "wall"), ("in_fridge", "wall"), ("in_counter", "center"), ("in_shelf", "wall"), ("in_boxes", "wall"),
          ("rh_crate_wood", "center"), ("in_trash", "decor")],
 "stock": [("in_shelf", "wall"), ("in_shelf", "wall"), ("in_boxes", "wall"), ("rh_crate_wood", "center"), ("in_boxes", "wall"),
           ("rh_crate_wood", "center"), ("in_table_flip", "center")],
 "count": [("in_table_flip", "center"), ("in_couch", "wall"), ("in_boxes", "wall"), ("in_table_flip", "center"), ("in_dresser", "wall"),
           ("rh_crate_wood", "center"), ("in_trash", "decor")],
 "office": [("in_dresser", "wall"), ("in_couch", "wall"), ("in_wardrobe", "wall"), ("in_table_flip", "center"), ("in_boxes", "wall"), ("in_lamp", "decor")],
 "annex": [("in_rubble", "wall"), ("in_couch", "wall"), ("in_rubble", "center"), ("in_boxes", "wall"), ("in_mattress", "decor"), ("in_trash", "decor"),
           ("in_trash", "decor")],
 "base": [("in_furnace", "wall"), ("in_shelf", "wall"), ("rh_crate_wood", "center"), ("in_boxes", "wall"), ("in_table_flip", "center"),
          ("in_mattress", "decor")],
 "garage": [("car_lift", "center"), ("veh_sedan", "center"), ("car_lift", "center"), ("in_shelf", "wall"), ("in_shelf", "wall"),
            ("in_counter", "wall"), ("rh_crate_wood", "center"), ("in_boxes", "wall"), ("barricade", "center"), ("in_shelf", "wall"), ("in_trash", "decor")],
 "lab": [("in_stash_table", "center"), ("in_shelf", "wall"), ("in_shelf", "wall"), ("in_boxes", "wall"), ("rh_crate_wood", "center"),
         ("in_chair", "center")],
}
FLOOR_MAT = {"kitchen": "lino", "bath": "lino", "bed": "carpet", "office": "carpet", "garage": "basefloor"}
WALL_MAT = {"living": "wp_cream", "dining": "wp_rose", "hall": "wp_green", "kitchen": "plaster", "bath": "plaster", "bed": "wp_rose",
            "count": "wp_green", "office": "wp_rose", "shop": "plaster", "stock": "plaster", "annex": "plaster", "base": "base", "lab": "base", "garage": "base"}

class Bad(Exception): pass

def rect_overlap(a, b, gap=0.0):
    return a[0] < b[1] + gap and b[0] < a[1] + gap and a[2] < b[3] + gap and b[2] < a[3] + gap

def pt_rect_d(px, pz, r):
    dx = max(r[0] - px, 0, px - r[1]); dz = max(r[2] - pz, 0, pz - r[3])
    return math.hypot(dx, dz)

def seg_rect_d(a, b, r):
    n = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.08))
    return min(pt_rect_d(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n, r) for i in range(n + 1))

def build(S):
    ID = S["id"]; T = S["tier"]; W = S["W"]; D = S["D"]; X1 = X0 + W; AD = S.get("alley", 2.5)
    rng = random.Random(ID)
    floors = S["floors"]; top_f = max(floors)
    rooms = {}
    for (n, f, x0, x1, zb, zf, typ) in S["rooms"]:
        if n in rooms: raise Bad("dup room " + n)
        rooms[n] = dict(n=n, f=f, r=(x0, x1, zb, zf), t=typ)
    # ---------------------------------------------------------------- tiling
    for f in floors:
        rs = [r for r in rooms.values() if r["f"] == f and r["t"] != "annex"]
        area = sum((r["r"][1] - r["r"][0]) * (r["r"][3] - r["r"][2]) for r in rs)
        if abs(area - W * D) > 0.01: raise Bad("%s floor %d tiles %.2f m2 of %.2f" % (ID, f, area, W * D))
        for i, a in enumerate(rs):
            ra = a["r"]
            if ra[0] < X0 - 1e-6 or ra[1] > X1 + 1e-6 or ra[2] < -D - 1e-6 or ra[3] > 1e-6: raise Bad("%s room %s outside house" % (ID, a["n"]))
            for b in rs[i + 1:]:
                rb = b["r"]
                if ra[0] < rb[1] - 1e-6 and rb[0] < ra[1] - 1e-6 and ra[2] < rb[3] - 1e-6 and rb[2] < ra[3] - 1e-6:
                    raise Bad("%s rooms overlap %s %s" % (ID, a["n"], b["n"]))
    def room_at(f, x, z, m=0.0):
        for r in rooms.values():
            rr = r["r"]
            if r["f"] == f and rr[0] + m <= x <= rr[1] - m and rr[2] + m <= z <= rr[3] - m: return r["n"]
        return None
    def inner_ok(n, x, z, m):
        rr = rooms[n]["r"]
        return rr[0] + 0.07 + m <= x <= rr[1] - 0.07 - m and rr[2] + 0.07 + m <= z <= rr[3] - 0.07 - m
    # ---------------------------------------------------------------- openings
    opens = []          # dict(axis, c, a, b, top, bot, kind, A, B, f, name)
    def add_open(A, B, kind, cen, w, start_open=False):
        ra = rooms[A]["r"]; rb = rooms[B]["r"]; f = rooms[A]["f"]
        if rooms[B]["f"] != f: raise Bad("%s open %s-%s floors differ" % (ID, A, B))
        Y = fy(f)
        if abs(ra[2] - rb[3]) < 1e-6 or abs(ra[3] - rb[2]) < 1e-6:
            axis = "x"; c = ra[2] if abs(ra[2] - rb[3]) < 1e-6 else ra[3]; lo = max(ra[0], rb[0]); hi = min(ra[1], rb[1])
        elif abs(ra[1] - rb[0]) < 1e-6 or abs(ra[0] - rb[1]) < 1e-6:
            axis = "z"; c = ra[1] if abs(ra[1] - rb[0]) < 1e-6 else ra[0]; lo = max(ra[2], rb[2]); hi = min(ra[3], rb[3])
        else: raise Bad("%s open %s-%s not adjacent" % (ID, A, B))
        a = cen - w / 2; b = cen + w / 2
        if a < lo + 0.12 or b > hi - 0.12: raise Bad("%s open %s-%s at %.2f w %.2f outside shared wall %.2f..%.2f" % (ID, A, B, cen, w, lo, hi))
        top = {"arch": 2.15, "door": 2.1, "hole": 2.0, "board": 2.1, "sill": 2.1}[kind]
        bot = 1.0 if kind == "sill" else 0.0
        o = dict(axis=axis, c=c, a=a, b=b, top=Y + top, bot=Y + bot, kind=kind, A=A, B=B, f=f, name="", start_open=start_open, w=w, cen=cen)
        opens.append(o); return o
    for o in S["open"]:
        add_open(o[0], o[1], o[2], o[3], o[4], o[5] if len(o) > 5 else False)
    an = S.get("annex")
    if an:
        add_open(an["hole"][0], "annex", "hole", an["hole"][1], an["hole"][2])
    outer = []          # openings in the shell: dict(axis, c, a, b, top, bot, f, kind, room)
    entry = room_at(0, -1.6, -0.5)
    if entry is None: raise Bad(ID + " no entry room")
    outer.append(dict(axis="x", c=0.0, a=-2.15, b=-1.05, top=2.15, bot=0.0, f=0, kind="front", room=entry))
    for i, (rn, xc) in enumerate(S.get("backdoors", [])):
        if abs(rooms[rn]["r"][2] + D) > 1e-6 or rooms[rn]["f"] != 0: raise Bad(ID + " backdoor room not on the back wall " + rn)
        outer.append(dict(axis="x", c=-D, a=xc - 0.55, b=xc + 0.55, top=2.1, bot=0.0, f=0, kind="back", room=rn, name="back%d" % i, xc=xc))
    fire = S.get("fire")
    if fire:
        Y = fy(fire["f"]); xc = fire["xc"]
        if abs(rooms[fire["room"]]["r"][2] + D) > 1e-6: raise Bad(ID + " fire room not on back wall")
        outer.append(dict(axis="x", c=-D, a=xc - 0.5, b=xc + 0.5, top=Y + 2.1, bot=Y, f=fire["f"], kind="fire", room=fire["room"], name="fire", xc=xc))
    if an:
        outer.append(dict(axis="x", c=0.0, a=an["door"] - 0.6, b=an["door"] + 0.6, top=2.1, bot=0.0, f=0, kind="annexdoor", room="annex"))
    for (f, axis, c, cen, w) in S.get("board_out", []):
        outer.append(dict(axis=axis, c=c, a=cen - w / 2, b=cen + w / 2, top=fy(f) + 2.1, bot=fy(f), f=f, kind="board", room=None))
    # ---------------------------------------------------------------- stairs
    stairs = []
    for s in S["stairs"]:
        d = 1.0 if s["a1"] > s["a0"] else -1.0
        run = abs(s["a1"] - s["a0"]); Ylo = fy(s["lo"]); Yhi = fy(s["hi"])
        if s["axis"] == "z":
            fp = (s["c"] - 0.6, s["c"] + 0.6, min(s["a0"], s["a1"]), max(s["a0"], s["a1"]))
            P = lambda a, y, c=s["c"]: (c, y, a)
            dv = (0.0, d)
        else:
            fp = (min(s["a0"], s["a1"]), max(s["a0"], s["a1"]), s["c"] - 0.6, s["c"] + 0.6)
            P = lambda a, y, c=s["c"]: (a, y, c)
            dv = (d, 0.0)
        foot = P(s["a0"], Ylo); top = P(s["a1"], Yhi)
        appr = P(s["a0"] - d * 0.75, Ylo); footp = P(s["a0"] - d * 0.3, Ylo); topp = P(s["a1"] + d * 0.45, Yhi)
        lo_r = room_at(s["lo"], appr[0], appr[2]); hi_r = room_at(s["hi"], topp[0], topp[2])
        if lo_r is None or hi_r is None: raise Bad("%s stair %s: approach/arrival outside rooms" % (ID, s))
        for (n, f) in ((lo_r, s["lo"]), (hi_r, s["hi"])):
            rr = rooms[n]["r"]
            if not (rr[0] - 1e-6 <= fp[0] and fp[1] <= rr[1] + 1e-6 and rr[2] - 1e-6 <= fp[2] and fp[3] <= rr[3] + 1e-6):
                raise Bad("%s stair footprint %s not inside %s" % (ID, fp, n))
        if not inner_ok(lo_r, appr[0], appr[2], 0.33): raise Bad("%s stair approach too close to a wall in %s" % (ID, lo_r))
        if not inner_ok(hi_r, topp[0], topp[2], 0.33): raise Bad("%s stair arrival too close to a wall in %s" % (ID, hi_r))
        rise = Yhi - Ylo
        if rise / run > 0.86: raise Bad("%s stair too steep %.2f" % (ID, rise / run))
        stairs.append(dict(s=s, d=d, dv=dv, fp=fp, foot=foot, top=top, appr=appr, footp=footp, topp=topp, lo_r=lo_r, hi_r=hi_r, run=run, rise=rise, P=P))
    # ---------------------------------------------------------------- portals (nav) + BFS
    portals = []
    for o in opens:
        if o["kind"] in ("board", "sill"): continue
        Y = fy(o["f"]); m = (o["a"] + o["b"]) / 2
        ra = rooms[o["A"]]["r"]
        def pdepth(rn, sgn):
            # 0.9 m into the room, less when a stairwell (rail) / the far wall is closer
            for dd in (0.9, 0.8, 0.7, 0.6, 0.5):
                q = (m, o["c"] + sgn * dd) if o["axis"] == "x" else (o["c"] + sgn * dd, m)
                qx, qz = (q[0], q[1]) if o["axis"] == "x" else (q[0], q[1])
                if o["axis"] == "x": qx, qz = m, o["c"] + sgn * dd
                else: qx, qz = o["c"] + sgn * dd, m
                rr_ = rooms[rn]["r"]
                if not (rr_[0] + 0.3 <= qx <= rr_[1] - 0.3 and rr_[2] + 0.3 <= qz <= rr_[3] - 0.3): continue
                if any(pt_rect_d(qx, qz, st_["fp"]) < 0.42 for st_ in stairs if rn in (st_["lo_r"], st_["hi_r"]) and fy(rooms[rn]["f"]) == Y): continue
                return dd
            return 0.5
        if o["axis"] == "x":
            sa = 1.0 if (ra[2] + ra[3]) / 2 > o["c"] else -1.0
            pa = (m, Y, o["c"] + sa * pdepth(o["A"], sa)); pb = (m, Y, o["c"] - sa * pdepth(o["B"], -sa))
        else:
            sa = 1.0 if (ra[0] + ra[1]) / 2 > o["c"] else -1.0
            pa = (o["c"] + sa * pdepth(o["A"], sa), Y, m); pb = (o["c"] - sa * pdepth(o["B"], -sa), Y, m)
        o["pa"] = pa; o["pb"] = pb
        portals.append([o["A"], o["B"], [pa, pb], o])
    for st in stairs:
        portals.append([st["lo_r"], st["hi_r"], [st["appr"], st["footp"], st["topp"]], None])
    ALLEYS = {"sidealley": (7.5, 9.7, -D, 0.0), "backalley": (-2.6, 9.7, -D - AD, -D)}
    portals.insert(0, ["street", entry, [(-1.6, 0, 1.0), (-1.6, 0, -0.9)], "front"])
    fire_pts = None
    for o in outer:
        if o["kind"] == "back":
            portals.append([o["room"], "backalley", [(o["xc"], 0.0, -D + 0.9), (o["xc"], 0.0, -D - 0.9)], o])
        if o["kind"] == "fire":
            Y = fy(o["f"]); sd = fire["sdir"]; run = Y * 1.233
            ztop = -D - 0.75
            topx = o["xc"] + sd * 0.8; footx = topx + sd * run
            if footx > 7.3 or footx < -2.3: raise Bad(ID + " fire escape runs out of the alley")
            fire_pts = dict(Y=Y, sd=sd, topx=topx, footx=footx, z=ztop, xc=o["xc"])
            portals.append([o["room"], "backalley", [(o["xc"], Y, -D + 0.9), (o["xc"], Y, ztop), (topx + sd * 0.1, Y, ztop), (footx + sd * 0.55, 0.0, ztop)], o])
        if o["kind"] == "annexdoor":
            m = (o["a"] + o["b"]) / 2
            portals.append(["street", "annex", [(m, 0.0, 1.0), (m, 0.0, -0.9)], ""])
    portals.append(["street", "sidealley", [(8.6, 0, 0.8), (8.6, 0, -0.6)], ""])
    portals.append(["sidealley", "backalley", [(8.6, 0, -D + 0.6), (8.6, 0, -D - 1.0)], ""])
    adj = {}
    for i, p in enumerate(portals):
        adj.setdefault(p[0], []).append((p[1], i)); adj.setdefault(p[1], []).append((p[0], i))
    parent = {"street": None}; order = ["street"]; q = ["street"]
    while q:
        a = q.pop(0)
        for (b, i) in adj.get(a, []):
            if b not in parent: parent[b] = (a, i); order.append(b); q.append(b)
    for n in rooms:
        if n not in parent: raise Bad("%s room %s unreachable" % (ID, n))
    def in_pt(n):        # where you arrive in room n coming from the street side
        if n == entry: return (-1.6, 0.0, -0.9)
        a, i = parent[n]; p = portals[i]
        pts = p[2] if p[1] == n else list(reversed(p[2]))
        return pts[-1]
    # nav points per room (portal points on that room's side)
    navpts = {n: [] for n in rooms}
    for p in portals:
        for k, n in ((0, p[0]), (1, p[1])):
            if n in navpts:
                pts = p[2] if k == 0 else list(reversed(p[2]))
                navpts[n].append(pts[0])
    navpts[entry].append((-1.6, 0.0, -0.9))
    for n, pts in navpts.items():
        for pt in pts:
            if rooms[n]["f"] != -9 and not inner_ok(n, pt[0], pt[2], 0.3) and not (n == entry and pt[2] > -1.0):
                raise Bad("%s nav point %s too close to a wall of %s" % (ID, pt, n))
    # ---------------------------------------------------------------- door leaves: pick hinge side + swing so the open
    # leaf never sits on a nav point / stairwell (tries: into the deeper room, hinge a / b, then into the other room)
    depth0 = {n: i for i, n in enumerate(order)}
    ndoor = 0
    def leaf_rect(o, hinge_lo, into):
        ri = rooms[into]["r"]; w = o["w"]
        if o["axis"] == "x":
            hx = o["a"] if hinge_lo else o["b"]
            sz = 1.0 if (ri[2] + ri[3]) / 2 > o["c"] else -1.0
            z0, z1 = sorted([o["c"], o["c"] + sz * (w + 0.05)])
            return (hx - 0.2, hx + 0.2, z0, z1), sz
        hz = o["a"] if hinge_lo else o["b"]
        sx = 1.0 if (ri[0] + ri[1]) / 2 > o["c"] else -1.0
        x0, x1 = sorted([o["c"], o["c"] + sx * (w + 0.05)])
        return (x0, x1, hz - 0.2, hz + 0.2), sx
    for o in opens:
        if o["kind"] != "door": continue
        inner = o["A"] if depth0[o["A"]] > depth0[o["B"]] else o["B"]
        other = o["B"] if inner == o["A"] else o["A"]
        Yd = fy(o["f"]); best = None
        for into in (inner, other):
            for hl in (True, False):
                rect, sdir = leaf_rect(o, hl, into)
                bad = 0
                for pp in portals:
                    for q in pp[2]:
                        if abs(q[1] - Yd) < 0.5 and pt_rect_d(q[0], q[2], rect) < 0.5: bad += 1
                for st in stairs:
                    if into in (st["lo_r"], st["hi_r"]) and pt_rect_d((rect[0] + rect[1]) / 2, (rect[2] + rect[3]) / 2, st["fp"]) < 0.5: bad += 5
                for o2 in opens + outer:
                    if o2 is o or o2["f"] != o["f"]: continue
                    if o2.get("room") is not None and o2.get("room") != into and o2.get("A") is None: continue
                    m2 = (o2["a"] + o2["b"]) / 2
                    q2 = (m2, o2["c"]) if o2["axis"] == "x" else (o2["c"], m2)
                    if pt_rect_d(q2[0], q2[1], rect) < 0.6: bad += 3
                if best is None or bad < best[0]: best = (bad, into, hl, rect, sdir)
                if bad == 0: break
            if best[0] == 0: break
        _, into, hl, rect, sdir = best
        o["leaf"] = dict(into=into, hinge_lo=hl, rect=rect, sdir=sdir)
        ndoor += 1
        o["name"] = "d%d_%s" % (ndoor, inner)
    # ---------------------------------------------------------------- keep-outs (props) per room
    keep = {n: [] for n in rooms}        # rects (x0, x1, z0, z1)
    for o in opens:
        if o.get("leaf"): keep[o["leaf"]["into"]].append(o["leaf"]["rect"])
    def lane(o, n, depth, extra=0.25):
        rr = rooms[n]["r"]
        if o["axis"] == "x":
            s = 1.0 if (rr[2] + rr[3]) / 2 > o["c"] else -1.0
            z0, z1 = sorted([o["c"], o["c"] + s * depth])
            return (o["a"] - extra, o["b"] + extra, z0, z1)
        s = 1.0 if (rr[0] + rr[1]) / 2 > o["c"] else -1.0
        x0, x1 = sorted([o["c"], o["c"] + s * depth])
        return (x0, x1, o["a"] - extra, o["b"] + extra)
    for o in opens:
        if o["kind"] == "board": continue
        for n in (o["A"], o["B"]): keep[n].append(lane(o, n, 1.3 if o["kind"] != "sill" else 0.7))
    for o in outer:
        if o["room"] and o["kind"] != "board": keep[o["room"]].append(lane(o, o["room"], 1.4))
    keep[entry].append((-2.5, -0.4, -2.8, 0.0))             # breach + flashbang zone, stack sectors
    for st in stairs:
        fp = st["fp"]; d = st["d"]; s = st["s"]
        keep[st["lo_r"]].append((fp[0] - 0.05, fp[1] + 0.05, fp[2] - 0.05, fp[3] + 0.05))
        keep[st["hi_r"]].append((fp[0] - 0.05, fp[1] + 0.05, fp[2] - 0.05, fp[3] + 0.05))
        if s["axis"] == "z":
            a0 = s["a0"]; a1 = s["a1"]
            keep[st["lo_r"]].append((s["c"] - 0.7, s["c"] + 0.7, *sorted([a0, a0 - d * 1.25])))
            keep[st["hi_r"]].append((s["c"] - 0.7, s["c"] + 0.7, *sorted([a1, a1 + d * 1.25])))
        else:
            a0 = s["a0"]; a1 = s["a1"]
            keep[st["lo_r"]].append((*sorted([a0, a0 - d * 1.25]), s["c"] - 0.7, s["c"] + 0.7))
            keep[st["hi_r"]].append((*sorted([a1, a1 + d * 1.25]), s["c"] - 0.7, s["c"] + 0.7))
    E = rooms[entry]["r"]
    choi = (-2.1, 0.0, -1.5)
    if E[1] >= 0.4: miller = (min(0.9, E[1] - 0.6), 0.0, -1.1)
    else:
        miller = (min(-0.9, E[1] - 0.5), 0.0, -3.0)
        for o in opens:
            if (o["A"] == entry or o["B"] == entry) and o["axis"] == "z" and abs(o["c"] - E[1]) < 1e-6 and (o["a"] + o["b"]) / 2 > -3.6:
                miller = (E[1] + 0.9, 0.0, (o["a"] + o["b"]) / 2); break
    for q in (choi, miller):
        rn = room_at(0, q[0], q[2])
        if rn: keep[rn].append((q[0] - 0.55, q[0] + 0.55, q[2] - 0.55, q[2] + 0.55))
    # guard keep-outs: doorways (0.8 deep), stairs, the breach spot right inside the front door
    gkeep = {n: [] for n in rooms}
    for o in opens:
        if o["kind"] == "board": continue
        for n in (o["A"], o["B"]):
            if o["kind"] == "door": gkeep[n].append(lane(o, n, o["w"] + 0.4, 0.45))     # open leaf sweeps here
            else: gkeep[n].append(lane(o, n, 0.8, 0.15))
    for o in outer:
        if o["room"] and o["kind"] != "board": gkeep[o["room"]].append(lane(o, o["room"], 1.5, 0.45))
    gkeep[entry].append((-2.5, -0.3, -2.3, 0.0))
    for o in opens:
        if o.get("leaf"):
            r_ = o["leaf"]["rect"]; gkeep[o["leaf"]["into"]].append((r_[0] - 0.25, r_[1] + 0.25, r_[2] - 0.25, r_[3] + 0.25))
    for st in stairs:
        fp = st["fp"]
        for n in (st["lo_r"], st["hi_r"]): gkeep[n].append((fp[0] - 0.3, fp[1] + 0.3, fp[2] - 0.3, fp[3] + 0.3))
        a0 = st["appr"]; a1 = st["topp"]
        gkeep[st["lo_r"]].append((a0[0] - 0.5, a0[0] + 0.5, a0[2] - 0.5, a0[2] + 0.5))
        gkeep[st["hi_r"]].append((a1[0] - 0.5, a1[0] + 0.5, a1[2] - 0.5, a1[2] + 0.5))
    corridors = {n: [] for n in rooms}
    for n, pts in navpts.items():
        for i in range(len(pts)):
            for j in range(i + 1, len(pts)):
                corridors[n].append(((pts[i][0], pts[i][2]), (pts[j][0], pts[j][2])))
    # room hubs: a free spot near the middle of every room that every doorway / stair point can be walked to in a straight
    # line (props keep out of those corridors) -> the AI detours through it around furniture and stairwells
    hubs = {}
    for n, R in rooms.items():
        rr = R["r"]; cx = (rr[0] + rr[1]) / 2; cz = (rr[2] + rr[3]) / 2; best = None; bd = 1e9
        for smar, wmar, ent in ((0.7, 0.55, True), (0.55, 0.45, True), (0.45, 0.4, False)):
            x = rr[0] + wmar
            while x <= rr[1] - wmar + 1e-6:
                z = rr[2] + wmar
                while z <= rr[3] - wmar + 1e-6:
                    ok = True
                    for st in stairs:
                        if n in (st["lo_r"], st["hi_r"]) and pt_rect_d(x, z, st["fp"]) < smar: ok = False
                    for o in opens:
                        if o.get("leaf") and o["leaf"]["into"] == n and pt_rect_d(x, z, o["leaf"]["rect"]) < 0.5: ok = False
                    if ent and n == entry and x < -0.3 and z > -2.6: ok = False
                    if ok:
                        dd = math.hypot(x - cx, z - cz)
                        # the straight legs to the doorways must not cross a stairwell
                        for pt in navpts[n]:
                            for st in stairs:
                                if n in (st["lo_r"], st["hi_r"]) and seg_rect_d((x, z), (pt[0], pt[2]), st["fp"]) < 0.4: dd += 3.0
                        if dd < bd: bd = dd; best = (x, fy(R["f"]), z)
                    z += 0.1
                x += 0.1
            if best is not None: break
        if best is None: raise Bad("%s no hub in %s" % (ID, n))
        hubs[n] = best
        for pt in navpts[n]:
            corridors[n].append(((best[0], best[2]), (pt[0], pt[2])))
    # ---------------------------------------------------------------- props
    props = []         # dict(room, glb, rect, ry, cx, cz, w, h, d, f)
    def fp_of(glb, ry):
        w, h, d = PROPS[glb][:3]
        return (d, w) if ry in (90, -90) else (w, d)
    def free_rect(n, r, kind):
        rr = rooms[n]["r"]
        if not (rr[0] + 0.1 <= r[0] and r[1] <= rr[1] - 0.1 and rr[2] + 0.1 <= r[2] and r[3] <= rr[3] - 0.1): return False
        for k in keep[n]:
            if rect_overlap(r, k, 0.03): return False
        if kind != "decor":
            for (a, b) in corridors[n]:
                if seg_rect_d(a, b, r) < 0.55: return False
        for p in props:
            if p["room"] == n and rect_overlap(r, p["rect"], 0.12 if kind != "decor" and p["glb"] not in DECOR else 0.0): return False
        return True
    def place(n, glb, kind):
        rr = rooms[n]["r"]; f = rooms[n]["f"]; cands = []
        if kind in ("wall", "decor"):
            for ry, side in ((0, "b"), (180, "f"), (90, "l"), (-90, "r")):
                fw, fd = fp_of(glb, ry)
                if side in ("b", "f"):
                    cz = rr[2] + 0.1 + fd / 2 + 0.02 if side == "b" else rr[3] - 0.1 - fd / 2 - 0.02
                    x = rr[0] + 0.1 + fw / 2
                    while x <= rr[1] - 0.1 - fw / 2 + 1e-6:
                        cands.append((x, cz, ry)); x += 0.2
                else:
                    cx = rr[0] + 0.1 + fw / 2 + 0.02 if side == "l" else rr[1] - 0.1 - fw / 2 - 0.02
                    z = rr[2] + 0.1 + fd / 2
                    while z <= rr[3] - 0.1 - fd / 2 + 1e-6:
                        cands.append((cx, z, ry)); z += 0.2
        else:
            for ry in (0, 90, 180, -90):
                fw, fd = fp_of(glb, ry)
                x = rr[0] + 0.6 + fw / 2
                while x <= rr[1] - 0.6 - fw / 2 + 1e-6:
                    z = rr[2] + 0.6 + fd / 2
                    while z <= rr[3] - 0.6 - fd / 2 + 1e-6:
                        cands.append((x, z, ry)); z += 0.25
                    x += 0.25
        best = None; bs = -1e9
        for (x, z, ry) in cands:
            fw, fd = fp_of(glb, ry)
            r = (x - fw / 2, x + fw / 2, z - fd / 2, z + fd / 2)
            if not free_rect(n, r, kind): continue
            others = [math.hypot(x - p["cx"], z - p["cz"]) for p in props if p["room"] == n]
            sc = (min(others) if others else 3.0) + rng.random() * 1.2
            if sc > bs: bs = sc; best = (x, z, ry, r)
        if best is None: return None
        x, z, ry, r = best
        w, h, d = PROPS[glb][:3]
        p = dict(room=n, glb=glb, rect=r, ry=ry, cx=x, cz=z, w=w, h=h, d=d, f=f)
        props.append(p); return p
    stash_room = S["stash"]; stash_p = None
    # stash table first
    for kind in ("center", "wall"):
        stash_p = place(stash_room, "in_stash_table", kind)
        if stash_p: break
    if not stash_p: raise Bad(ID + " no room for the stash table")
    stash_p["stash"] = True
    for n, R in rooms.items():
        rr = R["r"]; area = (rr[1] - rr[0]) * (rr[3] - rr[2])
        lst = list(FURN[R["t"]])
        if R["t"] == "lab" and n == stash_room: lst = [x for x in lst if x[0] != "in_stash_table"]
        if S.get("barricade") and R["f"] == 0 and rr[3] > -0.01 and R["t"] != "annex":
            lst = [("barricade", "wall"), ("sandbags", "center"), ("barricade", "center")] + lst
        if R["t"] == "base" and area > 28:
            lst = [("pillar", "center"), ("pillar", "center")] + lst + ([("pillar", "center"), ("pillar", "center")] if area > 45 else [])
        budget = max(2, int(area / 4.2))
        lv = int(S.get("cqb", 0))
        extra = CQB.get(R["t"], []) if lv else []
        if lv: budget = max(2 + lv, int(area / (4.2 - 0.6 * lv)))
        placed = 0; ncov = 0
        for glb, kind in lst + extra:
            if placed >= budget: break
            if place(n, glb, kind):
                placed += 1; ncov += 1 if PROPS[glb][3] else 0
        if lv:
            need = min(6, int(area / (7.5 - 1.5 * lv)))      # level 2: one cover piece per 4.5 m2 of floor (max 6 a room)
            for glb, kind in extra * 2:
                if ncov >= need: break
                if PROPS[glb][3] and place(n, glb, kind): ncov += 1
    # ---------------------------------------------------------------- guards
    guards = []
    def guard_free(n, x, z, gap=1.1):
        rr = rooms[n]["r"]
        if not (rr[0] + 0.5 <= x <= rr[1] - 0.5 and rr[2] + 0.5 <= z <= rr[3] - 0.5): return False
        for p in props:
            if p["room"] == n and p["glb"] not in DECOR and pt_rect_d(x, z, p["rect"]) < 0.42: return False
        for k in gkeep[n]:
            if pt_rect_d(x, z, k) < 0.05: return False
        for g in guards:
            if g["room"] == n and math.hypot(x - g["x"], z - g["z"]) < gap: return False
        return True
    gspec = list(S["guards"])
    if len(gspec) != CREW[T - 1]: raise Bad("%s has %d guards, tier %d wants %d" % (ID, len(gspec), T, CREW[T - 1]))
    for gi, g in enumerate(gspec):
        n, arch = g[0], g[1]; flags = g[2:] if len(g) > 2 else ()
        if "lookout" in flags:
            zl = -D - 0.75 if not fire else -D - AD + 0.55
            pos = (7.2, 0.0, zl)
            patrol = [v3(8.6, 0, -D * 0.45), v3(7.2, 0, zl), v3(3.6 if not fire else 5.0, 0, zl)]
            guards.append(dict(i=gi, room="backalley", arch=arch, x=pos[0], y=0.0, z=pos[2], yaw=math.pi * 0.5, hvt=False, flank=True, patrol=patrol))
            continue
        R = rooms[n]; rr = R["r"]; Y = fy(R["f"]); e = in_pt(n)
        best = None; bs = -1e9
        x = rr[0] + 0.5
        while x <= rr[1] - 0.5 + 1e-6:
            z = rr[2] + 0.5
            while z <= rr[3] - 0.5 + 1e-6:
                if guard_free(n, x, z):
                    de = math.hypot(x - e[0], z - e[2])
                    others = [math.hypot(x - o["x"], z - o["z"]) for o in guards if o["room"] == n]
                    sp = min(others) if others else 3.0
                    if "hvt" in flags: sc = de * 1.0 + min(sp, 3.0) * 0.5
                    else: sc = -abs(de - 3.2) * 0.8 + min(sp, 3.0) * 0.7 + (0.6 if de > 1.6 else -2.0)
                    sc += rng.random() * 0.9
                    if sc > bs: bs = sc; best = (x, z)
                z += 0.2
            x += 0.2
        if best is None: raise Bad("%s no free spot for guard %d in %s" % (ID, gi, n))
        x, z = best
        yaw = math.atan2(e[0] - x, e[2] - z)
        guards.append(dict(i=gi, room=n, arch=arch, x=x, y=Y, z=z, yaw=yaw, hvt="hvt" in flags, flank="flank" in flags, patrol=[]))
    if sum(1 for g in guards if g["hvt"]) != 1: raise Bad(ID + " needs exactly one HVT")
    hvt_room = [g["room"] for g in guards if g["hvt"]][0]
    # ---------------------------------------------------------------- room clear points + bot route
    def clear_pt(n):
        rr = rooms[n]["r"]; cx = (rr[0] + rr[1]) / 2; cz = (rr[2] + rr[3]) / 2; best = None; bd = 1e9
        x = rr[0] + 0.5
        while x <= rr[1] - 0.5 + 1e-6:
            z = rr[2] + 0.5
            while z <= rr[3] - 0.5 + 1e-6:
                ok = all(pt_rect_d(x, z, p["rect"]) > 0.45 for p in props if p["room"] == n and p["glb"] not in DECOR)
                for st in stairs:
                    if (st["lo_r"] == n or st["hi_r"] == n) and pt_rect_d(x, z, st["fp"]) < 0.4: ok = False
                for o in opens:
                    if o.get("leaf") and o["leaf"]["into"] == n and pt_rect_d(x, z, o["leaf"]["rect"]) < 0.45: ok = False
                if ok:
                    dd = math.hypot(x - cx, z - cz)
                    if dd < bd: bd = dd; best = (x, fy(rooms[n]["f"]), z)
                z += 0.2
            x += 0.2
        if best is None: raise Bad("%s no clear point in %s" % (ID, n))
        return best
    cpts = {n: hubs[n] for n in rooms}
    children = {}
    for n in order:
        if parent[n] and parent[n][0] is not None: children.setdefault(parent[n][0], []).append(n)
    def subtree_has(n, target):
        if n == target: return True
        return any(subtree_has(c, target) for c in children.get(n, []))
    route_rooms = []
    def dfs(n):
        if n in rooms and n != stash_room: route_rooms.append(n)
        f = rooms[n]["f"] if n in rooms else 0
        kids = sorted(children.get(n, []), key=lambda c: (subtree_has(c, stash_room), 0 if (rooms.get(c, {}).get("f", 9) == f) else (1 if rooms.get(c, {}).get("f", 9) > f else 2)))
        for c in kids:
            if c in rooms: dfs(c)
    dfs("street")
    route = [[v3(-0.75, 0, 1.15), "wait", 2.2], [v3(-0.75, 0, 1.15), "breach", 2.4]]
    def door_wp(n):
        a, i = parent[n]; p = portals[i]
        o = p[3] if isinstance(p[3], dict) else None
        if o and o.get("kind") == "door" and not o["start_open"]:
            near = p[2][0] if p[0] == a else p[2][-1]
            route.append([v3(*near), "kick:" + o["name"], 0.8])
    for n in route_rooms:
        door_wp(n)
        route.append([v3(*cpts[n]), "", 0.4])
    door_wp(stash_room)
    sp = stash_p
    # stand in front of the stash table (its +z side rotated) -> nearest free point within 1.4 m of it
    best = None; bd = 1e9
    rr = rooms[stash_room]["r"]
    for k in range(48):
        a = k / 48 * math.tau
        for rad in (0.95, 1.15, 1.35):
            x = sp["cx"] + math.cos(a) * rad; z = sp["cz"] + math.sin(a) * rad
            if not (rr[0] + 0.45 <= x <= rr[1] - 0.45 and rr[2] + 0.45 <= z <= rr[3] - 0.45): continue
            if any(pt_rect_d(x, z, p["rect"]) < 0.4 for p in props if p["room"] == stash_room and p["glb"] not in DECOR): continue
            if rad < bd: bd = rad; best = (x, z)
    if best is None: raise Bad(ID + " stash table unreachable")
    Ys = fy(rooms[stash_room]["f"])
    route.append([v3(cpts[stash_room][0], Ys, cpts[stash_room][2]), "", 0.4])
    route.append([v3(best[0], Ys, best[1]), "secure", 1.0])
    # ---------------------------------------------------------------- geometry out
    walls = []; boxes = []; ramps = []; orails = []; svis = []; doors = []; out_props = []; bulbs = []; windows = []; eprops = []
    def wall(axis, c, a0, a1, y0, y1, mat, holes, th, g, par="int", collide=True, room=""):
        walls.append([axis, r2(c), r2(a0), r2(a1), r2(y0), r2(y1), mat, [[r2(v) for v in h] for h in holes], th, g, par, collide, room])
    def box(c, s, mat, g="", par="int", collide=True, cover=-1, sides=15, room=""):
        boxes.append([room, g, r2(c[0]), r2(c[1]), r2(c[2]), r2(s[0]), r2(s[1]), r2(s[2]), mat, collide, cover, sides, par])
    def holes_on(axis, c, f, a0, a1):
        hs = []
        for o in opens + outer:
            if o["axis"] == axis and abs(o["c"] - c) < 1e-6 and o["f"] == f and o["a"] < a1 and o["b"] > a0:
                hs.append([max(o["a"], a0), min(o["b"], a1), o["top"]] + ([o["bot"]] if o["bot"] > fy(f) + 1e-6 else []))
        return hs
    def covered(n, edge):
        R = rooms[n]; rr = R["r"]; f = R["f"]; iv = []
        for m, Q in rooms.items():
            if m == n or Q["f"] != f: continue
            q = Q["r"]
            if edge == "zlo" and abs(q[3] - rr[2]) < 1e-6: iv.append((max(q[0], rr[0]), min(q[1], rr[1])))
            if edge == "x0" and abs(q[1] - rr[0]) < 1e-6: iv.append((max(q[2], rr[2]), min(q[3], rr[3])))
            if edge == "zhi" and abs(q[2] - rr[3]) < 1e-6: iv.append((max(q[0], rr[0]), min(q[1], rr[1])))
            if edge == "x1" and abs(q[0] - rr[1]) < 1e-6: iv.append((max(q[2], rr[2]), min(q[3], rr[3])))
        lo, hi = (rr[0], rr[1]) if edge in ("zlo", "zhi") else (rr[2], rr[3])
        iv = sorted(i for i in iv if i[1] > i[0])
        cur = lo
        for a, b in iv:
            if a > cur + 0.01: return False
            cur = max(cur, b)
        return cur >= hi - 0.01
    for n, R in rooms.items():
        rr = R["r"]; f = R["f"]; Y = fy(f); y0 = Y; y1 = 0.0 if f == -1 else Y + 3.0
        mat = WALL_MAT[R["t"]]
        if R["t"] == "bed" and (hash(n) % 2): mat = "wp_cream"
        g = grp(f)
        wall("x", rr[3], rr[0], rr[1], y0, y1, mat, holes_on("x", rr[3], f, rr[0], rr[1]), 0.14 if covered(n, "zhi") else 0.2, g)
        wall("z", rr[1], rr[2], rr[3], y0, y1, mat, holes_on("z", rr[1], f, rr[2], rr[3]), 0.14 if covered(n, "x1") else 0.2, g)
        if not covered(n, "zlo"): wall("x", rr[2], rr[0], rr[1], y0, y1, mat, holes_on("x", rr[2], f, rr[0], rr[1]), 0.2, g)
        if not covered(n, "x0"): wall("z", rr[0], rr[2], rr[3], y0, y1, mat, holes_on("z", rr[0], f, rr[2], rr[3]), 0.2, g)
    # boarded openings: planks filling the hole
    for o in opens + outer:
        if o["kind"] != "board": continue
        m = (o["a"] + o["b"]) / 2; w = o["b"] - o["a"]; yc = (o["top"] + o["bot"]) / 2; hh = o["top"] - o["bot"]
        sz = (w, hh, 0.06) if o["axis"] == "x" else (0.06, hh, w)
        c = (m, yc, o["c"]) if o["axis"] == "x" else (o["c"], yc, m)
        box(c, sz, "ply", grp(o["f"]))
        for k, yy in enumerate((0.5, 1.15, 1.75)):
            yb = o["bot"] + yy
            if o["axis"] == "x":
                for sgn in (1, -1): box((m, yb, o["c"] + sgn * 0.05), (w + 0.2, 0.16, 0.03), "rail", grp(o["f"]), collide=False)
            else:
                for sgn in (1, -1): box((o["c"] + sgn * 0.05, yb, m), (0.03, 0.16, w + 0.2), "rail", grp(o["f"]), collide=False)
    # sill (half wall pass-through) = low cover both ways
    for o in opens:
        if o["kind"] == "sill":
            m = (o["a"] + o["b"]) / 2; w = o["b"] - o["a"]; Y = fy(o["f"])
            c = (m, Y, o["c"]) if o["axis"] == "x" else (o["c"], Y, m)
            s = (w, 1.0, 0.14) if o["axis"] == "x" else (0.14, 1.0, w)
            boxes.append(["", "", r2(c[0]), r2(c[1]), r2(c[2]), r2(s[0]), r2(s[1]), r2(s[2]), "", False, 1, 12 if o["axis"] == "x" else 3, "covonly"])
    # slabs: floor (minus stair holes) + ceiling skin underneath, roof on the top storey
    def minus(rects, h):
        out = []
        for r in rects:
            if not rect_overlap(r, h, -1e-6): out.append(r); continue
            hx0 = max(h[0], r[0]); hx1 = min(h[1], r[1]); hz0 = max(h[2], r[2]); hz1 = min(h[3], r[3])
            if hz1 < r[3] - 1e-6: out.append((r[0], r[1], hz1, r[3]))
            if hz0 > r[2] + 1e-6: out.append((r[0], r[1], r[2], hz0))
            if hx0 > r[0] + 1e-6: out.append((r[0], hx0, hz0, hz1))
            if hx1 < r[1] - 1e-6: out.append((hx1, r[1], hz0, hz1))
        return out
    for n, R in rooms.items():
        rr = R["r"]; f = R["f"]; Y = fy(f)
        pieces = [rr]
        for st in stairs:
            if st["s"]["hi"] == f: pieces = minus(pieces, st["fp"])
        fm = "basefloor" if f == -1 else FLOOR_MAT.get(R["t"], "wood")
        below = (f - 1) in floors and R["t"] != "annex"
        for p in pieces:
            box(((p[0] + p[1]) / 2, Y - 0.075, (p[2] + p[3]) / 2), (p[1] - p[0], 0.15, p[3] - p[2]), fm, grp(f))
            if below:
                box(((p[0] + p[1]) / 2, Y - 0.162, (p[2] + p[3]) / 2), (p[1] - p[0], 0.02, p[3] - p[2]), "plaster" if f == 0 else "ceil", grp(f - 1), collide=False)
        if (f + 1) not in floors or R["t"] == "annex":
            ytop = 0.0 if f == -1 else Y + 3.0
            if f == -1: continue
            box(((rr[0] + rr[1]) / 2, ytop - 0.075, (rr[2] + rr[3]) / 2), (rr[1] - rr[0], 0.15, rr[3] - rr[2]), "plaster", grp(f))
            box(((rr[0] + rr[1]) / 2, ytop - 0.162, (rr[2] + rr[3]) / 2), (rr[1] - rr[0], 0.02, rr[3] - rr[2]), "ceil", grp(f), collide=False)
    # stairs: visual flight, ramp collision, closet under the high half, rails round the well
    for st in stairs:
        s = st["s"]; d = st["d"]; foot = st["foot"]; top = st["top"]; P = st["P"]
        dx, dz = st["dv"]
        ry = math.degrees(math.atan2(-dx, -dz))
        svis.append([*v3(*foot), r2(ry), 1.0, r2(st["rise"] / 3.0), r2(st["run"] / 3.4), grp(s["lo"])])
        ramps.append([*v3(*foot), *v3(*top), 1.2, "", "", grp(s["lo"])])
        a_mid = s["a0"] + (s["a1"] - s["a0"]) * 0.4
        lo_, hi_ = sorted([a_mid, s["a1"]])
        Ylo = fy(s["lo"]); Yhi = fy(s["hi"])
        if s["axis"] == "z":
            box((s["c"], Ylo + 0.5, (lo_ + hi_) / 2), (1.2, 1.0, hi_ - lo_), "plaster", grp(s["lo"]))
        else:
            box(((lo_ + hi_) / 2, Ylo + 0.5, s["c"]), (hi_ - lo_, 1.0, 1.2), "plaster", grp(s["lo"]))
        fp = st["fp"]; hr = rooms[st["hi_r"]]["r"]
        if s["axis"] == "z":
            for xs in (fp[0], fp[1]):
                if min(abs(xs - hr[0]), abs(xs - hr[1])) > 0.12:
                    box((xs, Yhi + 0.5, (fp[2] + fp[3]) / 2), (0.08, 1.0, fp[3] - fp[2]), "rail", grp(s["hi"]))
            if min(abs(s["a0"] - hr[2]), abs(s["a0"] - hr[3])) > 0.12:
                box((s["c"], Yhi + 0.5, s["a0"]), (1.2, 1.0, 0.08), "rail", grp(s["hi"]))
        else:
            for zs in (fp[2], fp[3]):
                if min(abs(zs - hr[2]), abs(zs - hr[3])) > 0.12:
                    box(((fp[0] + fp[1]) / 2, Yhi + 0.5, zs), (fp[1] - fp[0], 1.0, 0.08), "rail", grp(s["hi"]))
            if min(abs(s["a0"] - hr[0]), abs(s["a0"] - hr[1])) > 0.12:
                box((s["a0"], Yhi + 0.5, s["c"]), (0.08, 1.0, 1.2), "rail", grp(s["hi"]))
    # doors: swing into the room further from the street
    depth = {n: i for i, n in enumerate(order)}
    nd = 0
    for o in opens:
        if o["kind"] != "door": continue
        nd += 1
        inner = o["A"] if depth[o["A"]] > depth[o["B"]] else o["B"]
        Y = fy(o["f"]); lf = o["leaf"]; sd_ = lf["sdir"]
        glb = "in_door_green" if rooms[inner]["t"] in ("lab", "stock", "base") else ("in_door_red" if rooms[inner]["t"] in ("count", "office") else "in_door_white")
        # leaf angle th: local +x -> (cos th, -sin th); open = base + swing * 98 deg
        if o["axis"] == "x":
            if lf["hinge_lo"]: hp = (o["a"], Y, o["c"]); base = 0.0; swing = -sd_        # +1 opens toward -z
            else: hp = (o["b"], Y, o["c"]); base = math.pi; swing = sd_                  # +1 opens toward +z
        else:
            if lf["hinge_lo"]: hp = (o["c"], Y, o["a"]); base = -math.pi * 0.5; swing = sd_     # +1 opens toward +x
            else: hp = (o["c"], Y, o["b"]); base = math.pi * 0.5; swing = -sd_                 # +1 opens toward -x
        doors.append([o["name"], *v3(*hp), r2(base), glb, lf["into"], float(swing), r2(o["w"]), o["start_open"]])
    for o in outer:
        if o["kind"] == "back":
            doors.append([o["name"], *v3(o["a"], 0.0, -D), 0.0, "in_door_green", o["room"], 1.0, 1.1, False])
        if o["kind"] == "fire":
            doors.append(["fire", *v3(o["a"], fy(o["f"]), -D), 0.0, "in_door_green", o["room"], 1.0, 1.0, False])
    # props out (+ collision box + cover)
    for p in props:
        Y = fy(p["f"]); glb = p["glb"]; w, h, d, cov, offz, tri = PROPS[glb]
        fw, fd = fp_of(glb, p["ry"])
        if glb in ("barricade", "sandbags", "pillar"):
            boxes.append([p["room"], "", r2(p["cx"]), r2(Y + h / 2), r2(p["cz"]), r2(fw), r2(h), r2(fd),
                          "concrete" if glb == "pillar" else ("sandbag" if glb == "sandbags" else "ply"), True, 1 if cov == "low" else 0, 15, "room"])
            continue
        ryr = math.radians(p["ry"])
        ox = p["cx"] - math.sin(ryr) * offz; oz = p["cz"] - math.cos(ryr) * offz
        jit = 0
        if glb == "in_table_flip": jit = rng.choice([-14, -8, 0, 9, 15])
        cb = None
        if cov:
            cb = [r2(p["cx"]), r2(Y), r2(p["cz"]), r2(fw), r2(h), r2(fd), cov == "low", 15]
        out_props.append([p["room"], glb, *v3(ox, Y, oz), p["ry"] + jit, tri, cb, bool(p.get("stash"))])
    # bulbs
    for n, R in rooms.items():
        rr = R["r"]; Y = fy(R["f"]); area = (rr[1] - rr[0]) * (rr[3] - rr[2])
        k = 1 if area < 13 else (2 if area < 40 else 3)
        col = {"lab": (0.8, 1.0, 0.72), "base": (1.0, 0.8, 0.52), "shop": (0.9, 0.95, 1.0)}.get(R["t"], (1.0, 0.78, 0.5))
        for i in range(k):
            t = (i + 0.5) / k
            if rr[1] - rr[0] > rr[3] - rr[2]: x = rr[0] + (rr[1] - rr[0]) * t; z = (rr[2] + rr[3]) / 2
            else: x = (rr[0] + rr[1]) / 2; z = rr[2] + (rr[3] - rr[2]) * t
            e = 1.9 if R["t"] != "bath" else 1.6
            bulbs.append([n, *v3(x, Y + 2.25, z), *[r2(c) for c in col], e, 6.0 if area > 12 else 5.2, False])
        for p in props:
            if p["room"] == n and p["glb"] == "in_tv_crate":
                bulbs.append([n, *v3(p["cx"], Y + 0.95, p["cz"]), 0.45, 0.6, 1.0, 1.5, 4.6, True])
    # facade / back windows (boarded), interior twin on the front rooms
    nfl = max(f for f in floors)
    Htop = 3.0 * nfl + 3.4
    for f in floors:
        if f < 0: continue
        Y = fy(f); x = X0 + 0.9
        while x < 7.2:
            if not (f == 0 and (-2.6 < x < -0.6 or (an and an["door"] - 1.2 < x < an["door"] + 1.2))):
                windows.append([*v3(x, Y + 1.5, 0.165), 0, "ext"])
                rn = room_at(f, x, -0.3)
                if rn and X0 + 0.5 < x < X1 - 0.5 and not any(o["axis"] == "z" and abs(o["c"] - x) < 0.8 and o["f"] == f for o in opens):
                    windows.append([*v3(x, Y + 1.5, -0.11), 180, rn])
            x += 2.1
        if f >= 1:
            x = X0 + 1.2
            while x < X1 - 0.6:
                if not (fire and fire["f"] == f and abs(x - fire["xc"]) < 1.2):
                    windows.append([*v3(x, Y + 1.5, -D - 0.165), 180, "ext"])
                x += 2.4
    # shell: facade + back brick skins, neighbour filler, annex shell, roof cap
    fh = [[-2.15, -1.05, 2.15]] + ([[an["door"] - 0.6, an["door"] + 0.6, 2.1]] if an else [])
    wall("x", 0.13, -2.6, 7.6, 0.0, Htop, "brick", fh, 0.06, "", "ext", False)
    box((2.5, Htop + 0.15, 0.2), (10.2, 0.3, 0.4), "concrete", "", "ext", False)
    bh = []
    for o in outer:
        if o["axis"] == "x" and abs(o["c"] + D) < 1e-6:
            bh.append([o["a"], o["b"], o["top"]] + ([o["bot"]] if o["bot"] > 0.01 else []))
    wall("x", -D - 0.13, -2.6, X1 + 0.1, 0.0, Htop, "brick", bh, 0.06, "", "ext", False)
    box(((X0 + X1) / 2, Htop - 0.2, -D / 2), (W + 0.2, 0.2, D + 0.3), "roof", "", "ext", False)
    if X1 < 7.45:
        if an:
            box(((X1 + 0.1 + 7.6) / 2, (3.0 + Htop) / 2, -D / 2 + 0.05), (7.6 - X1 - 0.1, Htop - 3.0, D + 0.2), "brick", "", "ext", True)
            box(((X1 + 0.1 + 7.6) / 2, 1.5, (an["zb"] - 0.1 + -D - 0.1) / 2), (7.6 - X1 - 0.1, 3.0, (an["zb"] - 0.1) - (-D - 0.1)), "brick", "", "ext", True)
            box((7.66, 1.5, an["zb"] / 2), (0.06, 3.0, -an["zb"]), "brick", "", "ext", False)
        else:
            box(((X1 + 0.1 + 7.6) / 2, Htop / 2, -D / 2 + 0.05), (7.6 - X1 - 0.1, Htop, D + 0.2), "brick", "", "ext", True)
    if an:
        eprops.append(["annexdoor", "in_door_green", *v3(an["door"] - 0.6, 0.0, 0.0), -105.0, False])
    # alleys
    box((8.6, -0.05, -D / 2), (2.2, 0.1, D), "concrete", "", "room", True, room="sidealley")
    box((9.65, 3.2, -D / 2 - 0.5), (0.2, 6.4, D + 2.0), "brick", "", "room", True, room="sidealley")
    box((3.55, -0.05, -D - AD / 2), (12.3, 0.1, AD), "concrete", "", "room", True, room="backalley")
    box((3.55, 1.8, -D - AD + 0.1), (12.5, 3.6, 0.2), "brick", "", "room", True, room="backalley")
    box((-2.65, 1.8, -D - AD / 2), (0.2, 3.6, AD), "brick", "", "room", True, room="backalley")
    eprops += [["sidealley", "rh_pallets", *v3(9.0, 0, -D * 0.4), 90, True], ["sidealley", "rh_trash_can", *v3(8.0, 0, -D * 0.72), 0, True],
               ["sidealley", "rh_dumpster", *v3(8.8, 0, -3.0), 90, True],
               ]
    # back-alley clutter clear of every back door / fire-escape foot (and the lookout's patrol line stays open)
    busy = [o["xc"] for o in outer if o["kind"] in ("back", "fire")] + ([fire_pts["footx"]] if fire_pts else [])
    def free_x(x, r): return all(abs(x - b) > r for b in busy)
    lk = [q[0] for g in guards if g["room"] == "backalley" for q in ([(g["x"], 0, g["z"])] + list(g["patrol"]))]
    def free_lk(x, r): return all(abs(x - b) > r for b in lk)
    dx_, cx_ = next(((x, x + c) for x in (4.6, 6.2, 2.4, 0.4, 5.4, 3.4) for c in (1.6, -1.6)
                     if free_x(x, 2.0) and free_x(x + c, 1.6) and -1.9 < x + c < 7.0
                     and (not (fire and lk) or (x < 3.6 and x + c < 3.9))), (6.2, 4.6))
    if fire and lk:
        # fire escape + lookout walking the far wall: keep the alley floor open (just trash bags)
        eprops += [["backalley", "rh_trash_bag", *v3(1.6, 0, -D - AD + 0.4), 0, False], ["backalley", "rh_trash_bag", *v3(6.6, 0, -D - AD + 0.35), 50, False]]
    else:
        eprops += [["backalley", "rh_dumpster", *v3(dx_, 0, -D - AD + 0.75), 180, True], ["backalley", "rh_crate_wood", *v3(cx_, 0, -D - AD + 0.6), 20, True],
                   ["backalley", "rh_trash_bag", *v3(dx_ - 1.3, 0, -D - AD + 0.5), 0, False]]
    if fire_pts:
        fp_ = fire_pts; Y = fp_["Y"]; xc = fp_["xc"]; z = fp_["z"]; sd = fp_["sd"]
        box((xc, Y - 0.075, z), (1.6, 0.15, 1.26), "metal", "", "room", True, room="backalley")
        ramps.append([*v3(fp_["topx"], Y, z), *v3(fp_["footx"], 0.0, z), 1.1, "metal", "backalley", ""])
        orails.append([*v3(xc - 0.8, Y + 0.5, -D - 1.36), *v3(xc + 0.8, Y + 0.5, -D - 1.36), 0.05, 1.0, "metal", "backalley"])
        orails.append([*v3(xc - sd * 0.8, Y + 0.5, -D - 0.14), *v3(xc - sd * 0.8, Y + 0.5, -D - 1.36), 0.05, 1.0, "metal", "backalley"])
        orails.append([*v3(fp_["topx"], Y + 0.5, -D - 1.36), *v3(fp_["footx"], 0.5, -D - 1.36), 0.05, 1.0, "metal", "backalley"])
    # ammo pickups: one per storey, largest room, free floor by a wall
    pickups = []
    for f in floors:
        rs = sorted([r for r in rooms.values() if r["f"] == f], key=lambda r: -(r["r"][1] - r["r"][0]) * (r["r"][3] - r["r"][2]))
        for R in rs:
            n = R["n"]; c = cpts[n]
            pickups.append(v3(c[0] + 0.6, fy(f) + 0.14, c[2])); break
    # squad sectors right after the breach
    sect_rooms = [entry] + [n for n in rooms if rooms[n]["f"] == 0 and rooms[n]["r"][3] > -0.01 and n != entry and any(
        (p[0] == entry and p[1] == n) or (p[1] == entry and p[0] == n) for p in portals)]
    for q in (choi, miller):
        rn = room_at(0, q[0], q[2])
        if rn is None or any(p["room"] == rn and p["glb"] not in DECOR and pt_rect_d(q[0], q[2], p["rect"]) < 0.4 for p in props):
            raise Bad(ID + " squad sector point blocked %s" % (q,))
    street_rooms = sorted({p[1] if p[0] in ("street", "sidealley", "backalley") else p[0] for p in portals
                           if (p[0] in ("street", "sidealley", "backalley")) != (p[1] in ("street", "sidealley", "backalley"))})
    vislinks = [[o["A"], o["B"]] for o in opens if o["kind"] == "sill"]
    # in-room obstacles for the AI's straight-line moves (padded by a capsule radius); stairwells carry the index of
    # their own portal so walking up / down that flight ignores them
    obst = {n: [] for n in rooms}
    for pr_ in props:
        if pr_["glb"] in DECOR: continue
        r_ = pr_["rect"]
        obst[pr_["room"]].append([r2(r_[0] - 0.3), r2(r_[1] + 0.3), r2(r_[2] - 0.3), r2(r_[3] + 0.3), -1])
    for o in opens:     # open door leaves stand in the room they swing into
        if o.get("leaf"):
            r_ = o["leaf"]["rect"]
            obst[o["leaf"]["into"]].append([r2(r_[0] - 0.3), r2(r_[1] + 0.3), r2(r_[2] - 0.3), r2(r_[3] + 0.3), -1])
    for st in stairs:
        pi_ = next(i for i, pp in enumerate(portals) if pp[2] and pp[2][0] == st["appr"])
        fp = st["fp"]
        for n in (st["lo_r"], st["hi_r"]):
            obst[n].append([r2(fp[0] - 0.3), r2(fp[1] + 0.3), r2(fp[2] - 0.3), r2(fp[3] + 0.3), pi_])
    # validation: guards / route points not inside props; nav corridor segments clear of collide props
    for g in guards:
        if g["room"] == "backalley": continue
        for p in props:
            if p["room"] == g["room"] and p["glb"] not in DECOR and pt_rect_d(g["x"], g["z"], p["rect"]) < 0.38:
                raise Bad("%s guard %d inside %s" % (ID, g["i"], p["glb"]))
    for n, segs in corridors.items():
        for (a, b) in segs:
            for p in props:
                if p["room"] == n and p["glb"] not in DECOR and seg_rect_d(a, b, p["rect"]) < 0.5:
                    raise Bad("%s corridor in %s blocked by %s" % (ID, n, p["glb"]))
    ver = "v2-" + hashlib.sha1(json.dumps(S, sort_keys=True).encode()).hexdigest()[:8]
    ROOMS = {n: [*[r2(v) for v in R["r"]], *yrange(R["f"])] for n, R in rooms.items()}
    ROOMS["sidealley"] = [*ALLEYS["sidealley"], -1.4, 6.0]
    ROOMS["backalley"] = [*ALLEYS["backalley"], -1.4, 6.0]
    out = dict(id=ID, tier=T, ver=ver, name=S["name"], desc=S["desc"], W=W, D=D, X0=X0, X1=r2(X1), floors=floors, alley=AD,
               rooms=ROOMS, room_f={n: R["f"] for n, R in rooms.items()}, room_t={n: R["t"] for n, R in rooms.items()},
               obst=obst, hubs={k: v3(*v) for k, v in hubs.items()},
               portals=[[p[0], p[1], [v3(*q) for q in p[2]], ((p[3].get("name") or "") if isinstance(p[3], dict) else (p[3] or ""))] for p in portals],
               walls=walls, boxes=boxes, ramps=ramps, orails=orails, stairvis=svis, doors=doors, props=out_props, bulbs=bulbs,
               windows=windows, eprops=eprops, pickups=pickups,
               guards=[[g["i"], g["room"], g["arch"], *v3(g["x"], g["y"], g["z"]), r2(g["yaw"]), g["hvt"], g["flank"], g["patrol"]] for g in guards],
               stash=v3(stash_p["cx"], fy(rooms[stash_room]["f"]), stash_p["cz"]), stash_room=stash_room, hvt_room=hvt_room, entry=entry,
               route=route, sectors=dict(choi=v3(*choi), miller=v3(*miller), rooms=sect_rooms), street_rooms=street_rooms, vislinks=vislinks,
               plan=dict(opens=[[o["kind"], o["axis"], r2(o["c"]), r2(o["a"]), r2(o["b"]), o["f"]] for o in opens] +
                         [[o["kind"], o["axis"], r2(o["c"]), r2(o["a"]), r2(o["b"]), o["f"]] for o in outer],
                         stairs=[[st["s"]["axis"], st["s"]["c"], st["s"]["a0"], st["s"]["a1"], st["s"]["lo"], st["s"]["hi"]] for st in stairs],
                         props=[[p["room"], p["glb"], *[r2(v) for v in p["rect"]], p["f"]] for p in props],
                         fire=fire_pts and [r2(fire_pts["xc"]), r2(fire_pts["topx"]), r2(fire_pts["footx"]), fire_pts["Y"]], annex=an))
    return out

def orig_plan():
    """plan-only record of the original AF-5 house (K-063 keeps it, built by raid.gd's hand-written code)."""
    R = {"hall": [-2.5, -0.7, -6.0, 0.0, 0], "front": [-0.7, 3.5, -6.0, 0.0, 0], "kitchen": [-2.5, 3.5, -11.0, -6.0, 0], "back": [-2.5, 3.5, -15.5, -11.0, 0],
         "houseb": [3.5, 7.6, -8.0, 0.0, 0], "up_hall": [1.5, 3.5, -15.5, 0.0, 1], "bed1": [-2.5, 1.5, -6.5, 0.0, 1], "bed2": [-2.5, 1.5, -15.5, -6.5, 1],
         "stash": [-2.5, 3.5, -5.5, 0.0, -1], "base": [-2.5, 3.5, -15.5, -5.5, -1]}
    G = [(-1.6, 0, -4.9), (2.6, 0, -3.5), (0.9, 0, -1.2), (-1.2, 0, -7.2), (1.6, 0, -9.6), (1.0, 0, -10.3), (0.2, 0, -13.8), (2.7, 1.4, -12.9),
         (2.7, 3.0, -9.4), (-1.4, 3.0, -3.0), (-1.6, 3.0, -12.1), (-0.2, 3.0, -9.2), (-0.4, -2.8, -7.4), (2.9, -2.8, -13.0), (-1.4, -2.8, -2.6),
         (2.4, -2.8, -1.6), (6.0, 0, -5.6), (1.0, 0, -16.6)]
    gr = ["hall", "front", "front", "kitchen", "kitchen", "kitchen", "back", "back", "up_hall", "bed1", "bed2", "bed2", "base", "base", "stash", "stash", "houseb", "backalley"]
    opens = [["front", "x", 0.0, -2.15, -1.05, 0], ["arch", "z", -0.7, -2.9, -0.9, 0], ["arch", "z", -0.7, -5.5, -3.7, 0], ["arch", "x", -6.0, -2.5, -0.7, 0],
             ["arch", "x", -6.0, -0.7, 0.6, 0], ["door", "x", -11.0, -0.6, 0.6, 0], ["back", "x", -15.5, -0.55, 0.55, 0], ["hole", "z", 3.5, -7.8, -6.4, 0],
             ["annexdoor", "x", 0.0, 4.8, 6.0, 0], ["door", "z", 1.5, -3.2, -2.0, 1], ["door", "z", 1.5, -8.8, -7.6, 1], ["sill", "z", 1.5, -5.8, -4.2, 1],
             ["sill", "z", 1.5, -11.6, -9.6, 1], ["door", "x", -5.5, 0.0, 1.2, -1], ["arch", "x", -5.5, -2.2, -1.0, -1]]
    return dict(id="K-063", tier=5, ver="orig", orig=True, name="The original AF-5 row house", W=6.0, D=15.5, X0=-2.5, X1=3.5, floors=[-1, 0, 1], alley=2.5,
                desc="T5 the hand-built E. Hagert St breach house: hall + front room, kitchen, back room, House B knocked through, basement stash, 2 bedrooms",
                rooms={k: v[:4] + [0, 0] for k, v in R.items()}, room_f={k: v[4] for k, v in R.items()},
                guards=[[i, gr[i], "", *G[i], 0, i == 14, False, []] for i in range(18)], stash=[1.0, -2.8, -2.4], stash_room="stash", hvt_room="stash",
                plan=dict(opens=opens, stairs=[["z", 2.7, -14.6, -10.9, 0, 1], ["z", -1.85, -10.5, -14.7, -1, 0]], props=[], fire=None,
                          annex=dict(x0=3.5, x1=7.6, zb=-8.0, door=5.4)))

def main():
    lays = {}; bad = 0
    for S in SPECS:
        try:
            lays[S["id"]] = build(S)
        except Bad as e:
            print("BAD", e); bad += 1
    if bad: sys.exit(1)
    lays["K-063"] = orig_plan()
    path = os.path.join(ROOT, "data", "raid_layouts.json")
    with open(path, "w") as f: json.dump({"layouts": lays}, f, separators=(",", ":"))
    for k, L in lays.items():
        if L.get("orig"): print(k, "orig"); continue
        print("%s T%d %-24s rooms %2d walls %3d boxes %3d props %3d doors %2d bulbs %2d guards %2d route %2d ver %s" % (
            k, L["tier"], L["name"], len(L["room_f"]), len(L["walls"]), len(L["boxes"]), len(L["props"]), len(L["doors"]), len(L["bulbs"]), len(L["guards"]), len(L["route"]), L["ver"]))
    print("wrote", path, os.path.getsize(path), "bytes")

if __name__ == "__main__":
    main()
