import json, math, sys, os
SKIP = os.environ.get('SKIP', '')
from PIL import Image, ImageDraw
W = json.load(open('data/world.json')); L = json.load(open('data/world_layout.json'))
cx, cz, half, S = [float(v) for v in sys.argv[1:5]] if len(sys.argv) > 4 else (650, -300, 1100, 0.45)
out = sys.argv[5] if len(sys.argv) > 5 else '/workspace/kad_work/philly_dbg.png'
N = int(half * 2 * S)
im = Image.new('RGB', (N, N), (28, 28, 34)); d = ImageDraw.Draw(im)
P = lambda x, z: ((x - cx + half) * S, (z - cz + half) * S)
d.polygon([P(*p) for p in W['play']], fill=(45, 45, 52))
for b in W['blocks']:
    for part in b['parts']: d.polygon([P(*p) for p in part], fill=(150, 150, 150))
col = {'mass': (90, 60, 55), 'yardwall': (110, 100, 80), 'roof': None, 'alley': (70, 70, 80), 'dirt': (110, 90, 60), 'grass': (50, 90, 50)}
for c in L['chunks'].values():
    for m, fl in c['tris'].items():
        cc = col.get(m)
        if not cc or 'tri' in SKIP: continue
        for i in range(0, len(fl), 9):
            if m in ('mass', 'yardwall'): continue
            d.polygon([P(fl[i], fl[i + 2]), P(fl[i + 3], fl[i + 5]), P(fl[i + 6], fl[i + 8])], fill=cc)
for c in L['chunks'].values():
    for bx in ([] if 'box' in SKIP else c['boxes']):
        x, z, yaw, w, h, dd, y0 = bx
        ux, uz = math.cos(yaw), -math.sin(yaw); vx, vz = math.sin(yaw), math.cos(yaw)
        pts = [(x + ux * w / 2 * a + vx * dd / 2 * b_, z + uz * w / 2 * a + vz * dd / 2 * b_) for a, b_ in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
        d.polygon([P(*p) for p in pts], fill=(170, 80, 60) if h > 5 else ((200, 200, 80) if h > 1.6 else (90, 200, 220)))
    for hs in ([] if 'house' in SKIP else c['houses']):
        x, z, yaw = hs[0], hs[1], hs[2]
        d.line([P(x - math.cos(yaw) * hs[3] / 2, z + math.sin(yaw) * hs[3] / 2), P(x + math.cos(yaw) * hs[3] / 2, z - math.sin(yaw) * hs[3] / 2)], fill=(255, 255, 255) if hs[6] < 10 else (80, 160, 255), width=1)
    for e in c['inst'].get('crosswalk', []):
        d.ellipse([P(e[0], e[1])[0] - 2, P(e[0], e[1])[1] - 2, P(e[0], e[1])[0] + 2, P(e[0], e[1])[1] + 2], fill=(255, 255, 255))
    for e in c['inst'].get('stoop', []):
        p = P(e[0], e[1]); d.point(p, fill=(255, 120, 255))
r = W.get('walk_route', [])
if len(r) > 1: d.line([P(*p) for p in r], fill=(0, 255, 120), width=1)
im.save(out); print(out, im.size)
