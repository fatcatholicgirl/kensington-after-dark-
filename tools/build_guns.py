"""Low-poly weapons with a shared 256x256 atlas (nearest filtered). Guns point along +Z, Y up; origin = pistol-grip
hand position (attach point). Each GLB has marker empties: 'muzzle', 'grip_L' (support hand), 'eject', 'mag'."""
import sys, os, json, math
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, GLB, rotm
import paint as P

OUT = sys.argv[1] if len(sys.argv) > 1 else 'assets/guns'
os.makedirs(OUT, exist_ok=True)
S = 256
A = dict(steel=(0, 0, 64, 32), alu=(64, 0, 128, 32), poly=(128, 0, 192, 32), rail=(192, 0, 256, 32),
         wood=(0, 32, 64, 64), wood2=(64, 32, 128, 64), can=(128, 32, 192, 64), mag=(192, 32, 256, 64),
         brass=(0, 64, 32, 80), shell=(32, 64, 64, 80), lens=(64, 64, 80, 80), lensr=(80, 64, 96, 80), mark=(96, 64, 160, 80),
         akm=(160, 64, 224, 96), rubber=(224, 64, 256, 96),
         m4up=(0, 96, 128, 128), m4lo=(128, 96, 256, 144), m4stock=(0, 128, 64, 160), m4grip=(64, 128, 96, 160), m4mag=(96, 128, 128, 176),
         akrec=(0, 160, 96, 192), akstock=(96, 176, 160, 208), akmag=(160, 144, 192, 192), akgrip=(192, 144, 224, 176),
         m9slide=(0, 192, 64, 208), m9frame=(0, 208, 64, 240), m9grip=(64, 208, 96, 240),
         sgrec=(96, 208, 160, 240), sgstock=(160, 208, 224, 240), sgpump=(224, 176, 256, 208), m9mag=(224, 208, 256, 240))

