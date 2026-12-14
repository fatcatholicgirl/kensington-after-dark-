"""t111u Kensington & Allegheny set piece: procedural textures (numpy + PIL). Low-res, painted, 2005-console look."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from facade_lib import FONTS
RNG = np.random.RandomState(2005)
TEAL = (70, 110, 115)      # t112u: muted slate blue-green (owner ref)

def fbm(h, w, scale=24, oct=4, seed=None):
    r = np.random.RandomState(seed) if seed is not None else RNG
    out = np.zeros((h, w), np.float32); amp = 1.0; tot = 0
    for o in range(oct):
        s = max(1, int(scale / (2 ** o)))
        g = r.rand(h // s + 2, w // s + 2).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize(((w // s + 2) * s, (h // s + 2) * s), Image.BILINEAR)
        out += np.asarray(im, np.float32)[:h, :w] / 255 * amp; tot += amp; amp *= 0.5
    return out / tot

def canvas(w, h, col):
    a = np.zeros((h, w, 3), np.float32); a[:] = np.array(col, np.float32) / 255; return a

def noise(a, k=0.08, scale=16, seed=None):
    n = fbm(a.shape[0], a.shape[1], scale, 4, seed); a *= (1 - k + 2 * k * n)[..., None]; return a

def rect(a, x0, y0, x1, y1, col, alpha=1.0):
    x0, y0, x1, y1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    a[max(0, y0):max(0, y1), max(0, x0):max(0, x1)] = a[max(0, y0):max(0, y1), max(0, x0):max(0, x1)] * (1 - alpha) + np.array(col, np.float32) / 255 * alpha

def mul(a, x0, y0, x1, y1, f):
    x0, y0, x1, y1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    a[max(0, y0):max(0, y1), max(0, x0):max(0, x1)] *= f

def bevel(a, x0, y0, x1, y1, lit=1.18, dk=0.7, t=1):
    mul(a, x0, y0, x1, y0 + t, lit); mul(a, x0, y0, x0 + t, y1, lit * 0.97); mul(a, x0, y1 - t, x1, y1, dk); mul(a, x1 - t, y0, x1, y1, dk * 1.05)

def rivets(a, pts, r=1.4, col=None):
    h, w = a.shape[:2]
    for (x, y) in pts:
        xi, yi = int(round(x)), int(round(y))
        if not (1 <= xi < w - 2 and 1 <= yi < h - 2): continue
        base = a[yi, xi].copy() if col is None else np.array(col, np.float32) / 255
        a[yi - 1:yi + 1, xi - 1:xi + 1] = np.clip(base * 1.35, 0, 1)
        a[yi + 1, xi - 1:xi + 2] = base * 0.55; a[yi - 1:yi + 2, xi + 1] = base * 0.6

def rivet_line(a, x0, y0, x1, y1, step=6):
    n = max(1, int(np.hypot(x1 - x0, y1 - y0) / step))
    rivets(a, [(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n) for i in range(n + 1)])

def streaks(a, n=40, col=(110, 70, 48), k=0.35, ymin=0, seed=3):
    r = np.random.RandomState(seed); h, w = a.shape[:2]
    for _ in range(n):
        x = r.randint(0, w); y0 = r.randint(ymin, max(ymin + 1, h - 4)); ln = r.randint(h // 8, h // 2 + 1); ww = r.randint(1, 3)
        y1 = min(h, y0 + ln)
        f = np.linspace(k, 0, y1 - y0, dtype=np.float32)[:, None, None]
        a[y0:y1, x:x + ww] = a[y0:y1, x:x + ww] * (1 - f) + np.array(col, np.float32) / 255 * f

def grime(a, k=0.25, seed=5):
    h, w = a.shape[:2]
    g = np.linspace(0, 1, h, dtype=np.float32)[:, None] * fbm(h, w, 20, 3, seed)
    a *= (1 - k * g)[..., None]; return a

def to_img(a, alpha=None):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGB')
    if alpha is not None: im.putalpha(Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8)))
    return im.convert('RGBA')

def text(im, s, box, font='anton', col=(255, 255, 255), size=None, anchor='mm', stroke=0, stroke_col=(0, 0, 0)):
    d = ImageDraw.Draw(im); x0, y0, x1, y1 = box
    sz = size or int((y1 - y0) * 0.95)
    while sz > 6:
        f = ImageFont.truetype(FONTS[font], sz)
        bb = d.textbbox((0, 0), s, font=f, stroke_width=stroke)
        if bb[2] - bb[0] <= (x1 - x0) and bb[3] - bb[1] <= (y1 - y0): break
        sz -= 1
    d.text(((x0 + x1) / 2, (y0 + y1) / 2), s, font=f, fill=tuple(col), anchor=anchor, stroke_width=stroke, stroke_fill=tuple(stroke_col))
    return im

# ------------------------------------------------------------------ El steel
def steel(w, h, col=TEAL, rivet_rows=(), rivet_cols=(), seams_x=(), seams_y=(), step=6, rust=30, seed=1):
    a = canvas(w, h, col); noise(a, 0.07, 12, seed); noise(a, 0.05, 3, seed + 1)
    for x in seams_x: mul(a, x, 0, x + 1, h, 0.62); mul(a, x + 1, 0, x + 2, h, 1.12)
    for y in seams_y: mul(a, 0, y, w, y + 1, 0.62); mul(a, 0, y + 1, w, y + 2, 1.12)
    for y in rivet_rows: rivet_line(a, 2, y, w - 2, y, step)
    for x in rivet_cols: rivet_line(a, x, 2, x, h - 2, step)
    streaks(a, rust, (104, 72, 52), 0.3, seed=seed + 2); grime(a, 0.28, seed + 3)
    return a

def girder_side(w=1024, h=128):
    """deck side: 16 m x 1.6 m (64 px/m). Top + bottom flange angles, stiffeners every metre, a row of window openings showing
    the lighter beige inner web of the far girder, rivets everywhere."""
    a = steel(w, h, TEAL, rivet_rows=(5, 13, h - 14, h - 6), seed=11)
    rect(a, 0, 0, w, 9, (58, 92, 98)); bevel(a, 0, 0, w, 9); rect(a, 0, h - 10, w, h, (56, 90, 96)); bevel(a, 0, h - 10, w, h)
    rivet_line(a, 2, 4, w - 2, 4, 6); rivet_line(a, 2, h - 5, w - 2, h - 5, 6)
    for k in range(16):
        x = k * 64
        rect(a, x, 9, x + 7, h - 10, (64, 102, 108)); bevel(a, x, 9, x + 7, h - 10)
        rivet_line(a, x + 3, 14, x + 3, h - 14, 7)
        # window opening: inner face beige/grey, shadowed top + left
        ox0, ox1, oy0, oy1 = x + 18, x + 52, 34, 74
        rect(a, ox0, oy0, ox1, oy1, (196, 188, 166)); noise(a[oy0:oy1, ox0:ox1], 0.08, 6, k)
        mul(a, ox0, oy0, ox1, oy0 + 6, 0.55); mul(a, ox0, oy0, ox0 + 4, oy1, 0.7)
        rect(a, ox0 - 2, oy0 - 2, ox1 + 2, oy0, (44, 70, 76)); rect(a, ox0 - 2, oy1, ox1 + 2, oy1 + 2, (92, 128, 132))
        rivet_line(a, ox0 - 4, oy0 - 5, ox1 + 4, oy0 - 5, 6); rivet_line(a, ox0 - 4, oy1 + 5, ox1 + 4, oy1 + 5, 6)
    streaks(a, 60, (100, 70, 52), 0.32, ymin=10, seed=12)
    return a

def beige_inner(w=128, h=128):
    a = canvas(w, h, (178, 172, 154)); noise(a, 0.08, 10, 21); streaks(a, 12, (120, 96, 70), 0.25, seed=22); grime(a, 0.3, 23)
    for y in (6, h - 7): rivet_line(a, 2, y, w - 2, y, 6)
    return a

def column(w=128, h=512):
    """big riveted box column face 0.8 m x 5.6 m: edge angles with rivet columns, batten plates"""
    a = steel(w, h, (68, 106, 112), rivet_cols=(6, w - 7), seed=31)
    rect(a, 0, 0, 12, h, (58, 94, 100)); rect(a, w - 12, 0, w, h, (58, 94, 100)); bevel(a, 0, 0, 12, h); bevel(a, w - 12, 0, w, h)
    rivet_line(a, 6, 2, 6, h - 2, 8); rivet_line(a, w - 7, 2, w - 7, h - 2, 8)
    for y in range(40, h, 110):
        rect(a, 12, y, w - 12, y + 22, (78, 116, 122)); bevel(a, 12, y, w - 12, y + 22)
        for yy in (y + 5, y + 16): rivet_line(a, 18, yy, w - 18, yy, 9)
    rect(a, 16, 0, w - 16, h, (0, 0, 0), 0.0)
    return a

def hazard(w=128, h=282):
    """lower 2.2 m of a 1.0 m column face (128 px/m): narrow yellow/black 45 deg stripes (~0.11 m), chipped, dirty at the bottom"""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    s = ((xx + yy) // 20) % 2
    a = np.where(s[..., None] > 0, np.array([228, 184, 34], np.float32) / 255, np.array([28, 26, 24], np.float32) / 255)
    a = a.astype(np.float32)
    noise(a, 0.1, 6, 41)
    chips = fbm(h, w, 4, 2, 42) > 0.72
    a[chips] = a[chips] * 0.5 + np.array([70, 110, 115], np.float32) / 255 * 0.5
    a *= (1 - 0.45 * np.clip((yy / h - 0.75) / 0.25, 0, 1))[..., None]
    rivet_line(a, 6, 4, 6, h - 4, 10); rivet_line(a, w - 7, 4, w - 7, h - 4, 10)
    rect(a, 0, 0, w, 4, (46, 72, 78))
    return a

def deck_under(w=256, h=256):
    a = canvas(w, h, (40, 56, 60)); noise(a, 0.1, 10, 51)
    for k in range(0, w, 32): rect(a, k, 0, k + 6, h, (34, 48, 52)); bevel(a, k, 0, k + 6, h)
    grime(a, 0.2, 52); return a

def lattice(w=64, h=64):
    a = canvas(w, h, (68, 106, 112)); noise(a, 0.08, 6, 61); rivet_line(a, 3, h // 2, w - 3, h // 2, 6); grime(a, 0.2, 62); return a

def concrete(w=64, h=64, col=(150, 148, 140)):
    a = canvas(w, h, col); noise(a, 0.12, 6, 71); noise(a, 0.06, 2, 72); return a

def dark(col=(26, 28, 28), n=16): return canvas(n, n, col)

# ------------------------------------------------------------------ station
def brick_band(w, h, ppm, bands, seed=81):
    """horizontal brick bands bottom-up: list of (height_m, colour); running bond courses"""
    a = canvas(w, h, (150, 140, 120)); y = h
    for hm, col in bands:
        y1 = y; y0 = int(round(y - hm * ppm))
        rect(a, 0, y0, w, y1, col)
        y = y0
    noise(a, 0.07, 8, seed)
    ch = max(3, int(0.075 * ppm)); bw = max(6, int(0.21 * ppm))
    r = np.random.RandomState(seed)
    for yy in range(h - 1, 0, -ch):
        mul(a, 0, yy, w, yy + 1, 0.74)
        off = (((h - yy) // ch) % 2) * bw // 2
        for xx in range(off, w, bw): mul(a, xx, yy - ch + 1, xx + 1, yy, 0.8)
    for _ in range(int(w * h / 90)):
        x, y_ = r.randint(0, w - bw), r.randint(0, h - ch)
        mul(a, x, y_, x + bw - 1, y_ + ch - 1, r.uniform(0.9, 1.1))
    grime(a, 0.22, seed + 1)
    return a

TAN, BROWN = (196, 164, 118), (128, 82, 56)

def station_side(w=1024, h=256, length=20.0, height=4.7, win_lit=True, sign=False):
    """station body wall (bottom = y 5.9, top = 10.6): brick-striped fascia, a band of tall green-framed windows, tan frieze"""
    ppm = w / length
    a = brick_band(w, h, ppm, [(0.35, BROWN), (0.3, TAN), (0.35, BROWN), (2.9, TAN), (0.3, BROWN), (0.5, TAN)], seed=91)
    em = np.zeros_like(a)
    n = int(length / 2.2); gap = (length - n * 1.7) / (n + 1)
    for k in range(n):
        x0 = (gap + k * (1.7 + gap)) * ppm; x1 = x0 + 1.7 * ppm
        y0 = h - 3.7 * ppm; y1 = h - 1.2 * ppm
        rect(a, x0 - 4, y0 - 4, x1 + 4, y1 + 6, (36, 96, 62)); bevel(a, x0 - 4, y0 - 4, x1 + 4, y1 + 6, 1.2, 0.7, 2)
        g = canvas(int(x1 - x0), int(y1 - y0), (64, 80, 84))
        gy = np.linspace(1.15, 0.75, g.shape[0], dtype=np.float32)[:, None, None]; g *= gy
        a[int(y0):int(y0) + g.shape[0], int(x0):int(x0) + g.shape[1]] = g
        if win_lit: rect(em, x0, y0, x1, y1, (150, 160, 120), 0.6)
        for q in (1, 2): xm = x0 + (x1 - x0) * q / 3; rect(a, xm - 2, y0, xm + 2, y1, (36, 96, 62)); rect(em, xm - 2, y0, xm + 2, y1, (0, 0, 0))
        ym = y0 + (y1 - y0) * 0.38; rect(a, x0, ym - 2, x1, ym + 2, (36, 96, 62)); rect(em, x0, ym - 2, x1, ym + 2, (0, 0, 0))
        rect(a, x0 - 6, y1 + 6, x1 + 6, y1 + 11, (190, 184, 170)); bevel(a, x0 - 6, y1 + 6, x1 + 6, y1 + 11)    # stone sill
    rect(a, 0, 0, w, 6, (70, 66, 60)); bevel(a, 0, 0, w, 6)
    return a, em

def logo(im, cx, cy, s):
    """look-alike transit mark: a red and a blue chevron pointing right, white gap (deliberately NOT the real SEPTA logo)"""
    d = ImageDraw.Draw(im)
    def chev(x, col):
        d.polygon([(x - s * 0.5, cy - s * 0.5), (x - s * 0.15, cy - s * 0.5), (x + s * 0.3, cy), (x - s * 0.15, cy + s * 0.5), (x - s * 0.5, cy + s * 0.5), (x - s * 0.05, cy)], fill=col)
    chev(cx - s * 0.22, (200, 30, 40)); chev(cx + s * 0.28, (30, 60, 150))

def sign_panel(w=1024, h=160):
    im = Image.new('RGB', (w, h), (236, 234, 226)); d = ImageDraw.Draw(im)
    d.rectangle([4, 4, w - 5, h - 5], outline=(30, 50, 110), width=5)
    logo(im, int(h * 0.75), h // 2, int(h * 0.72))
    text(im, 'Allegheny Station', (int(h * 1.45), 18, w - 24, h - 18), 'lib', (24, 40, 100))
    a = np.asarray(im, np.float32) / 255; a = a.copy(); noise(a, 0.04, 8, 101); grime(a, 0.12, 102)
    return a

def canopy(w=256, h=256):
    """teal corrugated roof sheeting"""
    a = canvas(w, h, (72, 110, 116))
    xx = np.arange(w, dtype=np.float32)
    a *= (0.82 + 0.18 * np.sin(xx / 4.0))[None, :, None]
    noise(a, 0.08, 10, 111); streaks(a, 30, (100, 76, 56), 0.3, seed=112); return a

def treads(w=64, h=64):
    a = canvas(w, h, (110, 112, 112)); noise(a, 0.1, 4, 121)
    for y in range(0, h, 4): mul(a, 0, y, w, y + 1, 0.7)
    return a

# ------------------------------------------------------------------ props
def blade(name, w=512, h=64):
    im = Image.new('RGB', (w, h), (18, 104, 58)); d = ImageDraw.Draw(im)
    d.rectangle([3, 3, w - 4, h - 4], outline=(240, 240, 236), width=3)
    text(im, name, (16, 8, w - 16, h - 8), 'dejavu', (246, 246, 240))
    a = np.asarray(im, np.float32) / 255; a = a.copy(); noise(a, 0.05, 6, 131); return a

def signal_face(w=64, h=160, lit='r'):
    """3-light head, yellow housing, black visors; returns albedo, emission"""
    a = canvas(w, h, (226, 180, 32)); noise(a, 0.08, 6, 141); em = np.zeros_like(a)
    for k, (col, on) in enumerate([((210, 30, 26), lit == 'r'), ((230, 150, 20), lit == 'y'), ((30, 190, 90), lit == 'g')]):
        cy = 28 + k * 52; r = 19
        yy, xx = np.mgrid[0:h, 0:w]; m = (xx - w / 2) ** 2 + (yy - cy) ** 2 < r * r
        a[m] = np.array([20, 20, 20], np.float32) / 255
        m2 = (xx - w / 2) ** 2 + (yy - cy) ** 2 < (r - 5) ** 2
        c = np.array(col, np.float32) / 255
        a[m2] = c * (1.0 if on else 0.35); em[m2] = c * (1.0 if on else 0.0)
        rect(a, 6, cy - r - 4, w - 6, cy - r + 1, (24, 22, 20))
    return a, em

def bus_side(w=1024, h=256):
    """12 m x 3.0 m look-alike city bus side: white body, red + blue stripe, dark windows, wheel arches, route sign"""
    a = canvas(w, h, (230, 230, 226)); noise(a, 0.04, 10, 151)
    ppm = w / 12.0
    rect(a, 0, h - 1.15 * ppm, w, h - 1.0 * ppm, (190, 30, 40)); rect(a, 0, h - 1.0 * ppm, w, h - 0.85 * ppm, (30, 60, 150))
    for k in range(7):
        x0 = 0.6 * ppm + k * 1.55 * ppm; rect(a, x0, h - 2.75 * ppm, x0 + 1.35 * ppm, h - 1.45 * ppm, (34, 40, 48)); bevel(a, x0, h - 2.75 * ppm, x0 + 1.35 * ppm, h - 1.45 * ppm, 1.3, 0.8, 2)
    for xc in (2.4, 9.6):
        yy, xx = np.mgrid[0:h, 0:w]; m = ((xx - xc * ppm) ** 2 + (yy - h) ** 2) < (0.62 * ppm) ** 2
        a[m] = np.array([20, 20, 22], np.float32) / 255
    rect(a, 0, h - 0.25 * ppm, w, h, (40, 40, 40))
    grime(a, 0.25, 152)
    return a

def bus_front(w=256, h=256):
    a = canvas(w, h, (228, 228, 224)); noise(a, 0.04, 10, 161); ppm = w / 2.6
    rect(a, 0.15 * ppm, h - 2.75 * ppm, w - 0.15 * ppm, h - 1.3 * ppm, (30, 36, 44))
    rect(a, 0.3 * ppm, h - 2.95 * ppm, w - 0.3 * ppm, h - 2.78 * ppm, (20, 20, 20))
    rect(a, 0, h - 1.15 * ppm, w, h - 1.0 * ppm, (190, 30, 40)); rect(a, 0, h - 1.0 * ppm, w, h - 0.85 * ppm, (30, 60, 150))
    for x in (0.25, 2.1): rect(a, x * ppm, h - 0.75 * ppm, (x + 0.25) * ppm, h - 0.6 * ppm, (250, 240, 200))
    return a

def trash_green(w=64, h=64):
    a = canvas(w, h, (30, 96, 54)); noise(a, 0.1, 6, 171)
    for x in range(0, w, 6): mul(a, x, 0, x + 2, h, 0.75)
    grime(a, 0.3, 172); return a


def station_end(w=512, h=372, width=6.9, height=5.0):
    """t112u headhouse end face (facing the intersection): banded brick base + frieze, two big green-framed glass bays under the sign"""
    ppm = w / width
    a = brick_band(w, h, ppm, [(0.35, BROWN), (0.3, TAN), (0.35, BROWN), (2.3, TAN), (0.3, BROWN), (1.4, TAN)], seed=95)
    em = np.zeros_like(a)
    for x0m, x1m in ((0.45, 3.25), (3.65, 6.45)):
        x0, x1 = x0m * ppm, x1m * ppm; y0 = h - 3.15 * ppm; y1 = h - 0.95 * ppm
        rect(a, x0 - 5, y0 - 5, x1 + 5, y1 + 7, (36, 96, 62)); bevel(a, x0 - 5, y0 - 5, x1 + 5, y1 + 7, 1.2, 0.7, 2)
        g = canvas(int(x1 - x0), int(y1 - y0), (70, 88, 92)); g *= np.linspace(1.2, 0.75, g.shape[0], dtype=np.float32)[:, None, None]
        a[int(y0):int(y0) + g.shape[0], int(x0):int(x0) + g.shape[1]] = g
        rect(em, x0, y0, x1, y1, (150, 160, 120), 0.6)
        for q in (1, 2, 3):
            xm = x0 + (x1 - x0) * q / 4; rect(a, xm - 3, y0, xm + 3, y1, (36, 96, 62)); rect(em, xm - 3, y0, xm + 3, y1, (0, 0, 0))
        ym = y0 + (y1 - y0) * 0.35; rect(a, x0, ym - 3, x1, ym + 3, (36, 96, 62)); rect(em, x0, ym - 3, x1, ym + 3, (0, 0, 0))
    rect(a, 0, 0, w, 8, (70, 66, 60)); bevel(a, 0, 0, w, 8)
    return a, em
