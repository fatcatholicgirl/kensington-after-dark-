"""t110u: rowhouse / abandoned / warehouse cells"""
from facade_parts import *

def _wall(c, wall, lower=None):
    kind = wall[0]
    if kind == 'brick': c.brick(wall[1], var=wall[2] if len(wall) > 2 else 0.07)
    elif kind == 'paint':
        c.brick(wall[1]); c.paint_over(wall[2], flake=wall[3] if len(wall) > 3 else 0.22)
    elif kind == 'stone': c.stone(wall[1])
    elif kind == 'siding': c.siding(wall[1])
    elif kind == 'stucco': c.stucco(wall[1])
    elif kind == 'brownstone':
        c.fill(0, 0, c.Wm, c.Hm, wall[1]); c.noise_mod(0, 0, c.Wm, c.Hm, 0.09, 3)
        for k in range(int(c.Hm / 0.55)): c.mul(0, k * 0.55, c.Wm, k * 0.55 + 0.025, 0.7)

def oriel(c, x, y, w, h, col, lit):
    """painted green oriel / bay: three-pane projecting window with angled side panels and a tapered skirt (flat-painted into the cell)"""
    R = c.R
    sk = 0.55
    c.fill(x - 0.3, y - sk, x + w + 0.3, y - 0.05, shade(col, 0.82)); c.bevel(x - 0.3, y - sk, x + w + 0.3, y - 0.05, 0.2, 0.3, 0.03)
    c.fill(x - 0.28, y - 0.05, x + w + 0.28, y + h + 0.16, col); c.bevel(x - 0.28, y - 0.05, x + w + 0.28, y + h + 0.16, 0.22, 0.32, 0.035)
    c.fill(x - 0.28, y - 0.05, x - 0.02, y + h + 0.16, shade(col, 0.74)); c.fill(x + w + 0.02, y - 0.05, x + w + 0.28, y + h + 0.16, shade(col, 0.66))
    c.fill(x - 0.34, y + h + 0.16, x + w + 0.34, y + h + 0.3, shade(col, 1.12)); c.bevel(x - 0.34, y + h + 0.16, x + w + 0.34, y + h + 0.3, 0.2, 0.3, 0.03)
    ph = w / 3.0
    for q in range(3):
        a0, a1 = x + q * ph + 0.04, x + (q + 1) * ph - 0.04
        c.fill(a0, y + 0.05, a1, y + h + 0.05, c.vgrad(a0, y + 0.05, a1, y + h + 0.05, (26, 32, 44), (40, 50, 64)), em=(190, 150, 90) if lit else None, ema=0.6)
        c.fill(a0, y + h * 0.55, a1, y + h * 0.55 + 0.03, (226, 222, 210))
        c.fill(a0, y + 0.05, a0 + 0.03, y + h + 0.05, (226, 222, 210)); c.fill(a1 - 0.03, y + 0.05, a1, y + h + 0.05, (226, 222, 210))
    c.mul(x - 0.3, y - sk, x + w + 0.3, y - sk + 0.1, 0.6)

def house(idx, H, side, stories, wall, trim=(210, 204, 190), cornice_style='bracket', cornice_col=None, door_col=(70, 40, 30), door_style='panel', stoneb=True,
          win='2over2', bars=False, ac=0.3, curtains=True, shutters=None, p_on=0.5, found=None, storm=False, base_wall=None, number=None, extras=(), lintel='stone',
          lit_door=None, p_blinds=0.4, grime=1.0, soot=0.0, upper_wall=None, hood=True, sill=True):
    c = Cell(idx, H); R = c.R
    _wall(c, wall)
    if upper_wall: 
        _wall_band = None
    if found is not False: foundation(c, found or (118, 116, 110), 0.62 if True else 0.0)
    if found is None and R.random() < 0.5: c.stone((120, 116, 108), 0.0, 0.58); c.mul(0, 0.55, c.Wm, 0.62, 0.7)
    dx = 0.35 if side == 'L' else c.Wm - 1.35
    wx = c.Wm - 1.75 if side == 'L' else 0.45
    col_cornice = cornice_col or shade(trim, 0.86)
    munt = {'2over2': 2, '1over1': 1, 'plain': 0}[win]
    ccols = [(190, 70, 60), (200, 190, 140), (90, 120, 160), (210, 200, 200), (160, 120, 80), (230, 220, 190), (120, 160, 120)]
    def st(): 
        r = R.random()
        if r < p_on: return R.choice(['lit', 'lit', 'curtain_lit', 'blinds_lit', 'lit', 'curtain_lit', 'blinds_lit', 'tv'])
        return R.choice(['dark', 'blinds', 'blinds', 'dark', 'curtain']) if r < p_on + p_blinds else 'dark'
    def cur(s): return R.choice(ccols) if (curtains and s in ('curtain', 'curtain_lit') ) else None
    # ground floor window
    s_ = st(); window(c, wx, 1.2, 1.3, 1.75, trim=trim, state=s_, curtain=cur(s_), bars=bars, munt=munt, shutters=shutters, lintel=lintel, sill=sill)
    for k in range(1, stories):
        y = 1.2 + k * 3.0
        for x in (0.45, c.Wm - 1.75):
            s_ = st(); window(c, x, y, 1.3, 1.75, trim=trim, state=s_, curtain=cur(s_), ac=R.random() < ac, munt=munt, shutters=shutters, lintel=lintel, sill=sill)
    if 'oriel' in extras:
        for k in range(1, stories):
            if k == 2 and R.random() < 0.35: continue
            ox = R.choice([0.45, c.Wm - 1.75]) if k == 1 else oriel_x
            oriel_x = ox
            oriel(c, ox, 1.2 + k * 3.0, 1.3, 1.75, R.choice([(54, 104, 76), (46, 96, 84), (70, 112, 70)]), R.random() < 0.6)
    ln = lit_door if lit_door is not None else (R.random() < 0.5)
    door(c, dx, col=door_col, style=door_style, trim=trim, lit=ln, number=number or str(R.choice([2400, 2500, 3100, 1900, 2800]) + R.randint(1, 40) * 2), storm=storm)
    if R.random() < 0.7: porch_light(c, dx + (1.45 if side == 'L' else -0.45), 2.15, on=R.random() < 0.65)
    cornice(c, cornice_style, col_cornice, shade(trim, 1.0))
    # details
    if R.random() < 0.55: downspout(c, 0.05 if side == 'R' else c.Wm - 0.14, shade(trim, 0.7))
    if 'meter' in extras: meter_box(c, dx + (1.5 if side == 'L' else -0.8), 0.7)
    if 'wires' in extras: wires(c, 3)
    if 'tag' in extras: graffiti_tag(c, R.uniform(0.2, 1.8), 0.75, R.uniform(2.6, 3.6), 1.15, R.choice([(40, 180, 230), (240, 220, 50), (240, 240, 240), (230, 70, 70)]))
    if 'basement' in extras:
        bx = c.Wm - 1.0 if side == 'L' else 0.3
        c.fill(bx, 0.12, bx + 0.7, 0.5, (14, 14, 16)); c.bevel(bx, 0.12, bx + 0.7, 0.5, 0.1, 0.3, 0.03)
        for k in range(5): c.fill(bx + 0.06 + k * 0.14, 0.12, bx + 0.08 + k * 0.14, 0.5, (30, 30, 30))
    if 'flag' in extras: c.fill(0.4, 5.0, 1.0, 5.4, R.choice([(190, 40, 40), (40, 70, 160), (200, 160, 40)]), a=0.9)
    c.finish(grime=grime, soot=soot)
    return c