def atlas():
    img = P.canvas(S, S, (0.1, 0.1, 0.1))
    def metal(r, base, seed, edge=0.25):
        P.fill(img, r, base); P.noise(img, r, 0.025, seed); P.noise(img, r, 0.03, seed + 1, cell=4, octaves=2)
        P.edge_wear(img, r, edge)
    metal(A['steel'], (0.12, 0.12, 0.12), 1)
    metal(A['alu'], (0.10, 0.10, 0.105), 2)
    metal(A['poly'], (0.08, 0.08, 0.08), 3, 0.1)
    metal(A['rail'], (0.10, 0.10, 0.10), 4)
    for x in range(A['rail'][0], A['rail'][2], 4): P.rect(img, x, A['rail'][1], x + 2, A['rail'][3], (0.05, 0.05, 0.05))
    for k, base in (('wood', (0.36, 0.17, 0.08)), ('wood2', (0.26, 0.13, 0.07))):
        r = A[k]; P.fill(img, r, base)
        reg = P.region(img, r); h, w = reg.shape[:2]
        g = P.value_noise(w, h, 3, 5 if k == 'wood' else 6)
        stripes = (np.sin(np.arange(w)[None, :] * 0.9 + g * 6) * 0.5 + 0.5)
        reg *= (0.8 + 0.3 * stripes)[..., None]
        P.noise(img, r, 0.02, 7)
        P.edge_wear(img, r, 0.2)
    metal(A['can'], (0.14, 0.14, 0.135), 8, 0.1)
    for y in range(A['can'][1] + 4, A['can'][3], 9): P.hline(img, A['can'][0], A['can'][2], y, (0.09, 0.09, 0.09))
    metal(A['mag'], (0.13, 0.13, 0.12), 9)
    for y in range(A['mag'][1] + 6, A['mag'][3] - 4, 6): P.hline(img, A['mag'][0], A['mag'][2], y, (0.07, 0.07, 0.07))
    P.fill(img, A['brass'], (0.72, 0.52, 0.22)); P.vgrad(img, A['brass'], 1.2, 0.8)
    P.fill(img, A['shell'], (0.55, 0.08, 0.06)); P.rect(img, A['shell'][0], A['shell'][1], A['shell'][0] + 8, A['shell'][3], (0.72, 0.52, 0.22))
    P.fill(img, A['lens'], (0.05, 0.12, 0.14)); P.rect(img, A['lens'][0] + 3, A['lens'][1] + 3, A['lens'][0] + 7, A['lens'][1] + 7, (0.3, 0.5, 0.55))
    P.fill(img, A['lensr'], (0.25, 0.02, 0.02)); P.rect(img, A['lensr'][0] + 7, A['lensr'][1] + 7, A['lensr'][0] + 9, A['lensr'][1] + 9, (1, 0.2, 0.15))
    P.fill(img, A['mark'], (0.11, 0.11, 0.11))
    for x in range(A['mark'][0] + 4, A['mark'][2] - 4, 3):
        if (x // 3) % 5: P.rect(img, x, A['mark'][1] + 6, x + 2, A['mark'][1] + 9, (0.32, 0.32, 0.3))
    metal(A['akm'], (0.11, 0.11, 0.12), 10)
    P.fill(img, A['rubber'], (0.06, 0.06, 0.06)); P.noise(img, A['rubber'], 0.02, 11)
    # --- painted side views (planar mapped onto profile caps)
    # M4 upper: dark, ejection port, forward assist, rail top band
    r = A['m4up']; metal(r, (0.11, 0.11, 0.115), 12)
    P.rect(img, r[0], r[1], r[2], r[1] + 6, (0.07, 0.07, 0.07))
    for x in range(r[0], r[2], 4): P.rect(img, x, r[1], x + 2, r[1] + 6, (0.04, 0.04, 0.04))
    P.rect(img, r[0] + 40, r[1] + 12, r[0] + 70, r[1] + 22, (0.06, 0.06, 0.06)); P.hline(img, r[0] + 40, r[0] + 70, r[1] + 12, (0.2, 0.2, 0.2))   # port
    P.rect(img, r[0] + 22, r[1] + 14, r[0] + 30, r[1] + 22, (0.16, 0.16, 0.16))                                                               # fwd assist
    # M4 lower: magwell, trigger guard, pins, selector, markings
    r = A['m4lo']; metal(r, (0.115, 0.115, 0.12), 13)
    P.rect(img, r[0] + 70, r[1] + 8, r[0] + 118, r[3] - 4, (0.10, 0.10, 0.105)); P.vline(img, r[0] + 70, r[1] + 8, r[3] - 4, (0.05, 0.05, 0.05))
    for (x, y) in ((16, 10), (60, 10), (40, 14)): P.rect(img, r[0] + x, r[1] + y, r[0] + x + 3, r[1] + y + 3, (0.22, 0.22, 0.2))
    P.rect(img, r[0] + 24, r[1] + 8, r[0] + 32, r[1] + 14, (0.25, 0.25, 0.23))   # selector
    for x in range(r[0] + 74, r[0] + 112, 3): P.rect(img, x, r[1] + 24, x + 2, r[1] + 27, (0.24, 0.24, 0.22))  # markings
    P.rect(img, r[0] + 30, r[1] + 26, r[0] + 66, r[1] + 30, (0.06, 0.06, 0.06))   # trigger guard
    r = A['m4stock']; metal(r, (0.09, 0.09, 0.09), 14, 0.1)
    for x in range(r[0] + 8, r[2] - 6, 8): P.rect(img, x, r[1] + 6, x + 4, r[3] - 6, (0.06, 0.06, 0.06))
    P.rect(img, r[0], r[1], r[0] + 6, r[3], (0.05, 0.05, 0.05))   # butt pad
    r = A['m4grip']; metal(r, (0.08, 0.08, 0.08), 15, 0.05)
    for y in range(r[1] + 4, r[3], 4): P.hline(img, r[0], r[2], y, (0.05, 0.05, 0.05))
    r = A['m4mag']; metal(r, (0.14, 0.14, 0.13), 16)
    for y in range(r[1] + 8, r[3] - 6, 7): P.hline(img, r[0] + 3, r[2] - 3, y, (0.09, 0.09, 0.09))
    # AK
    r = A['akrec']; metal(r, (0.11, 0.11, 0.12), 17)
    P.rect(img, r[0] + 10, r[1] + 6, r[0] + 60, r[1] + 10, (0.05, 0.05, 0.05))   # dust cover line / port
    P.rect(img, r[0] + 18, r[1] + 14, r[0] + 40, r[1] + 18, (0.2, 0.2, 0.2))     # selector lever
    for (x, y) in ((70, 20), (80, 22), (12, 22)): P.rect(img, r[0] + x, r[1] + y, r[0] + x + 3, r[1] + y + 3, (0.22, 0.22, 0.22))
    r = A['akstock']; P.fill(img, r, (0.36, 0.17, 0.08)); P.noise(img, r, 0.04, 18, cell=2); P.edge_wear(img, r, 0.25)
    P.rect(img, r[0], r[1], r[0] + 4, r[3], (0.1, 0.1, 0.1))
    r = A['akmag']; metal(r, (0.12, 0.11, 0.1), 19)
    for y in range(r[1] + 6, r[3] - 4, 9): P.hline(img, r[0] + 2, r[2] - 2, y, (0.2, 0.18, 0.15))
    r = A['akgrip']; P.fill(img, r, (0.30, 0.14, 0.07)); P.noise(img, r, 0.04, 20, cell=2)
    # M9
    r = A['m9slide']; metal(r, (0.10, 0.10, 0.10), 21)
    for x in range(r[0] + 4, r[0] + 14, 3): P.vline(img, x, r[1] + 2, r[3] - 2, (0.05, 0.05, 0.05))   # serrations
    P.rect(img, r[0] + 30, r[1] + 3, r[0] + 50, r[1] + 7, (0.05, 0.05, 0.05))
    r = A['m9frame']; metal(r, (0.11, 0.11, 0.11), 22)
    r = A['m9grip']; P.fill(img, r, (0.06, 0.06, 0.06)); P.noise(img, r, 0.03, 23)
    for y in range(r[1] + 2, r[3], 3): P.hline(img, r[0] + 3, r[2] - 3, y, (0.03, 0.03, 0.03))
    r = A['m9mag']; metal(r, (0.12, 0.12, 0.12), 24)
    # shotgun
    r = A['sgrec']; metal(r, (0.10, 0.10, 0.10), 25)
    P.rect(img, r[0] + 20, r[1] + 8, r[0] + 44, r[1] + 16, (0.05, 0.05, 0.05))
    r = A['sgstock']; metal(r, (0.08, 0.08, 0.08), 26, 0.1)
    r = A['sgpump']; metal(r, (0.08, 0.08, 0.08), 27, 0.1)
    for x in range(r[0] + 2, r[2], 4): P.vline(img, x, r[1], r[3], (0.04, 0.04, 0.04))
    return P.to_img(img)

R_SIDE = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float)   # profile (z,y) -> world, extrude along X

