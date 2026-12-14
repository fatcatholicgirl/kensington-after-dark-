"""AF-7 Phase 1D: sidewalk walk loops per block for residents + Afflicted -> data/population.json.
Each curb parcel ring is offset 1.15 m inward (sidewalk centre, 2.3 m Philly residential sidewalk), sampled every 2.5 m,
and every point is checked against the layout collision boxes (stoops, lamps, trees, cars, houses) like build_strongholds.
Loops are split where a point is blocked, so a walker only ever moves along a clear run of sidewalk.
run after build_philly.py:  python3 tools/build_population.py"""
import json, math
from shapely.geometry import Point, Polygon
W = json.load(open('data/world.json')); L = json.load(open('data/world_layout.json'))
REG = Polygon(W['bounds'])
boxes = []
for c in L['chunks'].values(): boxes += c['boxes']
def box_d(p, b):
    cx, cz, yaw, sx, sy, sz = b[:6]
    dx, dz = p[0] - cx, p[1] - cz
    lx = dx * math.cos(yaw) - dz * math.sin(yaw); lz = dx * math.sin(yaw) + dz * math.cos(yaw)
    return math.hypot(max(abs(lx) - sx / 2, 0), max(abs(lz) - sz / 2, 0))
BG = {}
for b in boxes: BG.setdefault((int(b[0] // 16), int(b[1] // 16)), []).append(b)
def clear(p, r):
    if not REG.buffer(-3).contains(Point(p)): return False
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            for b in BG.get((int(p[0] // 16) + i, int(p[1] // 16) + j), []):
                if box_d(p, b) < r: return False
    return True
STEP = 2.5
out = {}; tot = 0; kept = 0
for b in W['blocks']:
    runs = []
    for pt in b.get('parts', [b['poly']]):
        if len(pt) < 3: continue
        pg = Polygon(pt)
        if not pg.is_valid: pg = pg.buffer(0)
        inner = pg.buffer(-1.15)
        geoms = getattr(inner, 'geoms', [inner])
        for g in geoms:
            if g.is_empty or g.geom_type != 'Polygon': continue
            ring = g.exterior; n = int(ring.length // STEP)
            if n < 4: continue
            pts = [ring.interpolate(k / n, normalized=True) for k in range(n)]
            ok = [clear((q.x, q.y), 0.42) for q in pts]
            tot += n; kept += sum(ok)
            if all(ok):
                runs.append([[round(q.x, 2), round(q.y, 2)] for q in pts] + [[round(pts[0].x, 2), round(pts[0].y, 2)]])
                continue
            s0 = ok.index(False)          # rotate so we start at a blocked point -> runs never wrap
            cur = []
            for k in range(1, n + 1):
                i = (s0 + k) % n
                if ok[i]: cur.append([round(pts[i].x, 2), round(pts[i].y, 2)])
                else:
                    if len(cur) >= 3: runs.append(cur)
                    cur = []
            if len(cur) >= 3: runs.append(cur)
    out[b['id']] = runs
json.dump({'version': 1, 'step': STEP, 'blocks': out}, open('data/population.json', 'w'), separators=(',', ':'))
nr = sum(len(v) for v in out.values()); empty = [k for k, v in out.items() if not v]
print('blocks', len(out), 'runs', nr, 'points kept %d/%d' % (kept, tot), 'blocks without sidewalk run', empty)
