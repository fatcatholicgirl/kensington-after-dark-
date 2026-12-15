"""AF-7 1A.2: Philly street/block generator (replaces build_layout.py).
data/world.json (raw trace from tools/build_world.py) -> data/world.json (+parts, curb, frontage, ...) + data/world_layout.json (v2)
Numbers: PHILLY_STREETS.md.  Usage: kad_venv/bin/python tools/build_world.py && kad_venv/bin/python tools/build_philly.py"""
import json, math, random, heapq
import numpy as np, cv2
from scipy import ndimage
import shapely
from shapely.geometry import Polygon, MultiPolygon, LineString, Point, box as sbox
from shapely.ops import unary_union
from shapely.affinity import rotate as srot
from shapely.prepared import prep

# ---------------------------------------------------------------- constants (meters)
ROAD = 8.0            # residential one-way, curb to curb
LITTLE = 5.2          # little street (block splits)
AVE_HALF = 7.5        # Kensington Ave half width (15 m curb to curb)
SW = 2.3              # sidewalk
SW_AVE = 3.0
CURB_R = 3.0
CURB_H = 0.15
DEPTH = 11.5          # rowhouse depth
ALLEY = 3.2
YARD_H = 1.9
MASS_H = 6.8
SPLIT_MAX = 58.0      # split blocks whose short side is wider than this with a little street
CH = 96.0
R = random.Random(1977)
W = json.load(open('data/world.json'))
FAC = json.load(open('data/facades.json'))
HOUSE_V = [0, 1, 2, 3, 4, 5, 28, 29, 30, 31]; TALL_V = [6, 7]; AB_V = [8, 9, 16, 17, 18, 19]; STORE_V = [10, 11, 20, 21, 22, 23, 25, 26, 27]; COMM_V = [12, 13, 14, 24]; WARE_V = 15

chunks = {}
def ck(x, z): return '%d,%d' % (math.floor(x / CH), math.floor(z / CH))
def C(x, z):
    return chunks.setdefault(ck(x, z), {'inst': {}, 'houses': [], 'boxes': [], 'ramps': [], 'tris': {}, 'col': [], 'probe': []})
r2 = lambda v: round(float(v), 2)
def inst(model, x, z, yaw, sx=1.0, sy=1.0, sz=1.0, y=0.0):
    C(x, z)['inst'].setdefault(model, []).append([r2(x), r2(z), round(yaw, 4), round(sx, 3), round(sy, 3), round(sz, 3), r2(y)])
def box(x, z, yaw, w, h, d, y0=0.0, tag=''):
    C(x, z)['boxes'].append([r2(x), r2(z), round(yaw, 4), r2(max(w, 0.05)), r2(max(h, 0.05)), r2(max(d, 0.05)), r2(y0)])
def ramp(x, y, z, yaw, pitch, w, t, l):
    C(x, z)['ramps'].append([r2(x), round(y, 3), r2(z), round(yaw, 4), round(pitch, 4), r2(w), r2(t), r2(l)])
def tri_add(mat, tris, col=False, key=None):
    # tris: list of ((x,y,z),(x,y,z),(x,y,z)); assigned by centroid
    for t in tris:
        cx = (t[0][0] + t[1][0] + t[2][0]) / 3; cz = (t[0][2] + t[1][2] + t[2][2]) / 3
        c = C(cx, cz) if key is None else chunks.setdefault(key, {'inst': {}, 'houses': [], 'boxes': [], 'ramps': [], 'tris': {}, 'col': [], 'probe': []})
        flat = [round(v, 3) for p in t for v in p]
        if mat: c['tris'].setdefault(mat, []).extend(flat)
        if col: c['col'].extend(flat)

def curb_ramp(a0, b0, b1, a1):
    # A block-long triangle only 35 cm wide can give the player conflicting
    # floor normals against a parked car. Split both edges at the same intervals
    # so the ramp stays continuous and streams with the nearby street.
    length = max(math.dist(a0, b0), math.dist(a1, b1))
    count = max(1, math.ceil(length / 3.0))
    low, high = a0, a1
    for i in range(1, count + 1):
        t = i / count
        next_low = tuple(a + (b - a) * t for a, b in zip(a0, b0))
        next_high = tuple(a + (b - a) * t for a, b in zip(a1, b1))
        tri_add(None, [(low, next_low, next_high), (low, next_high, high)], col=True)
        low, high = next_low, next_high

def yaw_of(nx, nz): return math.atan2(nx, nz)          # local +z -> (nx, nz)
def polys(g):
    if g is None or g.is_empty: return []
    if g.geom_type == 'Polygon': return [g]
    if hasattr(g, 'geoms'): return [p for q in g.geoms for p in polys(q)]
    return []

def cap_tris(poly, y):
    out = []
    for piece in polys(poly):
        for chunk_piece in chunk_split(piece):
            tr = shapely.constrained_delaunay_triangles(chunk_piece)
            for t in tr.geoms:
                c = list(t.exterior.coords)[:3]
                out.append(tuple((p[0], y, p[1]) for p in c))
    return out
def chunk_split(p):
    x0, z0, x1, z1 = p.bounds
    out = []
    for i in range(math.floor(x0 / CH), math.floor(x1 / CH) + 1):
        for j in range(math.floor(z0 / CH), math.floor(z1 / CH) + 1):
            q = p.intersection(sbox(i * CH, j * CH, (i + 1) * CH, (j + 1) * CH))
            out += [g for g in polys(q) if g.area > 0.05]
    return out
def ring_walls(poly, y0, y1, max_len=20.0):
    """vertical quads around a polygon (outer + holes), split into <= max_len pieces; returns tris + segments (a, b, outward n)"""
    tris = []; segs = []
    for piece in polys(poly):
        rings = [piece.exterior] + list(piece.interiors)
        for ring in rings:
            cs = list(ring.coords)
            for i in range(len(cs) - 1):
                a, b = cs[i], cs[i + 1]; L = math.dist(a, b)
                if L < 0.05: continue
                t = ((b[0] - a[0]) / L, (b[1] - a[1]) / L); n = (t[1], -t[0])
                m = ((a[0] + b[0]) / 2 + n[0] * 0.05, (a[1] + b[1]) / 2 + n[1] * 0.05)
                if piece.contains(Point(m)): n = (-n[0], -n[1])
                k = max(1, int(math.ceil(L / max_len)))
                for s in range(k):
                    p0 = (a[0] + t[0] * L * s / k, a[1] + t[1] * L * s / k); p1 = (a[0] + t[0] * L * (s + 1) / k, a[1] + t[1] * L * (s + 1) / k)
                    tris.append(((p0[0], y0, p0[1]), (p1[0], y0, p1[1]), (p1[0], y1, p1[1])))
                    tris.append(((p0[0], y0, p0[1]), (p1[0], y1, p1[1]), (p0[0], y1, p0[1])))
                    segs.append((p0, p1, n))
    return tris, segs
def solid_prism(poly, h, mat_wall, mat_top, thick=0.6, graf=0.0):
    """visual prism + matching collision: one thin box per wall piece, set just inside the wall face"""
    tris, segs = ring_walls(poly, 0.0, h)
    tri_add(mat_wall, tris)
    tri_add(mat_top, cap_tris(poly, h))
    for p0, p1, n in segs:
        L = math.dist(p0, p1)
        if L < 0.1: continue
        cx = (p0[0] + p1[0]) / 2 - n[0] * thick / 2; cz = (p0[1] + p1[1]) / 2 - n[1] * thick / 2
        box(cx, cz, yaw_of(n[0], n[1]), L, h, thick)
        if graf and L > 2.6 and R.random() < graf:      # tags on blank side walls / yard walls
            gw = min(L - 0.4, R.uniform(1.6, 2.6)); mx = (p0[0] + p1[0]) / 2 + n[0] * 0.035; mz = (p0[1] + p1[1]) / 2 + n[1] * 0.035
            inst('graf', mx, mz, yaw_of(n[0], n[1]), gw, min(h - 0.3, gw * 0.5), R.randint(0, 5) + 1, R.uniform(0.2, 0.6))
            stats['graffiti'] = stats.get('graffiti', 0) + 1