def prof(m, poly, width, uv, x=0.0, side_uv=None):
    m.extrude('gun', poly, width, origin=(x, 0, 0), R=R_SIDE, uv=uv, side_uv=side_uv or uv)

def cylz(m, z0, z1, r0, r1=None, y=0.0, x=0.0, seg=8, uv='steel', caps=True):
    m.cyl('gun', (x, y, z0), (x, y, z1), r0, r1, seg=seg, uv=A[uv], caps=caps, smooth=True)

def boxg(m, c, s, uv, R=None, bevel=0.0):
    m.box('gun', c, s, R=R, uv=A[uv], bevel=bevel)

def rail(m, z0, z1, y, w=0.021):
    boxg(m, ((0, y + 0.004, (z0 + z1) / 2)), (w, 0.008, z1 - z0), 'rail')
    boxg(m, ((0, y + 0.0095, (z0 + z1) / 2)), (w * 0.72, 0.003, z1 - z0), 'rail')

# ------------------------------------------------------------------ M4A1 family
def m4(variant):
    m = Mesh(); m.tex_size = (S, S)
    # lower receiver (profile in z,y)
    lower = [(-0.085, 0.0), (0.105, 0.0), (0.105, -0.018), (0.095, -0.03), (0.09, -0.075), (0.03, -0.075), (0.028, -0.03),
             (-0.035, -0.03), (-0.065, -0.022), (-0.085, -0.01)]
    prof(m, lower, 0.022, A['m4lo'])
    # trigger guard
    prof(m, [(-0.03, -0.03), (0.03, -0.03), (0.03, -0.058), (0.024, -0.058), (0.024, -0.034), (-0.024, -0.034), (-0.024, -0.05), (-0.03, -0.05)], 0.008, A['poly'])
    boxg(m, (0, -0.04, 0.008), (0.004, 0.02, 0.004), 'steel', R=rotm(25, 0, 0))   # trigger
    # pistol grip
    prof(m, [(-0.012, -0.03), (-0.045, -0.03), (-0.075, -0.115), (-0.068, -0.122), (-0.042, -0.122), (-0.025, -0.07)], 0.028, A['m4grip'])
    # upper receiver
    upper = [(-0.09, 0.0), (0.125, 0.0), (0.125, 0.045), (-0.085, 0.045), (-0.09, 0.03)]
    prof(m, upper, 0.025, A['m4up'])
    boxg(m, (0.0135, 0.022, 0.015), (0.004, 0.012, 0.05), 'alu')        # dust cover (right)
    cylz(m, -0.048, -0.03, 0.007, y=0.03, x=0.016, seg=6, uv='alu')     # forward assist approx
    boxg(m, (0, 0.043, -0.095), (0.018, 0.01, 0.025), 'alu')           # charging handle
    rail(m, -0.085, 0.125, 0.045)
    # buffer tube + stock
    cylz(m, -0.09, -0.27, 0.0145, y=0.022, seg=8, uv='alu')
    stock = [(-0.335, -0.045), (-0.17, -0.002), (-0.17, 0.04), (-0.205, 0.048), (-0.335, 0.048)]
    prof(m, stock, 0.042, A['m4stock'])
    boxg(m, (0, 0.0, -0.338), (0.044, 0.1, 0.012), 'rubber', bevel=0.004)
    # handguard / barrel
    if variant in ('m4a1_sd', 'm4a1_acog'):
        # quad rail RIS
        boxg(m, (0, 0.022, 0.225), (0.046, 0.046, 0.2), 'alu', bevel=0.008)
        rail(m, 0.13, 0.32, 0.045)
        for sx in (1, -1):
            m.box('gun', (sx * 0.027, 0.022, 0.225), (0.006, 0.02, 0.2), uv=A['rail'])
        m.box('gun', (0, -0.003, 0.225), (0.02, 0.006, 0.2), uv=A['rail'])
        # vertical grip
        m.cyl('gun', (0, -0.002, 0.235), (0, -0.095, 0.225), 0.014, 0.013, seg=8, uv=A['poly'])
    else:
        m.cyl('gun', (0, 0.022, 0.125), (0, 0.022, 0.31), 0.025, 0.022, seg=10, uv=A['poly'])
        for z in np.linspace(0.14, 0.29, 7):
            m.box('gun', (0, 0.022, z), (0.052, 0.006, 0.004), uv=A['poly'])      # vents/ribs
        m.cyl('gun', (0, 0.022, 0.125), (0, 0.022, 0.135), 0.03, seg=10, uv=A['steel'])   # delta ring
    cylz(m, 0.31, 0.50, 0.0085, y=0.022, seg=7)
    # front sight post (FSB)
    prof(m, [(0.37, 0.012), (0.405, 0.012), (0.40, 0.04), (0.392, 0.085), (0.383, 0.085), (0.378, 0.04)], 0.012, A['steel'])
    if variant in ('m4a1_sd', 'm4a1_acog'):
        cylz(m, 0.48, 0.67, 0.019, y=0.022, seg=10, uv='can')
        cylz(m, 0.67, 0.672, 0.012, y=0.022, seg=10, uv='steel')
        muzzle = 0.672
    else:
        cylz(m, 0.50, 0.548, 0.011, y=0.022, seg=8)
        for k in range(3):
            m.box('gun', (0, 0.022 + 0.011, 0.51 + k * 0.013), (0.004, 0.003, 0.008), uv=A['rubber'])
        muzzle = 0.548
    # magazine (curved STANAG)
    mag = [(0.033, -0.02), (0.088, -0.02), (0.09, -0.08), (0.098, -0.14), (0.11, -0.19), (0.115, -0.205), (0.06, -0.212), (0.056, -0.198),
           (0.046, -0.145), (0.038, -0.085)]
    prof(m, mag, 0.024, A['m4mag'])
    # sights / optics
    if variant == 'm4a1':
        prof(m, [(-0.075, 0.053), (-0.04, 0.053), (-0.045, 0.085), (-0.065, 0.085)], 0.016, A['steel'])   # flip-up rear
    elif variant == 'm4a1_sd':
        # red dot (Aimpoint style) on cantilever mount
        boxg(m, (0, 0.062, -0.01), (0.02, 0.016, 0.05), 'alu')
        cylz(m, -0.05, 0.065, 0.019, y=0.09, seg=10, uv='alu')
        cylz(m, 0.065, 0.075, 0.021, y=0.09, seg=10, uv='rubber')
        m.cyl('gun', (0, 0.09, 0.0751), (0, 0.09, 0.0752), 0.017, seg=10, uv=A['lensr'])
        m.cyl('gun', (0, 0.09, -0.0501), (0, 0.09, -0.0502), 0.017, seg=10, uv=A['lens'])
        boxg(m, (0.022, 0.09, 0.005), (0.012, 0.016, 0.02), 'alu')
    elif variant == 'm4a1_acog':
        boxg(m, (0, 0.062, -0.0), (0.024, 0.016, 0.09), 'alu')
        cylz(m, -0.065, -0.02, 0.017, 0.016, y=0.092, seg=10, uv='alu')
        boxg(m, (0, 0.092, 0.01), (0.036, 0.038, 0.06), 'alu', bevel=0.008)
        cylz(m, 0.04, 0.09, 0.019, 0.025, y=0.092, seg=10, uv='alu')
        m.cyl('gun', (0, 0.092, 0.0901), (0, 0.092, 0.0902), 0.022, seg=10, uv=A['lens'])
        boxg(m, (0, 0.118, 0.01), (0.008, 0.012, 0.04), 'steel')
        # laser/IR box on side rail
        boxg(m, (-0.04, 0.022, 0.27), (0.024, 0.03, 0.06), 'poly', bevel=0.005)
    markers = [("muzzle", (0, 0.022, muzzle)), ("grip_L", (0, -0.02 if variant != 'm4a1' else 0.0, 0.23)), ("eject", (0.015, 0.025, 0.015)), ("mag", (0, -0.1, 0.07))]
    return m, markers

