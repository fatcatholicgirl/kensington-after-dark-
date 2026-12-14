"""t110u textures phase 1: numpy/PIL painter for the rowhouse + storefront facade atlas (cell = 4.8 m wide x H tall, y up, meters).
Cells are painted at 2x and box-downsampled. Channels: rgb (albedo), em (emission, painted at the same res, saved half-res), mk (brick-detail mask -> atlas alpha)."""
import numpy as np, math, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

CW, CH, SS = 160, 320, 2
GF = '/usr/share/fonts/truetype/sand-box/google/'
FONTS = {
    'anton': GF + 'Anton/Anton-Regular.ttf', 'bebas': GF + 'Bebas Neue/BebasNeue-Regular.ttf', 'slab': GF + 'Alfa Slab One/AlfaSlabOne-Regular.ttf',
    'archivo': GF + 'Archivo Black/ArchivoBlack-Regular.ttf', 'lobster': GF + 'Lobster/Lobster-Regular.ttf', 'pacifico': GF + 'Pacifico/Pacifico-Regular.ttf',
    'righteous': GF + 'Righteous/Righteous-Regular.ttf', 'racing': GF + 'Racing Sans One/RacingSansOne-Regular.ttf', 'bungee': GF + 'Bungee/Bungee-Regular.ttf',
    'russo': GF + 'Russo One/RussoOne-Regular.ttf', 'fjalla': GF + 'Fjalla One/FjallaOne-Regular.ttf', 'passion': GF + 'Passion One/PassionOne-Black.ttf',
    'chango': GF + 'Chango/Chango-Regular.ttf', 'yellowtail': GF + 'Yellowtail/Yellowtail-Regular.ttf', 'staat': GF + 'Staatliches/Staatliches-Regular.ttf',
    'marker': GF + 'Permanent Marker/PermanentMarker-Regular.ttf', 'special': GF + 'Special Elite/SpecialElite-Regular.ttf', 'monoton': GF + 'Monoton/Monoton-Regular.ttf',
    'dejavu': '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 'lib': '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf',
    'libserif': '/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf', 'big': '/usr/share/fonts/truetype/sand-box/custom/Big Shoulders Display/BigShouldersDisplay[wght].ttf',
}
_fc = {}
def font(name, size):
    k = (name, size)
    if k not in _fc: _fc[k] = ImageFont.truetype(FONTS[name], size)
    return _fc[k]

def C(t): return np.array(t, np.float32) / 255.0
def mix(a, b, t): return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
def shade(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)

def _box1d(a, r, axis):
    if r < 1: return a
    n = a.shape[axis]; pad = [(0, 0)] * a.ndim; pad[axis] = (r + 1, r)
    c = np.cumsum(np.pad(a, pad, mode='edge'), axis=axis, dtype=np.float64)
    sl_hi = [slice(None)] * a.ndim; sl_lo = [slice(None)] * a.ndim
    sl_hi[axis] = slice(2 * r + 1, 2 * r + 1 + n); sl_lo[axis] = slice(0, n)
    return ((c[tuple(sl_hi)] - c[tuple(sl_lo)]) / (2 * r + 1)).astype(np.float32)
def _blur(a, sigma):
    r = max(1, int(round(sigma * 0.9)))
    for _ in range(3):
        a = _box1d(_box1d(a, r, 0), r, 1)
    return a
def fbm(rng, h, w, base=8.0, octs=4, gain=0.5):
    """smooth value noise in 0..1 (bicubic upsampled random grids)"""
    out = np.zeros((h, w), np.float32); amp = 1.0; tot = 0.0; sc = base
    for o in range(octs):
        gh, gw = max(2, int(h / sc) + 2), max(2, int(w / sc) + 2)
        g = rng.rand(gh, gw).astype(np.float32)
        im = Image.fromarray(g, 'F').resize((int(gw * sc), int(gh * sc)), Image.BICUBIC)
        out += np.asarray(im, np.float32)[:h, :w] * amp; tot += amp; amp *= gain; sc = max(1.5, sc / 2)
    out /= tot
    return (out - out.min()) / max(1e-6, out.max() - out.min())

