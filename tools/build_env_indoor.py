"""AF-5 indoor raid set (Kensington row-house / trap-house interior), PS2 style.
One shared 512 atlas (assets/env/indoor/indoor_atlas.png) for every prop GLB, plus 128px tiling textures for
walls/floors/ceilings. Faces come from reference/sheet_env_rowhouses.jpg + sheet_env_underground.jpg crops where the
sheet has the piece (doors, boarded window, shelving, chair, crate) and are hand-painted (numpy) otherwise."""
import sys, os, json
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, rotm
from envlib import Sheet, Atlas, shade, solid, posterize, save_glb
import paint as P
# c16 fix: UVs are baked at box() time, so the 512 atlas size must be set at construction (default 256 doubled every prop UV)
_mi = Mesh.__init__
def _mi2(self, *a, **k):
    _mi(self, *a, **k); self.tex_size = (512, 512)
Mesh.__init__ = _mi2

OUT = 'assets/env/indoor'; os.makedirs(OUT, exist_ok=True)
RH = Sheet('reference/sheet_env_rowhouses.jpg')
UG = Sheet('reference/sheet_env_underground.jpg')
INFO = {}
rnd = np.random.default_rng(5)

def to_im(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), 'RGB')

def vnoise(w, h, cell, seed, oct=3):
    return P.value_noise(w, h, cell, seed, oct)

# ------------------------------------------------------------------ tiling textures (128 px)
def wallpaper(seed, base, stripe, damage=0.35):
    w = h = 128
    a = np.ones((h, w, 3)) * np.array(base)
    # vertical damask-ish stripes + small motif
    for x in range(0, w, 16):
        a[:, x:x + 3] = a[:, x:x + 3] * 0.82 + np.array(stripe) * 0.18
    yy, xx = np.mgrid[0:h, 0:w]
    motif = ((np.sin(xx / 16 * 2 * np.pi + 1.0) * np.cos(yy / 16 * 2 * np.pi)) > 0.75)
    a[motif] = a[motif] * 0.85 + np.array(stripe) * 0.15
    n = vnoise(w, h, 16, seed)[..., None]
    a *= 0.8 + 0.3 * n
    # water stains (brown tide marks from the top)
    st = vnoise(w, h, 32, seed + 3, 2)
    stain = np.clip((st - 0.55) * 4 * (1 - yy / h)[..., ] , 0, 1)[..., None]
    a = a * (1 - 0.45 * stain) + np.array([0.35, 0.27, 0.15]) * 0.45 * stain
    # peeling: patches showing grey plaster with dark edges
    pl = vnoise(w, h, 12, seed + 7, 2)
    peel = pl > (1 - damage * 0.55)
    edge = (pl > (1 - damage * 0.55 - 0.035)) & ~peel
    a[peel] = np.array([0.55, 0.53, 0.5]) * (0.75 + 0.3 * vnoise(w, h, 4, seed + 9, 1)[peel][..., None])
    a[edge] = a[edge] * 0.45
    # dirt band near the floor (bottom of the texture = floor side)
    a *= (0.78 + 0.22 * np.clip((h - yy) / 30.0, 0, 1))[..., None]
    g = a.mean(2, keepdims=True); a = (g + (a - g) * 0.7) * 0.85
    return posterize(to_im(a).convert('RGBA'), 40)

def plank_floor(seed):
    w = h = 128
    a = np.ones((h, w, 3)) * np.array([0.36, 0.25, 0.16])
    for i, y in enumerate(range(0, h, 16)):
        tone = 0.75 + 0.35 * rnd.random()
        a[y:y + 16] *= tone
        a[y:y + 1] *= 0.35
        off = int(rnd.integers(0, 128))
        a[y:y + 16, off % w:off % w + 1] *= 0.4
    g = vnoise(w, h, 3, seed, 2)
    a *= (0.85 + 0.25 * g)[..., None]
    grime = vnoise(w, h, 32, seed + 1, 2)
    a *= (0.65 + 0.4 * grime)[..., None]
    return posterize(to_im(a).convert('RGBA'), 40)

