"""Spacious pass helper: how big can each enterable house get on its real block?
A footprint is valid when every rowhouse it overlaps is a same-row neighbour (same facing, front on the same street line),
because world.gd only redraws those facades unchanged; anything else (backs of the next street, corner houses, set-back
fronts) would be trimmed/removed = a visible facade change. The footprint must also stay inside its block parcel.
Mirrors world.gd raid_frame() / _cut_houses()."""
import json, math, os
from shapely.geometry import Polygon, box as sbox
from shapely.affinity import rotate, translate
from shapely.prepared import prep

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W = json.load(open(os.path.join(ROOT, 'data', 'world.json'), encoding='utf-8'))
L = json.load(open(os.path.join(ROOT, 'data', 'world_layout.json'), encoding='utf-8'))
HOUSES = []
for c in L['chunks'].values(): HOUSES += c['houses']
BLOCKS = []
for b in W['blocks']:
    for pt in b.get('parts', [b['poly']]):
        if len(pt) > 2: BLOCKS.append((b['id'], Polygon(pt).buffer(0)))
X0 = -2.5

def frame(door):
    a = door[2]; ex = (math.cos(a), -math.sin(a)); ez = (math.sin(a), math.cos(a))
    o = (door[0] + 1.6 * ex[0], door[1] + 1.6 * ex[1])
    return o, ex, ez, a

def to_local(F, p):
    o, ex, ez, a = F; d = (p[0] - o[0], p[1] - o[1])
    return (d[0] * ex[0] + d[1] * ex[1], d[0] * ez[0] + d[1] * ez[1])

def to_world(F, x, z):
    o, ex, ez, a = F
    return (o[0] + x * ex[0] + z * ez[0], o[1] + x * ex[1] + z * ez[1])

def wrap(v):
    while v > math.pi: v -= 2 * math.pi
    while v < -math.pi: v += 2 * math.pi
    return v

def local_houses(F, rad=40.0):
    out = []
    o = F[0]
    for h in HOUSES:
        if math.hypot(h[0] - o[0], h[1] - o[1]) > rad + h[3] + h[5]: continue
        bx = (math.cos(h[2]), -math.sin(h[2])); bz = (math.sin(h[2]), math.cos(h[2]))
        Q = []
        for sx, sz in ((-0.5, 0), (0.5, 0), (0.5, -1), (-0.5, -1)):
            wx = h[0] + bx[0] * sx * h[3] + bz[0] * sz * h[5]; wz = h[1] + bx[1] * sx * h[3] + bz[1] * sz * h[5]
            Q.append(to_local(F, (wx, wz)))
        mn = (min(q[0] for q in Q), min(q[1] for q in Q)); mx = (max(q[0] for q in Q), max(q[1] for q in Q))
        dy = wrap(h[2] - F[3]); flip = abs(dy) > math.pi / 2
        aligned = abs(abs(dy) - (math.pi if flip else 0.0)) <= 0.08
        cq = ((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2)
        out.append(dict(mn=mn, mx=mx, flip=flip, aligned=aligned, cq=cq, h=h))
    return out

def violations(F, LH, r):
    """r = [x0, x1, z0, z1] footprint in the raid frame (as main.gd _raid_open builds it)"""
    bad = []
    for e in LH:
        mn, mx = e['mn'], e['mx']
        if not (mx[0] > r[0] + 0.05 and mn[0] < r[1] - 0.05 and mx[1] > r[2] + 0.05 and mn[1] < r[3] - 0.05): continue
        if not e['aligned']:
            cq = e['cq']
            if r[0] < cq[0] < r[1] and r[2] < cq[1] < r[3]: bad.append(('angled-removed', e['h']))
            continue
        if not e['flip'] and abs(mx[1] - r[3]) < 1.0: continue          # same-row front: redrawn as-is
        bad.append(('flip' if e['flip'] else 'setback', e['h']))
    return bad

def block_of(F):
    p = to_world(F, -1.6, -1.0)
    from shapely.geometry import Point
    best = None
    for bid, poly in BLOCKS:
        d = poly.distance(Point(p))
        if best is None or d < best[0]: best = (d, bid, poly)
    return best[1], best[2]

def in_block(F, poly, r, tol=0.6):
    pts = [to_world(F, r[0], r[2]), to_world(F, r[1], r[2]), to_world(F, r[1], -0.5), to_world(F, r[0], -0.5)]
    return poly.buffer(tol).contains(Polygon(pts))

def fp(W_, D_):
    return [X0 - 0.14, X0 + W_ + 0.14, -D_ - 0.12, 0.06]

def ok(F, LH, poly, W_, D_):
    r = fp(W_, D_)
    return not violations(F, LH, r) and in_block(F, poly, r)

def best_fit(door, W_want, D_want, W_min, D_min):
    """largest (W, D) <= wanted (0.2 m steps) that is valid; never below the house's current size if that one is valid"""
    F = frame(door); LH = local_houses(F, 60.0); bid, poly = block_of(F)
    D = D_want
    while D > D_min + 1e-6 and not ok(F, LH, poly, W_min, D): D = round(D - 0.2, 2)
    Wd = W_want
    while Wd > W_min + 1e-6 and not ok(F, LH, poly, Wd, D): Wd = round(Wd - 0.2, 2)
    return Wd, D, ok(F, LH, poly, Wd, D), bid

if __name__ == "__main__":
    import sys
    R = {r['id']: r for r in json.load(open(os.path.join(ROOT, 'data', 'raids.json')))['raids']}
    BM = json.load(open(os.path.join(ROOT, 'data', 'block_missions.json'), encoding='utf-8'))['blocks']
    LAYS = json.load(open(os.path.join(ROOT, 'data', 'raid_layouts.json')))['layouts']
    LAYS.update(json.load(open(os.path.join(ROOT, 'data', 'mission_layouts.json')))['layouts'])
    doors = {k: v['door'] for k, v in R.items()}
    for b in BM.values():
        for m in b:
            if m.get('door') and m['id'] in LAYS: doors[m['id']] = m['door']
    nbad = 0
    for k in sorted(LAYS):
        if k not in doors: continue
        Lk = LAYS[k]; F = frame(doors[k]); LH = local_houses(F, 60.0); bid, poly = block_of(F)
        r = [-2.62, 3.62, -15.62, 0.06] if Lk.get('orig') else fp(Lk['W'], Lk['D'])
        v = violations(F, LH, r); ib = in_block(F, poly, r)
        if v or not ib:
            nbad += 1
            print("%-8s W %4.1f D %4.1f  %s  inblock=%s" % (k, Lk['W'], Lk['D'], sorted(set(x[0] for x in v)), ib))
    print("current layouts with problems:", nbad, "of", len([k for k in LAYS if k in doors]))
