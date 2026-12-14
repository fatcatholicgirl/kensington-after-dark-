"""t110u: storefront cells - sign styles, awnings, roll-down gates, window displays per shop type"""
from facade_parts import *
from facade_houses import _wall

WX0, WX1, WY0, WY1 = 0.22, 3.38, 0.62, 2.62       # shop window glass
DX0, DX1 = 3.55, 4.55                             # door (centre 4.05 = 0.84375 of 4.8)

def _rand_boxes(c, x0, y0, x1, y1, rows, pal, em_k=0.5, wmin=0.12, wmax=0.28):
    """shelves stocked with coloured packs"""
    R = c.R
    rh = (y1 - y0) / rows
    for r in range(rows):
        yy = y0 + r * rh
        c.fill(x0, yy, x1, yy + 0.03, (70, 66, 60))
        x = x0 + 0.03
        while x < x1 - 0.1:
            w = R.uniform(wmin, wmax); h = rh * R.uniform(0.55, 0.9); col = R.choice(pal)
            c.fill(x, yy + 0.03, min(x1, x + w), yy + 0.03 + h, col, em=shade(col, em_k), ema=0.8)
            x += w + 0.012

def interior(c, glass, top, bot, em_top, em_bot, a=1.0):
    x0, y0, x1, y1 = glass
    c.fill(x0, y0, x1, y1, c.vgrad(x0, y0, x1, y1, top, bot), em=c.vgrad(x0, y0, x1, y1, shade(em_top, 0.86), shade(em_bot, 0.86)), ema=a)

def vignette(c, g, k=0.55):
    x0, y0, x1, y1 = g
    sy, sx = c.sl(x0, y0, x1, y1); h, w = sy.stop - sy.start, sx.stop - sx.start
    if h < 4 or w < 4: return
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.maximum(np.abs(xx / w - 0.5) * 2, np.abs(yy / h - 0.45) * 2)
    f = (1 - (1 - k) * np.clip((d - 0.35) / 0.65, 0, 1) ** 1.3)[..., None]
    c.rgb[sy, sx] *= f; c.em[sy, sx] *= f

def neon(c, txt, x0, y0, x1, y1, col, fnt='bebas', glow=2.2):
    c.text(txt, x0, y0, x1, y1, fnt, shade(col, 1.0), em=col, ema=1.0, glow=glow, pad=0.05)

def open_sign(c, x, y, col=(255, 60, 40), w=0.5, h=0.22):
    c.fill(x, y, x + w, y + h, (24, 22, 24)); c.fill(x + 0.02, y + 0.02, x + w - 0.02, y + h - 0.02, shade(col, 0.4), em=shade(col, 0.55))
    c.text('OPEN', x + 0.04, y + 0.03, x + w - 0.04, y + h - 0.03, 'bebas', col, em=col, glow=1.5, pad=0.08)

def sticker(c, x, y, col, txt=None, r=0.09):
    c.layer(lambda d, X, Y: d.ellipse([X(x - r), Y(y + r), X(x + r), Y(y - r)], fill=tuple(col) + (255,), outline=(255, 255, 255, 220), width=1))

def glass_shine(c, x0, y0, x1, y1, k=0.07):
    def f(d, X, Y):
        w = x1 - x0
        for off in (0.18, 0.5):
            d.polygon([(X(x0 + w * off), Y(y0)), (X(x0 + w * (off + 0.09)), Y(y0)), (X(x0 + w * (off + 0.09) + 0.5), Y(y1)), (X(x0 + w * off + 0.5), Y(y1))], fill=(190, 210, 235, int(255 * k)))
    c.layer(f, em=None) if False else None
    sy, sx = c.sl(x0, y0, x1, y1)
    h, w = sy.stop - sy.start, sx.stop - sx.start
    if h < 4 or w < 4: return
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    band = ((xx - yy * 0.55) % (w * 0.95))
    m = ((band > w * 0.18) & (band < w * 0.26)) | ((band > w * 0.5) & (band < w * 0.55))
    c.rgb[sy, sx] += (m[..., None].astype(np.float32) * 0.07 * (np.array([0.8, 0.9, 1.0], np.float32)))

def plexi_scratches(c, x0, y0, x1, y1):
    R = c.R
    def f(d, X, Y):
        for k in range(18):
            xa = R.uniform(x0, x1); ya = R.uniform(y0, y1); d.line([(X(xa), Y(ya)), (X(xa + R.uniform(-0.3, 0.3)), Y(ya + R.uniform(-0.15, 0.15)))], fill=(210, 205, 190, 34), width=1)
    c.layer(f)

