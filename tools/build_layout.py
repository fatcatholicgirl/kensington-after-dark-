"""AF-7 1A: data/world.json -> data/world_layout.json (streamable chunks of instanced buildings/props + collision boxes).
Facade convention: env-kit buildings face local +z; yaw = atan2(nx, nz) puts +z on the outward (street) normal.
Usage: kad_venv/bin/python tools/build_layout.py"""
import json, math, random
from shapely.geometry import Polygon, LineString, Point
from shapely.ops import unary_union
W = json.load(open('data/world.json'))
R = random.Random(1977)
CH = 96.0
# name: width, zmin, zmax, x centre offset, height
MOD = {'rh_row3': (15.2, -10.06, 7.51, 0.0, 10.2), 'rh_narrow': (4.8, -10.06, 7.51, 0.0, 10.6), 'rh_abandoned': (5.4, -10.06, 7.51, 0.0, 10.4),
       'rh_corner': (7.6, -10.5, 7.31, -0.4, 10.6), 'bld_rowhouse': (5.9, -4.52, 6.01, 0.0, 10.85), 'bld_shop': (6.0, -4.07, 5.8, 0.0, 7.45),
       'bld_warehouse': (15.8, -7.2, 11.71, 1.75, 9.9)}
chunks = {}
def ck(x, z): return '%d,%d' % (math.floor(x / CH), math.floor(z / CH))
def inst(model, x, z, yaw, sx=1.0, sy=1.0, sz=1.0):
    chunks.setdefault(ck(x, z), {'inst': {}, 'boxes': []})['inst'].setdefault(model, []).append([round(x, 2), round(z, 2), round(yaw, 4), round(sx, 3), round(sy, 3), round(sz, 3)])
def box(x, z, yaw, w, h, d, y0=0.0):
    chunks.setdefault(ck(x, z), {'inst': {}, 'boxes': []})['boxes'].append([round(x, 2), round(z, 2), round(yaw, 4), round(w, 2), round(h, 2), round(d, 2), round(y0, 2)])
el = LineString(W['el'])
bnd = unary_union([Polygon(b['poly']).buffer(0) for b in W['blocks']]).buffer(22, join_style=2).buffer(-12, join_style=2)
if bnd.geom_type != 'Polygon': bnd = max(bnd.geoms, key=lambda g: g.area)
W['boundary'] = [[round(x, 2), round(z, 2)] for x, z in list(bnd.simplify(2.5).exterior.coords)[:-1]]
# ---- Kensington Ave under the El: carve a 21 m corridor out of every block (traced blocks overlap the El line in the NE)
from shapely.geometry.polygon import orient
corr = el.buffer(10.5, cap_style=2)
keep = []
for b in W['blocks']:
    P = Polygon(b['poly']).buffer(0).difference(corr)
    if P.geom_type != 'Polygon':
        P = max(getattr(P, 'geoms', [P]), key=lambda g: g.area) if not P.is_empty else P
    if P.is_empty or P.area < 400: continue
    P = orient(P.simplify(0.8).buffer(0), 1.0)
    if P.geom_type != 'Polygon': P = max(P.geoms, key=lambda g: g.area)
    b['poly'] = [[round(x, 2), round(z, 2)] for x, z in list(P.exterior.coords)[:-1]]
    b['area'] = round(P.area, 1); b['c'] = [round(P.centroid.x, 2), round(P.centroid.y, 2)]
    keep.append(b)
W['blocks'] = keep
blocks = W['blocks']
# ---- block kinds
lk = sorted([b for b in blocks if b['district'] == 'Lower Kensington'], key=lambda b: -b['area'])
park_id = lk[0]['id']; garage_id = lk[2]['id']
for b in blocks:
    P = Polygon(b['poly']).buffer(0)
    b['_P'] = P
    k = 'rowhouse'
    if P.distance(el) < 28: k = 'commercial'
    if b['area'] > 9000 and b['tier'] >= 3 and R.random() < 0.7: k = 'industrial'
    if b['tier'] >= 4 and R.random() < 0.25: k = 'industrial'
    if b['area'] < 4500 and R.random() < 0.12: k = 'vacant'
    if b['id'] == park_id: k = 'park'
    if b['id'] == garage_id: k = 'garage'
    b['kind'] = k
    b['status'] = 'occupied'
stats = {}
def edge_depth(P, mid, n):
    """distance from an edge midpoint inward until leaving the polygon"""
    ln = LineString([mid, (mid[0] - n[0] * 120, mid[1] - n[1] * 120)])
    inter = ln.intersection(P)
    return inter.length if not inter.is_empty else 10.0