def m9(suppressed=False):
    m = Mesh(); m.tex_size = (S, S)
    slide = [(-0.065, 0.0), (0.135, 0.0), (0.135, 0.026), (0.13, 0.032), (-0.058, 0.032), (-0.065, 0.024)]
    prof(m, slide, 0.024, A['m9slide'])
    frame = [(-0.065, 0.0), (0.13, 0.0), (0.13, -0.012), (0.04, -0.016), (0.03, -0.022), (-0.03, -0.022), (-0.05, -0.015), (-0.065, -0.008)]
    prof(m, frame, 0.022, A['m9frame'])
    prof(m, [(-0.02, -0.02), (0.04, -0.02), (0.04, -0.045), (0.033, -0.045), (0.033, -0.026), (-0.012, -0.026)], 0.008, A['m9frame'])   # guard
    grip = [(-0.064, -0.012), (-0.008, -0.018), (-0.022, -0.13), (-0.072, -0.13), (-0.078, -0.115), (-0.07, -0.04)]
    prof(m, grip, 0.031, A['m9grip'])
    boxg(m, (0, -0.032, 0.005), (0.005, 0.02, 0.005), 'steel', R=rotm(20, 0, 0))
    boxg(m, (0, 0.035, 0.125), (0.004, 0.006, 0.006), 'steel'); boxg(m, (0, 0.035, -0.055), (0.016, 0.006, 0.006), 'steel')
    cylz(m, 0.135, 0.142, 0.007, y=0.017, seg=7)
    muzzle = 0.142
    if suppressed:
        cylz(m, 0.142, 0.30, 0.016, y=0.017, seg=10, uv='can'); muzzle = 0.30
    return m, [("muzzle", (0, 0.017, muzzle)), ("grip_L", (0, -0.06, -0.02)), ("eject", (0.012, 0.03, 0.03)), ("mag", (0, -0.12, -0.04))]

