"""Skinned low-poly humanoids (realistic proportions, ~1.8 m) with tactical gear, PS2-era fidelity.
Output: assets/characters/<id>.glb (+ <id>_atlas.png preview). Bones are animated procedurally in Godot."""
import sys, os, math, json
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, GLB, rotm, look_basis
import paint as P

OUT = sys.argv[1] if len(sys.argv) > 1 else 'assets/characters'
os.makedirs(OUT, exist_ok=True)
S = 256  # atlas size

# ------------------------------------------------------------------ skeleton (Y up, facing +Z, character's left = +X)
BONES = [  # name, parent, joint position (model space)
    ("hips", None, (0, 0.97, 0)), ("spine", "hips", (0, 1.08, 0)), ("chest", "spine", (0, 1.27, 0)),
    ("neck", "chest", (0, 1.50, -0.01)), ("head", "neck", (0, 1.585, 0.0)),
    ("upperarm_L", "chest", (0.185, 1.435, -0.015)), ("forearm_L", "upperarm_L", (0.215, 1.155, -0.03)), ("hand_L", "forearm_L", (0.235, 0.905, -0.005)),
    ("upperarm_R", "chest", (-0.185, 1.435, -0.015)), ("forearm_R", "upperarm_R", (-0.215, 1.155, -0.03)), ("hand_R", "forearm_R", (-0.235, 0.905, -0.005)),
    ("thigh_L", "hips", (0.095, 0.93, 0)), ("shin_L", "thigh_L", (0.1, 0.505, 0.012)), ("foot_L", "shin_L", (0.105, 0.085, -0.03)),
    ("thigh_R", "hips", (-0.095, 0.93, 0)), ("shin_R", "thigh_R", (-0.1, 0.505, 0.012)), ("foot_R", "shin_R", (-0.105, 0.085, -0.03)),
]
BI = {b[0]: i for i, b in enumerate(BONES)}
BP = {b[0]: np.array(b[2], float) for b in BONES}

# ------------------------------------------------------------------ atlas layout (px rects)
A = dict(head=(0, 0, 64, 64), neck=(64, 0, 96, 16), ear=(64, 16, 80, 32), nose=(80, 16, 96, 32), hair=(96, 0, 128, 32),
         shirt=(0, 64, 128, 128), pants=(128, 64, 192, 128), sleeve=(192, 64, 256, 128),
         vest=(0, 128, 128, 192), pouch=(128, 128, 160, 160), boot=(160, 128, 192, 160), glove=(192, 128, 224, 160),
         knee=(224, 128, 256, 160), helmet=(0, 192, 64, 256), pack=(64, 192, 128, 256), hat=(128, 192, 192, 256),
         strap=(192, 160, 256, 176), sole=(192, 176, 224, 192), metal=(224, 176, 256, 192), belt=(192, 192, 256, 208),
         radio=(192, 208, 224, 240), skin=(224, 208, 256, 240), visor=(128, 32, 160, 64), hood=(160, 0, 224, 64))

HEAD_Y0, HEAD_Y1 = 1.535, 1.815
NSCALE = float(os.environ.get("NSCALE", "1.0"))      # ring segment multiplier (hi-res hero models; 1B Hong Shing: 0.6 for the 800-1300 tri budget)
HEADMAT = 'body'  # material used by the head mesh
LOW = os.environ.get("LOW", "") == "1"                 # 1B.2 low-poly pass: fewer rows, unbevelled boxes, fewer gear bits
def thin(lst, keep_head=0):
    """LOW: keep the first keep_head rows, then every other row (always the last)."""
    if not LOW: return lst
    rest = lst[keep_head:]
    out = lst[:keep_head] + [x for i, x in enumerate(rest) if i % 2 == 1 or i == len(rest) - 1]
    return out

def ell(cx, y, cz, rx, rzf, rzb, n=16, ex=2.0, shape=None):
    n = max(4, int(round(n * NSCALE)))
    pts = []
    for k in range(n):
        t = 2 * math.pi * k / n   # t=0 -> front (+Z); increases toward character's left (+X)
        s, c = math.sin(t), math.cos(t)
        rz = rzf if c >= 0 else rzb
        x = math.copysign(abs(s) ** (2 / ex), s) * rx
        z = math.copysign(abs(c) ** (2 / ex), c) * rz
        if shape: x, z = shape(t, x, z)
        pts.append((cx + x, y, cz + z))
    return pts

def blend(a, b, w): return (BI[a], BI[b], w)

# ------------------------------------------------------------------ body parts
def build_body(m, sp):
    """sp: style params dict."""
    bulk = sp.get('bulk', 1.0); slim = sp.get('slim', 1.0)
    # --- torso (shirt) loft from crotch to neck
    T = [(0.885, .150, .095, .095, 'hips', 'hips', 1), (0.95, .165, .105, .10, 'hips', 'hips', 1), (1.02, .160, .100, .095, 'hips', 'spine', .6),
         (1.10, .156, .099, .094, 'spine', 'spine', 1), (1.19, .168, .108, .098, 'spine', 'chest', .5), (1.28, .186, .116, .104, 'chest', 'chest', 1),
         (1.37, .192, .116, .104, 'chest', 'chest', 1), (1.425, .186, .102, .098, 'chest', 'chest', 1), (1.465, .150, .084, .088, 'chest', 'chest', 1),
         (1.495, .105, .066, .070, 'chest', 'neck', .7), (1.51, .066, .058, .060, 'chest', 'neck', .4)]
    T = thin(T, 3)
    rings, bones = [], []
    for y, rx, rzf, rzb, b0, b1, w in T:
        k = bulk if y > 1.0 else 1.0
        rings.append(ell(0, y, 0.0, rx * k * slim, rzf * k, rzb * k, 16, 2.6 if y < 1.33 else 2.0)); bones.append(blend(b0, b1, w))
    pa = A['pants']
    m.loft('body', rings[:3], (pa[0], pa[1], pa[2], pa[1] + 14), bones_rows=bones[:3], cap0=True)
    m.loft('body', rings[2:], (A['shirt'][0], A['shirt'][3], A['shirt'][2], A['shirt'][1]), bones_rows=bones[2:])
    # neck
    m.loft('body', [ell(0, 1.47, -0.005, .058, .055, .058, 10), ell(0, 1.53, -0.005, .053, .05, .055, 10), ell(0, 1.585, -0.01, .052, .048, .052, 10)],
           (A['neck'][0], A['neck'][1], A['neck'][2], A['neck'][3]), bones_rows=[BI['chest'], blend('neck', 'chest', .7), BI['head']])
    build_head(m, sp)
    # --- legs (pants)
    for side, sx in (('L', 1), ('R', -1)):
        hip, knee, ank = BP['thigh_' + side], BP['shin_' + side], BP['foot_' + side]
        L = [(0.96, .098, .098, .095, 'thigh', 'hips', .6), (0.86, .092, .095, .092, 'thigh', 'thigh', 1), (0.72, .080, .082, .080, 'thigh', 'thigh', 1),
             (0.59, .068, .072, .068, 'thigh', 'shin', .8), (0.505, .062, .068, .062, 'shin', 'thigh', .5), (0.43, .060, .062, .066, 'shin', 'shin', 1),
             (0.31, .056, .055, .062, 'shin', 'shin', 1), (0.19, .055, .055, .058, 'shin', 'shin', 1), (0.15, .053, .053, .055, 'shin', 'shin', 1)]
        if LOW: L = [L[i] for i in (0, 2, 4, 6, 8)]
        rings, bones = [], []
        for y, rx, rzf, rzb, b0, b1, w in L:
            t = (hip[1] - y) / (hip[1] - knee[1]) if y > knee[1] else 1 + (knee[1] - y) / (knee[1] - ank[1])
            c = hip + (knee - hip) * t if t <= 1 else knee + (ank - knee) * (t - 1)
            if b0 == 'hips' or b1 == 'hips': bb = (BI['thigh_' + side], BI['hips'], w)
            else: bb = (BI[b0 + '_' + side], BI[b1 + '_' + side], w)
            cargo = (lambda t_, x, z: (x * (1.18 if (sx * math.sin(t_) > 0.6) else 1.0), z)) if (0.62 < y < 0.8 and sp.get('cargo')) else None
            lg = sp.get('leg', 1) * (1.1 if sp.get('cargo') else 1.0)
            rings.append(ell(c[0], y, c[2], rx * lg, rzf * lg, rzb * lg, 12, 2.2, cargo)); bones.append(bb)
        # flip ring winding for consistency (ell goes CCW from +Z towards +X)
        m.loft('body', rings, (A['pants'][0], A['pants'][1], A['pants'][2], A['pants'][3]), bones_rows=bones)
        build_boot(m, side, sx, sp)
        if sp.get('kneepads'):
            kb = BI['shin_' + side]
            m.box('body', knee + (0, 0.005, 0.07), (0.105, 0.12, 0.035), R=rotm(-8, 0, 0), uv=A['knee'], bones=kb, bevel=0.012)
    # --- arms (sleeves) + hands
    for side, sx in (('L', 1), ('R', -1)):
        s, e, w = BP['upperarm_' + side], BP['forearm_' + side], BP['hand_' + side]
        top = s + (sx * -0.012, 0.0, 0)
        segs = [(top, .052, BI['upperarm_' + side], BI['chest'], .55), (s + (e - s) * 0.12, .060, BI['upperarm_' + side], BI['chest'], .9),
                (s + (e - s) * 0.5, .052, BI['upperarm_' + side], BI['upperarm_' + side], 1), (e, .046, BI['forearm_' + side], BI['upperarm_' + side], .5),
                (e + (w - e) * 0.3, .047, BI['forearm_' + side], BI['forearm_' + side], 1), (e + (w - e) * 0.85, .037, BI['forearm_' + side], BI['forearm_' + side], 1),
                (w + (0, 0.005, 0), .036, BI['forearm_' + side], BI['forearm_' + side], 1)]
        if LOW: segs = [segs[i] for i in (0, 2, 3, 4, 6)]
        rings, bones = [], []
        for i, (c, r, b0, b1, wt) in enumerate(segs):
            d = (e - s) if (i < 4 and not LOW) or (LOW and i < 3) else (w - e)
            Bm = look_basis(-d)
            r *= sp.get('arm', 1) * 1.12
            ring = []
            na = max(6, int(round(10 * NSCALE)))
            for k in range(na):
                a = 2 * math.pi * k / na
                ring.append(c + Bm @ np.array([math.cos(a) * r, 0, math.sin(a) * r * 1.05]))
            rings.append(ring); bones.append((b0, b1, wt))
        m.loft('body', rings, (A['sleeve'][0], A['sleeve'][1], A['sleeve'][2], A['sleeve'][3]), bones_rows=bones)
        if sp.get('cuffs'):
            m.cyl('body', w + (0, 0.07, 0), w + (0, 0.0, 0), .041, .040, seg=8, uv=A['glove'], bones=BI['forearm_' + side], caps=False)
        build_hand(m, side, sx, w, sp)