# ---------------------------------------------------------------- 1. block kinds (same rules as Phase 1A)
el_raw = LineString(W['el'])
blocks = W['blocks']
lk = sorted([b for b in blocks if b['district'] == 'Lower Kensington' and b['tier'] <= 2], key=lambda b: -b['area'])
park_id = None; garage_id = lk[0]['id'] if lk else None      # 1A.3: no park inside the real bounds
REGION = Polygon(W['bounds']) if 'bounds' in W else None
for b in blocks:
    P = Polygon(b['poly']).buffer(0)
    k = 'rowhouse'
    if P.distance(el_raw) < 28: k = 'commercial'
    if b['area'] > 9000 and b['tier'] >= 3 and R.random() < 0.7: k = 'industrial'
    if b['tier'] >= 4 and R.random() < 0.25: k = 'industrial'
    if b['area'] < 4500 and R.random() < 0.16: k = 'vacant'
    if b['id'] == park_id: k = 'park'
    if b['id'] == garage_id: k = 'garage'
    b['kind'] = k; b['status'] = 'occupied'

# ---------------------------------------------------------------- 2. grow blocks so streets are ~8 m curb to curb (ridge-limited)
xs = [p[0] for b in blocks for p in b['poly']]; zs = [p[1] for b in blocks for p in b['poly']]
X0, Z0 = min(xs) - 40, min(zs) - 40; X1, Z1 = max(xs) + 40, max(zs) + 40; RES = 0.5
HH, WW = int((Z1 - Z0) / RES) + 1, int((X1 - X0) / RES) + 1
lab = np.zeros((HH, WW), np.int32)
for i, b in enumerate(blocks):
    pts = np.array([[(p[0] - X0) / RES, (p[1] - Z0) / RES] for p in b['poly']], np.int32); cv2.fillPoly(lab, [pts], i + 1)
D, ind = ndimage.distance_transform_edt(lab == 0, return_indices=True); D *= RES
L_ = lab[ind[0], ind[1]]
ridge = np.zeros_like(lab, bool); ridge[:, 1:] |= L_[:, 1:] != L_[:, :-1]; ridge[1:, :] |= L_[1:, :] != L_[:-1, :]
RD = ndimage.distance_transform_edt(~ridge) * RES
GROW = 4.5
# distance of every raster cell to the El line: blocks along Kensington Ave grow right up to the Ave curb
_a = np.array(W['el'][0], float); _b = np.array(W['el'][1], float); _d = _b - _a; _L = np.hypot(*_d); _t = _d / _L
_gz, _gx = np.mgrid[0:HH, 0:WW]; _px = X0 + _gx * RES - _a[0]; _pz = Z0 + _gz * RES - _a[1]
_s = np.clip(_px * _t[0] + _pz * _t[1], -60.0, _L + 60.0)
DE = np.hypot(_px - _t[0] * _s, _pz - _t[1] * _s); del _gz, _gx, _px, _pz, _s
# wide streets (Allegheny Ave, Frankford Ave): keep their half width clear of the grow
WIDEOK = np.full(lab.shape, 1, np.uint8)
for st_ in W.get('streets', []):
    hw_ = W.get('wide', {}).get(st_['name'])
    if not hw_ or st_['name'] == 'Kensington Ave': continue
    pts_ = np.array([[(p[0] - X0) / RES, (p[1] - Z0) / RES] for p in st_['pts']], np.int32)
    cv2.polylines(WIDEOK, [pts_], False, 0, thickness=int(2 * hw_ / RES) + 1)
WIDEOK = WIDEOK.astype(bool)
grown = {}
for i, b in enumerate(blocks):
    m = (((L_ == i + 1) & ((D <= GROW) | ((DE <= AVE_HALF + 14.0) & (D <= 24.0))) & (RD >= ROAD / 2)) | (lab == i + 1)) & WIDEOK
    m = m.astype(np.uint8)
    cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    ps = [Polygon([(X0 + p[0][0] * RES, Z0 + p[0][1] * RES) for p in c]).buffer(0) for c in cs if len(c) >= 3]
    ps = [p for p in ps if p.area > 50]
    if not ps: continue
    g = max(ps, key=lambda p: p.area).simplify(0.6).buffer(0)
    grown[b['id']] = g
# Kensington Ave: 15 m curb to curb under the El (extend past both ends so it runs to the map edge)
ax, az = W['el'][0]; bx, bz = W['el'][1]; ELL = math.hypot(bx - ax, bz - az); tv = ((bx - ax) / ELL, (bz - az) / ELL); nv = (tv[1], -tv[0])
el_ext = LineString([(ax - tv[0] * 60, az - tv[1] * 60), (bx + tv[0] * 60, bz + tv[1] * 60)])
corr = el_ext.buffer(AVE_HALF, cap_style=2)
corr_front = el_ext.buffer(AVE_HALF + SW_AVE, cap_style=2)

# ---------------------------------------------------------------- 3. parcels: corridor carve, little-street splits, rounded curbs
def mrr_axes(p):
    r = p.minimum_rotated_rectangle; c = list(r.exterior.coords)
    e1 = (c[1][0] - c[0][0], c[1][1] - c[0][1]); e2 = (c[2][0] - c[1][0], c[2][1] - c[1][1])
    l1, l2 = math.hypot(*e1), math.hypot(*e2)
    if l1 >= l2: u = (e1[0] / l1, e1[1] / l1); return u, l1, l2, r
    u = (e2[0] / l2, e2[1] / l2); return u, l2, l1, r
def split(p, depth=0):
    u, lon, sho, r = mrr_axes(p)
    if sho <= SPLIT_MAX or depth > 3 or lon < 30: return [p]
    c = r.centroid; L2 = lon + 40
    line = LineString([(c.x - u[0] * L2, c.y - u[1] * L2), (c.x + u[0] * L2, c.y + u[1] * L2)])
    rest = p.difference(line.buffer(LITTLE / 2, cap_style=2))
    out = []
    for q in polys(rest):
        if q.area > 300: out += split(q, depth + 1)
    return out or [p]
for b in blocks:
    g = grown.get(b['id'])
    if g is None: b['parts'] = []; continue
    g = g.difference(corr)
    parts = []
    for q in polys(g):
        if q.area < 250: continue
        if b['kind'] in ('rowhouse',): parts += split(q)
        else: parts.append(q)
    out = []
    for q in parts:
        rq = q.buffer(-CURB_R, join_style=2).buffer(CURB_R, join_style=1)
        rq = max(polys(rq), key=lambda x: x.area) if polys(rq) else q
        out.append(rq.simplify(0.25).buffer(0))
    b['_parts'] = [q for q in out if q.geom_type == 'Polygon' and q.area > 200]
    b['parts'] = [[[r2(x), r2(z)] for x, z in list(q.exterior.coords)[:-1]] for q in b['_parts']]
    if b['_parts']:
        big = max(b['_parts'], key=lambda q: q.area)
        b['poly'] = b['parts'][b['_parts'].index(big)]
        U = unary_union(b['_parts']); b['c'] = [r2(U.centroid.x), r2(U.centroid.y)]; b['area'] = round(U.area, 1)
blocks = [b for b in blocks if b.get('_parts')]
W['blocks'] = blocks
ALLP = unary_union([q for b in blocks for q in b['_parts']])
# the Ave corridor (15 m) is wider than the ROAD buffer, so join both halves through it explicitly
_hull = ALLP.buffer(ROAD, join_style=2).convex_hull
_wideb = [LineString(st_['pts']).buffer(W['wide'][st_['name']], cap_style=2).intersection(_hull) for st_ in W.get('streets', []) if st_['name'] in ('Frankford Ave', 'Allegheny Ave') and REGION is not None and LineString(st_['pts']).distance(REGION) < 2]
PLAY = unary_union([ALLP.buffer(ROAD, join_style=2), corr.intersection(_hull)] + _wideb)
PLAY = PLAY.buffer(-2, join_style=1).buffer(2)
PLAY = max(polys(PLAY), key=lambda g: g.area)
PLAY = Polygon(PLAY.exterior).simplify(1.0)

