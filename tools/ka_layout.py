"""t111u: Kensington & Allegheny set piece -> baked data (run from the project root AFTER tools/retarget_facades.py; idempotent).
Edits data/world_layout.json + data/world.json deterministically (host and client read the same files; nothing is rolled at run time):
  * corner storefront run (n side, houses 2,-2 #38-42) forced to the K&A facade cells 96-100
  * the two stair kiosks next to Allegheny station removed (world.json kiosks + their BoxShapes) - replaced by the headhouse
  * world.json "ka_station" = [s, l] of the headhouse (world.gd spawns assets/env/ka_station.glb) + its pier / stair BoxShapes
  * utility pole that would stand inside the headhouse removed (its wires now end inside the station body); SUV moved out for the bus
  * props: blade signs + signal on the corner El column, signal mast pole, cobra-head lamp, green trash can, storm drain, look-alike bus,
    extra crosswalks (west leg of Kensington, both Allegheny mouths) and stop lines
  * every El column BoxShape widened 0.4 -> 0.8 m to match the El v2 box columns"""
import json, math, hashlib
A = (-65.22, 46.33); T = (0.81527282, -0.57907705); N = (-0.57907705, -0.81527282)
YAW_EL = 0.6176
def W_(s, l): return [round(A[0] + s * T[0] + l * N[0], 3), round(A[1] + s * T[1] + l * N[1], 3)]
def SL(x, z): dx, dz = x - A[0], z - A[1]; return dx * T[0] + dz * T[1], dx * N[0] + dz * N[1]
L = json.load(open('data/world_layout.json')); W = json.load(open('data/world.json'))
C = L['chunks']['2,-2']
def near(e, x, z, r=0.3): return math.hypot(e[0] - x, e[1] - z) < r
log = []
# ---- corner storefront run
for idx, v in ((38, 96), (39, 97), (40, 98), (41, 99), (42, 100)):
    h = C['houses'][idx]; s, l = SL(h[0], h[1])
    assert 330 < s < 362 and 9 < l < 21, (idx, s, l)
    h[6] = v; h[7] = 1
log.append('houses 38-42 -> 96-100')
# ---- kiosks
KS = [[198.42, -130.38], [203.14, -154.83]]
W['kiosks'] = [k for k in W['kiosks'] if not any(near(k, *q, 0.5) for q in KS)]
C['boxes'] = [b for b in C['boxes'] if not (any(near(b, *q, 0.5) for q in KS) and abs(b[3] - 4.5) < 0.01)]
# ---- pole inside the headhouse + SUV in the bus spot
PX = W_(356.3, -8.3)
C['inst']['pole'] = [e for e in C['inst']['pole'] if not near(e, *PX, 0.6)]
C['boxes'] = [b for b in C['boxes'] if not (near(b, *PX, 0.6) and abs(b[4] - 9.2) < 0.01)]
SX = W_(345.3, -6.3)
C['inst']['veh_suv'] = [e for e in C['inst'].get('veh_suv', []) if not near(e, *SX, 0.6)]
C['boxes'] = [b for b in C['boxes'] if not (near(b, *SX, 0.6) and abs(b[3] - 4.84) < 0.02)]
# ---- headhouse
SC_, LC_ = 342.5, 0.0          # t112u: headhouse near end (origin of ka_station.glb), on the -n side right at the corner
W['ka_station'] = [SC_, LC_]
W['el_glb'] = 'assets/env/el_section_tall.glb'; W['el_col_top'] = 7.45     # raised deck (girder underside ~8.4 m), taller columns
def add_box(b):
    if not any(all(abs(p - q) < 1e-3 for p, q in zip(b, o)) for o in C['boxes']): C['boxes'].append(b)
def add_inst(model, e):
    arr = C['inst'].setdefault(model, [])
    if not any(near(o, e[0], e[1], 0.05) for o in arr): arr.append(e)
for x in (1.2, 7.0, 13.0, 18.8):                                                     # banded piers (local +z = -n)
    add_box(W_(SC_ + x, LC_ - 8.4) + [YAW_EL, 1.2, 6.4, 1.2, 0.0])
for x0, x1, hh in ((20.0, 24.0, 6.3), (24.0, 27.6, 4.2), (27.6, 31.2, 2.1)):          # far-end stair volume (not walkable)
    add_box(W_(SC_ + (x0 + x1) / 2, LC_ - 8.4) + [YAW_EL, x1 - x0, hh, 1.4, 0.0])