def place_row(P, a, b_, kind, near_el, tier):
    ax, az = a; bx, bz = b_
    L = math.hypot(bx - ax, bz - az)
    if L < 7: return
    tx, tz = (bx - ax) / L, (bz - az) / L
    nx, nz = tz, -tx                                     # outward if polygon is CCW in image coords? test below
    mid = (ax + tx * L / 2, az + tz * L / 2)
    if P.contains(Point(mid[0] + nx * 1.0, mid[1] + nz * 1.0)): nx, nz = -nx, -nz
    depth = edge_depth(P, (mid[0] - nx * 0.3, mid[1] - nz * 0.3), (nx, nz))
    yaw = math.atan2(nx, nz)
    if kind == 'industrial': pool = [('bld_warehouse', 6), ('rh_abandoned', 1)]
    elif kind == 'commercial' or near_el: pool = [('bld_shop', 5), ('rh_corner', 2), ('rh_row3', 2), ('bld_rowhouse', 1)]
    else: pool = [('rh_row3', 6), ('rh_narrow', 2), ('rh_abandoned', 1 + tier), ('bld_rowhouse', 2)]
    s = min(9.0, L * 0.18)                                # leave the corners to the corner fillers
    end = L - s
    while end - s > 3.0:
        room = end - s
        cand = [(m, w) for m, w in pool if MOD[m][0] <= room]
        if not cand:
            # brick filler for the remainder
            w = room; c = s + w / 2
            fd = min(16.0, depth * 0.5); h = R.uniform(8.5, 10.5)
            cx, cz = ax + tx * c - nx * fd / 2, az + tz * c - nz * fd / 2
            inst('box_brick', cx, cz, yaw, w, h, fd); box(cx, cz, yaw, w, h, fd)
            break
        tot = sum(w for _, w in cand); r = R.random() * tot
        for m, w in cand:
            r -= w
            if r <= 0: break
        mw, z0, z1, xo, h = MOD[m]
        full = z1 - z0
        sz = max(0.32, min(1.0, depth * 0.5 / full))
        c = s + mw / 2
        # place so the module front (z1*sz) sits on the lot line
        ox = ax + tx * c - nx * z1 * sz - tx * xo
        oz = az + tz * c - nz * z1 * sz - tz * xo
        # yaw rotates local x onto (cos, -sin) == +t or -t: flip x offset sign accordingly
        inst(m, ox, oz, yaw, 1.0, 1.0, sz)
        fz = (z1 - z0) * sz; front = 1.6 * sz if m.startswith('rh_') else 0.0
        bc = (z1 + z0) / 2 * sz
        box(ox + nx * (bc - front / 2), oz + nz * (bc - front / 2), yaw, mw * 0.98, h, fz - front)
        stats[m] = stats.get(m, 0) + 1
        s += mw
def corner_fill(P, verts):
    n = len(verts)
    for i in range(n):
        p = verts[i]; a = verts[i - 1]; b_ = verts[(i + 1) % n]
        # interior bisector
        v1 = (a[0] - p[0], a[1] - p[1]); v2 = (b_[0] - p[0], b_[1] - p[1])
        l1 = math.hypot(*v1) or 1; l2 = math.hypot(*v2) or 1
        if l1 < 7 or l2 < 7: continue
        bi = (v1[0] / l1 + v2[0] / l2, v1[1] / l1 + v2[1] / l2); lb = math.hypot(*bi)
        if lb < 0.2: continue
        bi = (bi[0] / lb, bi[1] / lb)
        size = min(10.0, l1 * 0.5, l2 * 0.5)
        c = (p[0] + bi[0] * size * 0.62, p[1] + bi[1] * size * 0.62)
        if not P.contains(Point(c)): continue
        yaw = math.atan2(v1[0] / l1, v1[1] / l1)
        h = R.uniform(9.0, 11.5)
        inst('box_brick', c[0], c[1], yaw, size * 1.05, h, size * 1.05); box(c[0], c[1], yaw, size, h, size)
