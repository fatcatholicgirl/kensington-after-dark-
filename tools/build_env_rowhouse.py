"""Kensington row-house district set from reference/sheet_env_rowhouses.jpg -> assets/env/rh_*.glb.
Facades = perspective-rectified sheet crops; relief (cornices, brackets, sills, stoops, railings, awnings) as
low-poly geometry textured from the sheet; railings/fences/decals are alpha cards cut from the sheet."""
import sys, os, json, math
import numpy as np
from PIL import Image, ImageEnhance
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, rotm
from envlib import Sheet, Atlas, shade, solid, flip, posterize, save_glb, bleed
import build_env_street as BS

OUT = 'assets/env'
S = Sheet('reference/sheet_env_rowhouses.jpg')
INFO = {}

# ---------------------------------------------------------------- tiling textures (TEXTURE EXAMPLES row)
SW = dict(brick=(1069, 787, 1133, 849), stucco=(1149, 787, 1209, 849), concrete=(1225, 787, 1274, 849), siding=(1289, 787, 1347, 849),
          asphalt=(1361, 787, 1419, 849), hazard=(1434, 787, 1481, 849), sidewalk=(36, 790, 106, 826))
T = {}
for k, box in SW.items():
    im = posterize(S.rect(box, 128, 128).convert('RGBA')); im.save(f'{OUT}/tile_rh_{k}.png'); T['rh_' + k] = (im, False)
T['rh_roof'] = (ImageEnhance.Brightness(T['rh_asphalt'][0]).enhance(0.5), False)
T['rh_brickdark'] = (ImageEnhance.Brightness(T['rh_brick'][0]).enhance(0.7), False)

def out(name, m, A, group, cards=False, extra=None):
    m.tex_size = (A.size, A.size)
    A.img.save(f'{OUT}/{name}_atlas.png')
    tiles = {k: v for k, v in T.items() if k in m.prims}
    if 'cards' in m.prims: tiles['cards'] = (A.img, True)
    n = save_glb(f'{OUT}/{name}.glb', name, m, A.img, tiles, extra_mats=extra)
    INFO[name] = dict(tris=n, group=group, atlas=A.size); print(f'{name:22s} {n:5d} tris  ({group})')

def new(size=512):
    A = Atlas(size); m = Mesh(); m.tex_size = (size, size); return A, m

def cut(box, w=None, h=None, thr=0.13):
    im = S.cutout(box, thr=thr); a = np.asarray(im)[..., 3] > 127
    r = np.nonzero(a.any(1))[0]; c = np.nonzero(a.any(0))[0]
    im = im.crop((c[0], r[0], c[-1] + 1, r[-1] + 1))
    if w: im = im.resize((w, h or max(1, int(w * im.height / im.width))), Image.NEAREST)
    return im

def mean_col(box, f=1.0):
    a = np.asarray(S.im.crop(box)).reshape(-1, 3).mean(0) / 255 * f
    return tuple(a)

