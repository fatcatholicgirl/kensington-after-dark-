"""Hero characters (KENSINGTON: AFTER DARK sheet language): higher-res bodies (~3-5k tris), 512x512 body atlas +
256x256 face texture, gear meshes (headset, thigh holster, jacket hem/collar, chest rig, shell bandolier, logo cap).
Shares the 17-bone rig with tools/build_characters.py.  Usage: python tools/build_heroes.py assets/characters [ids]"""
import sys, os, math, json
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import build_characters as B
from meshlib import Mesh, GLB, rotm
import paint as P
from PIL import Image, ImageDraw, ImageFont

OUT = sys.argv[1] if len(sys.argv) > 1 else 'assets/characters'
K = 2
A1 = dict(B.A)
A1.update(shells=(192, 240, 256, 256), logo=(224, 0, 256, 32), headset=(224, 32, 256, 48), holster=(224, 48, 256, 64))
A2 = {k: (v[0] * K, v[1] * K, v[2] * K, v[3] * K) for k, v in A1.items()}
F = dict(head=(0, 0, 256, 192), ear=(0, 192, 32, 224), nose=(32, 192, 64, 224), skin=(64, 192, 96, 224), hair=(96, 192, 160, 256), brow=(160, 192, 192, 208))

# ------------------------------------------------------------------ geometry
def head_hi(m, sp):
    """~1,200 tri head: 20 segments x 14 rings + nose, ears, brow, lips ridge, hair shell. Uses the 256 face texture."""
    m.tex_size = (256, 256)
    H = [(1.538, .028, .048, .012), (1.552, .044, .070, .034), (1.566, .054, .082, .048), (1.580, .061, .089, .058), (1.596, .067, .094, .068),
         (1.613, .071, .096, .078), (1.630, .074, .097, .087), (1.646, .076, .097, .093), (1.662, .078, .096, .097), (1.678, .079, .095, .100),
         (1.694, .080, .094, .101), (1.712, .079, .091, .102), (1.730, .077, .086, .101), (1.750, .073, .078, .097), (1.770, .066, .066, .089),
         (1.788, .055, .052, .076), (1.802, .040, .036, .057), (1.812, .020, .018, .03)]
    hw = sp.get('headw', 1.0); jaw = sp.get('jaw', 1.0)
    rings = []
    n = 20
    for y, rx, zf, zb in H:
        pts = []
        for k in range(n):
            t = 2 * math.pi * k / n
            s_, c_ = math.sin(t), math.cos(t)
            rz = zf if c_ >= 0 else zb
            ex = 2.3
            x = math.copysign(abs(s_) ** (2 / ex), s_) * rx * hw * (jaw if y < 1.62 else 1.0)
            z = math.copysign(abs(c_) ** (2 / ex), c_) * rz
            if c_ > 0.3 and 1.655 < y < 1.672 and abs(s_) < 0.45: z -= 0.006          # eye sockets set in
            if c_ > 0.5 and 1.63 < y < 1.65 and 0.35 < abs(s_) < 0.75: x *= 1.03; z += 0.002  # cheekbones
            pts.append((x, y, 0.012 + z))
        rings.append(pts[n // 2:] + pts[:n // 2])
    u0, v0, u1, v1 = F['head']
    vy = lambda y: v0 + (v1 - v0) * (B.HEAD_Y1 - y) / (B.HEAD_Y1 - B.HEAD_Y0)
    m.loft('head', rings, (u0, vy(H[0][0]), u1, vy(H[-1][0])), bones_rows=[B.BI['head']] * len(H), cap0=True, cap1=True)
    hb = B.BI['head']
    # nose (bridge, tip, wings)
    nz = 0.107
    pts = dict(top=(0, 1.674, nz - 0.006), tip=(0, 1.624, nz + 0.019), bl=(0.018, 1.612, nz - 0.003), br=(-0.018, 1.612, nz - 0.003),
               ml=(0.011, 1.650, nz + 0.004), mr=(-0.011, 1.650, nz + 0.004), col=(0, 1.607, nz + 0.012))
    nu = F['nose']; t = lambda a, b: m.uvpx(nu[0] + a, nu[1] + b)
    for tri in (('top', 'ml', 'tip'), ('top', 'tip', 'mr'), ('ml', 'bl', 'tip'), ('tip', 'br', 'mr'), ('bl', 'col', 'tip'), ('tip', 'col', 'br')):
        m.tri_out('head', *[pts[k] for k in tri], t(16, 4), t(4, 28), t(28, 28), np.array((0, 0, 1.0)), hb)
    for sx in (1, -1):
        m.box('head', (sx * 0.080, 1.652, 0.004), (0.016, 0.058, 0.032), R=rotm(0, sx * 14, 0), uv=F['ear'], bones=hb, bevel=0.006)
    # hair shell (short hair) unless covered
    if sp.get('hair', True):
        hs = [(1.705, .083, .098, .106), (1.735, .082, .093, .106), (1.765, .077, .083, .101), (1.792, .066, .064, .089), (1.812, .048, .042, .068), (1.825, .022, .02, .03)]
        rr = []
        for y, rx, zf, zb in hs:
            pts = []
            for k in range(n):
                t_ = 2 * math.pi * k / n; s_, c_ = math.sin(t_), math.cos(t_)
                rz = zf if c_ >= 0 else zb
                x = math.copysign(abs(s_) ** (2 / 2.3), s_) * rx * hw; z = math.copysign(abs(c_) ** (2 / 2.3), c_) * rz
                if y < 1.72 and c_ > 0.6: z -= 0.01   # hairline recess at the forehead
                pts.append((x, y, 0.012 + z))
            rr.append(pts)
        m.loft('head', rr, F['hair'], bones_rows=[hb] * len(rr), cap1=True)
        # back/side hair down to the nape
        back = [B.ell(0, y, 0.012, rx * hw, .02, rzb, 14, 2.3) for y, rx, rzb in ((1.712, .084, .108), (1.66, .082, .101), (1.60, .072, .084))]
        m.loft('head', [r for r in back], F['hair'], bones_rows=[hb] * 3)
    m.tex_size = (512, 512)

def headset(m, sp):
    hb = B.BI['head']; u = A2['headset']
    for sx in (1, -1):
        m.cyl('gear', (sx * 0.081, 1.655, 0.006), (sx * 0.104, 1.655, 0.006), .036, .033, seg=10, uv=u, bones=hb)
        m.box('gear', (sx * 0.093, 1.70, 0.006), (0.011, 0.04, 0.02), uv=A2['radio'], bones=hb)
    # headband arc over the top
    pts = []
    for k in range(9):
        a = math.pi * k / 8
        pts.append(np.array((math.cos(a) * 0.092, 1.715 + math.sin(a) * 0.118, 0.0)))
    for a, b in zip(pts[:-1], pts[1:]):
        m.cyl('gear', a, b, .009, seg=5, uv=A2['radio'], bones=hb, caps=False)
    # boom mic from the left cup to the mouth
    p0 = np.array((0.105, 1.645, 0.035)); p1 = np.array((0.085, 1.605, 0.095)); p2 = np.array((0.03, 1.594, 0.118))
    m.cyl('gear', p0, p1, .0045, seg=5, uv=A2['radio'], bones=hb); m.cyl('gear', p1, p2, .0045, seg=5, uv=A2['radio'], bones=hb)
    m.cyl('gear', p2, p2 + (-0.02, 0, 0.002), .009, seg=6, uv=A2['radio'], bones=hb)

def jacket_hem(m, sp, col_rect):
    k = sp.get('bulk', 1.0)
    rings = [B.ell(0, y, 0.0, rx * k, rz * k, rz * k, 16, 2.6) for y, rx, rz in ((1.08, .168, .108), (1.0, .176, .114), (0.95, .180, .118))]
    bb = [(B.BI['spine'], B.BI['hips'], .7), (B.BI['hips'], B.BI['spine'], .7), B.BI['hips']]
    m.loft('body', rings, (col_rect[0], col_rect[3] - 24, col_rect[2], col_rect[3]), bones_rows=bb)
    m.loft('body', rings[::-1], (col_rect[0], col_rect[3] - 24, col_rect[2], col_rect[3]), bones_rows=bb[::-1])

def holster(m, sp, side='R'):
    tb = B.BI['thigh_' + side]; sx = 1 if side == 'L' else -1
    hip = B.BP['thigh_' + side]
    c = np.array((hip[0] + sx * 0.085, 0.74, 0.01))
    m.box('gear', c, (0.028, 0.18, 0.085), R=rotm(0, 0, sx * 4), uv=A2['holster'], bones=tb, bevel=0.008)
    m.box('gear', c + (sx * 0.012, 0.11, 0.008), (0.022, 0.06, 0.035), R=rotm(-12, 0, 0), uv=A2['radio'], bones=tb, bevel=0.005)   # pistol grip
    for y in (0.69, 0.80):
        m.loft('gear', [B.ell(hip[0], y + d, 0.0, .088 * 1.1, .092 * 1.1, .09 * 1.1, 12, 2.2) for d in (-0.012, 0.012)], A2['strap'], bones_rows=[tb, tb])
    m.box('gear', (hip[0] + sx * 0.06, 0.88, 0.0), (0.03, 0.12, 0.03), R=rotm(0, 0, sx * -10), uv=A2['strap'], bones=tb)   # hanger strap

def chest_rig(m, sp):
    """Civilian/militia AK chest rig: front panel with 3 AK mag pouches + 2 side pouches, X harness."""
    cb = B.BI['chest']; k = sp.get('bulk', 1.0)
    m.box('gear', (0, 1.20, 0.13 * k), (0.30, 0.17, 0.04), R=rotm(-3, 0, 0), uv=A2['vest'], bones=cb, bevel=0.012)
    for i in range(3):
        m.box('gear', ((i - 1) * 0.08, 1.23, 0.165 * k), (0.07, 0.16, 0.045), uv=A2['pouch'], bones=cb, bevel=0.01)
    for sx in (1, -1):
        m.box('gear', (sx * 0.135, 1.19, 0.15 * k), (0.06, 0.09, 0.05), uv=A2['pouch'], bones=cb, bevel=0.01)
        m.box('gear', (sx * 0.095, 1.40, 0.06 * k), (0.05, 0.02, 0.2), R=rotm(30, 0, sx * -8), uv=A2['strap'], bones=cb)
        m.box('gear', (sx * 0.05, 1.30, -0.112 * k), (0.045, 0.30, 0.02), R=rotm(0, 0, sx * 28), uv=A2['strap'], bones=cb)
    m.loft('gear', [B.ell(0, y, 0.0, .172 * k, .118 * k, .108 * k, 16, 2.6) for y in (1.115, 1.145)], A2['strap'], bones_rows=[cb, cb])

def shell_bandolier(m, sp):
    """Shotgun shell loops across the vest front + side card."""
    cb = B.BI['chest']; k = sp.get('bulk', 1.0)
    for row in range(2):
        for i in range(8):
            x = -0.13 + i * 0.037; y = 1.31 - row * 0.05
            m.cyl('gear', (x, y - 0.022, 0.16 * k + 0.012), (x, y + 0.024, 0.16 * k + 0.012), 0.0105, seg=6, uv=A2['shells'], bones=cb)
    m.box('gear', (0, 1.285, 0.155 * k), (0.30, 0.11, 0.02), uv=A2['strap'], bones=cb, bevel=0.005)

def logo_cap(m, sp):
    hb = B.BI['head']; h = A2['hat']
    rings = [B.ell(0, y, 0.008, rx, rz, rz + .006, 16, 2.2) for y, rx, rz in ((1.70, .086, .101), (1.745, .085, .098), (1.785, .072, .082), (1.812, .047, .052), (1.824, .015, .015))]
    m.loft('gear', rings, (h[0], h[1], h[2], h[3] - 32), bones_rows=[hb] * 5, cap1=True)
    m.extrude('gear', [(-0.078, 0), (0.078, 0), (0.072, 0.06), (0.03, 0.088), (-0.03, 0.088), (-0.072, 0.06)], 0.008, origin=(0, 1.708, 0.092),
              R=rotm(80, 0, 0), uv=(h[0], h[3] - 32, h[2], h[3]), bones=hb)
    m.plane('gear', (0, 1.755, 0.108), 0.06, 0.03, R=rotm(-14, 0, 0), uv=A2['logo'], bones=hb)   # K&A logo patch

def beanie_hi(m, sp):
    hb = B.BI['head']; h = A2['hat']
    rings = [B.ell(0, y, 0.01, rx, rz, rz + .008, 16, 2.2) for y, rx, rz in ((1.700, .088, .102), (1.735, .089, .103), (1.775, .083, .095), (1.808, .066, .074), (1.83, .035, .04))]
    m.loft('gear', rings, h, bones_rows=[hb] * 5, cap1=True)
    m.loft('gear', [B.ell(0, 1.697, .01, .091, .105, .111, 16, 2.2), B.ell(0, 1.735, .01, .092, .106, .112, 16, 2.2)], (h[0], h[3] - 20, h[2], h[3]), bones_rows=[hb, hb])

def radio_front(m, sp):
    cb = B.BI['chest']; k = sp.get('bulk', 1.0)
    m.box('gear', (0.115, 1.34, 0.16 * k), (0.05, 0.11, 0.04), uv=A2['radio'], bones=cb, bevel=0.008)
    m.cyl('gear', (0.125, 1.395, 0.16 * k), (0.13, 1.55, 0.15 * k), .005, .004, seg=4, uv=A2['metal'], bones=cb)
    m.box('gear', (-0.09, 1.42, 0.13 * k), (0.025, 0.05, 0.02), uv=A2['radio'], bones=cb)   # PTT on right strap

# ------------------------------------------------------------------ textures
def blocky_camo(img, r, cols, seed, block=4):
    reg = P.region(img, r); h, w = reg.shape[:2]
    R = P.rng(seed)
    n = [P.value_noise(w // block + 1, h // block + 1, 2, seed + i) for i in range(len(cols))]
    for y in range(0, h, block):
        for x in range(0, w, block):
            best = int(np.argmax([nn[y // block, x // block] * (1.0 + 0.15 * i) for i, nn in enumerate(n)]))
            if n[best][y // block, x // block] > 0.5:
                reg[y:y + block, x:x + block] = cols[best]
    P.noise(img, r, 0.02, seed + 9)

def paint_body(sp):
    S = 512; img = P.canvas(S, S, (0.2, 0.2, 0.2)); seed = sp['seed']
    def fab(key, base, pat=None, shade=True):
        r = A2[key]; P.fill(img, r, base)
        if pat == 'blocky': blocky_camo(img, r, sp['camo'], seed + hash(key) % 97, 3)
        elif pat == 'blobs': P.blobs(img, r, sp['camo'], 130, 5, seed + hash(key) % 97, aspect=1.8)
        P.noise(img, r, 0.012 if key in ('shirt', 'sleeve', 'hood') else 0.025, seed + 1); P.noise(img, r, 0.025, seed + 2, cell=10, octaves=2); P.weave(img, r, 0.015)
        if shade: P.hgrad_center(img, r, 1.05, 0.78)
    jc = np.array(sp['jacket'], np.float32)
    fab('shirt', jc); fab('sleeve', np.array(sp.get('sleeve', jc))); fab('hood', np.array(sp.get('collar', jc)))
    sh = A2['shirt']; sl = A2['sleeve']
    if sp.get('zip'):
        P.vline(img, sh[0] + 64, sh[1], sh[3], (0.04, 0.04, 0.04)); P.vline(img, sh[0] + 65, sh[1], sh[3], jc * 1.3)
        for xo in (40, 88): P.rect(img, sh[0] + xo, sh[1] + 24, sh[0] + xo + 1, sh[1] + 56, (0.05, 0.05, 0.05))   # chest pocket zips
    for yo in (20, 60, 100): P.hline(img, sh[0], sh[2], sh[1] + yo, jc * 0.7)   # panel seams
    P.vgrad(img, A2['shirt'], 0.8, 1.05)
    if sp.get('stripes'):   # hoodie sleeve stripes (outer arm)
        for xo in (52, 60): P.rect(img, sl[0] + xo, sl[1], sl[0] + xo + 4, sl[3], sp['stripes'])
        if sp.get('hoodie_pocket'):
            P.rect(img, sh[0] + 92, sh[1] + 70, sh[0] + 164, sh[1] + 96, jc * 0.78); P.hline(img, sh[0] + 92, sh[0] + 164, sh[1] + 70, jc * 0.5)
    P.hline(img, sl[0], sl[2], sl[1] + 60, jc * 0.7); P.rect(img, sl[0], sl[3] - 10, sl[2], sl[3], jc * 0.75)   # elbow seam, cuff
    if sp.get('flag'):
        P.rect(img, sl[0] + 88, sl[1] + 14, sl[0] + 108, sl[1] + 26, (0.3, 0.3, 0.27))
        for y in range(sl[1] + 15, sl[1] + 26, 2): P.hline(img, sl[0] + 96, sl[0] + 107, y, (0.18, 0.18, 0.16))
    P.vgrad(img, A2['sleeve'], 1.05, 0.82)
    # pants
    pc = np.array(sp['pants'], np.float32)
    fab('pants', pc, sp.get('pants_pat'))
    pa = A2['pants']
    for xo in (16, 80):
        P.rect(img, pa[0] + xo, pa[1] + 28, pa[0] + xo + 32, pa[1] + 60, pc * 0.9)
        P.hline(img, pa[0] + xo, pa[0] + xo + 32, pa[1] + 28, pc * 0.55); P.hline(img, pa[0] + xo, pa[0] + xo + 32, pa[1] + 36, pc * 0.65)
        P.vline(img, pa[0] + xo, pa[1] + 28, pa[1] + 60, pc * 0.65); P.vline(img, pa[0] + xo + 32, pa[1] + 28, pa[1] + 60, pc * 0.65)
    for x in (pa[0] + 32, pa[0] + 96): P.vline(img, x, pa[1], pa[3], pc * 0.65)
    P.hline(img, pa[0], pa[2], pa[1] + 90, pc * 0.7)   # knee seam
    P.vgrad(img, A2['pants'], 0.72, 1.0)
    # vest/rig
    vc = np.array(sp.get('vest', (0.29, 0.31, 0.21)), np.float32)
    fab('vest', vc); P.molle(img, A2['vest'], vc * 0.5, spacing=8, band=3); P.edge_wear(img, A2['vest'], 0.15, width=2)
    fab('pouch', vc, shade=False)
    po = A2['pouch']
    P.rect(img, po[0], po[1], po[2], po[1] + 16, vc * 0.82); P.hline(img, po[0], po[2], po[1] + 16, vc * 0.45)
    P.rect(img, po[0] + 26, po[1] + 10, po[0] + 38, po[1] + 20, (0.07, 0.07, 0.07))
    P.molle(img, (po[0], po[1] + 24, po[2], po[3]), vc * 0.55, spacing=10, band=3)
    st = A2['strap']; P.fill(img, st, vc * 0.8); P.noise(img, st, 0.03, seed + 3)
    P.hline(img, st[0], st[2], st[1] + 2, vc * 0.45); P.hline(img, st[0], st[2], st[3] - 3, vc * 0.45)
    # boots/gloves/pads
    bc = np.array(sp.get('boot', (0.07, 0.07, 0.07)), np.float32)
    bo = A2['boot']; P.fill(img, bo, bc); P.noise(img, bo, 0.03, seed + 4, cell=2)
    for y in range(bo[1] + 4, bo[1] + 24, 5): P.hline(img, bo[0] + 24, bo[0] + 40, y, bc * 0.45 + 0.03)
    P.hline(img, bo[0], bo[2], bo[3] - 6, bc * 0.55)
    P.fill(img, A2['sole'], (0.05, 0.05, 0.05))
    gc = np.array(sp.get('glove') or (0.06, 0.06, 0.06), np.float32)
    gl = A2['glove']; P.fill(img, gl, gc); P.noise(img, gl, 0.03, seed + 5, cell=2)
    for x in range(gl[0] + 8, gl[2], 14): P.vline(img, x, gl[1] + 24, gl[3], gc * 0.5)
    P.rect(img, gl[0], gl[1], gl[2], gl[1] + 12, gc * 1.6 + 0.02)
    kn = A2['knee']; P.fill(img, kn, (0.07, 0.07, 0.07)); P.rect(img, kn[0] + 12, kn[1] + 12, kn[2] - 12, kn[3] - 12, (0.11, 0.11, 0.11)); P.noise(img, kn, 0.02, seed + 6)
    # hats
    hc = np.array(sp.get('hat_col', (0.08, 0.08, 0.08)), np.float32)
    fab('hat', hc, shade=False)
    if sp.get('knit'):
        reg = P.region(img, A2['hat'])
        for x in range(0, reg.shape[1], 3): reg[:, x] *= 0.8
    pk = A2['pack']; P.fill(img, pk, vc * 0.9); P.noise(img, pk, 0.03, seed + 13); P.molle(img, pk, vc * 0.5, spacing=10, band=3)
    P.fill(img, A2['helmet'], vc); P.noise(img, A2['helmet'], 0.03, seed + 14)
    sk_ = np.array(sp['skin'], np.float32) * 0.9
    P.fill(img, A2['skin'], sk_); P.noise(img, A2['skin'], 0.02, seed + 15)
    # misc
    P.fill(img, A2['metal'], (0.09, 0.09, 0.09)); P.noise(img, A2['metal'], 0.03, seed + 7)
    be = A2['belt']; P.fill(img, be, sp.get('belt', (0.30, 0.26, 0.18))); P.noise(img, be, 0.03, seed + 8)
    P.rect(img, be[0] + 56, be[1] + 4, be[0] + 72, be[3] - 4, (0.15, 0.15, 0.15))
    ra = A2['radio']; P.fill(img, ra, (0.07, 0.07, 0.07)); P.rect(img, ra[0] + 8, ra[1] + 8, ra[2] - 8, ra[1] + 22, (0.16, 0.16, 0.16)); P.noise(img, ra, 0.02, seed + 9)
    hs = A2['headset']; P.fill(img, hs, sp.get('headset_col', (0.12, 0.13, 0.11))); P.noise(img, hs, 0.03, seed + 10)
    ho = A2['holster']; P.fill(img, ho, (0.06, 0.06, 0.06)); P.molle(img, ho, (0.03, 0.03, 0.03), spacing=8, band=2)
    sh_ = A2['shells']; P.fill(img, sh_, (0.55, 0.08, 0.06)); P.rect(img, sh_[0], sh_[3] - 10, sh_[2], sh_[3], (0.72, 0.55, 0.25)); P.noise(img, sh_, 0.03, seed + 11)
    lg = A2['logo']
    if sp.get('logo'):
        im = Image.new('RGB', ((lg[2] - lg[0]) * 4, (lg[3] - lg[1]) * 4), tuple(int(c * 255) for c in hc))
        d = ImageDraw.Draw(im); f = ImageFont.truetype('/usr/share/fonts/truetype/sand-box/google/Archivo Black/ArchivoBlack-Regular.ttf', 92)
        bb = d.textbbox((0, 0), sp['logo'], font=f)
        d.text(((im.width - bb[2] + bb[0]) / 2 - bb[0], (im.height - bb[3] + bb[1]) / 2 - bb[1]), sp['logo'], font=f, fill=(225, 220, 205))
        img[lg[1]:lg[3], lg[0]:lg[2]] = np.asarray(im.resize((lg[2] - lg[0], lg[3] - lg[1]), Image.BOX)).astype(np.float32) / 255
    # grime overall (subtle)
    n = P.value_noise(S, S, 24, seed + 12, 2); img *= (1 - 0.12 * n)[..., None]
    return img

def paint_face(sp):
    S = 256; skin = np.array(sp['skin'], np.float32) * 0.88; img = P.canvas(S, S, tuple(skin)); seed = sp['seed']; R = P.rng(seed)
    u0, v0, u1, v1 = F['head']; W = u1 - u0; H = v1 - v0
    yv = lambda y: int(v0 + (B.HEAD_Y1 - y) / (B.HEAD_Y1 - B.HEAD_Y0) * H)
    ux = lambda x: int(u0 + W / 2 + x / 0.08 * (W / 4))
    P.noise(img, F['head'], 0.018, seed, cell=2, octaves=2); P.noise(img, F['head'], 0.012, seed + 1)
    reg = P.region(img, F['head'])
    xs = np.abs(np.linspace(-1, 1, W))[None, :, None]
    reg *= 1.0 - 0.26 * np.clip((xs - 0.32) / 0.68, 0, 1)
    ys = np.linspace(0, 1, H)[:, None, None]
    reg *= 1.0 - 0.3 * np.clip((ys - 0.84) / 0.16, 0, 1)
    # cheek warmth / modelling
    for sx in (-1, 1):
        P.rect(img, ux(sx * 0.05) - 6, yv(1.645), ux(sx * 0.05) + 6, yv(1.615), skin * np.array((1.03, 0.97, 0.95)), 0.6)
        P.rect(img, ux(sx * 0.062) - 3, yv(1.625), ux(sx * 0.062) + 3, yv(1.57), skin * 0.88, 0.7)   # jaw shadow
    # eyes
    ew = sp.get('eye_w', 1.0); eh = sp.get('eye_h', 1.0)
    for sx in (-1, 1):
        cx = ux(sx * 0.031); cy = yv(1.662)
        P.rect(img, cx - 12, cy - 7, cx + 12, cy + 7, skin * 0.8, 0.8)                      # socket
        hw_, hh_ = int(9 * ew), max(2, int(round(3.6 * eh)))
        P.rect(img, cx - hw_, cy - hh_, cx + hw_, cy + hh_, (0.85, 0.82, 0.78))           # sclera
        P.rect(img, cx - 3, cy - hh_, cx + 3, cy + hh_, sp.get('eye', (0.25, 0.17, 0.10)))  # iris
        P.rect(img, cx - 1, cy - 1, cx + 1, cy + 1, (0.03, 0.03, 0.03))                  # pupil
        P.rect(img, cx - hw_ - 1, cy - hh_ - 2, cx + hw_ + 1, cy - hh_, skin * 0.35)       # upper lid line
        P.rect(img, cx - hw_, cy + hh_, cx + hw_, cy + hh_ + 1, skin * 0.7)                # lower lid
        P.rect(img, cx + (2 if sx < 0 else -3), cy - 1, cx + (3 if sx < 0 else -2), cy, (0.95, 0.95, 0.95))   # catch-light
        by = yv(1.690)
        P.rect(img, cx - 11, by - 2, cx + 11, by + 3, sp['brow'])
        P.rect(img, cx + (-11 if sx > 0 else 6), by - 3, cx + (-6 if sx > 0 else 11), by - 1, sp['brow'], 0.7)
    # nose shading and nostrils
    P.rect(img, ux(-0.004), yv(1.675), ux(0.006), yv(1.625), skin * 1.04, 0.6)
    P.rect(img, ux(-0.016), yv(1.62), ux(-0.006), yv(1.612), skin * 0.45); P.rect(img, ux(0.007), yv(1.62), ux(0.017), yv(1.612), skin * 0.45)
    # mouth
    my = yv(1.592)
    P.rect(img, ux(-0.024), my - 1, ux(0.025), my + 1, skin * 0.42)
    P.rect(img, ux(-0.02), my - 4, ux(0.021), my - 1, skin * np.array((0.92, 0.75, 0.72)))
    P.rect(img, ux(-0.018), my + 1, ux(0.019), my + 5, skin * np.array((0.95, 0.78, 0.75)))
    P.rect(img, ux(-0.012), my + 6, ux(0.013), my + 8, skin * 0.85)   # chin crease
    # stubble / beard
    hc = np.array(sp['hair_col'], np.float32)
    st = sp.get('stubble', 0.0); bd = sp.get('beard', 0.0)
    for y in range(yv(1.622 if bd > 0.3 else 1.616), yv(1.545)):
        for x in range(u0 + 20, u1 - 20):
            xr = (x - u0 - W / 2) / (W / 2)
            if abs(xr) > (0.62 if bd > 0.3 else 0.5) and y < yv(1.6): continue
            if abs(xr) > 0.66: continue
            if y < yv(1.612) and abs(xr) < 0.6:
                if not (abs(xr) < 0.32 and y > yv(1.623)): continue    # moustache band only
            if my - 4 <= y <= my + 5 and abs(xr) < 0.28: continue          # keep lips clear
            p = st * 0.55 + bd
            if bd > 0.3 and R.random() < 0.85: img[y, x] = img[y, x] * 0.2 + hc * 0.8
            elif R.random() < p: img[y, x] = img[y, x] * 0.72 + hc * 0.28
            elif st > 0: img[y, x] = img[y, x] * (1 - 0.1 * st)
    if sp.get('scar'):
        x0, y0 = ux(-0.045), yv(1.68)
        for k in range(26):
            P.rect(img, x0 + k // 3 - 1, y0 + k, x0 + k // 3 + 2, y0 + k + 1, skin * np.array((0.78, 0.55, 0.52)))
            P.rect(img, x0 + k // 3, y0 + k, x0 + k // 3 + 1, y0 + k + 1, skin * np.array((1.2, 1.0, 0.95)))
    # hair line on the head texture (behind the shell, avoids skin gaps)
    for y in range(v0, yv(sp.get('hairline', 1.732))):
        img[y, u0:u1] = hc
    for y in range(yv(sp.get('hairline', 1.732)), yv(1.62)):
        for x in range(u0, u1):
            xr = abs((x - u0 - W / 2) / (W / 2))
            if xr > (0.44 if y < yv(1.66) else 0.58): img[y, x] = hc
    for sx in (-1, 1):   # sideburns
        P.rect(img, ux(sx * 0.072) - 3, yv(1.70), ux(sx * 0.072) + 3, yv(1.655), hc)
    P.noise(img, (u0, v0, u1, yv(1.73)), 0.03, seed + 4)
    # ear / nose / skin / brow / hair tiles
    P.fill(img, F['ear'], skin * 0.86); P.rect(img, F['ear'][0] + 8, F['ear'][1] + 8, F['ear'][2] - 8, F['ear'][3] - 8, skin * 0.62)
    P.fill(img, F['nose'], skin * 0.97); P.vgrad(img, F['nose'], 1.02, 0.9)
    P.fill(img, F['skin'], skin * 0.92); P.fill(img, F['brow'], skin * 0.85); P.rect(img, F['brow'][0], F['brow'][1] + 4, F['brow'][2], F['brow'][1] + 9, sp['brow'], 0.5)
    hr = F['hair']; P.fill(img, hr, hc); P.noise(img, hr, 0.05, seed + 5)
    for x in range(hr[0], hr[2], 2): P.vline(img, x, hr[1], hr[3], hc * 0.7, 0.4)
    P.vgrad(img, hr, 1.15, 0.85)
    return img

# ------------------------------------------------------------------ hero specs
HEROES = {
    "hero_reid": dict(name="A. Reid", role="protagonist / team lead", sheet="KENSINGTON: AFTER DARK - protagonist",
        skin=(0.66, 0.50, 0.40), hair_col=(0.07, 0.06, 0.05), brow=(0.07, 0.06, 0.05), stubble=0.8, beard=0.0, eye=(0.28, 0.2, 0.12),
        jacket=(0.13, 0.135, 0.14), zip=True, flag=True, pants=(0.44, 0.42, 0.36), pants_pat='blocky',
        camo=[(0.33, 0.33, 0.30), (0.52, 0.49, 0.41), (0.38, 0.37, 0.31), (0.27, 0.28, 0.26)],
        vest=(0.27, 0.29, 0.19), boot=(0.06, 0.06, 0.06), glove=(0.05, 0.05, 0.05), seed=201,
        gear=['vest', 'radio_front', 'headset', 'holster', 'kneepads', 'jacket_hem', 'collar'], bulk=1.03, weapon='m4a1_sd', target_tris=4400),
    "hero_choi": dict(name="Choi", role="recon specialist", sheet="TEAMMATE: CHOI - recon",
        skin=(0.72, 0.57, 0.43), hair_col=(0.03, 0.03, 0.035), brow=(0.04, 0.04, 0.04), stubble=0.15, eye=(0.12, 0.08, 0.06), eye_h=0.7,
        jacket=(0.07, 0.07, 0.075), zip=True, pants=(0.42, 0.41, 0.37), pants_pat='blocky',
        camo=[(0.33, 0.33, 0.31), (0.50, 0.48, 0.42), (0.37, 0.36, 0.32)], vest=(0.28, 0.30, 0.20), boot=(0.07, 0.07, 0.07),
        seed=211, gear=['vest', 'headset', 'kneepads', 'jacket_hem', 'collar', 'holster'], bulk=0.98, slim=0.96, headw=0.97, jaw=0.95,
        weapon='m4a1_sd', target_tris=3800, hairline=1.74),
    "hero_miller": dict(name="Miller", role="assault / support", sheet="MILLER - assault/support",
        skin=(0.74, 0.56, 0.45), hair_col=(0.24, 0.15, 0.08), brow=(0.2, 0.13, 0.07), stubble=0.3, beard=0.55, eye=(0.2, 0.3, 0.35),
        jacket=(0.20, 0.21, 0.19), pants=(0.18, 0.19, 0.17), pants_pat='blobs', camo=[(0.12, 0.13, 0.12), (0.25, 0.25, 0.21), (0.15, 0.17, 0.13)],
        vest=(0.25, 0.26, 0.18), boot=(0.07, 0.06, 0.05), hat_col=(0.10, 0.10, 0.10), knit=True, seed=221,
        gear=['vest', 'shells', 'radio_front', 'kneepads', 'beanie', 'jacket_hem', 'backpack'], bulk=1.15, arm=1.1, leg=1.08, headw=1.05, jaw=1.08,
        hair=False, weapon='shotgun_870', target_tris=5000),
    "hero_ka_guard": dict(name="K&A Depot Guard", role="enemy - depot militia", sheet="K&A DEPOT GUARD - hostile",
        skin=(0.70, 0.52, 0.40), hair_col=(0.06, 0.05, 0.04), brow=(0.06, 0.05, 0.04), stubble=0.6, scar=True, eye=(0.2, 0.14, 0.09),
        jacket=(0.11, 0.11, 0.12), stripes=(0.75, 0.75, 0.72), hoodie_pocket=True, collar=(0.11, 0.11, 0.12),
        pants=(0.30, 0.31, 0.22), pants_pat='blobs', camo=[(0.20, 0.22, 0.15), (0.36, 0.34, 0.24), (0.15, 0.15, 0.12)],
        vest=(0.27, 0.29, 0.19), boot=(0.27, 0.18, 0.10), hat_col=(0.06, 0.06, 0.065), logo='K&A', seed=231, glove=None,
        gear=['chest_rig', 'hood', 'logo_cap'], bulk=1.05, hair=False, weapon='ak47', target_tris=4000, gloves=False),
}

def build(hid, sp):
    B.NSCALE = 1.3
    B.A.clear(); B.A.update(A2)
    m = Mesh(); m.tex_size = (512, 512)
    sp = dict(sp); sp.setdefault('cargo', True); sp.setdefault('gloves', sp.get('glove', 1) is not None); sp.setdefault('cuffs', sp['gloves'])
    sp['kneepads'] = 'kneepads' in sp['gear']
    orig_head = B.build_head
    B.build_head = head_hi
    try:
        B.build_body(m, sp)
    finally:
        B.build_head = orig_head
    g_ = sp['gear']
    if 'vest' in g_: B.vest(m, sp)
    if 'chest_rig' in g_: chest_rig(m, sp)
    if 'shells' in g_: shell_bandolier(m, sp)
    if 'radio_front' in g_: radio_front(m, sp)
    if 'headset' in g_: headset(m, sp)
    if 'holster' in g_: holster(m, sp)
    if 'jacket_hem' in g_: jacket_hem(m, sp, A2['shirt'])
    if 'collar' in g_: B.jacket_collar(m, sp)
    if 'hood' in g_: B.hood(m, sp)
    if 'logo_cap' in g_: logo_cap(m, sp)
    if 'beanie' in g_: beanie_hi(m, sp)
    if 'backpack' in g_: B.backpack(m, sp)
    body = P.to_img(paint_body(sp)); face = P.to_img(paint_face(sp))
    body.save(os.path.join(OUT, hid + '_body.png')); face.save(os.path.join(OUT, hid + '_face.png'))
    g = GLB()
    mats = {'body': g.material(hid + '_body', tex=(hid + '_body', body), rough=0.9), 'gear': g.material(hid + '_gear', tex=(hid + '_body', body), rough=0.8),
            'head': g.material(hid + '_head', tex=(hid + '_face', face), rough=0.75)}
    mi = g.mesh(hid, m, mats, skinned=True)
    root = g.node(hid)
    jn = {}
    for name, parent, pos in B.BONES:
        rel = np.array(pos) - (np.array(B.BP[parent]) if parent else 0)
        jn[name] = g.node(name, parent=jn[parent] if parent else root, t=rel)
    ibm = []
    for name, _, pos in B.BONES:
        Mx = np.eye(4); Mx[:3, 3] = -np.array(pos); ibm.append(Mx.T.flatten())
    sk = g.skin([jn[b[0]] for b in B.BONES], ibm, root=jn['hips'])
    g.node(hid + '_mesh', parent=root, mesh=mi, skin=sk)
    g.save(os.path.join(OUT, hid + '.glb'))
    B.A.clear(); B.A.update(A1)
    counts = {k: len(p['idx']) // 3 for k, p in m.prims.items()}
    return m.tri_count(), counts

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[2:] if len(sys.argv) > 2 else list(HEROES)
    meta_p = os.path.join(OUT, 'characters.json')
    meta = json.load(open(meta_p)) if os.path.exists(meta_p) else {}
    for hid in only:
        n, counts = build(hid, HEROES[hid])
        meta[hid] = dict(name=HEROES[hid]['name'], role=HEROES[hid]['role'], tris=n, tris_by_material=counts, weapon=HEROES[hid]['weapon'],
                         target_tris=HEROES[hid]['target_tris'], textures='512 body + 256 face')
        print(hid, n, counts)
    json.dump(meta, open(meta_p, 'w'), indent=1)