for b in blocks:
    P = b['_P']; kind = b['kind']
    lot = P.buffer(-2.6, join_style=2)
    if lot.is_empty or lot.geom_type != 'Polygon': continue
    lot = lot.simplify(1.2)
    vs = list(lot.exterior.coords)[:-1]
    b['lot'] = [[round(x, 2), round(z, 2)] for x, z in vs]
    near_el = P.distance(el) < 28
    cx, cz = P.centroid.x, P.centroid.y
    if kind in ('rowhouse', 'commercial', 'industrial'):
        for i in range(len(vs)):
            place_row(lot, vs[i], vs[(i + 1) % len(vs)], kind, near_el and LineString([vs[i], vs[(i + 1) % len(vs)]]).distance(el) < 30, b['tier'])
        corner_fill(lot, vs)
    elif kind == 'park':
        for _ in range(int(P.area / 220)):
            for _t in range(20):
                x = R.uniform(P.bounds[0], P.bounds[2]); z = R.uniform(P.bounds[1], P.bounds[3])
                if lot.buffer(-3).contains(Point(x, z)):
                    s_ = R.uniform(0.8, 1.3); inst('tree', x, z, R.uniform(0, 6.28), s_, s_, s_); box(x, z, 0, 0.5, 3, 0.5); break
        for _ in range(int(P.area / 90)):
            x = R.uniform(P.bounds[0], P.bounds[2]); z = R.uniform(P.bounds[1], P.bounds[3])
            if lot.contains(Point(x, z)): inst('grass_tufts', x, z, R.uniform(0, 6.28))
    elif kind == 'vacant':
        for _ in range(int(P.area / 160)):
            x = R.uniform(P.bounds[0], P.bounds[2]); z = R.uniform(P.bounds[1], P.bounds[3])
            if lot.contains(Point(x, z)):
                m = R.choice(['grass_tufts', 'grass_tufts', 'rubble_concrete', 'rubble_wood', 'prop_trash_bags'])
                inst(m, x, z, R.uniform(0, 6.28))
                if m.startswith('rubble'): box(x, z, 0, 2.0, 0.8, 2.0)
    elif kind == 'garage':
        # parking garage: open concrete deck structure (3 levels) -> procedural instances of 'box_concrete'
        mr = lot.minimum_rotated_rectangle
        c = mr.centroid; co = list(mr.exterior.coords)
        e0 = (co[1][0] - co[0][0], co[1][1] - co[0][1]); e1 = (co[2][0] - co[1][0], co[2][1] - co[1][1])
        w = math.hypot(*e0) * 0.8; d = math.hypot(*e1) * 0.8; yaw = math.atan2(-e0[1], e0[0])
        b['garage'] = [round(c.x, 2), round(c.y, 2), round(yaw, 4), round(w, 2), round(d, 2)]
    # fences on vacant / park edges
    if kind in ('vacant', 'park'):
        for i in range(len(vs)):
            a = vs[i]; bb = vs[(i + 1) % len(vs)]; L = math.hypot(bb[0] - a[0], bb[1] - a[1])
            t = ((bb[0] - a[0]) / max(L, 0.01), (bb[1] - a[1]) / max(L, 0.01)); yaw = math.atan2(-t[1], t[0])
            n_ = int(L / 3.66)
            for k in range(n_):
                if kind == 'park' and k % 6 == 3: continue            # park gates
                x = a[0] + t[0] * (k + 0.5) * 3.66; z = a[1] + t[1] * (k + 0.5) * 3.66
                inst('fence_chainlink', x, z, yaw)
            if n_ > 0: box(a[0] + t[0] * L / 2, a[1] + t[1] * L / 2, yaw, L, 2.7, 0.2) if kind == 'vacant' else None
    # street furniture along every block edge (on the sidewalk / curb lane)
    pv = list(P.simplify(1.5).exterior.coords)[:-1]
    for i in range(len(pv)):
        a = pv[i]; bb = pv[(i + 1) % len(pv)]; L = math.hypot(bb[0] - a[0], bb[1] - a[1])
        if L < 12: continue
        t = ((bb[0] - a[0]) / L, (bb[1] - a[1]) / L); n = (t[1], -t[0])
        m_ = (a[0] + t[0] * L / 2, a[1] + t[1] * L / 2)
        if P.contains(Point(m_[0] + n[0], m_[1] + n[1])): n = (-n[0], -n[1])
        yaw_out = math.atan2(n[0], n[1])
        for k in range(int(L / 32)):
            d_ = 10 + k * 32
            if d_ > L - 6: break
            x = a[0] + t[0] * d_ - n[0] * 0.7; z = a[1] + t[1] * d_ - n[1] * 0.7
            inst('rh_street_lamp', x, z, math.atan2(-n[1], n[0])); box(x, z, 0, 0.3, 6, 0.3)
        for k in range(int(L / 7)):
            if R.random() < (0.32 if b['tier'] <= 2 else 0.22):
                d_ = 4 + k * 7
                if d_ > L - 4: break
                x = a[0] + t[0] * d_ + n[0] * 1.3; z = a[1] + t[1] * d_ + n[1] * 1.3
                m = R.choice(['rh_sedan', 'rh_sedan', 'veh_sedan', 'veh_suv', 'veh_van'])
                yaw = math.atan2(-t[1], t[0]) + (math.pi if R.random() < 0.5 else 0)
                inst(m, x, z, yaw); box(x, z, yaw, 4.7, 1.5, 1.9)
        for k in range(int(L / 23)):
            if R.random() < 0.5:
                d_ = 7 + k * 23 + R.uniform(-2, 2)
                if d_ > L - 3: break
                x = a[0] + t[0] * d_ - n[0] * 1.6; z = a[1] + t[1] * d_ - n[1] * 1.6
                m = R.choice(['rh_trash_can', 'rh_trash_bag', 'prop_trash_bags', 'rh_dumpster', 'rh_recycle_bin', 'rh_mailbox_usps', 'prop_news_box'])
                inst(m, x, z, yaw_out + R.uniform(-0.3, 0.3))
                if m in ('rh_dumpster', 'rh_mailbox_usps'): box(x, z, yaw_out, 2.0, 1.4, 1.3)
