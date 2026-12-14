"""Environment texture set (windows, doors, metal, signs, graffiti, vehicles, train...). Writes assets/tex/*.png.
Emissive textures are written as <name>_emit.png (black = not lit)."""
import sys, os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(__file__))
import paint as P
OUT = sys.argv[1] if len(sys.argv) > 1 else 'assets/tex'
os.makedirs(OUT, exist_ok=True)
FONTS = {'anton': '/usr/share/fonts/truetype/sand-box/google/Anton/Anton-Regular.ttf',
         'archivo': '/usr/share/fonts/truetype/sand-box/google/Archivo Black/ArchivoBlack-Regular.ttf',
         'narrow': '/usr/share/fonts/truetype/liberation/LiberationSansNarrow-Bold.ttf',
         'sans': '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
         'graf': '/usr/share/fonts/truetype/sand-box/google/Sedgwick Ave/SedgwickAve-Regular.ttf',
         'marker': '/usr/share/fonts/truetype/sand-box/google/Permanent Marker/PermanentMarker-Regular.ttf'}

def save(name, a, alpha=None): P.save(a, os.path.join(OUT, name + '.png'), alpha)

def text_img(w, h, text, font, size, fg, bg, ss=4, outline=None, align='center', y_off=0):
    """Render text supersampled then downsample with NEAREST-ish box for crisp pixel letters."""
    im = Image.new('RGBA', (w * ss, h * ss), tuple(int(c * 255) for c in bg) + (255,))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FONTS[font], size * ss)
    bb = d.textbbox((0, 0), text, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    x = (w * ss - tw) / 2 - bb[0] if align == 'center' else 4 * ss - bb[0]
    y = (h * ss - th) / 2 - bb[1] + y_off * ss
    if outline: d.text((x, y), text, font=f, fill=tuple(int(c * 255) for c in outline) + (255,), stroke_width=ss * 2, stroke_fill=tuple(int(c * 255) for c in outline) + (255,))
    d.text((x, y), text, font=f, fill=tuple(int(c * 255) for c in fg) + (255,))
    im = im.resize((w, h), Image.BOX)
    return np.asarray(im).astype(np.float32)[..., :3] / 255

def grime(a, seed, amt=0.25, streaks=True):
    h, w = a.shape[:2]
    n = P.value_noise(w, h, max(2, w // 8), seed, 2)
    a *= (1 - amt * n)[..., None]
    if streaks:
        s = P.value_noise(w, 1, 3, seed + 1)[0]
        a *= (1 - amt * 0.6 * s[None, :] * np.linspace(0.2, 1, h)[:, None])[..., None]
    return a

# ------------------------------------------------------------------ windows / doors
def window(name, seed, lit, kind='sash'):
    w, h = 32, 48; R = P.rng(seed)
    frame = np.array((0.80, 0.78, 0.72)) if R.random() < 0.6 else np.array((0.22, 0.2, 0.18))
    a = P.canvas(w, h, frame * 0.9); emit = np.zeros((h, w, 3), np.float32)
    glass_dark = np.array((0.05, 0.06, 0.08))
    if kind == 'boarded':
        P.fill(a, (2, 2, w - 2, h - 2), (0.42, 0.33, 0.22))
        for x in range(2, w - 2, 7): P.vline(a, x, 2, h - 2, (0.3, 0.22, 0.14))
        P.noise(a, (2, 2, w - 2, h - 2), 0.05, seed)
        for t in range(0, 40):
            x = int(2 + t / 40 * (w - 4)); y = int(2 + t / 40 * (h - 4))
            P.rect(a, x - 1, y, x + 2, y + 2, (0.33, 0.25, 0.16)); P.rect(a, w - x - 2, y, w - x + 1, y + 2, (0.33, 0.25, 0.16))
        grime(a, seed, 0.3)
        save(name, a); save(name + '_emit', emit); return
    for (y0, y1) in ((3, 23), (25, 45)):
        if lit:
            warm = np.array((1.0, 0.70, 0.38)) * (0.75 + 0.25 * R.random())
            P.fill(a, (3, y0, w - 3, y1), warm * 0.85)
            P.fill(emit, (3, y0, w - 3, y1), warm)
            g = np.linspace(1.0, 0.7, y1 - y0)[:, None, None]
            a[y0:y1, 3:w - 3] *= g; emit[y0:y1, 3:w - 3] *= g
            r = R.random()
            if r < 0.4:   # blinds
                for y in range(y0, y1, 2): P.hline(a, 3, w - 3, y, warm * 0.55); P.hline(emit, 3, w - 3, y, warm * 0.45)
            elif r < 0.75:   # curtains
                cc = np.array((0.5, 0.25, 0.2)) if R.random() < 0.5 else np.array((0.6, 0.55, 0.4))
                P.rect(a, 3, y0, 9, y1, cc); P.rect(emit, 3, y0, 9, y1, cc * 0.5)
                P.rect(a, w - 9, y0, w - 3, y1, cc); P.rect(emit, w - 9, y0, w - 3, y1, cc * 0.5)
        else:
            P.fill(a, (3, y0, w - 3, y1), glass_dark)
            P.rect(a, 4, y0 + 1, 8, y0 + 6, (0.14, 0.15, 0.18))   # sky reflection
            if R.random() < 0.3:   # broken pane
                P.rect(a, 12, y0 + 4, 20, y0 + 12, (0.01, 0.01, 0.01))
    P.hline(a, 0, w, 24, frame * 0.6); P.vline(a, w // 2, 3, 45, frame * 0.8)
    P.rect(a, 0, h - 3, w, h, (0.75, 0.73, 0.68))   # sill
    P.noise(a, (0, 0, w, h), 0.02, seed + 5)
    save(name, a); save(name + '_emit', emit)

def door(name, seed, col):
    w, h = 32, 64; a = P.canvas(w, h, col)
    P.rect(a, 0, 0, w, 3, (0.8, 0.78, 0.72)); P.rect(a, 0, 0, 3, h, (0.8, 0.78, 0.72)); P.rect(a, w - 3, 0, w, h, (0.8, 0.78, 0.72))
    for (x0, y0, x1, y1) in ((6, 8, 26, 26), (6, 32, 26, 58)): P.rect(a, x0, y0, x1, y1, np.array(col) * 0.75); P.hline(a, x0, x1, y0, np.array(col) * 1.2)
    P.rect(a, 7, 9, 25, 20, (0.08, 0.08, 0.1))   # transom glass
    P.rect(a, 23, 34, 25, 37, (0.75, 0.65, 0.3))   # knob
    P.noise(a, (0, 0, w, h), 0.03, seed); grime(a, seed, 0.2)
    save(name, a)

def storefront(name, seed):
    w, h = 64, 48; a = P.canvas(w, h, (0.15, 0.15, 0.14)); emit = np.zeros((h, w, 3), np.float32); R = P.rng(seed)
    glow = np.array((0.95, 0.92, 0.80))
    P.fill(a, (2, 2, w - 2, h - 2), glow * 0.8); P.fill(emit, (2, 2, w - 2, h - 2), glow * 0.9)
    for y in (14, 26, 38):   # shelves with products
        P.hline(a, 2, w - 2, y, (0.3, 0.3, 0.3)); P.hline(emit, 2, w - 2, y, (0.2, 0.2, 0.2))
        x = 3
        while x < w - 4:
            c = np.array([R.random(), R.random(), R.random()]) * 0.7 + 0.15; wdt = R.integers(2, 4)
            P.rect(a, x, y - R.integers(4, 8), x + wdt, y, c); P.rect(emit, x, y - 6, x + wdt, y, c * 0.8); x += wdt + 1
    for t, (txt, c) in enumerate((("OPEN", (1, 0.15, 0.1)),)):
        P.rect(a, 40, 4, 60, 10, (0.1, 0, 0)); P.rect(emit, 41, 5, 59, 9, (1.0, 0.15, 0.1))
    P.vline(a, w // 2, 0, h, (0.12, 0.12, 0.12)); P.vline(emit, w // 2, 0, h, (0, 0, 0))
    # posters
    P.rect(a, 6, 28, 16, 40, (0.9, 0.85, 0.2)); P.rect(emit, 6, 28, 16, 40, (0.6, 0.55, 0.1))
    save(name, a); save(name + '_emit', emit)

# ------------------------------------------------------------------ metals / industrial
def corrugated(name, seed, base, rust=0.5):
    w, h = 64, 64; a = P.canvas(w, h, base)
    x = np.arange(w); rib = 0.78 + 0.22 * np.abs(np.sin(x / w * math.pi * 8))
    a *= rib[None, :, None]
    P.noise(a, (0, 0, w, h), 0.03, seed)
    if rust > 0:
        n = P.value_noise(w, h, 8, seed + 1, 3)
        s = P.value_noise(w, 1, 2, seed + 2)[0][None, :] * np.linspace(0.3, 1.0, h)[:, None]
        m = np.clip((n * 0.6 + s * 0.8 - (1 - rust)) * 2.5, 0, 1)
        a = a * (1 - m[..., None]) + np.array((0.36, 0.17, 0.07)) * rib[None, :, None] * m[..., None]
    grime(a, seed + 3, 0.2)
    save(name, a)

def rollup(name, seed, base=(0.45, 0.45, 0.43)):
    w, h = 64, 64; a = P.canvas(w, h, base)
    for y in range(0, h, 4): P.hline(a, 0, w, y, np.array(base) * 0.6); P.hline(a, 0, w, y + 1, np.array(base) * 1.15)
    P.rect(a, 28, h - 5, 36, h - 3, (0.15, 0.15, 0.15))
    n = P.value_noise(w, h, 6, seed, 2); a *= (1 - 0.3 * n)[..., None]
    m = P.value_noise(w, h, 5, seed + 1, 2) > 0.66
    a[m] = a[m] * 0.4 + np.array((0.35, 0.16, 0.06)) * 0.6
    save(name, a)

def steel_el(name, seed, base=(0.20, 0.30, 0.29)):
    """Weathered SEPTA El steel: blue-green paint, rust bleed, rivet rows."""
    w, h = 64, 64; a = P.canvas(w, h, base)
    P.noise(a, (0, 0, w, h), 0.03, seed); P.noise(a, (0, 0, w, h), 0.05, seed + 1, cell=8, octaves=2)
    n = P.value_noise(w, h, 6, seed + 2, 3)
    m = np.clip((n - 0.55) * 4, 0, 1)
    a = a * (1 - m[..., None]) + np.array((0.32, 0.15, 0.07))[None, None, :] * m[..., None]
    for y in (4, h - 5):
        for x in range(2, w, 5):
            P.rect(a, x, y, x + 2, y + 2, np.array(base) * 1.35); P.rect(a, x + 1, y + 1, x + 2, y + 2, np.array(base) * 0.6)
    for x in (4, w - 5):
        for y in range(8, h - 8, 5):
            P.rect(a, x, y, x + 2, y + 2, np.array(base) * 1.35)
    s = P.value_noise(w, 1, 3, seed + 4)[0]
    a *= (1 - 0.25 * s[None, :] * np.linspace(0, 1, h)[:, None])[..., None]
    save(name, a)

def simple(name, w, h, base, seed, noise=0.04, cell=1, grime_amt=0.2, lines=None):
    a = P.canvas(w, h, base); P.noise(a, (0, 0, w, h), noise, seed, cell=cell)
    if lines:
        for (axis, step, col) in lines:
            for k in range(0, (w if axis == 'v' else h), step):
                if axis == 'v': P.vline(a, k, 0, h, col)
                else: P.hline(a, 0, w, k, col)
    grime(a, seed + 1, grime_amt)
    save(name, a); return a

def chainlink(name):
    w = h = 32; a = P.canvas(w, h, (0.55, 0.56, 0.55)); al = np.zeros((h, w), np.float32)
    for y in range(h):
        for x in range(w):
            u = (x + y) % 16; v = (x - y) % 16
            if u in (0, 1) or v in (0, 1): al[y, x] = 1
    a *= (0.8 + 0.4 * P.value_noise(w, h, 4, 3))[..., None]
    save(name, a, al)

def wood(name, w, h, base, seed, planks=0, vertical=False):
    a = P.canvas(w, h, base)
    g = P.value_noise(w, h, 3, seed)
    idx = np.arange(h)[:, None] if not vertical else np.arange(w)[None, :]
    a *= (0.85 + 0.25 * np.sin(idx * 1.3 + g * 5) ** 2)[..., None] if True else 1
    if planks:
        for k in range(0, (h if not vertical else w), planks):
            if vertical: P.vline(a, k, 0, h, np.array(base) * 0.45)
            else: P.hline(a, 0, w, k, np.array(base) * 0.45)
    P.noise(a, (0, 0, w, h), 0.03, seed + 1); grime(a, seed + 2, 0.2, False)
    save(name, a)

# ------------------------------------------------------------------ signs
def sign(name, w, h, text, font, size, fg, bg, emit=True, border=None, sub=None, outline=None):
    a = text_img(w, h, text, font, size, fg, bg, outline=outline)
    if sub:
        b = text_img(w, h // 3, sub[0], sub[1], sub[2], fg, bg)
        a[h - h // 3:] = b
    if border:
        P.rect(a, 0, 0, w, 2, border); P.rect(a, 0, h - 2, w, h, border); P.rect(a, 0, 0, 2, h, border); P.rect(a, w - 2, 0, w, h, border)
    grime(a, hash(name) % 1000, 0.12, False)
    save(name, a)
    if emit:
        lum = a.mean(axis=2, keepdims=True)
        bgl = np.mean(bg)
        mask = (np.abs(lum - bgl) > 0.15).astype(np.float32)
        e = a * (0.35 + 0.65 * mask)
        save(name + '_emit', e)

def graffiti(name, text, font, size, col, seed, w=128, h=64, outline=(0.05, 0.05, 0.05), drips=True):
    im = Image.new('RGBA', (w * 4, h * 4), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FONTS[font], size * 4)
    bb = d.textbbox((0, 0), text, font=f)
    x = (w * 4 - (bb[2] - bb[0])) / 2 - bb[0]; y = (h * 4 - (bb[3] - bb[1])) / 2 - bb[1]
    d.text((x, y), text, font=f, fill=tuple(int(c * 255) for c in col) + (255,), stroke_width=10, stroke_fill=tuple(int(c * 255) for c in outline) + (255,))
    im = im.resize((w, h), Image.BOX)
    a = np.asarray(im).astype(np.float32) / 255
    rgb, al = a[..., :3].copy(), a[..., 3].copy()
    if drips:
        R = P.rng(seed)
        for k in range(8):
            xs = R.integers(4, w - 4); ys = np.where(al[:, xs] > 0.5)[0]
            if len(ys) == 0: continue
            y0 = ys.max(); L = R.integers(3, 12)
            rgb[y0:y0 + L, xs] = col; al[y0:y0 + L, xs] = 0.9
    al = (al > 0.45).astype(np.float32)
    rgb *= (0.85 + 0.15 * P.value_noise(w, h, 4, seed))[..., None]
    P.save(rgb, os.path.join(OUT, name + '.png'), al)

def mural(name, seed):
    w = h = 128; a = P.canvas(w, h, (0.25, 0.3, 0.38)); R = P.rng(seed)
    # simple painted city mural: sky gradient, sun, skyline, bold blocks (Philly Mural Arts vibe)
    for y in range(h): a[y] = np.array((0.2, 0.25, 0.4)) * (1 - y / h) + np.array((0.75, 0.45, 0.3)) * (y / h)
    yy, xx = np.mgrid[0:h, 0:w]; m = (xx - 90) ** 2 + (yy - 40) ** 2 < 220; a[m] = (0.95, 0.8, 0.4)
    x = 0
    while x < w:
        bw = R.integers(8, 18); bh = R.integers(30, 80)
        P.rect(a, x, h - bh, x + bw, h, (0.12, 0.13, 0.18)); x += bw
    for k in range(5):
        c = [(0.8, 0.2, 0.2), (0.2, 0.5, 0.7), (0.9, 0.7, 0.2), (0.3, 0.6, 0.3), (0.6, 0.3, 0.6)][k]
        P.rect(a, 8 + k * 24, 96, 24 + k * 24, 120, c)
    a = np.floor(a * 10) / 10
    grime(a, seed, 0.35)
    save(name, a)

# ------------------------------------------------------------------ vehicles / train
def car_paint(name, base, seed, rust=0.35):
    w = h = 64; a = P.canvas(w, h, base); P.noise(a, (0, 0, w, h), 0.03, seed)
    n = P.value_noise(w, h, 6, seed + 1, 3)
    m = np.clip((n - (1 - rust)) * 4, 0, 1) * np.linspace(0.3, 1, h)[:, None]
    a = a * (1 - m[..., None]) + np.array((0.3, 0.14, 0.06)) * m[..., None]
    grime(a, seed + 2, 0.25)
    save(name, a)

def car_parts(name):
    """64x64 atlas: [0:32,0:32] tire, [32:64,0:32] glass, [0:32,32:64] headlight/grille, [32:64,32:64] taillight/bumper."""
    a = P.canvas(64, 64, (0.08, 0.08, 0.08)); e = np.zeros((64, 64, 3), np.float32)
    yy, xx = np.mgrid[0:32, 0:32]; d = np.hypot(xx - 15.5, yy - 15.5)
    t = a[0:32, 0:32]; t[d < 16] = (0.06, 0.06, 0.06); t[d < 9] = (0.35, 0.35, 0.36); t[d < 5] = (0.2, 0.2, 0.2)
    for k in range(5):
        ang = k * 2 * math.pi / 5; px, py = int(15.5 + 7 * math.cos(ang)), int(15.5 + 7 * math.sin(ang)); t[py, px] = (0.1, 0.1, 0.1)
    P.fill(a, (32, 0, 64, 32), (0.05, 0.07, 0.09)); P.rect(a, 34, 2, 44, 10, (0.16, 0.18, 0.22))
    P.fill(a, (0, 32, 32, 64), (0.12, 0.12, 0.12))
    for y in range(40, 56, 3): P.hline(a, 4, 28, y, (0.05, 0.05, 0.05))
    P.rect(a, 0, 33, 8, 40, (0.85, 0.85, 0.75)); P.rect(e, 0, 33, 8, 40, (0.9, 0.88, 0.75))
    P.rect(a, 24, 33, 32, 40, (0.85, 0.85, 0.75)); P.rect(e, 24, 33, 32, 40, (0.9, 0.88, 0.75))
    P.fill(a, (32, 32, 64, 64), (0.15, 0.15, 0.15)); P.rect(a, 34, 34, 44, 40, (0.6, 0.05, 0.03)); P.rect(a, 52, 34, 62, 40, (0.6, 0.05, 0.03))
    P.rect(e, 34, 34, 44, 40, (0.5, 0.02, 0.01)); P.rect(e, 52, 34, 62, 40, (0.5, 0.02, 0.01))
    save(name, a); save(name + '_emit', e)

def train_side(name):
    w, h = 128, 32; a = P.canvas(w, h, (0.62, 0.63, 0.64)); e = np.zeros((h, w, 3), np.float32)
    for y in range(0, h, 2): P.hline(a, 0, w, y, (0.56, 0.57, 0.58))   # fluting
    P.rect(a, 0, 21, w, 23, (0.12, 0.25, 0.55)); P.rect(a, 0, 23, w, 24, (0.7, 0.12, 0.1))   # SEPTA blue/red stripe
    for k in range(8):
        x0 = 4 + k * 16
        if k in (2, 5):   # doors
            P.rect(a, x0, 3, x0 + 10, 30, (0.5, 0.5, 0.52)); P.rect(a, x0 + 2, 5, x0 + 8, 15, (0.9, 0.88, 0.75)); P.rect(e, x0 + 2, 5, x0 + 8, 15, (0.95, 0.92, 0.78))
            P.vline(a, x0 + 5, 3, 30, (0.3, 0.3, 0.3))
        else:
            P.rect(a, x0, 6, x0 + 12, 17, (0.9, 0.88, 0.75)); P.rect(e, x0, 6, x0 + 12, 17, (0.95, 0.92, 0.78))
            P.hline(a, x0, x0 + 12, 6, (0.25, 0.25, 0.25))
    grime(a, 5, 0.2)
    save(name, a); save(name + '_emit', e)

def train_front(name):
    w, h = 32, 32; a = P.canvas(w, h, (0.6, 0.61, 0.62)); e = np.zeros((h, w, 3), np.float32)
    P.rect(a, 4, 6, 28, 15, (0.06, 0.07, 0.08))
    P.rect(a, 8, 2, 24, 5, (0.05, 0.05, 0.05)); P.rect(e, 9, 3, 23, 4, (1.0, 0.55, 0.1))   # destination sign
    P.rect(a, 4, 21, 8, 24, (0.95, 0.95, 0.8)); P.rect(e, 4, 21, 8, 24, (1, 1, 0.85)); P.rect(a, 24, 21, 28, 24, (0.95, 0.95, 0.8)); P.rect(e, 24, 21, 28, 24, (1, 1, 0.85))
    P.rect(a, 0, 17, w, 19, (0.12, 0.25, 0.55))
    save(name, a); save(name + '_emit', e)

def lamp_glow(name):
    a = P.canvas(16, 16, (1.0, 0.72, 0.38)); save(name, a); save(name + '_emit', a)

def light_cone(name):
    w, h = 32, 64; a = np.zeros((h, w, 3), np.float32)
    x = np.abs(np.linspace(-1, 1, w))[None, :]; y = np.linspace(0, 1, h)[:, None]
    v = (1 - x ** 1.5) * (1 - y) ** 1.2 * 0.6
    a[..., 0] = v; a[..., 1] = v * 0.68; a[..., 2] = v * 0.34
    a = np.floor(a * 16) / 16
    P.save(a, os.path.join(OUT, name + '.png'), v)

if __name__ == '__main__':
    for i in range(4): window('window_lit_%d' % i, 10 + i, True)
    for i in range(3): window('window_dark_%d' % i, 20 + i, False)
    window('window_boarded', 30, False, 'boarded')
    door('door_red', 31, (0.38, 0.1, 0.08)); door('door_green', 32, (0.12, 0.22, 0.16)); door('door_black', 33, (0.08, 0.08, 0.09))
    storefront('storefront_lit', 34)
    corrugated('corrugated', 40, (0.42, 0.43, 0.42), 0.55); corrugated('corrugated_blue', 41, (0.22, 0.3, 0.36), 0.45)
    rollup('rollup', 42); rollup('rollup_green', 43, (0.2, 0.3, 0.24))
    steel_el('steel_el', 44); steel_el('steel_rust', 45, (0.30, 0.17, 0.09))
    simple('concrete_dirty', 64, 64, (0.38, 0.37, 0.35), 46, cell=1, grime_amt=0.35)
    simple('roof_tar', 64, 64, (0.12, 0.12, 0.12), 47, 0.05)
    simple('marble', 32, 32, (0.78, 0.77, 0.74), 48, 0.03, grime_amt=0.3)
    simple('cornice', 32, 16, (0.22, 0.2, 0.18), 49, 0.03, lines=[('v', 4, (0.12, 0.11, 0.1))])
    simple('dumpster_green', 64, 64, (0.12, 0.26, 0.17), 50, 0.04, grime_amt=0.45, lines=[('v', 8, (0.07, 0.15, 0.1))])
    simple('dumpster_blue', 64, 64, (0.12, 0.18, 0.3), 51, 0.04, grime_amt=0.45, lines=[('v', 8, (0.07, 0.1, 0.18))])
    simple('barrel_rust', 32, 64, (0.33, 0.16, 0.07), 52, 0.08, cell=2, grime_amt=0.3, lines=[('h', 21, (0.18, 0.08, 0.03))])
    simple('barrel_blue', 32, 64, (0.12, 0.2, 0.36), 53, 0.05, cell=2, grime_amt=0.4, lines=[('h', 21, (0.06, 0.1, 0.2))])
    simple('trashbag', 32, 32, (0.05, 0.05, 0.06), 54, 0.04, cell=3, grime_amt=0.1)
    simple('tarp', 32, 32, (0.15, 0.22, 0.32), 55, 0.04, cell=2)
    simple('rubber', 16, 16, (0.06, 0.06, 0.06), 56, 0.02)
    simple('metal_dark', 32, 32, (0.13, 0.13, 0.13), 57, 0.03)
    simple('metal_galv', 32, 32, (0.45, 0.46, 0.46), 58, 0.05, grime_amt=0.3)
    simple('ac_unit', 32, 32, (0.62, 0.6, 0.55), 59, 0.03, grime_amt=0.35, lines=[('h', 2, (0.35, 0.34, 0.3))])
    simple('wire', 8, 8, (0.03, 0.03, 0.03), 60, 0.0, grime_amt=0)
    simple('forklift_yellow', 32, 32, (0.7, 0.52, 0.08), 61, 0.04, grime_amt=0.4)
    simple('truck_white', 64, 64, (0.62, 0.62, 0.6), 62, 0.03, grime_amt=0.35)
    wood('crate', 32, 32, (0.45, 0.33, 0.2), 63, planks=8)
    wood('pallet', 32, 32, (0.5, 0.38, 0.25), 64, planks=0)
    wood('pole_wood', 16, 64, (0.24, 0.18, 0.12), 65, vertical=True)
    wood('ties', 32, 32, (0.16, 0.12, 0.09), 66, planks=0)
    wood('water_tower', 64, 64, (0.36, 0.28, 0.2), 67, planks=6, vertical=True)
    wood('plywood', 32, 32, (0.5, 0.4, 0.27), 68)
    chainlink('chainlink')
    car_paint('car_maroon', (0.28, 0.08, 0.08), 70); car_paint('car_blue', (0.12, 0.17, 0.27), 71); car_paint('car_beige', (0.5, 0.45, 0.36), 72)
    car_paint('car_green', (0.14, 0.2, 0.15), 73); car_paint('truck_red', (0.4, 0.08, 0.06), 74, 0.5)
    car_parts('car_parts')
    train_side('train_side'); train_front('train_front')
    lamp_glow('lamp_glow'); light_cone('light_cone')
    # signs (Philly corner store / industrial / SEPTA)
    sign('sign_food_market', 256, 40, 'KENSINGTON FOOD MARKET', 'anton', 26, (0.95, 0.92, 0.85), (0.55, 0.08, 0.06), border=(0.9, 0.8, 0.5))
    sign('sign_atm', 64, 64, 'ATM', 'archivo', 18, (1, 1, 1), (0.1, 0.25, 0.6), sub=('EBT  LOTTO', 'narrow', 11), border=(0.9, 0.9, 0.9))
    sign('sign_warehouse', 256, 40, 'KENSINGTON WAREHOUSE NO. 4', 'anton', 24, (0.92, 0.9, 0.85), (0.12, 0.13, 0.14), emit=False, border=(0.6, 0.6, 0.55))
    sign('sign_bay_a', 96, 32, 'LOADING BAY A', 'narrow', 15, (0.05, 0.05, 0.05), (0.85, 0.7, 0.1), emit=False, border=(0.05, 0.05, 0.05))
    sign('sign_el_station', 256, 40, 'KENSINGTON  EL  STATION', 'archivo', 18, (1, 1, 1), (0.1, 0.25, 0.55), border=(0.95, 0.95, 0.95))
    sign('sign_septa', 32, 32, 'S', 'archivo', 24, (1, 1, 1), (0.1, 0.25, 0.55))
    sign('sign_street_kensington', 128, 24, 'KENSINGTON AV', 'narrow', 16, (1, 1, 1), (0.05, 0.35, 0.2), emit=False, border=(1, 1, 1))
    sign('sign_street_somerset', 128, 24, 'E SOMERSET ST', 'narrow', 16, (1, 1, 1), (0.05, 0.35, 0.2), emit=False, border=(1, 1, 1))
    sign('sign_no_parking', 32, 48, 'NO', 'archivo', 14, (0.8, 0.1, 0.1), (0.95, 0.95, 0.92), emit=False, sub=('PARKING', 'narrow', 8))
    sign('sign_liquor', 128, 32, 'CHECKS CASHED', 'anton', 18, (1.0, 0.85, 0.2), (0.08, 0.08, 0.1), outline=(0.4, 0.1, 0.0))
    for i, (t, f, s, c) in enumerate((("KENZO", 'graf', 30, (0.85, 0.3, 0.6)), ("SKUM", 'graf', 34, (0.3, 0.75, 0.9)), ("PHILLY", 'marker', 24, (0.95, 0.85, 0.2)),
                                      ("D.ST", 'graf', 32, (0.9, 0.9, 0.9)), ("REST IN PEACE", 'marker', 14, (0.9, 0.2, 0.15)), ("EL BOYZ", 'graf', 26, (0.4, 0.9, 0.4)))):
        graffiti('graffiti_%d' % i, t, f, s, c, 80 + i)
    mural('mural_city', 90)
    print('env textures ok')