WX = W_(371.1, -8.2)                                                                     # wires that ran to the removed pole
C['inst']['wire'] = [e for e in C['inst']['wire'] if not near(e, *WX, 0.6)]
# ---- props
add_inst('ka_blades', W_(324.2, -7.0) + [YAW_EL, 1, 1, 1, 0.0])
add_inst('ka_signal', W_(324.2, -7.0) + [YAW_EL, 1, 1, 1, 0.0])
p = W_(337.6, -9.6); add_inst('ka_signal_pole', p + [-2.524, 1, 1, 1, 0.15]); add_box(p + [0.0, 0.3, 6.6, 0.3, 0.15])    # t113u: mast arm along the avenue
p = W_(339.6, -9.55); add_inst('rh_street_lamp', p + [2.189, 1, 1, 1, 0.15]); add_box(p + [0.0, 0.34, 6.6, 0.34, 0.15])
p = W_(361.0, -9.6); add_inst('ka_trash', p + [0.0, 1, 1, 1, 0.15]); add_box(p + [0.0, 0.68, 1.06, 0.68, 0.15])
add_inst('rh_storm_drain', W_(337.6, -7.3) + [YAW_EL, 1, 1, 1, 0.0])
add_inst('rh_manhole', W_(323.6, -6.4) + [YAW_EL, 1, 1, 1, 0.0])                    # REF1 foreground manhole on the corner sidewalk
p = W_(350.0, 3.4); add_inst('ka_bus', p + [YAW_EL, 1, 1, 1, 0.0]); add_box(p + [YAW_EL, 12.0, 3.4, 2.6, 0.0])
# crosswalks: west leg of Kensington (bars along t, stacked across), both Allegheny mouths (bars along l, stacked along s)
for k in range(16):
    l = -7.7 + k * (15.4 / 15)
    add_inst('cwbar', W_(319.6, l) + [2.18, 0.55, 1, 3.0, 0.01])
for s in [320.2 + k * 1.0 for k in range(18)]:
    add_inst('cwbar', W_(s, -9.0) + [0.63, 0.55, 1, 3.0, 0.16])
for s in [321.4 + k * 1.0 for k in range(11)]:
    add_inst('cwbar', W_(s, 9.0) + [0.63, 0.55, 1, 3.0, 0.16])
add_inst('cwbar', W_(317.2, -3.75) + [0.63, 0.45, 1, 7.4, 0.01])                     # stop lines
add_inst('cwbar', W_(340.4, 3.75) + [0.63, 0.45, 1, 7.4, 0.01])
# ---- facades on the blank side / back walls that face the intersection (thin facade boxes sunk 0.57 m into the existing walls, so no new
#      collision; render-only entries, the house MultiMesh is the only reader of "houses")
def facade_on(ck, idx, face, segs):
    h = L['chunks'][ck]['houses'][idx]; x, z, y, w, H, d = h[0], h[1], h[2], h[3], h[4], h[5]
    f = (math.sin(y), math.cos(y)); r = (math.cos(y), -math.sin(y))
    out = []
    if face in ('-r', '+r'):
        sg = -1 if face == '-r' else 1; nrm = (r[0] * sg, r[1] * sg); span = d
        for k, (v, frac0, frac1) in enumerate(segs):
            dc = span * (frac0 + frac1) / 2; ww = span * (frac1 - frac0)
            px = x + nrm[0] * (w / 2 + 0.03) - f[0] * dc; pz = z + nrm[1] * (w / 2 + 0.03) - f[1] * dc
            out.append([round(px, 3), round(pz, 3), round(math.atan2(nrm[0], nrm[1]), 4), round(ww, 3), H, 0.6, v, 1, h[8]])
    else:   # back
        nrm = (-f[0], -f[1])
        for v, frac0, frac1 in segs:
            xc = w * ((frac0 + frac1) / 2 - 0.5); ww = w * (frac1 - frac0)
            px = x - f[0] * (d + 0.03) - r[0] * xc; pz = z - f[1] * (d + 0.03) - r[1] * xc
            out.append([round(px, 3), round(pz, 3), round(math.atan2(nrm[0], nrm[1]), 4), round(ww, 3), H, 0.6, v, 1, h[8]])
    hs = L['chunks'][ck]['houses']
    for e in out:
        if not any(abs(o[0] - e[0]) < 0.05 and abs(o[1] - e[1]) < 0.05 for o in hs): hs.append(e)
    return len(out)
nf = 0
nf += facade_on('2,-2', 38, '-r', [(96, 0.0, 0.5), (53, 0.5, 1.0)])          # K&A corner: King's wraps the corner, tan oriel house behind
nf += facade_on('2,-2', 29, '+r', [(7, 0.0, 0.5), (54, 0.5, 1.0)])          # -n side corner (Allegheny east leg)
def facade_seg(p0, p1, H, cells, toward):
    """facade boxes along a blank massing wall from p0 to p1 ((s, l) pairs), front facing the side that contains `toward`"""
    global nf
    (s0, l0), (s1, l1) = p0, p1
    ds, dl = s1 - s0, l1 - l0; Ln = math.hypot(ds, dl); us, ul = ds / Ln, dl / Ln
    ns_, nl_ = -ul, us
    if (toward[0] - s0) * ns_ + (toward[1] - l0) * nl_ < 0: ns_, nl_ = -ns_, -nl_
    nx, nz = ns_ * T[0] + nl_ * N[0], ns_ * T[1] + nl_ * N[1]
    k = len(cells)
    for i, v in enumerate(cells):
        sm, lm = s0 + ds * (i + 0.5) / k + ns_ * 0.03, l0 + dl * (i + 0.5) / k + nl_ * 0.03
        x, z = W_(sm, lm); ck = '%d,%d' % (math.floor(x / 96.0), math.floor(z / 96.0))
        e = [x, z, round(math.atan2(nx, nz), 4), round(Ln / k - 0.02, 3), H, 0.6, v, 1, 0.8]
        hs = L['chunks'][ck]['houses']
        if not any(abs(o[0] - e[0]) < 0.05 and abs(o[1] - e[1]) < 0.05 for o in hs): hs.append(e)
        nf += 1
