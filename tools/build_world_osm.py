"""AF-7 1A.3: real-street map cut from OpenStreetMap -> data/world.json (raw blocks for tools/build_philly.py).
Bounds (street centrelines): Clearfield St (S), Tioga St (N), G St (W), Frankford Ave (E).  Scale 1.0 (real metres).
World coords: x east, z south, origin = Kensington Ave & E Clearfield St (SW corner, start of the El inside the map).
Data: data/osm_kensington.json (OpenStreetMap contributors, ODbL).  Usage: kad_venv/bin/python tools/build_world_osm.py"""
import json, math
from collections import Counter
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union, polygonize, substring

O = json.load(open('data/osm_kensington.json'))
SCALE = 1.0
lat0, lon0 = 40.0, -75.115
def P0(lat, lon): return ((lon - lon0) * 111320 * math.cos(math.radians(lat0)), -(lat - lat0) * 110540)
STREET_HW = ('primary', 'secondary', 'tertiary', 'residential', 'unclassified', 'living_street', 'trunk')
def short(n):
    for a, b in (('East ', ''), ('West ', ''), ('North ', ''), (' Avenue', ' Ave'), (' Street', ' St'), (' Lane', ' Ln')):
        n = n.replace(a, b)
    return n
raw = [(w['name'], w['hw'], [P0(*p) for p in w['pts']]) for w in O['ways'] if w['hw'] in STREET_HW]
def named(n): return unary_union([LineString(p) for nm, h, p in raw if nm == n])
CL, TI, GS, FR, KE = (named(n) for n in ('East Clearfield Street', 'East Tioga Street', 'G Street', 'Frankford Avenue', 'Kensington Avenue'))
corner = CL.intersection(KE)
corner = corner if corner.geom_type == 'Point' else list(corner.geoms)[0]
OX, OZ = corner.x, corner.y
def P(lat, lon):
    x, z = P0(lat, lon); return ((x - OX) * SCALE, (z - OZ) * SCALE)
def T(g):
    from shapely.affinity import translate, scale
    return scale(translate(g, -OX, -OZ), SCALE, SCALE, origin=(0, 0))
CL, TI, GS, FR, KE = (T(g) for g in (CL, TI, GS, FR, KE))
lines = [(short(nm), h, T(LineString(p))) for nm, h, p in raw]
# region = the face enclosed by the four boundary centrelines
faces = list(polygonize(unary_union([CL, TI, GS, FR])))
inside_pt = Point(150, -150)
region = [f for f in faces if f.contains(inside_pt)]
assert region, 'no bounded face'
REGION = region[0].simplify(0.5)
print('region area %.0f m2, bounds %s' % (REGION.area, [round(v) for v in REGION.bounds]))
cor = {k: v for k, v in (('SW Kensington & Clearfield', CL.intersection(KE)), ('SE Frankford & Clearfield', CL.intersection(FR)),
                         ('NE Frankford & Tioga', TI.intersection(FR)), ('NW G & Tioga', TI.intersection(GS)))}
for k, v in cor.items(): print(' corner', k, [round(c) for c in (v.coords[0] if v.geom_type == 'Point' else v.geoms[0].coords[0])])
# blocks = faces of the full street network inside the region
net = unary_union([g for _, _, g in lines])
allf = [f for f in polygonize(net) if REGION.buffer(1.0).contains(f.representative_point()) and REGION.contains(f.representative_point())]
# El: Kensington Ave between Clearfield (corner) and Tioga
k_end = TI.intersection(KE); k_end = k_end if k_end.geom_type == 'Point' else list(k_end.geoms)[0]
ea = (0.0, 0.0); eb = (k_end.x, k_end.y); EL = math.dist(ea, eb); tv = ((eb[0] - ea[0]) / EL, (eb[1] - ea[1]) / EL)
EXT = 80.0     # the El keeps going past both map edges (visual only, behind the barricades)
el = [[round(ea[0] - tv[0] * EXT, 2), round(ea[1] - tv[1] * EXT, 2)], [round(eb[0] + tv[0] * EXT, 2), round(eb[1] + tv[1] * EXT, 2)]]
nv = (tv[1], -tv[0])
st_raw = {}
for nm, (la, lo) in O['stations']:
    if not nm: continue
    st_raw.setdefault(nm, []).append(P(la, lo))
stations = []; snames = []
for nm, pts in st_raw.items():
    x = sum(p[0] for p in pts) / len(pts); z = sum(p[1] for p in pts) / len(pts)
    if REGION.buffer(40).contains(Point(x, z)):          # inside or touching the bounds
        stations.append([round(x, 2), round(z, 2)]); snames.append(nm.upper())