def build_head(m, sp):
    # rings: y, rx, front z, back z  (head centred slightly forward of neck)
    H = [(1.540, .030, .050, .010), (1.555, .045, .072, .035), (1.578, .060, .088, .055), (1.605, .069, .094, .072),
         (1.632, .074, .096, .086), (1.660, .077, .095, .095), (1.690, .079, .094, .100), (1.718, .078, .089, .101),
         (1.745, .074, .080, .097), (1.772, .064, .064, .086), (1.795, .047, .042, .064), (1.810, .025, .020, .035)]
    if LOW: H = [H[i] for i in (0, 2, 4, 6, 8, 10, 11)]
    hw = sp.get('headw', 1.0)
    rings = []
    for y, rx, zf, zb in H:
        def shape(t, x, z, y=y):
            # flatten cheeks, jaw angle, brow ridge
            if z > 0 and abs(math.sin(t)) > 0.55 and 1.57 < y < 1.66: x *= 1.04
            return x, z
        rings.append(ell(0, y, 0.012, rx * hw, zf, zb, 16, 2.3, shape))
    # UV: cylindrical, front centre (t=0) at u centre. ell starts at t=0; reorder so seam is at back (t=pi)
    rings = [r[len(r) // 2:] + r[:len(r) // 2] for r in rings]
    u0, v0, u1, v1 = A['head']
    m.loft('body', rings, (u0, v0 + (v1 - v0) * (HEAD_Y1 - H[0][0]) / (HEAD_Y1 - HEAD_Y0) * 0 + (v1 - v0) * (HEAD_Y1 - H[0][0]) / (HEAD_Y1 - HEAD_Y0), u1, v0 + (v1 - v0) * (HEAD_Y1 - H[-1][0]) / (HEAD_Y1 - HEAD_Y0)),
           bones_rows=[BI['head']] * len(H), cap1=True, cap0=True)
    hb = BI['head']
    # nose: small wedge
    nz = 0.106
    tip = np.array([0, 1.622, nz + 0.024]); top = np.array([0, 1.672, nz - 0.002]); bl = np.array([0.017, 1.614, nz - 0.002]); br = np.array([-0.017, 1.614, nz - 0.002])
    sl = np.array([0.012, 1.655, nz - 0.004]); sr = np.array([-0.012, 1.655, nz - 0.004])
    nu = A['nose']; t0 = m.uvpx(nu[0] + 8, nu[1] + 2); t1 = m.uvpx(nu[0] + 2, nu[3] - 2); t2 = m.uvpx(nu[2] - 2, nu[3] - 2); t3 = m.uvpx(nu[0] + 8, nu[3] - 1)
    for tri in ((top, sl, tip), (top, tip, sr), (sl, bl, tip), (tip, br, sr), (bl, br, tip)):
        m.tri_flat('body', *tri, t0, t1, t2, bones=hb)
    # ears
    for sx in (1, -1):
        m.box('body', (sx * 0.079, 1.655, 0.002), (0.018, 0.055, 0.03), R=rotm(0, sx * 12, 0), uv=A['ear'], bones=hb, bevel=0.006)
    # brows ridge (tiny box, gives silhouette)
    m.box('body', (0, 1.690, 0.100), (0.10, 0.012, 0.014), uv=A['skin'], bones=hb, bevel=0.004)

def build_boot(m, side, sx, sp):
    fb = BI['foot_' + side]; sb = BI['shin_' + side]
    a = BP['foot_' + side]
    bu = A['boot']
    # shaft
    m.loft('body', [ell(a[0], 0.205, a[2] + 0.01, .058, .058, .060, 10), ell(a[0], 0.12, a[2] + 0.01, .058, .06, .062, 10), ell(a[0], 0.06, a[2] + 0.02, .055, .075, .065, 10)],
           (bu[0], bu[1], bu[2], bu[1] + 12), bones_rows=[sb, (fb, sb, .5), fb])
    # foot: loft along z from heel to toe with rounded cross sections
    rings = []
    zs = [(-0.07, .046, .06), (-0.02, .052, .075), (0.05, .055, .07), (0.11, .052, .055), (0.15, .045, .04), (0.175, .032, .028)]
    for z, rx, hgt in zs:
        ring = []
        for k in range(10):
            t = 2 * math.pi * k / 10
            ring.append((a[0] + math.sin(t) * rx * sp.get('foot', 1), 0.03 + hgt / 2 + math.cos(t) * hgt / 2, a[2] + 0.03 + z))
        rings.append(ring)
    m.loft('body', rings, (bu[0], bu[1] + 12, bu[2], bu[3]), bones_rows=[fb] * len(zs), cap0=True, cap1=True)
    # sole
    m.box('body', (a[0], 0.016, a[2] + 0.075), (0.112 * sp.get('foot', 1), 0.032, 0.275), uv=A['sole'], bones=fb, bevel=0.008)

def build_hand(m, side, sx, w, sp):
    hb = BI['hand_' + side]
    g = A['glove'] if sp.get('gloves', True) else A['skin']
    d = np.array([0.012 * sx, -1, 0.0]); d /= np.linalg.norm(d)
    # palm (slightly flattened, thumb side towards +Z)
    m.box('body', w + d * 0.05, (0.035, 0.09, 0.082), R=rotm(0, 0, sx * 4), uv=g, bones=hb, bevel=0.012)
    # curled fingers block
    m.box('body', w + d * 0.105 + (sx * -0.012, 0, 0.004), (0.03, 0.05, 0.076), R=rotm(0, 0, sx * -18), uv=g, bones=hb, bevel=0.012)
    # thumb
    m.cyl('body', w + d * 0.03 + (0, 0, 0.04), w + d * 0.085 + (sx * -0.012, 0, 0.055), .013, .011, seg=6, uv=g, bones=hb)

# ------------------------------------------------------------------ gear
def vest(m, sp):
    """Plate carrier with cummerbund, shoulder straps, MOLLE pouches."""
    cb = BI['chest']; spb = BI['spine']
    v = A['vest']
    k = sp.get('bulk', 1.0)
    # front & back plates (thick rounded boxes) + cummerbund ring
    m.box('gear', (0, 1.255, 0.118 * k), (0.30, 0.33, 0.045), R=rotm(-4, 0, 0), uv=v, bones=cb, bevel=0.015)
    m.box('gear', (0, 1.27, -0.112 * k), (0.30, 0.34, 0.045), R=rotm(3, 0, 0), uv=v, bones=cb, bevel=0.015)
    rings = [ell(0, y, 0.0, rx * k, rz * k, rz * k, 16, 2.6) for y, rx, rz in ((1.09, .168, .118), (1.15, .170, .122), (1.21, .178, .126))]
    m.loft('gear', rings, (v[0], v[1] + 40, v[2], v[3]), bones_rows=[(spb, cb, .5), (cb, spb, .7), cb])
    # shoulder straps
    for sx in (1, -1):
        m.box('gear', (sx * 0.105, 1.445, 0.0), (0.065, 0.035, 0.24), R=rotm(0, 0, sx * -8), uv=A['strap'], bones=cb, bevel=0.01)
    # front magazine pouches (triple) + admin pouch
    pu = A['pouch']
    if LOW:   # one block for the triple mag pouch
        m.box('gear', (0, 1.175, 0.16 * k), (0.25, 0.115, 0.05), uv=pu, bones=cb, bevel=0.01)
    else:
        for i in range(3):
            x = (i - 1) * 0.085
            m.box('gear', (x, 1.175, 0.16 * k), (0.072, 0.115, 0.05), uv=pu, bones=cb, bevel=0.01)
            m.box('gear', (x, 1.243, 0.165 * k), (0.074, 0.03, 0.056), uv=A['strap'], bones=cb, bevel=0.006)  # flap
        m.box('gear', (0.0, 1.34, 0.153 * k), (0.15, 0.08, 0.03), uv=pu, bones=cb, bevel=0.008)
    # radio pouch + antenna on left back
    m.box('gear', (0.13, 1.30, -0.14 * k), (0.06, 0.13, 0.05), uv=A['radio'], bones=cb, bevel=0.01)
    m.cyl('gear', (0.13, 1.36, -0.14 * k), (0.15, 1.62, -0.17 * k), .005, .004, seg=4, uv=A['metal'], bones=cb)
    # side pouches on cummerbund
    for sx in (1, -1):
        m.box('gear', (sx * 0.175 * k, 1.13, 0.02), (0.05, 0.1, 0.09), uv=pu, bones=spb, bevel=0.01)
    # belt + holster/dump pouch
    m.loft('gear', [ell(0, y, 0.0, .17, .11, .105, 16, 2.6) for y in (0.975, 1.02)], (A['belt'][0], A['belt'][1], A['belt'][2], A['belt'][3]), bones_rows=[BI['hips'], BI['hips']])
    m.box('gear', (-0.18, 0.93, 0.0), (0.05, 0.16, 0.08), uv=A['pouch'], bones=BI['hips'], bevel=0.012)

def backpack(m, sp):
    cb = BI['chest']
    m.box('gear', (0, 1.24, -0.20), (0.28, 0.38, 0.13), R=rotm(5, 0, 0), uv=A['pack'], bones=cb, bevel=0.03)
    m.box('gear', (0, 1.10, -0.28), (0.22, 0.12, 0.06), uv=A['pack'], bones=cb, bevel=0.02)
    m.cyl('gear', (-0.12, 1.47, -0.22), (0.12, 1.47, -0.22), .05, seg=8, uv=A['hat'], bones=cb)   # rolled mat

def helmet(m, sp):
    hb = BI['head']
    rings = []
    for y, rx, zf, zb in ((1.695, .104, .114, .120), (1.72, .107, .116, .123), (1.765, .102, .106, .115), (1.80, .085, .087, .096), (1.828, .058, .058, .066), (1.845, .025, .025, .03)):
        def cut(t, x, z, y=y):
            # cut-away over ears (high-cut helmet) and brim at front
            if y < 1.69 and 0.9 < abs(t) < 2.0: return x * 1.0, z
            return x, z
        rings.append(ell(0, y, 0.0, rx, zf, zb, 16, 2.1, cut))
    h = A['helmet']
    m.loft('gear', rings, (h[0], h[1] + 16, h[2], h[3]), bones_rows=[hb] * len(rings), cap1=True)
    # rim (flat ring underside)
    m.loft('gear', [ell(0, 1.695, 0.0, .104, .114, .120, 16, 2.1), ell(0, 1.70, 0.0, .088, .098, .104, 16, 2.1)], (h[0], h[1], h[2], h[1] + 6), bones_rows=[hb, hb])
    # NVG shroud, side rails, velcro patch
    m.box('gear', (0, 1.745, 0.112), (0.045, 0.03, 0.022), uv=A['metal'], bones=hb, bevel=0.006)
    for sx in (1, -1):
        m.box('gear', (sx * 0.103, 1.735, 0.0), (0.012, 0.016, 0.11), R=rotm(0, 0, sx * -12), uv=A['metal'], bones=hb, bevel=0.004)
    m.box('gear', (0, 1.775, -0.115), (0.065, 0.04, 0.03), R=rotm(25, 0, 0), uv=A['metal'], bones=hb, bevel=0.008)   # counterweight
    if sp.get('nvg'):
        # NVG flipped up (stowed) on the mount
        m.box('gear', (0, 1.775, 0.13), (0.06, 0.03, 0.04), R=rotm(-30, 0, 0), uv=A['metal'], bones=hb, bevel=0.008)
        for sx in (1, -1):
            m.cyl('gear', (sx * 0.022, 1.79, 0.12), (sx * 0.022, 1.825, 0.09), .015, .013, seg=7, uv=A['metal'], bones=hb)

def boonie(m, sp):
    hb = BI['head']; h = A['hat']
    crown = [ell(0, y, 0.008, rx, rz, rz + 0.005, 14, 2.2) for y, rx, rz in ((1.70, .088, .104), (1.76, .086, .10), (1.80, .074, .088), (1.815, .05, .06))]
    m.loft('gear', crown, (h[0], h[1], h[2], h[1] + 40), bones_rows=[hb] * 4, cap1=True)
    brim = [ell(0, 1.705, 0.008, .088, .104, .109, 14, 2.2), ell(0, 1.685, 0.008, .15, .165, .165, 14, 2.0), ell(0, 1.672, 0.008, .158, .172, .172, 14, 2.0)]
    m.loft('gear', brim, (h[0], h[1] + 40, h[2], h[3]), bones_rows=[hb] * 3)
    m.loft('gear', brim[::-1], (h[0], h[1] + 40, h[2], h[3]), bones_rows=[hb] * 3)   # underside

def beanie(m, sp):
    hb = BI['head']; h = A['hat']
    rings = [ell(0, y, 0.008, rx, rz, rz + .006, 14, 2.2) for y, rx, rz in ((1.675, .084, .099), (1.72, .086, .101), (1.77, .080, .094), (1.805, .062, .072), (1.826, .03, .036))]
    m.loft('gear', rings, (h[0], h[1], h[2], h[3]), bones_rows=[hb] * 5, cap1=True)
    m.loft('gear', [ell(0, 1.672, .008, .086, .101, .106, 14, 2.2), ell(0, 1.705, .008, .088, .103, .108, 14, 2.2)], (h[0], h[3] - 10, h[2], h[3]), bones_rows=[hb, hb])

def cap(m, sp):
    hb = BI['head']; h = A['hat']
    rings = [ell(0, y, 0.005, rx, rz, rz + .006, 14, 2.2) for y, rx, rz in ((1.70, .084, .099), (1.745, .083, .096), (1.785, .07, .08), (1.812, .045, .05), (1.822, .015, .015))]
    m.loft('gear', rings, (h[0], h[1], h[2], h[3] - 16), bones_rows=[hb] * 5, cap1=True)
    m.extrude('gear', [(-0.075, 0), (0.075, 0), (0.07, 0.06), (0.03, 0.085), (-0.03, 0.085), (-0.07, 0.06)], 0.008, origin=(0, 1.705, 0.085), R=rotm(-82, 0, 0), uv=(h[0], h[3] - 16, h[2], h[3]))

def conical(m, sp):
    """1B Hong Shing enforcer: conical straw hat (dou li) + chin strap."""
    hb = BI['head']; h = A['hat']
    rings = [ell(0, y, 0.008, r, r, r, 14, 2.0) for y, r in ((1.728, .29), (1.745, .25), (1.79, .15), (1.835, .07), (1.865, .012))]
    m.loft('gear', rings, (h[0], h[1], h[2], h[3]), bones_rows=[hb] * 5, cap1=True)
    m.loft('gear', rings[1::-1] if False else [rings[1], rings[0]], (h[0], h[1], h[2], h[1] + 16), bones_rows=[hb, hb])   # brim underside
    for sx in (1, -1):
        m.cyl('gear', (sx * 0.08, 1.70, 0.02), (sx * 0.02, 1.57, 0.07), .004, seg=3, uv=A['strap'], bones=hb)

def hood(m, sp):
    """Hoodie hood down around the neck/back + strings."""
    cb = BI['chest']; h = A['hood']
    rings = [ell(0, y, z, rx, rzf, rzb, 14, 2.2) for y, z, rx, rzf, rzb in ((1.43, -0.02, .14, .09, .12), (1.49, -0.035, .12, .07, .13), (1.53, -0.06, .10, .04, .11))]
    m.loft('gear', rings, h, bones_rows=[cb, (BI['neck'], cb, .3), BI['neck']])
    for sx in (1, -1):
        m.cyl('gear', (sx * 0.035, 1.44, 0.105), (sx * 0.04, 1.33, 0.12), .005, seg=4, uv=A['strap'], bones=cb)

def hood_up(m, sp):
    hb = BI['head']; h = A['hood']
    rings = [ell(0, y, 0.0, rx, rzf, rzb, 14, 2.2) for y, rx, rzf, rzb in ((1.52, .10, .10, .12), (1.60, .105, .09, .125), (1.70, .102, .105, .125), (1.78, .088, .095, .11), (1.83, .05, .05, .07))]
    m.loft('gear', rings, h, bones_rows=[(hb, BI['neck'], .5), hb, hb, hb, hb], cap1=True)

def jacket_collar(m, sp):
    cb = BI['chest']
    m.loft('gear', [ell(0, 1.44, -0.0, .125, .095, .095, 14, 2.2), ell(0, 1.52, -0.005, .085, .075, .08, 14, 2.2)], A['hood'], bones_rows=[cb, (BI['neck'], cb, .4)])

def hair_cap(m, sp, long=False):
    hb = BI['head']; h = A['hair']
    rings = [ell(0, y, 0.012, rx, rzf, rzb, 16, 2.3) for y, rx, rzf, rzb in ((1.70, .082, .097, .104), (1.745, .079, .089, .103), (1.78, .068, .07, .092), (1.805, .05, .046, .07), (1.822, .02, .02, .03))]
    m.loft('gear', rings, h, bones_rows=[hb] * 5, cap1=True)
    if long:
        back = [ell(0, y, -0.02, rx, .02, rzb, 12, 2.2) for y, rx, rzb in ((1.73, .092, .11), (1.62, .095, .105), (1.50, .085, .09))]
        m.loft('gear', back, h, bones_rows=[hb, hb, (hb, BI['neck'], .6)])

# ------------------------------------------------------------------ textures
def face(img, sp, seed):
    """Paint the head region: skin, eyes, brows, mouth, stubble, hair, with baked shading."""
    R = P.rng(seed)
    u0, v0, u1, v1 = A['head']; W = u1 - u0; H = v1 - v0
    skin = np.array(sp['skin'], np.float32)
    P.fill(img, A['head'], skin)
    P.noise(img, A['head'], 0.025, seed, cell=3, octaves=2)
    def yv(y): return int(v0 + (HEAD_Y1 - y) / (HEAD_Y1 - HEAD_Y0) * H)
    def ux(x):  # x offset from centre -> u (approx: front quarter spans u 16..48)
        return int(u0 + W / 2 + x / 0.08 * (W / 4) * 1.0)
    reg = P.region(img, A['head'])
    # side/back shading + under-jaw shadow
    xs = np.abs(np.linspace(-1, 1, W))[None, :, None]
    reg *= 1.0 - 0.28 * np.clip((xs - 0.35) / 0.65, 0, 1)
    ys = np.linspace(0, 1, H)[:, None, None]
    reg *= 1.0 - 0.25 * np.clip((ys - 0.82) / 0.18, 0, 1)
    dark = skin * 0.55; lip = skin * np.array([0.92, 0.72, 0.70])
    # eye sockets shade
    for sx in (-1, 1):
        cx = ux(sx * 0.03); cy = yv(1.662)
        P.rect(img, cx - 4, cy - 2, cx + 4, cy + 3, skin * 0.78)
        P.rect(img, cx - 3, cy, cx + 3, cy + 2, (0.86, 0.84, 0.80))          # sclera
        P.rect(img, cx - 1, cy, cx + 1, cy + 2, sp.get('eye', (0.22, 0.16, 0.10)))  # iris
        P.rect(img, cx - 4, cy - 1, cx + 4, cy, skin * 0.5)                 # upper lid line
        by = yv(1.688)
        P.rect(img, cx - 4 - (1 if sx > 0 else 0), by, cx + 4 + (1 if sx < 0 else 0), by + 2, sp['brow'])  # brows
    # nose shadow + nostrils
    P.rect(img, ux(0) - 1, yv(1.66), ux(0) + 2, yv(1.625), skin * 0.9)
    P.rect(img, ux(-0.012), yv(1.616), ux(0.014), yv(1.61), skin * 0.6)
    # mouth
    my = yv(1.592)
    P.rect(img, ux(-0.022), my, ux(0.024), my + 1, skin * 0.45)
    P.rect(img, ux(-0.018), my + 1, ux(0.02), my + 3, lip)
    # cheek / jaw modelling
    for sx in (-1, 1):
        P.rect(img, ux(sx * 0.055) - 2, yv(1.64), ux(sx * 0.055) + 2, yv(1.575), skin * 0.9)
    # stubble / beard
    if sp.get('beard', 0) > 0:
        a = sp['beard']
        bcol = np.array(sp['hair_col'], np.float32)
        for y in range(yv(1.63), yv(1.54)):
            for x in range(u0 + 6, u1 - 6):
                xr = (x - u0 - W / 2) / (W / 2)
                if abs(xr) > 0.62 and y < yv(1.6): continue
                if y < yv(1.615) and abs(xr) < 0.62 and not (abs(xr) < 0.3 and y > yv(1.625)): continue
                if R.random() < a: img[y, x] = img[y, x] * 0.62 + bcol * 0.38
                else: img[y, x] = img[y, x] * (0.93 - 0.1 * a)
        P.rect(img, ux(-0.02), yv(1.612), ux(0.022), yv(1.604), img[yv(1.608), ux(0)] * 0 + (skin * 0.4 + bcol * 0.6) if a > 0.5 else skin * 0.8)
    # hair on top/back of head
    hc = np.array(sp['hair_col'], np.float32)
    hl = sp.get('hairline', 1.728)
    for y in range(v0, yv(hl - 0.002) + 1):
        img[y, u0:u1] = hc
    for y in range(yv(hl), yv(1.6)):   # sides/back down to nape (not the face front)
        for x in range(u0, u1):
            xr = abs((x - u0 - W / 2) / (W / 2))
            if xr > (0.44 if y < yv(1.64) else 0.56): img[y, x] = hc
    P.noise(img, (u0, v0, u1, yv(hl)), 0.04, seed + 3)
    # ear texture
    P.fill(img, A['ear'], skin * 0.85); P.rect(img, A['ear'][0] + 4, A['ear'][1] + 4, A['ear'][2] - 4, A['ear'][3] - 4, skin * 0.6)
    P.fill(img, A['nose'], skin * 0.95); P.rect(img, A['nose'][0], A['nose'][3] - 4, A['nose'][2], A['nose'][3], skin * 0.7)
    P.fill(img, A['skin'], skin * 0.9)
    P.fill(img, A['neck'], skin * 0.85); P.vgrad(img, A['neck'], 0.8, 1.0)
    P.fill(img, A['hair'], hc); P.noise(img, A['hair'], 0.05, seed + 5); P.vgrad(img, A['hair'], 1.1, 0.8)
    for x in range(A['hair'][0], A['hair'][2], 2): P.vline(img, x, A['hair'][1], A['hair'][3], hc * 0.7, 0.5)
    if sp.get('shades'):
        for y in range(yv(1.676), yv(1.652) + 1):
            for x in range(ux(-0.062), ux(0.062) + 1):
                if u0 <= x < u1: img[y, x] = (0.03, 0.03, 0.035)

def fabric(img, r, base, seed, pattern=None, shade=True, weave=True):
    P.fill(img, r, base)
    if pattern == 'multicam':
        b = np.array(base)
        P.blobs(img, r, [b * 0.84, b * np.array([0.88, 0.94, 0.8]), b * 1.08, b * np.array([0.76, 0.8, 0.68])], 30, 4, seed, aspect=1.6)
    elif pattern == 'woodland':
        b = np.array(base)
        P.blobs(img, r, [b * 0.6, b * np.array([0.75, 0.85, 0.6]), b * 0.35, b * 1.2], 22, 6, seed, aspect=2.0)
    elif pattern == 'plaid':
        reg = P.region(img, r)
        for x in range(0, reg.shape[1], 8): reg[:, x:x + 2] *= 0.7
        for y in range(0, reg.shape[0], 8): reg[y:y + 2] *= 0.7
    elif pattern == 'denim':
        P.noise(img, r, 0.035, seed, cell=1, mono=True)
    P.noise(img, r, 0.035, seed + 1)
    P.noise(img, r, 0.022, seed + 2, cell=6, octaves=2)
    if weave: P.weave(img, r, 0.03)
    if shade: P.hgrad_center(img, r, 1.05, 0.8)

def paint_atlas(sp, seed):
    img = P.canvas(S, S, (0.3, 0.3, 0.3))
    face(img, sp, seed)
    # shirt
    fabric(img, A['shirt'], sp['shirt'], seed + 10, sp.get('shirt_pat'))
    sh = A['shirt']
    if sp.get('zip'):
        P.vline(img, sh[0] + 64, sh[1], sh[3], (0.1, 0.1, 0.1))
    if sp.get('hoodie_pocket'):
        P.rect(img, sh[0] + 46, sh[1] + 36, sh[0] + 82, sh[1] + 48, np.array(sp['shirt']) * 0.75)
        P.hline(img, sh[0] + 46, sh[0] + 82, sh[1] + 36, np.array(sp['shirt']) * 0.5)
    if sp.get('logo'):
        P.rect(img, sh[0] + 56, sh[1] + 14, sh[0] + 72, sh[1] + 22, sp['logo'])
    GOLD = np.array((0.78, 0.6, 0.2), np.float32)
    if sp.get('inner'):        # open jacket: inner tee/shirt strip down the front
        P.rect(img, sh[0] + 54, sh[1] + 4, sh[0] + 74, sh[3], sp['inner'])
    if sp.get('embroidery'):   # gold dragon embroidery on the jacket (front panels + back)
        P.blobs(img, sh, [GOLD, GOLD * 0.8], 34, 3, seed + 40, aspect=0.6)
        P.rect(img, sh[0] + 54, sh[1] + 4, sh[0] + 74, sh[3], sp.get('inner', sp['shirt']))
    if sp.get('back_dragon'):  # gold dragon on the back (back = atlas edges)
        for xx in list(range(sh[0], sh[0] + 22)) + list(range(sh[2] - 22, sh[2])):
            for yy in range(sh[1] + 14, sh[3] - 10):
                if (int(8 * np.sin((yy + xx * 0.7) * 0.35)) + xx) % 9 < 2: img[yy, xx] = GOLD
    if sp.get('chain'):
        for k in range(-9, 10):
            img[sh[1] + 6 + int(abs(k) * 0.9) if False else sh[1] + 4 + int((81 - k * k) / 6), sh[0] + 64 + k] = GOLD
    P.vgrad(img, A['shirt'], 0.8, 1.05)
    # sleeves
    fabric(img, A['sleeve'], sp.get('sleeve_col', sp['shirt']), seed + 11, sp.get('shirt_pat'))
    sl = A['sleeve']
    if sp.get('patch'):
        P.rect(img, sl[0] + 44, sl[1] + 8, sl[0] + 52, sl[1] + 14, sp['patch'])
    if sp.get('stripes'):      # tracksuit: two white stripes down each sleeve
        for x in (sl[0] + 30, sl[0] + 33): P.vline(img, x, sl[1], sl[3], (0.9, 0.9, 0.88))
    if sp.get('tattoo'):       # tank top: bare tattooed arms
        P.blobs(img, sl, [np.array(sp['skin']) * 0.35, np.array((0.12, 0.16, 0.2))], 26, 3, seed + 41, aspect=1.2)
    if sp.get('embroidery'):
        P.blobs(img, sl, [GOLD], 6, 3, seed + 42, aspect=0.6)
    P.vgrad(img, A['sleeve'], 1.05, 0.8)
    # pants
    fabric(img, A['pants'], sp['pants'], seed + 12, sp.get('pants_pat'))
    pa = A['pants']
    if sp.get('cargo'):
        for xo in (8, 40):
            P.rect(img, pa[0] + xo, pa[1] + 14, pa[0] + xo + 16, pa[1] + 30, np.array(sp['pants']) * 0.85)
            P.hline(img, pa[0] + xo, pa[0] + xo + 16, pa[1] + 14, np.array(sp['pants']) * 0.6)
            P.hline(img, pa[0] + xo, pa[0] + xo + 16, pa[1] + 18, np.array(sp['pants']) * 0.7)
    for x in (pa[0] + 16, pa[0] + 48): P.vline(img, x, pa[1], pa[3], np.array(sp['pants']) * 0.7)
    P.vgrad(img, A['pants'], 0.75, 1.0)
    # vest
    vcol = np.array(sp.get('vest', (0.2, 0.21, 0.17)), np.float32)
    fabric(img, A['vest'], vcol, seed + 13, sp.get('vest_pat'))
    if sp.get('hivis'):        # city worker: orange safety vest, two silver reflective bands
        ve = A['vest']
        for yo in (0.35, 0.7):
            y = int(ve[1] + (ve[3] - ve[1]) * yo)
            P.rect(img, ve[0], y, ve[2], y + 4, (0.85, 0.85, 0.82))
    else:
        P.molle(img, A['vest'], vcol * 0.5, spacing=5)
    P.edge_wear(img, A['vest'], 0.15)
    fabric(img, A['pouch'], vcol, seed + 14, sp.get('vest_pat'))
    po = A['pouch']
    P.rect(img, po[0], po[1], po[2], po[1] + 8, vcol * 0.8); P.hline(img, po[0], po[2], po[1] + 8, vcol * 0.5)
    P.rect(img, po[0] + 13, po[1] + 6, po[0] + 19, po[1] + 10, (0.08, 0.08, 0.08))
    P.molle(img, (po[0], po[1] + 12, po[2], po[3]), vcol * 0.55, spacing=6)
    P.fill(img, A['strap'], vcol * 0.8); P.noise(img, A['strap'], 0.03, seed + 15); P.hline(img, A['strap'][0], A['strap'][2], A['strap'][1] + 1, vcol * 0.5)
    P.hline(img, A['strap'][0], A['strap'][2], A['strap'][3] - 2, vcol * 0.5)
    # boots
    bc = np.array(sp.get('boot', (0.16, 0.13, 0.1)), np.float32)
    P.fill(img, A['boot'], bc); P.noise(img, A['boot'], 0.04, seed + 16, cell=2)
    bo = A['boot']
    for y in range(bo[1] + 2, bo[1] + 12, 3): P.hline(img, bo[0] + 12, bo[0] + 20, y, bc * 0.4)   # laces
    P.hline(img, bo[0], bo[2], bo[3] - 3, bc * 0.6)
    P.fill(img, A['sole'], (0.07, 0.07, 0.07)); P.noise(img, A['sole'], 0.02, seed + 17)
    # gloves
    gc = np.array(sp.get('glove', (0.12, 0.12, 0.11)), np.float32)
    P.fill(img, A['glove'], gc); P.noise(img, A['glove'], 0.04, seed + 18, cell=2)
    gl = A['glove']
    for x in range(gl[0] + 4, gl[2], 7): P.vline(img, x, gl[1] + 12, gl[3], gc * 0.6)
    P.rect(img, gl[0], gl[1], gl[2], gl[1] + 6, gc * 1.4)
    # kneepads
    P.fill(img, A['knee'], (0.09, 0.09, 0.09)); P.rect(img, A['knee'][0] + 6, A['knee'][1] + 6, A['knee'][2] - 6, A['knee'][3] - 6, (0.13, 0.13, 0.12))
    P.noise(img, A['knee'], 0.02, seed + 19)
    # helmet
    hc = np.array(sp.get('helmet', (0.22, 0.23, 0.19)), np.float32)
    fabric(img, A['helmet'], hc, seed + 20, sp.get('helmet_pat'), weave=False)
    he = A['helmet']
    for y in range(he[1] + 20, he[3], 9): P.hline(img, he[0], he[2], y, hc * 0.75)   # velcro bands
    P.rect(img, he[0], he[1], he[2], he[1] + 6, (0.06, 0.06, 0.06))
    # backpack
    pc = np.array(sp.get('pack', vcol), np.float32)
    fabric(img, A['pack'], pc, seed + 21, sp.get('vest_pat'))
    pk = A['pack']
    P.molle(img, (pk[0], pk[1] + 34, pk[2], pk[3]), pc * 0.5, spacing=6)
    P.rect(img, pk[0] + 8, pk[1] + 8, pk[2] - 8, pk[1] + 28, pc * 0.85); P.hline(img, pk[0] + 8, pk[2] - 8, pk[1] + 8, pc * 0.5)
    # hat (boonie/beanie/cap fabric)
    fabric(img, A['hat'], sp.get('hat_col', hc), seed + 22, sp.get('hat_pat'))
    if sp.get('knit'):
        reg = P.region(img, A['hat'])
        for x in range(0, reg.shape[1], 2): reg[:, x] *= 0.85
    # misc
    P.fill(img, A['metal'], (0.1, 0.1, 0.1)); P.noise(img, A['metal'], 0.03, seed + 23)
    P.fill(img, A['belt'], (0.14, 0.13, 0.1) if sp.get('gear_vest') else (0.08, 0.07, 0.06)); P.noise(img, A['belt'], 0.03, seed + 24)
    P.rect(img, A['belt'][0] + 28, A['belt'][1] + 2, A['belt'][0] + 36, A['belt'][3] - 2, (0.4, 0.4, 0.38))
    P.fill(img, A['radio'], (0.08, 0.08, 0.08)); P.rect(img, A['radio'][0] + 4, A['radio'][1] + 4, A['radio'][2] - 4, A['radio'][1] + 12, (0.2, 0.2, 0.2))
    hdc = np.array(sp.get('hood_col', sp['shirt']), np.float32)
    fabric(img, A['hood'], hdc, seed + 25, sp.get('shirt_pat'))
    P.fill(img, A['visor'], (0.05, 0.05, 0.06))
    if sp.get('grime'):        # 1D Afflicted: worn, stained, faded street clothes
        for k, key in enumerate(('shirt', 'sleeve', 'pants', 'boot', 'hood', 'hat')):
            reg = P.region(img, A[key])
            g = reg.mean(axis=2, keepdims=True)
            reg[:] = reg * 0.72 + g * 0.28           # faded
            P.blobs(img, A[key], [np.array((0.16, 0.13, 0.09)), np.array((0.22, 0.2, 0.16))], 10, 4, seed + 60 + k, aspect=1.3)
            P.noise(img, A[key], 0.06, seed + 70 + k, cell=2)
    return img

# ------------------------------------------------------------------ character definitions
OPS = dict(gear_vest=True, cargo=True, kneepads=True, gloves=True, cuffs=True, boot=(0.17, 0.14, 0.10), glove=(0.11, 0.11, 0.10))
SKIN = dict(light=(0.80, 0.62, 0.50), tan=(0.72, 0.53, 0.40), olive=(0.66, 0.50, 0.37), brown=(0.48, 0.33, 0.24), dark=(0.33, 0.22, 0.16), pale=(0.85, 0.68, 0.58))
CHARS = {
    # squad -------------------------------------------------------------
    "op_reid": dict(name="A. Reid", role="player / team lead", **OPS, skin=SKIN['tan'], hair_col=(0.12, 0.09, 0.07), brow=(0.1, 0.08, 0.06), beard=0.45,
                    shirt=(0.16, 0.17, 0.15), pants=(0.29, 0.29, 0.23), vest=(0.21, 0.22, 0.17), helmet=(0.25, 0.25, 0.20), headgear='helmet', nvg=True,
                    patch=(0.35, 0.33, 0.25), seed=11),
    "op_carter": dict(name="J. Carter", role="rifleman", **OPS, skin=SKIN['brown'], hair_col=(0.05, 0.04, 0.03), brow=(0.06, 0.04, 0.03), beard=0.25,
                      shirt=(0.33, 0.30, 0.23), shirt_pat='multicam', pants=(0.33, 0.30, 0.23), pants_pat='multicam', vest=(0.31, 0.27, 0.20),
                      hat_col=(0.33, 0.30, 0.23), hat_pat='multicam', headgear='boonie', backpack=True, seed=23),
    "op_sullivan": dict(name="M. Sullivan", role="breacher", **OPS, skin=SKIN['pale'], hair_col=(0.35, 0.22, 0.12), brow=(0.3, 0.18, 0.1), beard=0.7,
                        shirt=(0.11, 0.11, 0.11), pants=(0.22, 0.23, 0.19), vest=(0.12, 0.12, 0.11), hat_col=(0.10, 0.10, 0.10), knit=True,
                        headgear='beanie', seed=37, bulk=1.06),
    "op_miller": dict(name="Miller", role="marksman", **OPS, skin=SKIN['light'], hair_col=(0.25, 0.2, 0.14), brow=(0.2, 0.16, 0.1), beard=0.15,
                      shirt=(0.23, 0.25, 0.19), pants=(0.23, 0.25, 0.19), vest=(0.23, 0.25, 0.19), helmet=(0.24, 0.26, 0.2), helmet_pat='woodland',
                      headgear='helmet', backpack=True, seed=41),
    "op_davis": dict(name="Davis", role="medic / radio", **OPS, skin=SKIN['olive'], hair_col=(0.08, 0.06, 0.05), brow=(0.07, 0.05, 0.04), beard=0.55,
                     shirt=(0.30, 0.28, 0.22), pants=(0.33, 0.30, 0.23), vest=(0.30, 0.27, 0.20), hat_col=(0.18, 0.20, 0.16), headgear='cap',
                     seed=53, patch=(0.5, 0.12, 0.1)),
    # enemies ----------------------------------------------------------
    "enemy_hoodie": dict(name="Guard (hoodie)", role="enemy", skin=SKIN['light'], hair_col=(0.1, 0.08, 0.06), brow=(0.09, 0.07, 0.05), beard=0.3,
                         shirt=(0.10, 0.10, 0.11), hood_col=(0.10, 0.10, 0.11), pants=(0.17, 0.19, 0.24), pants_pat='denim', hoodie_pocket=True,
                         boot=(0.12, 0.12, 0.12), headgear='hood_up', seed=61, bulk=1.04, gloves=False),
    "enemy_jacket": dict(name="Guard (jacket)", role="enemy", skin=SKIN['brown'], hair_col=(0.04, 0.03, 0.03), brow=(0.05, 0.04, 0.03), beard=0.6,
                         shirt=(0.13, 0.12, 0.11), sleeve_col=(0.13, 0.12, 0.11), hood_col=(0.25, 0.20, 0.13), zip=True, pants=(0.12, 0.12, 0.13),
                         boot=(0.25, 0.18, 0.11), headgear='beanie', hat_col=(0.08, 0.08, 0.09), knit=True, seed=67, bulk=1.1, collar=True, gloves=False),
    "enemy_cap": dict(name="Guard (cap)", role="enemy", skin=SKIN['olive'], hair_col=(0.06, 0.05, 0.04), brow=(0.06, 0.05, 0.04), beard=0.4,
                      shirt=(0.20, 0.21, 0.18), hood_col=(0.20, 0.21, 0.18), pants=(0.10, 0.10, 0.10), boot=(0.55, 0.55, 0.53), headgear='cap',
                      hat_col=(0.08, 0.08, 0.1), hood=True, seed=71, gloves=False),
    # 1B Hong Shing Triad (reference/sheet_enemy_faction.jpg) -------------
    "hst_dealer": dict(name="Hong Shing Cartel Dealer", role="enemy - dealer/lookout", skin=SKIN['tan'], hair_col=(0.03, 0.03, 0.03), brow=(0.03, 0.03, 0.03), beard=0.15,
                       shirt=(0.05, 0.05, 0.055), sleeve_col=(0.05, 0.05, 0.055), inner=(0.86, 0.86, 0.84), stripes=True, zip=True, chain=True,
                       hood_col=(0.05, 0.05, 0.055), collar=True, pants=(0.16, 0.18, 0.24), pants_pat='denim', boot=(0.88, 0.88, 0.86), seed=101, gloves=False, bulk=1.04),
    "hst_enforcer": dict(name="Hong Shing Cartel Enforcer", role="enemy - gunman/enforcer", skin=SKIN['tan'], hair_col=(0.03, 0.03, 0.03), brow=(0.03, 0.03, 0.03), beard=0.5,
                         shirt=(0.06, 0.06, 0.06), sleeve_col=SKIN['tan'], tattoo=True, back_dragon=True, chain=True, gear_vest=True, vest=(0.09, 0.09, 0.09),
                         pants=(0.07, 0.07, 0.07), cargo=True, boot=(0.06, 0.06, 0.06), headgear='conical', hat_col=(0.72, 0.6, 0.36), seed=103, gloves=False, bulk=1.08),
    "hst_boss": dict(name="Hong Shing Cartel Boss / Lieutenant", role="enemy - lieutenant/commander", skin=SKIN['tan'], hair_col=(0.02, 0.02, 0.02), brow=(0.03, 0.03, 0.03), beard=0.75,
                     shirt=(0.05, 0.05, 0.05), sleeve_col=(0.05, 0.05, 0.05), embroidery=True, inner=(0.55, 0.08, 0.08), collar=True, hood_col=(0.05, 0.05, 0.05), shades=True,
                     pants=(0.06, 0.06, 0.065), boot=(0.04, 0.04, 0.04), seed=107, gloves=False, bulk=1.06),
    # civilians --------------------------------------------------------
    "civ_man": dict(name="Civilian (man)", role="civilian", skin=SKIN['dark'], hair_col=(0.05, 0.04, 0.03), brow=(0.05, 0.04, 0.03), beard=0.2,
                    shirt=(0.34, 0.22, 0.14), sleeve_col=(0.34, 0.22, 0.14), hood_col=(0.36, 0.3, 0.22), zip=True, pants=(0.19, 0.21, 0.26), pants_pat='denim',
                    boot=(0.36, 0.30, 0.22), seed=83, collar=True, gloves=False, bulk=1.05),
    "civ_woman": dict(name="Civilian (woman)", role="civilian", skin=SKIN['light'], hair_col=(0.18, 0.11, 0.07), brow=(0.16, 0.1, 0.06), beard=0,
                      shirt=(0.30, 0.13, 0.15), pants=(0.12, 0.12, 0.14), boot=(0.1, 0.09, 0.08), seed=89, slim=0.9, arm=0.88, leg=0.92,
                      long_hair=True, hairline=1.75, gloves=False, foot=0.85, headw=0.95, collar=True, hood_col=(0.3, 0.13, 0.15)),
    "civ_old": dict(name="Civilian (older man)", role="civilian", skin=SKIN['pale'], hair_col=(0.55, 0.55, 0.53), brow=(0.5, 0.5, 0.48), beard=0.35,
                    shirt=(0.28, 0.27, 0.22), shirt_pat='plaid', pants=(0.25, 0.22, 0.17), boot=(0.15, 0.1, 0.07), headgear='cap',
                    hat_col=(0.2, 0.22, 0.25), seed=97, bulk=1.08, gloves=False),
    # 1D residents (reference/sheet_citizens.jpg) -------------------------
    "cit_eagles": dict(name="Working-class local (Eagles fan)", role="resident", skin=SKIN['pale'], hair_col=(0.45, 0.43, 0.4), brow=(0.4, 0.38, 0.35), beard=0.55,
                       shirt=(0.05, 0.22, 0.17), sleeve_col=(0.05, 0.22, 0.17), logo=(0.85, 0.85, 0.82), zip=True, collar=True, hood_col=(0.05, 0.22, 0.17),
                       pants=(0.2, 0.24, 0.32), pants_pat='denim', boot=(0.5, 0.45, 0.38), headgear='cap', hat_col=(0.05, 0.22, 0.17), seed=201, bulk=1.14, gloves=False),
    "cit_neighbor": dict(name="Middle-aged woman (neighbor)", role="resident", skin=SKIN['olive'], hair_col=(0.08, 0.05, 0.04), brow=(0.07, 0.05, 0.04), beard=0,
                         shirt=(0.3, 0.14, 0.24), sleeve_col=(0.3, 0.14, 0.24), inner=(0.6, 0.6, 0.58), zip=True, collar=True, hood_col=(0.3, 0.14, 0.24),
                         pants=(0.26, 0.3, 0.4), pants_pat='denim', boot=(0.75, 0.73, 0.7), seed=203, slim=0.9, arm=0.88, leg=0.92, long_hair=True, hairline=1.75,
                         gloves=False, foot=0.85, headw=0.95),
    "cit_youngguy": dict(name="Young guy (worker)", role="resident", skin=SKIN['light'], hair_col=(0.2, 0.14, 0.08), brow=(0.18, 0.12, 0.07), beard=0.25,
                         shirt=(0.42, 0.42, 0.41), hood_col=(0.42, 0.42, 0.41), hood=True, hoodie_pocket=True, pants=(0.36, 0.33, 0.24), pants_pat='woodland', cargo=True,
                         boot=(0.45, 0.33, 0.18), headgear='beanie', hat_col=(0.08, 0.08, 0.08), knit=True, seed=205, gloves=False),
    "cit_corner": dict(name="Corner-store local (regular)", role="resident", skin=SKIN['dark'], hair_col=(0.03, 0.03, 0.03), brow=(0.03, 0.03, 0.03), beard=0.8,
                       shirt=(0.45, 0.45, 0.45), sleeve_col=(0.45, 0.45, 0.45), hood_col=(0.45, 0.45, 0.45), hoodie_pocket=True, pants=(0.42, 0.42, 0.42),
                       boot=(0.85, 0.85, 0.83), headgear='beanie', hat_col=(0.1, 0.1, 0.1), knit=True, seed=207, bulk=1.2, gloves=False),
    "cit_grandma": dict(name="Grandmother (longtime resident)", role="resident", skin=SKIN['dark'], hair_col=(0.62, 0.6, 0.58), brow=(0.5, 0.5, 0.48), beard=0,
                        shirt=(0.36, 0.26, 0.18), sleeve_col=(0.36, 0.26, 0.18), inner=(0.4, 0.15, 0.2), collar=True, hood_col=(0.42, 0.18, 0.24), pants=(0.3, 0.22, 0.16),
                        boot=(0.1, 0.08, 0.07), seed=209, slim=0.92, arm=0.88, leg=0.88, long_hair=True, hairline=1.75, gloves=False, foot=0.85, headw=0.95),
    "cit_worker": dict(name="City worker / handyman", role="resident", skin=SKIN['olive'], hair_col=(0.08, 0.06, 0.05), brow=(0.08, 0.06, 0.05), beard=0.6,
                       shirt=(0.2, 0.2, 0.22), gear_vest=True, hivis=True, vest=(0.95, 0.42, 0.08), pants=(0.33, 0.3, 0.24), cargo=True, boot=(0.4, 0.28, 0.15),
                       headgear='cap', hat_col=(0.18, 0.2, 0.18), seed=211, gloves=True, glove=(0.6, 0.5, 0.3)),
    "cit_commuter": dict(name="SEPTA commuter", role="resident", skin=SKIN['dark'], hair_col=(0.03, 0.03, 0.03), brow=(0.03, 0.03, 0.03), beard=0.3,
                         shirt=(0.08, 0.08, 0.09), sleeve_col=(0.08, 0.08, 0.09), inner=(0.55, 0.62, 0.72), collar=True, hood_col=(0.08, 0.08, 0.09),
                         pants=(0.34, 0.3, 0.24), boot=(0.12, 0.08, 0.06), seed=213, gloves=False),
    "cit_youngwoman": dict(name="Young woman (resident)", role="resident", skin=SKIN['tan'], hair_col=(0.06, 0.04, 0.03), brow=(0.06, 0.04, 0.03), beard=0,
                           shirt=(0.5, 0.5, 0.52), sleeve_col=(0.5, 0.5, 0.52), inner=(0.85, 0.84, 0.82), zip=True, collar=True, hood_col=(0.5, 0.5, 0.52),
                           pants=(0.3, 0.36, 0.48), pants_pat='denim', boot=(0.85, 0.84, 0.82), seed=215, slim=0.88, arm=0.86, leg=0.94, long_hair=True,
                           hairline=1.75, gloves=False, foot=0.82, headw=0.93),
    # 1D Afflicted (reference/sheet_afflicted.jpg): worn, stained, faded ---------
    "afl_canvas": dict(name="Afflicted (canvas jacket)", role="afflicted", grime=True, skin=(0.74, 0.6, 0.52), hair_col=(0.15, 0.12, 0.1), brow=(0.15, 0.12, 0.1), beard=0.65,
                       shirt=(0.5, 0.38, 0.2), sleeve_col=(0.5, 0.38, 0.2), inner=(0.18, 0.18, 0.2), zip=True, collar=True, hood_col=(0.45, 0.33, 0.18),
                       pants=(0.3, 0.34, 0.42), pants_pat='denim', boot=(0.55, 0.5, 0.42), headgear='beanie', hat_col=(0.1, 0.1, 0.1), knit=True, seed=301, gloves=False),
    "afl_crop": dict(name="Afflicted (cropped hoodie)", role="afflicted", grime=True, skin=(0.78, 0.66, 0.6), hair_col=(0.05, 0.04, 0.04), brow=(0.05, 0.04, 0.04), beard=0,
                     shirt=(0.14, 0.14, 0.16), sleeve_col=(0.14, 0.14, 0.16), hood_col=(0.14, 0.14, 0.16), hood=True, pants=(0.4, 0.4, 0.42), pants_pat='denim',
                     boot=(0.7, 0.68, 0.64), seed=303, slim=0.86, arm=0.85, leg=0.92, long_hair=True, hairline=1.75, gloves=False, foot=0.82, headw=0.93),
    "afl_hood": dict(name="Afflicted (black hoodie)", role="afflicted", grime=True, skin=(0.3, 0.21, 0.16), hair_col=(0.03, 0.03, 0.03), brow=(0.03, 0.03, 0.03), beard=0.35,
                     shirt=(0.08, 0.08, 0.09), hood_col=(0.08, 0.08, 0.09), hoodie_pocket=True, pants=(0.22, 0.24, 0.3), pants_pat='denim', boot=(0.6, 0.58, 0.55),
                     headgear='hood_up', seed=305, bulk=1.1, gloves=False),
    "afl_flannel": dict(name="Afflicted (flannel, grey beard)", role="afflicted", grime=True, skin=(0.8, 0.64, 0.56), hair_col=(0.62, 0.6, 0.57), brow=(0.55, 0.53, 0.5), beard=1.0,
                        shirt=(0.48, 0.12, 0.1), sleeve_col=(0.48, 0.12, 0.1), shirt_pat='plaid', collar=True, hood_col=(0.48, 0.12, 0.1), pants=(0.28, 0.32, 0.4),
                        pants_pat='denim', boot=(0.3, 0.2, 0.12), headgear='beanie', hat_col=(0.15, 0.15, 0.17), knit=True, seed=307, gloves=False),
    "afl_puffer": dict(name="Afflicted (purple puffer)", role="afflicted", grime=True, skin=(0.66, 0.5, 0.4), hair_col=(0.1, 0.07, 0.05), brow=(0.1, 0.07, 0.05), beard=0,
                       shirt=(0.36, 0.26, 0.38), sleeve_col=(0.36, 0.26, 0.38), inner=(0.55, 0.5, 0.42), zip=True, collar=True, hood_col=(0.36, 0.26, 0.38),
                       pants=(0.45, 0.45, 0.46), boot=(0.75, 0.73, 0.7), seed=309, bulk=1.18, slim=0.95, long_hair=True, hairline=1.75, gloves=False, foot=0.85, headw=0.95),
    "afl_track": dict(name="Afflicted (windbreaker)", role="afflicted", grime=True, skin=(0.62, 0.47, 0.36), hair_col=(0.05, 0.04, 0.03), brow=(0.05, 0.04, 0.03), beard=0.45,
                      shirt=(0.62, 0.6, 0.58), sleeve_col=(0.12, 0.14, 0.3), logo=(0.55, 0.1, 0.1), zip=True, collar=True, hood_col=(0.12, 0.14, 0.3), stripes=True,
                      pants=(0.1, 0.1, 0.14), boot=(0.7, 0.68, 0.64), headgear='cap', hat_col=(0.1, 0.12, 0.25), seed=311, gloves=False),
    "afl_oldwoman": dict(name="Afflicted (older woman)", role="afflicted", grime=True, skin=(0.82, 0.7, 0.62), hair_col=(0.6, 0.6, 0.58), brow=(0.55, 0.55, 0.52), beard=0,
                         shirt=(0.22, 0.3, 0.22), sleeve_col=(0.22, 0.3, 0.22), collar=True, hood_col=(0.5, 0.45, 0.35), pants=(0.32, 0.22, 0.2), pants_pat='plaid',
                         boot=(0.12, 0.1, 0.08), seed=313, slim=0.9, arm=0.86, leg=0.88, long_hair=True, hairline=1.75, gloves=False, foot=0.82, headw=0.93),
    "afl_puffer2": dict(name="Afflicted (navy puffer)", role="afflicted", grime=True, skin=(0.32, 0.22, 0.17), hair_col=(0.03, 0.03, 0.03), brow=(0.03, 0.03, 0.03), beard=0.2,
                        shirt=(0.1, 0.12, 0.2), sleeve_col=(0.1, 0.12, 0.2), inner=(0.75, 0.73, 0.7), zip=True, collar=True, hood_col=(0.1, 0.12, 0.2),
                        pants=(0.3, 0.34, 0.44), pants_pat='denim', boot=(0.65, 0.63, 0.6), seed=315, bulk=1.15, gloves=False),
}

def build(cid, sp):
    m = Mesh(); m.tex_size = (S, S)
    if LOW:
        _box = m.box
        m.box = lambda *a, **k: _box(*a, **{**k, 'bevel': 0})
    build_body(m, sp)
    if sp.get('gear_vest'): vest(m, sp)
    if sp.get('backpack'): backpack(m, sp)
    hg = sp.get('headgear')
    if hg not in ('helmet', 'boonie', 'beanie', 'hood_up') or sp.get('long_hair'): hair_cap(m, sp, sp.get('long_hair', False))
    {'helmet': helmet, 'boonie': boonie, 'beanie': beanie, 'cap': cap, 'hood_up': hood_up, 'conical': conical}.get(hg, lambda *a: None)(m, sp)
    if sp.get('hood'): hood(m, sp)
    if sp.get('collar'): jacket_collar(m, sp)
    img = paint_atlas(sp, sp['seed'])
    atlas = P.to_img(img)
    atlas.save(os.path.join(OUT, cid + '_atlas.png'))
    g = GLB()
    tex = (cid + '_atlas', atlas)
    mats = {'body': g.material(cid + '_body', tex=tex, rough=0.9), 'gear': g.material(cid + '_gear', tex=tex, rough=0.8)}
    mi = g.mesh(cid, m, mats, skinned=True)
    root = g.node(cid)
    jn = {}
    for name, parent, pos in BONES:
        rel = np.array(pos) - (np.array(BP[parent]) if parent else 0)
        jn[name] = g.node(name, parent=jn[parent] if parent else root, t=rel)
    joints = [jn[b[0]] for b in BONES]
    ibm = []
    for name, _, pos in BONES:
        Mx = np.eye(4); Mx[:3, 3] = -np.array(pos)
        ibm.append(Mx.T.flatten())   # column-major
    sk = g.skin(joints, ibm, root=jn['hips'])
    g.node(cid + '_mesh', parent=root, mesh=mi, skin=sk)
    g.save(os.path.join(OUT, cid + '.glb'))
    return m.tri_count()

if __name__ == '__main__':
    only = sys.argv[2:] if len(sys.argv) > 2 else list(CHARS)
    info = {}
    for cid in only:
        n = build(cid, CHARS[cid]); info[cid] = dict(name=CHARS[cid]['name'], role=CHARS[cid]['role'], tris=n)
        print(cid, n, 'tris')
    meta = os.path.join(OUT, 'characters.json')
    old = json.load(open(meta)) if os.path.exists(meta) else {}
    old.update(info); json.dump(old, open(meta, 'w'), indent=1)
