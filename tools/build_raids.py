"""t91u: row-house raids on a subset of blocks -> data/raids.json.
Each raid block gets one Triad row house (a real house front on that block, away from its stronghold) with a marked
red door. Clearing the house (the original AF-5 breach raid, loaded on a short fade) is needed to liberate the block.
run after build_strongholds.py:  python3 tools/build_raids.py"""
import json, math
exec(open('tools/build_strongholds.py').read().split("parcels =")[0])   # W, L, boxes, houses, clear(), box_d()
from shapely.geometry import Point, Polygon
parcels = {b['id']: [Polygon(pt) for pt in b.get('parts', [b['poly']]) if len(pt) > 2] for b in W['blocks']}
S = {s['id']: s for s in json.load(open('data/strongholds.json'))['strongholds']}
blocks = {b['id']: b for b in W['blocks']}
spawn = W['spawn']
cands = {}
for bid, b in blocks.items():
    if b['kind'] != 'rowhouse' or bid not in S or S[bid].get('lot'): continue
    s = S[bid]; fr = (s['front'][0], s['front'][1]); an = tuple(s['anchor'])
    best = None
    for h in houses:
        hp = (h[0], h[1])
        if not any(pg.buffer(0.8).contains(Point(hp)) for pg in parcels[bid]): continue
        if math.dist(hp, fr) < 16.0 or math.dist(hp, an) < 14.0: continue    # not the stronghold's own house / yard
        f = (math.sin(h[2]), math.cos(h[2]))
        ok = all(clear((hp[0] + f[0] * d, hp[1] + f[1] * d), 0.9) for d in (1.6, 3.0, 4.5))
        if not ok: continue
        sc = sum(clear((hp[0] + f[0] * d, hp[1] + f[1] * d), 1.4) for d in (2, 4, 6, 8)) - math.dist(hp, an) * 0.02
        if best is None or sc > best[0]: best = (sc, h, f)
    if best and best[0] >= 2: cands[bid] = best
print('row-house blocks with a usable house front:', len(cands))
pick = []
for tier in (1, 2, 3, 4, 5):
    pool = [bid for bid in cands if blocks[bid]['tier'] == tier]
    for _ in range(2):
        if not pool: break
        def score(bid):
            c = blocks[bid]['c']
            dmin = min([math.dist(c, blocks[p]['c']) for p in pick] + [999.0])
            return dmin - 0.15 * math.dist(c, spawn) * (0.3 if tier <= 2 else 0.0)
        bid = max(pool, key=score); pool.remove(bid); pick.append(bid)
BOSS = ['stash', 'bed2', 'back']
out = []
for i, bid in enumerate(sorted(pick)):
    _, h, f = cands[bid]
    t = int(blocks[bid]['tier'])
    # the facade atlas paints the front door on the left third of the house (local -x): put the red door right on it
    side = (math.cos(h[2]), -math.sin(h[2])); off = -0.325 * h[3]
    dx, dz = h[0] + side[0] * off, h[1] + side[1] * off
    out.append({'id': bid, 'tier': t, 'door': [round(dx, 2), round(dz, 2), round(h[2], 4)], 'house_w': round(h[3], 2),
                'street_pt': [round(dx + f[0] * 2.2, 2), round(dz + f[1] * 2.2, 2)],
                'boss': BOSS[i % 3], 'wall': ['wp_green', 'wp_rose', 'wp_cream'][(i + t) % 3]})
json.dump({'version': 1, 'raids': out}, open('data/raids.json', 'w'), indent=1)
for r in out: print(r['id'], 'T%d' % r['tier'], r['door'], r['boss'], 'dist to stronghold %.0f m' % math.dist(r['door'][:2], S[r['id']]['anchor']))
