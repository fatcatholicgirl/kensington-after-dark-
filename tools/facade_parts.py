"""t110u: facade building blocks (cornice, windows, doors, gates, awnings, store displays) for facade_lib.Cell"""
import numpy as np, math
from PIL import ImageDraw
from facade_lib import *

STONE = (176, 170, 158)

def foundation(c, col=(120, 118, 112), h=0.62, parge=True):
    c.fill(0, 0, c.Wm, h, col); c.noise_mod(0, 0, c.Wm, h, 0.10, 3)
    c.mul(0, h - 0.05, c.Wm, h, 1.25); c.mul(0, h, c.Wm, h + 0.04, 0.7)

def cornice(c, style='bracket', col=(150, 140, 120), trim=(205, 198, 180), h=0.75):
    H = c.Hm
    if style == 'flat':          # parapet + stone coping
        c.fill(0, H - 0.34, c.Wm, H, shade(col, 0.9)); c.noise_mod(0, H - 0.34, c.Wm, H, 0.06, 4)
        c.fill(0, H - 0.1, c.Wm, H, trim); c.mul(0, H - 0.1, c.Wm, H - 0.08, 1.2); c.mul(0, H - 0.40, c.Wm, H - 0.34, 0.6)
        c.gshadow(0, H - 1.1, c.Wm, H - 0.34, 0.62, 1.0); return
    c.fill(0, H - h, c.Wm, H, col)                                         # frieze
    c.fill(0, H - 0.16, c.Wm, H, trim); c.mul(0, H - 0.04, c.Wm, H, 1.18)       # top fascia + crown highlight
    c.fill(0, H - h, c.Wm, H - h + 0.07, shade(trim, 0.85))                  # bed mould
    c.mul(0, H - h - 0.02, c.Wm, H - h + 0.01, 0.55)
    if style == 'bracket':
        k = int(c.Wm / 0.55)
        c.fill(0, H - h + 0.07, c.Wm, H - 0.17, shade(col, 0.82)); c.mul(0, H - 0.3, c.Wm, H - 0.17, 0.85)
        for i in range(k + 1):
            x = 0.06 + i * (c.Wm - 0.32) / k
            c.fill(x, H - h + 0.07, x + 0.2, H - 0.17, shade(col, 1.12)); c.bevel(x, H - h + 0.07, x + 0.2, H - 0.17, 0.16, 0.34, 0.035)
            c.fill(x + 0.07, H - h + 0.2, x + 0.13, H - 0.3, shade(col, 0.88))
    elif style == 'dentil':
        k = int(c.Wm / 0.2)
        for i in range(k):
            x = 0.04 + i * 0.2; c.fill(x, H - h + 0.08, x + 0.1, H - h + 0.26, trim); c.bevel(x, H - h + 0.08, x + 0.1, H - h + 0.26, 0.2, 0.3, 0.02)
        c.fill(0, H - 0.42, c.Wm, H - 0.34, shade(trim, 0.9))
    elif style == 'panel':
        k = int(c.Wm / 0.8)
        for i in range(k):
            x = 0.1 + i * 0.8; c.fill(x, H - h + 0.14, x + 0.62, H - 0.24, shade(col, 0.88)); c.bevel(x, H - h + 0.14, x + 0.62, H - 0.24, 0.1, 0.22, 0.025)
    c.gshadow(0, H - h - 0.9, c.Wm, H - h, 1.0, 0.6) if False else None
    sy, sx = c.sl(0, H - h - 0.7, c.Wm, H - h)               # cast shadow on the wall below
    hh = sy.stop - sy.start
    if hh > 0: c.rgb[sy, sx] *= np.linspace(1.0, 0.62, hh, dtype=np.float32)[:, None, None]

WARM = [(210, 150, 80), (196, 140, 74), (225, 170, 96), (160, 170, 200), (200, 120, 70)]