# ---- the El along Kensington Ave + stations
cols = []
ax, az = W['el'][0]; bx, bz = W['el'][1]
L = math.hypot(bx - ax, bz - az); t = ((bx - ax) / L, (bz - az) / L)
yaw = math.atan2(-t[1], t[0]); n = (t[1], -t[0])
for k in range(int(L / 16.06) + 1):
    d = 8.03 + k * 16.06
    x, z = ax + t[0] * d, az + t[1] * d
    inst('el_section', x, z, yaw)
    for lx in (-5.0, 5.0):
        for lz in (-2.9, 2.9):
            px = x + t[0] * lx + n[0] * lz; pz = z + t[1] * lx + n[1] * lz
            box(px, pz, yaw, 1.0, 8.0, 1.0); cols.append((px, pz))
W['el_frame'] = {'a': [ax, az], 't': t, 'n': n, 'len': L}
names = ['TIOGA', 'WESTMORELAND', 'ALLEGHENY', 'CAMBRIA', 'SOMERSET', 'HUNTINGDON']
W['station_names'] = names
# ---- invisible map edge + outer skyline ring
ring = bnd.buffer(4, join_style=2).simplify(2.0)
W['edge'] = [[round(x, 2), round(z, 2)] for x, z in list(ring.exterior.coords)[:-1]]
# facade ring just outside the walkable edge: real rowhouse modules facing in (the world doesn't end in a blank wall)
ring_f = bnd.buffer(14, join_style=2).simplify(3.0)
cf = list(ring_f.exterior.coords)[:-1]
nring = 0
for i in range(len(cf)):
    a = cf[i]; b_ = cf[(i + 1) % len(cf)]; L_ = math.hypot(b_[0] - a[0], b_[1] - a[1])
    if L_ < 6: continue
    t = ((b_[0] - a[0]) / L_, (b_[1] - a[1]) / L_); n = (t[1], -t[0])
    m_ = (a[0] + t[0] * L_ / 2, a[1] + t[1] * L_ / 2)
    if not ring_f.contains(Point(m_[0] + n[0], m_[1] + n[1])): n = (-n[0], -n[1])   # n points inward
    yaw = math.atan2(n[0], n[1]); d_ = 0.0
    while d_ < L_ - 4.0:
        m = R.choice(['rh_row3', 'rh_narrow', 'rh_abandoned', 'bld_shop', 'rh_row3'])
        w = MOD[m][0]
        if d_ + w > L_ + 2.0: m = 'rh_narrow'; w = MOD[m][0]
        cx = a[0] + t[0] * (d_ + w / 2) - n[0] * (MOD[m][2] - 0.2); cz = a[1] + t[1] * (d_ + w / 2) - n[1] * (MOD[m][2] - 0.2)
        inst(m, cx, cz, yaw); nring += 1
        d_ += w
print('facade ring modules', nring)
outer = bnd.buffer(34, join_style=2).simplify(3.0)
W['skyline_outer'] = [[round(x, 2), round(z, 2)] for x, z in list(outer.exterior.coords)[:-1]]
# ---- spawn: free street point nearest the start arrow (origin)
allbox = [bx_ for c in chunks.values() for bx_ in c['boxes']]
blk_union = unary_union([b['_P'] for b in blocks])
best = None
for r in range(0, 60, 2):
    for k in range(24):
        a_ = k / 24 * 2 * math.pi; px, pz = r * math.cos(a_), r * math.sin(a_)
        if blk_union.contains(Point(px, pz)): continue
        if min(math.hypot(q[0] - px, q[1] - pz) - max(q[3], q[5]) / 2 for q in allbox) < 2.5: continue
        best = (px, pz); break
    if best: break
