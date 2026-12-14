"""Underground facility / metro / utility set from reference/sheet_env_underground.jpg -> assets/env/ug_*.glb."""
import sys, os, json, math
import numpy as np
from PIL import Image, ImageEnhance
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, rotm
from envlib import Sheet, Atlas, shade, solid, flip, posterize, save_glb
import build_env_street as BS

OUT = 'assets/env'
S = Sheet('reference/sheet_env_underground.jpg')
INFO = {}
SW = dict(concrete=(25, 882, 126, 981), hazardwall=(142, 882, 246, 981), concrete2=(264, 882, 346, 981), rust=(359, 882, 437, 981),
          chainlink=(454, 882, 590, 981), lockers=(607, 882, 683, 981), graffiti=(696, 882, 803, 981))
T = {}
for k, b in SW.items():
    im = S.rect(b, 128, 128).convert('RGBA')
    if k == 'chainlink':
        a = np.asarray(im).astype(np.float32); al = (a[..., :3].mean(2) > 85).astype(np.uint8) * 255
        im = Image.fromarray(np.dstack([a[..., :3].astype(np.uint8), al]), 'RGBA')
    else:
        im = posterize(im)
    im.save(f'{OUT}/tile_ug_{k}.png'); T['ug_' + k] = (im, k == 'chainlink')
T['ug_floor'] = (ImageEnhance.Brightness(T['ug_concrete2'][0]).enhance(0.6), False)

def new(size=256):
    A = Atlas(size); m = Mesh(); m.tex_size = (size, size); return A, m

def out(name, m, A, group, extra=None):
    m.tex_size = (A.size, A.size); A.img.save(f'{OUT}/{name}_atlas.png')
    tiles = {k: v for k, v in T.items() if k in m.prims}
    if 'cards' in m.prims: tiles['cards'] = (A.img, True)
    n = save_glb(f'{OUT}/{name}.glb', name, m, A.img, tiles, extra_mats=extra)
    INFO[name] = dict(tris=n, group=group, atlas=A.size); print(f'{name:22s} {n:5d} tris  ({group})')

def cut(box, w=None, thr=0.13):
    im = S.cutout(box, thr=thr); a = np.asarray(im)[..., 3] > 127
    r = np.nonzero(a.any(1))[0]; c = np.nonzero(a.any(0))[0]
    im = im.crop((c[0], r[0], c[-1] + 1, r[-1] + 1))
    if w: im = im.resize((w, max(1, int(w * im.height / im.width))), Image.NEAREST)
    return im

def col(box, f=1.0): return solid(tuple(np.asarray(S.im.crop(box)).reshape(-1, 3).mean(0) / 255 * f))
DARK = solid((0.07, 0.07, 0.07))
def glow(name, c): 
    im = Image.new('RGBA', (8, 8), tuple(int(v * 255) for v in c) + (255,))
    return {name: dict(tex=(name, im), emissive_tex=(name + '_e', im), emissive=(1, 1, 1))}

# ---------------------------------------------------------------- wall modules (4 m x 4 m, 0.3 thick)
def wall_base(name, box, extra_fn=None, size=512):
    A, m = new(size)
    f = A.add('f', shade(S.rect(box, 256, 256), 0.9)); d = A.add('d', DARK); tc = A.add('tc', col((box[0] + 10, box[1] + 10, box[2] - 10, box[1] + 40), 0.8))
    m.box('atlas', (0, 2, 0), (4, 4, 0.3), uv={'pz': f, 'nz': d, 'py': tc, 'ny': d, 'px': tc, 'nx': tc})
    m.box('ug_concrete', (0, 2, -0.15), (4, 4, 0.001), tile=2.0, faces=('nz',))
    # skirting kerb + ceiling conduit run (shared across modules so they tile seamlessly)
    m.box('atlas', (0, 0.06, 0.2), (4, 0.12, 0.1), uv=tc)
    pc = A.add('pc', col((box[0] + 5, box[1] + 5, box[0] + 30, box[1] + 30), 0.6))
    m.cyl('atlas', (-2, 3.85, 0.25), (2, 3.85, 0.25), 0.05, seg=6, uv=pc, caps=False)
    for x in (-1.5, 0, 1.5): m.box('atlas', (x, 3.85, 0.22), (0.06, 0.14, 0.1), uv=DARKR(A))
    if extra_fn: extra_fn(A, m)
    out(name, m, A, 'ug_walls', extra=glow('lamp', (1.0, 0.95, 0.8)) if 'lamp' in m.prims else None)