def shotgun():
    m = Mesh(); m.tex_size = (S, S)
    rec = [(-0.11, -0.025), (0.11, -0.025), (0.11, 0.035), (-0.06, 0.04), (-0.11, 0.03)]
    prof(m, rec, 0.032, A['sgrec'])
    prof(m, [(-0.04, -0.025), (0.03, -0.025), (0.03, -0.055), (0.024, -0.055), (0.024, -0.03), (-0.034, -0.03), (-0.034, -0.048), (-0.04, -0.048)], 0.01, A['poly'])
    stock = [(-0.11, -0.02), (-0.11, 0.03), (-0.44, 0.025), (-0.45, 0.02), (-0.45, -0.115), (-0.43, -0.12), (-0.19, -0.06), (-0.14, -0.1), (-0.09, -0.1), (-0.075, -0.05)]
    prof(m, stock, 0.038, A['sgstock'])
    cylz(m, 0.11, 0.62, 0.0115, y=0.02, seg=8)
    cylz(m, 0.11, 0.55, 0.011, y=-0.01, seg=8)
    cylz(m, 0.55, 0.56, 0.013, y=0.005, seg=8)
    m.box('gun', (0, 0.005, 0.27), (0.045, 0.05, 0.16), uv=A['sgpump'], bevel=0.012)
    boxg(m, (0, 0.035, 0.61), (0.004, 0.008, 0.006), 'brass')
    return m, [("muzzle", (0, 0.02, 0.62)), ("grip_L", (0, 0.0, 0.27)), ("eject", (0.016, 0.01, 0.03)), ("mag", (0, -0.02, 0.05))]