# ---------------------------------------------------------------- shared relief pieces
class Kit:
    """Per-asset atlas rects for stoops, railings, trims (added on demand)."""
    SPECS = {
        'cheek': lambda: shade(S.rect((920, 200, 960, 276), 32, 64), 0.8),
        'riser': lambda: S.rect((972, 243, 1040, 255), 64, 12),
        'tread': lambda: S.rect((950, 186, 1000, 195), 64, 8),
        'stone': lambda: S.rect((236, 125, 262, 131), 32, 8),
        'dark': lambda: solid((0.10, 0.09, 0.08)),
        'trim': lambda: solid(mean_col((236, 125, 262, 131))),
        'rail': lambda: cut((1204, 376, 1298, 463), 64),
        'iron': lambda: solid((0.07, 0.07, 0.07)),
    }
    def __init__(self, A, m):
        self.A, self.m = A, m
    def __getattr__(self, k):
        if k in Kit.SPECS:
            r = self.A.add('kit_' + k, Kit.SPECS[k]()); setattr(self, k, r); return r
        raise AttributeError(k)
    def stoop(self, x, z, steps=4, w=1.5, rise=0.19, run=0.3, R=None, railing=True):
        """Front stoop: steps toward +z from the wall at z. ~100-170 tris."""
        m = self.m; L = steps * run + 0.5; Ht = steps * rise
        Rm = np.eye(3) if R is None else R
        def P(px, py, pz): return Rm @ np.array([px, py, pz]) + np.array([x, 0, z])
        m.box('atlas', P(0, Ht / 2, 0.25), (w, Ht, 0.5), R=Rm, uv={'pz': self.riser, 'py': self.tread, 'px': self.cheek, 'nx': self.cheek, 'nz': self.dark, 'ny': self.dark})
        for i in range(steps):
            h = rise * (steps - i); zz = 0.5 + run * (i + 0.5)
            m.box('atlas', P(0, h / 2, zz), (w - 0.3, h, run), R=Rm, uv={'pz': self.riser, 'py': self.tread, 'px': self.cheek, 'nx': self.cheek, 'nz': self.dark, 'ny': self.dark}, faces=('pz', 'py'))
        for sx in (-1, 1):   # newel posts
            m.box('atlas', P(sx * (w / 2 - 0.075), Ht + 0.55, 0.5 + steps * run), (0.2, 0.4, 0.2), R=Rm, uv=self.cheek)
        for sx in (-1, 1):   # sloped cheek walls (extruded trapezoid)
            poly = [(0, 0), (L, 0), (L, 0.35), (0.5, Ht + 0.35), (0, Ht + 0.35)]
            poly = [(pz, py) for pz, py in poly]
            Rc = Rm @ rotm(0, -90, 0)
            m.extrude('atlas', poly, 0.15, origin=P(sx * (w / 2 - 0.075), 0, 0), R=Rc, uv=self.cheek)
        if railing:   # black iron: sloped handrail + balusters + top rail along the landing (geometry, reads at 640x480)
            for sx in (-1, 1):
                xr = sx * (w / 2 - 0.075)
                p0 = P(xr, Ht + 0.95, 0.35); p1 = P(xr, 0.95, 0.5 + steps * run + 0.1)
                m.cyl('atlas', p0, p1, 0.025, seg=4, uv=self.iron, caps=False, smooth=False)
                m.cyl('atlas', P(xr, Ht + 0.95, -0.02), p0, 0.025, seg=4, uv=self.iron, caps=False, smooth=False)
                for k in sorted({0, steps // 2, steps}):
                    zz = 0.5 + run * k; yb = Ht - rise * k + (0.35 if k else 0.0)
                    yt = Ht + 0.95 - (Ht * (zz - 0.35) / (steps * run + 0.25))
                    m.box('atlas', P(xr, (yb + yt) / 2, zz), (0.025, max(0.1, yt - yb), 0.025), R=Rm, uv=self.iron, faces=('px', 'nx', 'pz', 'nz'))
                m.box('atlas', P(xr, Ht + 0.5, 0.1), (0.025, 0.9, 0.025), R=Rm, uv=self.iron, faces=('px', 'nx', 'pz', 'nz'))
    def cornice(self, x0, x1, y, z, strip, depth=0.45, h=0.55, brackets=4, R=None, zdir=1):
        m = self.m; Rm = np.eye(3) if R is None else R
        def P(px, py, pz): return Rm @ np.array([px, py, pz])
        m.box('atlas', P((x0 + x1) / 2, y, z + zdir * depth / 2), (x1 - x0 + 0.2, h, depth), R=Rm,
              uv={'pz': strip, 'nz': strip, 'py': self.dark, 'ny': self.trim, 'px': self.trim, 'nx': self.trim})
        for i in range(brackets):
            bx = x0 + 0.15 + (x1 - x0 - 0.3) * i / max(1, brackets - 1)
            m.box('atlas', P(bx, y - h / 2 - 0.2, z + zdir * depth * 0.4), (0.16, 0.4, depth * 0.8), R=Rm, uv=self.trim)
    def sill(self, x, y, z, w, R=None):
        Rm = np.eye(3) if R is None else R
        self.m.box('atlas', Rm @ np.array([x, y, z + 0.07]), (w, 0.09, 0.16), R=Rm, uv={'pz': self.stone, 'py': self.trim, 'ny': self.dark, 'px': self.trim, 'nx': self.trim, 'nz': self.trim})

def facade_house(name, quad, tw, th, W, H, D, sills=(), stoops=(), group='buildings', extra=None, abandoned=False):
    A, m = new(512)
    front = shade(S.warp(quad, tw, th), 0.85)
    rf = A.add('front', front); K = Kit(A, m); strip = A.add('strip', front.crop((0, 0, tw, max(6, th // 22))).resize((256, 12), Image.BOX))
    m.box('atlas', (0, H / 2, 0), (W, H, D), uv={'pz': rf, 'py': K.dark, 'ny': K.dark, 'px': K.dark, 'nx': K.dark, 'nz': K.dark}, faces=('pz',))
    tiled = lambda c, s, faces, mat='rh_brick', t=1.4: m.box(mat, c, s, tile=t, faces=faces)
    tiled((0, H / 2, 0), (W, H, D), ('px', 'nx', 'nz'))
    m.box('rh_roof', (0, H, 0), (W, 0.02, D), tile=2.5, faces=('py',))
    K.cornice(-W / 2, W / 2, H - 0.3, D / 2, strip, brackets=max(3, int(W / 1.4)))
    for (u, v, wf) in sills:
        K.sill(-W / 2 + u * W, H * (1 - v), D / 2, wf * W * 1.25)
    for (u, v, wf) in sills:
        if v < 0.5: K.sill(-W / 2 + u * W, H * (1 - v + 0.2), D / 2, wf * W * 1.35)   # stone lintel over upper windows
    for (u, steps) in stoops:
        K.stoop(-W / 2 + u * W, D / 2, steps)
    m.box('atlas', (0, 0.3, D / 2 + 0.04), (W, 0.6, 0.08), uv={'pz': K.cheek, 'py': K.trim, 'px': K.trim, 'nx': K.trim, 'ny': K.dark, 'nz': K.dark})  # stone plinth
    # rear ell + back door/windows + roof hatch + gutter
    ew = W * 0.6 if W < 8 else W / 3 * 0.6
    for ex in ([0.0] if W < 8 else [-W / 3, 0.0, W / 3]):
        m.box('rh_brickdark', (ex + (W if W < 8 else W / 3) * 0.2, 3.0, -D / 2 - 2.0), (ew, 6.0, 4.0), tile=1.4, faces=('px', 'nx', 'nz'))
        m.box('rh_roof', (ex + (W if W < 8 else W / 3) * 0.2, 6.0, -D / 2 - 2.0), (ew, 0.02, 4.0), tile=2.5, faces=('py',))
        m.box('atlas', (ex + (W if W < 8 else W / 3) * 0.2, 1.1, -D / 2 - 4.03), (0.9, 2.1, 0.06), uv=K.dark)
        m.box('atlas', (ex + (W if W < 8 else W / 3) * 0.2, 4.0, -D / 2 - 4.03), (0.8, 1.3, 0.06), uv=K.dark)
        m.box('atlas', (ex - 0.6, H + 0.15, -1.0), (0.8, 0.3, 0.8), uv=K.trim)
    m.box('atlas', (0, H - 0.15, -D / 2 - 0.08), (W, 0.12, 0.16), uv=K.iron)
    # rear parapet + chimney + downspout
    tiled((0, H + 0.3, -D / 2 + 0.1), (W, 0.6, 0.2), 'all', 'rh_brickdark', 1.2)
    tiled((W / 2 - 0.7, H + 0.7, -D / 2 + 1.0), (0.6, 1.4, 0.5), 'all', 'rh_brickdark', 1.0)
    m.cyl('atlas', (W / 2 - 0.12, 0.1, D / 2 + 0.08), (W / 2 - 0.12, H - 0.4, D / 2 + 0.08), 0.06, seg=5, uv=K.iron, caps=False)
    out(name, m, A, group, extra=extra)
    return m

def corner_house():
    A, m = new(512)
    W, H, D = 6.6, 9.0, 11.0
    fr = shade(S.warp([(704, 104), (848, 121), (848, 300), (704, 304)], 240, 320), 0.85)
    sd = shade(S.warp([(628, 143), (704, 104), (704, 304), (628, 293)], 120, 320), 0.85)
    rf = A.add('front', fr); rs = A.add('side', sd); K = Kit(A, m)
    sf = A.add('sf', fr.crop((0, 0, 240, 14)).resize((240, 12))); ss = A.add('ss', sd.crop((0, 0, 120, 14)).resize((120, 12)))
    # front faces +z, left side (graffiti, faces -x) = the street-corner side
    m.box('atlas', (0, H / 2, 0), (W, H, D), uv={'pz': rf, 'nx': rs, 'py': K.dark, 'ny': K.dark, 'px': K.dark, 'nz': K.dark}, faces=('pz', 'nx'))
    # side face: texture covers only the front 2/3 of the depth; rear third is tiled brick wall
    m.box('rh_brick', (W / 2, H / 2, 0), (0.001, H, D), tile=1.4, faces=('px',))
    m.box('rh_brick', (0, H / 2, -D / 2), (W, H, 0.001), tile=1.4, faces=('nz',))
    m.box('rh_roof', (0, H, 0), (W, 0.02, D), tile=2.5, faces=('py',))
    K.cornice(-W / 2, W / 2, H - 0.3, D / 2, sf, brackets=6)
    K.cornice(-D / 2, D / 2, H - 0.3, W / 2, ss, brackets=7, R=rotm(0, -90, 0))
    # sills: front (3 windows per floor at u .2,.55,.85) and side (u .3,.7)
    for v in (0.33, 0.62):
        for u in (0.25, 0.6, 0.86):
            K.sill(-W / 2 + u * W, H * (1 - v), D / 2, 0.95)
        for u in (0.3, 0.72):
            K.sill(-D / 2 + u * D, H * (1 - v), W / 2, 0.95, R=rotm(0, -90, 0))
    K.stoop(-W / 2 + 0.88 * W, D / 2, 4)
    for v in (0.33, 0.62):
        for u in (0.25, 0.6, 0.86):
            K.sill(-W / 2 + u * W, H * (1 - v + 0.2), D / 2, 1.1)
        for u in (0.3, 0.72):
            K.sill(-D / 2 + u * D, H * (1 - v + 0.2), W / 2, 1.1, R=rotm(0, -90, 0))
    m.box('atlas', (0, 0.3, D / 2 + 0.04), (W, 0.6, 0.08), uv={'pz': K.cheek, 'py': K.trim, 'px': K.trim, 'nx': K.trim, 'ny': K.dark, 'nz': K.dark})
    m.box('atlas', (-W / 2 - 0.04, 0.3, 0), (0.08, 0.6, D), uv={'nx': K.cheek, 'py': K.trim, 'px': K.trim, 'pz': K.trim, 'ny': K.dark, 'nz': K.trim})
    for i in range(5):   # extra cornice brackets between the end ones
        m.box('atlas', (-W / 2 + 0.6 + i * (W - 1.2) / 4, H - 0.75, D / 2 + 0.2), (0.12, 0.3, 0.3), uv=K.trim)
    # rear-ell openings + fire escape on the ell's street side
    for y in (1.1, 4.0):
        m.box('atlas', (-W / 2 + 0.8 - 0.03, y, -D / 2 - 2.5), (0.06, 1.3 if y > 2 else 2.1, 0.9), uv=K.dark)
    for y in (3.0, 5.6):
        m.box('atlas', (-W / 2 + 0.8 - 0.55, y, -D / 2 - 2.5), (1.0, 0.06, 2.4), uv=K.iron)
        for dz in (-1.2, 1.2):
            m.box('atlas', (-W / 2 + 0.8 - 1.05, y + 0.45, -D / 2 - 2.5 + dz * 0.98), (0.04, 0.9, 0.04), uv=K.iron)
        m.box('atlas', (-W / 2 + 0.8 - 1.05, y + 0.9, -D / 2 - 2.5), (0.04, 0.04, 2.4), uv=K.iron)
        m.box('atlas', (-W / 2 + 0.8 - 1.05, y + 0.45, -D / 2 - 2.5), (0.02, 0.02, 2.4), uv=K.iron)
    m.box('atlas', (-W / 2 + 0.8 - 0.55, 4.3, -D / 2 - 2.5), (0.6, 0.04, 3.0), R=rotm(60, 0, 0), uv=K.iron)
    # rear ell (smaller back building, typical Philly trinity/rowhouse back), chimney, downspouts, cellar hatch
    m.box('rh_brickdark', (0.8, 3.2, -D / 2 - 2.5), (W - 1.6, 6.4, 5.0), tile=1.4)
    m.box('rh_roof', (0.8, 6.42, -D / 2 - 2.5), (W - 1.6, 0.04, 5.0), tile=2.5)
    for sgn in (-1, 1):
        m.box('rh_brickdark', (sgn * (W / 2 - 0.6), H + 0.8, -D / 2 + 1.2), (0.7, 1.6, 0.55), tile=1.0)
    m.cyl('atlas', (-W / 2 - 0.08, 0.1, -D / 2 + 0.2), (-W / 2 - 0.08, H - 0.4, -D / 2 + 0.2), 0.06, seg=6, uv=K.iron, caps=False)
    m.cyl('atlas', (W / 2 - 0.12, 0.1, D / 2 + 0.08), (W / 2 - 0.12, H - 0.4, D / 2 + 0.08), 0.06, seg=6, uv=K.iron, caps=False)
    m.box('rh_brick', (0, H + 0.25, -D / 2 + 0.1), (W, 0.5, 0.2), tile=1.2)
    # side cellar door on the street side
    cd = A.add('cellar', S.warp([(1102, 201), (1162, 201), (1186, 264), (1118, 265)], 64, 64))
    m.box('atlas', (-W / 2 - 0.45, 0.3, -1.5), (0.9, 0.04, 1.4), R=rotm(0, 0, 25), uv=cd)
    m.box('atlas', (-W / 2 - 0.45, 0.2, -1.5 - 0.72), (0.9, 0.4, 0.05), uv=K.cheek)
    m.box('atlas', (-W / 2 - 0.45, 0.2, -1.5 + 0.72), (0.9, 0.4, 0.05), uv=K.cheek)
    out('rh_corner', m, A, 'buildings')

def rear_wall():
    A, m = new(512)
    W, H = 7.0, 8.0
    f = shade(S.rect((1335, 115, 1483, 283), 256, 288), 0.85); rf = A.add('f', f); K = Kit(A, m)
    m.box('atlas', (0, H / 2, 0), (W, H, 0.4), uv={'pz': rf, 'nz': K.dark, 'py': K.trim, 'ny': K.dark, 'px': K.trim, 'nx': K.trim})
    m.box('rh_brickdark', (0, H / 2, -0.2), (W, H, 0.001), tile=1.4, faces=('nz',))
    m.box('atlas', (0, H + 0.08, 0), (W + 0.1, 0.16, 0.5), uv=K.trim)
    for sx in (-W / 2 + 0.25, W / 2 - 0.25):
        m.cyl('atlas', (sx, 0, 0.3), (sx, H, 0.3), 0.06, seg=6, uv=K.iron, caps=False)
    out('rh_rear_wall', m, A, 'buildings')

def stoop_module():
    A, m = new(256); K = Kit(A, m); K.stoop(0, 0, 5, railing=True)
    m.box('atlas', (0, 0.6, -0.05), (1.9, 1.2, 0.1), uv=K.dark, faces=())
    out('rh_stoop', m, A, 'modules')

def cellar_door():
    A, m = new(256); K = Kit(A, m)
    cd = A.add('cellar', S.warp([(1102, 201), (1162, 201), (1186, 264), (1118, 265)], 96, 96))
    ck = A.add('ck', shade(S.rect((1082, 200, 1112, 280), 32, 64), 0.8))
    W, Lz, Hb = 1.3, 1.4, 0.75
    ang = math.degrees(math.atan2(Hb - 0.12, Lz))
    m.box('atlas', (0, (Hb + 0.12) / 2 + 0.03, Lz / 2), (W, 0.06, math.hypot(Lz, Hb - 0.12)), R=rotm(ang, 0, 0), uv=cd)
    for sx in (-1, 1):
        poly = [(0, 0), (Lz, 0), (Lz, 0.12), (0, Hb)]
        m.extrude('atlas', poly, 0.14, origin=(sx * (W / 2 + 0.07), 0, 0), R=rotm(0, -90, 0), uv=ck)
    m.box('atlas', (0, Hb / 2, 0), (W + 0.28, Hb, 0.14), uv=ck)
    out('rh_cellar_door', m, A, 'modules')

def bay_window():
    A, m = new(256); K = Kit(A, m)
    f = A.add('f', S.rect((1242, 145, 1282, 248), 64, 160)); l = A.add('l', S.rect((1203, 150, 1240, 248), 48, 160))
    cap = A.add('cap', S.rect((1200, 125, 1310, 140), 128, 16)); bs = A.add('bs', S.rect((1205, 232, 1305, 250), 128, 24))
    w, d, h = 1.2, 0.6, 2.0
    m.box('atlas', (0, h / 2, d), (w, h, 0.05), uv=f, faces=('pz',))
    for sx in (-1, 1):
        R = rotm(0, sx * 45, 0); c = np.array([sx * (w / 2 + d * 0.5 * 0.707), h / 2, d * 0.5])
        m.plane('atlas', c, d * 1.414, h, R=R, uv=l if sx < 0 else (l[2], l[1], l[0], l[3]))
    rr = [(-w / 2 - d, 0, 0), (-w / 2, 0, d), (w / 2, 0, d), (w / 2 + d, 0, 0)]
    for y, hh, uv in ((h + 0.12, 0.24, cap), (-0.15, 0.3, bs)):
        poly = [(-w / 2 - d - 0.08, 0), (-w / 2 - 0.03, d + 0.08), (w / 2 + 0.03, d + 0.08), (w / 2 + d + 0.08, 0)]
        m.extrude('atlas', [(p[0], -p[1]) for p in poly][::-1], hh, origin=(0, y, 0), R=rotm(-90, 0, 0), uv=uv, side_uv=uv)
    out('rh_bay_window', m, A, 'modules')

def parapets():
    for name, box, h in (('rh_parapet_bracket', (722, 388, 863, 449), 0.9), ('rh_parapet_flat', (883, 391, 1007, 446), 0.8), ('rh_parapet_stepped', (1027, 376, 1170, 446), 1.4)):
        A, m = new(256); K = Kit(A, m)
        im = cut(box, 256); rf = A.add('f', im)
        W = 4.0; H = W * im.height / im.width
        m.box('cards', (0, H / 2, 0.15), (W, H, 0.001), uv=rf, faces=('pz',))
        m.box('rh_brick', (0, H * 0.4, -0.05), (W, H * 0.8, 0.3), tile=1.4, faces=('nz', 'py', 'px', 'nx'))
        m.box('atlas', (0, H - 0.05, 0.05), (W + 0.1, 0.1, 0.45), uv=K.trim)
        out(name, m, A, 'modules')

def doors_windows():
    doors = [(33, 373, 81, 465), (101, 373, 150, 465), (171, 373, 221, 465), (239, 373, 289, 465)]
    for i, b in enumerate(doors):
        A, m = new(256); K = Kit(A, m); f = A.add('f', S.rect(b, 64, 128))
        W, H = 1.1, 2.4
        m.box('atlas', (0, H / 2, 0.04), (W, H, 0.12), uv={'pz': f, 'nz': K.dark, 'px': K.trim, 'nx': K.trim, 'py': K.trim, 'ny': K.dark})
        m.box('atlas', (0, H + 0.08, 0.08), (W + 0.25, 0.16, 0.2), uv=K.stone)
        m.box('atlas', (0, 0.03, 0.2), (W + 0.1, 0.06, 0.35), uv=K.trim)
        out(f'rh_door_{i + 1}', m, A, 'modules')
    wins = [(338, 375, 390, 463), (409, 375, 461, 463), (480, 375, 530, 463), (550, 375, 601, 463), (622, 375, 676, 463)]
    for i, b in enumerate(wins):
        A, m = new(256); K = Kit(A, m); f = A.add('f', S.rect(b, 64, 112))
        W, H = 1.05, 1.8
        m.box('atlas', (0, H / 2, 0.03), (W, H, 0.08), uv={'pz': f, 'nz': K.dark, 'px': K.trim, 'nx': K.trim, 'py': K.trim, 'ny': K.dark})
        if i == 2:   # AC unit sticking out
            ac = A.add('ac', S.rect((488, 438, 524, 455), 48, 24))
            m.box('atlas', (0, 0.42, 0.2), (0.62, 0.36, 0.45), uv={'pz': ac, 'px': K.trim, 'nx': K.trim, 'py': K.trim, 'ny': K.dark, 'nz': K.dark})
        out(f'rh_window_{i + 1}', m, A, 'modules')

def awnings():
    for i, b in enumerate([(13, 514, 133, 567), (137, 515, 224, 561), (226, 514, 319, 560)]):
        A, m = new(256); K = Kit(A, m)
        im = cut(b, 128); top = A.add('top', im.crop((0, 0, 128, int(im.height * 0.7))).convert('RGBA'))
        val = A.add('val', im.crop((0, int(im.height * 0.7), 128, im.height)))
        W, D = 2.6, 1.0
        m.box('atlas', (0, 0.3, D / 2), (W, 0.04, math.hypot(D, 0.6)), R=rotm(31, 0, 0), uv=top)
        m.plane('cards', (0, -0.15, D + 0.01), W, 0.3, uv=val, double=True)
        for sx in (-1, 1):
            m.tri_out('atlas', (sx * W / 2, 0.6, 0), (sx * W / 2, 0.0, D), (sx * W / 2, 0.0, 0), m.uvpx(*K.trim[:2]), m.uvpx(*K.trim[:2]), m.uvpx(*K.trim[:2]), np.array((sx, 0, 0.0)))
        out(f'rh_awning_{i + 1}', m, A, 'modules')

def fire_escape():
    A, m = new(256); K = Kit(A, m)
    rl = A.add('fe', cut((348, 502, 511, 593), 192)); grate = A.add('grate', S.rect((360, 570, 420, 585), 32, 8))
    W, D = 3.2, 1.0
    for lvl, y in enumerate((3.0, 6.0)):
        m.box('atlas', (0, y, D / 2), (W, 0.06, D), uv=grate)
        m.box('cards', (0, y + 0.5, D), (W, 1.0, 0.001), uv=(rl[0], rl[1] + (rl[3] - rl[1]) * 0.45, rl[0] + (rl[2] - rl[0]) * 0.55, rl[3]), faces=('pz',))
        for sx in (-1, 1):
            m.box('atlas', (sx * W / 2, y + 0.5, D / 2), (0.03, 1.0, D), uv=K.iron, faces=('px', 'nx'))
            m.box('atlas', (sx * W / 2, y - 0.5, D * 0.8), (0.04, 1.2, 0.04), R=rotm(-35, 0, 0), uv=K.iron)
    # stair between levels (ladder-like stringers + tread card)
    ln = math.hypot(2.2, 3.0); ang = math.degrees(math.atan2(3.0, 2.2))
    m.box('atlas', (0.0, 4.5, D * 0.5), (2.2 * 1.36, 0.04, 0.55), R=rotm(0, 0, ang), uv=grate)
    for dz in (0.25, 0.75):
        m.box('atlas', (0.0, 4.5, dz * D), (ln, 0.06, 0.03), R=rotm(0, 0, ang), uv=K.iron)
    m.box('atlas', (W / 2 - 0.3, 1.7, D * 0.8), (0.05, 2.4, 0.05), uv=K.iron)          # drop ladder rails
    m.box('atlas', (W / 2 - 0.8, 1.7, D * 0.8), (0.05, 2.4, 0.05), uv=K.iron)
    for y in np.arange(0.7, 2.9, 0.35):
        m.box('atlas', (W / 2 - 0.55, y, D * 0.8), (0.5, 0.03, 0.03), uv=K.iron)
    out('rh_fire_escape', m, A, 'modules')

def railings():
    for i, b in enumerate([(1204, 376, 1298, 463), (1302, 376, 1405, 463), (1413, 376, 1487, 463)]):
        A, m = new(256); K = Kit(A, m); r = A.add('r', cut(b, 128))
        im_h = r[3] - r[1]; im_w = r[2] - r[0]
        L = 1.6; H = L * im_h / im_w
        m.plane('cards', (0, H / 2, 0), L, H, R=rotm(0, 90, 0), uv=r, double=True)
        out(f'rh_railing_{i + 1}', m, A, 'modules')

def fences():
    A, m = new(256); K = Kit(A, m); f = A.add('f', cut((681, 506, 779, 589), 128))
    m.box('cards', (0, 0.95, 0), (2.4, 1.9, 0.001), uv=f, faces=('pz',)); m.box('cards', (0, 0.95, -0.002), (2.4, 1.9, 0.001), uv=(f[2], f[1], f[0], f[3]), faces=('nz',))
    for sx in (-1.15, 1.15): m.box('atlas', (sx, 1.0, -0.06), (0.1, 2.0, 0.1), uv=K.trim)
    out('rh_fence_wood', m, A, 'modules')
    A, m = new(256); K = Kit(A, m); f = A.add('f', S.rect((786, 508, 852, 588), 96, 112))
    m.box('atlas', (0, 0.95, 0), (1.2, 1.8, 0.06), uv=f)
    out('rh_gate_wood', m, A, 'modules')

def utility():
    A, m = new(256); K = Kit(A, m)
    items = [((893, 502, 932, 562), (0.0, 1.3), (0.38, 0.5, 0.2)), ((946, 522, 969, 560), (0.6, 1.2), (0.22, 0.38, 0.15)), ((987, 512, 1019, 545), (1.2, 1.35), (0.32, 0.34, 0.18))]
    for b, (x, y), s in items:
        r = A.add(str(b), S.rect(b, 48, 64))
        m.box('atlas', (x, y, s[2] / 2), s, uv={'pz': r, 'px': K.trim, 'nx': K.trim, 'py': K.trim, 'ny': K.dark, 'nz': K.dark})
        m.box('atlas', (x, (y - s[1] / 2) / 2, 0.05), (0.04, y - s[1] / 2, 0.04), uv=K.iron)
    sp = A.add('sp', S.rect((1095, 505, 1105, 575), 16, 64))
    m.cyl('atlas', (1.9, 0, 0.1), (1.9, 3.2, 0.1), 0.06, seg=6, uv=sp, caps=False)
    m.cyl('atlas', (1.9, 0.3, 0.1), (2.1, 0.05, 0.1), 0.06, seg=6, uv=sp, caps=False)
    out('rh_utility_details', m, A, 'props')

def mailboxes():
    A, m = new(256); K = Kit(A, m)
    wm = A.add('wm', S.rect((1165, 522, 1229, 556), 64, 32))
    m.box('atlas', (0, 1.2, 0.12), (0.6, 0.32, 0.24), uv={'pz': wm, 'py': K.trim, 'px': K.dark, 'nx': K.dark, 'ny': K.dark, 'nz': K.dark})
    out('rh_mailbox_wall', m, A, 'props')
    A, m = new(256); K = Kit(A, m)
    f = A.add('f', S.rect((1250, 515, 1300, 575), 64, 80)); b = A.add('b', solid(mean_col((1255, 530, 1295, 560))))
    m.box('atlas', (0, 0.72, 0), (0.55, 0.9, 0.48), uv={'pz': f, 'nz': f, 'px': b, 'nx': b, 'py': b, 'ny': K.dark})
    m.cyl('atlas', (0, 1.17, -0.24), (0, 1.17, 0.24), 0.275, seg=10, uv=b)
    for sx in (-0.22, 0.22):
        for sz in (-0.18, 0.18): m.box('atlas', (sx, 0.14, sz), (0.06, 0.28, 0.06), uv=K.iron)
    out('rh_mailbox_usps', m, A, 'props')

def street_signs():
    A, m = new(256); K = Kit(A, m)
    k = A.add('k', S.rect((1369, 509, 1472, 532), 128, 32)); h = A.add('h', S.rect((1401, 534, 1440, 556), 48, 32))
    o = A.add('o', cut((1381, 562, 1466, 589), 128)); pole = A.add('pole', solid((0.32, 0.33, 0.33)))
    m.cyl('atlas', (0, 0, 0), (0, 3.4, 0), 0.04, seg=6, uv=pole, caps=False)
    m.box('atlas', (0.45, 3.2, 0), (1.0, 0.24, 0.02), uv={'pz': k, 'nz': k, 'px': pole, 'nx': pole, 'py': pole, 'ny': pole})
    m.box('atlas', (0, 2.95, 0.45), (0.02, 0.22, 0.6), uv={'px': h, 'nx': h, 'py': pole, 'ny': pole, 'pz': pole, 'nz': pole})
    m.box('cards', (0.0, 2.3, 0.04), (0.9, 0.3, 0.001), uv=o, faces=('pz',)); m.box('cards', (0.0, 2.3, 0.035), (0.9, 0.3, 0.001), uv=(o[2], o[1], o[0], o[3]), faces=('nz',))
    out('rh_street_signs', m, A, 'props')

def utility_pole():
    A, m = new(256); K = Kit(A, m)
    pt = A.add('pt', S.rect((50, 640, 60, 750), 16, 128)); arm = A.add('arm', S.rect((32, 640, 82, 646), 64, 8))
    ins = A.add('ins', solid((0.5, 0.5, 0.45))); wire = A.add('wire', solid((0.02, 0.02, 0.02)))
    H = 10.0
    m.cyl('atlas', (0, 0, 0), (0, H, 0), 0.16, 0.12, seg=7, uv=pt, caps=False)
    for y in (H - 0.6, H - 1.6):
        m.box('atlas', (0, y, 0), (0.12, 0.12, 2.4), uv=arm)
        for z in (-1.0, -0.4, 0.4, 1.0):
            m.box('atlas', (0, y + 0.12, z), (0.06, 0.14, 0.06), uv=ins)
    m.cyl('atlas', (0.25, H - 2.6, 0), (0.25, H - 3.6, 0), 0.22, seg=7, uv=ins)       # transformer can
    # sagging wires spanning 24 m along +x to the next pole
    for y in (H - 0.5, H - 1.5):
        for z in (-1.0, 1.0):
            pts = [(x, y - 0.9 * (1 - ((x - 12) / 12) ** 2), z) for x in np.linspace(0, 24, 7)]
            for a, b in zip(pts[:-1], pts[1:]):
                m.cyl('atlas', a, b, 0.012, seg=3, uv=wire, caps=False, smooth=False)
    out('rh_utility_pole', m, A, 'props')

def street_lamp():
    A, m = new(256); K = Kit(A, m)
    pt = A.add('pt', S.rect((339, 650, 347, 745), 16, 128)); head = A.add('head', solid((0.18, 0.18, 0.17)))
    m.cyl('atlas', (0, 0, 0), (0, 6.0, 0), 0.09, 0.07, seg=7, uv=pt)
    m.cyl('atlas', (0, 0, 0), (0, 0.6, 0), 0.16, 0.12, seg=7, uv=pt)
    pts = [(0, 6.0, 0), (0.25, 6.45, 0), (0.7, 6.6, 0), (1.3, 6.55, 0)]
    for a, b in zip(pts[:-1], pts[1:]): m.cyl('atlas', a, b, 0.05, seg=5, uv=head, caps=False)
    m.box('atlas', (1.45, 6.5, 0), (0.6, 0.14, 0.32), uv=head)
    m.box('lamp', (1.45, 6.42, 0), (0.48, 0.02, 0.24), tile=1.0, faces=('ny',))
    lamp = Image.new('RGBA', (8, 8), (255, 200, 120, 255))
    out('rh_street_lamp', m, A, 'props', extra={'lamp': dict(tex=('lampglow', lamp), emissive_tex=('lampglow_e', lamp), emissive=(1.0, 0.75, 0.45))})

def box_prop(name, box, size, back_same=True, side_col=None, group='props', y0=0.0):
    A, m = new(256); K = Kit(A, m)
    f = A.add('f', shade(S.rect(box, 96, 96), 0.85)); sc = A.add('sc', solid(side_col or mean_col(box, 0.75)))
    W, H, D = size
    m.box('atlas', (0, y0 + H / 2, 0), (W, H, D), uv={'pz': f, 'nz': f if back_same else sc, 'px': sc, 'nx': sc, 'py': sc, 'ny': K.dark})
    out(name, m, A, group)
    return A, m

def props():
    # sedan (3/4 front-left view on this sheet)
    BS.S = S; BS.OUT = OUT
    BS.vehicle('rh_sedan', (406, 652, 631, 736), 507, 4.7, 1.42, 1.78, front_left=True)
    BS.dumpster('rh_dumpster', (646, 650, 720, 736), (720, 650, 742, 736), (650, 642, 740, 650))
    INFO.update({k: v for k, v in BS.INFO.items() if k.startswith('rh_')})
    # bins
    A, m = new(256); K = Kit(A, m)
    f = A.add('f', shade(S.rect((752, 668, 812, 734), 64, 80), 0.85)); sd = A.add('sd', solid(mean_col((760, 690, 800, 720), 0.8)))
    m.box('atlas', (0, 0.5, 0), (0.6, 0.95, 0.7), uv={'pz': f, 'nz': sd, 'px': sd, 'nx': sd, 'py': sd, 'ny': K.dark})
    m.box('atlas', (0, 1.0, -0.02), (0.64, 0.06, 0.76), uv=sd)
    for sx in (-0.22, 0.22): m.cyl('atlas', (sx - 0.03, 0.08, -0.3), (sx + 0.03, 0.08, -0.3), 0.08, seg=6, uv=K.iron)
    out('rh_recycle_bin', m, A, 'props')
    A, m = new(256); K = Kit(A, m)
    im = shade(S.rect((828, 684, 860, 734), 64, 96), 0.8); f = A.add('f', im); b = A.add('b', flip(im)); l = A.add('l', S.rect((828, 678, 860, 684), 32, 8))
    BS.cyl_wrap(m, (0, 0, 0), 0.27, 0.75, f, b, 12); BS.cyl_wrap(m, (0, 0.75, 0), 0.3, 0.06, l, l, 12, top_uv=l)
    out('rh_trash_can', m, A, 'props')
    A, m = new(256); K = Kit(A, m)
    bag = A.add('bag', S.rect((874, 690, 906, 732), 48, 48))
    rings = []
    for i, t in enumerate(np.linspace(0, 1, 6)):
        rr = math.sin(math.pi * min(0.98, t * 0.92 + 0.06)) * (1.0 if t < 0.8 else 0.55)
        rings.append([(math.sin(2 * math.pi * k / 10) * 0.3 * rr, 0.6 * t, math.cos(2 * math.pi * k / 10) * 0.28 * rr) for k in range(11)])
    u0, v0, u1, v1 = bag
    m.grid('atlas', rings, [[m.uvpx(u0 + (u1 - u0) * k / 10, v1 - (v1 - v0) * i / 5) for k in range(11)] for i in range(6)])
    out('rh_trash_bag', m, A, 'props')
    # pallet (alpha card pair, keeps the slatted look) and crates
    A, m = new(256); K = Kit(A, m); p = A.add('p', cut((932, 648, 1000, 731), 128)); w = A.add('w', S.rect((945, 660, 995, 668), 64, 8))
    for i in range(6): m.box('atlas', (-0.5 + i * 0.2, 0.135, 0), (0.14, 0.022, 1.2), uv=w)
    for z in (-0.55, 0, 0.55): m.box('atlas', (0, 0.07, z), (1.0, 0.1, 0.09), uv=w)
    m.plane('cards', (0.3, 0.6, -0.75), 1.0, 1.2, R=rotm(-12, 0, 0), uv=p, double=True)
    out('rh_pallets', m, A, 'props')
    box_prop('rh_crate_wood', (1142, 683, 1190, 728), (0.9, 0.75, 0.9))
    A, m = new(256); K = Kit(A, m); mc = A.add('mc', cut((1096, 696, 1156, 734), 64))
    m.box('cards', (0, 0.17, 0), (0.45, 0.34, 0.35), uv=mc); m.box('atlas', (0, 0.01, 0), (0.43, 0.02, 0.33), uv=K.iron)
    out('rh_milk_crate', m, A, 'props')
    BS.barrier('rh_barrier_jersey', (1260, 660, 1340, 734)); BS.barrier('rh_barrier_concrete', (1358, 652, 1428, 728))
    INFO.update({k: v for k, v in BS.INFO.items() if k.startswith('rh_')})
    A, m = new(256); K = Kit(A, m)
    cone = cut((1438, 661, 1484, 719), 64); r = A.add('c', cone); bs = A.add('bs', S.rect((1440, 712, 1482, 718), 32, 8))
    m.box('atlas', (0, 0.02, 0), (0.42, 0.04, 0.42), uv=bs)
    m.cyl('atlas', (0, 0.04, 0), (0, 0.72, 0), 0.17, 0.025, seg=8, uv=(r[0] + 8, r[1], r[2] - 8, r[3] - 4), caps=False)
    out('rh_traffic_cone', m, A, 'props')

def surfaces_decals():
    # street detail pieces
    A, m = new(256); K = Kit(A, m)
    mh = A.add('mh', cut((382, 800, 445, 842), 64, 64))
    m.box('cards', (0, 0.005, 0), (0.8, 0.001, 0.8), uv=mh, faces=('py',))
    out('rh_manhole', m, A, 'surfaces')
    A, m = new(256); K = Kit(A, m)
    dr = A.add('dr', S.warp([(468, 796), (505, 796), (497, 840), (457, 840)], 48, 48))
    m.box('atlas', (0, 0.005, 0), (0.9, 0.001, 0.5), uv=dr, faces=('py',))
    out('rh_storm_drain', m, A, 'surfaces')
    A, m = new(256); K = Kit(A, m)
    cb = A.add('cb', S.rect((292, 818, 360, 834), 128, 32)); ct = A.add('ct', S.rect((300, 800, 350, 812), 64, 16))
    m.box('atlas', (0, 0.08, 0), (2.0, 0.16, 0.3), uv={'pz': cb, 'nz': cb, 'py': ct, 'px': ct, 'nx': ct, 'ny': K.dark})
    out('rh_curb', m, A, 'surfaces')
    A, m = new(256); K = Kit(A, m)
    t1 = A.add('t1', shade(S.warp([(36, 788), (100, 784), (110, 830), (30, 834)], 128, 96), 0.95))
    m.box('atlas', (0, 0.07, 0), (2.0, 0.14, 1.5), uv={'py': t1, 'pz': K.trim, 'nz': K.trim, 'px': K.trim, 'nx': K.trim, 'ny': K.dark})
    out('rh_sidewalk_slab', m, A, 'surfaces')
    BS.S = S; BS.cards('rh_grass', (522, 776, 601, 846), 0.9, 3, group='vegetation')
    INFO.update({k: v for k, v in BS.INFO.items() if k.startswith('rh_')})
    # decals (alpha cards for walls); graffiti cut with a stronger threshold (paint on dark bg)
    dec = [('decal_graffiti_1', (614, 792, 690, 845), 1.8, 0.2), ('decal_graffiti_2', (693, 792, 763, 845), 1.6, 0.2), ('decal_kensington', (763, 786, 852, 830), 2.2, 0.2),
           ('poster_missing', (855, 779, 909, 855), 0.55, 0.13), ('poster_eviction', (917, 781, 976, 855), 0.6, 0.13), ('poster_torn', (982, 779, 1046, 855), 0.65, 0.13)]
    for n, b, w, thr in dec:
        A, m = new(256); im = cut(b, 192, thr=thr) if n.startswith('decal') else cut(b, 128, thr=thr)
        r = A.add('d', im); h = w * im.height / im.width
        m.box('cards', (0, h / 2, 0.003), (w, h, 0.001), uv=r, faces=('pz',))
        out('rh_' + n, m, A, 'decals')

if __name__ == '__main__':
    facade_house('rh_row3', [(24, 110), (317, 134), (317, 300), (24, 305)], 512, 288, 15.0, 8.8, 12.0,
                 sills=[(u, 0.40, 0.09) for u in (0.155, 0.343, 0.522, 0.663, 0.806, 0.931)] + [(u, 0.745, 0.09) for u in (0.343, 0.663, 0.931)],
                 stoops=[(0.155, 3), (0.522, 3), (0.806, 3)])
    facade_house('rh_narrow', [(363, 114), (446, 114), (446, 304), (363, 304)], 160, 352, 4.6, 9.2, 12.0,
                 sills=[(0.27, 0.38, 0.22), (0.7, 0.38, 0.22), (0.7, 0.68, 0.22)], stoops=[(0.27, 3)])
    facade_house('rh_abandoned', [(489, 114), (598, 114), (598, 302), (489, 302)], 192, 336, 5.2, 9.0, 12.0,
                 sills=[(0.3, 0.40, 0.2), (0.72, 0.40, 0.2), (0.72, 0.72, 0.2)], stoops=[(0.3, 3)])
    corner_house(); rear_wall()
    stoop_module(); cellar_door(); bay_window(); parapets(); doors_windows(); awnings(); fire_escape(); railings(); fences()
    utility(); mailboxes(); street_signs(); utility_pole(); street_lamp(); props(); surfaces_decals()
    json.dump(INFO, open(f'{OUT}/env_rowhouse.json', 'w'), indent=1)
