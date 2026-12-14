"""t110u: deterministic, neighbour-aware spread of the new facade variants over the baked world layout.
Reads the ORIGINAL layout (backups/pre_textures_20261210/world_layout.json, so re-running is idempotent), writes data/world_layout.json.
Only the variant field (h[6]) changes, and only inside the same (kind, height class, door side) pool, so stoops, awnings, door
fractions, collision and the lit flag (set by kind) stay valid. Houses near a mission / raid door keep their original variant.
Host and client read the same file, so nothing is rolled at run time (net VER unchanged)."""
import json, math, random, sys, os, hashlib
SRC = sys.argv[1] if len(sys.argv) > 1 else 'backups/pre_textures_20261210/world_layout.json'
META = json.load(open('data/facade_meta.json'))
L = json.load(open(SRC))
POOLS = {}
for k, m in META.items():
    if int(k) >= 96: continue        # t111u: K&A corner cells are forced by tools/ka_layout.py
    key = (m['kind'], 'T' if m['H'] > 9 else 'S', round(m['door'], 3))
    if m['kind'] == 'warehouse': key = ('warehouse', 'W', round(m['door'], 3))
    POOLS.setdefault(key, []).append(int(k))
# mission / raid doors -> protect the houses around them
prot_pts = []
bm = json.load(open('data/block_missions.json'))
for blk in bm['blocks'].values():
    for m in blk:
        if 'door' in m: prot_pts.append((m['door'][0], m['door'][1]))
for f in ('data/raids.json', 'data/mission_layouts.json', 'data/raid_layouts.json', 'data/strongholds.json'):
    pass
flat = []        # [chunkkey, idx, x, z, orig variant]
for ck, c in L['chunks'].items():
    for i, h in enumerate(c.get('houses', [])):
        flat.append([ck, i, h[0], h[1], int(h[6]), h[3]])
print('houses', len(flat), 'mission doors', len(prot_pts))
CELL = 16.0
grid = {}
for n, f in enumerate(flat): grid.setdefault((int(f[2] // CELL), int(f[3] // CELL)), []).append(n)
pgrid = {}
for p in prot_pts: pgrid.setdefault((int(p[0] // CELL), int(p[1] // CELL)), []).append(p)
def near(x, z, r):
    out = []
    for gx in range(int(x // CELL) - 2, int(x // CELL) + 3):
        for gz in range(int(z // CELL) - 2, int(z // CELL) + 3):
            for n in grid.get((gx, gz), ()):
                if math.hypot(flat[n][2] - x, flat[n][3] - z) <= r: out.append(n)
    return out
def protected(x, z):
    for gx in range(int(x // CELL) - 1, int(x // CELL) + 2):
        for gz in range(int(z // CELL) - 1, int(z // CELL) + 2):
            for p in pgrid.get((gx, gz), ()):
                if math.hypot(p[0] - x, p[1] - z) < 8.0: return True
    return False
cur = {n: f[4] for n, f in enumerate(flat)}      # current assignment (starts as original; changed in order)
done = set()
changed = prot = 0
stats = {}
for n, f in enumerate(flat):
    v0 = f[4]; m = META[str(v0)]
    key = (m['kind'], 'T' if m['H'] > 9 else 'S', round(m['door'], 3))
    if m['kind'] == 'warehouse': key = ('warehouse', 'W', round(m['door'], 3))
    pool = POOLS[key]
    if protected(f[2], f[3]): prot += 1; done.add(n); continue
    rng = random.Random(int(hashlib.md5(('%.2f,%.2f' % (f[2], f[3])).encode()).hexdigest()[:8], 16))
    # variants (and store types) already placed close by
    close = [cur[q] for q in near(f[2], f[3], 12.5) if q in done or q != n]
    adj = [cur[q] for q in near(f[2], f[3], 6.4) if q != n]
    tags = set(META[str(cur[q])].get('tag') for q in near(f[2], f[3], 15.0) if q != n and META[str(cur[q])]['kind'] == 'store')
    cand = [v for v in pool if v not in close]
    if m['kind'] == 'store':
        c2 = [v for v in cand if META[str(v)]['tag'] not in tags or META[str(v)]['tag'] == 'bodega']
        if c2: cand = c2
    if not cand: cand = [v for v in pool if v not in adj]
    if not cand: cand = pool
    w = [0.3 if META[str(v)].get('name') in ('VACANT', 'FOR RENT', 'FOR LEASE') else (1.4 if META[str(v)]['tag'] == 'bodega' else 1.0) for v in cand]
    v = rng.choices(cand, w)[0]
    cur[n] = v; done.add(n)
    if v != v0: changed += 1
    stats[v] = stats.get(v, 0) + 1
for n, f in enumerate(flat):
    L['chunks'][f[0]]['houses'][f[1]][6] = cur[n]
json.dump(L, open('data/world_layout.json', 'w'), separators=(',', ':'))
print('changed', changed, 'protected', prot)
from collections import Counter
print(sorted(Counter(cur.values()).items()))
# neighbour repeats: same variant within 6.4 m
rep = sum(1 for n in range(len(flat)) if any(cur[q] == cur[n] for q in near(flat[n][2], flat[n][3], 6.4) if q != n))
rep0 = sum(1 for n in range(len(flat)) if any(flat[q][4] == flat[n][4] for q in near(flat[n][2], flat[n][3], 6.4) if q != n))
print('houses with an identical neighbour within 6.4 m: before', rep0, 'after', rep)
