"""Weapons v2 (AF-4): FN FAL (olive polymer furniture), H&K MP5 (side-folding skeletal stock), Glock 17.
Restyled 18:15 to match reference/gun_ref_*.jpg.
Polished low-poly PS2-style: profile extrusions + bevelled boxes + cylinders, own 256x256 nearest atlas
(guns2_atlas.png) with painted side details registered to each profile's bounding box.
Convention (same as v1 guns): +Z = muzzle, +Y up, origin = firing-hand grip point; marker empties
'muzzle', 'grip_L' (support hand), 'eject', 'mag'. Separate magazine GLBs for reload animation."""
import sys, os, json, math
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, GLB, rotm
import paint as P

OUT = 'assets/guns'
S = 256
# atlas layout (px): generic materials (top rows) + per-gun painted side plates
A = dict(blk=(0, 0, 32, 16), park=(32, 0, 64, 16), poly=(64, 0, 96, 16), rubber=(96, 0, 128, 16), steel=(128, 0, 160, 16),
         wood=(160, 0, 224, 16), woodd=(224, 0, 256, 16), lens=(0, 16, 8, 24), brass=(8, 16, 16, 24), stip=(16, 16, 48, 32),
         ribs=(48, 16, 80, 32), slot=(80, 16, 112, 32), knurl=(112, 16, 144, 32), sight=(144, 16, 152, 24), dot=(152, 16, 160, 24),
         # FN FAL
         fal_up=(0, 32, 128, 56), fal_lo=(128, 32, 224, 56), fal_stock=(0, 56, 128, 80), fal_hg=(128, 56, 224, 80),
         fal_grip=(224, 32, 256, 64), fal_mag=(224, 64, 256, 96), fal_carry=(0, 80, 64, 88),
         # MP5
         mp5_rec=(0, 96, 128, 120), mp5_lo=(128, 96, 192, 120), mp5_hg=(192, 96, 256, 112), mp5_mag=(192, 112, 224, 144),
         mp5_grip=(224, 112, 256, 144), mp5_butt=(0, 120, 32, 144),
         # Glock
         gl_slide=(0, 160, 128, 176), gl_frame=(128, 160, 224, 176), gl_grip=(0, 176, 64, 216), gl_mag=(64, 176, 96, 216))