def DARKR(A):
    if 'dk' not in A.rects: A.add('dk', DARK)
    return A.rects['dk']

def walls():
    wall_base('ug_wall_plain', (30, 83, 265, 295))
    def door(A, m):
        fr = A.add('fr', S.rect((392, 150, 440, 290), 32, 96)); lt = A.add('lt', S.rect((375, 115, 410, 130), 32, 16)); d = DARKR(A)
        # door recess frame + lamp box with emissive face
        for x in (-0.62, 0.62): m.box('atlas', (x + 0.0, 1.15, 0.2), (0.1, 2.3, 0.1), uv=fr)
        m.box('atlas', (0.0, 2.35, 0.2), (1.34, 0.1, 0.1), uv=fr)
        m.box('atlas', (0.0, 2.85, 0.22), (0.6, 0.16, 0.14), uv=d)
        m.box('lamp', (0.0, 2.85, 0.295), (0.5, 0.1, 0.001), tile=1.0, faces=('pz',))
    wall_base('ug_wall_door', (292, 83, 505, 295), door)
    def vent(A, m):
        v = A.add('v', S.rect((812, 110, 900, 190), 64, 64)); d = DARKR(A)
        m.box('atlas', (0.25, 2.55, 0.2), (1.5, 1.35, 0.12), uv={'pz': v, 'px': d, 'nx': d, 'py': d, 'ny': d, 'nz': d})
    wall_base('ug_wall_vent', (785, 83, 940, 295), vent)
    def panels(A, m):
        p1 = A.add('p1', S.rect((985, 160, 1032, 215), 48, 64)); p2 = A.add('p2', S.rect((1038, 160, 1092, 215), 48, 64)); d = DARKR(A)
        pc = A.add('pp', col((1030, 90, 1040, 150), 0.8))
        m.box('atlas', (-0.6, 2.0, 0.27), (0.7, 0.9, 0.25), uv={'pz': p1, 'px': d, 'nx': d, 'py': d, 'ny': d, 'nz': d})
        m.box('atlas', (0.4, 2.05, 0.27), (0.85, 1.0, 0.25), uv={'pz': p2, 'px': d, 'nx': d, 'py': d, 'ny': d, 'nz': d})
        for x in (-0.2, 0.05, 0.85):
            m.cyl('atlas', (x, 2.6, 0.25), (x, 4.0, 0.25), 0.045, seg=6, uv=pc, caps=False)
        for x in (-0.8, -0.4):
            m.cyl('atlas', (x, 0.1, 0.25), (x, 1.55, 0.25), 0.04, seg=6, uv=pc, caps=False)
    wall_base('ug_wall_panels', (965, 83, 1120, 295), panels)
    def panel2(A, m):
        p = A.add('p', S.rect((1180, 170, 1255, 270), 64, 80)); d = DARKR(A); pc = A.add('pp', col((1190, 90, 1200, 160), 0.8))
        m.box('atlas', (0.1, 1.9, 0.3), (1.2, 1.4, 0.3), uv={'pz': p, 'px': d, 'nx': d, 'py': d, 'ny': d, 'nz': d})
        for x in (-0.05, 0.25):
            m.cyl('atlas', (x, 2.6, 0.25), (x, 4.0, 0.25), 0.05, seg=6, uv=pc, caps=False)
        pts = [(-0.55, 1.8, 0.25), (-0.85, 1.8, 0.25), (-0.85, 0.1, 0.25)]
        for a, b in zip(pts[:-1], pts[1:]): m.cyl('atlas', a, b, 0.05, seg=6, uv=pc, caps=False)
    wall_base('ug_wall_panel_box', (1143, 83, 1278, 295), panel2)
    # tunnel module: framed opening + 8 m corridor (walls/floor/ceiling tiled, emissive ceiling strips)
    A, m = new(512)
    fr = A.add('fr', shade(S.rect((530, 83, 757, 295), 256, 256), 0.9)); d = A.add('d', DARK)
    W, H, Wo, Ho = 4.0, 4.0, 2.6, 2.7
    lu = lambda x0, y0, x1, y1: (fr[0] + (fr[2] - fr[0]) * x0, fr[1] + (fr[3] - fr[1]) * (1 - y1), fr[0] + (fr[2] - fr[0]) * x1, fr[1] + (fr[3] - fr[1]) * (1 - y0))
    ow = (W - Wo) / 2
    m.plane('atlas', (-W / 2 + ow / 2, H / 2, 0.15), ow, H, uv=lu(0, 0, ow / W, 1))
    m.plane('atlas', (W / 2 - ow / 2, H / 2, 0.15), ow, H, uv=lu(1 - ow / W, 0, 1, 1))
    m.plane('atlas', (0, (H + Ho) / 2, 0.15), Wo, H - Ho, uv=lu(ow / W, Ho / H, 1 - ow / W, 1))
    L = 8.0
    for sx in (-1, 1): m.box('ug_concrete', (sx * Wo / 2, Ho / 2, 0.15 - L / 2), (0.001, Ho, L), tile=2.0, faces=('nx' if sx > 0 else 'px',))
    m.box('ug_floor', (0, 0.0, 0.15 - L / 2), (Wo, 0.001, L), tile=2.0, faces=('py',))
    m.box('ug_concrete2', (0, Ho, 0.15 - L / 2), (Wo, 0.001, L), tile=2.0, faces=('ny',))
    m.box('atlas', (0, Ho / 2, 0.15 - L), (Wo, Ho, 0.001), uv=d, faces=('pz',))
    for sx in (-1, 1):   # hazard band inside
        m.box('ug_hazardwall', (sx * (Wo / 2 - 0.002), 1.0, 0.15 - L / 2), (0.001, 0.25, L), tile=1.0, faces=('nx' if sx > 0 else 'px',))
    for z in (-1.5, -4.5, -7.0):
        m.box('lamp', (0, Ho - 0.03, z), (0.18, 0.04, 1.0), tile=1.0, faces=('ny',))
    m.box('atlas', (0, H / 2, 0), (W, H, 0.3), uv=d, faces=('nz', 'py'))
    out('ug_wall_tunnel', m, A, 'ug_walls', extra=glow('lamp', (1.0, 0.95, 0.8)))
    # pillar block (corner)
    A, m = new(512)
    l = A.add('l', shade(S.warp([(1305, 90), (1399, 83), (1399, 305), (1305, 290)], 128, 256), 0.9))
    r = A.add('r', shade(S.warp([(1399, 83), (1478, 100), (1478, 290), (1399, 305)], 128, 256), 0.9)); t = A.add('t', col((1340, 90, 1440, 100)))
    m.box('atlas', (0, 2, 0), (1.4, 4, 1.4), uv={'pz': r, 'nx': l, 'px': l, 'nz': r, 'py': t, 'ny': t})
    out('ug_pillar', m, A, 'ug_walls')
    for k in ('glow',): pass