# 6.8 m massing walls along the Allegheny n leg (they stood blank in front of the corner): 2-storey fronts with green oriels / bays
facade_seg((332.6, 10.8), (330.1, 14.8), 7.6, [41], (322.0, 8.0))
facade_seg((330.1, 14.8), (321.8, 23.1), 7.6, [33, 42, 35], (322.0, 8.0))
facade_seg((321.8, 23.1), (319.1, 26.1), 7.6, [32], (316.0, 18.0))
log.append('side/back facades: %d' % nf)
# ---- every crosswalk bar within 45 m of the corner -> clean wide zebra ('ka_zebra', same transform; stop lines too)
CX = W_(328.0, 0.0)
for ck in ('2,-2', '1,-2'):
    inst = L['chunks'][ck]['inst']; keep = []
    for e in inst.get('cwbar', []):
        if math.hypot(e[0] - CX[0], e[1] - CX[1]) < 45.0:
            z = inst.setdefault('ka_zebra', [])
            if not any(near(o, e[0], e[1], 0.05) for o in z): z.append(e)
        else: keep.append(e)
    inst['cwbar'] = keep
# ---- El column BoxShapes 0.4 -> 0.8 (all chunks)
nw = 0
for c in L['chunks'].values():
    for b in c['boxes']:
        if abs(b[3] - 0.4) < 1e-3 and abs(b[4] - 5.6) < 1e-3 and abs(b[5] - 0.4) < 1e-3: b[3] = 0.95; b[5] = 0.95; nw += 1
        elif abs(b[3] - 1.0) < 1e-3 and abs(b[4] - 1.4) < 1e-3 and abs(b[5] - 1.0) < 1e-3 and abs(b[2] - YAW_EL) < 0.05: b[3] = 1.1; b[5] = 1.1
log.append('El column boxes widened: %d' % nw)
# t113u: K&A long span - drop the station-side (-n) El columns in front of the headhouse (s 334.2 .. 356.4); world.gd drops the visuals
SKIP = [[334.2, -7.0], [340.3, -7.0], [350.3, -7.0], [356.4, -7.0]]
W['el_col_skip'] = SKIP
nsk = 0
for c in L['chunks'].values():
    keep = []
    for b in c['boxes']:
        sb, lb = SL(b[0], b[1])
        if any(abs(sb - q[0]) < 0.4 and abs(lb - q[1]) < 0.4 for q in SKIP): nsk += 1; continue
        keep.append(b)
    c['boxes'] = keep
HX = W_(340.0, -8.56)                                                                      # hydrant -> station front, curb side
for c in L['chunks'].values():
    for e in c['inst'].get('hydrant', []):
        if near(e, *HX, 0.4): e[0], e[1] = W_(340.6, -9.6)
for c in L['chunks'].values():
    for b in c['boxes']:
        if near(b, *HX, 0.4) and abs(b[4] - 0.8) < 0.01: b[0], b[1] = W_(340.6, -9.6)
log.append('station-side El column boxes removed: %d' % nsk)
# light shafts hang from the raised deck: 5.6 m cards -> 8.4 m
for c in L['chunks'].values():
    for e in c['inst'].get('shaft', []): e[4] = 1.5
# brick sidewalks within 80 m of the corner -> light concrete (render-only material swap; walk surfaces are in "col")
ns = 0
for c in L['chunks'].values():
    tb = c['tris'].get('sidewalk_brick', []); keep = []; mv = []
    for k in range(0, len(tb), 9):
        tri = tb[k:k + 9]
        if math.hypot(tri[0] - CX[0], tri[2] - CX[1]) < 80.0: mv += tri; ns += 1
        else: keep += tri
    if mv: c['tris']['sidewalk_brick'] = keep; c['tris'].setdefault('sidewalk', []).extend(mv)
log.append('brick sidewalk tris -> concrete: %d' % ns)
json.dump(L, open('data/world_layout.json', 'w'), separators=(',', ':'))
json.dump(W, open('data/world.json', 'w'), separators=(',', ':'))
print('\n'.join(log)); print('kiosks', len(W['kiosks']), 'boxes 2,-2', len(C['boxes']))
print('layout md5', hashlib.md5(open('data/world_layout.json', 'rb').read()).hexdigest())