def window(c, x, y, w=1.3, h=1.75, trim=(204, 198, 184), stone=True, state='dark', curtain=None, bars=False, ac=False, shutters=None,
           munt=2, boarded=False, broken=False, sealed=None, lintel='stone', sill=True, glow=None):
    R = c.R
    if lintel == 'stone':
        c.fill(x - 0.15, y + h, x + w + 0.15, y + h + 0.2, STONE); c.bevel(x - 0.15, y + h, x + w + 0.15, y + h + 0.2, 0.2, 0.3, 0.03); c.noise_mod(x - 0.15, y + h, x + w + 0.15, y + h + 0.2, 0.08, 3)
    elif lintel == 'arch':
        c.fill(x - 0.1, y + h, x + w + 0.1, y + h + 0.14, shade(trim, 0.95)); c.bevel(x - 0.1, y + h, x + w + 0.1, y + h + 0.14, 0.18, 0.25, 0.03)
    c.fill(x - 0.08, y - 0.02, x + w + 0.08, y + h + 0.02, trim)                       # casing
    c.bevel(x - 0.08, y - 0.02, x + w + 0.08, y + h + 0.02, 0.12, 0.2, 0.025)
    if sill:
        c.fill(x - 0.14, y - 0.13, x + w + 0.14, y - 0.02, STONE if stone else trim); c.bevel(x - 0.14, y - 0.13, x + w + 0.14, y - 0.02, 0.2, 0.3, 0.03)
        sy, sx = c.sl(x - 0.12, y - 0.55, x + w + 0.12, y - 0.13)
        hh = sy.stop - sy.start
        if hh > 0: c.rgb[sy, sx] *= np.linspace(0.6, 1.0, hh, dtype=np.float32)[:, None, None]    # sill shadow on the wall
    if sealed == 'block':
        c.fill(x, y, x + w, y + h, (126, 124, 118)); c.noise_mod(x, y, x + w, y + h, 0.08, 3)
        for k in range(int(h / 0.2) + 1):
            c.fill(x, y + k * 0.2, x + w, y + k * 0.2 + 0.025, (82, 80, 76))
            for j in range(4): c.fill(x + (j + 0.5 * (k % 2)) * w / 3.4, y + k * 0.2, x + (j + 0.5 * (k % 2)) * w / 3.4 + 0.025, y + k * 0.2 + 0.2, (82, 80, 76))
        return
    if sealed == 'tin':
        c.fill(x, y, x + w, y + h, (146, 150, 150)); c.noise_mod(x, y, x + w, y + h, 0.08, 3)
        for k in range(7): c.fill(x + k * w / 7, y, x + k * w / 7 + 0.035, y + h, (96, 100, 100)); c.fill(x + k * w / 7 + 0.035, y, x + k * w / 7 + 0.06, y + h, (176, 180, 180))
        return
    if boarded:
        wood = (150, 118, 76)
        c.fill(x, y, x + w, y + h, (50, 40, 34))
        for k in range(4):
            yy = y + k * h / 4; c.fill(x - 0.02, yy, x + w + 0.02, yy + h / 4 - 0.015, shade(wood, R.uniform(0.8, 1.12))); c.bevel(x - 0.02, yy, x + w + 0.02, yy + h / 4 - 0.015, 0.12, 0.35, 0.02)
        c.noise_mod(x, y, x + w, y + h, 0.12, 2)
        for nx in (x + 0.1, x + w - 0.1):
            for k in range(4): c.fill(nx - 0.012, y + k * h / 4 + 0.08, nx + 0.012, y + k * h / 4 + 0.11, (60, 56, 50))
        return
    gi = (x + 0.04, y + 0.03, x + w - 0.04, y + h - 0.03)
    c.fill(gi[0], gi[1], gi[2], gi[3], c.vgrad(*gi, (34, 42, 56), (52, 62, 76)) if not broken else (14, 15, 17))
    em = None
    if state in ('lit', 'blinds_lit', 'curtain_lit', 'tv'):
        wc = R.choice(WARM) if state != 'tv' else (110, 150, 220)
        ek = 0.72 if state != 'tv' else 0.5
        em = c.vgrad(*gi, shade(wc, ek), shade(wc, ek * 0.55))
        c.fill(gi[0], gi[1], gi[2], gi[3], c.vgrad(*gi, shade(wc, 0.5), shade(wc, 0.34)), em=em, ema=0.9)
    if state in ('blinds', 'blinds_lit') and not broken:
        bh = h * R.uniform(0.35, 0.95); k = max(2, int(bh / 0.075))
        for i in range(k):
            yy = gi[3] - 0.03 - i * bh / k
            lit = state == 'blinds_lit'
            c.fill(gi[0], yy - bh / k + 0.012, gi[2], yy, (196, 190, 170) if lit else (150, 146, 134), em=(150, 108, 60) if lit else None, ema=0.7)
    elif curtain is not None and not broken:
        cw = w * 0.34
        for sx_ in (gi[0], gi[2] - cw):
            col = c.vgrad(sx_, gi[1] + h * 0.25, sx_ + cw, gi[3], curtain, shade(curtain, 0.7))
            c.fill(sx_, gi[1] + h * 0.25, sx_ + cw, gi[3], col, em=(120, 80, 46) if state in ('curtain_lit',) else None, ema=0.6)
            for f in range(5): c.mul(sx_ + f * cw / 5, gi[1] + h * 0.25, sx_ + f * cw / 5 + cw / 10, gi[3], 0.82)
    if not broken:   # reflection streak (restrained - night glass)
        c.layer(lambda d, X, Y: d.polygon([(X(gi[0] + 0.08), Y(gi[1] + 0.1)), (X(gi[0] + 0.32), Y(gi[1] + 0.1)), (X(gi[0] + 0.62), Y(gi[3] - 0.1)), (X(gi[0] + 0.38), Y(gi[3] - 0.1))], fill=(200, 215, 235, 22)), em=None) if False else None
    sash = shade(trim, 0.96)
    if munt == 2:
        c.fill(x + w * 0.5 - 0.025, y + 0.03, x + w * 0.5 + 0.025, y + h - 0.03, sash)
    if munt >= 1:
        c.fill(x + 0.03, y + h * 0.48, x + w - 0.03, y + h * 0.48 + 0.07, sash); c.bevel(x + 0.03, y + h * 0.48, x + w - 0.03, y + h * 0.48 + 0.07, 0.15, 0.25, 0.02)
    c.fill(x + 0.03, y + 0.03, x + w - 0.03, y + 0.075, sash); c.fill(x + 0.03, y + h - 0.075, x + w - 0.03, y + h - 0.03, sash)
    c.mul(gi[0], gi[3] - 0.11, gi[2], gi[3], 0.58); c.mul(gi[0], gi[1], gi[0] + 0.05, gi[3], 0.72)             # recess shadow top + left
    if broken:
        c.layer(lambda d, X, Y: [d.line([(X(x + 0.2 + 0.1 * k), Y(y + h - 0.1)), (X(x + w * 0.55), Y(y + 0.25 + 0.2 * k))], fill=(150, 155, 160, 150), width=1) for k in range(3)])
    if bars:
        n = int(w / 0.11)
        for k in range(n + 1):
            bx = x + 0.04 + k * (w - 0.08) / n
            c.fill(bx - 0.011, y, bx + 0.011, y + h, (24, 24, 26)); c.mul(bx - 0.011, y, bx - 0.004, y + h, 1.8)
        for yy in (y + h * 0.28, y + h * 0.72): c.fill(x, yy, x + w, yy + 0.028, (28, 28, 30))
    if shutters is not None:
        sw = w * 0.5
        for side, sx_ in ((0, x - sw - 0.1), (1, x + w + 0.1)):
            c.fill(sx_, y - 0.05, sx_ + sw, y + h + 0.05, shutters); c.bevel(sx_, y - 0.05, sx_ + sw, y + h + 0.05, 0.12, 0.3, 0.025)
            for k in range(int((h + 0.1) / 0.07)): c.mul(sx_ + 0.04, y - 0.05 + k * 0.07, sx_ + sw - 0.04, y - 0.05 + k * 0.07 + 0.02, 0.62)
    if ac:
        c.fill(x + w * 0.1, y - 0.06, x + w * 0.9, y + 0.55, (170, 168, 158)); c.bevel(x + w * 0.1, y - 0.06, x + w * 0.9, y + 0.55, 0.15, 0.3, 0.03)
        c.fill(x + w * 0.16, y + 0.08, x + w * 0.84, y + 0.42, (96, 98, 94))
        for k in range(8): c.fill(x + w * 0.18 + k * w * 0.08, y + 0.08, x + w * 0.18 + k * w * 0.08 + 0.02, y + 0.42, (140, 142, 138))
        c.fill(x + w * 0.46, y - 0.7, x + w * 0.5, y - 0.06, (92, 70, 52), a=0.55)