stats = {'houses': 0, 'stoops': 0, 'awnings': 0, 'stores': 0, 'vacant_lots': 0, 'alleys': 0, 'cars': 0, 'poles': 0, 'hydrants': 0, 'trees': 0, 'crosswalks': 0}
house_fp = []   # all house footprints (for overlap tests within a parcel)
probes = []

def place_row(F, a, b_, n, depth, variants, occupied, tall_p=0.15, store_ends=False, stoops=True, kind='res'):
    """continuous row of houses along frontage segment a->b (outward normal n). Returns list of footprints and vacant gaps."""
    L = math.dist(a, b_)
    if L < 4.0: return [], []
    t = ((b_[0] - a[0]) / L, (b_[1] - a[1]) / L)
    wide = variants == [WARE_V]
    target = 9.6 if wide else R.uniform(4.4, 5.0)
    k = max(1, int(round(L / target))); w = L / k
    fps, vac = [], []
    yaw = yaw_of(n[0], n[1])
    vac_run = 0
    for i in range(k):
        c0 = (a[0] + t[0] * w * (i + 0.5), a[1] + t[1] * w * (i + 0.5))
        d = depth
        fp = None
        while d >= 5.5:
            q = [(c0[0] - t[0] * w / 2, c0[1] - t[1] * w / 2), (c0[0] + t[0] * w / 2, c0[1] + t[1] * w / 2)]
            q += [(q[1][0] - n[0] * d, q[1][1] - n[1] * d), (q[0][0] - n[0] * d, q[0][1] - n[1] * d)]
            cand = Polygon(q)
            if cand.difference(F.buffer(0.25)).area < 0.4 and all(cand.intersection(o).area < 0.4 for o in occupied):
                fp = cand; break
            d -= 1.5
        if fp is None: continue
        # vacant gaps (Kensington): runs of 1-3 missing houses -> fenced lot
        if kind == 'res' and vac_run == 0 and 0 < i < k - 1 and R.random() < 0.06: vac_run = R.randint(1, 3)
        if vac_run > 0 and 0 < i < k - 1:
            vac_run -= 1; vac.append((fp, c0, t, n, w, d)); occupied.append(fp); continue
        vac_run = 0
        end = i in (0, k - 1)
        if store_ends and end and R.random() < 0.55: v = R.choice(STORE_V); stats['stores'] += 1
        elif variants == [WARE_V]: v = WARE_V
        elif kind == 'comm': v = R.choice(COMM_V) if R.random() < 0.7 else R.choice(TALL_V)
        elif R.random() < (0.2 if kind == 'res' else 0.1): v = R.choice(AB_V)     # 1A.3: ~20% boarded / sealed / burned
        elif R.random() < tall_p: v = R.choice(TALL_V)
        else: v = R.choice(variants)
        H = FAC[v]['H'] * R.uniform(0.97, 1.04)
        lit = 0 if FAC[v]['kind'] == 'abandoned' else (1 if R.random() < (0.9 if FAC[v]['kind'] == 'store' else 0.35) else 0)
        tint = round(R.uniform(0.62, 1.0), 2)
        cx, cz = c0[0], c0[1]
        C(cx, cz)['houses'].append([r2(cx), r2(cz), round(yaw, 4), r2(w), r2(H), r2(d), v, lit, tint])
        box(cx - n[0] * d / 2, cz - n[1] * d / 2, yaw, w, H, d)
        stats['houses'] += 1
        # 1A.3 grime: tags on the ground floor, window AC units upstairs (visual only, all above head height or flat on the wall)
        fk = FAC[v]['kind']
        if kind != 'ring' or R.random() < 0.5:
            if R.random() < (0.35 if fk in ('abandoned', 'warehouse') else 0.1):
                u_ = R.uniform(-w * 0.3, w * 0.3); gw = R.uniform(1.4, 2.4)
                inst('graf', cx + t[0] * u_ + n[0] * 0.035, cz + t[1] * u_ + n[1] * 0.035, yaw, gw, gw * 0.5, R.randint(0, 5) + 1, CURB_H + R.uniform(0.25, 0.9))
                stats['graffiti'] = stats.get('graffiti', 0) + 1
            if fk in ('house', 'store') and R.random() < 0.24:
                for side_ in (-1, 1):
                    if R.random() < 0.6:
                        u_ = side_ * (0.5 - 1.1 / 4.8) * w
                        inst('winac', cx + t[0] * u_, cz + t[1] * u_, yaw, 1.0, 1.0, 1.0, CURB_H + 4.25 if FAC[v]['H'] < 9 else CURB_H + 4.25 + 3.0 * R.randint(0, 1))
                        stats['winac'] = stats.get('winac', 0) + 1
        fps.append(fp); occupied.append(fp)
        # stoop (3 marble risers) + Kensington porch awning
        if stoops and FAC[v]['kind'] == 'house' and R.random() < 0.85:
            dx = (FAC[v]['door'] - 0.5) * w
            sx, sz = cx + t[0] * dx + n[0] * 0.45, cz + t[1] * dx + n[1] * 0.45
            inst('stoop', sx, sz, yaw, 1.0, 1.0, 1.0, CURB_H)
            pitch = math.atan2(0.54, 0.95)
            # collision ramp: slab whose top runs from the sidewalk at the stoop front to the door sill
            Lr = math.hypot(0.95, 0.54); th = 0.5
            mid = (sx, CURB_H + 0.27, sz)
            # move the slab down along its normal by th/2 so its top face is the slope
            nyl = math.cos(pitch); nhl = math.sin(pitch)    # slope normal: up + outward
            ramp(mid[0] - n[0] * nhl * th / 2, mid[1] - nyl * th / 2, mid[2] - n[1] * nhl * th / 2, yaw, pitch, 1.4, th, Lr)
            stats['stoops'] += 1
            if R.random() < 0.4:
                am = R.choice(['awning_g', 'awning_r', 'awning_w', 'awning_b', 'awning_y', 'awning_k'])
                inst(am, cx + t[0] * dx * 0.6 + n[0] * 0.0, cz + t[1] * dx * 0.6 + n[1] * 0.0, yaw, R.uniform(1.6, 2.6), 1.0, 1.0, 2.55 + CURB_H)
                stats['awnings'] += 1
    return fps, vac

def vacant_lot(fp, c0, t, n, w, d):
    yaw = yaw_of(n[0], n[1])
    a = (c0[0] - t[0] * w / 2 + n[0] * 0.0, c0[1] - t[1] * w / 2); b_ = (c0[0] + t[0] * w / 2, c0[1] + t[1] * w / 2)
    k = max(1, int(round(w / 3.66))); sw_ = w / k
    for i in range(k):
        x = a[0] + t[0] * sw_ * (i + 0.5) - n[0] * 0.15; z = a[1] + t[1] * sw_ * (i + 0.5) - n[1] * 0.15
        if k > 1 and i == 0 and R.random() < 0.5: continue            # a hole in the fence
        inst('fence_chainlink', x, z, math.atan2(-t[1], t[0]), sw_ / 3.66, 1.0, 1.0, CURB_H)
        box(x + (-t[1]) * 0.0, z, math.atan2(-t[1], t[0]), sw_, 2.75, 0.32, CURB_H)
    for i in range(R.randint(1, 3)):
        u = R.uniform(-w / 2 + 0.8, w / 2 - 0.8); v = R.uniform(1.5, d - 1.0)
        x = c0[0] + t[0] * u - n[0] * v; z = c0[1] + t[1] * u - n[1] * v
        m = R.choice(['rubble_concrete', 'rubble_wood', 'grass_tufts', 'grass_tufts', 'prop_trash_bags'])
        ry = R.uniform(0, 6.28); inst(m, x, z, ry, 1.0, 1.0, 1.0, CURB_H)
        if m != 'grass_tufts': prop_box(m, x, z, ry, CURB_H)
    stats['vacant_lots'] += 1

