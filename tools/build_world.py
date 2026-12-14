"""AF-7: trace reference/map_kensington_blocks.jpg -> data/world.json (real scale from the 250 m bar).
World coords: metres, x east, z south (image down), origin = the white start arrow near the SW El station.
Usage: kad_venv/bin/python tools/build_world.py"""
import cv2, numpy as np, json, math
im = cv2.imread('reference/map_kensington_blocks.jpg'); H, W = im.shape[:2]
g = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY)
S = 250.0 / 102.0                      # m per px (scale bar 102 px = 250 m)
OX, OY = 466, 561                      # start arrow (px)
def w(px, py): return [round((px - OX) * S, 2), round((py - OY) * S, 2)]
light = (g > 70).astype(np.uint8)
# remove the label text + scale bar + north arrow from the line mask (they sit outside or on top of blocks)
for (x0, y0, x1, y1) in [(0, 820, 260, 883), (1440, 0, 1500, 70), (505, 280, 580, 310), (850, 85, 970, 115), (655, 545, 830, 580), (300, 710, 480, 745)]:
    light[y0:y1, x0:x1] = 0 if x0 in (0, 1440) else 1     # labels on the map act as walls (seal the boundary gaps)
lines = cv2.dilate(light, np.ones((2, 2), np.uint8))
# exterior = flood fill from the corner on non-line pixels
free = (1 - lines).astype(np.uint8)
ff = free.copy(); mask = np.zeros((H + 2, W + 2), np.uint8)
cv2.floodFill(ff, mask, (5, 5), 2)
exterior = (ff == 2)
inside = ~exterior
# boundary polygon
cs, _ = cv2.findContours(inside.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
outer = max(cs, key=cv2.contourArea)
outer = cv2.approxPolyDP(outer, 2.0, True)[:, 0, :]
# blocks = components of free pixels inside
blk = (free.astype(bool) & inside).astype(np.uint8)
blk = cv2.erode(blk, np.ones((2, 2), np.uint8))
n, lab, st, cen = cv2.connectedComponentsWithStats(blk, connectivity=4)
el_a, el_b = np.array([466, 561.0]), np.array([1057, 134.0])
eld = (el_b - el_a) / np.linalg.norm(el_b - el_a)
blocks = []
for i in range(1, n):
    area_m2 = st[i, 4] * S * S
    if area_m2 < 900: continue                      # icons / slivers -> open plaza
    m = (lab == i).astype(np.uint8)
    c2, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    c = max(c2, key=cv2.contourArea)
    poly = cv2.approxPolyDP(c, 1.6, True)[:, 0, :]
    if len(poly) < 3: continue
    cx, cy = cen[i]
    # tier: distance from start, rising toward the NE end of the El and the north wedge
    rel = np.array([cx, cy]) - el_a
    along = float(rel @ eld) / np.linalg.norm(el_b - el_a)          # 0 SW .. 1 NE
    side = float(rel[0] * -eld[1] + rel[1] * eld[0])                # >0 south-east of the El
    north = max(0.0, (500 - cy) / 450.0)
    t = max(0.0, min(1.0, 0.62 * along + 0.38 * north + (0.06 if side < 0 else 0.0)))
    tier = 1 + min(4, int(t * 5.0))
    district = 'Tioga / D St' if (side < -20 and cy < 470) else ('Frankford Corridor' if side > 0 and along > 0.33 else 'Lower Kensington')
    blocks.append({'px': [round(float(cx), 1), round(float(cy), 1)], 'c': w(cx, cy), 'area': round(area_m2),
                   'poly': [w(int(p[0]), int(p[1])) for p in poly], 'tier': tier, 'district': district, 'along': round(along, 3)})
blocks.sort(key=lambda b: (b['along'], b['c'][1]))
for k, b in enumerate(blocks):
    b['id'] = 'K-%03d' % (k + 1)
stations = [w(*p) for p in [(1043, 146), (892, 260), (815, 320), (726, 372), (586, 481), (508, 538)]]
pois = [w(*p) for p in [(610, 70), (603, 117), (848, 149), (724, 153), (588, 206), (819, 217), (538, 264), (1004, 280), (1089, 301), (606, 304),
                        (943, 382), (518, 402), (553, 418), (744, 445), (929, 465), (771, 490), (846, 491), (579, 587), (679, 588), (669, 615),
                        (486, 621), (604, 647), (543, 669), (453, 671), (402, 683), (449, 742), (499, 743)]]
shops = [w(*p) for p in [(1053, 130), (1036, 150), (913, 245), (826, 299), (887, 313), (804, 336), (748, 363), (586, 470), (569, 492), (500, 514), (485, 549)]]
out = {'scale_m_per_px': S, 'origin_px': [OX, OY], 'boundary': [w(int(p[0]), int(p[1])) for p in outer],
       'el': [w(*el_a), w(*el_b)], 'stations': stations, 'pois': pois, 'shops': shops, 'hq_marker': w(643, 506), 'blocks': blocks}
json.dump(out, open('data/world.json', 'w'), indent=0)
xs = [p[0] for p in out['boundary']]; zs = [p[1] for p in out['boundary']]
print('blocks', len(blocks), 'boundary pts', len(outer), 'extent x %.0f..%.0f z %.0f..%.0f' % (min(xs), max(xs), min(zs), max(zs)))
from collections import Counter
print('tiers', Counter(b['tier'] for b in blocks), 'districts', Counter(b['district'] for b in blocks))
print('area total km2', sum(b['area'] for b in blocks) / 1e6)
# debug image
dbg = im.copy()
cols = {1: (0, 220, 255), 2: (0, 160, 255), 3: (0, 90, 255), 4: (0, 0, 230), 5: (0, 0, 120)}
for b in blocks:
    p = np.array([[int(OX + q[0] / S), int(OY + q[1] / S)] for q in b['poly']])
    cv2.fillPoly(dbg, [p], cols[b['tier']])
cv2.polylines(dbg, [outer.reshape(-1, 1, 2)], True, (255, 255, 255), 2)
cv2.imwrite('/workspace/kad_work/blocks_dbg.png', dbg)
