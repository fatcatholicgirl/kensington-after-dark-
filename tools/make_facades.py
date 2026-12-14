"""AF-7 1A.2/1A.3: pixel-art Philly rowhouse facade atlas (8x4 cells of 96x192) + emission map + small textures.
1A.3: Kensington grime - dirt/soot streaks, faded paint, more boarded / sealed / burned houses, blinds + dark windows
(dimmer warm window light), bulletproof-plexi corner stores with bright signs (check cashing, laundromat, Chinese take-out, beer deli...).
Writes assets/kad/facade_atlas.png, facade_emis.png, crosswalk.png, awning_*.png, data/facades.json"""
import json, random
from PIL import Image, ImageDraw, ImageFont
R = random.Random(7)
CW, CH = 96, 192
atlas = Image.new('RGB', (CW * 8, CH * 4), (60, 40, 35))
emis = Image.new('RGB', (CW * 8, CH * 4), (0, 0, 0))
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'

def jit(c, k=10): return tuple(max(0, min(255, v + R.randint(-k, k))) for v in c)

class Cell:
    def __init__(s, idx, H, Wm=4.8):
        s.ox, s.oy = (idx % 8) * CW, (idx // 8) * CH
        s.H, s.Wm = H, Wm
        s.d = ImageDraw.Draw(atlas); s.e = ImageDraw.Draw(emis)
    def X(s, m): return s.ox + int(round(m / s.Wm * CW))
    def Y(s, m): return s.oy + int(round((s.H - m) / s.H * CH))
    def rect(s, x0, y0, x1, y1, col, em=None):   # meters, y up
        r = [s.X(x0), s.Y(y1), s.X(x1) - 1, s.Y(y0) - 1]
        if r[2] < r[0] or r[3] < r[1]: return
        s.d.rectangle(r, fill=col)
        if em is not None: s.e.rectangle(r, fill=em)
    def wall(s, style, base):
        x0, y0, x1, y1 = s.ox, s.oy, s.ox + CW, s.oy + CH
        if style == 'brick':
            for yy in range(y0, y1, 3):
                row = (yy - y0) // 3
                for xx in range(x0 - (row % 2) * 3, x1, 6):
                    s.d.rectangle([max(x0, xx), yy, min(x1 - 1, xx + 4), yy + 1], fill=jit(base, 14))
                s.d.line([x0, yy + 2, x1 - 1, yy + 2], fill=tuple(int(v * 0.55 + 40) for v in base))
        elif style == 'formstone':
            s.d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=base)
            for k in range(160):
                xx = R.randint(x0, x1 - 8); yy = R.randint(y0, y1 - 6)
                s.d.rectangle([xx, yy, xx + R.randint(6, 12), yy + R.randint(4, 7)], outline=tuple(v - 28 for v in base), fill=jit(base, 10))
        elif style == 'siding':
            s.d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=base)
            for yy in range(y0, y1, 4): s.d.line([x0, yy, x1 - 1, yy], fill=tuple(v - 30 for v in base))
        elif style == 'painted':
            s.d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=base)
            for yy in range(y0, y1, 3): s.d.line([x0, yy, x1 - 1, yy], fill=tuple(v - 8 for v in base))
    def cornice(s, col=(52, 46, 44), trim=(190, 185, 170)):
        s.rect(0, s.H - 0.55, s.Wm, s.H, col)
        s.rect(0, s.H - 0.62, s.Wm, s.H - 0.55, trim)
        for k in range(int(s.Wm / 0.3)):
            s.rect(k * 0.3 + 0.05, s.H - 0.5, k * 0.3 + 0.17, s.H - 0.38, trim)
    def window(s, x, y, w, h, lit=True, bars=False, ac=False, curtain=None, broken=False, boarded=False, sealed=None):
        s.rect(x - 0.12, y - 0.12, x + w + 0.12, y + h + 0.18, jit((176, 170, 158), 12))      # stone lintel/sill/frame (dirty)
        if sealed == 'block':       # cinder-block sealed (L&I clean & seal)
            s.rect(x, y, x + w, y + h, (128, 126, 120))
            for k in range(int(h / 0.2)):
                s.rect(x, y + k * 0.2, x + w, y + k * 0.2 + 0.03, (96, 94, 90))
                for j in range(4): s.rect(x + (j + 0.5 * (k % 2)) * w / 3.5, y + k * 0.2, x + (j + 0.5 * (k % 2)) * w / 3.5 + 0.03, y + k * 0.2 + 0.2, (96, 94, 90))
            return
        if sealed == 'tin':         # grey sheet metal
            s.rect(x, y, x + w, y + h, (150, 152, 150))
            for k in range(5): s.rect(x + k * w / 5, y, x + k * w / 5 + 0.04, y + h, (110, 112, 112))
            return
        if boarded:
            s.rect(x, y, x + w, y + h, jit((150, 118, 72), 18))
            s.d.line([s.X(x), s.Y(y + h), s.X(x + w), s.Y(y)], fill=(110, 84, 50))
            s.rect(x, y + h * 0.33, x + w, y + h * 0.36, (112, 88, 54))
            return
        glass = (30, 34, 42) if not broken else (14, 14, 16)
        on = lit and not broken and R.random() < 0.55          # half the windows of a lit house stay dark
        warm = R.choice([(150, 104, 56), (128, 96, 60), (170, 120, 64), (90, 96, 120)])   # dim warm, the odd TV-blue
        em = warm if on else None
        s.rect(x, y, x + w, y + h, glass, em)
        if not broken and R.random() < 0.45:                    # blinds (half down, slats)
            bh = h * R.uniform(0.35, 0.95)
            for k in range(int(bh / 0.09)):
                s.rect(x, y + h - k * 0.09 - 0.06, x + w, y + h - k * 0.09, (200, 196, 180), tuple(int(v * 0.45) for v in warm) if on else None)
        elif curtain and not broken:
            s.rect(x, y + h * 0.35, x + w * 0.3, y + h, curtain, (110, 64, 40) if on else None)
            s.rect(x + w * 0.7, y + h * 0.35, x + w, y + h, curtain, (110, 64, 40) if on else None)
        s.rect(x, y + h * 0.48, x + w, y + h * 0.53, (220, 218, 210))               # sash
        s.rect(x + w * 0.48, y, x + w * 0.52, y + h, (220, 218, 210))
        if broken:
            s.d.line([s.X(x + 0.1), s.Y(y + h - 0.1), s.X(x + w * 0.6), s.Y(y + 0.3)], fill=(90, 95, 100))
        if bars:
            for k in range(6): s.rect(x + k * w / 5.5, y, x + k * w / 5.5 + 0.04, y + h, (25, 25, 25))
            s.rect(x, y + h * 0.5, x + w, y + h * 0.5 + 0.04, (25, 25, 25))
        if ac:   # window AC unit sticking out of the lower sash + rust drip below
            s.rect(x + w * 0.15, y - 0.05, x + w * 0.85, y + 0.5, (168, 166, 156)); s.rect(x + w * 0.2, y + 0.08, x + w * 0.8, y + 0.36, (100, 100, 96))
            for k in range(5): s.rect(x + w * 0.22 + k * w * 0.12, y + 0.08, x + w * 0.22 + k * w * 0.12 + 0.03, y + 0.36, (140, 140, 134))
            s.rect(x + w * 0.45, y - 0.6, x + w * 0.5, y - 0.05, (92, 64, 44))
    def door(s, x, w=1.0, h=2.25, col=(70, 40, 30), y0=0.54, boarded=False, lit=False):
        s.rect(x - 0.1, y0, x + w + 0.1, y0 + h + 0.6, (210, 205, 192))                # frame
        s.rect(x, y0 + h + 0.08, x + w, y0 + h + 0.5, (40, 46, 58), (230, 180, 100) if lit else None)   # transom
        if boarded:
            s.rect(x, y0, x + w, y0 + h, (150, 118, 72)); s.d.line([s.X(x), s.Y(y0), s.X(x + w), s.Y(y0 + h)], fill=(110, 84, 50)); return
        s.rect(x, y0, x + w, y0 + h, col)
        s.rect(x + 0.15, y0 + 0.3, x + w - 0.15, y0 + 1.0, tuple(v + 18 for v in col))
        s.rect(x + 0.15, y0 + 1.2, x + w - 0.15, y0 + h - 0.2, tuple(v + 18 for v in col))
        s.rect(x + w - 0.22, y0 + 1.05, x + w - 0.14, y0 + 1.15, (200, 180, 90))
    def graffiti(s, n=6):
        cols = [(40, 160, 220), (230, 60, 70), (250, 250, 250), (60, 200, 90), (240, 200, 40)]
        for k in range(n):
            c = R.choice(cols); x = R.uniform(0.2, s.Wm - 1.2); y = R.uniform(0.3, 2.2)
            pts = [(s.X(x + i * 0.2), s.Y(y + R.uniform(0, 0.5))) for i in range(5)]
            s.d.line(pts, fill=c, width=2)
    def sign(s, text, y0, y1, bg, fg):
        s.rect(0.1, y0, s.Wm - 0.1, y1, bg, tuple(int(v * 0.6) for v in bg))
        r = [s.X(0.1), s.Y(y1), s.X(s.Wm - 0.1), s.Y(y0)]
        fs = 30
        while fs > 6:
            f = ImageFont.truetype(FONT, fs)
            bb = s.d.textbbox((0, 0), text, font=f)
            if bb[2] - bb[0] <= r[2] - r[0] - 4 and bb[3] - bb[1] <= r[3] - r[1] - 2: break
            fs -= 1
        bb = s.d.textbbox((0, 0), text, font=f)
        tx = (r[0] + r[2] - (bb[2] - bb[0])) // 2 - bb[0]; ty = (r[1] + r[3] - (bb[3] - bb[1])) // 2 - bb[1]
        s.d.text((tx, ty), text, font=f, fill=fg); s.e.text((tx, ty), text, font=f, fill=fg)
    def storefront(s, text, bg, fg, grate=0.4):
        s.rect(0, 0, s.Wm, 3.6, (40, 38, 40))
        s.rect(0.2, 0.15, s.Wm - 1.4, 2.7, (50, 70, 80), (150, 138, 100))
        for k in range(4):   # posters
            x = 0.4 + k * 0.7
            s.rect(x, 1.2, x + 0.5, 1.9, jit((200, 60, 60), 60), (120, 70, 50))
        s.rect(0.2, 2.7 - grate * 2.5, s.Wm - 1.4, 2.7, (120, 122, 125))              # roll-down grate
        for yy in range(int((grate * 2.5) / 0.12)): s.rect(0.2, 2.7 - yy * 0.12, s.Wm - 1.4, 2.7 - yy * 0.12 + 0.03, (90, 92, 95))
        s.rect(s.Wm - 1.25, 0.15, s.Wm - 0.25, 2.5, (60, 70, 76), (130, 118, 90))   # door
        s.sign(text, 2.8, 3.55, bg, fg)

