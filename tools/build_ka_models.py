"""t111u Kensington & Allegheny set piece models (run from the project root):
  assets/env/el_section.glb   - the El v2: teal riveted steel, paneled deck sides with window openings, lattice girders + X bracing,
                                portal frames with curved haunches, big box columns with hazard-striped bases (same envelope / split rules
                                as v1: triangles entirely below y 5.65 are 'columns' and get moved out to the curbs, everything else is
                                stretched across the Ave by el_deck_scale = 7 / 2.9, so z of upper parts is authored pre-divided)
  assets/env/ka_station.glb   - Allegheny station: body on brick-banded piers, green-framed windows, sign panel with a look-alike chevron
                                mark, pitched teal truss canopy, side staircase with teal railings
  assets/env/ka_blades.glb, ka_signal.glb, ka_signal_pole.glb, ka_bus.glb, ka_trash.glb"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
from PIL import Image
from meshlib import Mesh, rotm, GLB
from envlib import Atlas
import ka_tex as K

SC = 7.0 / 2.9
def zp(z): return z / SC                       # author a true z for a part above 5.65 m

def save(path, m, atlas_img, em_img=None, name='m', rough=0.9, extra=None):
    g = GLB()
    mats = {'atlas': g.material(name + '_atlas', tex=(name + '_atlas', atlas_img), rough=rough,
                                emissive_tex=(name + '_em', em_img) if em_img is not None else None)}
    for k, v in (extra or {}).items(): mats[k] = g.material(name + '_' + k, **v)
    used = {k: v for k, v in mats.items() if k in m.prims}
    mi = g.mesh(name, m, used); g.node(name, mesh=mi); g.save(path)
    print('%-28s %6d tris' % (path, m.tri_count()))

def bar(m, p0, p1, t, d, uv):
    """thin box from p0 to p1 (x-y plane), thickness t (in-plane), depth d (z)"""
    p0, p1 = np.array(p0, float), np.array(p1, float); c = (p0 + p1) / 2; v = p1 - p0
    L = math.hypot(v[0], v[1]); ang = math.degrees(math.atan2(v[1], v[0]))
    m.box('atlas', c, (L, t, d), R=rotm(0, 0, ang), uv=uv)

# ================================================================== El v2 (t112u: slate teal, 0.95 m columns, 2.2 m hazard band; dy raises the deck)
def el(path='assets/env/el_section.glb', dy=0.0):
    """dy = 0: mission / raid scenes (same envelope as v1). dy = 1.8: open world (girder underside ~8.4 m); world.gd splits columns at
    y < W.el_col_top (5.65 + dy)."""
    A = Atlas(1024); m = Mesh(); m.tex_size = (1024, 1024)
    r_g = A.add('girder', K.to_img(K.girder_side())); r_col = A.add('col', K.to_img(K.column())); r_hz = A.add('hz', K.to_img(K.hazard()))
    r_dk = A.add('under', K.to_img(K.deck_under())); r_bg = A.add('beige', K.to_img(K.beige_inner())); r_lt = A.add('lat', K.to_img(K.lattice()))
    r_x = A.add('cross', K.to_img(K.steel(512, 64, (68, 106, 112), rivet_rows=(5, 58), rivet_cols=tuple(range(8, 512, 64)), seams_x=tuple(range(64, 512, 64)), seed=201)))
    r_cc = A.add('conc', K.to_img(K.concrete())); r_d = A.add('dark', K.to_img(K.dark((28, 36, 38))))
    r_rail = A.add('rail', K.to_img(K.dark((70, 66, 60))))
    L = 16.0; CW = 0.95; HC = 5.6 + dy
    sides = lambda r: {'px': r, 'nx': r, 'pz': r, 'nz': r, 'py': r_d, 'ny': r_d}
    for x in (-5.0, 5.0):
        for z in (-2.9, 2.9):
            m.box('atlas', (x, HC / 2, z), (CW, HC, CW), uv=sides(r_col))                    # riveted box column (moved to the curb)
            m.box('atlas', (x, 1.1, z), (CW + 0.05, 2.2, CW + 0.05), uv=sides(r_hz))         # hazard band, lower 2.2 m
            m.box('atlas', (x, 0.1, z), (CW + 0.15, 0.2, CW + 0.15), uv=r_cc)                 # concrete plinth
            zt = 7.0 * np.sign(z)
            m.box('atlas', (x, HC + 0.5, zp(zt)), (CW, 1.0, zp(CW)), uv=sides(r_col))       # column head (stretched part)
            for r, hh in ((1.6, 0.22), (1.2, 0.45), (0.8, 0.72), (0.45, 0.98)):              # portal haunch, quarter-round in steps
                zc = zt - np.sign(z) * (CW / 2 + r / 2)
                m.box('atlas', (x, HC + 1.0 - hh / 2, zp(zc)), (0.7, hh, zp(r)), uv=sides(r_lt))
        m.box('atlas', (x, 7.0 + dy, 0), (0.7, 0.95, zp(15.6)), uv={'px': r_x, 'nx': r_x, 'py': r_d, 'ny': r_d, 'pz': r_d, 'nz': r_d})   # cross girder
    for s_ in (-1, 1):                                                                      # paneled deck sides
        zc = s_ * 7.75
        uv = {'pz': r_g if s_ > 0 else r_bg, 'nz': r_bg if s_ > 0 else r_g, 'py': r_d, 'ny': r_d, 'px': r_d, 'nx': r_d}
        m.box('atlas', (0, 7.45 + dy, zp(zc)), (L, 1.6, zp(0.3)), uv=uv)
    for zt in (-4.6, -1.8, 1.8, 4.6):                                                       # lattice girders under the tracks
        d = zp(0.22)
        m.box('atlas', (0, 8.0 + dy, zp(zt)), (L, 0.18, d), uv=r_lt); m.box('atlas', (0, 6.78 + dy, zp(zt)), (L, 0.18, d), uv=r_lt)
        for k in range(8):
            x0 = -L / 2 + k * 2.0
            bar(m, (x0 + 0.05, 6.82 + dy, zp(zt)), (x0 + 1.95, 7.95 + dy, zp(zt)), 0.12, d, r_lt)
            bar(m, (x0 + 0.05, 7.95 + dy, zp(zt)), (x0 + 1.95, 6.82 + dy, zp(zt)), 0.12, d, r_lt)
            m.box('atlas', (x0, 7.39 + dy, zp(zt)), (0.12, 1.1, d), uv=r_lt)
    for k in range(4):                                                                      # lateral X bracing in the bottom plane
        x0 = -L / 2 + k * 4.0
        for a, b in (((x0, -7.6), (x0 + 4, 7.6)), ((x0, 7.6), (x0 + 4, -7.6))):
            p0 = np.array([a[0], 6.7 + dy, zp(a[1])]); p1 = np.array([b[0], 6.7 + dy, zp(b[1])]); c = (p0 + p1) / 2; v = p1 - p0
            ang = math.degrees(math.atan2(-v[2], v[0])); Lb = math.hypot(v[0], v[2])
            m.box('atlas', c, (Lb, 0.1, 0.1), R=rotm(0, ang, 0), uv=r_lt)
    m.box('atlas', (0, 8.25 + dy, 0), (L, 0.14, zp(15.8)), uv={'ny': r_dk, 'py': r_d, 'px': r_d, 'nx': r_d, 'pz': r_d, 'nz': r_d})    # deck slab
    for x in np.arange(-L / 2 + 0.45, L / 2, 0.9):
        m.box('atlas', (x, 8.38 + dy, 0), (0.24, 0.12, zp(11.0)), uv=r_rail)               # ties
    for zt in (-2.55, -1.1, 1.1, 2.55):
        m.box('atlas', (0, 8.5 + dy, zp(zt)), (L, 0.12, zp(0.09)), uv=r_rail)              # running rails
    for s_ in (-1, 1):                                                                      # parapet railing
        zt = s_ * 7.85
        for x in np.arange(-L / 2, L / 2 + 0.01, 2.0): m.box('atlas', (x, 8.8 + dy, zp(zt)), (0.08, 0.95, zp(0.08)), uv=r_lt)
        m.box('atlas', (0, 9.27 + dy, zp(zt)), (L, 0.08, zp(0.08)), uv=r_lt); m.box('atlas', (0, 8.9 + dy, zp(zt)), (L, 0.06, zp(0.06)), uv=r_lt)
    save(path, m, A.img, name=os.path.basename(path)[:-4])

# ================================================================== station (t112u: headhouse on the -n side of the El, over the sidewalk)
def station():
    """local frame: x along the El (+t) from the end facing the intersection (x = 0), +z = the -n side (Kensington sidewalk), y up.
    Body x 0..20, z 3.5..10.4 (over the El's -n edge + the sidewalk, just short of the house fronts at 10.5), y 6.4..10.9;
    banded piers on the sidewalk; pitched teal truss canopy over the whole El width behind/above; stair down the far (+x) end."""
    A = Atlas(2048); m = Mesh(); m.tex_size = (2048, 2048)
    Em = Image.new('RGBA', (2048, 2048), (0, 0, 0, 255))
    def add(key, a, em=None):
        r = A.add(key, K.to_img(a))
        if em is not None: Em.paste(K.to_img(em), (int(r[0] - 0.5), int(r[1] - 0.5)))
        return r
    sa, se = K.station_side(1024, 256, 20.0, 5.0); r_side = add('side', sa, se)
    ea, ee = K.station_end(512, 372, 6.9, 5.0); r_end = add('end', ea, ee)
    pa = K.brick_band(128, 640, 640 / 6.4, [(0.5, K.BROWN), (0.45, K.TAN), (0.3, K.BROWN), (0.45, K.TAN)] * 6, seed=301); r_pier = add('pier', pa)
    sp = K.sign_panel(1024, 224); r_sign = add('sign', sp, sp * 0.6)
    r_can = add('canopy', K.canopy()); r_lt = add('lat', K.lattice()); r_dk = add('under', K.deck_under())
    r_tr = add('tread', K.treads()); r_d = add('dark', K.dark((34, 38, 38))); r_cc = add('conc', K.concrete())
    X0, X1, Z0, Z1, Y0, Y1 = 0.0, 20.0, 3.5, 10.4, 6.4, 10.9
    m.box('atlas', ((X0 + X1) / 2, (Y0 + Y1) / 2, (Z0 + Z1) / 2), (X1 - X0, Y1 - Y0, Z1 - Z0), uv={'pz': r_side, 'nz': r_side, 'px': r_end, 'nx': r_end, 'py': r_d, 'ny': r_dk})
    m.box('atlas', ((X0 + X1) / 2, Y1 + 0.07, (Z0 + Z1) / 2), (X1 - X0 + 0.3, 0.14, Z1 - Z0 + 0.3), uv=r_cc)          # coping
    sg = {'nx': r_sign, 'px': r_sign, 'py': r_d, 'ny': r_d, 'pz': r_d, 'nz': r_d}
    m.box('atlas', (X0 - 0.07, 7.75, (Z0 + Z1) / 2), (0.08, 1.45, 6.5), uv=sg)      # t113u: lowered below the El edge girder so it reads in both ref shots                                       # big sign, intersection end
    m.box('atlas', (X0 - 0.25, 5.75, (Z0 + Z1) / 2), (0.08, 0.95, 5.2), uv=sg)                                        # hanging sign under it
    for zz in ((Z0 + Z1) / 2 - 2.2, (Z0 + Z1) / 2 + 2.2): m.box('atlas', (X0 - 0.25, 6.3, zz), (0.05, 0.3, 0.05), uv=r_d)
    m.box('atlas', (10.0, 9.9, Z0 - 0.07), (14.0, 1.2, 0.08), uv={'nz': r_sign, 'pz': r_sign, 'px': r_d, 'nx': r_d, 'py': r_d, 'ny': r_d})   # over the tracks
    for x in (1.2, 7.0, 13.0, 18.8):                                                                                     # banded piers
        m.box('atlas', (x, Y0 / 2, 8.4), (1.2, Y0, 1.2), uv={'px': r_pier, 'nx': r_pier, 'pz': r_pier, 'nz': r_pier, 'py': r_d, 'ny': r_d})
        m.box('atlas', (x, 0.1, 8.4), (1.4, 0.2, 1.4), uv=r_cc)
    # pitched teal truss canopy over the platforms (whole El width), behind / above the body
    ye, yr, ze, xe0, xe1 = 13.4, 15.6, 8.4, 2.0, 32.0
    u0, v0, u1, v1 = r_can
    for s_ in (-1, 1):
        a = np.array([xe0, ye, s_ * ze]); b = np.array([xe1, ye, s_ * ze]); c = np.array([xe1, yr, 0.0]); d = np.array([xe0, yr, 0.0])
        if s_ > 0: m.quad_flat('atlas', a, b, c, d, m.uvpx(u0, v1), m.uvpx(u1, v1), m.uvpx(u1, v0), m.uvpx(u0, v0))
        else: m.quad_flat('atlas', b, a, d, c, m.uvpx(u0, v1), m.uvpx(u1, v1), m.uvpx(u1, v0), m.uvpx(u0, v0))
    u0, v0, u1, v1 = r_dk
    for s_ in (-1, 1):
        a = np.array([xe0, ye - 0.05, s_ * ze]); b = np.array([xe1, ye - 0.05, s_ * ze]); c = np.array([xe1, yr - 0.05, 0.0]); d = np.array([xe0, yr - 0.05, 0.0])
        if s_ > 0: m.quad_flat('atlas', b, a, d, c, m.uvpx(u0, v1), m.uvpx(u1, v1), m.uvpx(u1, v0), m.uvpx(u0, v0))
        else: m.quad_flat('atlas', a, b, c, d, m.uvpx(u0, v1), m.uvpx(u1, v1), m.uvpx(u1, v0), m.uvpx(u0, v0))
    def tb(p0, p1, t=0.14):
        p0, p1 = np.array(p0, float), np.array(p1, float); cc = (p0 + p1) / 2; v = p1 - p0; Lb = np.linalg.norm(v)
        ang = math.degrees(math.atan2(v[1], v[2]))
        m.box('atlas', cc, (t, t, Lb), R=rotm(-ang, 0, 0), uv=r_lt)
    for x in list(np.arange(xe0 + 0.1, xe1, 4.0)) + [xe1 - 0.1]:
        tb((x, ye - 0.1, -ze), (x, ye - 0.1, ze))
        tb((x, ye, -ze), (x, yr - 0.1, 0)); tb((x, ye, ze), (x, yr - 0.1, 0))
        for f in (0.33, 0.66):
            zz = ze * (1 - f); yy = ye + (yr - ye) * f
            for s_ in (-1, 1):
                tb((x, ye - 0.1, s_ * zz), (x, yy - 0.1, s_ * zz), 0.1)
                tb((x, ye - 0.1, s_ * ze * (1 - f + 0.33)), (x, yy - 0.1, s_ * zz), 0.08)
        for s_ in (-1, 1): m.box('atlas', (x, (ye + 11.1) / 2, s_ * ze), (0.16, ye - 11.1, 0.16), uv=r_lt)          # posts on the deck edge
    m.box('atlas', ((xe0 + xe1) / 2, yr - 0.05, 0), (xe1 - xe0, 0.18, 0.3), uv=r_lt)
    # stair down the far end, on the curb side of the sidewalk (z 7.75..9.05), descending toward +x
    z0, z1 = 7.75, 9.05; zc = (z0 + z1) / 2; wst = z1 - z0
    m.box('atlas', (20.4, Y0 - 0.1, zc), (0.8, 0.2, wst + 0.2), uv=r_tr)
    xs0, xs1, yt = 20.8, 31.2, Y0 - 0.1; n = 25
    for k in range(n):
        x = xs0 + (xs1 - xs0) * (k + 0.5) / n; y = yt - (yt - 0.15) * (k + 0.5) / n
        m.box('atlas', (x, y, zc), ((xs1 - xs0) / n + 0.02, 0.06, wst), uv=r_tr)
    for z in (z0 - 0.05, z1 + 0.05):
        bar(m, (xs0, yt - 0.25, z), (xs1, 0.0, z), 0.3, 0.1, r_lt)
        bar(m, (xs0, yt + 0.9, z), (xs1, 0.95, z), 0.06, 0.06, r_lt)
        for k in range(0, n + 1, 3):
            x = xs0 + (xs1 - xs0) * k / n; y = yt - (yt - 0.15) * k / n
            m.box('atlas', (x, y + 0.5, z), (0.05, 1.0, 0.05), uv=r_lt)
        m.box('atlas', (20.4, Y0 + 0.4, z), (0.8, 0.06, 0.06), uv=r_lt)
    for xs in (24.0, 27.6):
        ys = yt - (yt - 0.15) * (xs - xs0) / (xs1 - xs0)
        m.box('atlas', (xs, (ys - 0.3) / 2, zc), (0.25, ys - 0.3, 0.25), uv=r_lt)
    save('assets/env/ka_station.glb', m, A.img, Em, name='ka_station')
    A.img.save('/workspace/kad_work/tex2/station_atlas.png')

# ================================================================== props
def props():
    # blade signs: KENSINGTON AVE along local x, ALLEGHENY AVE along local z (origin = column face, y up)
    A = Atlas(512); m = Mesh(); m.tex_size = (512, 512)
    rk = A.add('k', K.to_img(K.blade('KENSINGTON AVE'))); ra = A.add('a', K.to_img(K.blade('ALLEGHENY AVE'))); rd = A.add('d', K.to_img(K.dark((40, 44, 44))))
    m.box('atlas', (-1.4, 3.75, 0), (1.8, 0.3, 0.03), uv={'pz': rk, 'nz': rk, 'px': rd, 'nx': rd, 'py': rd, 'ny': rd})
    m.box('atlas', (0, 3.35, 1.42), (0.03, 0.3, 1.8), uv={'px': ra, 'nx': ra, 'pz': rd, 'nz': rd, 'py': rd, 'ny': rd})
    m.box('atlas', (-0.5, 3.75, 0), (0.08, 0.36, 0.08), uv=rd); m.box('atlas', (0, 3.35, 0.5), (0.08, 0.36, 0.08), uv=rd)
    save('assets/env/ka_blades.glb', m, A.img, name='ka_blades')
    # 3-light signal head on a short bracket (faces +z), red lit
    for nm, pole in (('ka_signal', False), ('ka_signal_pole', True)):
        A = Atlas(256); m = Mesh(); m.tex_size = (256, 256)
        sa, se = K.signal_face(64, 160, 'r'); E = Image.new('RGBA', (256, 256), (0, 0, 0, 255))
        rf = A.add('f', K.to_img(sa)); E.paste(K.to_img(se), (int(rf[0] - 0.5), int(rf[1] - 0.5)))
        ry = A.add('y', K.to_img(K.canvas(16, 16, (220, 176, 30)))); rg = A.add('g', K.to_img(K.concrete(32, 32, (128, 130, 130)))); rb = A.add('b', K.to_img(K.dark((22, 22, 22))))
        def head(cx, cy, cz):
            m.box('atlas', (cx, cy, cz), (0.36, 1.05, 0.28), uv={'pz': rf, 'nz': ry, 'px': ry, 'nx': ry, 'py': ry, 'ny': ry})
            for k in range(3): m.box('atlas', (cx, cy + 0.33 - k * 0.33 + 0.13, cz + 0.22), (0.3, 0.03, 0.18), uv=rb)
            m.box('atlas', (cx, cy, cz - 0.16), (0.56, 1.25, 0.03), uv=rb)                     # backplate
        if not pole:
            head(0.7, 3.2, 0.0); m.box('atlas', (0.55, 3.2, -0.16), (0.3, 0.08, 0.08), uv=rg)
        else:
            m.cyl('atlas', (0, 0, 0), (0, 6.6, 0), 0.13, 0.1, seg=8, uv=rg)
            m.box('atlas', (-1.8, 6.2, 0), (3.6, 0.12, 0.12), uv=rg)                           # mast arm along -x
            head(-3.4, 5.55, 0.0); head(0.0, 3.0, 0.3)
            m.cyl('atlas', (0, 0, 0), (0, 0.4, 0), 0.22, 0.2, seg=8, uv=rg)
        save('assets/env/%s.glb' % nm, m, A.img, E, name=nm)
    # look-alike city bus (12 m along x)
    A = Atlas(1024); m = Mesh(); m.tex_size = (1024, 1024)
    rs = A.add('s', K.to_img(K.bus_side())); rf = A.add('f', K.to_img(K.bus_front())); rt = A.add('t', K.to_img(K.canvas(32, 32, (200, 200, 196)))); rb = A.add('b', K.to_img(K.dark((18, 18, 18))))
    m.box('atlas', (0, 1.75, 0), (12.0, 3.0, 2.6), uv={'pz': rs, 'nz': rs, 'px': rf, 'nx': rf, 'py': rt, 'ny': rb})
    for x in (-3.6, 3.6):
        for z in (-1.1, 1.1): m.cyl('atlas', (x, 0.5, z - 0.15), (x, 0.5, z + 0.15), 0.5, seg=10, uv=rb)
    m.box('atlas', (0, 3.35, 0), (3.0, 0.2, 1.6), uv=rt)
    save('assets/env/ka_bus.glb', m, A.img, name='ka_bus')
    # green trash can
    A = Atlas(128); m = Mesh(); m.tex_size = (128, 128)
    rt = A.add('t', K.to_img(K.trash_green())); rd = A.add('d', K.to_img(K.dark((20, 30, 24))))
    m.cyl('atlas', (0, 0, 0), (0, 1.0, 0), 0.32, 0.34, seg=10, uv=rt); m.cyl('atlas', (0, 1.0, 0), (0, 1.06, 0), 0.36, seg=10, uv=rd)
    save('assets/env/ka_trash.glb', m, A.img, name='ka_trash')

if __name__ == '__main__':
    el('assets/env/el_section.glb', 0.0); el('assets/env/el_section_tall.glb', 1.8); station(); props()