# -------------------------------------------------------------------- window displays
def display(c, typ, g):
    x0, y0, x1, y1 = g; R = c.R; w = x1 - x0; h = y1 - y0
    if typ == 'bodega':
        interior(c, g, (150, 150, 130), (96, 90, 76), (200, 190, 150), (150, 130, 90))
        _rand_boxes(c, x0 + 0.05, y0 + h * 0.38, x0 + w * 0.62, y1 - 0.12, 4, [(210, 60, 50), (240, 200, 50), (60, 130, 210), (240, 240, 230), (60, 170, 90), (230, 120, 40), (150, 70, 160)], 0.42)
        # drinks cooler
        cx0 = x0 + w * 0.66; c.fill(cx0, y0 + 0.05, x1 - 0.05, y1 - 0.1, (26, 34, 44), em=(150, 190, 210), ema=0.85)
        for k in range(3): c.fill(cx0 + 0.04 + k * (x1 - cx0 - 0.1) / 3, y0 + 0.1, cx0 + 0.02 + (k + 0.93) * (x1 - cx0 - 0.1) / 3, y1 - 0.15, (170, 205, 220), em=(150, 200, 225), ema=0.6)
        for k in range(8): c.fill(cx0 + 0.06, y0 + 0.2 + k * 0.2, x1 - 0.08, y0 + 0.3 + k * 0.2, R.choice([(220, 60, 50), (60, 130, 210), (240, 180, 40), (80, 190, 110)]), a=0.55)
        c.fill(x0 + 0.06, y0 + 0.04, x0 + w * 0.6, y0 + h * 0.34, (150, 120, 80)); c.noise_mod(x0 + 0.06, y0 + 0.04, x0 + w * 0.6, y0 + h * 0.34, 0.2, 3)   # crates
        for k in range(5): c.fill(x0 + 0.1 + k * 0.28, y0 + h * 0.14, x0 + 0.34 + k * 0.28, y0 + h * 0.3, R.choice([(220, 70, 40), (230, 190, 50), (90, 160, 70), (180, 60, 90)]))
        neon(c, 'BEER', x0 + 0.1, y1 - 0.5, x0 + 0.85, y1 - 0.08, (255, 60, 50), 'bebas')
        sticker(c, x0 + w * 0.52, y0 + 0.4, (230, 190, 40)); sticker(c, x0 + w * 0.58, y0 + 0.45, (60, 120, 210))
    elif typ == 'check':
        interior(c, g, (86, 110, 96), (50, 66, 56), (110, 150, 120), (60, 90, 70), 0.9)
        c.fill(x0 + 0.06, y0 + 0.04, x1 - 0.06, y0 + 0.5, (60, 64, 60))
        for k in range(2):
            wx = x0 + 0.3 + k * (w * 0.46)
            c.fill(wx, y0 + 0.5, wx + w * 0.36, y1 - 0.5, (12, 18, 14), em=(170, 210, 170), ema=0.5); c.bevel(wx, y0 + 0.5, wx + w * 0.36, y1 - 0.5, 0.2, 0.3, 0.03)
            c.fill(wx + w * 0.12, y0 + 0.5, wx + w * 0.24, y0 + 0.58, (170, 172, 168))
        neon(c, 'CHECKS CASHED', x0 + 0.2, y1 - 0.46, x1 - 0.2, y1 - 0.06, (140, 255, 120), 'bebas')
        neon(c, 'MONEY ORDERS • BILLS', x0 + 0.6, y0 + 0.07, x1 - 0.6, y0 + 0.28, (255, 230, 90), 'bebas', 1.2)
    elif typ == 'chinese':
        interior(c, g, (120, 100, 80), (76, 60, 50), (210, 170, 110), (150, 100, 60))
        c.fill(x0 + 0.05, y0 + 0.05, x1 - 0.05, y0 + 0.48, (150, 40, 30)); c.bevel(x0 + 0.05, y0 + 0.05, x1 - 0.05, y0 + 0.48, 0.15, 0.3, 0.03)
        for k in range(5):                          # lit photo menu boards
            bx = x0 + 0.1 + k * (w - 0.2) / 5
            c.fill(bx, y0 + h * 0.4, bx + (w - 0.2) / 5 - 0.05, y1 - 0.2, (24, 22, 20), em=(210, 190, 150), ema=0.8)
            for q in range(R.randint(2, 4)): c.fill(bx + 0.04 + (q % 2) * 0.22, y0 + h * 0.46 + (q // 2) * 0.32, bx + 0.22 + (q % 2) * 0.22, y0 + h * 0.46 + (q // 2) * 0.32 + 0.24, R.choice([(220, 140, 50), (200, 60, 40), (120, 160, 70), (230, 200, 110)]), em=(150, 90, 40), ema=0.7)
        for lx in (x0 + 0.3, x1 - 0.3):         # red lanterns
            c.layer(lambda d, X, Y, lx=lx: d.ellipse([X(lx - 0.13), Y(y1 - 0.18), X(lx + 0.13), Y(y1 - 0.62)], fill=(210, 30, 30, 255)), em=(255, 70, 40), ema=0.95, glow=1.5)
        open_sign(c, x0 + w * 0.42, y1 - 0.2, (255, 70, 50))
    elif typ == 'laundry':
        interior(c, g, (150, 160, 165), (110, 118, 122), (210, 225, 235), (150, 170, 190))
        n = 4; ww = (w - 0.3) / n
        for k in range(n):
            bx = x0 + 0.1 + k * (ww + 0.03)
            c.fill(bx, y0 + 0.04, bx + ww, y0 + h * 0.58, (214, 216, 218)); c.bevel(bx, y0 + 0.04, bx + ww, y0 + h * 0.58, 0.2, 0.3, 0.03)
            cx, cy, r = bx + ww / 2, y0 + h * 0.3, ww * 0.34
            c.layer(lambda d, X, Y, cx=cx, cy=cy, r=r: (d.ellipse([X(cx - r), Y(cy + r), X(cx + r), Y(cy - r)], fill=(60, 80, 100, 255), outline=(150, 154, 158, 255), width=2),
                                                            d.ellipse([X(cx - r * 0.7), Y(cy + r * 0.7), X(cx + r * 0.7), Y(cy - r * 0.7)], fill=(110, 150, 190, 255))), em=(120, 170, 215), ema=0.65)
            c.fill(bx + 0.03, y0 + h * 0.5, bx + ww - 0.03, y0 + h * 0.56, (60, 60, 64))
        c.fill(x0 + 0.1, y0 + h * 0.66, x1 - 0.1, y0 + h * 0.7, (190, 190, 184))
        c.text('WASH • DRY • FOLD', x0 + 0.3, y1 - 0.45, x1 - 0.3, y1 - 0.12, 'bebas', (240, 240, 240), a=0.85)
    elif typ == 'barber':
        interior(c, g, (120, 110, 100), (80, 70, 64), (220, 200, 170), (150, 120, 90))
        c.fill(x0 + 0.1, y0 + h * 0.3, x1 - 0.1, y1 - 0.15, (180, 200, 210), em=(160, 180, 195), ema=0.6)           # mirror wall
        c.mul(x0 + 0.1, y0 + h * 0.3, x1 - 0.1, y1 - 0.15, 0.9)
        for k in range(2):
            cx = x0 + w * (0.28 + 0.38 * k)
            c.fill(cx - 0.22, y0 + 0.05, cx + 0.22, y0 + h * 0.45, (130, 30, 30)); c.bevel(cx - 0.22, y0 + 0.05, cx + 0.22, y0 + h * 0.45, 0.15, 0.3, 0.03)
            c.fill(cx - 0.12, y0 + h * 0.45, cx + 0.12, y0 + h * 0.62, (30, 28, 30))                   # head silhouette
            c.fill(cx - 0.05, y0 + 0.05, cx + 0.05, y0 - 0.0 + 0.12, (60, 60, 60))
        c.text('WALK-INS WELCOME', x0 + 0.25, y0 + 0.08, x1 - 0.25, y0 + 0.28, 'bebas', (240, 240, 235), a=0.7)
    elif typ == 'pawn':
        interior(c, g, (104, 84, 60), (60, 48, 36), (200, 160, 100), (120, 90, 56))
        c.fill(x0 + 0.08, y0 + 0.05, x1 - 0.08, y0 + 0.55, (50, 44, 38)); c.fill(x0 + 0.1, y0 + 0.1, x1 - 0.1, y0 + 0.5, (30, 34, 40), em=(160, 170, 150), ema=0.55)
        for k in range(10): c.fill(x0 + 0.2 + k * 0.28, y0 + 0.14, x0 + 0.3 + k * 0.28, y0 + 0.24, R.choice([(230, 200, 80), (220, 220, 230), (120, 160, 230)]), em=(160, 150, 80), ema=0.7)
        for k in range(3):                        # guitars + TVs
            gx = x0 + 0.25 + k * 0.32
            c.layer(lambda d, X, Y, gx=gx: (d.ellipse([X(gx - 0.09), Y(y0 + 1.1), X(gx + 0.09), Y(y0 + 0.82)], fill=(150, 80, 40, 255)), d.line([(X(gx), Y(y0 + 1.1)), (X(gx), Y(y1 - 0.2))], fill=(60, 40, 30, 255), width=3)))
        for k in range(2):
            tx = x0 + w * (0.55 + 0.2 * k); c.fill(tx, y0 + 0.65, tx + 0.45, y0 + 1.05, (20, 22, 24), em=(90, 120, 160), ema=0.7)
        neon(c, 'WE BUY GOLD', x0 + 0.2, y1 - 0.42, x0 + 1.5, y1 - 0.08, (255, 220, 60), 'bebas'); neon(c, 'PAWN', x0 + w * 0.6, y1 - 0.5, x1 - 0.15, y1 - 0.06, (255, 70, 60), 'anton')
    elif typ == 'phone':
        interior(c, g, (70, 74, 96), (40, 42, 60), (130, 130, 190), (70, 70, 120))
        for r_ in range(4):
            for q in range(9):
                c.fill(x0 + 0.1 + q * (w - 0.2) / 9, y0 + 0.2 + r_ * 0.3, x0 + 0.1 + (q + 0.7) * (w - 0.2) / 9, y0 + 0.4 + r_ * 0.3, R.choice([(20, 22, 26), (230, 230, 235), (200, 60, 90), (60, 120, 220), (230, 180, 40)]), em=(80, 90, 120), ema=0.5)
        neon(c, 'UNLOCK • REPAIR', x0 + 0.2, y1 - 0.5, x1 - 0.2, y1 - 0.08, (255, 80, 220), 'bebas')
        neon(c, 'ACCESSORIES', x0 + 0.5, y0 + 0.02, x1 - 0.5, y0 + 0.2, (80, 240, 255), 'bebas', 1.2)
    elif typ == 'pizza':
        interior(c, g, (150, 110, 70), (90, 64, 44), (230, 170, 90), (160, 100, 50))
        c.fill(x0 + 0.06, y0 + 0.05, x1 - 0.06, y0 + 0.5, (170, 60, 40)); c.bevel(x0 + 0.06, y0 + 0.05, x1 - 0.06, y0 + 0.5, 0.15, 0.3, 0.03)
        for k in range(4):
            cx = x0 + 0.5 + k * (w - 0.9) / 3; c.layer(lambda d, X, Y, cx=cx: d.pieslice([X(cx - 0.3), Y(y0 + 0.95), X(cx + 0.3), Y(y0 + 0.35)], 200, 340, fill=(230, 180, 70, 255)))
        c.fill(x0 + 0.1, y0 + h * 0.55, x1 - 0.1, y1 - 0.1, (30, 26, 22), em=(200, 160, 100), ema=0.7)
        for k in range(4): c.fill(x0 + 0.2 + k * (w - 0.4) / 4, y0 + h * 0.6, x0 + 0.1 + (k + 0.9) * (w - 0.4) / 4, y1 - 0.2, R.choice([(220, 150, 60), (200, 60, 40), (240, 220, 140)]), em=(150, 90, 40), ema=0.7)
        neon(c, 'SLICES', x0 + 0.15, y1 - 0.15 - 0.3, x0 + 1.3, y1 - 0.08, (255, 90, 50), 'bebas')
    elif typ == 'hair':
        interior(c, g, (150, 100, 130), (90, 60, 82), (230, 150, 200), (150, 90, 130))
        for k in range(5):
            hx = x0 + 0.3 + k * (w - 0.6) / 4
            c.layer(lambda d, X, Y, hx=hx, k=k: (d.ellipse([X(hx - 0.14), Y(y0 + 1.0), X(hx + 0.14), Y(y0 + 0.62)], fill=(214, 170, 140, 255)),
                                                 d.pieslice([X(hx - 0.2), Y(y0 + 1.15), X(hx + 0.2), Y(y0 + 0.6)], 180, 360, fill=[(30, 20, 20, 255), (140, 50, 40, 255), (200, 170, 60, 255), (30, 20, 30, 255), (90, 40, 120, 255)][k])), em=(80, 50, 60), ema=0.5)
            c.fill(hx - 0.05, y0 + 0.05, hx + 0.05, y0 + 0.62, (214, 170, 140)); c.fill(hx - 0.16, y0 + 0.05, hx + 0.16, y0 + 0.09, (60, 50, 50))
        neon(c, 'BRAIDS • WEAVES', x0 + 0.2, y1 - 0.5, x1 - 0.2, y1 - 0.08, (255, 120, 210), 'pacifico')
    elif typ == 'smoke':
        interior(c, g, (80, 60, 110), (40, 30, 62), (150, 90, 220), (80, 50, 130))
        for r_ in range(3):
            c.fill(x0 + 0.08, y0 + 0.2 + r_ * 0.45, x1 - 0.08, y0 + 0.24 + r_ * 0.45, (170, 170, 176))
            for q in range(14): c.fill(x0 + 0.14 + q * (w - 0.3) / 14, y0 + 0.24 + r_ * 0.45, x0 + 0.17 + q * (w - 0.3) / 14, y0 + 0.5 + r_ * 0.45, R.choice([(90, 200, 220), (220, 80, 190), (120, 220, 120), (240, 200, 60)]), em=(70, 70, 90), ema=0.6)
        neon(c, 'SMOKE SHOP', x0 + 0.2, y1 - 0.5, x1 - 0.2, y1 - 0.1, (190, 110, 255), 'bungee')
    elif typ == 'dollar':
        interior(c, g, (200, 196, 170), (140, 134, 110), (240, 230, 190), (190, 180, 130))
        _rand_boxes(c, x0 + 0.05, y0 + 0.1, x1 - 0.05, y1 - 0.5, 5, [(230, 60, 50), (250, 220, 50), (60, 150, 230), (255, 255, 255), (80, 200, 100), (255, 140, 40), (200, 90, 200)], 0.45, 0.1, 0.22)
        c.fill(x0 + 0.1, y1 - 0.45, x1 - 0.1, y1 - 0.1, (250, 220, 30), em=(220, 190, 30), ema=0.9)
        c.text('EVERYTHING $1.25', x0 + 0.15, y1 - 0.42, x1 - 0.15, y1 - 0.13, 'anton', (200, 20, 20), em=(160, 20, 20), ema=0.6)
    elif typ == 'office':
        interior(c, g, (120, 130, 140), (70, 78, 86), (170, 190, 200), (100, 115, 128))
        for k in range(14): c.fill(x0 + 0.04, y0 + 0.1 + k * (h - 0.2) / 14, x1 - 0.04, y0 + 0.1 + (k + 0.4) * (h - 0.2) / 14, (200, 200, 190), a=0.7)
        for k in range(3): poster(c, x0 + 0.2 + k * 0.9, y0 + 0.5, x0 + 0.8 + k * 0.9, y0 + 1.3)
        neon(c, 'WALK-INS WELCOME', x0 + 0.3, y0 + 0.08, x1 - 0.3, y0 + 0.3, (255, 240, 200), 'bebas', 1.0)
    elif typ == 'seafood':
        interior(c, g, (130, 150, 150), (84, 100, 100), (200, 225, 225), (130, 160, 160))
        for k in range(3): c.fill(x0 + 0.15 + k * (w - 0.3) / 3, y0 + 0.08, x0 + 0.05 + (k + 0.92) * (w - 0.3) / 3, y0 + 0.62, (210, 225, 230), em=(180, 210, 220), ema=0.7)
        for k in range(5): c.fill(x0 + 0.2 + k * (w - 0.4) / 5, y0 + h * 0.5, x0 + 0.1 + (k + 0.9) * (w - 0.4) / 5, y1 - 0.15, (24, 28, 30), em=(200, 215, 190), ema=0.7)
        neon(c, 'FRESH FISH', x0 + 0.3, y1 - 0.12 - 0.34, x1 - 0.3, y1 - 0.06, (90, 200, 255), 'bebas')
    elif typ == 'vacant':
        interior(c, g, (36, 38, 42), (22, 22, 26), (0, 0, 0), (0, 0, 0), 0.0)
        c.fill(x0, y0, x1, y1, (200, 200, 190), a=0.28)         # soaped / papered glass
        c.fill(x0 + w * 0.25, y0 + h * 0.3, x0 + w * 0.55, y0 + h * 0.8, (230, 228, 216)); c.fill(x0 + w * 0.28, y0 + h * 0.62, x0 + w * 0.52, y0 + h * 0.76, (190, 40, 36))
        c.text('FOR LEASE', x0 + w * 0.28, y0 + h * 0.62, x0 + w * 0.52, y0 + h * 0.76, 'lib', (240, 240, 235), pad=0.12)
        for k in range(5): c.fill(x0 + w * 0.3, y0 + h * 0.58 - k * 0.07, x0 + w * (0.3 + R.uniform(0.12, 0.22)), y0 + h * 0.6 - k * 0.07, (70, 70, 66))
        for k in range(R.randint(3, 6)): poster(c, x0 + R.uniform(0.05, w - 0.5), y0 + R.uniform(0.1, h - 0.5), 0, 0) if False else None
    elif typ == 'church':
        interior(c, g, (130, 110, 90), (90, 72, 60), (190, 150, 100), (130, 100, 70))
        for sx_ in (x0, x1 - w * 0.36):
            c.fill(sx_, y0 + 0.1, sx_ + w * 0.36, y1, (110, 30, 40)); [c.mul(sx_ + f * w * 0.036, y0 + 0.1, sx_ + f * w * 0.036 + w * 0.018, y1, 0.8) for f in range(10)]
        c.text('SERVICES SUN 11AM • WED 7PM', x0 + 0.5, y0 + 0.1, x1 - 0.5, y0 + 0.34, 'lib', (240, 236, 220), a=0.85)
    elif typ == 'autoparts':
        interior(c, g, (160, 150, 130), (100, 92, 80), (230, 215, 170), (150, 130, 90))
        for k in range(5): c.layer(lambda d, X, Y, k=k: (d.ellipse([X(x0 + 0.2 + k * 0.5), Y(y0 + 0.75), X(x0 + 0.6 + k * 0.5), Y(y0 + 0.1)], fill=(24, 24, 26, 255)), d.ellipse([X(x0 + 0.32 + k * 0.5), Y(y0 + 0.63), X(x0 + 0.48 + k * 0.5), Y(y0 + 0.22)], fill=(150, 150, 154, 255))))
        _rand_boxes(c, x1 - 1.4, y0 + 0.1, x1 - 0.08, y1 - 0.25, 4, [(220, 40, 40), (250, 200, 40), (40, 90, 200), (240, 240, 240)], 0.4)
    else:
        interior(c, g, (110, 110, 100), (70, 70, 64), (180, 175, 150), (110, 105, 90))

# -------------------------------------------------------------------- gates / grilles / awnings
def gate_slats(c, x0, y0, x1, y1, col, wear=0.4):
    c.fill(x0, y0, x1, y1, col)
    sy, sx = c.sl(x0, y0, x1, y1)
    h, w = sy.stop - sy.start, sx.stop - sx.start
    if h < 4 or w < 4: return
    k = max(2, int(c.ppm * 0.07))
    yy = np.arange(h)[:, None]
    ph = (yy % (k * 2)) / (k * 2)
    L = np.where(ph < 0.25, 1.22, np.where(ph < 0.5, 1.0, np.where(ph < 0.75, 0.78, 0.92))).astype(np.float32)
    c.rgb[sy, sx] *= L[..., None]
    c.noise_mod(x0, y0, x1, y1, 0.10, 4)
    n = fbm(c.rng, h, w, 14 * SS / 2, 3); rust = np.clip((n - 0.62) * 3.0, 0, 1) * wear
    c.rgb[sy, sx] = c.rgb[sy, sx] * (1 - rust[..., None]) + C((120, 70, 40))[None, None, :] * rust[..., None] * 0.9 * c.rgb[sy, sx].mean()
    c.em[sy, sx] = 0; c.mk[sy, sx] = 0
    c.mul(x0, y0, x0 + 0.05, y1, 0.6); c.mul(x1 - 0.05, y0, x1, y1, 0.6)          # side tracks

def grille(c, x0, y0, x1, y1, col=(70, 72, 74)):
    def f(d, X, Y):
        n = int((x1 - x0) / 0.14)
        for i in range(-int((y1 - y0) / 0.14) - 1, n + 1):
            xa = x0 + i * 0.14
            d.line([(X(max(x0, xa)), Y(y0 + max(0, (x0 - xa)))), (X(min(x1, xa + (y1 - y0))), Y(min(y1, y0 + (y1 - y0) + 0 if False else y0 + (x1 - xa) if xa + (y1 - y0) > x1 else y1)))], fill=col + (235,), width=2)
            d.line([(X(max(x0, xa)), Y(y1 - max(0, (x0 - xa)))), (X(min(x1, xa + (y1 - y0))), Y(max(y0, y1 - (x1 - xa) if xa + (y1 - y0) > x1 else y0)))], fill=col + (235,), width=2)
    c.layer(f)
    c.fill(x0, y1 - 0.05, x1, y1, shade(col, 0.8)); c.fill(x0, y0, x1, y0 + 0.05, shade(col, 0.8))

def awning(c, x0, x1, ytop, ydrop, cols, text=None, stripe=0.15, fnt='lib', tcol=(240, 240, 240)):
    """sloped striped canvas seen from the front + scalloped valance; baked shadow beneath"""
    n = int((x1 - x0) / stripe) + 1
    # shadow cast on the wall/window below
    sy, sx = c.sl(x0, ytop - ydrop - 0.7, x1, ytop - ydrop)
    hh = sy.stop - sy.start
    if hh > 0: c.rgb[sy, sx] *= np.linspace(0.55, 1.0, hh, dtype=np.float32)[::-1][:, None, None][::-1] if False else np.linspace(1.0, 0.55, hh, dtype=np.float32)[:, None, None][::-1]
    for i in range(n):
        xa = x0 + i * stripe; xb = min(x1, xa + stripe)
        col = cols[i % len(cols)]
        c.fill(xa, ytop - ydrop * 0.62, xb, ytop, c.vgrad(xa, ytop - ydrop * 0.62, xb, ytop, shade(col, 1.12), shade(col, 0.95)))
        c.fill(xa, ytop - ydrop, xb, ytop - ydrop * 0.62, c.vgrad(xa, ytop - ydrop, xb, ytop - ydrop * 0.62, shade(col, 0.82), shade(col, 0.95)))   # valance
        c.mul(xa, ytop - ydrop, xa + 0.012, ytop, 0.75)
    c.noise_mod(x0, ytop - ydrop, x1, ytop, 0.06, 3)
    c.mul(x0, ytop - ydrop * 0.64, x1, ytop - ydrop * 0.6, 0.6)
    def f(d, X, Y):                                               # scalloped hem
        sc = (x1 - x0) / max(1, int((x1 - x0) / 0.3))
        for i in range(int((x1 - x0) / sc) + 1):
            xa = x0 + i * sc
            d.pieslice([X(xa), Y(ytop - ydrop + 0.1), X(min(x1, xa + sc)), Y(ytop - ydrop - 0.1)], 0, 180, fill=(18, 16, 16, 120))
    c.layer(f)
    if text: c.text(text, x0 + 0.2, ytop - ydrop + 0.04, x1 - 0.2, ytop - ydrop * 0.64, fnt, tcol, pad=0.1, a=0.95)
    c.mul(x0, ytop - ydrop - 0.04, x1, ytop - ydrop, 0.6)

def sign_band(c, spec, y0=2.68, y1=3.68):
    st = spec.get('sign', 'box'); R = c.R
    x0, x1 = spec.get('sign_x0', 0.1), c.Wm - 0.1
    nb = spec.get('narrow')            # t111u: narrow box sign at the left end of the band (K&A corner)
    if nb:
        c.fill(0.08, y0 - 0.1, 0.72, y1 + 0.25, nb['bg'], em=shade(nb['bg'], 0.85), ema=1.0); c.bevel(0.08, y0 - 0.1, 0.72, y1 + 0.25, 0.16, 0.3, 0.03)
        c.text(nb['text'], 0.14, y0 + 0.0, 0.66, y1 + 0.15, nb.get('font', 'anton'), nb['fg'], em=nb['fg'], ema=1.0, pad=0.04, glow=1.4)
    bg = spec.get('sign_bg', (30, 90, 170)); fg = spec.get('sign_fg', (250, 250, 250)); fnt = spec.get('font', 'anton'); name = spec['name']
    if st == 'none': return
    if st == 'box':
        c.fill(x0, y0, x1, y1, bg, em=shade(bg, 0.85), ema=1.0); c.bevel(x0, y0, x1, y1, 0.16, 0.3, 0.035)
        bc = spec.get('border', None)
        if bc: c.fill(x0 + 0.06, y0 + 0.06, x1 - 0.06, y1 - 0.06, bc, a=0.0); 
        c.layer(lambda d, X, Y: d.rectangle([X(x0 + 0.07), Y(y1 - 0.07), X(x1 - 0.07), Y(y0 + 0.07)], outline=tuple(bc if bc else shade(fg, 0.9)) + (190,), width=2))
        sub = spec.get('sub')
        if sub:
            c.text(name, x0 + 0.12, y0 + 0.32, x1 - 0.12, y1 - 0.05, fnt, fg, em=fg, ema=1.0, pad=0.02, glow=1.6)
            c.text(sub, x0 + 0.4, y0 + 0.07, x1 - 0.4, y0 + 0.32, spec.get('subfont', 'bebas'), spec.get('sub_fg', fg), em=spec.get('sub_fg', fg), ema=0.8, pad=0.05)
        else:
            c.text(name, x0 + 0.12, y0 + 0.05, x1 - 0.12, y1 - 0.05, fnt, fg, em=fg, ema=1.0, pad=0.04, glow=1.6)
    elif st == 'channel':
        c.fill(x0, y0, x1, y1, spec.get('sign_bg', (22, 22, 26))); c.bevel(x0, y0, x1, y1, 0.1, 0.3, 0.03); c.noise_mod(x0, y0, x1, y1, 0.05, 3)
        c.text(name, x0 + 0.2, y0 + 0.08, x1 - 0.2, y1 - 0.08, fnt, shade(fg, 0.85), em=fg, ema=1.0, glow=2.0, pad=0.05, stroke=1, stroke_col=shade(fg, 0.4))
    elif st == 'painted':
        c.text(name, x0 + 0.1, y0 + 0.06, x1 - 0.1, y1 - 0.02, fnt, fg, pad=0.05, stroke=2, stroke_col=spec.get('outline', (30, 30, 30)), a=0.93)
        if spec.get('sub'): c.text(spec['sub'], x0 + 0.5, y0 - 0.2, x1 - 0.5, y0 + 0.05, 'bebas', fg, a=0.9)
    elif st == 'banner':        # vinyl banner on the wall
        c.fill(x0 + 0.15, y0 + 0.06, x1 - 0.15, y1 - 0.04, bg); c.noise_mod(x0, y0, x1, y1, 0.05, 4)
        for gx in (x0 + 0.2, x1 - 0.2):
            c.fill(gx - 0.03, y0 + 0.02, gx + 0.03, y0 + 0.1, (60, 60, 60)); c.fill(gx - 0.03, y1 - 0.1, gx + 0.03, y1 - 0.02, (60, 60, 60))
        c.text(name, x0 + 0.3, y0 + 0.1, x1 - 0.3, y1 - 0.1, fnt, fg, em=None, pad=0.05)
    if st in ('box', 'channel'):
        for lx in (1.0, 3.8):             # gooseneck lamps over the sign + the glow they throw
            c.fill(lx - 0.025, y1, lx + 0.025, y1 + 0.12, (30, 30, 30)); c.fill(lx - 0.1, y1 + 0.1, lx + 0.1, y1 + 0.16, (36, 36, 34), em=(255, 220, 150), ema=0.9)
            sy, sx = c.sl(lx - 0.8, y1, lx + 0.8, y1 + 0.9)
            hh, ww = sy.stop - sy.start, sx.stop - sx.start
            if hh > 3 and ww > 3:
                yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32); d = np.sqrt(((yy - 0) / hh) ** 2 + ((xx - ww / 2) / (ww / 2)) ** 2); g = np.clip(1 - d, 0, 1) ** 1.5
                c.rgb[sy, sx] *= (1 + g[..., None] * np.array([0.5, 0.36, 0.14], np.float32))

def store_door(c, spec):
    R = c.R; col = spec.get('door_col', (60, 66, 72)); x0, x1 = DX0, DX1
    c.fill(x0 - 0.06, 0.0, x1 + 0.06, 2.62, (44, 44, 46)); c.bevel(x0 - 0.06, 0, x1 + 0.06, 2.62, 0.14, 0.28, 0.03)
    c.fill(x0 + 0.05, 0.1, x1 - 0.05, 2.5, (30, 36, 42), em=spec.get('wincol', (190, 170, 120)) if not spec.get('dark') else None, ema=0.55)
    c.fill(x0 + 0.05, 0.1, x1 - 0.05, 2.5, c.vgrad(x0 + 0.05, 0.1, x1 - 0.05, 2.5, shade(col, 0.6), shade(col, 0.4)), a=0.55)
    c.fill(x0 + 0.05, 0.1, x1 - 0.05, 0.55, col); c.bevel(x0 + 0.05, 0.1, x1 - 0.05, 0.55, 0.14, 0.3, 0.025)
    c.fill(x0 + 0.1, 1.0, x1 - 0.1, 1.1, (190, 190, 186)); c.mul(x0 + 0.1, 1.0, x1 - 0.1, 1.02, 1.3)    # push bar
    if spec.get('door_grate', True):
        for k in range(int(0.9 / 0.1)): c.fill(x0 + 0.08 + k * 0.1, 0.55, x0 + 0.1 + k * 0.1, 2.48, (24, 24, 26), a=0.75)
    if R.random() < 0.7: open_sign(c, x0 + 0.22, 1.7, R.choice([(255, 60, 40), (80, 255, 120), (255, 150, 40)]))
    poster(c, x0 + 0.1, 1.25, x0 + 0.38, 1.6); sticker(c, x1 - 0.22, 1.5, (230, 190, 40))
    c.mul(x0 - 0.06, 0.0, x1 + 0.06, 0.2, 0.75)

def store(idx, H, spec):
    c = Cell(idx, H); R = c.R
    stories = 2 if H < 9 else 3
    wall = spec.get('wall', ('brick', (140, 62, 48)))
    _wall(c, wall)
    trim = spec.get('trim', (206, 200, 186))
    # ---- ground floor: base + piers
    riser = spec.get('riser', ('tile', (30, 34, 36)))
    c.fill(0, 0, c.Wm, 3.6, c.brick((120, 58, 46), 0, 3.6) if False else (60, 56, 52)) if spec.get('dark_base', False) else None
    c.fill(0.0, 0.0, 0.22, 3.6, (36, 34, 34), a=0.0)
    # window glass
    g = (WX0, WY0, WX1, WY1)
    typ = spec.get('type', 'bodega')
    # frame
    fcol = spec.get('frame', (46, 46, 50))
    c.fill(WX0 - 0.08, WY0 - 0.08, WX1 + 0.08, WY1 + 0.08, fcol); c.bevel(WX0 - 0.08, WY0 - 0.08, WX1 + 0.08, WY1 + 0.08, 0.14, 0.3, 0.03)
    display(c, typ, g); vignette(c, g, spec.get('vig', 0.5))
    c.mul(WX0, WY1 - 0.25, WX1, WY1, 0.62)                    # lintel shadow on the interior
    n_mull = R.choice([0, 1, 2]) if spec.get('mullions', True) else 0
    for k in range(1, n_mull + 1): 
        mx = WX0 + k * (WX1 - WX0) / (n_mull + 1); c.fill(mx - 0.03, WY0, mx + 0.03, WY1, fcol); c.mul(mx - 0.03, WY0, mx - 0.01, WY1, 1.4)
    glass_shine(c, WX0, WY0, WX1, WY1)
    if spec.get('plexi', typ in ('check', 'chinese', 'pawn', 'bodega', 'pizza', 'seafood')):
        plexi_scratches(c, WX0, WY0, WX1, WY1); c.fill(WX0, WY0, WX1, WY1, (200, 190, 150), a=0.07)
        c.fill(WX0 + 0.06, 1.05, WX0 + 0.5, 1.12, (150, 150, 140), a=0.0)
    # stall riser under the window
    rk, rc = riser
    if rk == 'tile':
        c.fill(WX0 - 0.08, 0.0, WX1 + 0.08, WY0 - 0.08, rc); c.noise_mod(WX0 - 0.08, 0.0, WX1 + 0.08, WY0 - 0.08, 0.1, 3)
        for k in range(int((WX1 - WX0) / 0.2)): c.mul(WX0 + k * 0.2, 0.0, WX0 + k * 0.2 + 0.012, WY0 - 0.08, 0.6)
        for k in range(3): c.mul(WX0 - 0.08, k * 0.18, WX1 + 0.08, k * 0.18 + 0.012, 0.6)
        c.mul(WX0 - 0.08, WY0 - 0.2, WX1 + 0.08, WY0 - 0.08, 1.25)
    elif rk == 'brick':
        c.brick(rc, 0.0, WY0 - 0.08, x0=WX0 - 0.08, x1=WX1 + 0.08)
    elif rk == 'panel':
        c.fill(WX0 - 0.08, 0.0, WX1 + 0.08, WY0 - 0.08, rc); c.bevel(WX0 - 0.08, 0.0, WX1 + 0.08, WY0 - 0.08, 0.14, 0.3, 0.03); c.noise_mod(WX0, 0, WX1, WY0, 0.1, 3)
    # gate
    gs = spec.get('gate', 'up'); gc = spec.get('gate_col', (120, 124, 126))
    if gs in ('half', 'down'):
        top = WY1 + 0.12; bot = (WY0 - 0.25) if gs == 'down' else (WY1 - spec.get('gate_drop', 1.05))
        gate_slats(c, 0.12, bot, 3.46, top, gc, wear=spec.get('wear', 0.5))
        c.fill(0.12, bot - 0.06, 3.46, bot, shade(gc, 0.55)); c.mul(0.12, bot - 0.06, 3.46, bot - 0.04, 1.3)
        c.fill(1.7, bot + 0.2, 1.85, bot + 0.32, (170, 150, 60)); c.fill(1.74, bot + 0.1, 1.82, bot + 0.2, (40, 40, 40))     # padlock
        if gs == 'down' and R.random() < 0.8: graffiti_tag(c, R.uniform(0.3, 1.2), 0.9, R.uniform(2.0, 3.2), 1.7, R.choice([(40, 180, 230), (240, 220, 50), (240, 240, 240), (230, 70, 70), (70, 210, 110)]))
        if gs == 'down':
            c.fill(0.0, WY1 + 0.12, c.Wm, WY1 + 0.16, (0, 0, 0), a=0.0)
    elif gs == 'grille':
        grille(c, WX0 - 0.05, WY0, WX1 + 0.05, WY1, spec.get('grille_col', (60, 62, 64)))
    if gs != 'none':    # gate housing box
        c.fill(0.12, WY1 + 0.12, 3.46, WY1 + 0.3, shade(gc, 0.62)); c.bevel(0.12, WY1 + 0.12, 3.46, WY1 + 0.3, 0.14, 0.3, 0.03)
    # door + door gate
    if spec.get('door_style', 'glass') == 'gate':
        c.fill(DX0 - 0.06, 0, DX1 + 0.06, 2.62, gc); gate_slats(c, DX0 - 0.04, 0.0, DX1 + 0.04, 2.6, gc)
    else:
        store_door(c, spec)
    # sign
    sign_band(c, spec)
    # awning over the window
    aw = spec.get('awning')
    if aw:
        awning(c, aw.get('x0', 0.05), aw.get('x1', c.Wm - 0.05), aw.get('top', 2.68), aw.get('drop', 0.7), aw['cols'], aw.get('text'), aw.get('stripe', 0.15), aw.get('font', 'lib'), aw.get('tcol', (240, 240, 240)))
        if aw.get('slope_text'):      # t111u: big name across the sloped canvas (K&A RESTAURANT)
            tp, dr = aw.get('top', 2.68), aw.get('drop', 0.7)
            c.text(aw['slope_text'], aw.get('x0', 0.05) + 0.2, tp - dr * 0.6, aw.get('x1', c.Wm - 0.05) - 0.2, tp - 0.06, aw.get('sfont', 'anton'), aw.get('tcol', (240, 240, 240)), em=aw.get('tcol', (240, 240, 240)), ema=0.55, pad=0.03)
    # side pier extras
    if spec.get('pole'):   # barber pole
        px_ = 0.075
        c.fill(px_ - 0.04, 1.55, px_ + 0.1, 2.35, (230, 230, 230), em=(210, 210, 210), ema=0.9)
        for k in range(7):
            y_ = 1.55 + k * 0.115; c.layer(lambda d, X, Y, y_=y_: d.polygon([(X(px_ - 0.04), Y(y_)), (X(px_ + 0.1), Y(y_ + 0.07)), (X(px_ + 0.1), Y(y_ + 0.115)), (X(px_ - 0.04), Y(y_ + 0.045))], fill=(200, 30, 40, 255)), em=(220, 40, 50), ema=0.9)
    # upper floors
    ccols = [(190, 70, 60), (200, 190, 140), (90, 120, 160), (210, 200, 200), (160, 120, 80)]
    o2 = spec.get('oriel2')            # t111u: pale green 2-storey oriel over the upper floors (K&A corner)
    if o2:
        from facade_houses import oriel
        oriel(c, 1.0, 4.35, 2.8, 1.9, o2, R.random() < 0.6); oriel(c, 1.0, 7.35, 2.8, 1.9, o2, R.random() < 0.6)
        c.fill(0.72, 6.4, 4.08, 7.05, shade(o2, 0.9)); c.bevel(0.72, 6.4, 4.08, 7.05, 0.2, 0.3, 0.03)
    for k in range(1, stories if not o2 else 1):
        y = 0.9 + k * 3.0 + 0.6
        for x in (0.45, c.Wm - 1.75):
            r = R.random(); stt = 'dark'
            if r < spec.get('p_on', 0.5): stt = R.choice(['lit', 'curtain_lit', 'blinds_lit', 'lit', 'curtain_lit', 'blinds_lit', 'tv'])
            elif r < 0.85: stt = R.choice(['blinds', 'dark', 'curtain'])
            window(c, x, y, 1.3, 1.75, trim=trim, state=stt, curtain=R.choice(ccols) if 'curtain' in stt else None, ac=R.random() < 0.4, munt=spec.get('munt', 2), bars=spec.get('upper_bars', False),
                   boarded=spec.get('upper_boarded', False) and R.random() < 0.6, broken=spec.get('upper_broken', False) and R.random() < 0.6)
    cornice(c, spec.get('cornice', 'bracket'), shade(trim, 0.84), shade(trim, 1.0))
    # extras
    for e in spec.get('extras', ()):
        if e == 'cam': c.fill(0.2, 3.62, 0.5, 3.78, (30, 30, 32)); c.fill(0.45, 3.65, 0.52, 3.72, (200, 40, 40), em=(200, 30, 30))
        if e == 'tag': graffiti_tag(c, R.uniform(0.1, 1.6), 0.7, R.uniform(2.2, 3.2), 1.1, R.choice([(40, 180, 230), (240, 220, 50), (240, 240, 240), (230, 70, 70)]))
        if e == 'wires': wires(c, 3)
        if e == 'downspout': downspout(c, 0.02, shade(trim, 0.7), 0.6)
    c.finish(grime=spec.get('grime', 1.1), soot=spec.get('soot', 0.0))
    return c