# ---------------------------------------------------------------- structures
def yellow_rail(m, uv, pts, r=0.03):
    for a, b in zip(pts[:-1], pts[1:]): m.cyl('atlas', a, b, r, seg=5, uv=uv, caps=False)

def staircase():
    A, m = new(256)
    st = A.add('st', S.rect((95, 430, 170, 445), 64, 16)); gr = A.add('gr', col((60, 470, 120, 500), 0.8)); y = A.add('y', S.rect((40, 345, 50, 420), 8, 32)); d = A.add('d', DARK)
    steps, rise, run, W = 12, 0.25, 0.28, 1.0
    H = steps * rise; L = steps * run
    for i in range(steps):
        m.box('atlas', (0, rise * (i + 1) - 0.03, L - run * (i + 0.5)), (W, 0.05, run), uv={'py': st, 'pz': gr, 'nz': gr, 'px': d, 'nx': d, 'ny': d})
    ang = math.degrees(math.atan2(H, L))
    for sx in (-1, 1):
        m.box('atlas', (sx * (W / 2 + 0.04), H / 2, L / 2), (0.06, 0.25, math.hypot(H, L)), R=rotm(ang, 0, 0), uv=gr)
        yellow_rail(m, y, [(sx * (W / 2 + 0.06), 1.0, L + 0.1), (sx * (W / 2 + 0.06), H + 1.0, -0.1), (sx * (W / 2 + 0.06), H + 1.0, -1.2)])
        yellow_rail(m, y, [(sx * (W / 2 + 0.06), 0.5, L + 0.05), (sx * (W / 2 + 0.06), H + 0.5, -0.05)], 0.02)
        for k in range(4):
            z = L - (k + 0.5) * L / 4; yy = H * (k + 0.5) / 4
            yellow_rail(m, y, [(sx * (W / 2 + 0.06), yy, z), (sx * (W / 2 + 0.06), yy + 1.0, z)], 0.025)
    # top landing + legs
    m.box('atlas', (0, H - 0.03, -0.6), (W + 0.3, 0.06, 1.2), uv={'py': st, 'pz': gr, 'nz': gr, 'px': gr, 'nx': gr, 'ny': d})
    for sx in (-1, 1):
        for z in (-1.15, -0.05): m.box('atlas', (sx * W / 2, H / 2, z), (0.1, H, 0.1), uv=gr)
    out('ug_staircase', m, A, 'ug_structures')

