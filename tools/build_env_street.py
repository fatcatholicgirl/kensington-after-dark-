"""Street environment set from reference/sheet_env_street.jpg -> assets/env/*.glb (+ tile textures).
Faces are perspective-rectified crops of the sheet (homography), packed per asset into a 256/512 atlas;
hidden faces use the sheet's texture-sample swatches as tiling materials. Baked AO gradient in the textures."""
import sys, os, json, math
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, rotm
from envlib import Sheet, Atlas, shade, solid, flip, posterize, save_glb, bleed

OUT = 'assets/env'; os.makedirs(OUT, exist_ok=True)
S = Sheet('reference/sheet_env_street.jpg')
INFO = {}

# ---------------------------------------------------------------- tiling swatches (TEXTURE EXAMPLES row)
SW = dict(brick=(846, 613, 933, 697), concrete=(948, 613, 1023, 697), rust=(1040, 613, 1116, 697), corrugated=(1132, 613, 1208, 697),
          asphalt=(1225, 613, 1301, 697), chainlink=(1318, 613, 1398, 697), hazard=(1414, 613, 1482, 697))
TILES = {}
for k, box in SW.items():
    im = S.rect(box, 128, 128)
    if k == 'chainlink':
        a = np.asarray(im).astype(np.float32)
        lum = a.mean(2); alpha = (lum > 70).astype(np.uint8) * 255
        im = Image.fromarray(np.dstack([a.astype(np.uint8), alpha]), 'RGBA')
    else:
        im = posterize(im.convert('RGBA'))
    im.save(f'{OUT}/tile_{k}.png'); TILES[k] = (im, k == 'chainlink')
def tdark(k, f):
    im = ImageEnhance.Brightness(TILES[k][0]).enhance(f); return (im, TILES[k][1])
TILES['roof'] = tdark('asphalt', 0.55); TILES['rustdark'] = tdark('rust', 0.6); TILES['concretedark'] = tdark('concrete', 0.7)

def tiles_for(m):
    return {k: v for k, v in TILES.items() if k in m.prims}

def out(name, m, atlas, alpha=False, group='props'):
    m.tex_size = (atlas.size, atlas.size)
    atlas.img.save(f'{OUT}/{name}_atlas.png')
    n = save_glb(f'{OUT}/{name}.glb', name, m, atlas.img, tiles_for(m), alpha_atlas=alpha)
    INFO[name] = dict(tris=n, group=group, atlas=atlas.size); print(f'{name:18s} {n:5d} tris  ({group})')

def boxf(m, c, s, uv, R=None, tile_mat=None, tile=None):
    """box with per-face atlas rects (dict px nx py ny pz nz) or tiling material."""
    if tile_mat:
        m.box(tile_mat, c, s, R=R, tile=tile)
    else:
        m.box('atlas', c, s, R=R, uv=uv)

def tiled(m, mat, c, s, tile=1.0, R=None, faces='all'):
    m.box(mat, c, s, R=R, tile=tile, faces=faces)

# ================================================================= BUILDINGS
def rowhouse():
    A = Atlas(512); m = Mesh(); m.tex_size = (512, 512)
    W, H, D = 5.6, 9.6, 9.0
    front = shade(S.warp([(83, 49), (193, 60), (193, 239), (83, 243)], 256, 384), 0.8)
    side = shade(S.warp([(10, 78), (83, 49), (83, 243), (10, 226)], 192, 320), 0.75)
    rf = A.add('front', front); rs = A.add('side', side); rsm = (rs[2], rs[1], rs[0], rs[3])
    rc = A.add('dark', solid((0.16, 0.15, 0.14))); rb = A.add('iron', solid((0.06, 0.06, 0.06)))
    m.box('atlas', (0, H / 2, 0), (W, H, D), uv={'pz': rf, 'nx': rs, 'px': rsm, 'py': rc, 'nz': rs, 'ny': rc})
    tiled(m, 'brick', (0, H / 2, -D / 2 - 0.01), (W, H, 0.02), 1.2, faces=('nz',))
    m.box('atlas', (0, H - 0.2, D / 2 + 0.12), (W + 0.3, 0.45, 0.5), uv=rc)            # cornice
    m.box('atlas', (0, H - 0.2, 0), (W + 0.3, 0.45, D), uv=rc, faces=('px', 'nx'))
    tiled(m, 'roof', (0, H + 0.02, 0), (W, 0.04, D), 2.0, faces=('py',))
    # stoop + iron railing (door is at the left third of the facade)
    sx = -W / 2 + 1.25
    for i in range(4):
        tiled(m, 'concrete', (sx, 0.18 * i + 0.09, D / 2 + 1.35 - i * 0.32), (1.6, 0.18 * (i + 1), 0.32), 0.8)
    tiled(m, 'concrete', (sx, 0.36, D / 2 + 0.3), (1.6, 0.72, 0.6), 0.8)
    for side_ in (-1, 1):
        x = sx + side_ * 0.8
        for k in range(5):
            m.box('atlas', (x, 0.95 + 0.0, D / 2 + 0.2 + k * 0.3), (0.03, 0.9 - k * 0.12, 0.03), uv=rb)
        m.box('atlas', (x, 1.35, D / 2 + 0.85), (0.04, 0.04, 1.4), R=rotm(-22, 0, 0), uv=rb)
    # chimney + AC unit hint
    tiled(m, 'brick', (W / 2 - 0.8, H + 0.6, -D / 2 + 1.2), (0.7, 1.3, 0.6), 1.0)
    out('bld_rowhouse', m, A, group='buildings')

