"""AF-7 Phase 1B: one Hong Shing Triad stronghold per block -> data/strongholds.json.
Picks the house front on the block that faces the widest open street space, then validates every prop / guard / stash
spot against the layout collision boxes and the block parcels (so nothing spawns inside a wall or a parked car).
run after build_philly.py:  python3 tools/build_strongholds.py"""
import json, math, random
from shapely.geometry import Point, Polygon
W = json.load(open('data/world.json')); L = json.load(open('data/world_layout.json'))
REG = Polygon(W['bounds'])
boxes, houses = [], []
for c in L['chunks'].values():
    boxes += c['boxes']; houses += c['houses']
def box_d(p, b):                      # distance from point to an oriented box footprint
    cx, cz, yaw, sx, sy, sz = b[:6]
    dx, dz = p[0] - cx, p[1] - cz
    lx = dx * math.cos(yaw) - dz * math.sin(yaw); lz = dx * math.sin(yaw) + dz * math.cos(yaw)
    ex = max(abs(lx) - sx / 2, 0); ez = max(abs(lz) - sz / 2, 0)
    return math.hypot(ex, ez)
BG = {}
for b in boxes:
    BG.setdefault((int(b[0] // 16), int(b[1] // 16)), []).append(b)
def clear(p, r):
    if not REG.buffer(-3).contains(Point(p)): return False
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            for b in BG.get((int(p[0] // 16) + i, int(p[1] // 16) + j), []):
                if box_d(p, b) < r: return False
    return True
parcels = {b['id']: [Polygon(pt) for pt in b.get('parts', [b['poly']]) if len(pt) > 2] for b in W['blocks']}
GUARDS = {1: ['lookout', 'dealer', 'dealer'], 2: ['lookout', 'dealer', 'dealer', 'gunman', 'gunman'],
          3: ['lookout', 'dealer', 'gunman', 'gunman', 'enforcer', 'enforcer'],
          4: ['lookout', 'dealer', 'gunman', 'enforcer', 'enforcer', 'enforcer', 'lieutenant'],
          5: ['lookout', 'gunman', 'gunman', 'enforcer', 'enforcer', 'enforcer', 'enforcer', 'commander']}
COVER = {1: 2, 2: 3, 3: 4, 4: 5, 5: 6}
KINDS = {1: 'corner front', 2: 'trap house', 3: 'distribution house', 4: 'fortified compound', 5: 'triad HQ'}
out = []; stats = {}
for b in W['blocks']:
    t = int(b['tier']); rnd = random.Random(hash(b['id']) & 0xffff)
    polys = parcels[b['id']]
    if not polys: continue
    best = None
    for h in houses:
        hp = (h[0], h[1])
        if not any(pg.buffer(1.0).contains(Point(hp)) for pg in polys): continue
        f = (math.sin(h[2]), math.cos(h[2]))
        score = 0
        for d in (4, 6, 8, 10):
            if clear((hp[0] + f[0] * d, hp[1] + f[1] * d), 1.2): score += 1
        if best is None or score > best[0]: best = (score, h, f)
    lot = False
    if best is None or best[0] < 2:               # no usable house front: fortified vacant lot on the parcel edge
        pg = max(polys, key=lambda q: q.area); cen = pg.centroid
        ring = pg.exterior; n = max(8, int(ring.length // 4))
        for k in range(n):
            q = ring.interpolate(k / n, normalized=True)
            nx, nz = q.x - cen.x, q.y - cen.y; ln = math.hypot(nx, nz) or 1
            f2 = (nx / ln, nz / ln)
            sc = sum(clear((q.x + f2[0] * d, q.y + f2[1] * d), 1.2) for d in (3, 5, 7, 9))
            if best is None or sc > best[0]:
                best = ((sc), [q.x, q.y, math.atan2(f2[0], f2[1]), 6.0, 3.0], f2); lot = True
    if best is None or best[0] < 1: continue
    _, h, f = best
    s = (f[1], -f[0])                                     # along the facade
    hx, hz, yaw, hw, hh = h[0], h[1], h[2], h[3], h[4]
    def at(a, d): return (round(hx + s[0] * a + f[0] * d, 2), round(hz + s[1] * a + f[1] * d, 2))
    props, guards = [], []
    tries = [(a, d) for d in (3.4, 5.2, 7.0, 8.6) for a in (-5, -2.5, 0, 2.5, 5, -7.5, 7.5)]
    rnd.shuffle(tries)
    used = []
    def free(p, r):
        return clear(p, r) and all(math.dist(p, q) > r + rq for q, rq in used)
    want = COVER[t]
    for a, d in tries:
        if len(props) >= want: break
        p = at(a, d)
        m = ['rh_barrier_jersey', 'rh_crate_wood', 'prop_pallet', 'rh_crate_wood', 'rh_barrier_jersey', 'ug_crates'][len(props) % 6]
        if free(p, 1.3):
            props.append([m, p[0], p[1], round(math.degrees(yaw) + (90 if m == 'rh_barrier_jersey' else rnd.uniform(-20, 20)), 1)]); used.append((p, 1.3))
    stash = None
    for a, d in [(0.8, 1.2), (-0.8, 1.2), (1.6, 1.6), (-1.6, 1.6), (0, 2.2), (2.6, 1.4), (-2.6, 1.4)]:
        p = at(a, d)
        if free(p, 0.6): stash = [p[0], p[1]]; used.append((p, 0.6)); break
    gt = [(a, d) for d in (2.2, 4.0, 6.2, 8.0, 9.5) for a in (-6, -3.5, -1.2, 1.2, 3.5, 6)]
    rnd.shuffle(gt)
    for role in GUARDS[t]:
        for a, d in list(gt):
            p = at(a, d)
            if free(p, 0.55):
                guards.append([role, p[0], p[1]]); used.append((p, 0.55)); gt.remove((a, d)); break
    if not stash or len(guards) < max(2, len(GUARDS[t]) - 2): continue
    out.append({'id': b['id'], 'tier': t, 'kind': 'fortified lot' if lot else KINDS[t], 'lot': lot, 'faction': 'hong_shing',
                'front': [round(hx, 2), round(hz, 2), round(yaw, 4), round(hw, 2), round(hh, 2)],
                'anchor': list(at(0, 6.0)), 'props': props, 'stash': stash, 'guards': guards})
    stats[t] = stats.get(t, 0) + 1
json.dump({'version': 1, 'faction': {'id': 'hong_shing', 'name': 'HONG SHING TRIAD', 'hanzi': '三合會', 'seal': '洪',
           'color': [0.86, 0.12, 0.1], 'accent': [0.85, 0.66, 0.24]}, 'strongholds': out}, open('data/strongholds.json', 'w'), indent=0)
print('strongholds', len(out), 'of', len(W['blocks']), 'per tier', dict(sorted(stats.items())),
      'guards', sum(len(o['guards']) for o in out), 'props', sum(len(o['props']) for o in out))
missing = sorted(set(b['id'] for b in W['blocks']) - set(o['id'] for o in out))
print('missing', missing)