def abandoned(idx, H, side, wall, stories=2, seal=None, burned=False, broken_up=True, notice=True, trim=(184, 178, 164), tags=3, door_boarded=True, grime=1.7, cornice_style='bracket'):
    c = Cell(idx, H); R = c.R
    _wall(c, wall); foundation(c, (100, 98, 92), 0.62)
    dx = 0.35 if side == 'L' else c.Wm - 1.35
    wx = c.Wm - 1.75 if side == 'L' else 0.45
    window(c, wx, 1.2, 1.3, 1.75, trim=shade(trim, 0.9), state='dark', boarded=(seal is None and not broken_up), broken=broken_up and seal is None, sealed=seal, bars=False)
    for k in range(1, stories):
        y = 1.2 + k * 3.0
        for x in (0.45, c.Wm - 1.75):
            r = R.random()
            window(c, x, y, 1.3, 1.75, trim=shade(trim, 0.9), state='dark', boarded=r < 0.55 and seal is None, broken=r >= 0.55 and seal is None, sealed=seal if (seal and R.random() < 0.75) else None)
    door(c, dx, trim=shade(trim, 0.9), boarded=door_boarded, notice=False)
    if notice:
        c.fill(dx + 0.2, 1.8, dx + 0.8, 2.3, (226, 224, 212)); c.fill(dx + 0.24, 2.12, dx + 0.76, 2.2, (184, 40, 36))
        for k in range(4): c.fill(dx + 0.26, 2.0 - k * 0.06, dx + 0.26 + 0.46 * R.uniform(0.6, 1.0), 2.03 - k * 0.06, (80, 78, 74))
    cornice(c, cornice_style, shade(trim, 0.6), shade(trim, 0.66))
    if burned:
        # soot plumes over the openings + charred sills
        for x in (0.45, c.Wm - 1.75):
            for yy in (4.2, 1.2):
                sy, sx = c.sl(x - 0.3, yy, x + 1.6, yy + 3.2)
                h, w = sy.stop - sy.start, sx.stop - sx.start
                if h > 2 and w > 2:
                    t = np.linspace(0, 1, h, dtype=np.float32)[:, None]; xx = np.linspace(-1, 1, w, dtype=np.float32)[None, :]
                    a = np.clip(1 - np.abs(xx) * (0.6 + t * 0.7), 0, 1) * (1 - t * 0.6) * 0.75
                    c.rgb[sy, sx] *= (1 - a[..., None])
    for k in range(tags):
        graffiti_tag(c, R.uniform(0.1, 3.0), R.uniform(0.7, 2.6), R.uniform(1.6, 4.4), R.uniform(1.0, 3.0), R.choice([(40, 180, 230), (240, 220, 50), (240, 240, 240), (230, 70, 70), (70, 210, 110), (230, 90, 190)]), a=0.9)
    if R.random() < 0.6: c.fill(c.Wm - 1.0 if side == 'L' else 0.2, 0.1, c.Wm - 0.1 if side == 'L' else 1.1, 0.9, (66, 58, 44), a=0.6)   # weeds / trash at the base
    c.finish(grime=grime, soot=0.5 if burned else 0.0)
    return c