def shop():
    A = Atlas(512); m = Mesh(); m.tex_size = (512, 512)
    W, H, D = 5.4, 7.2, 8.0
    front = shade(S.warp([(287, 65), (419, 72), (419, 247), (291, 247)], 256, 344), 0.85)
    side = shade(S.warp([(217, 52), (287, 65), (291, 247), (217, 243)], 160, 320), 0.75)
    rf = A.add('front', front); rs = A.add('side', side); rsm = (rs[2], rs[1], rs[0], rs[3]); rc = A.add('dark', solid((0.2, 0.19, 0.17)))
    m.box('atlas', (0, H / 2, 0), (W, H, D), uv={'pz': rf, 'nx': rs, 'px': rsm, 'py': rc, 'nz': rs, 'ny': rc})
    tiled(m, 'concrete', (0, H / 2, -D / 2 - 0.01), (W, H, 0.02), 1.5, faces=('nz',))
    tiled(m, 'roof', (0, H + 0.02, 0), (W, 0.04, D), 2.0, faces=('py',))
    # parapet cap + sign band ledge over the roll-up door (band is ~43-57% down the facade)
    m.box('atlas', (0, H + 0.12, 0), (W + 0.15, 0.25, D + 0.15), uv=rc)
    band = front.crop((0, int(344 * 0.42), 256, int(344 * 0.56)))
    rbnd = A.add('band', band)
    m.box('atlas', (0, H * 0.51, D / 2 + 0.12), (W * 0.98, H * 0.13, 0.25), uv={'pz': rbnd, 'py': rc, 'ny': rc, 'px': rc, 'nx': rc, 'nz': rc})
    tiled(m, 'concrete', (0, 0.06, D / 2 + 0.9), (W + 0.6, 0.12, 1.8), 1.0)     # sidewalk slab
    out('bld_shop', m, A, group='buildings')

def warehouse():
    A = Atlas(512); m = Mesh(); m.tex_size = (512, 512)
    W, H, D = 12.0, 9.0, 14.0
    front = shade(S.warp([(500, 43), (748, 60), (748, 239), (504, 247)], 384, 288), 0.8)
    side = shade(S.warp([(457, 69), (503, 43), (504, 247), (457, 239)], 128, 256), 0.75)
    rf = A.add('front', front); rs = A.add('side', side); rsm = (rs[2], rs[1], rs[0], rs[3]); rc = A.add('dark', solid((0.18, 0.18, 0.17)))
    ry = A.add('yellow', S.rect((866, 120, 874, 200), 8, 64))   # yellow-painted canopy post from the sheet
    m.box('atlas', (0, H / 2, 0), (W, H, D), uv={'pz': rf, 'nx': rs, 'px': rsm, 'py': rc, 'nz': rf, 'ny': rc})
    # shallow gable roof (corrugated)
    for sgn in (-1, 1):
        ang = sgn * 8
        m.box('corrugated', (sgn * W / 4, H + 0.42, 0), (W / 2 + 0.3, 0.08, D + 0.4), R=rotm(0, 0, ang), tile=1.2)
    for z in (D / 2 + 0.2, -D / 2 - 0.2):
        m.tri_out('atlas', (-W / 2 - 0.15, H, z), (W / 2 + 0.15, H, z), (0, H + 0.84, z), m.uvpx(rc[0], rc[3]), m.uvpx(rc[2], rc[3]), m.uvpx(rc[0], rc[1]), np.array((0, 0, np.sign(z))))
    # loading dock: platform, canopy, yellow posts, railing (right half, in front)
    dx0, dx1 = 0.5, W / 2 + 3.5; dd = 4.2
    tiled(m, 'concrete', ((dx0 + dx1) / 2, 0.55, D / 2 + dd / 2), (dx1 - dx0, 1.1, dd), 1.0)
    m.box('corrugated', ((dx0 + dx1) / 2, 4.7, D / 2 + dd / 2 + 0.2), (dx1 - dx0 + 0.3, 0.14, dd + 0.6), R=rotm(-4, 0, 0), tile=1.2)
    m.box('atlas', ((dx0 + dx1) / 2, 4.5, D / 2 + dd + 0.45), (dx1 - dx0 + 0.3, 0.3, 0.12), uv=ry)
    for x in np.linspace(dx0 + 0.3, dx1 - 0.3, 4):
        m.box('atlas', (x, 2.9, D / 2 + dd + 0.2), (0.24, 3.6, 0.24), uv=ry)
    for x in np.linspace(dx0 + 1.2, dx1 - 0.3, 4)[:-1]:
        m.box('atlas', (x + 0.8, 1.6, D / 2 + dd - 0.1), (1.6, 0.05, 0.05), uv=ry)
    m.box('atlas', ((dx0 + dx1) / 2 + 0.6, 1.1 + 0.45, D / 2 + dd - 0.1), (dx1 - dx0 - 1.2, 0.9, 0.04), uv=ry, faces=())
    out('bld_warehouse', m, A, group='buildings')