def linoleum(seed):
    w = h = 128
    yy, xx = np.mgrid[0:h, 0:w]
    chk = ((xx // 32 + yy // 32) % 2).astype(float)
    a = np.where(chk[..., None] > 0, np.array([0.62, 0.6, 0.52]), np.array([0.28, 0.26, 0.24]))
    a = a * (0.75 + 0.35 * vnoise(w, h, 24, seed, 3))[..., None]
    burn = vnoise(w, h, 40, seed + 5, 2) > 0.72
    a[burn] *= 0.55
    a[(xx % 32 == 0) | (yy % 32 == 0)] *= 0.6
    return posterize(to_im(a).convert('RGBA'), 40)

def ceiling(seed):
    w = h = 128
    a = np.ones((h, w, 3)) * np.array([0.62, 0.6, 0.55])
    a *= (0.85 + 0.2 * vnoise(w, h, 8, seed, 3))[..., None]
    st = vnoise(w, h, 48, seed + 2, 3)
    ring = (np.abs(st - 0.62) < 0.03)
    stain = np.clip((st - 0.6) * 3, 0, 1)[..., None]
    a = a * (1 - 0.5 * stain) + np.array([0.42, 0.33, 0.18]) * 0.5 * stain
    a[ring] *= 0.6
    # cracked plaster
    for _ in range(5):
        x, y = rnd.integers(0, w, 2)
        for k in range(40):
            x = (x + rnd.integers(-1, 2)) % w; y = (y + 1) % h
            a[y, x] *= 0.45
    return posterize(to_im(a).convert('RGBA'), 40)

def carpet(seed):
    w = h = 128
    a = np.ones((h, w, 3)) * np.array([0.32, 0.18, 0.17])
    a *= (0.7 + 0.45 * vnoise(w, h, 2, seed, 2))[..., None]
    a *= (0.6 + 0.5 * vnoise(w, h, 36, seed + 4, 2))[..., None]
    return posterize(to_im(a).convert('RGBA'), 40)

def plaster_dark(seed):
    w = h = 128
    a = np.ones((h, w, 3)) * np.array([0.42, 0.4, 0.37])
    a *= (0.75 + 0.35 * vnoise(w, h, 12, seed, 3))[..., None]
    a *= (0.75 + 0.3 * vnoise(w, h, 40, seed + 1, 2))[..., None]
    return posterize(to_im(a).convert('RGBA'), 40)

TILES = {
    'in_wallpaper_green': wallpaper(11, (0.38, 0.45, 0.33), (0.62, 0.6, 0.42), 0.45),
    'in_wallpaper_rose': wallpaper(12, (0.52, 0.36, 0.33), (0.7, 0.6, 0.48), 0.4),
    'in_wallpaper_cream': wallpaper(13, (0.58, 0.53, 0.4), (0.4, 0.36, 0.26), 0.55),
    'in_floor_wood': plank_floor(21),
    'in_floor_lino': linoleum(22),
    'in_ceiling': ceiling(23),
    'in_carpet': carpet(24),
    'in_plaster': plaster_dark(25),
}
for k, im in TILES.items():
    im.save(f'{OUT}/tile_{k}.png')
# basement walls: the underground sheet's modular wall segment (concrete + painted band)
bw = posterize(UG.rect((34, 84, 266, 290), 128, 128).convert('RGBA'), 40)
bw.save(f'{OUT}/tile_in_basement.png')

# ------------------------------------------------------------------ shared prop atlas (512)
A = Atlas(512)
def painted(w, h, base, seed, amt=0.25, cell=4, grime=0.3):
    a = np.ones((h, w, 3)) * np.array(base)
    a *= (1 - amt + 2 * amt * vnoise(w, h, cell, seed, 2))[..., None]
    a *= (1 - grime + grime * vnoise(w, h, max(8, w // 3), seed + 1, 2) * 1.3)[..., None]
    return to_im(a)

R = {}
# sheet crops
R['door_white'] = A.add('door_white', shade(RH.rect((33, 375, 85, 466), 48, 96), 0.85))
R['door_green'] = A.add('door_green', shade(RH.rect((100, 375, 152, 466), 48, 96), 0.85))
R['door_red'] = A.add('door_red', shade(RH.rect((168, 375, 223, 466), 48, 96), 0.85))
R['window_board'] = A.add('window_board', RH.rect((552, 377, 601, 463), 48, 80))
R['shelf'] = A.add('shelf', UG.rect((800, 551, 958, 688), 96, 80))
R['crate'] = A.add('crate', RH.rect((1141, 668, 1212, 730), 48, 40))
R['wall_light'] = A.add('wall_light', UG.rect((312, 741, 355, 805), 16, 24))
# painted
def stripes(w, h, base, line, period, seed):
    im = painted(w, h, base, seed, 0.12, 3, 0.35)
    d = ImageDraw.Draw(im)
    for x in range(0, w, period):
        d.line([(x, 0), (x, h)], fill=tuple(int(c * 255) for c in line))
    return im
mat = stripes(96, 48, (0.62, 0.6, 0.55), (0.42, 0.45, 0.55), 6, 31)
ma = np.asarray(mat).astype(float) / 255
st = vnoise(96, 48, 14, 32, 2)
ma = ma * (1 - 0.5 * np.clip((st - 0.5) * 3, 0, 1)[..., None]) + np.array([0.4, 0.32, 0.12]) * 0.5 * np.clip((st - 0.5) * 3, 0, 1)[..., None]
R['mattress_top'] = A.add('mattress_top', to_im(ma))
R['mattress_side'] = A.add('mattress_side', stripes(96, 12, (0.55, 0.53, 0.5), (0.35, 0.38, 0.48), 6, 33))
R['fabric'] = A.add('fabric', painted(64, 64, (0.36, 0.27, 0.2), 34, 0.3, 2, 0.4))
R['fabric_dark'] = A.add('fabric_dark', painted(32, 32, (0.22, 0.17, 0.13), 35, 0.3, 2, 0.3))
R['wood'] = A.add('wood', painted(64, 32, (0.38, 0.27, 0.17), 36, 0.2, 6, 0.3))
R['wood_dark'] = A.add('wood_dark', painted(32, 32, (0.2, 0.14, 0.09), 37, 0.2, 4, 0.2))
R['metal'] = A.add('metal', painted(32, 32, (0.45, 0.46, 0.47), 38, 0.15, 4, 0.35))
R['rust'] = A.add('rust', painted(64, 64, (0.36, 0.22, 0.13), 39, 0.35, 3, 0.4))
R['offwhite'] = A.add('offwhite', painted(48, 64, (0.72, 0.7, 0.62), 40, 0.1, 6, 0.45))
# fridge front with a handle + grime streaks
fr = painted(48, 96, (0.7, 0.68, 0.6), 41, 0.08, 8, 0.45); d = ImageDraw.Draw(fr)
d.line([(0, 34), (48, 34)], fill=(60, 58, 52)); d.rectangle([40, 8, 42, 28], fill=(90, 90, 92)); d.rectangle([40, 40, 42, 70], fill=(90, 90, 92))
R['fridge_front'] = A.add('fridge_front', fr)
# kitchen cabinet front
cb = painted(96, 48, (0.42, 0.3, 0.2), 42, 0.15, 5, 0.35); d = ImageDraw.Draw(cb)
for x in range(0, 96, 24):
    d.rectangle([x + 2, 14, x + 21, 45], outline=(40, 28, 18)); d.rectangle([x + 10, 18, x + 13, 20], fill=(150, 140, 110))
d.rectangle([0, 0, 95, 10], fill=(70, 50, 34))
R['cabinet'] = A.add('cabinet', cb)
R['counter_top'] = A.add('counter_top', painted(96, 24, (0.55, 0.53, 0.47), 43, 0.15, 3, 0.4))
# TV: bezel + glowing screen
tv = Image.new('RGB', (48, 40), (24, 24, 26)); d = ImageDraw.Draw(tv)
scr = np.ones((28, 36, 3)) * np.array([0.35, 0.5, 0.75]); scr *= (0.6 + 0.6 * vnoise(36, 28, 2, 44, 1))[..., None]
for y in range(0, 28, 2): scr[y] *= 0.7
tv.paste(to_im(scr), (4, 4))
R['tv_front'] = A.add('tv_front', tv)
R['plastic_dark'] = A.add('plastic_dark', painted(16, 16, (0.1, 0.1, 0.11), 45, 0.1, 4, 0.2))
# stash: taped bricks, cash, scale
br = painted(32, 16, (0.85, 0.83, 0.76), 46, 0.08, 3, 0.15); d = ImageDraw.Draw(br); d.line([(0, 8), (32, 8)], fill=(150, 140, 110)); d.line([(16, 0), (16, 16)], fill=(150, 140, 110))
R['brick_kilo'] = A.add('brick_kilo', br)
cs = painted(32, 16, (0.42, 0.52, 0.36), 47, 0.12, 2, 0.2); d = ImageDraw.Draw(cs); d.rectangle([12, 0, 18, 15], fill=(200, 190, 150))
R['cash'] = A.add('cash', cs)
R['bulb_glow'] = A.add('bulb_glow', solid((1.0, 0.92, 0.7)))
R['cord'] = A.add('cord', solid((0.06, 0.06, 0.06)))
# trash: bag black plastic, paper, cans
R['bag'] = A.add('bag', painted(32, 32, (0.07, 0.07, 0.08), 48, 0.5, 3, 0.2))
R['paper'] = A.add('paper', painted(32, 32, (0.6, 0.57, 0.5), 49, 0.3, 2, 0.5))
R['can'] = A.add('can', painted(16, 16, (0.55, 0.2, 0.18), 50, 0.3, 2, 0.3))
R['plywood'] = A.add('plywood', painted(64, 64, (0.55, 0.45, 0.3), 51, 0.18, 3, 0.35))
R['step_tread'] = A.add('step_tread', painted(64, 16, (0.3, 0.21, 0.14), 52, 0.2, 3, 0.4))
R['step_riser'] = A.add('step_riser', painted(64, 16, (0.48, 0.45, 0.4), 53, 0.15, 3, 0.45))
# c16 front door: solid painted panel door (deep red, 6 raised panels, peephole, deadbolt plate, house number)
def front_door_tex():
    w, h = 64, 128
    a = np.ones((h, w, 3)) * np.array([0.46, 0.09, 0.07])
    a *= (0.9 + 0.2 * vnoise(w, h, 6, 61, 2))[..., None]
    im = to_im(a); d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], outline=(30, 8, 6)); d.rectangle([1, 1, w - 2, h - 2], outline=(150, 40, 30))
    for (x0, y0, x1, y1) in [(7, 8, 29, 44), (34, 8, 56, 44), (7, 52, 29, 70), (34, 52, 56, 70), (7, 78, 29, 118), (34, 78, 56, 118)]:
        d.rectangle([x0, y0, x1, y1], outline=(28, 6, 5)); d.rectangle([x0 + 1, y0 + 1, x1 - 1, y1 - 1], outline=(190, 70, 55))
        d.rectangle([x0 + 3, y0 + 3, x1 - 3, y1 - 3], fill=(96, 20, 15))
    d.ellipse([29, 46, 34, 51], fill=(200, 190, 150), outline=(20, 20, 20))       # peephole
    d.rectangle([48, 59, 54, 64], fill=(210, 180, 90), outline=(60, 50, 20))      # deadbolt plate
    d.rectangle([22, 28, 41, 38], fill=(205, 185, 120), outline=(60, 50, 20))     # house number plate
    for i in range(4): d.line([(24 + i * 4, 30), (24 + i * 4, 36)], fill=(40, 30, 10))
    return im
R['door_front'] = A.add('door_front', front_door_tex())
R['brass'] = A.add('brass', painted(16, 16, (0.75, 0.6, 0.25), 62, 0.12, 3, 0.2))
A.img.save(f'{OUT}/indoor_atlas.png')

def u(k): return R[k]
def out(name, m, extra=None):
    m.tex_size = (512, 512)
    n = save_glb(f'{OUT}/{name}.glb', name, m, A.img, None, extra_mats=extra)
    INFO[name] = n; print(f'{name:16s} {n:4d} tris')

def box(m, c, s, k, faces=None):
    """box with every face (or per-face dict) from atlas rect(s)."""
    if isinstance(k, dict):
        uv = {f: u(v) for f, v in k.items()}
    else:
        uv = {f: u(k) for f in ('px', 'nx', 'py', 'ny', 'pz', 'nz')}
    m.box('atlas', c, s, uv=uv)

# ------------------------------------------------------------------ props (origin on the floor, front = +Z)
def door(name, face):
    m = Mesh()   # hinge at x=0, door spans +x
    box(m, (0.45, 1.025, 0), (0.9, 2.05, 0.05), {'pz': face, 'nz': face, 'px': 'wood_dark', 'nx': 'wood_dark', 'py': 'wood_dark', 'ny': 'wood_dark'})
    box(m, (0.8, 1.0, 0.045), (0.06, 0.03, 0.05), 'metal')   # knob
    box(m, (0.8, 1.0, -0.045), (0.06, 0.03, 0.05), 'metal')
    out(name, m)
door('in_door_white', 'door_white'); door('in_door_green', 'door_green'); door('in_door_red', 'door_red')

m = Mesh(); m.plane('atlas', (0, 0, 0), 1.0, 1.3, uv=u('window_board')); box(m, (0, 0, -0.03), (1.1, 1.4, 0.04), 'plywood'); out('in_window_boarded', m)

m = Mesh()
box(m, (0, 0.11, 0), (1.9, 0.22, 1.0), {'py': 'mattress_top', 'ny': 'mattress_side', 'px': 'mattress_side', 'nx': 'mattress_side', 'pz': 'mattress_side', 'nz': 'mattress_side'})
out('in_mattress', m)

m = Mesh()
box(m, (0, 0.22, 0.05), (2.0, 0.44, 0.8), 'fabric'); box(m, (0, 0.62, -0.28), (2.0, 0.5, 0.24), 'fabric')
box(m, (-0.92, 0.55, 0.05), (0.18, 0.3, 0.8), 'fabric_dark'); box(m, (0.92, 0.55, 0.05), (0.18, 0.3, 0.8), 'fabric_dark')
box(m, (-0.4, 0.47, 0.12), (0.9, 0.1, 0.6), 'fabric_dark')   # sagging cushion
out('in_couch', m)

m = Mesh()
box(m, (0, 0.42, 0), (1.0, 0.05, 0.55), 'wood')
for sx in (-0.45, 0.45):
    for sz in (-0.22, 0.22): box(m, (sx, 0.2, sz), (0.05, 0.4, 0.05), 'wood_dark')
out('in_coffee_table', m)

m = Mesh()
box(m, (0, 0.25, 0), (0.62, 0.5, 0.5), 'crate')
box(m, (0, 0.72, 0.0), (0.56, 0.44, 0.42), {'pz': 'tv_front', 'nz': 'plastic_dark', 'px': 'plastic_dark', 'nx': 'plastic_dark', 'py': 'plastic_dark', 'ny': 'plastic_dark'})
out('in_tv_crate', m)

m = Mesh()
box(m, (0, 0.44, 0), (2.4, 0.88, 0.6), {'pz': 'cabinet', 'nz': 'wood_dark', 'px': 'wood_dark', 'nx': 'wood_dark', 'py': 'counter_top', 'ny': 'wood_dark'})
box(m, (0.5, 0.9, 0.0), (0.5, 0.04, 0.4), 'metal')   # sink lip
out('in_counter', m)

m = Mesh()
box(m, (0, 0.85, 0), (0.72, 1.7, 0.7), {'pz': 'fridge_front', 'nz': 'offwhite', 'px': 'offwhite', 'nx': 'offwhite', 'py': 'offwhite', 'ny': 'offwhite'})
out('in_fridge', m)

m = Mesh()
box(m, (0, 0.74, 0), (1.2, 0.05, 0.8), 'wood')
for sx in (-0.55, 0.55):
    for sz in (-0.35, 0.35): box(m, (sx, 0.36, sz), (0.05, 0.72, 0.05), 'wood_dark')
out('in_table', m)

m = Mesh()   # folding chair
box(m, (0, 0.45, 0), (0.42, 0.04, 0.42), 'metal'); box(m, (0, 0.72, -0.2), (0.42, 0.34, 0.03), 'metal')
for sx in (-0.19, 0.19):
    for sz in (-0.19, 0.19): box(m, (sx, 0.22, sz), (0.025, 0.45, 0.025), 'metal')
out('in_chair', m)

m = Mesh()   # bare bulb on a cord (hangs from y=0 down to y=-0.5)
box(m, (0, -0.22, 0), (0.015, 0.44, 0.015), 'cord')
m.box('glow', (0, -0.5, 0), (0.08, 0.11, 0.08))
out('in_bulb', m, extra={'glow': dict(color=(1.0, 0.9, 0.65, 1), emissive=(1.0, 0.82, 0.5))})

m = Mesh()   # trash pile: bags, paper, cans
for i, (x, z, s) in enumerate([(0, 0, 0.5), (0.4, 0.2, 0.38), (-0.35, 0.25, 0.42), (0.15, -0.3, 0.3)]):
    m.box('atlas', (x, s * 0.4, z), (s, s * 0.8, s * 0.9), R=rotm(0, 0.4 * i, 0.1), uv={f: u('bag') for f in ('px', 'nx', 'py', 'ny', 'pz', 'nz')})
for x, z in [(0.6, -0.1), (-0.6, -0.2), (0.0, 0.55)]:
    box(m, (x, 0.02, z), (0.35, 0.02, 0.25), 'paper')
for x, z in [(0.3, 0.5), (-0.5, 0.45), (0.65, 0.35)]:
    m.cyl('atlas', (x, 0, z), (x, 0.12, z), 0.033, seg=6, uv=u('can'))
out('in_trash', m)

m = Mesh()   # stash table: table + taped kilo bricks + cash stacks + scale
box(m, (0, 0.74, 0), (1.4, 0.05, 0.8), 'wood')
for sx in (-0.65, 0.65):
    for sz in (-0.35, 0.35): box(m, (sx, 0.36, sz), (0.05, 0.72, 0.05), 'wood_dark')
for i in range(6):
    box(m, (-0.5 + (i % 3) * 0.26, 0.8 + (i // 3) * 0.08, -0.15), (0.24, 0.08, 0.16), 'brick_kilo')
for i in range(5):
    box(m, (0.25 + (i % 3) * 0.17, 0.79 + (i // 3) * 0.05, 0.15), (0.16, 0.05, 0.08), 'cash')
box(m, (0.45, 0.8, -0.2), (0.22, 0.06, 0.18), 'metal')
out('in_stash_table', m)

m = Mesh()   # basement furnace + flue
box(m, (0, 0.8, 0), (0.95, 1.6, 0.8), 'rust')
m.cyl('atlas', (0.2, 1.6, 0), (0.2, 2.6, 0), 0.12, seg=8, uv=u('metal'))
out('in_furnace', m)

m = Mesh()   # shelving unit (sheet crop on the front)
box(m, (0, 0.9, 0), (1.2, 1.8, 0.4), {'pz': 'shelf', 'nz': 'metal', 'px': 'metal', 'nx': 'metal', 'py': 'metal', 'ny': 'metal'})
out('in_shelf', m)

def stairs(name, n, rise, run, width):
    m = Mesh()
    sr = rise / n; sd = run / n
    for i in range(n):
        y = sr * (i + 1); z = -sd * i   # first step at z=0, climbing toward -z
        box(m, (0, y / 2, z - sd / 2), (width, y, sd), {'py': 'step_tread', 'pz': 'step_riser', 'nz': 'step_riser', 'px': 'step_riser', 'nx': 'step_riser', 'ny': 'step_riser'})
    out(name, m)
stairs('in_stairs_up', 13, 3.0, 3.4, 1.15)


# ------------------------------------------------------------------ c16: cover + door set
m = Mesh()   # dresser 1.0 x 0.9 x 0.45
box(m, (0, 0.45, 0), (1.0, 0.9, 0.45), {'pz': 'cabinet', 'nz': 'wood_dark', 'px': 'wood_dark', 'nx': 'wood_dark', 'py': 'wood', 'ny': 'wood_dark'})
out('in_dresser', m)

m = Mesh()   # wardrobe 1.0 x 1.9 x 0.55 (high cover)
box(m, (0, 0.95, 0), (1.0, 1.9, 0.55), {'pz': 'cabinet', 'nz': 'wood_dark', 'px': 'wood_dark', 'nx': 'wood_dark', 'py': 'wood_dark', 'ny': 'wood_dark'})
box(m, (0, 1.3, 0.28), (0.02, 1.2, 0.02), 'metal')
out('in_wardrobe', m)

m = Mesh()   # washer / dryer
box(m, (0, 0.43, 0), (0.7, 0.86, 0.7), {'pz': 'offwhite', 'nz': 'offwhite', 'px': 'offwhite', 'nx': 'offwhite', 'py': 'metal', 'ny': 'offwhite'})
m.cyl('atlas', (0, 0.48, 0.352), (0, 0.48, 0.365), 0.2, seg=8, uv=u('plastic_dark'))
out('in_washer', m)

m = Mesh()   # stacked cardboard boxes 0.8 x 0.9 x 0.8
box(m, (-0.18, 0.2, 0), (0.46, 0.4, 0.5), 'plywood'); box(m, (0.26, 0.17, 0.05), (0.38, 0.34, 0.42), 'plywood')
box(m, (-0.05, 0.58, 0.02), (0.52, 0.36, 0.46), 'plywood')
box(m, (0.0, 0.2, -0.05), (0.04, 0.4, 0.5), 'paper')
out('in_boxes', m)

m = Mesh()   # iron bed: frame + mattress (2.0 x 0.55 x 1.0)
box(m, (0, 0.18, 0), (2.0, 0.06, 1.0), 'metal')
for sx in (-0.97, 0.97):
    for sz in (-0.47, 0.47): box(m, (sx, 0.09, sz), (0.05, 0.18, 0.05), 'metal')
box(m, (-0.99, 0.5, 0), (0.04, 0.6, 1.0), 'metal')
box(m, (0.0, 0.31, 0), (1.9, 0.2, 0.92), {'py': 'mattress_top', 'ny': 'mattress_side', 'px': 'mattress_side', 'nx': 'mattress_side', 'pz': 'mattress_side', 'nz': 'mattress_side'})
out('in_bedframe', m)

m = Mesh()   # flipped table used as a barricade: top stands on its edge, legs stick out sideways (1.2 wide x 0.8 high)
box(m, (0, 0.4, 0), (1.2, 0.8, 0.05), 'wood')
for sx in (-0.5, 0.5):
    for sy in (0.12, 0.68): box(m, (sx, sy, 0.3), (0.05, 0.05, 0.6), 'wood_dark')
out('in_table_flip', m)

m = Mesh()   # floor lamp: pole + glowing shade
box(m, (0, 0.7, 0), (0.03, 1.4, 0.03), 'metal')
box(m, (0, 0.03, 0), (0.28, 0.06, 0.28), 'metal')
m.box('glow', (0, 1.5, 0), (0.3, 0.26, 0.3))
out('in_lamp', m, extra={'glow': dict(color=(1.0, 0.85, 0.55, 1), emissive=(1.0, 0.78, 0.45))})

m = Mesh()   # security screen door (hinge at x=0, spans +x): metal frame + bars
box(m, (0.5, 1.0, 0), (1.0, 0.05, 0.04), 'metal'); box(m, (0.5, 2.05, 0), (1.0, 0.05, 0.04), 'metal'); box(m, (0.5, 0.95, 0), (1.0, 0.05, 0.04), 'metal')
box(m, (0.02, 1.02, 0), (0.05, 2.1, 0.04), 'metal'); box(m, (0.98, 1.02, 0), (0.05, 2.1, 0.04), 'metal')
for i in range(1, 7): box(m, (i * 0.14, 1.02, 0), (0.02, 2.0, 0.02), 'metal')
box(m, (0.85, 1.0, 0.03), (0.07, 0.04, 0.05), 'rust')
out('in_screen_door', m)

m = Mesh()   # door frame (opening 1.1 wide x 2.15): jambs + header + threshold
box(m, (-0.58, 1.1, 0), (0.1, 2.2, 0.26), 'wood_dark'); box(m, (0.58, 1.1, 0), (0.1, 2.2, 0.26), 'wood_dark')
box(m, (0, 2.2, 0), (1.3, 0.12, 0.26), 'wood_dark'); box(m, (0, 0.02, 0), (1.1, 0.04, 0.26), 'metal')
out('in_door_frame', m)

m = Mesh()   # c16 front door leaf: hinge x=0, spans +x 0.9, solid painted panels both sides + brass knob + deadbolt
box(m, (0.45, 1.025, 0), (0.9, 2.05, 0.05), {'pz': 'door_front', 'nz': 'door_front', 'px': 'wood_dark', 'nx': 'wood_dark', 'py': 'wood_dark', 'ny': 'wood_dark'})
for zz in (0.045, -0.045):
    box(m, (0.8, 1.0, zz), (0.07, 0.07, 0.05), 'brass'); box(m, (0.8, 1.2, zz), (0.05, 0.1, 0.04), 'brass')
out('in_door_front', m)

m = Mesh()   # rubble pile (hole in the party wall)
for i, (x, z, sx, sy, sz) in enumerate([(0, 0, 0.5, 0.3, 0.4), (0.35, 0.2, 0.3, 0.22, 0.3), (-0.3, 0.25, 0.35, 0.4, 0.3), (0.1, -0.3, 0.28, 0.5, 0.25), (-0.1, 0.05, 0.3, 0.55, 0.3)]):
    m.box('atlas', (x, sy / 2, z), (sx, sy, sz), R=rotm(0, 0.5 * i, 0.15), uv={f: u('offwhite' if i % 2 else 'rust') for f in ('px', 'nx', 'py', 'ny', 'pz', 'nz')})
out('in_rubble', m)

json.dump(INFO, open(f'{OUT}/indoor.json', 'w'), indent=1)
print('total tris', sum(INFO.values()))