def catwalk():
    A, m = new(256)
    st = A.add('st', S.rect((330, 395, 560, 410), 128, 16)); gr = A.add('gr', col((400, 420, 460, 480), 0.8)); y = A.add('y', S.rect((330, 345, 340, 395), 8, 32))
    W, D, H = 4.0, 2.0, 2.6
    m.box('atlas', (0, H, 0), (W, 0.12, D), uv={'py': st, 'pz': gr, 'nz': gr, 'px': gr, 'nx': gr, 'ny': gr})
    for sx in (-1, 0, 1):
        for sz in (-1, 1): m.box('atlas', (sx * (W / 2 - 0.1), H / 2, sz * (D / 2 - 0.1)), (0.14, H, 0.14), uv=gr)
    for sz in (-1, 1):
        for sx in (-1, 1):
            m.box('atlas', (sx * W / 4, H / 2, sz * (D / 2 - 0.1)), (0.05, math.hypot(W / 2, H) * 0.95, 0.05), R=rotm(0, 0, sx * math.degrees(math.atan2(W / 2, H))), uv=gr)
            m.box('atlas', (sx * W / 4, H / 2, sz * (D / 2 - 0.1)), (0.05, math.hypot(W / 2, H) * 0.95, 0.05), R=rotm(0, 0, -sx * math.degrees(math.atan2(W / 2, H))), uv=gr)
    for yy in (H + 0.55, H + 1.05):
        yellow_rail(m, y, [(-W / 2, yy, D / 2), (W / 2, yy, D / 2), (W / 2, yy, -D / 2), (-W / 2, yy, -D / 2)])
    for (px, pz) in ((-W / 2, D / 2), (0, D / 2), (W / 2, D / 2), (W / 2, -D / 2), (0, -D / 2), (-W / 2, -D / 2)):
        yellow_rail(m, y, [(px, H, pz), (px, H + 1.05, pz)])
    out('ug_catwalk', m, A, 'ug_structures')

def fence_gate():
    A, m = new(256)
    post = A.add('post', S.rect((628, 345, 636, 510), 8, 64)); sign = A.add('sign', S.rect((935, 385, 1012, 440), 64, 48)); d = A.add('d', DARK)
    for name, W, gate in (('ug_fence', 2.4, False), ('ug_fence_gate', 3.0, True)):
        m = Mesh(); m.tex_size = (256, 256); H = 2.6
        xs = (-W / 2, W / 2) if not gate else (-W / 2, 0, W / 2)
        for x in xs: m.cyl('atlas', (x, 0, 0), (x, H, 0), 0.04, seg=6, uv=post, caps=False)
        for yy in (H - 0.02, 0.05, H / 2): m.cyl('atlas', (-W / 2, yy, 0), (W / 2, yy, 0), 0.025, seg=5, uv=post, caps=False)
        m.box('ug_chainlink', (0, H / 2, 0), (W, H - 0.06, 0.001), tile=0.6, faces=('pz',))
        if gate:
            m.box('atlas', (W / 4, 1.55, 0.02), (0.75, 0.55, 0.01), uv={'pz': sign, 'nz': d, 'px': d, 'nx': d, 'py': d, 'ny': d})
            m.box('atlas', (0.0, 1.0, 0.05), (0.1, 0.2, 0.06), uv=d)
        out(name, m, A, 'ug_structures')