def el_section():
    A = Atlas(512); m = Mesh(); m.tex_size = (512, 512)
    L, Wd, Hd = 16.0, 7.0, 7.4
    girder = shade(S.warp([(899, 88), (1286, 44), (1286, 81), (899, 125)], 512, 64), 0.85, 1.0)
    col = shade(S.rect((1312, 30, 1354, 188), 32, 160), 0.9)
    base = shade(S.rect((1310, 192, 1364, 262), 48, 64), 0.8)
    # target shots: El pillars teal with hazard-yellow painted bases
    ba = np.asarray(base).astype(np.float32); lum = ba[..., :3].mean(2, keepdims=True) / 255
    ba[..., :3] = np.clip(lum * np.array([1.35, 1.12, 0.35]) * 255 * 1.25, 0, 255)
    base = Image.fromarray(ba.astype(np.uint8), 'RGBA')
    ca = np.asarray(col).astype(np.float32); cl = ca[..., :3].mean(2, keepdims=True) / 255
    ca[..., :3] = np.clip(0.55 * ca[..., :3] + 0.45 * cl * np.array([0.55, 1.0, 1.0]) * 255 * 1.2, 0, 255)
    col = Image.fromarray(ca.astype(np.uint8), 'RGBA')
    rg = A.add('girder', girder); rcl = A.add('col', col); rbs = A.add('base', base)
    rrail = A.add('rail', S.rect((1000, 6, 1240, 14), 128, 8)); rd = A.add('dark', solid((0.12, 0.13, 0.12)))
    for z in (-Wd / 2 + 0.3, Wd / 2 - 0.3):
        m.box('atlas', (0, Hd, z), (L, 1.3, 0.35), uv={'pz': rg, 'nz': rg, 'py': rd, 'ny': rd, 'px': rd, 'nx': rd})
    tiled(m, 'rustdark', (0, Hd + 0.75, 0), (L, 0.2, Wd), 2.0)                       # deck
    for x in np.arange(-L / 2 + 0.3, L / 2, 0.6):                                    # ties
        m.box('atlas', (x, Hd + 0.9, 0), (0.22, 0.12, Wd * 0.7), uv=rd)
    for z in (-0.75, 0.75):
        for zz in (z - 0.72, z + 0.72):
            m.box('atlas', (0, Hd + 1.02, zz), (L, 0.1, 0.08), uv=rd)                # running rails
    for z in (-Wd / 2 + 0.1, Wd / 2 - 0.1):                                          # parapet railing
        for x in np.arange(-L / 2, L / 2 + 0.01, 2.0):
            m.box('atlas', (x, Hd + 1.35, z), (0.07, 1.0, 0.07), uv=rd)
        m.box('atlas', (0, Hd + 1.85, z), (L, 0.07, 0.07), uv=rrail)
        m.box('atlas', (0, Hd + 1.45, z), (L, 0.05, 0.05), uv=rrail)
    for x in (-L / 2 + 3.0, L / 2 - 3.0):                                            # column bents
        for z in (-Wd / 2 + 0.6, Wd / 2 - 0.6):
            m.box('atlas', (x, Hd / 2, z), (0.55, Hd, 0.55), uv={'pz': rcl, 'nz': rcl, 'px': rcl, 'nx': rcl, 'py': rd, 'ny': rd})
            m.box('atlas', (x, 0.7, z), (1.0, 1.4, 1.0), uv={'pz': rbs, 'nz': rbs, 'px': rbs, 'nx': rbs, 'py': rd, 'ny': rd})
            for sx in (-1, 1):                                                       # knee braces
                m.box('atlas', (x + sx * 0.75, Hd - 1.0, z), (0.16, 2.0, 0.16), R=rotm(0, 0, -sx * 40), uv=rd)
            m.box('atlas', (x, Hd - 1.0, z - np.sign(z) * 0.7), (0.16, 2.0, 0.16), R=rotm(np.sign(z) * 40, 0, 0), uv=rd)
        m.box('atlas', (x, Hd - 0.35, 0), (0.5, 0.9, Wd), uv={'px': rg, 'nx': rg, 'py': rd, 'ny': rd, 'pz': rd, 'nz': rd})
    out('el_section', m, A, group='buildings')