def porch_light(c, x, y, warm=(255, 190, 100), on=True):
    """wall lantern + baked warm pool on the brick around it"""
    if not on: 
        c.fill(x - 0.05, y, x + 0.05, y + 0.22, (60, 58, 54)); return
    sy, sx = c.sl(x - 0.9, y - 0.9, x + 0.9, y + 0.9)
    h, w = sy.stop - sy.start, sx.stop - sx.start
    if h > 4 and w > 4:
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32); cy, cx = h * (0.5), w * 0.5
        d = np.sqrt(((yy - cy) / (h * 0.5)) ** 2 + ((xx - cx) / (w * 0.5)) ** 2)
        g = np.clip(1 - d, 0, 1) ** 1.6
        c.rgb[sy, sx] = np.clip(c.rgb[sy, sx] * (1 + g[..., None] * np.array([0.55, 0.38, 0.14], np.float32) * 1.4), 0, 1)
        c.em[sy, sx] += g[..., None] * np.array([0.16, 0.09, 0.03], np.float32)
    c.fill(x - 0.05, y, x + 0.05, y + 0.22, (60, 58, 54)); c.fill(x - 0.035, y + 0.03, x + 0.035, y + 0.19, warm, em=warm)

def door(c, x, w=1.0, y0=0.54, h=2.25, col=(70, 40, 30), style='panel', trim=(212, 206, 192), lit=False, number=None, hood=True, boarded=False, storm=False, notice=False):
    R = c.R
    c.fill(x - 0.13, y0 - 0.04, x + w + 0.13, y0 + h + 0.7, trim); c.bevel(x - 0.13, y0, x + w + 0.13, y0 + h + 0.7, 0.14, 0.22, 0.03)
    # transom
    ty0, ty1 = y0 + h + 0.07, y0 + h + 0.55
    tcol = (30, 34, 42)
    c.fill(x, ty0, x + w, ty1, tcol, em=(225, 170, 96) if lit else None, ema=0.9)
    if lit:
        c.fill(x, ty0, x + w, ty1, c.vgrad(x, ty0, x + w, ty1, (150, 110, 60), (210, 150, 80)), em=c.vgrad(x, ty0, x + w, ty1, (150, 100, 52), (220, 150, 80)), ema=0.9)
    for k in range(1, 4): c.fill(x + k * w / 4 - 0.012, ty0, x + k * w / 4 + 0.012, ty1, shade(trim, 0.9))
    c.mul(x, ty1 - 0.07, x + w, ty1, 0.6)
    if boarded:
        c.fill(x, y0, x + w, y0 + h, (146, 114, 74))
        for k in range(5):
            yy = y0 + k * h / 5; c.fill(x - 0.02, yy, x + w + 0.02, yy + h / 5 - 0.012, shade((150, 118, 76), R.uniform(0.8, 1.1))); c.bevel(x - 0.02, yy, x + w + 0.02, yy + h / 5 - 0.012, 0.12, 0.35, 0.018)
        c.noise_mod(x, y0, x + w, y0 + h, 0.12, 2)
        c.layer(lambda d, X, Y: d.line([(X(x), Y(y0 + 0.2)), (X(x + w), Y(y0 + h - 0.3))], fill=(120, 90, 58, 255), width=3))
        return
    c.fill(x, y0, x + w, y0 + h, col)
    c.noise_mod(x, y0, x + w, y0 + h, 0.06, 4)
    c.bevel(x, y0, x + w, y0 + h, 0.12, 0.3, 0.035)
    pc = shade(col, 1.14)
    if style == 'panel':
        for (a, b) in ((0.28, 1.02), (1.18, 2.0)):
            c.fill(x + 0.16, y0 + a, x + w - 0.16, y0 + b, shade(col, 0.88)); c.bevel(x + 0.16, y0 + a, x + w - 0.16, y0 + b, -0.1, -0.2, 0.025)
    elif style == 'glass':
        c.fill(x + 0.16, y0 + 1.1, x + w - 0.16, y0 + h - 0.2, (30, 36, 46), em=(200, 150, 86) if lit else None, ema=0.55)
        c.mul(x + 0.16, y0 + h - 0.32, x + w - 0.16, y0 + h - 0.2, 0.6)
        c.fill(x + 0.16, y0 + 0.28, x + w - 0.16, y0 + 0.98, shade(col, 0.88)); c.bevel(x + 0.16, y0 + 0.28, x + w - 0.16, y0 + 0.98, -0.1, -0.2, 0.025)
    elif style == 'security':
        c.fill(x + 0.06, y0 + 0.06, x + w - 0.06, y0 + h - 0.06, (36, 38, 40))
        for k in range(int(w / 0.12)): c.fill(x + 0.1 + k * 0.115, y0 + 0.08, x + 0.115 + k * 0.115, y0 + h - 0.08, (92, 94, 96))
        for yy in (0.6, 1.2, 1.8): c.fill(x + 0.06, y0 + yy, x + w - 0.06, y0 + yy + 0.04, (70, 72, 74))
    elif style == 'steel':
        c.fill(x, y0, x + w, y0 + h, (96, 100, 100)); c.noise_mod(x, y0, x + w, y0 + h, 0.08, 3); c.bevel(x, y0, x + w, y0 + h, 0.12, 0.3, 0.03)
    if storm:
        c.fill(x + 0.04, y0 + 0.04, x + w - 0.04, y0 + h - 0.04, (176, 180, 182), a=0.34)
        c.layer(lambda d, X, Y: (d.rectangle([X(x + 0.04), Y(y0 + h - 0.04), X(x + w - 0.04), Y(y0 + 0.04)], outline=(205, 208, 210, 230), width=2),
                                 d.line([(X(x + 0.04), Y(y0 + 1.0)), (X(x + w - 0.04), Y(y0 + 1.0))], fill=(205, 208, 210, 220), width=2)))
    c.fill(x + w - 0.2, y0 + 1.0, x + w - 0.13, y0 + 1.1, (206, 184, 96))
    c.fill(x + w - 0.24, y0 + 0.72, x + w - 0.1, y0 + 0.77, (30, 30, 30))      # mail slot / deadbolt plate
    c.mul(x, y0, x + w, y0 + 0.22, 0.78)                                        # threshold dirt
    c.mul(x - 0.13, y0 + h + 0.55, x + w + 0.13, y0 + h + 0.7, 0.8)
    if number:
        c.text(number, x + w * 0.2, y0 + h + 0.58, x + w * 0.8, y0 + h + 0.7, 'lib', (224, 218, 200), pad=0.1)
    if notice:
        c.fill(x + 0.2, y0 + 1.3, x + 0.8, y0 + 1.8, (228, 226, 214)); c.fill(x + 0.25, y0 + 1.62, x + 0.75, y0 + 1.68, (186, 40, 36))
        for k in range(4): c.fill(x + 0.26, y0 + 1.5 - k * 0.06, x + 0.2 + 0.5 * R.uniform(0.7, 1.0), y0 + 1.53 - k * 0.06, (80, 78, 74))