def ak():
    m = Mesh(); m.tex_size = (S, S)
    rec = [(-0.12, -0.02), (0.16, -0.02), (0.16, 0.03), (0.12, 0.042), (-0.1, 0.042), (-0.12, 0.03)]
    prof(m, rec, 0.03, A['akrec'])
    prof(m, [(-0.03, -0.02), (0.04, -0.02), (0.04, -0.05), (0.033, -0.05), (0.033, -0.026), (-0.024, -0.026), (-0.024, -0.045), (-0.03, -0.045)], 0.008, A['akm'])
    prof(m, [(-0.03, -0.02), (-0.06, -0.02), (-0.085, -0.11), (-0.074, -0.118), (-0.052, -0.115), (-0.035, -0.06)], 0.028, A['akgrip'])
    stock = [(-0.12, -0.02), (-0.12, 0.03), (-0.385, 0.0), (-0.40, -0.0), (-0.40, -0.12), (-0.385, -0.122), (-0.19, -0.04)]
    prof(m, stock, 0.036, A['akstock'])
    # lower handguard (wood) + upper handguard on gas tube
    m.box('gun', (0, 0.0, 0.25), (0.042, 0.04, 0.17), uv=A['wood'], bevel=0.01)
    cylz(m, 0.16, 0.38, 0.013, y=0.042, seg=8, uv='akm')
    m.box('gun', (0, 0.04, 0.24), (0.034, 0.026, 0.15), uv=A['wood2'], bevel=0.009)
    cylz(m, 0.16, 0.56, 0.0095, y=0.008, seg=7, uv='akm')
    prof(m, [(0.37, 0.0), (0.40, 0.0), (0.40, 0.055), (0.39, 0.07), (0.38, 0.07), (0.375, 0.04)], 0.016, A['akm'])   # front sight block
    prof(m, [(0.08, 0.04), (0.13, 0.04), (0.12, 0.06), (0.09, 0.055)], 0.024, A['akm'])                             # rear sight
    cylz(m, 0.56, 0.6, 0.012, 0.01, y=0.008, seg=7, uv='akm')
    # curved 30-rd magazine
    mag = [(0.05, -0.02), (0.11, -0.02), (0.13, -0.08), (0.16, -0.14), (0.19, -0.19), (0.2, -0.205), (0.15, -0.225), (0.135, -0.21),
           (0.105, -0.155), (0.075, -0.09)]
    prof(m, mag, 0.026, A['akmag'])
    return m, [("muzzle", (0, 0.008, 0.6)), ("grip_L", (0, -0.02, 0.25)), ("eject", (0.016, 0.03, 0.06)), ("mag", (0, -0.12, 0.12))]