def barriers_crates():
    BS.S = S; BS.OUT = OUT
    BS.barrier('ug_barrier_concrete', (1068, 375, 1170, 480)); BS.barrier('ug_barrier_hazard', (1182, 368, 1284, 465))
    BS.dumpster('ug_dumpster', (1185, 580, 1340, 680), (1330, 580, 1358, 670), (1185, 568, 1350, 580))
    for k in list(BS.INFO):
        if k.startswith('ug_'): INFO[k] = dict(BS.INFO[k], group='ug_props')
    A, m = new(256)
    f1 = A.add('f1', shade(S.rect((1310, 400, 1395, 495), 96, 96), 0.85)); f2 = A.add('f2', shade(S.rect((1395, 350, 1480, 410), 96, 64), 0.85))
    f3 = A.add('f3', shade(S.rect((1410, 420, 1480, 495), 64, 64), 0.85)); t = A.add('t', S.rect((1320, 392, 1390, 402), 64, 8))
    m.box('atlas', (0, 0.5, 0), (1.0, 1.0, 1.0), uv={'pz': f1, 'nz': f1, 'px': f1, 'nx': f1, 'py': t, 'ny': t})
    m.box('atlas', (1.0, 0.4, 0.1), (0.8, 0.8, 0.8), uv={'pz': f3, 'nz': f3, 'px': f3, 'nx': f3, 'py': t, 'ny': t})
    m.box('atlas', (0.75, 1.2, 0.0), (1.0, 0.8, 0.9), R=rotm(0, 8, 0), uv={'pz': f2, 'nz': f2, 'px': f2, 'nx': f2, 'py': t, 'ny': t})
    out('ug_crates', m, A, 'ug_props')

def pipes_tank():
    A, m = new(256)
    rp = A.add('rp', S.rect((140, 615, 290, 650), 128, 32)); fl = A.add('fl', col((280, 610, 300, 660), 0.8))
    m.cyl('atlas', (0, 0.0, 0), (0, 1.6, 0), 0.25, seg=10, uv=rp, caps=False)
    pts = [(0, 1.6, 0), (0, 1.85, 0.07), (0, 1.98, 0.25), (0, 2.0, 0.4)]
    for a, b in zip(pts[:-1], pts[1:]): m.cyl('atlas', a, b, 0.25, seg=10, uv=rp, caps=False)
    m.cyl('atlas', (0, 2.0, 0.4), (0, 2.0, 2.4), 0.25, seg=10, uv=rp)
    for p0, p1 in (((0, 0.0, 0), (0, 0.1, 0)), ((0, 1.2, 0), (0, 1.3, 0)), ((0, 2.0, 1.2), (0, 2.0, 1.3)), ((0, 2.0, 2.3), (0, 2.0, 2.4))):
        m.cyl('atlas', p0, p1, 0.32, seg=10, uv=fl)
    out('ug_pipe_l', m, A, 'ug_props')
    A, m = new(256)
    rp = A.add('rp', S.rect((140, 615, 290, 650), 128, 32)); fl = A.add('fl', col((280, 610, 300, 660), 0.8))
    m.cyl('atlas', (-1.5, 0.5, 0), (1.5, 0.5, 0), 0.25, seg=10, uv=rp)
    for x in (-1.5, -0.2, 1.4): m.cyl('atlas', (x, 0.5, 0), (x + 0.1, 0.5, 0), 0.32, seg=10, uv=fl)
    for x in (-1.0, 1.0): m.box('atlas', (x, 0.15, 0), (0.12, 0.3, 0.5), uv=fl)
    out('ug_pipe_straight', m, A, 'ug_props')
    A, m = new(256)
    tk = shade(S.rect((370, 555, 575, 650), 256, 128), 0.85); r = A.add('tk', tk); cap = A.add('cap', S.rect((370, 570, 395, 640), 32, 64)); lg = A.add('lg', col((400, 650, 420, 685), 0.7))
    m.cyl('atlas', (-1.6, 1.1, 0), (1.6, 1.1, 0), 0.75, seg=14, uv=r, cap_uv=cap, rot0=math.pi / 2)
    for x in (-1.0, 1.0):
        m.box('atlas', (x, 0.3, 0), (0.18, 0.6, 1.2), uv=lg)
    m.cyl('atlas', (0.3, 1.8, 0), (0.3, 2.0, 0), 0.12, seg=8, uv=lg)
    out('ug_tank', m, A, 'ug_props')