def downspout(c, x, col=(120, 118, 112), y0=0.6):
    c.fill(x, y0, x + 0.09, c.Hm - 0.5, col); c.mul(x, y0, x + 0.03, c.Hm - 0.5, 1.4); c.mul(x + 0.06, y0, x + 0.09, c.Hm - 0.5, 0.6)
    for k in range(5):
        yy = y0 + 0.5 + k * (c.Hm - 1.6) / 5; c.fill(x - 0.02, yy, x + 0.11, yy + 0.05, shade(col, 0.7))

def wires(c, n=3):
    R = c.R
    def f(d, X, Y):
        for k in range(n):
            x0 = R.uniform(0, 4.8); y0 = R.uniform(c.Hm - 2.8, c.Hm - 0.9); x1 = x0 + R.uniform(-1.2, 1.2); y1 = y0 - R.uniform(0.5, 2.2)
            d.line([(X(x0), Y(y0)), (X(x1), Y(y1))], fill=(24, 24, 24, 200), width=2)
    c.layer(f)

def meter_box(c, x, y):
    c.fill(x, y, x + 0.28, y + 0.42, (108, 106, 100)); c.bevel(x, y, x + 0.28, y + 0.42, 0.2, 0.3, 0.025)
    c.fill(x + 0.05, y + 0.13, x + 0.23, y + 0.34, (210, 214, 214)); c.fill(x + 0.1, y - 0.5, x + 0.13, y, (70, 70, 68))