def mp5sd():
    """MP5SD-style integrally suppressed 9 mm SMG (Choi)."""
    m = Mesh(); m.tex_size = (S, S)
    rec = [(-0.11, -0.005), (0.14, -0.005), (0.14, 0.032), (0.12, 0.04), (-0.1, 0.04), (-0.11, 0.03)]
    prof(m, rec, 0.03, A['akm'])
    rail(m, -0.08, 0.1, 0.04)
    prof(m, [(-0.04, -0.005), (0.03, -0.005), (0.03, -0.035), (-0.04, -0.03)], 0.026, A['poly'])                         # trigger group
    prof(m, [(-0.03, -0.03), (-0.055, -0.03), (-0.08, -0.115), (-0.07, -0.122), (-0.05, -0.12), (-0.035, -0.065)], 0.028, A['m4grip'])
    m.box('gun', (0, 0.012, 0.19), (0.044, 0.05, 0.1), uv=A['poly'], bevel=0.01)                                           # handguard
    cylz(m, 0.14, 0.41, 0.022, y=0.018, seg=10, uv='can')                                                                    # integral can
    cylz(m, 0.41, 0.412, 0.012, y=0.018, seg=10, uv='steel')
    for sx in (1, -1):
        cylz(m, -0.11, -0.3, 0.005, y=0.02, x=sx * 0.016, seg=5, uv='steel')                                                   # collapsible stock rods
    boxg(m, (0, -0.005, -0.305), (0.04, 0.1, 0.014), 'rubber', bevel=0.004)
    mag = [(0.035, -0.005), (0.07, -0.005), (0.08, -0.06), (0.1, -0.13), (0.11, -0.16), (0.08, -0.17), (0.068, -0.13), (0.05, -0.06)]
    prof(m, mag, 0.02, A['m4mag'])
    # red dot
    boxg(m, (0, 0.05, 0.0), (0.02, 0.012, 0.04), 'alu')
    cylz(m, -0.03, 0.05, 0.016, y=0.072, seg=10, uv='alu')
    m.cyl('gun', (0, 0.072, 0.0501), (0, 0.072, 0.0502), 0.014, seg=10, uv=A['lensr'])
    return m, [("muzzle", (0, 0.018, 0.412)), ("grip_L", (0, -0.01, 0.19)), ("eject", (0.016, 0.03, 0.05)), ("mag", (0, -0.1, 0.07))]

def mag_stanag():
    m = Mesh(); m.tex_size = (S, S)
    prof(m, [(0.0, 0.0), (0.055, 0.0), (0.057, -0.06), (0.065, -0.12), (0.077, -0.17), (0.082, -0.185), (0.027, -0.192), (0.023, -0.178),
             (0.013, -0.125), (0.005, -0.065)], 0.024, A['m4mag'])
    boxg(m, (0, 0.004, 0.03), (0.018, 0.008, 0.05), 'brass')
    return m, []

def mag_ak():
    m = Mesh(); m.tex_size = (S, S)
    prof(m, [(0.0, 0.0), (0.06, 0.0), (0.08, -0.06), (0.11, -0.12), (0.14, -0.17), (0.15, -0.185), (0.1, -0.205), (0.085, -0.19), (0.055, -0.135), (0.025, -0.07)], 0.026, A['akmag'])
    return m, []

def mag_m9():
    m = Mesh(); m.tex_size = (S, S)
    prof(m, [(0, 0), (0.035, 0), (0.025, -0.12), (-0.01, -0.12)], 0.018, A['m9mag'])
    return m, []

def casing_556():
    m = Mesh(); m.tex_size = (S, S)
    m.cyl('gun', (0, 0, 0), (0, 0, 0.033), 0.0048, 0.0046, seg=6, uv=A['brass'])
    m.cyl('gun', (0, 0, 0.033), (0, 0, 0.04), 0.0046, 0.0031, seg=6, uv=A['brass'])
    m.cyl('gun', (0, 0, 0.04), (0, 0, 0.045), 0.0031, seg=6, uv=A['brass'])
    return m, []

def shell_12g():
    m = Mesh(); m.tex_size = (S, S)
    m.cyl('gun', (0, 0, 0), (0, 0, 0.065), 0.0105, seg=8, uv=A['shell'])
    m.cyl('gun', (0, 0, -0.002), (0, 0, 0.012), 0.0112, seg=8, uv=A['brass'])
    return m, []