W['spawn'] = [round(best[0], 2), round(best[1], 2)]
print('spawn', W['spawn'])
for b in blocks: b.pop('_P', None)
lay = {'chunk': CH, 'chunks': chunks}
json.dump(W, open('data/world.json', 'w'), separators=(',', ':'))
json.dump(lay, open('data/world_layout.json', 'w'), separators=(',', ':'))
ninst = sum(len(v) for c in chunks.values() for v in c['inst'].values()); nbox = sum(len(c['boxes']) for c in chunks.values())
from collections import Counter
print('chunks', len(chunks), 'instances', ninst, 'boxes', nbox, 'kinds', Counter(b['kind'] for b in blocks))
print('modules', stats, 'park', park_id, 'garage', garage_id)
print('max inst/chunk', max(sum(len(v) for v in c['inst'].values()) for c in chunks.values()))
# ---- walk-test route: grid A* through the streets, spawn -> NW -> N -> NE -> E -> back SW (tests every district)
import heapq
from shapely.prepared import prep
G = 4.0
x0_, z0_, x1_, z1_ = bnd.bounds
nx_, nz_ = int((x1_ - x0_) / G) + 1, int((z1_ - z0_) / G) + 1
solid = prep(unary_union([Polygon(b['poly']).buffer(0.8) for b in W['blocks']] + [Point(c_).buffer(1.6) for c_ in cols]))
inside = prep(bnd.buffer(-3))
near = prep(unary_union([Polygon(b['poly']).buffer(4.0) for b in W['blocks']]))
free = [[False] * nz_ for _ in range(nx_)]
pen = [[1.0] * nz_ for _ in range(nx_)]
for i in range(nx_):
    for j in range(nz_):
        pt = Point(x0_ + i * G, z0_ + j * G)
        free[i][j] = inside.contains(pt) and not solid.contains(pt)
        if free[i][j] and near.contains(pt): pen[i][j] = 6.0   # keep to the street centre (parked cars along the curb)
def cell(x, z): return (int(round((x - x0_) / G)), int(round((z - z0_) / G)))
def nearest_free(x, z):
    ci, cj = cell(x, z)
    for r in range(0, 120):
        for i in range(ci - r, ci + r + 1):
            for j in range(cj - r, cj + r + 1):
                if 0 <= i < nx_ and 0 <= j < nz_ and free[i][j]: return (i, j)
def astar(a, b):
    openq = [(0, a)]; came = {a: None}; g = {a: 0}
    while openq:
        _, cur = heapq.heappop(openq)
        if cur == b: break
        for di, dj, w in ((1,0,1),(-1,0,1),(0,1,1),(0,-1,1),(1,1,1.414),(1,-1,1.414),(-1,1,1.414),(-1,-1,1.414)):
            n_ = (cur[0] + di, cur[1] + dj)
            if not (0 <= n_[0] < nx_ and 0 <= n_[1] < nz_) or not free[n_[0]][n_[1]]: continue
            if di and dj and not (free[cur[0] + di][cur[1]] and free[cur[0]][cur[1] + dj]): continue
            ng = g[cur] + w * pen[n_[0]][n_[1]]
            if ng < g.get(n_, 1e18):
                g[n_] = ng; came[n_] = cur
                heapq.heappush(openq, (ng + math.hypot(b[0] - n_[0], b[1] - n_[1]), n_))
    if b not in came: return []
    out = []; c_ = b
    while c_: out.append(c_); c_ = came[c_]
    return out[::-1]
targets = [(0, 0), (x0_ + 120, z0_ + 90), (x0_ + 520, z0_ + 60), (x1_ - 120, z0_ + 300), (x1_ - 300, z1_ - 700), (200, 300), (0, 0)]
route = []
for k in range(len(targets) - 1):
    pth = astar(nearest_free(*targets[k]), nearest_free(*targets[k + 1]))
    if not pth: print('route gap', targets[k], targets[k + 1]); continue
    ls = LineString([(x0_ + i * G, z0_ + j * G) for i, j in pth]).simplify(2.0)
    route += [[round(x, 1), round(z, 1)] for x, z in ls.coords]
W['walk_route'] = route
print('walk route pts', len(route), 'len m', round(LineString(route).length))
json.dump(W, open('data/world.json', 'w'), separators=(',', ':'))