def graffiti_tag(c, x0, y0, x1, y1, col, font_name='marker', txt=None, a=0.95):
    R = c.R
    txt = txt or R.choice(['KENZO', 'SKUM', 'EL BOYZ', 'DUCE', 'PHL', 'NOVA', 'MIKEY', 'SAINT', 'REAL1', 'KNOX', 'ROME', 'CRUZ', 'BIRDMAN'])
    c.text(txt, x0, y0, x1, y1, font_name, col, a=a, shear=R.uniform(-0.25, 0.25), rotate=R.uniform(-8, 8), stroke=1, stroke_col=shade(col, 0.4))

def poster(c, x0, y0, x1, y1, col=None):
    R = c.R
    col = col or R.choice([(225, 205, 90), (205, 60, 60), (70, 130, 200), (235, 235, 225), (80, 180, 110), (230, 130, 40)])
    c.fill(x0, y0, x1, y1, col); c.noise_mod(x0, y0, x1, y1, 0.12, 3)
    for k in range(R.randint(1, 3)): c.fill(x0 + 0.04, y1 - 0.08 - k * 0.09, x1 - 0.04 - R.uniform(0, 0.1), y1 - 0.045 - k * 0.09, shade(col, 0.35))
    c.bevel(x0, y0, x1, y1, 0.1, 0.15, 0.012)
