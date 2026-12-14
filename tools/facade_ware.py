"""t110u: warehouse / industrial cells (9.6 m wide, 9.0 m tall; small side door at x 0.8..1.8 = door fraction 0.13)"""
from facade_parts import *
from facade_stores import gate_slats, graffiti_tag

def warehouse(idx, spec):
    c = Cell(idx, 9.0, 9.6); R = c.R
    kind = spec['wall']
    if kind[0] == 'brick': c.brick(kind[1], var=0.08)
    elif kind[0] == 'cinder':
        c.fill(0, 0, c.Wm, c.Hm, kind[1]); c.noise_mod(0, 0, c.Wm, c.Hm, 0.08, 4)
        for r in range(int(c.Hm / 0.2) + 1):
            c.mul(0, r * 0.2, c.Wm, r * 0.2 + 0.02, 0.62)
            for q in range(int(c.Wm / 0.4) + 1): c.mul(q * 0.4 + (0.2 if r % 2 else 0), r * 0.2, q * 0.4 + (0.2 if r % 2 else 0) + 0.02, r * 0.2 + 0.2, 0.66)
    elif kind[0] == 'corrugated':
        c.brick(kind[2], 0.0, 3.0, var=0.07) if len(kind) > 2 else None
        gate_slats(c, 0, 3.0 if len(kind) > 2 else 0, c.Wm, c.Hm, kind[1], 0.7)
    elif kind[0] == 'stucco': c.stucco(kind[1])
    foundation(c, (96, 94, 90), 0.7)
    # windows: industrial steel sash grid
    wins = spec.get('wins', 3)
    for k in range(wins):
        x = 0.6 + k * (c.Wm - 1.2) / wins + 0.2; w = (c.Wm - 1.2) / wins - 0.5
        if spec.get('arched'):
            c.fill(x - 0.12, 4.5, x + w + 0.12, 7.7, (190, 184, 170)); c.bevel(x - 0.12, 4.5, x + w + 0.12, 7.7, 0.15, 0.3, 0.04)
        else:
            c.fill(x - 0.1, 4.55, x + w + 0.1, 7.6, (176, 170, 158)); c.bevel(x - 0.1, 4.55, x + w + 0.1, 7.6, 0.15, 0.3, 0.035)
        lit = R.random() < 0.3
        c.fill(x, 4.65, x + w, 7.5, c.vgrad(x, 4.65, x + w, 7.5, (30, 38, 46), (50, 60, 70)), em=(150, 120, 80) if lit else None, ema=0.45)
        for g in range(1, 4): c.fill(x + g * w / 4 - 0.02, 4.65, x + g * w / 4 + 0.02, 7.5, (70, 74, 76))
        for g in range(1, 6): c.fill(x, 4.65 + g * 0.47 - 0.015, x + w, 4.65 + g * 0.47 + 0.015, (70, 74, 76))
        if R.random() < 0.6:
            for q in range(R.randint(2, 6)): c.layer(lambda d, X, Y, q=q: d.line([(X(x + R.uniform(0, w)), Y(R.uniform(4.7, 7.4))), (X(x + R.uniform(0, w)), Y(R.uniform(4.7, 7.4)))], fill=(160, 170, 175, 140), width=1))
        c.mul(x, 7.3, x + w, 7.5, 0.6)
    # loading dock roll-up door + side door
    c.fill(3.2, 0.0, 6.8, 3.7, (30, 30, 32)); gate_slats(c, 3.3, 0.0, 6.7, 3.6, spec.get('dock_col', (96, 100, 104)), 0.5)
    c.fill(3.3, 3.55, 6.7, 3.65, (50, 52, 54))
    c.fill(0.7, 0.0, 1.9, 2.45, (60, 62, 66)); c.bevel(0.7, 0.0, 1.9, 2.45, 0.14, 0.3, 0.03)
    c.fill(0.8, 0.05, 1.8, 2.35, spec.get('door_col', (76, 80, 84))); c.bevel(0.8, 0.05, 1.8, 2.35, 0.1, 0.3, 0.03)
    c.fill(1.55, 1.0, 1.65, 1.1, (200, 180, 90))
    c.fill(0.95, 2.52, 1.65, 2.6, (210, 200, 160), em=(240, 200, 130), ema=0.9)      # wall pack light over the door
    sy, sx = c.sl(0.0, 1.8, 3.2, 3.8); hh, ww = sy.stop - sy.start, sx.stop - sx.start
    yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32); d = np.sqrt(((yy - hh * 0.5) / (hh * 0.5)) ** 2 + ((xx - ww * 0.3) / (ww * 0.7)) ** 2); g = np.clip(1 - d, 0, 1) ** 1.5
    c.rgb[sy, sx] *= (1 + g[..., None] * np.array([0.5, 0.36, 0.14], np.float32))
    if spec.get('sign'):
        sg = spec['sign']
        c.fill(2.4, 3.95, 7.2, 4.35, sg['bg']); c.bevel(2.4, 3.95, 7.2, 4.35, 0.1, 0.3, 0.03)
        c.text(sg['text'], 2.5, 3.98, 7.1, 4.32, sg.get('font', 'anton'), sg['fg'], pad=0.05, a=0.95)
    if spec.get('ghost'):
        gh = spec['ghost']; c.text(gh, 0.6, 7.9, 8.8, 8.7, 'slab', (226, 214, 190), a=0.28, pad=0.06, stroke=0)
    for k in range(spec.get('tags', 3)):
        graffiti_tag(c, R.uniform(0.2, 6.0), R.uniform(0.8, 2.6), R.uniform(2.0, 8.5), R.uniform(1.4, 3.4), R.choice([(40, 180, 230), (240, 220, 50), (240, 240, 240), (230, 70, 70), (70, 210, 110), (230, 90, 190)]), a=0.9)
    cornice(c, 'flat', (130, 120, 108), (170, 164, 150))
    c.finish(grime=spec.get('grime', 1.6))
    return c