# glb prop AABBs (from the glb accessors): name -> (minx, miny, minz, maxx, maxy, maxz)
import struct
def glb_aabb(n):
    bb = open('assets/env/%s.glb' % n, 'rb').read(); l = struct.unpack('<I', bb[12:16])[0]; j = json.loads(bb[20:20 + l])
    mn = [1e9] * 3; mx = [-1e9] * 3
    for m in j['meshes']:
        for p in m['primitives']:
            a = j['accessors'][p['attributes']['POSITION']]
            mn = [min(x, y) for x, y in zip(mn, a['min'])]; mx = [max(x, y) for x, y in zip(mx, a['max'])]
    return mn + mx
AABB = {n: glb_aabb(n) for n in ['rh_sedan', 'veh_sedan', 'veh_suv', 'veh_van', 'rh_trash_can', 'rh_trash_bag', 'prop_trash_bags', 'rh_dumpster', 'rh_barrier_jersey', 'rh_traffic_cone', 'veh_police',
                                 'rh_recycle_bin', 'rh_mailbox_usps', 'prop_news_box', 'fence_chainlink', 'grass_tufts', 'rubble_wood', 'rubble_concrete', 'rh_street_lamp']}
def prop_box(m, x, z, yaw, y0=0.0):
    a = AABB[m]; cxl = (a[0] + a[3]) / 2; czl = (a[2] + a[5]) / 2
    c, s = math.cos(yaw), math.sin(yaw)
    wx = x + c * cxl + s * czl; wz = z - s * cxl + c * czl     # Basis(UP, yaw) * (cxl, 0, czl)
    box(wx, wz, yaw, a[3] - a[0], a[4] - a[1], a[5] - a[2], y0 + a[1])