def grime(idx, k=1.0, soot=False):
    """dirt splash at the base, streaks under sills, faded patches, soot over openings (burned)"""
    ox, oy = (idx % 8) * CW, (idx // 8) * CH
    px = atlas.load()
    for yy in range(oy, oy + CH):
        h = 1.0 - (yy - oy) / CH                         # 1 at top
        for xx in range(ox, ox + CW):
            r, g, b = px[xx, yy]
            f = 1.0
            if h < 0.16: f *= 0.72 + 0.28 * (h / 0.16) ** 0.6     # ground splash
            n = R.random()
            if n < 0.05 * k: f *= 0.82
            elif n > 1 - 0.03 * k: f *= 1.08
            px[xx, yy] = (int(min(255, r * f)), int(min(255, g * f)), int(min(255, b * f)))
    for i in range(int(14 * k)):                         # vertical streaks
        xx = R.randint(ox, ox + CW - 1); y0 = R.randint(oy + 10, oy + CH - 40); L = R.randint(10, 50)
        for yy in range(y0, min(oy + CH, y0 + L)):
            r, g, b = px[xx, yy]; t = 0.8 + 0.2 * (yy - y0) / L
            px[xx, yy] = (int(r * t), int(g * t), int(b * t))
    if soot:
        for i in range(260):
            xx = R.randint(ox, ox + CW - 1); yy = R.randint(oy, oy + int(CH * 0.75))
            for dx in range(-3, 4):
                for dy in range(-3, 4):
                    if ox <= xx + dx < ox + CW and oy <= yy + dy < oy + CH:
                        r, g, b = px[xx + dx, yy + dy]; px[xx + dx, yy + dy] = (int(r * 0.8), int(g * 0.8), int(b * 0.8))

def rowhouse(idx, H, style, base, door_left, stories, bars=False, ac=0.3, door_col=None):
    c = Cell(idx, H); c.wall(style, base)
    dx = 0.35 if door_left else c.Wm - 1.35
    c.door(dx, col=door_col or jit((70, 40, 30), 30))
    wx = c.Wm - 1.75 if door_left else 0.45
    c.window(wx, 1.2, 1.3, 1.75, bars=bars, curtain=jit((180, 60, 60), 60))
    for st in range(1, stories):
        y = 1.2 + st * 3.0
        for k, x in enumerate([0.45, c.Wm - 1.75]):
            c.window(x, y, 1.3, 1.75, ac=R.random() < ac, curtain=jit((200, 190, 140), 50) if R.random() < 0.6 else None)
    c.cornice()
    grime(idx, 1.0)
    return {'H': H, 'door': (dx + 0.5) / c.Wm, 'kind': 'house'}

def abandoned(idx, H, base, door_left, broken, seal=None, burned=False, notice=True, style='brick'):
    c = Cell(idx, H); c.wall(style, base)
    dx = 0.35 if door_left else c.Wm - 1.35
    c.door(dx, boarded=True)
    wx = c.Wm - 1.75 if door_left else 0.45
    c.window(wx, 1.2, 1.3, 1.75, boarded=not broken and seal is None, broken=broken, lit=False, sealed=seal)
    for x in [0.45, c.Wm - 1.75]:
        c.window(x, 4.2, 1.3, 1.75, boarded=R.random() < 0.6, broken=True, lit=False, sealed=seal if R.random() < 0.7 else None)
    if notice:   # white L&I / NO TRESPASSING notice on the door
        c.rect(dx + 0.2, 1.4, dx + 0.8, 1.9, (225, 222, 210)); c.rect(dx + 0.25, 1.75, dx + 0.75, 1.8, (180, 40, 40))
    c.graffiti(10); c.cornice((40, 36, 34), (120, 115, 105))
    grime(idx, 1.8, soot=burned)
    return {'H': H, 'door': (dx + 0.5) / c.Wm, 'kind': 'abandoned'}

def store(idx, H, text, bg, fg, stories, base, style='brick', closed=False):
    c = Cell(idx, H); c.wall(style, base)
    if closed:     # shutter all the way down, tagged
        c.storefront(text, bg, fg, grate=1.0); c.graffiti(9)
    else:
        c.storefront(text, bg, fg, grate=R.uniform(0.15, 0.45))
        # bulletproof plexi: scratched, yellowed, lottery / EBT / ATM stickers
        c.rect(0.25, 0.9, c.Wm - 1.45, 0.98, (150, 150, 140))
        for k in range(3): c.rect(0.4 + k * 0.55, 0.3, 0.8 + k * 0.55, 0.62, R.choice([(40, 120, 200), (230, 200, 40), (200, 40, 40)]), (120, 100, 40))
    for st in range(1, stories):
        y = 0.9 + st * 3.0 + 0.6
        for x in [0.45, c.Wm - 1.75]: c.window(x, y, 1.3, 1.75, ac=R.random() < 0.4, curtain=jit((170, 170, 200), 40))
    c.cornice()
    grime(idx, 1.1)
    return {'H': H, 'door': (c.Wm - 0.75) / c.Wm, 'kind': 'store'}

def warehouse(idx, H):
    c = Cell(idx, H, 9.6); c.wall('brick', (120, 66, 50))
    for k in range(3):
        x = 0.6 + k * 3.1
        c.rect(x, 4.6, x + 2.4, 7.6, (205, 200, 188))
        c.rect(x + 0.1, 4.7, x + 2.3, 7.5, (40, 48, 52), (200, 170, 110) if k == 1 else None)
        for g in range(1, 4): c.rect(x + 0.1 + g * 0.55, 4.7, x + 0.13 + g * 0.55, 7.5, (90, 90, 90))
        for g in range(1, 4): c.rect(x + 0.1, 4.7 + g * 0.7, x + 2.3, 4.73 + g * 0.7, (90, 90, 90))
    c.rect(3.4, 0, 6.6, 3.6, (95, 98, 102))
    for yy in range(30): c.rect(3.4, yy * 0.12, 6.6, yy * 0.12 + 0.03, (70, 72, 76))
    c.rect(0.8, 0, 1.8, 2.3, (60, 60, 64)); c.graffiti(10); c.cornice((60, 50, 46), (140, 130, 120))
    return {'H': H, 'door': 0.13, 'kind': 'warehouse'}

V = []
V.append(rowhouse(0, 7.6, 'brick', (150, 62, 48), True, 2))
V.append(rowhouse(1, 7.6, 'brick', (104, 58, 46), False, 2, bars=True))
V.append(rowhouse(2, 7.6, 'formstone', (150, 148, 140), True, 2))
V.append(rowhouse(3, 7.6, 'painted', (196, 182, 150), False, 2))
V.append(rowhouse(4, 7.6, 'siding', (168, 176, 170), True, 2, ac=0.6))
V.append(rowhouse(5, 7.6, 'brick', (160, 80, 58), False, 2, bars=True, door_col=(30, 60, 40)))
V.append(rowhouse(6, 10.4, 'brick', (140, 58, 46), True, 3))
V.append(rowhouse(7, 10.4, 'brick', (110, 66, 52), False, 3))
V.append(abandoned(8, 7.6, (124, 60, 48), True, False))
V.append(abandoned(9, 7.6, (100, 56, 46), False, True))
V.append(store(10, 7.6, 'GROCERY', (30, 90, 170), (250, 250, 250), 2, (150, 66, 50)))
V.append(store(11, 7.6, 'DELI & GROCERY', (200, 40, 40), (255, 240, 200), 2, (180, 172, 150), 'painted'))
V.append(store(12, 10.4, 'MINI MARKET', (240, 200, 30), (30, 30, 30), 3, (130, 60, 48)))
V.append(store(13, 10.4, 'CHECK CASHING', (20, 120, 60), (250, 250, 250), 3, (140, 140, 136), 'formstone'))
V.append(store(14, 10.4, 'PIZZA & WINGS', (180, 30, 30), (255, 230, 120), 3, (120, 62, 50)))
V.append(warehouse(15, 9.0))
V[15]['w'] = 9.6
grime(15, 1.6)
# 1A.3 (row 3-4): more vacant/sealed houses, more corner-store types, grimier rowhouses
V.append(abandoned(16, 7.6, (118, 58, 46), True, False, seal='block'))
V.append(abandoned(17, 7.6, (150, 146, 138), False, False, seal='tin', style='formstone'))
V.append(abandoned(18, 7.6, (96, 52, 44), True, True, burned=True, notice=False))
V.append(abandoned(19, 10.4, (130, 64, 50), False, True, seal='block'))
V.append(store(20, 7.6, 'LAUNDROMAT', (30, 140, 200), (255, 255, 255), 2, (160, 150, 130), 'painted'))
V.append(store(21, 7.6, 'CHINESE TAKE OUT', (210, 30, 30), (255, 220, 60), 2, (140, 62, 48)))
V.append(store(22, 7.6, 'BEER DELI', (250, 190, 20), (160, 20, 20), 2, (120, 60, 48)))
V.append(store(23, 7.6, 'CHECK CASHING ATM', (20, 130, 70), (255, 255, 120), 2, (150, 146, 140), 'formstone'))
V.append(store(24, 10.4, 'FOOD MARKET', (220, 60, 20), (255, 255, 255), 3, (126, 60, 48)))
V.append(store(25, 7.6, 'WIRELESS', (120, 30, 160), (120, 255, 255), 2, (168, 176, 170), 'siding'))
V.append(store(26, 7.6, 'BARBER SHOP', (30, 50, 150), (255, 80, 80), 2, (150, 70, 52)))
V.append(store(27, 7.6, 'FOR LEASE', (150, 150, 150), (40, 40, 40), 2, (110, 58, 46), closed=True))
V.append(rowhouse(28, 7.6, 'siding', (150, 150, 128), False, 2, ac=0.7))
V.append(rowhouse(29, 7.6, 'painted', (120, 140, 160), True, 2, bars=True, ac=0.5))
V.append(rowhouse(30, 7.6, 'formstone', (110, 106, 100), False, 2, bars=True))
V.append(rowhouse(31, 7.6, 'painted', (176, 120, 96), True, 2, ac=0.6))
for i in (28, 29, 30, 31): grime(i, 1.4)
for i in (29, 31):    # faded paint: patches back to brick
    c = Cell(i, 7.6)
    for k in range(7):
        x = R.uniform(0.1, 3.8); y = R.uniform(0.2, 6.5); c.rect(x, y, x + R.uniform(0.3, 0.9), y + R.uniform(0.2, 0.6), jit((132, 62, 48), 12))
atlas.save('assets/kad/facade_atlas.png'); emis.save('assets/kad/facade_emis.png')
# crosswalk ladder (faded), alpha
cw = Image.new('RGBA', (64, 64), (0, 0, 0, 0)); d = ImageDraw.Draw(cw)
for k in range(0, 64, 16):
    for x in range(k + 2, k + 10):
        for y in range(64):
            if R.random() < 0.82: cw.putpixel((x, y), (215, 215, 205, 230))
cw.save('assets/kad/crosswalk.png')
for nm, (a, b) in {'g': ((40, 120, 70), (225, 225, 215)), 'r': ((150, 40, 40), (225, 225, 215)), 'w': ((170, 172, 175), (205, 207, 210))}.items():
    im = Image.new('RGB', (32, 32)); d = ImageDraw.Draw(im)
    for k in range(8): d.rectangle([k * 4, 0, k * 4 + 1, 31], fill=a); d.rectangle([k * 4 + 2, 0, k * 4 + 3, 31], fill=b)
    im.save('assets/kad/awning_%s.png' % nm)
json.dump(V, open('data/facades.json', 'w'), indent=1)
print('facades', len(V))