# ================================================================= PROPS
def cyl_wrap(m, c, r, h, uvf, uvb, seg=12, top_uv=None, mat='atlas'):
    """Cylinder with the front crop on the front half and (mirrored) crop on the back half."""
    cx, cy, cz = c
    for half, uv in ((0, uvf), (1, uvb)):
        P = []; U = []
        for row, y in enumerate((cy, cy + h)):
            pr = []; ur = []
            for k in range(seg // 2 + 1):
                t = math.pi * (k / (seg // 2)) + (-math.pi / 2 if half == 0 else math.pi / 2)
                pr.append((cx + r * math.sin(t), y, cz + r * math.cos(t)))
                u0, v0, u1, v1 = uv
                ur.append(m.uvpx(u0 + (u1 - u0) * k / (seg // 2), v1 if row == 0 else v0))
            P.append(pr); U.append(ur)
        m.grid(mat, P, U)
    if top_uv:
        u0, v0, u1, v1 = top_uv; tc = m.uvpx((u0 + u1) / 2, (v0 + v1) / 2)
        for k in range(seg):
            a0 = 2 * math.pi * k / seg; a1 = 2 * math.pi * (k + 1) / seg
            m.tri_out(mat, (cx, cy + h, cz), (cx + r * math.sin(a0), cy + h, cz + r * math.cos(a0)), (cx + r * math.sin(a1), cy + h, cz + r * math.cos(a1)), tc, tc, tc, np.array((0, 1.0, 0)))

def phone_booth():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    f = A.add('f', shade(S.rect((40, 284, 92, 392), 64, 128), 0.9)); s = A.add('s', S.rect((92, 290, 110, 388), 24, 128))
    d = A.add('d', solid((0.35, 0.36, 0.36))); k = A.add('k', solid((0.1, 0.1, 0.1)))
    m.box('atlas', (0, 1.35, 0), (0.8, 1.6, 0.55), uv={'pz': f, 'px': s, 'nx': s, 'nz': s, 'py': d, 'ny': k})
    for sx in (-0.25, 0.25):
        m.box('atlas', (sx, 0.28, 0), (0.08, 0.56, 0.08), uv=d)
    m.box('atlas', (0, 0.02, 0), (0.7, 0.04, 0.4), uv=k)
    out('prop_phone_booth', m, A)

def mailbox():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    f = A.add('f', shade(S.rect((150, 322, 200, 412), 64, 112), 0.9)); s = A.add('s', S.rect((196, 322, 207, 412), 16, 112))
    b = A.add('b', solid((0.13, 0.2, 0.36))); k = A.add('k', solid((0.07, 0.08, 0.1)))
    m.box('atlas', (0, 0.72, 0), (0.55, 0.9, 0.48), uv={'pz': f, 'nz': f, 'px': s, 'nx': s, 'py': b, 'ny': k})
    m.cyl('atlas', (0, 1.17, -0.24), (0, 1.17, 0.24), 0.275, seg=10, uv=b)
    for sx in (-0.22, 0.22):
        for sz in (-0.18, 0.18):
            m.box('atlas', (sx, 0.14, sz), (0.06, 0.28, 0.06), uv=k)
    out('prop_mailbox', m, A)

def news_box():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    f = A.add('f', shade(S.rect((240, 316, 300, 420), 64, 112), 0.85)); s = A.add('s', S.rect((298, 330, 306, 416), 16, 96))
    d = A.add('d', solid((0.15, 0.2, 0.3)))
    m.box('atlas', (0, 0.55, 0), (0.5, 1.1, 0.45), uv={'pz': f, 'nz': s, 'px': s, 'nx': s, 'py': d, 'ny': d})
    m.box('atlas', (0, 1.13, 0.02), (0.38, 0.12, 0.3), uv=f)
    out('prop_news_box', m, A)

def trash_can():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    im = shade(S.rect((324, 342, 374, 414), 96, 96), 0.75)
    f = A.add('f', im); b = A.add('b', flip(im)); l = A.add('l', S.rect((326, 334, 372, 342), 48, 8)); k = A.add('k', solid((0.25, 0.25, 0.23)))
    cyl_wrap(m, (0, 0, 0), 0.27, 0.72, f, b, 12)
    cyl_wrap(m, (0, 0.72, 0), 0.30, 0.06, l, l, 12, top_uv=k)
    m.box('atlas', (0, 0.83, 0), (0.12, 0.05, 0.03), uv=k)
    out('prop_trash_can', m, A)

def trash_bags():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    b1 = S.rect((384, 355, 432, 408), 64, 64); b2 = S.rect((430, 372, 472, 410), 64, 64)
    r1 = A.add('b1', b1); r2 = A.add('b2', b2); k = A.add('k', solid((0.05, 0.05, 0.05)))
    def bag(c, sx, sy, sz, uv, seed):
        rng = np.random.default_rng(seed); rings = []
        for i, t in enumerate(np.linspace(0, 1, 6)):
            y = c[1] + sy * t; rr = math.sin(math.pi * min(0.98, t * 0.92 + 0.06)) * (1.0 if t < 0.8 else 0.6)
            ring = []
            for k_ in range(11):
                a = 2 * math.pi * (k_ % 10) / 10; j = 1 + 0.08 * rng.standard_normal()
                ring.append((c[0] + math.sin(a) * sx * rr * j, y, c[2] + math.cos(a) * sz * rr * j))
            rings.append(ring)
        u0, v0, u1, v1 = uv
        U = [[m.uvpx(u0 + (u1 - u0) * kk / 10, v1 - (v1 - v0) * i / 5) for kk in range(11)] for i in range(6)]
        m.grid('atlas', rings, U)
        m.cyl('atlas', (c[0], c[1] + sy * 0.95, c[2]), (c[0], c[1] + sy * 1.12, c[2]), 0.04, 0.06, seg=5, uv=k)
    bag((0, 0, 0), 0.32, 0.62, 0.3, r1, 1); bag((0.55, 0, 0.15), 0.27, 0.48, 0.26, r2, 2)
    out('prop_trash_bags', m, A)

def pallet():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    w = A.add('w', shade(S.rect((500, 345, 585, 395), 128, 64), 0.9)); d = A.add('d', solid((0.22, 0.17, 0.12)))
    for i in range(6):
        m.box('atlas', (-0.5 + i * 0.2, 0.135, 0), (0.14, 0.022, 1.2), uv=w)
    for z in (-0.55, 0, 0.55):
        m.box('atlas', (0, 0.07, z), (1.0, 0.1, 0.09), uv=w)
    for i in range(3):
        m.box('atlas', (-0.42 + i * 0.42, 0.011, 0), (0.12, 0.022, 1.2), uv=w)
    out('prop_pallet', m, A)

def barrel():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    im = shade(S.rect((606, 318, 658, 404), 96, 128), 0.8)
    f = A.add('f', im); b = A.add('b', flip(im)); t = A.add('t', S.rect((612, 312, 650, 320), 32, 8))
    cyl_wrap(m, (0, 0, 0), 0.29, 0.88, f, b, 14, top_uv=t)
    for y in (0.29, 0.58):
        cyl_wrap(m, (0, y - 0.015, 0), 0.30, 0.03, t, t, 14)
    out('prop_barrel', m, A)

def dumpster(name, front_box, side_box, lid_box, graffiti=False):
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    f = A.add('f', shade(S.rect(front_box, 128, 96), 0.8)); s = A.add('s', shade(S.rect(side_box, 48, 96), 0.8))
    l = A.add('l', S.rect(lid_box, 128, 16)); k = A.add('k', solid((0.06, 0.06, 0.06)))
    W, H, D = 1.9, 1.15, 1.15
    m.box('atlas', (0, 0.18 + H / 2, 0), (W, H, D), uv={'pz': f, 'nz': f, 'px': s, 'nx': s, 'py': l, 'ny': k})
    m.box('atlas', (0, 0.18 + H + 0.05, -0.02), (W + 0.06, 0.06, D + 0.1), R=rotm(6, 0, 0), uv=l)     # lid
    m.box('atlas', (0, 0.18 + H - 0.1, D / 2 + 0.04), (W + 0.02, 0.08, 0.08), uv=k)                   # lip
    for sx in (-0.75, 0.75):
        for sz in (-0.4, 0.4):
            m.cyl('atlas', (sx - 0.04, 0.08, sz), (sx + 0.04, 0.08, sz), 0.08, seg=6, uv=k)
    out(name, m, A)

def fence_panel(name, gate=False):
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    post = A.add('post', S.rect((1003, 300, 1009, 408), 8, 64)); k = A.add('k', solid((0.3, 0.3, 0.29)))
    W, H = (2.6, 2.1) if gate else (3.6, 2.2)
    for x in ((-W / 2, W / 2) if gate else (-W / 2, 0, W / 2)):
        m.cyl('atlas', (x, 0, 0), (x, H + 0.25, 0), 0.04, seg=6, uv=post)
    for y in (H, 0.08):
        m.cyl('atlas', (-W / 2, y, 0), (W / 2, y, 0), 0.025, seg=5, uv=post)
    if gate:
        for y in (0.08, H):
            pass
        L = math.hypot(W, H)
        for sgn in (1, -1):
            m.box('atlas', (0, H / 2, 0.0), (0.03, L * 0.97, 0.03), R=rotm(0, 0, sgn * math.degrees(math.atan2(W, H))), uv=k)
    # barbed wire on angled arms
    for x in ((-W / 2, W / 2) if gate else (-W / 2, 0, W / 2)):
        m.box('atlas', (x, H + 0.35, 0.12), (0.03, 0.4, 0.03), R=rotm(35, 0, 0), uv=k)
    for dz in (0.05, 0.15, 0.25):
        m.cyl('atlas', (-W / 2, H + 0.25 + dz * 0.7, dz), (W / 2, H + 0.25 + dz * 0.7, dz), 0.006, seg=3, uv=k)
    # chain-link mesh (alpha tiling material, double sided)
    m.box('chainlink', (0, H / 2 + 0.04, 0), (W, H - 0.08, 0.001), tile=0.55, faces=('pz',))
    out(name, m, A, group='fences')

def barrier(name, box):
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    im = shade(S.rect(box, 128, 96), 0.75)
    lo = A.add('lo', im.crop((0, 60, 128, 96))); hi = A.add('hi', im.crop((0, 0, 128, 64))); t = A.add('t', im.crop((0, 0, 128, 10)))
    L = 2.0
    m.box('atlas', (0, 0.15, 0), (L, 0.3, 0.6), uv={'pz': lo, 'nz': lo, 'px': lo, 'nx': lo, 'py': t, 'ny': t})
    # tapered upper part (loft of two rectangles)
    rings = []
    for y, hw in ((0.3, 0.2), (0.82, 0.09)):
        rings.append([(-L / 2, y, -hw), (L / 2, y, -hw), (L / 2, y, hw), (-L / 2, y, hw), (-L / 2, y, -hw)])
    u0, v0, u1, v1 = hi
    U = [[m.uvpx(u0, v1), m.uvpx(u1, v1), m.uvpx(u0, v1), m.uvpx(u1, v1), m.uvpx(u0, v1)],
         [m.uvpx(u0, v0), m.uvpx(u1, v0), m.uvpx(u0, v0), m.uvpx(u1, v0), m.uvpx(u0, v0)]]
    m.grid('atlas', rings, U, smooth=False)
    m.box('atlas', (0, 0.83, 0), (L, 0.02, 0.18), uv=t)
    out(name, m, A, group='fences')

def elec_box():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    f = A.add('f', shade(S.rect((1002, 468, 1128, 566), 128, 96), 0.85)); s = A.add('s', S.rect((1110, 468, 1128, 566), 24, 96))
    t = A.add('t', solid((0.32, 0.35, 0.3))); k = A.add('k', S.rect((1048, 446, 1070, 466), 16, 16))
    m.box('atlas', (0, 0.62, 0), (1.6, 1.2, 0.9), uv={'pz': f, 'nz': f, 'px': s, 'nx': s, 'py': t, 'ny': t})
    m.box('atlas', (0, 0.02, 0), (1.7, 0.04, 1.0), uv=t)
    m.cyl('atlas', (0, 1.22, 0), (0, 1.42, 0), 0.11, seg=8, uv=k)
    out('det_elec_box', m, A)

def meter_boxes():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    a = A.add('a', S.rect((1168, 487, 1192, 526), 32, 48)); b = A.add('b', S.rect((1193, 461, 1232, 505), 48, 56))
    c = A.add('c', S.rect((1258, 480, 1306, 532), 48, 56)); k = A.add('k', solid((0.3, 0.31, 0.3)))
    m.box('atlas', (-0.45, 1.1, 0), (0.34, 0.5, 0.2), uv=a); m.box('atlas', (0.0, 1.45, 0), (0.5, 0.6, 0.25), uv=b)
    for x in (-0.45, -0.07, 0.07):
        m.box('atlas', (x, (0.85 if x < -0.3 else 1.15) / 2, 0), (0.05, 0.85 if x < -0.3 else 1.15, 0.05), uv=k)
    m.box('atlas', (1.1, 1.05, 0), (0.55, 0.6, 0.3), uv=c); m.box('atlas', (1.1, 0.38, 0), (0.06, 0.75, 0.06), uv=k)
    out('det_meter_boxes', m, A)

def ac_unit():
    A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
    f = A.add('f', shade(S.rect((1347, 458, 1418, 545), 96, 112), 0.85)); s = A.add('s', S.rect((1420, 462, 1472, 543), 64, 112))
    t = A.add('t', solid((0.55, 0.53, 0.5))); k = A.add('k', S.rect((1360, 548, 1470, 568), 64, 16))
    m.box('atlas', (0, 0.85, 0), (1.2, 1.2, 1.0), uv={'pz': f, 'nz': f, 'px': s, 'nx': s, 'py': t, 'ny': t})
    for sx in (-0.5, 0.5):
        m.box('atlas', (sx, 0.12, 0), (0.12, 0.24, 1.0), uv=k)
    out('det_ac_unit', m, A)

# ================================================================= VEHICLES
def vehicle(name, box, split, L, H, Wd, police=False, front_left=False, hood=(0.55, 0.18, 0.60)):
    """Profile-extruded body: side silhouette from the sheet crop (bg removed) extruded across the width;
    side crop projected on both flanks, front crop on the nose."""
    A = Atlas(512); m = Mesh(); m.tex_size = (512, 512)
    x0, y0, x1, y1 = box
    if front_left:
        front = S.cutout((x0, y0, split, y1)); side = flip(S.cutout((split, y0, x1, y1)))
    else:
        side = S.cutout((x0, y0, split, y1)); front = S.cutout((split, y0, x1, y1))
    a = np.asarray(side)[..., 3] > 127
    cols = np.nonzero(a.any(0))[0]; rows = np.nonzero(a.any(1))[0]
    sw, sh = cols[-1] - cols[0] + 1, rows[-1] - rows[0] + 1
    side = side.crop((cols[0], rows[0], cols[-1] + 1, rows[-1] + 1)); a = a[rows[0]:rows[-1] + 1, cols[0]:cols[-1] + 1]
    # silhouette top per column (smoothed) -> profile polygon, x along length (front = +x)
    N = 18; prof = []
    for i in range(N + 1):
        c = min(sw - 1, int(i / N * (sw - 1)))
        col = a[:, max(0, c - 2):c + 3].any(1); r = np.nonzero(col)[0]
        top = r[0] if len(r) else sh
        prof.append((-L / 2 + L * i / N, H * (1 - top / sh)))
    prof = [(prof[0][0], 0.28)] + prof + [(prof[-1][0], 0.28)]
    prof = [(x, max(y, 0.3)) for x, y in prof]
    poly = [(L / 2, 0.28), (-L / 2, 0.28)] + [p for p in prof[1:-1]]
    poly = poly[::-1] if False else poly
    big = side.resize((256, int(256 * sh / sw)), Image.BOX)
    rs = A.add('side', shade(big.convert('RGBA'), 0.85))
    rb = A.add('body', solid(tuple(np.asarray(side.convert('RGB')).reshape(-1, 3)[a.reshape(-1)].mean(0) / 255 * 0.9)))
    fa = np.asarray(front)[..., 3] > 127; fr = np.nonzero(fa.any(1))[0]; fc = np.nonzero(fa.any(0))[0]
    front = front.crop((fc[0], fr[0], fc[-1] + 1, fr[-1] + 1))
    rf = A.add('front', front.resize((128, int(128 * front.height / front.width)), Image.BOX))
    rk = A.add('k', solid((0.04, 0.04, 0.04)))
    # carfix t101u: tapered hull instead of a straight extrusion. Each profile station gets a cross-section
    # (full width up to the belt line, roof edges pulled in above it), so the cabin is narrower than the body, glass
    # slopes read as glass, and the roof / hood / trunk are no longer one flat grey slab. Flanks keep the sheet crop.
    u0, v0, u1, v1 = rs
    vcut = v0 + (v1 - v0) * (1 - 0.28 / H)
    ymin = 0.28
    ytop = max(p[1] for p in prof[1:-1])
    belt = ymin + 0.58 * (ytop - ymin)
    rg = A.add('glass', solid((0.05, 0.06, 0.07)))
    ra = A.add('roofc', solid(tuple(np.asarray(side.convert('RGB')).reshape(-1, 3)[a.reshape(-1)].mean(0) / 255 * 1.05)))
    # the sheet only gives one 3/4 view, so the flank crop ends mid-cabin and the silhouette stays roof-high all the
    # way to the nose (a tall box where the hood should be). Cap the front with a windshield ramp + low hood.
    hx0, hsl, hfr = hood
    st = []
    for i, (px_, ph_) in enumerate(prof[1:-1]):
        xf = i / N
        ramp = hfr * H + (ytop - hfr * H) * max(0.0, min(1.0, (hx0 + hsl - xf) / hsl))
        if i == N: ramp = min(ramp, hfr * H * 0.9)
        st.append((px_, min(ph_, ramp)))
    hw = Wd / 2
    def sec(i):
        x, h = st[i]
        h = max(h, ymin + 0.05)
        yb = min(h, belt)
        t = min(1.0, max(0.0, (h - belt) / max(0.01, ytop - belt)))
        wt = hw * (0.96 - 0.22 * t)                   # roof edge half width
        return x, h, yb, wt
    def uvf(x, y, side):
        uu = (x + L / 2) / L
        if side < 0: uu = 1 - uu
        vv = (y - ymin) / max(0.01, ytop - ymin)
        return m.uvpx(u0 + (u1 - u0) * uu, vcut - (vcut - v0) * vv)
    rkc = rk
    for i in range(N):
        x0_, h0_, yb0, wt0 = sec(i); x1_, h1_, yb1, wt1 = sec(i + 1)
        for sd in (-1, 1):
            out_v = (0, 0, sd)
            # lower flank (vertical, full width): ymin .. belt-clamped height
            P = [(x0_, ymin, sd * hw), (x1_, ymin, sd * hw), (x1_, yb1, sd * hw), (x0_, yb0, sd * hw)]
            T = [uvf(x0_, ymin, sd), uvf(x1_, ymin, sd), uvf(x1_, yb1, sd), uvf(x0_, yb0, sd)]
            m.tri_out('atlas', P[0], P[1], P[2], T[0], T[1], T[2], out_v); m.tri_out('atlas', P[0], P[2], P[3], T[0], T[2], T[3], out_v)
            # upper flank (slanted in): yb .. h at the narrower roof edge
            if h0_ > yb0 + 1e-3 or h1_ > yb1 + 1e-3:
                P = [(x0_, yb0, sd * hw), (x1_, yb1, sd * hw), (x1_, h1_, sd * wt1), (x0_, h0_, sd * wt0)]
                T = [uvf(x0_, yb0, sd), uvf(x1_, yb1, sd), uvf(x1_, h1_, sd), uvf(x0_, h0_, sd)]
                o2 = (0, 0.35, sd)
                m.tri_out('atlas', P[0], P[1], P[2], T[0], T[1], T[2], o2); m.tri_out('atlas', P[0], P[2], P[3], T[0], T[2], T[3], o2)
        # roof / hood / trunk / glass strip across the top
        slope = abs(h1_ - h0_) / max(1e-3, abs(x1_ - x0_))
        glass = (slope > 0.45 and max(h0_, h1_) > belt + 0.08)
        tm = rg if glass else ra
        Q = [(x0_, h0_, -wt0), (x1_, h1_, -wt1), (x1_, h1_, wt1), (x0_, h0_, wt0)]
        tc_ = m.uvpx((tm[0] + tm[2]) / 2, (tm[1] + tm[3]) / 2)
        m.tri_out('atlas', Q[0], Q[1], Q[2], tc_, tc_, tc_, (0, 1, 0)); m.tri_out('atlas', Q[0], Q[2], Q[3], tc_, tc_, tc_, (0, 1, 0))
    # end caps (rear cap solid body colour, nose cap solid; the printed nose plate goes on top of the nose cap)
    for i, sgn in ((0, -1), (N, 1)):
        x_, h_, yb, wt = sec(i)
        cu = m.uvpx((rb[0] + rb[2]) / 2, (rb[1] + rb[3]) / 2)
        ring = [(x_, ymin, -hw), (x_, ymin, hw), (x_, yb, hw), (x_, h_, wt), (x_, h_, -wt), (x_, yb, -hw)]
        for k in range(1, 5):
            m.tri_out('atlas', ring[0], ring[k], ring[k + 1], cu, cu, cu, (sgn, 0, 0))
    # lower skirt below 0.28 with the bottom strip of the side crop
    m.box('atlas', (0, 0.2, 0), (L * 0.97, 0.16, Wd * 0.98), uv={'pz': (u0, vcut, u1, v1), 'nz': (u0, vcut, u1, v1), 'px': rk, 'nx': rk, 'py': rk, 'ny': rk})
    # nose plate (front crop) and rear plate
    hn_n = min(H * 0.55, max(0.3, sec(N)[1] - 0.26)); hn_r = min(H * 0.55, max(0.3, sec(0)[1] - 0.26))
    m.plane('atlas', (L / 2 + 0.012, 0.22 + hn_n / 2, 0), Wd * 0.97, hn_n, R=rotm(0, 90, 0), uv=rf)
    m.plane('atlas', (-L / 2 - 0.012, 0.22 + hn_r / 2, 0), Wd * 0.97, hn_r, R=rotm(0, -90, 0), uv=rb)
    for sz in (-1, 1):
        m.box('atlas', (-L / 2 - 0.02, 0.75, sz * (Wd / 2 - 0.2)), (0.02, 0.12, 0.25), uv=A.add('tl%d' % sz, solid((0.5, 0.05, 0.04))))
    # wheels: tyre + lighter hub cap, 12 segments (still PS2 chunky)
    rh = A.add('hub', solid((0.32, 0.31, 0.30)))
    for fx in (0.2, 0.79):
        for sz in (-1, 1):
            cx_ = -L / 2 + L * fx
            m.cyl('atlas', (cx_, 0.33, sz * (Wd / 2 - 0.12)), (cx_, 0.33, sz * (Wd / 2 + 0.03)), 0.33, seg=12, uv=rk)
            m.cyl('atlas', (cx_, 0.33, sz * (Wd / 2 + 0.025)), (cx_, 0.33, sz * (Wd / 2 + 0.05)), 0.17, seg=8, uv=rh)
    if police:
        rl = A.add('bar', S.rect((882, 456, 912, 463), 32, 8))
        m.box('atlas', (-0.1, H + 0.06, 0), (0.25, 0.12, Wd * 0.75), uv=rl)
    out(name, m, A, group='vehicles')

# ================================================================= TERRAIN / VEGETATION
def cards(name, box, size, n=3, mound=False, group='terrain'):
    A = Atlas(512); m = Mesh(); m.tex_size = (512, 512)
    im = S.cutout(box)
    a = np.asarray(im)[..., 3] > 127; r = np.nonzero(a.any(1))[0]; c = np.nonzero(a.any(0))[0]
    im = im.crop((c[0], r[0], c[-1] + 1, r[-1] + 1))
    W = size; Hh = size * im.height / im.width
    rr = A.add('img', im.resize((256, int(256 * im.height / im.width)), Image.NEAREST))
    for k in range(n):
        R = rotm(0, 180 * k / n, 0)
        m.plane('atlas', (0, Hh / 2, 0), W, Hh, R=R, uv=rr, double=True)
    if mound:
        mb = A.add('m', S.rect((box[0] + 40, box[1] + 40, box[2] - 40, box[3] - 5), 64, 32))
        rings = []
        for i, t in enumerate(np.linspace(0, 1, 4)):
            rad = W * 0.45 * math.cos(t * math.pi / 2) + 0.02; y = Hh * 0.45 * math.sin(t * math.pi / 2)
            rings.append([(math.sin(2 * math.pi * k / 10) * rad, y, math.cos(2 * math.pi * k / 10) * rad * 0.7) for k in range(11)])
        u0, v0, u1, v1 = mb
        m.grid('atlas', rings, [[m.uvpx(u0 + (u1 - u0) * k / 10, v1 - (v1 - v0) * i / 3) for k in range(11)] for i in range(4)])
    out(name, m, A, alpha=True, group=group)

if __name__ == '__main__':
    rowhouse(); shop(); warehouse(); el_section()
    phone_booth(); mailbox(); news_box(); trash_can(); trash_bags(); pallet(); barrel()
    dumpster('prop_dumpster_green', (682, 312, 768, 396), (770, 312, 806, 392), (690, 300, 800, 311))
    dumpster('prop_dumpster_red', (824, 312, 924, 398), (926, 312, 960, 392), (830, 300, 955, 311), True)
    fence_panel('fence_chainlink'); fence_panel('fence_gate', gate=True)
    barrier('barrier_jersey_yellow', (1318, 330, 1398, 400)); barrier('barrier_concrete', (1410, 325, 1484, 400))
    elec_box(); meter_boxes(); ac_unit()
    vehicle('veh_van', (19, 452, 269, 572), 175, 5.1, 2.1, 2.0, hood=(0.78, 0.12, 0.74))
    vehicle('veh_suv', (286, 452, 502, 562), 394, 4.8, 1.85, 1.9, front_left=True, hood=(0.60, 0.16, 0.62))
    vehicle('veh_sedan', (515, 466, 723, 556), 619, 4.6, 1.42, 1.75, front_left=True)
    vehicle('veh_police', (738, 450, 940, 562), 843, 4.8, 1.5, 1.8, police=True, front_left=True)
    cards('rubble_concrete', (22, 606, 302, 698), 2.6, 3, mound=True)
    cards('rubble_wood', (309, 600, 529, 698), 2.4, 3, mound=True)
    cards('grass_tufts', (551, 606, 809, 698), 1.6, 3, group='vegetation')
    json.dump(INFO, open(f'{OUT}/env_street.json', 'w'), indent=1)