order = sorted(range(len(stations)), key=lambda i: stations[i][0] * tv[0] + stations[i][1] * tv[1])
stations = [stations[i] for i in order]; snames = [snames[i] for i in order]
print('stations kept', list(zip(snames, stations)))
KA = KE.intersection(named('East Allegheny Avenue').__class__(T(named('East Allegheny Avenue'))) if False else T(named('East Allegheny Avenue')))
KA = KA if KA.geom_type == 'Point' else list(KA.geoms)[0]
blocks = []
INSET = 8.5     # centreline -> traced block edge (build_philly grows 4.5 m back to a 8 m street)
for f in allf:
    g = f.buffer(-INSET, join_style=2)
    if g.is_empty: continue
    g = max([g] if g.geom_type == 'Polygon' else list(g.geoms), key=lambda q: q.area)
    if g.area < 250: continue
    g = g.simplify(0.8)
    c = g.centroid
    rel = (c.x - ea[0], c.y - ea[1])
    along = (rel[0] * tv[0] + rel[1] * tv[1]) / EL
    side = rel[0] * nv[0] + rel[1] * nv[1]           # >0 north-west of the Ave (G St side)
    dka = math.dist((c.x, c.y), (KA.x, KA.y))
    if dka < 170: district = 'Kensington & Allegheny'
    elif along > (KA.x * tv[0] + KA.y * tv[1]) / EL and side < 0: district = 'Harrowgate'
    elif side > 0 and along > 0.36: district = 'G St / Tioga'
    else: district = 'Lower Kensington'
    blocks.append({'c': [round(c.x, 2), round(c.y, 2)], 'area': round(g.area), 'poly': [[round(x, 2), round(z, 2)] for x, z in list(g.exterior.coords)[:-1]],
                   'district': district, 'along': round(along, 3), '_score': 0.72 * along + 0.28 * min(1.0, abs(side) / 380.0) + (0.12 if dka < 170 else 0.0)})
# progression: T1 at the SW start (Clearfield & Kensington) -> T5 toward Tioga / Frankford, K&A bumped up
rk = sorted(range(len(blocks)), key=lambda i: blocks[i]['_score'])
for r, i in enumerate(rk): blocks[i]['tier'] = 1 + min(4, int(5 * r / len(blocks)))
for b in blocks: b.pop('_score')
blocks.sort(key=lambda b: (b['along'], b['c'][1]))
for k, b in enumerate(blocks): b['id'] = 'K-%03d' % (k + 1)
# named streets for the street banner + street mouths (where a street leaves the map -> barricade + stub)
BAND = REGION.buffer(140)
streets = []
for nm, h, g in lines:
    if not nm: continue
    q = g.intersection(BAND)
    for piece in ([q] if q.geom_type == 'LineString' else list(getattr(q, 'geoms', []))):
        if piece.geom_type == 'LineString' and piece.length > 2:
            streets.append({'name': nm, 'hw': h, 'pts': [[round(x, 2), round(z, 2)] for x, z in piece.simplify(0.5).coords]})
WIDE = {'Kensington Ave': 7.5, 'Frankford Ave': 6.0, 'Allegheny Ave': 6.5}
mouths = []
inner = REGION.buffer(6)
for nm, h, g in lines:
    out = g.difference(inner)
    for piece in ([out] if out.geom_type == 'LineString' else list(getattr(out, 'geoms', []))):
        if piece.geom_type != 'LineString' or piece.length < 10: continue
        a, b = Point(piece.coords[0]), Point(piece.coords[-1])
        s = a if a.distance(REGION) < b.distance(REGION) else b
        if s.distance(REGION) > 7.5: continue
        if piece.distance(REGION) > 7.5: continue
        # direction: from the mouth 25 m outward along the piece
        L = piece.length; d0 = piece.project(s); p2 = piece.interpolate(min(L, d0 + 25) if d0 < L / 2 else max(0, d0 - 25))
        dx, dz = p2.x - s.x, p2.y - s.y; dl = math.hypot(dx, dz)
        if dl < 5: continue
        # skip pieces that just run along the boundary (border street centrelines are on the boundary)
        far = piece.interpolate(min(L, d0 + 25) if d0 < L / 2 else max(0, d0 - 25))
        if far.distance(REGION) < 12: continue
        mouths.append({'name': nm, 'p': [round(s.x, 2), round(s.y, 2)], 'd': [round(dx / dl, 4), round(dz / dl, 4)], 'half': WIDE.get(nm, 4.0)})
# merge duplicates (same street both carriageways / split ways)
mm = []
for m in mouths:
    if any(math.dist(m['p'], o['p']) < 12 and m['d'][0] * o['d'][0] + m['d'][1] * o['d'][1] > 0.8 for o in mm): continue
    mm.append(m)
pois = [b['c'] for b in blocks[::7]]
shops = []
out = {'version': 3, 'scale_m_per_px': 1.0, 'origin_px': [0, 0], 'osm_origin_latlon': [lat0, lon0], 'origin_offset': [round(OX, 2), round(OZ, 2)],
       'bounds_names': {'south': 'Clearfield St', 'north': 'Tioga St', 'west': 'G St', 'east': 'Frankford Ave'},
       'bounds': [[round(x, 2), round(z, 2)] for x, z in list(REGION.exterior.coords)[:-1]],
       'boundary': [[round(x, 2), round(z, 2)] for x, z in list(REGION.exterior.coords)[:-1]],
       'el': el, 'el_inside': [list(ea), [round(eb[0], 2), round(eb[1], 2)]], 'stations': stations, 'station_names': snames,
       'pois': pois, 'shops': shops, 'hq_marker': [round(KA.x, 2), round(KA.y, 2)], 'blocks': blocks, 'streets': streets, 'mouths': mm, 'wide': WIDE}
json.dump(out, open('data/world.json', 'w'), indent=0)
print('blocks', len(blocks), 'tiers', sorted(Counter(b['tier'] for b in blocks).items()), 'districts', Counter(b['district'] for b in blocks))
print('streets', len(streets), 'named', len(set(s['name'] for s in streets)), 'mouths', len(mm), sorted(Counter(m['name'] for m in mm).items()))
print('El inside map %.0f m' % EL)