def flash_tex(seed):
    """RGBA muzzle-flash star (additive)."""
    w = 64; img = np.zeros((w, w, 3), np.float32); a = np.zeros((w, w), np.float32)
    yy, xx = np.mgrid[0:w, 0:w]; cx = cy = w / 2 - 0.5
    d = np.hypot(xx - cx, yy - cy) / (w / 2); ang = np.arctan2(yy - cy, xx - cx)
    R = np.random.default_rng(seed)
    spikes = np.zeros_like(d)
    for k in range(7):
        t = R.random() * 2 * math.pi; width = 0.10 + R.random() * 0.1; length = 0.6 + R.random() * 0.4
        da = np.abs((ang - t + math.pi) % (2 * math.pi) - math.pi)
        spikes = np.maximum(spikes, np.clip(1 - da / width, 0, 1) * np.clip(1 - d / length, 0, 1))
    core = np.clip(1 - d / 0.35, 0, 1)
    v = np.clip(core * 1.2 + spikes, 0, 1)
    img[..., 0] = v; img[..., 1] = v * 0.78; img[..., 2] = v * 0.4 + core * 0.4
    a = v
    img = np.floor(img * 8) / 8   # quantize (PS2-ish)
    return P.to_img(img, a)

def flash_side_tex(seed):
    w, h = 64, 32; img = np.zeros((h, w, 3), np.float32)
    yy, xx = np.mgrid[0:h, 0:w]
    R = np.random.default_rng(seed)
    t = xx / w; half = (1 - t) ** 0.7 * 0.5 * (0.6 + 0.4 * np.sin(t * 18 + R.random() * 6) ** 2)
    v = np.clip(1 - np.abs(yy - h / 2 + 0.5) / (h * half + 1e-6), 0, 1) * (1 - t * 0.6)
    img[..., 0] = v; img[..., 1] = v * 0.75; img[..., 2] = v * 0.35
    img = np.floor(img * 8) / 8
    return P.to_img(img, v)

def muzzle_flash(seed):
    g = GLB()
    m = Mesh(); m.tex_size = (64, 64)
    m.plane('fx', (0, 0, 0.0), 0.16, 0.16, R=np.eye(3), uv=(0, 0, 64, 64), double=True)
    ms = Mesh(); ms.tex_size = (64, 32)
    for ang in (0, 60, 120):
        ms.plane('fx2', (0, 0, 0.12), 0.24, 0.08, R=rotm(0, -90, 0) @ rotm(ang, 0, 0), uv=(0, 0, 64, 32), double=True)
    mats = {'fx': g.material('flash_front_add', tex=('flash_front', flash_tex(seed)), alpha='blend', double=True, emissive=(1, 1, 1),
                             emissive_tex=('flash_front', flash_tex(seed)))}
    mats2 = {'fx2': g.material('flash_side_add', tex=('flash_side', flash_side_tex(seed)), alpha='blend', double=True, emissive=(1, 1, 1),
                               emissive_tex=('flash_side', flash_side_tex(seed)))}
    root = g.node('muzzle_flash')
    g.node('front', parent=root, mesh=g.mesh('front', m, mats))
    g.node('side', parent=root, mesh=g.mesh('side', ms, mats2))
    return g, m.tri_count() + ms.tri_count()

if __name__ == '__main__':
    tex = atlas(); tex.save(os.path.join(OUT, 'guns_atlas.png'))
    info = {}
    items = {'m4a1': lambda: m4('m4a1'), 'm4a1_sd': lambda: m4('m4a1_sd'), 'm4a1_acog': lambda: m4('m4a1_acog'),
             'm9': lambda: m9(False), 'm9_sd': lambda: m9(True), 'shotgun_870': shotgun, 'ak47': ak, 'mp5sd': mp5sd,
             'mag_stanag': mag_stanag, 'mag_ak': mag_ak, 'mag_m9': mag_m9, 'casing_556': casing_556, 'shell_12g': shell_12g}
    for name, fn in items.items():
        m, markers = fn()
        g = GLB()
        mats = {'gun': g.material('gun_' + ('metal'), tex=('guns_atlas', tex), metal=0.35, rough=0.55)}
        mi = g.mesh(name, m, mats)
        root = g.node(name, mesh=mi)
        for nm, pos in markers: g.node(nm, parent=root, t=pos)
        g.save(os.path.join(OUT, name + '.glb'))
        info[name] = m.tri_count(); print(name, m.tri_count())
    for k in (1, 2):
        g, n = muzzle_flash(k); g.save(os.path.join(OUT, 'muzzle_flash_%d.glb' % k)); info['muzzle_flash_%d' % k] = n
    json.dump(info, open(os.path.join(OUT, 'guns.json'), 'w'), indent=1)