def furniture():
    A, m = new(256)
    f = A.add('f', shade(S.rect((614, 554, 757, 687), 128, 128), 0.9)); s = A.add('s', col((630, 600, 700, 640), 0.7)); d = A.add('d', DARK)
    m.box('atlas', (0, 1.0, 0), (1.5, 2.0, 0.5), uv={'pz': f, 'px': s, 'nx': s, 'py': s, 'ny': d, 'nz': s})
    out('ug_lockers', m, A, 'ug_props')
    A, m = new(256)
    p = A.add('p', S.rect((800, 553, 808, 690), 8, 64)); sh = A.add('sh', S.rect((800, 580, 955, 590), 128, 8)); bx = A.add('bx', S.rect((820, 572, 860, 595), 32, 24))
    bx2 = A.add('bx2', S.rect((860, 640, 905, 668), 32, 24))
    W, D, H = 1.8, 0.6, 2.0
    for sx in (-1, 1):
        for sz in (-1, 1): m.box('atlas', (sx * W / 2, H / 2, sz * D / 2), (0.05, H, 0.05), uv=p)
    for yy in (0.1, 0.7, 1.3, 1.9): m.box('atlas', (0, yy, 0), (W, 0.03, D), uv=sh)
    for (x, yy, uv) in ((-0.5, 0.71, bx), (0.3, 0.71, bx2), (0.5, 1.31, bx), (-0.3, 0.11, bx2), (0.4, 0.11, bx)):
        m.box('atlas', (x, yy + 0.14, 0), (0.5, 0.28, 0.4), uv=uv)
    out('ug_shelving', m, A, 'ug_props')
    A, m = new(256)
    b1 = shade(S.rect((1000, 580, 1062, 690), 64, 96), 0.85); b2 = shade(S.rect((1068, 585, 1138, 690), 64, 96), 0.85)
    r1 = A.add('b1', b1); r1b = A.add('b1b', flip(b1)); r2 = A.add('b2', b2); r2b = A.add('b2b', flip(b2)); t = A.add('t', col((1010, 585, 1050, 592)))
    BS.cyl_wrap(m, (0, 0, 0), 0.29, 0.9, r1, r1b, 12, top_uv=t); BS.cyl_wrap(m, (0.7, 0, 0.1), 0.29, 0.9, r2, r2b, 12, top_uv=t)
    out('ug_barrels', m, A, 'ug_props')
    A, m = new(256)
    c = A.add('c', col((1400, 600, 1440, 640))); d = A.add('d', DARK)
    m.box('atlas', (0, 0.46, 0), (0.42, 0.04, 0.42), uv=c); m.box('atlas', (0, 0.75, -0.2), (0.4, 0.45, 0.03), R=rotm(-8, 0, 0), uv=c)
    for sx in (-1, 1):
        m.box('atlas', (sx * 0.2, 0.45, 0.05), (0.03, 0.03, 0.95), R=rotm(70, 0, 0), uv=c)
        m.box('atlas', (sx * 0.2, 0.5, -0.12), (0.03, 0.03, 1.05), R=rotm(-75, 0, 0), uv=c)
    out('ug_chair', m, A, 'ug_props')