class Cell:
    def __init__(s, idx, Hm, Wm=4.8):
        s.idx, s.Hm, s.Wm = idx, Hm, Wm
        s.W, s.H = CW * SS, CH * SS
        s.rgb = np.zeros((s.H, s.W, 3), np.float32); s.em = np.zeros((s.H, s.W, 3), np.float32); s.mk = np.zeros((s.H, s.W), np.float32)
        s.rng = np.random.RandomState(4000 + idx * 31); s.R = random.Random(idx * 7919 + 17)
        s.ppm = s.W / Wm
    # ---- geometry
    def X(s, m): return int(round(m / s.Wm * s.W))
    def Y(s, m): return int(round((s.Hm - m) / s.Hm * s.H))
    def sl(s, x0, y0, x1, y1):
        ix0, ix1 = sorted((s.X(x0), s.X(x1))); iy0, iy1 = sorted((s.Y(y1), s.Y(y0)))
        return slice(max(0, iy0), min(s.H, iy1)), slice(max(0, ix0), min(s.W, ix1))
    def shape(s, x0, y0, x1, y1):
        sy, sx = s.sl(x0, y0, x1, y1); return (max(0, sy.stop - sy.start), max(0, sx.stop - sx.start))
    # ---- primitives
    def fill(s, x0, y0, x1, y1, col, a=1.0, em=None, ema=1.0, mk=None):
        sy, sx = s.sl(x0, y0, x1, y1)
        h, w = sy.stop - sy.start, sx.stop - sx.start
        if h <= 0 or w <= 0: return
        c = col if isinstance(col, np.ndarray) and col.ndim == 3 else C(col)
        if isinstance(a, np.ndarray) and a.ndim == 2: a = a[..., None]
        s.rgb[sy, sx] = s.rgb[sy, sx] * (1 - a) + c * a
        if em is None: s.em[sy, sx] = s.em[sy, sx] * (1 - a)
        else:
            e = em if isinstance(em, np.ndarray) and em.ndim == 3 else C(em)
            s.em[sy, sx] = s.em[sy, sx] * (1 - a * ema) + e * a * ema
        a2 = a[..., 0] if isinstance(a, np.ndarray) else a
        s.mk[sy, sx] = s.mk[sy, sx] * (1 - a2) + (0.0 if mk is None else mk) * a2
    def vgrad(s, x0, y0, x1, y1, top, bot):
        h, w = s.shape(x0, y0, x1, y1)
        t = np.linspace(0, 1, max(1, h), dtype=np.float32)[:, None, None]
        return np.broadcast_to(C(top) * (1 - t) + C(bot) * t, (h, w, 3)).copy()
    def hgrad(s, x0, y0, x1, y1, l, r):
        h, w = s.shape(x0, y0, x1, y1)
        t = np.linspace(0, 1, max(1, w), dtype=np.float32)[None, :, None]
        return np.broadcast_to(C(l) * (1 - t) + C(r) * t, (h, w, 3)).copy()
    def noise_mod(s, x0, y0, x1, y1, amp=0.06, base=6.0, octs=3):
        sy, sx = s.sl(x0, y0, x1, y1)
        h, w = sy.stop - sy.start, sx.stop - sx.start
        if h < 2 or w < 2: return
        n = fbm(s.rng, h, w, base * SS / 2, octs)
        s.rgb[sy, sx] *= (1.0 + (n[..., None] - 0.5) * 2 * amp)
    def bevel(s, x0, y0, x1, y1, lt=0.16, dk=0.22, t=0.035):
        """lit top/left edge, shaded bottom/right edge (baked relief)"""
        s.mul(x0, y1 - t, x1, y1, 1 + lt); s.mul(x0, y0 + t, x0 + t, y1 - t, 1 + lt * 0.7)
        s.mul(x0, y0, x1, y0 + t, 1 - dk); s.mul(x1 - t, y0 + t, x1, y1 - t, 1 - dk * 0.7)
    def mul(s, x0, y0, x1, y1, k):
        sy, sx = s.sl(x0, y0, x1, y1)
        if sy.stop > sy.start and sx.stop > sx.start: s.rgb[sy, sx] *= k
    def shadow(s, x0, y0, x1, y1, k=0.6, soft=0.06):
        """soft dark band (inner shadow / AO)"""
        sy, sx = s.sl(x0, y0, x1, y1)
        h, w = sy.stop - sy.start, sx.stop - sx.start
        if h < 1 or w < 1: return
        f = np.ones((h, w), np.float32) * k
        s.rgb[sy, sx] *= f[..., None]
    def gshadow(s, x0, y0, x1, y1, k_top=0.55, k_bot=1.0):
        sy, sx = s.sl(x0, y0, x1, y1)
        h, w = sy.stop - sy.start, sx.stop - sx.start
        if h < 1 or w < 1: return
        t = np.linspace(k_top, k_bot, h, dtype=np.float32)[:, None, None]
        s.rgb[sy, sx] *= t
    def layer(s, fn, em=None, ema=1.0, glow=0.0, clear_mk=True):
        """fn(draw, X, Y) draws RGBA on a full-cell overlay (X, Y: meters -> px); composite onto rgb; em color -> emission (+ blurred glow)"""
        im = Image.new('RGBA', (s.W, s.H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
        fn(d, s.X, s.Y)
        arr = np.asarray(im, np.float32) / 255.0
        a = arr[..., 3:4]
        s.rgb = s.rgb * (1 - a) + arr[..., :3] * a
        if clear_mk: s.mk *= (1 - a[..., 0])
        if em is not None:
            e = a * C(em) * ema
            s.em = s.em * (1 - a) + e
            if glow > 0:
                g = np.stack([_blur(e[..., i], glow * SS) for i in range(3)], -1)
                s.em += g * 0.8
        else: s.em *= (1 - a)
    def text(s, txt, x0, y0, x1, y1, fnt, fg, em=None, ema=0.9, stroke=0, stroke_col=None, shear=0.0, a=1.0, pad=0.0, glow=0.0, maxfs=200, rotate=0.0):
        W = s.X(x1) - s.X(x0); H = s.Y(y0) - s.Y(y1)
        if W < 4 or H < 4: return
        fs = min(maxfs * SS, H)
        while fs > 4:
            f = font(fnt, int(fs)); bb = f.getbbox(txt, stroke_width=stroke)
            if bb[2] - bb[0] <= W * (1 - pad) and bb[3] - bb[1] <= H * (1 - pad): break
            fs -= 1
        f = font(fnt, int(fs)); bb = f.getbbox(txt, stroke_width=stroke)
        m = Image.new('L', (W, H), 0); d = ImageDraw.Draw(m)
        tx = (W - (bb[2] - bb[0])) // 2 - bb[0]; ty = (H - (bb[3] - bb[1])) // 2 - bb[1]
        sm = None
        if stroke and stroke_col is not None:
            sm = Image.new('L', (W, H), 0); ImageDraw.Draw(sm).text((tx, ty), txt, font=f, fill=255, stroke_width=stroke)
        d.text((tx, ty), txt, font=f, fill=255)
        if shear: m = m.transform((W, H), Image.AFFINE, (1, shear, -shear * H / 2, 0, 1, 0), Image.BICUBIC)
        if rotate: m = m.rotate(rotate, resample=Image.BICUBIC)
        sy, sx = s.sl(x0, y0, x1, y1)
        h, w = sy.stop - sy.start, sx.stop - sx.start
        am = (np.asarray(m, np.float32)[:h, :w] / 255.0)[..., None] * a
        if sm is not None:
            sa = (np.asarray(sm, np.float32)[:h, :w] / 255.0)[..., None] * a
            s.rgb[sy, sx] = s.rgb[sy, sx] * (1 - sa) + C(stroke_col) * sa; s.em[sy, sx] *= (1 - sa)
        s.rgb[sy, sx] = s.rgb[sy, sx] * (1 - am) + C(fg) * am
        s.mk[sy, sx] *= (1 - am[..., 0])
        if em is not None:
            e = am * C(em) * ema
            s.em[sy, sx] = s.em[sy, sx] * (1 - am) + e
            if glow > 0:
                g = np.stack([_blur(e[..., i], glow * SS) for i in range(3)], -1); s.em[sy, sx] += g * 0.7
        else: s.em[sy, sx] *= (1 - am)
    # ---- wall materials (whole cell or a band)
    def brick(s, base, y0=0.0, y1=None, var=0.07, x0=0.0, x1=None, mask=1.0, burnt=0.04):
        y1 = s.Hm if y1 is None else y1; x1 = s.Wm if x1 is None else x1
        sy, sx = s.sl(x0, y0, x1, y1); h, w = sy.stop - sy.start, sx.stop - sx.start
        if h < 2 or w < 2: return
        bw, bh = 0.21 * s.ppm, 0.075 * s.ppm
        yy = (np.arange(sy.start, sy.stop)[:, None] / bh).astype(np.int32)
        xx = ((np.arange(sx.start, sx.stop)[None, :] / bw) + 0.5 * (yy % 2)).astype(np.int32)
        r = s.rng.rand(int(s.H / bh) + 3, int(s.W / bw) + 4).astype(np.float32)
        v = r[yy % r.shape[0], xx % r.shape[1]]
        L = 1.0 + (v - 0.5) * 2 * var
        b2 = s.rng.rand(*r.shape).astype(np.float32)[yy % r.shape[0], xx % r.shape[1]]
        L = np.where(b2 < burnt, L * 0.72, L)                               # the odd overburnt brick
        patch = fbm(s.rng, h, w, 40 * SS / 2, 3)                               # repointing / discoloured patches
        L = L * (0.93 + patch * 0.14)
        hue = (s.rng.rand(*r.shape).astype(np.float32)[yy % r.shape[0], xx % r.shape[1]] - 0.5)
        c = C(base)[None, None, :] * L[..., None]
        c[..., 1] *= (1 + hue * 0.10); c[..., 2] *= (1 - hue * 0.10)
        s.rgb[sy, sx] = np.clip(c, 0, 1); s.mk[sy, sx] = mask; s.em[sy, sx] = 0
    def stone(s, base, y0=0.0, y1=None, grout=(60, 58, 54), x0=0.0, x1=None):
        """Philly formstone: irregular rectangular blocks, dark deep grout"""
        y1 = s.Hm if y1 is None else y1; x1 = s.Wm if x1 is None else x1
        s.fill(x0, y0, x1, y1, grout)
        yy = y0
        while yy < y1:
            rh = s.R.uniform(0.22, 0.42); xx = x0 - s.R.uniform(0, 0.4)
            while xx < x1:
                rw = s.R.uniform(0.28, 0.62)
                col = mix(base, s.R.choice([(190, 186, 176), (140, 134, 124), (176, 150, 120), (120, 118, 112)]), s.R.uniform(0.0, 0.35))
                col = shade(col, s.R.uniform(0.86, 1.1))
                ax0, ax1 = max(x0, xx + 0.02), min(x1, xx + rw - 0.02); ay0, ay1 = yy + 0.02, min(y1, yy + rh - 0.02)
                if ax1 > ax0 and ay1 > ay0:
                    s.fill(ax0, ay0, ax1, ay1, col); s.bevel(ax0, ay0, ax1, ay1, 0.18, 0.24, 0.03)
                    s.noise_mod(ax0, ay0, ax1, ay1, 0.07, 3)
                xx += rw
            yy += rh
    def siding(s, base, y0=0.0, y1=None, board=0.2):
        y1 = s.Hm if y1 is None else y1
        yy = y0
        while yy < y1:
            s.fill(0, yy, s.Wm, min(y1, yy + board), base)
            s.mul(0, yy, s.Wm, yy + board * 0.12, 0.62); s.mul(0, yy + board * 0.12, s.Wm, yy + board * 0.3, 0.85); s.mul(0, yy + board * 0.85, s.Wm, yy + board, 1.07)
            yy += board
        s.noise_mod(0, y0, s.Wm, y1, 0.05, 20)
    def stucco(s, base, y0=0.0, y1=None):
        y1 = s.Hm if y1 is None else y1
        s.fill(0, y0, s.Wm, y1, base); s.noise_mod(0, y0, s.Wm, y1, 0.07, 3, 4)
        sy, sx = s.sl(0, y0, s.Wm, y1); n = (s.rng.rand(sy.stop - sy.start, sx.stop - sx.start).astype(np.float32) - 0.5) * 0.06
        s.rgb[sy, sx] *= (1 + n[..., None])
    def paint_over(s, col, y0=0.0, y1=None, cover=0.88, flake=0.25, mask=0.45):
        """painted brick: paint coat over what is there; flaking patches show the brick through"""
        y1 = s.Hm if y1 is None else y1
        sy, sx = s.sl(0, y0, s.Wm, y1); h, w = sy.stop - sy.start, sx.stop - sx.start
        n = fbm(s.rng, h, w, 16 * SS / 2, 5)
        low = np.linspace(1.0, 0.55, h, dtype=np.float32)[:, None]          # flakes mostly low on the wall
        a = np.clip(cover - np.clip((n * (0.7 + 0.3 * (1 - low)) - (1 - flake * 0.7)) * 8.0, 0, 1) * cover * 0.8, 0, 1)
        n2 = fbm(s.rng, h, w, 9 * SS / 2, 3)
        c = C(col)[None, None, :] * (0.93 + n2[..., None] * 0.12)
        s.rgb[sy, sx] = s.rgb[sy, sx] * (1 - a[..., None]) + c * a[..., None]
        s.mk[sy, sx] = s.mk[sy, sx] * (1 - a) + mask * a
    # ---- finish: grime, baked AO, downsample
    def finish(s, grime=1.0, soot=0.0, ao=True):
        H, W = s.H, s.W
        yy = np.linspace(1, 0, H, dtype=np.float32)[:, None]       # 1 at top, 0 at ground
        g = np.ones((H, W), np.float32)
        gs = np.clip(yy / 0.14, 0, 1) ** 0.7                          # ground splash
        g *= (1 - grime * 0.30) + grime * 0.30 * gs
        # rain / rust streaks: a few soft vertical runs that fade out downwards
        for _ in range(int(16 * grime)):
            x = s.rng.randint(0, W - 6); y0 = s.rng.randint(int(H * 0.04), int(H * 0.75)); L = s.rng.randint(H // 14, H // 4); wd = s.rng.randint(2, 6)
            t = np.linspace(1, 0, L, dtype=np.float32)[:, None] ** 1.5
            g[y0:y0 + L, x:x + wd] *= 1 - (0.10 + 0.10 * s.rng.rand()) * t[:min(L, H - y0)]
        big = fbm(s.rng, H, W, 60 * SS / 2, 3)
        g *= 0.90 + big * 0.18
        if soot > 0: g *= 1 - soot * np.clip(fbm(s.rng, H, W, 50 * SS / 2, 3) * 1.4 - 0.2, 0, 1) * (0.3 + 0.7 * (1 - yy) ** 0.5)
        s.rgb *= g[..., None]
        if ao:
            xx = np.linspace(0, 1, W, dtype=np.float32)[None, :]
            edge = np.minimum(xx, 1 - xx)
            s.rgb *= (0.9 + 0.1 * np.clip(edge / 0.05, 0, 1))[..., None]            # party-wall corner darkening
        s.rgb = np.clip(s.rgb, 0, 1); s.em = np.clip(s.em, 0, 1)
    def down(s):
        def box(a):
            return a.reshape(CH, SS, CW, SS, *a.shape[2:]).mean(axis=(1, 3))
        return box(s.rgb), box(s.em), box(s.mk)