# ---------------------------------------------------------------- 4. per parcel: plateau (sidewalk + curb), houses, mass, alleys, props
curb_edges = []     # (a, b, outward n, parcel kind, sidewalk width, parcel id) for cars/poles/crosswalks
FRONTS = []
IMPF = []
for b in blocks:
    for pi, P in enumerate(b['_parts']):
        kind = b['kind']
        near_ave = P.distance(el_ext) < AVE_HALF + 1.0
        F = P.buffer(-SW, join_style=2)
        if near_ave: F = F.difference(corr_front)
        F = max(polys(F), key=lambda q: q.area) if polys(F) else None
        mat = 'sidewalk_brick' if (b['tier'] <= 2 and R.random() < 0.3) else 'sidewalk'
        # plateau: top at CURB_H over the whole parcel, curb face, collision = top (inset) + 27 deg ramp ring
        tri_add(mat, cap_tris(P, CURB_H))
        ft, _ = ring_walls(P, 0.0, CURB_H, 12.0); tri_add('curb', ft)
        inner = P.buffer(-0.3, join_style=2); outer = P.buffer(0.05, join_style=2)
        tri_add(None, cap_tris(inner, CURB_H), col=True)
        # ramp ring: pair inner/outer by nearest points along the outer ring
        oc = list(outer.exterior.coords)
        for i in range(len(oc) - 1):
            a, b2 = oc[i], oc[i + 1]
            ia = inner.exterior.interpolate(inner.exterior.project(Point(a))); ib = inner.exterior.interpolate(inner.exterior.project(Point(b2)))
            A0 = (a[0], 0.0, a[1]); B0 = (b2[0], 0.0, b2[1]); A1 = (ia.x, CURB_H, ia.y); B1 = (ib.x, CURB_H, ib.y)
            curb_ramp(A0, B0, B1, A1)
        if F is None or F.area < 30: continue
        Fs = F.simplify(1.2)
        if kind in ('rowhouse', 'commercial', 'industrial'): IMPF.append(F)
        # curb edges for street furniture
        pc = list(P.simplify(1.0).exterior.coords)
        for i in range(len(pc) - 1):
            a, b2 = pc[i], pc[i + 1]; Lc = math.dist(a, b2)
            if Lc < 6: continue
            t = ((b2[0] - a[0]) / Lc, (b2[1] - a[1]) / Lc); n = (t[1], -t[0])
            m = ((a[0] + b2[0]) / 2 + n[0] * 0.3, (a[1] + b2[1]) / 2 + n[1] * 0.3)
            if P.contains(Point(m)): n = (-n[0], -n[1])
            ave = LineString([a, b2]).distance(el_ext) < AVE_HALF + 1.5
            curb_edges.append((a, b2, n, kind, SW_AVE if ave else SW, b['id'], ave, Lc, P))
        occupied = []
        alley = None; yard = None
        if kind in ('rowhouse', 'commercial', 'industrial'):
            u, lon, sho, rr = mrr_axes(Fs)
            fill = Fs.area / rr.area
            fc = list(Fs.exterior.coords)
            edges = []
            for i in range(len(fc) - 1):
                a, b2 = fc[i], fc[i + 1]; Le = math.dist(a, b2)
                if Le < 4.0: continue
                t = ((b2[0] - a[0]) / Le, (b2[1] - a[1]) / Le); n = (t[1], -t[0])
                mm = ((a[0] + b2[0]) / 2 + n[0] * 0.3, (a[1] + b2[1]) / 2 + n[1] * 0.3)
                if Fs.contains(Point(mm)): n = (-n[0], -n[1])
                para = abs(t[0] * u[0] + t[1] * u[1])
                edges.append((Le, a, b2, n, para))
            row_type = kind == 'rowhouse' and fill > 0.72 and sho >= 14
            if kind == 'industrial': variants, depth, sk = [WARE_V], 16.0, 'ind'
            elif kind == 'commercial': variants, depth, sk = HOUSE_V, 12.5, 'comm'
            else: variants, depth, sk = HOUSE_V, DEPTH, 'res'
            if row_type:
                if sho >= 2 * 8.5 + ALLEY + 3.0:
                    depth = min(DEPTH, (sho - ALLEY - 3.0) / 2)
                    c = rr.centroid; L2 = lon + 30
                    al = LineString([(c.x - u[0] * L2, c.y - u[1] * L2), (c.x + u[0] * L2, c.y + u[1] * L2)])
                    alley = al.buffer(ALLEY / 2, cap_style=2).intersection(P.buffer(-0.5))
                    yard_band = al.buffer(sho / 2 - depth + 0.0, cap_style=2)
                    yard = yard_band.intersection(F.buffer(-0.35)).difference(alley.buffer(0.02))
                    stats['alleys'] += 1
                else:
                    depth = sho / 2 + 0.2
                order = sorted([e for e in edges if e[4] > 0.8], key=lambda e: -e[0])
            else:
                order = sorted(edges, key=lambda e: -e[0])
            vacs = []
            for Le, a, b2, n, para in order:
                fps, vac = place_row(F, a, b2, n, depth, variants, occupied, store_ends=(sk == 'res'), kind=sk)
                vacs += vac
                if sk == 'res' or sk == 'comm': FRONTS.append((a, b2, n, b['tier']))
            for v in vacs: vacant_lot(*v)
            # mass: fills every corner/gap behind the facade line (0.35 m back), yards low, alley open, vacant lots open
            Fm = F.buffer(-0.35, join_style=2).intersection(Fs.buffer(-0.35, join_style=2))     # never in front of a house front (rows follow Fs)
            cut = unary_union([v[0].buffer(0.05, join_style=2) for v in vacs] + ([alley.buffer(0.02)] if alley is not None else []))
            if yard is not None:
                solid_prism(yard.difference(cut), YARD_H, 'yardwall', 'roof', graf=0.08)
                Fm = Fm.difference(yard.buffer(0.01))
            Fm = Fm.difference(cut) if not cut.is_empty else Fm
            for q in polys(Fm):
                if q.area > 1.0: solid_prism(q.simplify(0.15), MASS_H, 'mass', 'roof', graf=0.12)
            if alley is not None:
                tri_add('alley', cap_tris(alley, CURB_H + 0.01))
        elif kind == 'vacant':
            fc = list(F.simplify(1.0).exterior.coords)
            for i in range(len(fc) - 1):
                a, b2 = fc[i], fc[i + 1]; Le = math.dist(a, b2)
                if Le < 1: continue
                t = ((b2[0] - a[0]) / Le, (b2[1] - a[1]) / Le); k = max(1, int(round(Le / 3.66))); s_ = Le / k
                for j in range(k):
                    if j == k // 2 and i == 0: continue
                    x = a[0] + t[0] * s_ * (j + 0.5); z = a[1] + t[1] * s_ * (j + 0.5)
                    inst('fence_chainlink', x, z, math.atan2(-t[1], t[0]), s_ / 3.66, 1, 1, CURB_H)
                    box(x, z, math.atan2(-t[1], t[0]), s_, 2.75, 0.32, CURB_H)
            tri_add('dirt', cap_tris(F.buffer(-0.2), CURB_H + 0.01))
            for i in range(int(F.area / 60)):
                x0, z0, x1, z1 = F.bounds; x, z = R.uniform(x0, x1), R.uniform(z0, z1)
                if not F.buffer(-1.5).contains(Point(x, z)): continue
                m = R.choice(['rubble_concrete', 'rubble_wood', 'grass_tufts', 'grass_tufts', 'grass_tufts', 'prop_trash_bags', 'rh_trash_bag'])
                ry = R.uniform(0, 6.28); inst(m, x, z, ry, 1, 1, 1, CURB_H)
                if m != 'grass_tufts': prop_box(m, x, z, ry, CURB_H)
            stats['vacant_lots'] += 1
        elif kind == 'park':
            tri_add('grass', cap_tris(F, CURB_H + 0.01))
            fc = list(F.simplify(1.0).exterior.coords)
            for i in range(len(fc) - 1):
                a, b2 = fc[i], fc[i + 1]; Le = math.dist(a, b2)
                if Le < 1: continue
                t = ((b2[0] - a[0]) / Le, (b2[1] - a[1]) / Le); k = max(1, int(round(Le / 3.66))); s_ = Le / k
                for j in range(k):
                    if j in (k // 2, k // 2 + 1): continue          # gates
                    x = a[0] + t[0] * s_ * (j + 0.5); z = a[1] + t[1] * s_ * (j + 0.5)
                    inst('fence_chainlink', x, z, math.atan2(-t[1], t[0]), s_ / 3.66, 0.5, 1, CURB_H)
                    box(x, z, math.atan2(-t[1], t[0]), s_, 1.4, 0.32, CURB_H)
            for i in range(int(F.area / 110)):
                x0, z0, x1, z1 = F.bounds; x, z = R.uniform(x0, x1), R.uniform(z0, z1)
                if not F.buffer(-3).contains(Point(x, z)): continue
                s_ = R.uniform(0.8, 1.3); inst('tree', x, z, R.uniform(0, 6.28), s_, s_, s_, CURB_H); box(x, z, 0, 0.4 * s_, 3.0 * s_, 0.4 * s_, CURB_H); stats['trees'] += 1
        elif kind == 'garage':
            u, lon, sho, rr = mrr_axes(F)
            c = F.centroid; w_ = min(lon - 4, 62); d_ = min(sho - 4, 62)
            b['garage'] = [r2(c.x), r2(c.y), round(math.atan2(-u[1], u[0]), 4), r2(w_), r2(d_)]
            tri_add('alley', cap_tris(F, CURB_H + 0.01))

# ---------------------------------------------------------------- 5. map edge: facade ring facing in across the border streets (no invisible walls)
# 1A.3: every real street that leaves the map keeps going ~40 m as a dead stub behind a police barricade (jersey + fence) and
# ends at a facade row; the border streets themselves have real rowhouse fronts on their far side.
STUBS = []; BARR = []
for m in W.get('mouths', []):
    d = m['d']; half = m['half']; Ls = 70.0 if m['name'] == 'Kensington Ave' else 40.0
    s0 = m['p']
    e = None
    for k_ in np.arange(-8.0, 30.0, 0.5):
        if not PLAY.buffer(-0.2).contains(Point(s0[0] + d[0] * k_, s0[1] + d[1] * k_)): e = k_; break
    if e is None: continue
    st_ln = LineString([(s0[0] + d[0] * (e - 0.5), s0[1] + d[1] * (e - 0.5)), (s0[0] + d[0] * (e + Ls), s0[1] + d[1] * (e + Ls))])
    stub = st_ln.buffer(half, cap_style=2)
    if stub.intersection(ALLP).area > 4.0: continue        # the straight-out line runs into a parcel inside the map
    STUBS.append(stub)
    BARR.append((m['name'], (s0[0] + d[0] * (e + 1.2), s0[1] + d[1] * (e + 1.2)), d, half, Ls, e))
PLAY2 = unary_union([PLAY] + [q.buffer(0.01) for q in STUBS])
PLAY2 = Polygon(max(polys(PLAY2), key=lambda g: g.area).exterior).simplify(0.3)
ring_front = PLAY2.buffer(SW, join_style=2)
ring_out = PLAY2.buffer(60, join_style=2)
annulus = ring_out.difference(PLAY2)
tri_add('sidewalk', cap_tris(annulus, CURB_H))
ft, _ = ring_walls(Polygon(PLAY2.exterior), 0.0, CURB_H, 12.0); tri_add('curb', ft)
tri_add(None, cap_tris(ring_out.difference(PLAY2.buffer(0.3, join_style=2)), CURB_H), col=True)
oc = list(PLAY2.buffer(-0.05, join_style=2).exterior.coords); inr = PLAY2.buffer(0.3, join_style=2).exterior
def border_top(i):
    # Nearest-point projection at a corner can land on the adjoining street,
    # collapsing that end of the ramp. Prefer the matching sidewalk corner
    # when it maintains the 35 cm offset from both street edges.
    p = oc[i]
    corner = min(inr.coords, key=lambda v: math.dist(p, v))
    if math.dist(p, corner) < 0.7:
        dx, dz = corner[0] - p[0], corner[1] - p[1]
        def offset(q):
            return abs((q[0] - p[0]) * dz - (q[1] - p[1]) * dx) / math.dist(p, q)
        if all(abs(offset(q) - 0.35) < 0.01 for q in (oc[i - 1] if i else oc[-2], oc[i + 1])):
            return Point(corner)
    return inr.interpolate(inr.project(Point(p)))

tops = [border_top(i) for i in range(len(oc) - 1)]
tops.append(tops[0])
for i in range(len(oc) - 1):
    a, b2 = oc[i], oc[i + 1]
    ia, ib = tops[i], tops[i + 1]
    curb_ramp((a[0], 0, a[1]), (b2[0], 0, b2[1]), (ib.x, CURB_H, ib.y), (ia.x, CURB_H, ia.y))
rf = list(ring_front.simplify(1.0).exterior.coords)
ring_occ = []
for i in range(len(rf) - 1):
    a, b2 = rf[i], rf[i + 1]; Le = math.dist(a, b2)
    if Le < 4: continue
    t = ((b2[0] - a[0]) / Le, (b2[1] - a[1]) / Le); n = (t[1], -t[0])
    mm = ((a[0] + b2[0]) / 2 + n[0] * 0.3, (a[1] + b2[1]) / 2 + n[1] * 0.3)
    if not ring_front.contains(Point(mm)): n = (-n[0], -n[1])        # face inward (toward the play area)
    Fring = ring_out.difference(ring_front)
    place_row(Fring, a, b2, n, 10.0, HOUSE_V, ring_occ, kind='ring')
solid_prism(ring_out.difference(ring_front.buffer(0.35, join_style=2)), MASS_H, 'mass', 'roof')
# barricades across each street mouth: construction fence house-front to house-front + jersey barriers curb to curb
stats['barricades'] = 0
for nm, c_, d, half, Ls, e in BARR:
    nrm = (-d[1], d[0]); span = 2 * (half + SW) + 1.6
    yaw = math.atan2(-nrm[1], nrm[0])        # local +x along the barricade line
    k = max(2, int(round(span / 3.66))); sw_ = span / k
    for i in range(k):
        off = -span / 2 + (i + 0.5) * sw_
        x = c_[0] + nrm[0] * off; z = c_[1] + nrm[1] * off
        inst('fence_chainlink', x, z, yaw, sw_ / 3.66, 1.0, 1.0, CURB_H if abs(off) > half else 0.0)
    box(c_[0], c_[1], yaw, span, 2.9, 0.4, 0.0)
    nj = max(1, int((2 * half - 0.4) / 2.05))
    for i in range(nj):
        off = -half + 0.2 + (i + 0.5) * (2 * half - 0.4) / nj
        x = c_[0] - d[0] * 0.75 + nrm[0] * off; z = c_[1] - d[1] * 0.75 + nrm[1] * off
        inst('rh_barrier_jersey', x, z, yaw, 1.0, 1.0, 1.0); prop_box('rh_barrier_jersey', x, z, yaw)
    for i in range(R.randint(1, 3)):
        off = R.uniform(-half + 0.6, half - 0.6); x = c_[0] - d[0] * 2.2 + nrm[0] * off; z = c_[1] - d[1] * 2.2 + nrm[1] * off
        ry = R.uniform(0, 6.28); inst('rh_traffic_cone', x, z, ry); prop_box('rh_traffic_cone', x, z, ry)
    # backed-up traffic beyond the barricade (visual + collision, unreachable)
    for lane in ((-1.8, 1.8) if half > 5 else (0.0,)):
        s_ = 5.0
        while s_ < Ls - 8:
            if R.random() < 0.75:
                x = c_[0] + d[0] * s_ + nrm[0] * lane; z = c_[1] + d[1] * s_ + nrm[1] * lane
                mdl = R.choice(['rh_sedan', 'veh_sedan', 'veh_suv', 'veh_van'] + (['veh_police'] * 2 if s_ < 8 else []))
                yw = math.atan2(-d[1], d[0]) + R.uniform(-0.1, 0.1) + (math.pi if R.random() < 0.5 else 0.0)
                inst(mdl, x, z, yw); prop_box(mdl, x, z, yw)
            s_ += R.uniform(5.8, 7.5)
    stats['barricades'] += 1
# hard outer stop far behind the ring (never reachable; there are houses + mass in the way)

# impostor prisms (far silhouettes; Godot shows a chunk's impostor only while the chunk itself is not loaded)
IMPF.append(ring_out.difference(ring_front.buffer(0.4, join_style=2)))
for Fi in IMPF:
    q = Fi.simplify(1.5).buffer(-0.6, join_style=2)
    for piece in polys(q):
        if piece.area < 20: continue
        wt, _ = ring_walls(piece, 0.0, 7.3, 24.0); tri_add('imp', wt); tri_add('imp', cap_tris(piece, 7.3))
# ---------------------------------------------------------------- 5b. El station stair kiosks on the Kensington sidewalk (both curbs)
KIOSKS = []; KPOLY = []
for st in W['stations']:
    s0 = max(20.0, min(ELL - 20.0, (st[0] - ax) * tv[0] + (st[1] - az) * tv[1]))
    for sd in (-1.0, 1.0):
        yaw = math.atan2(-tv[1], tv[0])
        for ds in sorted(np.arange(-45.0, 45.5, 1.0), key=abs):     # nearest spot along the Ave where the sidewalk is continuous
            cx = ax + tv[0] * (s0 + ds) + nv[0] * sd * 8.6; cz = az + tv[1] * (s0 + ds) + nv[1] * sd * 8.6
            kp = Polygon([(cx + tv[0] * a_ * 2.25 + nv[0] * b_ * 0.7, cz + tv[1] * a_ * 2.25 + nv[1] * b_ * 0.7) for a_, b_ in ((1, 1), (1, -1), (-1, -1), (-1, 1))])
            if ALLP.contains(kp.buffer(0.1)) and not any(kp.distance(Point(k_[0], k_[1])) < 6 for k_ in KIOSKS):
                KIOSKS.append([r2(cx), r2(cz), round(yaw, 4), 4.5, 2.8, 1.4, CURB_H]); KPOLY.append(kp.buffer(0.6))
                box(cx, cz, yaw, 4.5, 2.8, 1.4, CURB_H)
                break
W['kiosks'] = KIOSKS
KPREP = prep(unary_union(KPOLY)) if KPOLY else None
# ---------------------------------------------------------------- 6. street furniture: cars (one side), poles+wires, hydrants, lamps, trees, trash
def side_rule(n): return (n[0] * 0.83 + n[1] * 0.56) > 0
pole_runs = []
for a, b2, n, kind, sw, bid, ave, Lc, Pp in curb_edges:
    t = ((b2[0] - a[0]) / Lc, (b2[1] - a[1]) / Lc)
    SWOK = prep(Pp.buffer(-0.25, join_style=2).difference(Pp.buffer(-sw + 0.3, join_style=2)))   # the sidewalk band of this parcel
    def ok(x, z): return SWOK.contains(Point(x, z)) and not (KPREP and KPREP.contains(Point(x, z)))
    park_side = ave or side_rule(n)
    # cars in the parking lane (not within 7 m of the corners)
    if park_side and kind != 'park' and not ave:     # Kensington Ave cars are placed between the El columns (section 8)
        s = 7.0
        while s < Lc - 7.0:
            if R.random() < (0.7 if ave else 0.6):
                lat = 1.15
                x = a[0] + t[0] * s + n[0] * lat; z = a[1] + t[1] * s + n[1] * lat
                if ave:   # keep cars between the El columns
                    pass
                m = R.choice(['rh_sedan', 'rh_sedan', 'veh_sedan', 'veh_suv', 'veh_van'])
                yaw = math.atan2(-t[1], t[0]) + (math.pi if R.random() < 0.15 else 0.0)
                if PLAY.contains(Point(x, z)) and not ALLP.contains(Point(x, z)):
                    inst(m, x, z, yaw); prop_box(m, x, z, yaw); stats['cars'] += 1
            s += R.uniform(5.6, 7.2)
    # utility poles on the other side (+wires), lamps at corners, hydrants
    if (not park_side or ave) and Lc > 14:
        s = R.uniform(4, 10); run = []
        while s < Lc - 3:
            x = a[0] + t[0] * s - n[0] * 0.45; z = a[1] + t[1] * s - n[1] * 0.45
            if not ok(x, z): s += R.uniform(28, 34); continue
            inst('pole', x, z, math.atan2(-t[1], t[0]), 1, 1, 1, CURB_H); box(x, z, 0, 0.32, 9.2, 0.32, CURB_H); run.append((x, z)); stats['poles'] += 1
            s += R.uniform(28, 34)
        for i in range(len(run) - 1):
            (x0, z0), (x1, z1) = run[i], run[i + 1]
            Ls_ = math.dist(run[i], run[i + 1])
            mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            for dy in [8.3, 7.7] + ([7.2, 6.9] if R.random() < 0.6 else []):      # 1A.3: tangles of extra cable/phone lines
                inst('wire', mx, mz, math.atan2(-t[1], t[0]) + R.uniform(-0.01, 0.01), Ls_, R.uniform(0.7, 1.6), 1, CURB_H + dy)
            if R.random() < 0.14:      # sneakers over the wire
                f_ = R.uniform(-0.25, 0.25)
                inst('sneakers', mx + t[0] * f_ * Ls_, mz + t[1] * f_ * Ls_, R.uniform(0, 6.28), 1, 1, 1, CURB_H + 7.7 - 0.35 * (1 - 4 * f_ * f_) - 0.02)
                stats['sneakers'] = stats.get('sneakers', 0) + 1
        for (px_, pz_) in run:          # service drops from the pole across the street to the far rowhouses
            if R.random() < 0.55:
                Ld = ROAD + SW + 0.45 + 0.2
                inst('wire', px_ + n[0] * Ld / 2, pz_ + n[1] * Ld / 2, math.atan2(-n[1], n[0]) + R.uniform(-0.25, 0.25), Ld, 0.55, 1, CURB_H + R.uniform(6.6, 7.3))
    # cobra-head lamp near one corner of each edge (arm over the road), hydrant near the other
    x = a[0] + t[0] * 1.6 - n[0] * 0.5; z = a[1] + t[1] * 1.6 - n[1] * 0.5
    if R.random() < 0.8 and ok(x, z):
        # Slide the K-046-A lamp along the curb to leave room at the exit.
        if (r2(x), r2(z)) == (408.97, -302.74): x, z = 409.0, -301.64
        dead = R.random() < 0.2          # 1A.3: a fifth of the cobra heads are out
        inst('rh_street_lamp_dead' if dead else 'rh_street_lamp', x, z, math.atan2(-n[1], n[0]), 1, 1, 1, CURB_H); box(x, z, 0, 0.34, 6.6, 0.34, CURB_H)
        stats['lamps_dead' if dead else 'lamps'] = stats.get('lamps_dead' if dead else 'lamps', 0) + 1
    if R.random() < 0.55:
        x = b2[0] - t[0] * 2.2 - n[0] * 0.55; z = b2[1] - t[1] * 2.2 - n[1] * 0.55
        if ok(x, z): inst('hydrant', x, z, 0.0, 1, 1, 1, CURB_H); box(x, z, 0, 0.36, 0.8, 0.36, CURB_H); stats['hydrants'] += 1
    # 1A.3: litter / leaves along the curb line, sidewalk stains
    s = R.uniform(2, 6)
    while s < Lc - 2:
        x = a[0] + t[0] * s - n[0] * R.uniform(0.3, sw - 0.5); z = a[1] + t[1] * s - n[1] * R.uniform(0.3, sw - 0.5)
        if ok(x, z):
            dk = R.choice([0, 0, 7, 7, 5, 4]); sc_ = R.uniform(0.9, 1.6)
            inst('dec', x, z, R.uniform(0, 6.28), sc_, dk + 1, sc_, CURB_H + 0.012); stats['decals'] = stats.get('decals', 0) + 1
        s += R.uniform(4.0, 9.0)
    # sparse tree pits + trash out front (residential)
    if kind in ('rowhouse', 'commercial') and not ave:
        s = 9.0
        while s < Lc - 9:
            r_ = R.random()
            x = a[0] + t[0] * s - n[0] * 0.7; z = a[1] + t[1] * s - n[1] * 0.7
            if not ok(x, z): r_ = 1.0
            if r_ < 0.08:
                # Move the tree, pit and trunk collision together at K-023-B.
                if (r2(x), r2(z)) == (196.33, -277.05): x, z = 196.11, -275.69
                sc = R.uniform(0.7, 1.0); inst('treepit', x, z, math.atan2(-t[1], t[0]), 1, 1, 1, CURB_H + 0.005)
                inst('tree', x, z, R.uniform(0, 6.28), sc, sc, sc, CURB_H); box(x, z, 0, 0.36 * sc, 3.0 * sc, 0.36 * sc, CURB_H); stats['trees'] += 1
            elif r_ < 0.3:
                m = R.choice(['rh_trash_can', 'rh_trash_bag', 'prop_trash_bags', 'prop_trash_bags', 'rh_trash_bag', 'rh_recycle_bin'])
                yaw = math.atan2(n[0], n[1]) + R.uniform(-0.4, 0.4)
                inst(m, x, z, yaw, 1, 1, 1, CURB_H); prop_box(m, x, z, yaw, CURB_H)
            s += R.uniform(6, 11)

# ---------------------------------------------------------------- 7. crosswalks + stop bars at intersections (corner -> across the cross street)
Pall = prep(ALLP.buffer(-0.01))
seen = []
for b in blocks:
    for P in b['_parts']:
        cs = list(P.simplify(2.5).exterior.coords)[:-1]
        nn = len(cs)
        for i in range(nn):
            pv, c, nx_ = cs[i - 1], cs[i], cs[(i + 1) % nn]
            for o in (pv, nx_):
                Lo = math.dist(c, o)
                if Lo < 6: continue
                d = ((c[0] - o[0]) / Lo, (c[1] - o[1]) / Lo)        # along the edge, out past the corner
                # find the opposite curb straight ahead
                hit = None
                for s in np.arange(2.0, 18.0, 0.5):
                    p = (c[0] + d[0] * s, c[1] + d[1] * s)
                    if ALLP.contains(Point(p)): hit = s; break
                if hit is None or hit < 4.5: continue
                off = 2.2   # crosswalk centre: 2.2 m back from the corner along the curb direction (inside the corner radius)
                nrm = (-d[1], d[0])
                p0 = (c[0] - d[0] * 0 + nrm[0] * 0, c[1])
                # put the crosswalk alongside the block edge line, just outside the block (in the cross street)
                cx = c[0] + d[0] * hit / 2; cz = c[1] + d[1] * hit / 2
                # shift toward the block edge so it lines the corner (inside the parcel's edge line)
                side = (o[0] - c[0], o[1] - c[1])
                q = (cx - d[0] * 0 + 0, cz)
                if any(math.dist((cx, cz), s_) < 4.0 for s_ in seen): continue
                seen.append((cx, cz))
                Lx = hit + 0.4; nb_ = max(3, int(round(Lx / 1.0)))
                for bi in range(nb_):                   # continental ladder: 0.55 m bars along the traffic, stacked across the street
                    off_ = -Lx / 2 + (bi + 0.5) * Lx / nb_
                    inst('cwbar', cx + d[0] * off_, cz + d[1] * off_, math.atan2(-d[1], d[0]), 0.55, 1, 3.0, 0.012)
                stats['crosswalks'] += 1

# ---------------------------------------------------------------- 7b. 1A.3 grime on the asphalt: cracks, patches, potholes, oil, matte puddles, litter;
# manholes with steam; under the El: wetter, oilier, steam + light shafts through the deck
ROADP = PLAY.difference(ALLP.buffer(0.25))
RPREP = prep(ROADP); CORP = prep(corr)
x0r, z0r, x1r, z1r = ROADP.bounds
nd = int(ROADP.area / 48)
W_ROAD = [(1, 30), (6, 14), (2, 10), (4, 16), (3, 14), (0, 8), (7, 5), (5, 3)]
W_EL = [(1, 12), (6, 8), (2, 6), (4, 22), (3, 26), (0, 8), (7, 4), (5, 14)]
def wpick(ws):
    r_ = R.uniform(0, sum(w_ for _, w_ in ws))
    for k_, w_ in ws:
        r_ -= w_
        if r_ <= 0: return k_
    return ws[-1][0]
placed = 0
for i in range(nd * 3):
    if placed >= nd: break
    x, z = R.uniform(x0r, x1r), R.uniform(z0r, z1r)
    if not RPREP.contains(Point(x, z)): continue
    under = CORP.contains(Point(x, z))
    k_ = wpick(W_EL if under else W_ROAD)
    sc_ = R.uniform(1.4, 3.2) if k_ in (1, 3, 4, 6) else R.uniform(0.9, 1.8)
    inst('dec', x, z, R.uniform(0, 6.28), sc_, k_ + 1, sc_ * R.uniform(0.7, 1.0), 0.006 + 0.0005 * (k_ % 4))
    placed += 1
stats['decals'] = stats.get('decals', 0) + placed
# manholes (mid-street), a few steaming
nm_ = 0
for i in range(int(ROADP.area / 900) * 4):
    if nm_ >= int(ROADP.area / 900): break
    x, z = R.uniform(x0r, x1r), R.uniform(z0r, z1r)
    if not ROADP.buffer(-2.0).contains(Point(x, z)): continue
    inst('rh_manhole', x, z, R.uniform(0, 6.28), 1, 1, 1, 0.0); nm_ += 1
    if R.random() < (0.6 if CORP.contains(Point(x, z)) else 0.15): inst('steam', x, z, R.uniform(0, 6.28)); stats['steam'] = stats.get('steam', 0) + 1
# under the El: light shafts through the deck gaps + extra steam
for k in range(int(ELL / 16.06) + 1):
    dd = 8.03 + k * 16.06 + 8.03
    for sd in (-1.0, 1.0):
        if R.random() < 0.45:
            x = ax + tv[0] * dd + nv[0] * sd * R.uniform(1.5, 4.5); z = az + tv[1] * dd + nv[1] * sd * R.uniform(1.5, 4.5)
            if PLAY.contains(Point(x, z)): inst('shaft', x, z, math.atan2(-tv[1], tv[0]) + R.uniform(-0.3, 0.3), R.uniform(0.8, 1.4), 1, 1); stats['shafts'] = stats.get('shafts', 0) + 1
    if R.random() < 0.12:
        x = ax + tv[0] * dd + nv[0] * R.uniform(-5, 5); z = az + tv[1] * dd + nv[1] * R.uniform(-5, 5)
        if PLAY.contains(Point(x, z)): inst('steam', x, z, R.uniform(0, 6.28)); stats['steam'] = stats.get('steam', 0) + 1

# ---------------------------------------------------------------- 8. the El (deck + columns moved to the curbs) + stations
cols = []
for k in range(int(ELL / 16.06) + 1):
    dd = 8.03 + k * 16.06
    x, z = ax + tv[0] * dd, az + tv[1] * dd
    yaw = math.atan2(-tv[1], tv[0])
    inst('el_deck', x, z, yaw); inst('el_cols', x, z, yaw)
    for lx in (-5.0, 5.0):
        for lz in (-7.0, 7.0):
            px = x + tv[0] * lx + nv[0] * lz; pz = z + tv[1] * lx + nv[1] * lz
            box(px, pz, yaw, 1.0, 1.4, 1.0); box(px, pz, yaw, 0.4, 5.6, 0.4); cols.append((px, pz))
# Kensington Ave parking: the El columns stand at the curb line, so cars park in the 10 m gaps between column pairs
for k in range(int(ELL / 16.06) + 1):
    dd = 8.03 + k * 16.06
    for sd in (-1.0, 1.0):
        if R.random() > 0.7: continue
        x = ax + tv[0] * dd + nv[0] * sd * 6.25; z = az + tv[1] * dd + nv[1] * sd * 6.25
        kerb = Point(ax + tv[0] * dd + nv[0] * sd * 8.3, az + tv[1] * dd + nv[1] * sd * 8.3)
        if not ALLP.contains(kerb) or ALLP.contains(Point(x, z)): continue          # only along a real curb, never in a cross street mouth
        m = R.choice(['rh_sedan', 'rh_sedan', 'veh_sedan', 'veh_suv', 'veh_van'])
        yaw = math.atan2(-tv[1], tv[0]) + (math.pi if sd > 0 else 0.0)
        inst(m, x, z, yaw); prop_box(m, x, z, yaw); stats['cars'] += 1
W['el_frame'] = {'a': [ax, az], 't': tv, 'n': nv, 'len': ELL}
W['station_names'] = W.get('station_names') or ['STATION'] * len(W['stations'])
W['el_col_lateral'] = 7.0; W['el_deck_scale'] = 7.0 / 2.9
# station headhouse kiosks on the Kensington sidewalk (boxes are built in Godot with matching collision)
W['play'] = [[r2(x), r2(z)] for x, z in list(PLAY.exterior.coords)[:-1]]
W['boundary'] = W.get('bounds', W['play']); W['edge'] = W['play']; W['skyline_outer'] = [[r2(x), r2(z)] for x, z in list(ring_out.exterior.coords)[:-1]]
W['ave'] = {'half': AVE_HALF, 'sw': SW_AVE}

# ---------------------------------------------------------------- 9. walk route (A* on 2 m grid through streets/sidewalks), spawn
G = 2.0
x0_, z0_, x1_, z1_ = PLAY.bounds
nx_, nz_ = int((x1_ - x0_) / G) + 1, int((z1_ - z0_) / G) + 1
FRONT_U = unary_union([max(polys(q.buffer(-SW, join_style=2)), key=lambda g: g.area) for b in blocks for q in b['_parts'] if polys(q.buffer(-SW, join_style=2))])
solid = prep(unary_union([FRONT_U.buffer(0.6)] + [Point(c_).buffer(1.2) for c_ in cols]))
nearp = prep(ALLP.buffer(2.6))
inside = prep(PLAY.buffer(-1.5))
free = np.zeros((nx_, nz_), bool); pen = np.ones((nx_, nz_))
for i in range(nx_):
    for j in range(nz_):
        pt = Point(x0_ + i * G, z0_ + j * G)
        if inside.contains(pt) and not solid.contains(pt):
            free[i, j] = True
            if nearp.contains(pt): pen[i, j] = 6.0
print('free cells', int(free.sum()), 'of', free.size)
def cell(x, z): return (int(round((x - x0_) / G)), int(round((z - z0_) / G)))
def nearest_free(x, z):
    ci, cj = cell(x, z)
    for r in range(0, 200):
        for i in range(ci - r, ci + r + 1):
            for j in range(cj - r, cj + r + 1):
                if 0 <= i < nx_ and 0 <= j < nz_ and free[i, j]: return (i, j)
def astar(a, b):
    openq = [(0, a)]; came = {a: None}; g = {a: 0}
    while openq:
        _, cur = heapq.heappop(openq)
        if cur == b: break
        for di, dj, w in ((1, 0, 1), (-1, 0, 1), (0, 1, 1), (0, -1, 1), (1, 1, 1.414), (1, -1, 1.414), (-1, 1, 1.414), (-1, -1, 1.414)):
            n_ = (cur[0] + di, cur[1] + dj)
            if not (0 <= n_[0] < nx_ and 0 <= n_[1] < nz_) or not free[n_]: continue
            if di and dj and not (free[cur[0] + di, cur[1]] and free[cur[0], cur[1] + dj]): continue
            ng = g[cur] + w * pen[n_]
            if ng < g.get(n_, 1e18):
                g[n_] = ng; came[n_] = cur
                heapq.heappush(openq, (ng + math.hypot(b[0] - n_[0], b[1] - n_[1]), n_))
    if b not in came: return []
    out = []; c_ = b
    while c_: out.append(c_); c_ = came[c_]
    return out[::-1]
e0 = W.get('el_inside', [[ax, az]])[0]
spawn = (e0[0] + tv[0] * 45, e0[1] + tv[1] * 45)
W['spawn'] = [r2(spawn[0]), r2(spawn[1])]
if REGION is not None:
    cc = REGION.centroid; bc = list(REGION.exterior.coords)[:-1]
    inner_c = [(p[0] + (cc.x - p[0]) * 0.12, p[1] + (cc.y - p[1]) * 0.12) for p in bc]
    far = sorted(inner_c, key=lambda p: -math.dist(p, spawn))[:3]
    targets = [spawn] + far + [(cc.x, cc.y), tuple(W.get('hq_marker', [cc.x, cc.y])), spawn]
else:
    targets = [spawn, (x0_ + 120, z0_ + 90), (x0_ + 520, z0_ + 60), (x1_ - 120, z0_ + 300), (x1_ - 300, z1_ - 700), (200, 300), spawn]
route = []
for k in range(len(targets) - 1):
    fa, fb = nearest_free(*targets[k]), nearest_free(*targets[k + 1])
    if fa is None or fb is None: print('no free near', targets[k], targets[k + 1]); continue
    pth = astar(fa, fb)
    if not pth: print('route gap', targets[k], targets[k + 1]); continue
    ls = LineString([(x0_ + i * G, z0_ + j * G) for i, j in pth]).simplify(1.0)
    route += [[r2(x), r2(z)] for x, z in ls.coords]
W['walk_route'] = route
for b in blocks: b.pop('_parts', None); b.pop('lot', None)
json.dump(W, open('data/world.json', 'w'), separators=(',', ':'))
json.dump({'version': 2, 'chunk': CH, 'chunks': chunks}, open('data/world_layout.json', 'w'), separators=(',', ':'))
ninst = sum(len(v) for c in chunks.values() for v in c['inst'].values())
print('chunks', len(chunks), 'inst', ninst, 'boxes', sum(len(c['boxes']) for c in chunks.values()), 'ramps', sum(len(c['ramps']) for c in chunks.values()),
      'tris', sum(len(v) // 9 for c in chunks.values() for v in c['tris'].values()), 'coltris', sum(len(c['col']) // 9 for c in chunks.values()))
print(stats, 'parcels', sum(len(b['parts']) for b in blocks), 'blocks', len(blocks), 'route', len(route), round(LineString(route).length))