def lights_fixtures():
    A, m = new(256)
    h = A.add('h', S.rect((45, 740, 255, 760), 128, 16)); d = A.add('d', DARK)
    m.box('atlas', (0, 0.06, 0), (1.3, 0.1, 0.25), uv=h)
    m.cyl('tube', (-0.6, 0.0, 0), (0.6, 0.0, 0), 0.03, seg=6, uv=(0, 0, 8, 8))
    out('ug_light_fluorescent', m, A, 'ug_lights', extra=glow('tube', (1.0, 1.0, 0.95)))
    A, m = new(256)
    cg = A.add('cg', cut((305, 740, 359, 810), 48)); bp = A.add('bp', col((315, 790, 350, 805), 0.6))
    m.box('atlas', (0, 0, 0.05), (0.22, 0.32, 0.1), uv=bp)
    m.cyl('bulb', (0, -0.1, 0.15), (0, 0.1, 0.15), 0.07, seg=8, uv=(0, 0, 8, 8))
    m.box('cards', (0, 0, 0.17), (0.24, 0.34, 0.16), uv=cg)
    out('ug_light_wall', m, A, 'ug_lights', extra=glow('bulb', (1.0, 0.8, 0.45)))
    A, m = new(256)
    sh = A.add('sh', S.rect((455, 760, 520, 790), 64, 32)); d = A.add('d', DARK)
    m.cyl('atlas', (0, 0.0, 0), (0, 0.6, 0), 0.012, seg=4, uv=d, caps=False)
    m.cyl('atlas', (0, -0.22, 0), (0, 0.0, 0), 0.32, 0.06, seg=12, uv=sh, caps=False)
    m.cyl('bulb', (0, -0.23, 0), (0, -0.13, 0), 0.06, seg=8, uv=(0, 0, 8, 8))
    out('ug_light_pendant', m, A, 'ug_lights', extra=glow('bulb', (1.0, 0.85, 0.55)))
    A, m = new(256)
    ex = A.add('ex', S.rect((603, 745, 684, 796), 96, 64)); d = A.add('d', DARK)
    m.box('atlas', (0, 0, 0), (0.6, 0.38, 0.1), uv={'pz': ex, 'nz': ex, 'px': d, 'nx': d, 'py': d, 'ny': d})
    out('ug_exit_sign', m, A, 'ug_lights', extra=None)
    A, m = new(256)
    cb = A.add('cb', S.rect((770, 735, 835, 765), 64, 32)); br = A.add('br', col((820, 770, 850, 800), 0.7)); d = A.add('d', DARK)
    m.box('atlas', (0, 0, 0.25), (0.18, 0.16, 0.45), R=rotm(15, -25, 0), uv={'px': cb, 'nx': cb, 'py': br, 'ny': br, 'pz': d, 'nz': br})
    m.box('atlas', (0, 0.0, 0.0), (0.05, 0.2, 0.05), uv=br); m.box('atlas', (0, -0.12, -0.02), (0.18, 0.25, 0.04), uv=br)
    out('ug_security_camera', m, A, 'ug_lights')
    A, m = new(256)
    ep = A.add('ep', S.rect((912, 730, 1040, 812), 128, 80)); s = A.add('s', col((920, 740, 1030, 800), 0.7))
    m.box('atlas', (0, 0.7, 0.15), (1.3, 0.85, 0.3), uv={'pz': ep, 'px': s, 'nx': s, 'py': s, 'ny': s, 'nz': s})
    out('ug_electrical_panel', m, A, 'ug_props')
    A, m = new(256)
    fn = A.add('fn', cut((1108, 730, 1196, 812), 96)); fr = A.add('fr', col((1110, 730, 1196, 740), 0.8)); d = A.add('d', DARK)
    m.box('atlas', (0, 0, 0.0), (0.9, 0.9, 0.3), uv={'pz': d, 'nz': d, 'px': fr, 'nx': fr, 'py': fr, 'ny': fr})
    m.box('cards', (0, 0, 0.16), (0.9, 0.9, 0.001), uv=fn, faces=('pz',))
    m.box('atlas', (0, 0, 0.05), (0.06, 0.06, 0.2), uv=d)
    out('ug_vent_fan', m, A, 'ug_props')
    for name, b, w, h in (('ug_vent_large', (1262, 730, 1372, 812), 1.2, 0.9), ('ug_vent_small', (1404, 767, 1460, 809), 0.6, 0.45)):
        A, m = new(256); v = A.add('v', S.rect(b, 96, 72)); d = A.add('d', DARK)
        m.box('atlas', (0, 0, 0.04), (w, h, 0.08), uv={'pz': v, 'nz': d, 'px': d, 'nx': d, 'py': d, 'ny': d})
        out(name, m, A, 'ug_props')

if __name__ == '__main__':
    walls(); staircase(); catwalk(); fence_gate(); barriers_crates(); pipes_tank(); furniture(); lights_fixtures()
    json.dump(INFO, open(f'{OUT}/env_underground.json', 'w'), indent=1)