def atlas():
    img = P.canvas(S, S, (0.08, 0.08, 0.08))
    def metal(r, base, seed, wear=0.22, n=0.02):
        P.fill(img, r, base); P.noise(img, r, n, seed); P.noise(img, r, 0.025, seed + 1, cell=4, octaves=2); P.edge_wear(img, r, wear)
    def woodfill(r, base, seed):
        P.fill(img, r, base); reg = P.region(img, r); h, w = reg.shape[:2]
        g = P.value_noise(w, h, 3, seed)
        reg *= (0.78 + 0.32 * (np.sin(np.arange(w)[None, :] * 0.55 + g * 7) * 0.5 + 0.5))[..., None]
        P.noise(img, r, 0.02, seed + 3); P.edge_wear(img, r, 0.18)
    metal(A['blk'], (0.075, 0.075, 0.078), 1); metal(A['park'], (0.10, 0.10, 0.095), 2, 0.3)
    metal(A['poly'], (0.06, 0.06, 0.062), 3, 0.08); P.fill(img, A['rubber'], (0.045, 0.045, 0.045)); P.noise(img, A['rubber'], 0.015, 4)
    metal(A['steel'], (0.16, 0.16, 0.16), 5, 0.35)
    def olive(r, base, seed):
        P.fill(img, r, base); P.noise(img, r, 0.018, seed); P.noise(img, r, 0.03, seed + 1, cell=4, octaves=2); P.edge_wear(img, r, 0.12)
    olive(A['wood'], (0.145, 0.16, 0.095), 6); olive(A['woodd'], (0.11, 0.12, 0.072), 7)
    P.fill(img, A['lens'], (0.04, 0.08, 0.1)); P.fill(img, A['brass'], (0.75, 0.55, 0.22))
    P.fill(img, A['stip'], (0.06, 0.06, 0.065))
    rr = np.random.default_rng(9); reg = P.region(img, A['stip']); reg += (rr.random(reg.shape[:2])[..., None] - 0.5) * 0.05
    metal(A['ribs'], (0.08, 0.08, 0.08), 10)
    for x in range(A['ribs'][0], A['ribs'][2], 3): P.vline(img, x, A['ribs'][1], A['ribs'][3], (0.035, 0.035, 0.035))
    metal(A['slot'], (0.08, 0.08, 0.08), 11)
    for x in range(A['slot'][0] + 2, A['slot'][2] - 2, 6): P.rect(img, x, A['slot'][1] + 3, x + 3, A['slot'][3] - 3, (0.015, 0.015, 0.015))
    metal(A['knurl'], (0.09, 0.09, 0.09), 12)
    for x in range(A['knurl'][0], A['knurl'][2], 2):
        for y in range(A['knurl'][1], A['knurl'][3], 2):
            if (x + y) % 4 == 0: P.rect(img, x, y, x + 1, y + 1, (0.04, 0.04, 0.04))
    P.fill(img, A['sight'], (0.08, 0.08, 0.08)); P.rect(img, 147, 19, 149, 21, (0.85, 0.85, 0.8))
    P.fill(img, A['dot'], (0.08, 0.08, 0.08)); P.rect(img, 155, 19, 157, 21, (0.85, 0.85, 0.8))

    # ---- FAL upper receiver plate: bbox z [-0.13, 0.17], y [0, 0.058] (128x24)
    r = A['fal_up']; metal(r, (0.085, 0.085, 0.09), 20)
    def zpx(r, z, z0, z1): return int(r[0] + (z - z0) / (z1 - z0) * (r[2] - r[0]))
    def ypx(r, y, y0, y1): return int(r[3] - (y - y0) / (y1 - y0) * (r[3] - r[1]))
    Z = (-0.13, 0.17); Y = (0.0, 0.058)
    P.rect(img, zpx(r, -0.01, *Z), ypx(r, 0.045, *Y), zpx(r, 0.075, *Z), ypx(r, 0.018, *Y), (0.02, 0.02, 0.02))   # ejection port
    P.hline(img, zpx(r, -0.01, *Z), zpx(r, 0.075, *Z), ypx(r, 0.046, *Y), (0.2, 0.2, 0.2))
    P.rect(img, zpx(r, 0.09, *Z), ypx(r, 0.04, *Y), zpx(r, 0.15, *Z), ypx(r, 0.02, *Y), (0.06, 0.06, 0.065))      # lightening cut
    P.hline(img, r[0], r[2], ypx(r, 0.05, *Y), (0.05, 0.05, 0.05))                                                    # top cover seam
    for k in range(6): P.rect(img, zpx(r, -0.11 + k * 0.012, *Z), ypx(r, 0.01, *Y), zpx(r, -0.105 + k * 0.012, *Z), ypx(r, 0.004, *Y), (0.25, 0.25, 0.23))  # markings
    for z, y in ((-0.11, 0.03), (-0.09, 0.012), (0.16, 0.012), (0.16, 0.04), (0.085, 0.01)):   # rivets
        x0 = zpx(r, z, *Z); y0 = ypx(r, y, *Y); P.rect(img, x0, y0, x0 + 2, y0 + 2, (0.2, 0.2, 0.2)); P.rect(img, x0 + 1, y0 + 1, x0 + 2, y0 + 2, (0.03, 0.03, 0.03))
    # ---- FAL lower: bbox z [-0.12, 0.12], y [-0.05, 0] (96x24): magwell, selector, takedown pin
    r = A['fal_lo']; metal(r, (0.095, 0.095, 0.098), 21); Z = (-0.12, 0.12); Y = (-0.05, 0.0)
    P.rect(img, zpx(r, 0.03, *Z), ypx(r, 0.0, *Y), zpx(r, 0.11, *Z), ypx(r, -0.05, *Y), (0.07, 0.07, 0.072))
    P.vline(img, zpx(r, 0.03, *Z), r[1], r[3], (0.03, 0.03, 0.03))
    P.rect(img, zpx(r, -0.08, *Z), ypx(r, -0.012, *Y), zpx(r, -0.06, *Z), ypx(r, -0.02, *Y), (0.3, 0.3, 0.28))   # selector
    P.rect(img, zpx(r, -0.105, *Z), ypx(r, -0.02, *Y), zpx(r, -0.098, *Z), ypx(r, -0.027, *Y), (0.25, 0.25, 0.25))
    for z in (-0.1, 0.0, 0.1):
        x0 = zpx(r, z, *Z); y0 = ypx(r, -0.008, *Y); P.rect(img, x0, y0, x0 + 3, y0 + 3, (0.22, 0.22, 0.22)); P.rect(img, x0 + 1, y0 + 1, x0 + 2, y0 + 2, (0.03, 0.03, 0.03))
    for k in range(4): P.rect(img, zpx(r, -0.04 + k * 0.01, *Z), ypx(r, -0.04, *Y), zpx(r, -0.036 + k * 0.01, *Z), ypx(r, -0.044, *Y), (0.25, 0.25, 0.23))
    # ---- FAL stock (wood, sling swivel, buttplate)
    r = A['fal_stock']; olive(r, (0.15, 0.165, 0.098), 22)
    P.rect(img, r[0], r[1], r[0] + 5, r[3], (0.07, 0.07, 0.07)); P.rect(img, r[2] - 4, r[1], r[2], r[3], (0.12, 0.08, 0.05))
    # ---- FAL handguard (wood with vent slots)
    r = A['fal_hg']; olive(r, (0.145, 0.16, 0.095), 23)
    for k in range(3): x = r[0] + 34 + k * 14; P.rect(img, x, r[1] + 7, x + 8, r[1] + 11, (0.015, 0.015, 0.012))   # 3 vent slots
    P.rect(img, r[0], r[1], r[2], r[1] + 3, (0.06, 0.06, 0.06))
    r = A['fal_grip']; olive(r, (0.135, 0.15, 0.09), 24)
    r = A['fal_mag']; metal(r, (0.11, 0.11, 0.105), 25)
    for x in (r[0] + 9, r[0] + 16, r[0] + 23): P.vline(img, x, r[1] + 3, r[3] - 5, (0.05, 0.05, 0.05)); P.vline(img, x + 1, r[1] + 3, r[3] - 5, (0.17, 0.17, 0.165))  # ribs
    P.rect(img, r[0], r[3] - 4, r[2], r[3], (0.05, 0.05, 0.05))
    r = A['fal_carry']; metal(r, (0.09, 0.09, 0.09), 26)

    # ---- MP5 receiver: bbox z [-0.07, 0.205], y [-0.004, 0.052]; stamped sheet metal w/ ribs, cocking-tube weld line
    r = A['mp5_rec']; metal(r, (0.075, 0.075, 0.08), 30, 0.25); Z = (-0.07, 0.205); Y = (-0.004, 0.052)
    P.hline(img, r[0], r[2], ypx(r, 0.032, *Y), (0.04, 0.04, 0.045)); P.hline(img, r[0], r[2], ypx(r, 0.012, *Y), (0.045, 0.045, 0.05))
    P.rect(img, zpx(r, 0.03, *Z), ypx(r, 0.044, *Y), zpx(r, 0.095, *Z), ypx(r, 0.028, *Y), (0.02, 0.02, 0.02))     # ejection port
    for k in range(5): P.rect(img, zpx(r, -0.05 + k * 0.01, *Z), ypx(r, 0.008, *Y), zpx(r, -0.046 + k * 0.01, *Z), ypx(r, 0.004, *Y), (0.24, 0.24, 0.22))
    P.rect(img, zpx(r, 0.15, *Z), ypx(r, 0.05, *Y), zpx(r, 0.2, *Z), ypx(r, 0.036, *Y), (0.06, 0.06, 0.065))           # cocking tube slot
    for z, y in ((-0.06, 0.02), (0.19, 0.02)):  # push pins
        x0 = zpx(r, z, *Z); y0 = ypx(r, y, *Y); P.rect(img, x0, y0, x0 + 3, y0 + 3, (0.2, 0.2, 0.2))
    r = A['mp5_lo']; metal(r, (0.06, 0.06, 0.062), 31, 0.1)   # polymer trigger group
    P.rect(img, r[0] + 16, r[1] + 3, r[0] + 30, r[1] + 7, (0.72, 0.08, 0.06)); P.rect(img, r[0] + 18, r[1] + 4, r[0] + 28, r[1] + 6, (0.35, 0.03, 0.03))  # red selector band
    P.rect(img, r[0] + 32, r[1] + 9, r[0] + 35, r[1] + 12, (0.75, 0.1, 0.08)); P.rect(img, r[0] + 32, r[1] + 14, r[0] + 34, r[1] + 16, (0.85, 0.85, 0.8))
    r = A['mp5_hg']; metal(r, (0.055, 0.055, 0.058), 32, 0.06)
    for x in range(r[0] + 4, r[2] - 4, 6): P.vline(img, x, r[1] + 2, r[3] - 2, (0.035, 0.035, 0.035))
    r = A['mp5_mag']; metal(r, (0.10, 0.10, 0.10), 33)
    for y in range(r[1] + 4, r[3] - 3, 5): P.hline(img, r[0] + 2, r[2] - 2, y, (0.06, 0.06, 0.06))
    r = A['mp5_grip']; metal(r, (0.06, 0.06, 0.062), 34, 0.05)
    for y in range(r[1] + 3, r[3], 3): P.hline(img, r[0] + 4, r[2] - 4, y, (0.035, 0.035, 0.035))
    r = A['mp5_butt']; P.fill(img, r, (0.05, 0.05, 0.05)); P.noise(img, r, 0.02, 35)

    # ---- Glock slide: bbox z [-0.04, 0.147], y [0.012, 0.042]
    r = A['gl_slide']; metal(r, (0.07, 0.07, 0.072), 40, 0.15, 0.015); Z = (-0.04, 0.147); Y = (0.012, 0.042)
    for k in range(7):
        x0 = zpx(r, -0.036 + k * 0.0048, *Z); P.rect(img, x0, ypx(r, 0.041, *Y), x0 + 2, ypx(r, 0.015, *Y), (0.012, 0.012, 0.012)); P.vline(img, x0 + 2, ypx(r, 0.041, *Y), ypx(r, 0.015, *Y), (0.16, 0.16, 0.16))
    P.hline(img, zpx(r, 0.08, *Z), r[2] - 2, ypx(r, 0.019, *Y), (0.03, 0.03, 0.03))   # front slide cut line
    P.rect(img, zpx(r, 0.02, *Z), ypx(r, 0.042, *Y), zpx(r, 0.06, *Z), ypx(r, 0.03, *Y), (0.02, 0.02, 0.02))               # ejection port
    for k in range(6): P.rect(img, zpx(r, 0.075 + k * 0.006, *Z), ypx(r, 0.022, *Y), zpx(r, 0.078 + k * 0.006, *Z), ypx(r, 0.018, *Y), (0.3, 0.3, 0.28))  # "17" stamp
    P.hline(img, r[0], r[2], r[3] - 1, (0.03, 0.03, 0.03))
    r = A['gl_frame']; metal(r, (0.055, 0.055, 0.058), 41, 0.05)
    for x in range(r[0] + 60, r[2] - 6, 4): P.vline(img, x, r[3] - 5, r[3] - 1, (0.03, 0.03, 0.03))   # accessory rail
    r = A['gl_grip']; P.fill(img, r, (0.055, 0.055, 0.058))
    rr = np.random.default_rng(42); reg = P.region(img, r); reg += (rr.random(reg.shape[:2])[..., None] - 0.5) * 0.06
    for x in range(r[0] + 18, r[0] + 52):   # chequered panel
        for y in range(r[1] + 12, r[3] - 4):
            P.rect(img, x, y, x + 1, y + 1, (0.018, 0.018, 0.02) if (x // 2 + y // 2) % 2 == 0 else (0.12, 0.12, 0.125))
    P.rect(img, r[0] + 17, r[1] + 11, r[0] + 53, r[1] + 12, (0.03, 0.03, 0.03))
    r = A['gl_mag']; metal(r, (0.06, 0.06, 0.062), 43, 0.05)
    for y in range(r[3] - 26, r[3] - 4, 6): P.rect(img, r[0] + 10, y, r[0] + 13, y + 2, (0.6, 0.6, 0.6))   # witness holes
    return P.to_img(img)

class Parts:
    """Several Meshes sharing one call API; set .cur to route geometry into a separately animated part."""
    def __init__(self):
        self.parts = {'body': Mesh()}; self.cur = 'body'
        for m in self.parts.values(): m.tex_size = (S, S)
    def __setattr__(self, k, v):
        if k == 'tex_size': return
        object.__setattr__(self, k, v)
    def _m(self):
        if self.cur not in self.parts:
            mm = Mesh(); mm.tex_size = (S, S); self.parts[self.cur] = mm
        return self.parts[self.cur]
    def box(self, *a, **k): return self._m().box(*a, **k)
    def cyl(self, *a, **k): return self._m().cyl(*a, **k)
    def extrude(self, *a, **k): return self._m().extrude(*a, **k)
    def tri_count(self): return sum(m.tri_count() for m in self.parts.values())
    def all_prims(self): return [m.prims['gun'] for m in self.parts.values() if 'gun' in m.prims]

R_SIDE = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float)
def prof(m, poly, width, uv, x=0.0, side=None):
    m.extrude('gun', poly, width, origin=(x, 0, 0), R=R_SIDE, uv=A[uv], side_uv=A[side or uv])
def cz(m, z0, z1, r0, r1=None, y=0.0, x=0.0, seg=8, uv='blk', caps=True):
    m.cyl('gun', (x, y, z0), (x, y, z1), r0, r1, seg=seg, uv=A[uv], caps=caps, smooth=True)
def bx(m, c, s, uv, R=None, bevel=0.0, uvd=None):
    m.box('gun', c, s, R=R, uv=uvd or A[uv], bevel=bevel)

# ------------------------------------------------------------------ FN FAL
def fn_fal():
    m = Parts()
    prof(m, [(-0.13, 0.03), (-0.12, 0.05), (-0.1, 0.058), (0.17, 0.058), (0.17, 0.0), (-0.13, 0.0)], 0.032, 'fal_up', side='blk')       # upper receiver
    bx(m, (0, 0.061, 0.03), (0.026, 0.008, 0.26), 'blk')                                                                               # top cover
    prof(m, [(-0.12, 0.0), (0.12, 0.0), (0.12, -0.05), (0.03, -0.05), (0.02, -0.03), (-0.04, -0.03), (-0.09, -0.02), (-0.12, -0.012)], 0.03, 'fal_lo', side='blk')
    prof(m, [(-0.03, -0.03), (0.04, -0.03), (0.04, -0.058), (0.03, -0.062), (-0.02, -0.062), (-0.03, -0.055), (-0.03, -0.034), (-0.024, -0.034),
             (-0.024, -0.054), (0.032, -0.054), (0.034, -0.034)], 0.008, 'blk')                                                         # trigger guard
    bx(m, (0, -0.042, 0.012), (0.005, 0.022, 0.005), 'steel', R=rotm(22, 0, 0))                                                         # trigger
    prof(m, [(-0.01, -0.03), (-0.045, -0.03), (-0.082, -0.125), (-0.074, -0.135), (-0.045, -0.133), (-0.03, -0.09), (-0.012, -0.05)], 0.03, 'fal_grip', side='woodd')
    # stock: wood with drop + buttplate
    prof(m, [(-0.12, 0.05), (-0.12, -0.012), (-0.18, -0.035), (-0.35, -0.085), (-0.395, -0.095), (-0.395, 0.05), (-0.28, 0.052), (-0.18, 0.054)], 0.04, 'fal_stock', side='wood')
    bx(m, (0, -0.023, -0.402), (0.042, 0.152, 0.014), 'rubber', bevel=0.004)
    bx(m, (0.0, -0.064, -0.27), (0.046, 0.01, 0.02), 'steel')                                                                         # sling swivel
    # charging handle (left side, folding) + selector lever + bolt hold-open
    m.cur = 'charge'
    bx(m, (0.024, 0.032, 0.13), (0.016, 0.01, 0.022), 'steel'); bx(m, (0.034, 0.032, 0.133), (0.006, 0.026, 0.008), 'steel')
    m.cur = 'body'
    bx(m, (0.017, -0.017, -0.07), (0.004, 0.006, 0.03), 'steel', R=rotm(-20, 0, 0))
    # carry handle folded on the left + rear aperture sight
    bx(m, (0.0, 0.075, 0.06), (0.012, 0.008, 0.1), 'blk', uvd=A['fal_carry'])                                                        # carry handle (top)
    for zz in (0.02, 0.1): bx(m, (0.0, 0.066, zz), (0.01, 0.014, 0.008), 'blk')
    bx(m, (0.0, -0.082, -0.3), (0.006, 0.016, 0.026), 'steel'); bx(m, (0.0, -0.09, -0.3), (0.006, 0.004, 0.03), 'steel')                 # stock sling loop
    bx(m, (0, 0.072, -0.095), (0.016, 0.016, 0.022), 'blk'); bx(m, (0, 0.084, -0.095), (0.012, 0.012, 0.008), 'steel', uvd=A['sight'])
    # handguard (wood, vented) + barrel + gas tube/block + front sight + flash hider
    prof(m, [(0.17, -0.022), (0.41, -0.016), (0.42, 0.0), (0.42, 0.046), (0.17, 0.05)], 0.048, 'fal_hg', side='wood')
    bx(m, (0, 0.05, 0.29), (0.036, 0.008, 0.24), 'blk')                                                                               # top handguard cover
    cz(m, 0.42, 0.66, 0.0095, y=0.02, seg=8, uv='blk')                                                                                 # barrel
    cz(m, 0.40, 0.48, 0.008, y=0.043, seg=6, uv='steel')                                                                               # gas tube / plug
    prof(m, [(0.47, 0.008), (0.51, 0.008), (0.51, 0.05), (0.47, 0.05)], 0.03, 'blk')                                                    # gas block
    bx(m, (0, 0.058, 0.49), (0.01, 0.018, 0.012), 'blk'); bx(m, (0, 0.064, 0.49), (0.003, 0.012, 0.003), 'steel')                      # front sight + post
    for sx in (-1, 1): bx(m, (sx * 0.01, 0.058, 0.49), (0.004, 0.022, 0.018), 'blk')                                                  # sight ears
    cz(m, 0.62, 0.725, 0.0125, y=0.02, seg=10, uv='slot')                                                                              # slotted flash hider
    cz(m, 0.725, 0.728, 0.009, y=0.02, seg=10, uv='steel')
    bx(m, (0.0, -0.006, 0.40), (0.05, 0.012, 0.012), 'steel')                                                                         # handguard cap
    bx(m, (0.0, -0.002, 0.5), (0.006, 0.026, 0.022), 'steel'); bx(m, (0.0, -0.013, 0.5), (0.006, 0.004, 0.028), 'steel')                # front sling loop
    # 20-rd box magazine (straight, slight rake) + floorplate
    m.cur = 'mag'
    prof(m, [(0.034, -0.03), (0.108, -0.03), (0.108, -0.2), (0.034, -0.2)], 0.028, 'fal_mag', side='blk')
    bx(m, (0, -0.205, 0.071), (0.032, 0.012, 0.08), 'blk', bevel=0.003)
    # real FAL: ~1.09 m OAL -> compress everything forward of the receiver by 0.92
    for pr in m.all_prims():
        for i, v in enumerate(pr['pos']):
            if v[2] > 0.17: pr['pos'][i] = (v[0], v[1], 0.17 + (v[2] - 0.17) * 0.92)
    m.cur = 'body'
    marks = [("muzzle", (0, 0.02, 0.17 + 0.558 * 0.92)), ("grip_L", (0, -0.018, 0.27)), ("eject", (-0.018, 0.035, 0.03)), ("mag", (0, -0.12, 0.072)), ("sight", (0, 0.084, -0.095))]
    return m, marks

def mag_fal():
    m = Mesh(); m.tex_size = (S, S)
    prof(m, [(-0.037, 0.085), (0.037, 0.085), (0.037, -0.085), (-0.037, -0.085)], 0.028, 'fal_mag', side='blk')
    bx(m, (0, -0.09, 0.0), (0.032, 0.012, 0.08), 'blk', bevel=0.003)
    m.box('gun', (0, 0.088, 0.0), (0.016, 0.006, 0.05), uv=A['brass'])
    return m, []

# ------------------------------------------------------------------ MP5A3
def mp5():
    m = Parts()
    # receiver: rounded-top stamped body (profile) + top bevel box
    prof(m, [(-0.07, -0.004), (0.205, -0.004), (0.205, 0.04), (0.195, 0.05), (-0.06, 0.052), (-0.07, 0.042)], 0.036, 'mp5_rec', side='blk')
    bx(m, (0, 0.048, 0.07), (0.028, 0.012, 0.27), 'blk', bevel=0.005)
    # polymer trigger group + paddle mag release + selector
    prof(m, [(-0.065, -0.004), (0.04, -0.004), (0.04, -0.03), (0.03, -0.045), (-0.02, -0.045), (-0.03, -0.03), (-0.065, -0.02)], 0.032, 'mp5_lo', side='poly')
    prof(m, [(-0.025, -0.03), (0.03, -0.03), (0.03, -0.055), (-0.02, -0.06), (-0.025, -0.055), (-0.025, -0.034), (-0.02, -0.035), (-0.02, -0.052),
             (0.024, -0.05), (0.024, -0.034)], 0.008, 'poly')
    bx(m, (0, -0.042, 0.005), (0.005, 0.02, 0.005), 'steel', R=rotm(20, 0, 0))
    prof(m, [(-0.015, -0.03), (-0.045, -0.03), (-0.072, -0.118), (-0.066, -0.126), (-0.042, -0.124), (-0.028, -0.07), (-0.014, -0.045)], 0.03, 'mp5_grip', side='poly')
    bx(m, (0.019, -0.012, -0.045), (0.006, 0.012, 0.024), 'steel', R=rotm(-25, 0, 0)); bx(m, (0.021, -0.012, -0.045), (0.004, 0.016, 0.016), 'steel')  # selector lever
    bx(m, (0, -0.014, 0.045), (0.022, 0.008, 0.01), 'steel')                                                                             # paddle release
    # cocking tube above barrel + cocking handle (left, angled forward)
    cz(m, 0.195, 0.33, 0.012, y=0.038, seg=8, uv='blk')
    m.cur = 'charge'
    bx(m, (0.02, 0.042, 0.305), (0.02, 0.008, 0.008), 'steel', R=rotm(0, -25, 0))
    cz(m, 0.30, 0.31, 0.006, y=0.042, x=0.03, seg=5, uv='rubber')
    m.cur = 'body'
    # slimline handguard
    m.cyl('gun', (0, 0.013, 0.205), (0, 0.013, 0.335), 0.024, 0.022, seg=10, uv=A['mp5_hg'], caps=True, smooth=True)   # cylindrical handguard
    # barrel + tri-lug + front sight hood (ring) + front sight post
    cz(m, 0.33, 0.395, 0.0075, y=0.012, seg=8, uv='blk')
    cz(m, 0.37, 0.392, 0.0105, y=0.012, seg=8, uv='steel')
    for a in (0, 120, 240):
        bx(m, (0.011 * math.cos(math.radians(a + 90)), 0.012 + 0.011 * math.sin(math.radians(a + 90)), 0.381), (0.004, 0.004, 0.02), 'steel')
    for k in range(8):   # hood ring: octagon of bars in the side plane
        a = math.radians(k * 45); bx(m, (0, 0.056 + 0.017 * math.sin(a), 0.332 + 0.017 * math.cos(a)), (0.022, 0.007, 0.015), 'blk', R=rotm(-k * 45 + 90, 0, 0))
    bx(m, (0, 0.036, 0.332), (0.012, 0.02, 0.014), 'blk'); bx(m, (0, 0.052, 0.332), (0.0025, 0.012, 0.0025), 'steel', uvd=A['dot'])
    # rear drum sight
    cz(m, -0.045, -0.025, 0.011, y=0.066, seg=8, uv='knurl')
    bx(m, (0, 0.058, -0.035), (0.016, 0.012, 0.02), 'blk')
    for sx in (-1, 1): bx(m, (sx * 0.009, 0.074, -0.035), (0.004, 0.014, 0.016), 'blk')
    # side-folding skeletal stock: hinge block, top bar, diagonal strut, butt plate
    bx(m, (0, 0.02, -0.078), (0.04, 0.05, 0.02), 'blk', bevel=0.004)
    bx(m, (0, 0.03, -0.185), (0.02, 0.022, 0.2), 'blk')
    bx(m, (0, -0.012, -0.19), (0.016, 0.016, 0.2), 'blk', R=rotm(-27, 0, 0))
    prof(m, [(-0.29, 0.045), (-0.27, 0.045), (-0.27, -0.085), (-0.29, -0.092), (-0.305, -0.085), (-0.305, 0.04)], 0.04, 'mp5_butt', side='blk')
    # curved 30-rd magazine
    m.cur = 'mag'
    prof(m, [(0.04, -0.004), (0.072, -0.004), (0.078, -0.06), (0.095, -0.12), (0.115, -0.165), (0.088, -0.175), (0.068, -0.125), (0.052, -0.065)], 0.022, 'mp5_mag', side='blk')
    marks = [("muzzle", (0, 0.012, 0.395)), ("grip_L", (0, 0.0, 0.27)), ("eject", (-0.018, 0.036, 0.06)), ("mag", (0, -0.09, 0.07)), ("sight", (0, 0.074, -0.035))]
    return m, marks

def mag_mp5():
    m = Mesh(); m.tex_size = (S, S)
    prof(m, [(-0.016, 0.085), (0.016, 0.085), (0.022, 0.03), (0.039, -0.03), (0.059, -0.075), (0.032, -0.085), (0.012, -0.035), (-0.004, 0.025)], 0.022, 'mp5_mag', side='blk')
    m.box('gun', (0, 0.087, 0.0), (0.012, 0.005, 0.024), uv=A['brass'])
    return m, []

# ------------------------------------------------------------------ Glock 17
def glock17():
    m = Parts()
    m.cur = 'slide'
    prof(m, [(-0.04, 0.012), (0.147, 0.012), (0.147, 0.036), (0.142, 0.042), (-0.035, 0.042), (-0.04, 0.037)], 0.0255, 'gl_slide', side='blk')   # slide
    bx(m, (0, 0.0435, 0.055), (0.019, 0.004, 0.18), 'blk')                                                                                      # slide top bevel
    m.cur = 'body'
    cz(m, 0.147, 0.149, 0.0055, y=0.027, seg=8, uv='steel')                                                                                     # barrel crown
    m.cur = 'slide'
    bx(m, (0, 0.047, 0.137), (0.004, 0.006, 0.006), 'steel', uvd=A['dot']); bx(m, (0, 0.047, -0.03), (0.018, 0.007, 0.007), 'blk', uvd=A['sight'])
    m.cur = 'body'
    # frame with dust-cover rail + trigger guard (square, Glock style)
    prof(m, [(-0.045, 0.012), (0.14, 0.012), (0.14, -0.002), (0.05, -0.004), (0.045, -0.006), (-0.04, -0.004)], 0.023, 'gl_frame', side='poly')
    prof(m, [(-0.002, -0.004), (0.05, -0.004), (0.052, -0.022), (0.047, -0.034), (0.002, -0.034), (-0.004, -0.024), (0.002, -0.024), (0.004, -0.029),
             (0.044, -0.029), (0.046, -0.022), (0.044, -0.008), (0.004, -0.008)], 0.012, 'poly')
    bx(m, (0, -0.016, 0.012), (0.006, 0.018, 0.005), 'poly', R=rotm(10, 0, 0)); bx(m, (0, -0.016, 0.0125), (0.0015, 0.012, 0.0055), 'steel', R=rotm(10, 0, 0))
    # grip (22 deg rake) with finger grooves + beavertail + mag base
    prof(m, [(-0.002, -0.004), (-0.044, -0.004), (-0.05, 0.005), (-0.058, -0.001), (-0.074, -0.083), (-0.024, -0.086),
             (-0.021, -0.072), (-0.017, -0.066), (-0.016, -0.058), (-0.012, -0.051), (-0.011, -0.043), (-0.008, -0.036), (-0.006, -0.03)], 0.029, 'gl_grip', side='stip')   # finger grooves
    m.cur = 'mag'
    bx(m, (0, -0.0905, -0.049), (0.027, 0.01, 0.054), 'poly', R=rotm(-3, 0, 0), bevel=0.003)
    prof(m, [(-0.05, -0.005), (-0.016, -0.005), (-0.03, -0.086), (-0.066, -0.086)], 0.02, 'gl_mag', side='poly')
    m.cur = 'body'
    bx(m, (0.0135, -0.006, 0.0), (0.003, 0.006, 0.012), 'steel')                                                                              # slide stop / mag release
    marks = [("muzzle", (0, 0.027, 0.149)), ("grip_L", (0, -0.06, -0.03)), ("eject", (-0.013, 0.04, 0.04)), ("mag", (0, -0.06, -0.045)), ("sight", (0, 0.05, -0.03))]
    return m, marks

def mag_glock():
    m = Mesh(); m.tex_size = (S, S)
    prof(m, [(-0.008, 0.045), (0.022, 0.045), (-0.004, -0.04), (-0.032, -0.04)], 0.024, 'gl_mag', side='poly')
    bx(m, (0, -0.045, -0.018), (0.027, 0.01, 0.034), 'poly')
    m.box('gun', (0, 0.047, 0.007), (0.01, 0.005, 0.02), uv=A['brass'])
    return m, []

if __name__ == '__main__':
    tex = atlas(); tex.save(os.path.join(OUT, 'guns2_atlas.png'))
    info = {}
    items = {'fn_fal': fn_fal, 'mp5': mp5, 'glock17': glock17, 'mag_fal': mag_fal, 'mag_mp5': mag_mp5, 'mag_glock': mag_glock}
    for name, fn in items.items():
        m, markers = fn()
        g = GLB()
        mats = {'gun': g.material('gun2_metal', tex=('guns2_atlas', tex), metal=0.3, rough=0.6)}
        if isinstance(m, Parts):
            root = g.node(name, mesh=g.mesh(name, m.parts['body'], mats))
            for pn, pm in m.parts.items():
                if pn != 'body': g.node('part_' + pn, parent=root, mesh=g.mesh(name + '_' + pn, pm, mats))
        else:
            root = g.node(name, mesh=g.mesh(name, m, mats))
        for nm, pos in markers: g.node(nm, parent=root, t=pos)
        g.save(os.path.join(OUT, name + '.glb'))
        info[name] = m.tri_count(); print(name, m.tri_count())
    json.dump(info, open(os.path.join(OUT, 'guns_v2.json'), 'w'), indent=1)
