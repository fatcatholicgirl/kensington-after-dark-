"""Tiny low-poly modelling kit + GLB writer (no deps beyond numpy/PIL).
Meshes are built from primitives (box, cylinder, loft, extrude) with UVs either into an atlas
rect (pixels) or world-tiled. Supports node hierarchies, skins (1-2 bone weights) and materials
with embedded PNG textures (nearest-filter samplers)."""
import json, struct, io, math
import numpy as np

def rotm(rx=0.0, ry=0.0, rz=0.0):
    """Rotation matrix from Euler degrees (applied X, then Y, then Z)."""
    rx, ry, rz = map(math.radians, (rx, ry, rz))
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Z @ Y @ X

def look_basis(d, up=(0, 1, 0)):
    """Basis whose +Y axis points along d."""
    d = np.array(d, float); d /= np.linalg.norm(d)
    u = np.array(up, float)
    if abs(np.dot(u, d)) > 0.95: u = np.array([1.0, 0, 0]) if abs(d[0]) < 0.9 else np.array([0, 0, 1.0])
    x = np.cross(d, u); x /= np.linalg.norm(x)
    z = np.cross(x, d)
    return np.stack([x, d, z], axis=1)

class Mesh:
    """One mesh = several primitives (one per material). Verts carry optional skin data."""
    def __init__(self):
        self.prims = {}   # mat -> dict(pos, nor, uv, idx, j, w)
        self.cur_bone = None   # (j0, j1, w0) default skin binding for new geometry
        self.tex_size = (256, 256)

    def _p(self, mat):
        if mat not in self.prims:
            self.prims[mat] = dict(pos=[], nor=[], uv=[], idx=[], j=[], w=[])
        return self.prims[mat]

    def _skin(self, p, n=1, bones=None):
        b = bones if bones is not None else self.cur_bone
        for _ in range(n):
            if b is None: p['j'].append((0, 0, 0, 0)); p['w'].append((1, 0, 0, 0))
            elif isinstance(b, int): p['j'].append((b, 0, 0, 0)); p['w'].append((1, 0, 0, 0))
            else: p['j'].append((b[0], b[1], 0, 0)); p['w'].append((b[2], 1 - b[2], 0, 0))

    def uvpx(self, u, v):
        return (u / self.tex_size[0], v / self.tex_size[1])

    def tri_flat(self, mat, a, b, c, ta, tb, tc, bones=None):
        p = self._p(mat)
        a, b, c = map(lambda x: np.asarray(x, float), (a, b, c))
        n = np.cross(b - a, c - a); l = np.linalg.norm(n)
        if l < 1e-12: return
        n = n / l
        base = len(p['pos'])
        for v, t in ((a, ta), (b, tb), (c, tc)):
            p['pos'].append(v); p['nor'].append(n); p['uv'].append(t)
        self._skin(p, 3, bones)
        p['idx'] += [base, base + 1, base + 2]

    def tri_out(self, mat, a, b, c, ta, tb, tc, out, bones=None):
        a, b, c = map(lambda x: np.asarray(x, float), (a, b, c))
        if np.dot(np.cross(b - a, c - a), out) < 0:
            self.tri_flat(mat, a, c, b, ta, tc, tb, bones)
        else:
            self.tri_flat(mat, a, b, c, ta, tb, tc, bones)

    def quad_flat(self, mat, a, b, c, d, ta, tb, tc, td, bones=None):
        # a b c d counter-clockwise seen from the front
        self.tri_flat(mat, a, b, c, ta, tb, tc, bones); self.tri_flat(mat, a, c, d, ta, tc, td, bones)

    def grid(self, mat, P, U, smooth=True, close_u=False, bones_rows=None, flip=False, auto_orient=True, inward=False):
        """P: rows x cols x 3 positions; U: rows x cols x 2 uv (already normalized). Rows go along v.
        Smooth normals computed over the grid. bones_rows: per-row skin binding."""
        P = np.asarray(P, float); U = np.asarray(U, float)
        R, C = P.shape[0], P.shape[1]
        p = self._p(mat)
        if auto_orient and R > 1 and C > 2:
            # make normals point away from the local ring centre (outward)
            score = 0.0
            for r in range(R - 1):
                cen = (P[r].mean(axis=0) + P[r + 1].mean(axis=0)) / 2
                for c in range(C - 1):
                    a, b, d = P[r, c], P[r, c + 1], P[r + 1, c]
                    n = np.cross(b - a, d - a)
                    score += np.dot(n, (a + b + d) / 3 - cen)
            flip = score < 0
            if inward: flip = not flip
        if smooth:
            N = np.zeros_like(P)
            for r in range(R - 1):
                for c in range(C - 1):
                    a, b, cc, d = P[r, c], P[r, c + 1], P[r + 1, c + 1], P[r + 1, c]
                    n = np.cross(b - a, cc - a)
                    n2 = np.cross(cc - a, d - a)
                    if flip: n, n2 = -n, -n2
                    for (rr, ccx) in ((r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c)):
                        N[rr, ccx] += n + n2
            if close_u:   # weld seam normals
                s = N[:, 0] + N[:, -1]; N[:, 0] = s; N[:, -1] = s
            ln = np.linalg.norm(N, axis=2, keepdims=True); ln[ln < 1e-12] = 1
            N = N / ln
            base = len(p['pos'])
            for r in range(R):
                for c in range(C):
                    p['pos'].append(P[r, c]); p['nor'].append(N[r, c]); p['uv'].append(tuple(U[r, c]))
                    self._skin(p, 1, bones_rows[r] if bones_rows else None)
            for r in range(R - 1):
                for c in range(C - 1):
                    i0 = base + r * C + c; i1 = i0 + 1; i2 = i0 + C + 1; i3 = i0 + C
                    if flip: p['idx'] += [i0, i2, i1, i0, i3, i2]
                    else: p['idx'] += [i0, i1, i2, i0, i2, i3]
        else:
            for r in range(R - 1):
                br = bones_rows[r] if bones_rows else None
                for c in range(C - 1):
                    a, b, cc, d = P[r, c], P[r, c + 1], P[r + 1, c + 1], P[r + 1, c]
                    ta, tb, tc, td = U[r, c], U[r, c + 1], U[r + 1, c + 1], U[r + 1, c]
                    if flip: self.quad_flat(mat, a, d, cc, b, ta, td, tc, tb, br)
                    else: self.quad_flat(mat, a, b, cc, d, ta, tb, tc, td, br)

    # ---------------------------------------------------------------- primitives
    def box(self, mat, center, size, R=None, uv=None, tile=None, bones=None, faces='all', bevel=0.0):
        """uv: atlas rect (u0,v0,u1,v1) px applied to every face, or dict face->rect (faces: px nx py ny pz nz).
        tile: meters per texture repeat (world-scale UVs). bevel: chamfer size (makes 26-sided rounded box)."""
        c = np.asarray(center, float); s = np.asarray(size, float) / 2
        R = np.eye(3) if R is None else np.asarray(R)
        if bevel > 0:
            return self.rbox(mat, center, size, R, uv, bevel, bones)
        F = {'px': ((1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)),
             'nx': ((-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)),
             'py': ((-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)),
             'ny': ((-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)),
             'pz': ((-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)),
             'nz': ((1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1))}
        for f, cs in F.items():
            if faces != 'all' and f not in faces: continue
            vs = [c + R @ (np.array(k) * s) for k in cs]
            if tile:
                e1 = vs[1] - vs[0]; e2 = vs[3] - vs[0]
                w = np.linalg.norm(e1) / tile; h = np.linalg.norm(e2) / tile
                # world-anchored offset so neighbouring boxes line up
                o = vs[0]
                ax = e1 / (np.linalg.norm(e1) + 1e-9); ay = e2 / (np.linalg.norm(e2) + 1e-9)
                ou = np.dot(o, ax) / tile; ov = np.dot(o, ay) / tile
                ts = [(ou, -ov), (ou + w, -ov), (ou + w, -ov - h), (ou, -ov - h)]
            else:
                r = uv[f] if isinstance(uv, dict) else uv
                if r is None: r = (0, 0, 1, 1)
                u0, v0, u1, v1 = r
                ts = [self.uvpx(u0, v1), self.uvpx(u1, v1), self.uvpx(u1, v0), self.uvpx(u0, v0)]
            self.quad_flat(mat, *vs, *ts, bones=bones)

    def rbox(self, mat, center, size, R, uv, bev, bones):
        """Chamfered box: shrink faces by bev and add bevel strips + corner tris (smooth-ish silhouette)."""
        c = np.asarray(center, float); h = np.asarray(size, float) / 2
        bev = min(bev, *(h * 0.9))
        R = np.eye(3) if R is None else np.asarray(R)
        inner = h - bev
        # build as loft along Y: rings of octagon-ish cross sections (chamfered rectangle)
        def ring(y, ix, iz, b):
            pts = [(ix, iz + b), (ix + b, iz), (ix + b, -iz), (ix, -iz - b), (-ix, -iz - b), (-ix - b, -iz), (-ix - b, iz), (-ix, iz + b)]
            return [(x, y, z) for x, z in pts] + [(pts[0][0], y, pts[0][1])]
        rows = [ring(-h[1], inner[0], inner[2], 0), ring(-h[1], inner[0], inner[2], bev), ring(-inner[1], inner[0], inner[2], bev),
                ring(inner[1], inner[0], inner[2], bev), ring(h[1], inner[0], inner[2], bev), ring(h[1], inner[0], inner[2], 0)]
        rows[1] = [(x, -h[1] + 0 * bev, z) for (x, _, z) in ring(0, inner[0] - 0, inner[2], bev * 0.0)]
        rows[4] = [(x, h[1], z) for (x, _, z) in ring(0, inner[0], inner[2], 0)]
        rows = [ring(-h[1], inner[0] - bev * 0.0, inner[2], 0)] + [ring(-inner[1] - bev * 0.0, inner[0], inner[2], bev)] + \
               [ring(inner[1], inner[0], inner[2], bev)] + [ring(h[1], inner[0], inner[2], 0)]
        P = np.array([[c + R @ np.array(v) for v in r] for r in rows])
        u0, v0, u1, v1 = uv if uv and not isinstance(uv, dict) else (0, 0, 8, 8)
        C = P.shape[1]
        U = np.array([[self.uvpx(u0 + (u1 - u0) * k / (C - 1), v1 - (v1 - v0) * r / (len(rows) - 1)) for k in range(C)] for r in range(len(rows))])
        self.grid(mat, P, U, smooth=False, bones_rows=[bones] * len(rows))
        # caps
        for r, flip in ((0, True), (len(rows) - 1, False)):
            ring_pts = P[r][:-1]
            cen = ring_pts.mean(axis=0)
            for k in range(len(ring_pts)):
                a, b = ring_pts[k], ring_pts[(k + 1) % len(ring_pts)]
                t = self.uvpx((u0 + u1) / 2, (v0 + v1) / 2)
                self.tri_out(mat, cen, a, b, t, t, t, cen - c, bones)

    def cyl(self, mat, p0, p1, r0, r1=None, seg=8, uv=None, caps=True, smooth=True, bones=None, tile=None, rscale=(1, 1), cap_uv=None, rot0=0.0):
        r1 = r0 if r1 is None else r1
        p0 = np.asarray(p0, float); p1 = np.asarray(p1, float)
        B = look_basis(p1 - p0)
        L = np.linalg.norm(p1 - p0)
        rows = []
        for pt, r in ((p0, r0), (p1, r1)):
            row = []
            for k in range(seg + 1):
                a = 2 * math.pi * k / seg + rot0
                row.append(pt + B @ np.array([math.cos(a) * r * rscale[0], 0, math.sin(a) * r * rscale[1]]))
            rows.append(row)
        if tile:
            circ = 2 * math.pi * max(r0, r1)
            U = np.array([[(circ * k / seg / tile, -L * j / tile) for k in range(seg + 1)] for j in range(2)])
        else:
            u0, v0, u1, v1 = uv if uv else (0, 0, 8, 8)
            U = np.array([[self.uvpx(u0 + (u1 - u0) * k / seg, v1 - (v1 - v0) * j) for k in range(seg + 1)] for j in range(2)])
        self.grid(mat, np.array(rows), U, smooth=smooth, close_u=True, bones_rows=[bones, bones], flip=True)
        if caps:
            cr = cap_uv or uv or (0, 0, 8, 8)
            for j, (pt, flip) in enumerate(((p0, False), (p1, True))):
                ring = rows[j][:-1]
                for k in range(seg):
                    a, b = ring[k], ring[(k + 1) % seg]
                    def tuvf(q):
                        d = B.T @ (q - pt); rr = max(r0, r1) or 1
                        return self.uvpx(cr[0] + (cr[2] - cr[0]) * (0.5 + 0.5 * d[0] / rr), cr[1] + (cr[3] - cr[1]) * (0.5 + 0.5 * d[2] / rr))
                    out = (p0 - p1) if j == 0 else (p1 - p0)
                    self.tri_out(mat, pt, a, b, tuvf(pt), tuvf(a), tuvf(b), out, bones)

    def loft(self, mat, rings, uv, smooth=True, bones_rows=None, cap0=False, cap1=False, closed=True, u_range=None):
        """rings: list of lists of 3D points (same count). closed: ring wraps around (adds seam column)."""
        rings = [list(map(lambda q: np.asarray(q, float), r)) for r in rings]
        if closed: rings = [r + [r[0]] for r in rings]
        Rn = len(rings); Cn = len(rings[0])
        u0, v0, u1, v1 = uv
        U = np.array([[self.uvpx(u0 + (u1 - u0) * k / (Cn - 1), v0 + (v1 - v0) * j / (Rn - 1)) for k in range(Cn)] for j in range(Rn)])
        self.grid(mat, np.array(rings), U, smooth=smooth, close_u=closed, bones_rows=bones_rows)
        for flag, j, flip in ((cap0, 0, True), (cap1, Rn - 1, False)):
            if not flag: continue
            ring = rings[j][:-1] if closed else rings[j]
            cen = np.mean(ring, axis=0)
            allc = np.mean([np.mean(r, axis=0) for r in rings], axis=0)
            out = cen - allc
            t = U[j, Cn // 2]
            b = bones_rows[j] if bones_rows else None
            for k in range(len(ring)):
                a, bb = ring[k], ring[(k + 1) % len(ring)]
                self.tri_out(mat, cen, a, bb, t, t, t, out, b)

    def extrude(self, mat, poly, depth, origin=(0, 0, 0), R=None, uv=None, side_uv=None, bones=None, tile=None, bevel_sides=False):
        """Extrude a 2D polygon (x,y list, CCW) along local +Z by depth (centered). Caps get planar UVs
        mapped from the polygon bbox into uv rect (px) or world tile."""
        R = np.eye(3) if R is None else np.asarray(R)
        o = np.asarray(origin, float)
        poly = [tuple(map(float, p)) for p in poly]
        if area2(poly) < 0: poly = poly[::-1]
        xs = [p[0] for p in poly]; ys = [p[1] for p in poly]
        mnx, mxx, mny, mxy = min(xs), max(xs), min(ys), max(ys)
        def capuv(x, y):
            if tile: return (x / tile, -y / tile)
            u0, v0, u1, v1 = uv
            return self.uvpx(u0 + (u1 - u0) * (x - mnx) / (mxx - mnx + 1e-9), v1 - (v1 - v0) * (y - mny) / (mxy - mny + 1e-9))
        tris = earclip(poly)
        h = depth / 2
        W = lambda x, y, z: o + R @ np.array([x, y, z])
        for (i, j, k) in tris:
            a, b, c = poly[i], poly[j], poly[k]
            self.tri_flat(mat, W(*a, h), W(*b, h), W(*c, h), capuv(*a), capuv(*b), capuv(*c), bones)
            self.tri_flat(mat, W(*a, -h), W(*c, -h), W(*b, -h), capuv(*a), capuv(*c), capuv(*b), bones)
        su = side_uv or uv
        n = len(poly)
        per = sum(math.dist(poly[i], poly[(i + 1) % n]) for i in range(n))
        acc = 0
        for i in range(n):
            a, b = poly[i], poly[(i + 1) % n]
            l = math.dist(a, b)
            if tile:
                ta, tb = (acc / tile, 0), ((acc + l) / tile, 0); tc, td = ((acc + l) / tile, -depth / tile), (acc / tile, -depth / tile)
            else:
                u0, v0, u1, v1 = su
                ua = u0 + (u1 - u0) * acc / per; ub = u0 + (u1 - u0) * (acc + l) / per
                ta, tb, tc, td = self.uvpx(ua, v1), self.uvpx(ub, v1), self.uvpx(ub, v0), self.uvpx(ua, v0)
            self.quad_flat(mat, W(*a, -h), W(*b, -h), W(*b, h), W(*a, h), ta, tb, tc, td, bones)
            acc += l

    def plane(self, mat, center, w, h, R=None, uv=None, bones=None, double=False):
        c = np.asarray(center, float); R = np.eye(3) if R is None else np.asarray(R)
        vs = [c + R @ np.array(v) for v in ((-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0))]
        u0, v0, u1, v1 = uv
        ts = [self.uvpx(u0, v1), self.uvpx(u1, v1), self.uvpx(u1, v0), self.uvpx(u0, v0)]
        self.quad_flat(mat, *vs, *ts, bones=bones)
        if double: self.quad_flat(mat, vs[1], vs[0], vs[3], vs[2], ts[1], ts[0], ts[3], ts[2], bones=bones)

    def tri_count(self):
        return sum(len(p['idx']) // 3 for p in self.prims.values())

def area2(poly):
    return sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))

def earclip(poly):
    idx = list(range(len(poly))); out = []
    def inside(p, a, b, c):
        def s(p1, p2, p3): return (p1[0] - p3[0]) * (p2[1] - p3[1]) - (p2[0] - p3[0]) * (p1[1] - p3[1])
        d1, d2, d3 = s(p, a, b), s(p, b, c), s(p, c, a)
        return not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0))
    guard = 0
    while len(idx) > 3 and guard < 10000:
        guard += 1
        for k in range(len(idx)):
            i0, i1, i2 = idx[k - 1], idx[k], idx[(k + 1) % len(idx)]
            a, b, c = poly[i0], poly[i1], poly[i2]
            if (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]) <= 1e-12: continue
            if any(inside(poly[j], a, b, c) for j in idx if j not in (i0, i1, i2)): continue
            out.append((i0, i1, i2)); idx.pop(k); break
        else:
            break
    if len(idx) == 3: out.append(tuple(idx))
    return out

# ------------------------------------------------------------------ GLB writer
class GLB:
    def __init__(self):
        self.j = {"asset": {"version": "2.0", "generator": "UTE meshlib"}, "scene": 0, "scenes": [{"nodes": []}],
                  "nodes": [], "meshes": [], "materials": [], "textures": [], "images": [], "samplers": [
                      {"magFilter": 9728, "minFilter": 9728, "wrapS": 10497, "wrapT": 10497}],
                  "accessors": [], "bufferViews": [], "buffers": []}
        self.bin = bytearray()
        self.matidx = {}
        self.imgidx = {}

    def _view(self, data, target=None):
        while len(self.bin) % 4: self.bin.append(0)
        off = len(self.bin); self.bin += data
        v = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target: v["target"] = target
        self.j["bufferViews"].append(v); return len(self.j["bufferViews"]) - 1

    def _acc(self, arr, ctype, typ, target=None, minmax=False, normalized=False):
        arr = np.asarray(arr)
        dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}[ctype]
        a = arr.astype(dt)
        v = self._view(a.tobytes(), target)
        acc = {"bufferView": v, "componentType": ctype, "count": int(a.shape[0]), "type": typ}
        if normalized: acc["normalized"] = True
        if minmax:
            acc["min"] = [float(x) for x in a.min(axis=0)]; acc["max"] = [float(x) for x in a.max(axis=0)]
        self.j["accessors"].append(acc); return len(self.j["accessors"]) - 1

    def image(self, key, pil_img):
        if key in self.imgidx: return self.imgidx[key]
        b = io.BytesIO(); pil_img.save(b, "PNG")
        v = self._view(b.getvalue())
        self.j["images"].append({"bufferView": v, "mimeType": "image/png", "name": key})
        self.j["textures"].append({"sampler": 0, "source": len(self.j["images"]) - 1})
        self.imgidx[key] = len(self.j["textures"]) - 1
        return self.imgidx[key]

    def material(self, name, tex=None, color=(1, 1, 1, 1), metal=0.0, rough=0.85, emissive_tex=None, emissive=(0, 0, 0), alpha=None, double=False):
        """tex / emissive_tex: (key, PIL image)."""
        if name in self.matidx: return self.matidx[name]
        m = {"name": name, "pbrMetallicRoughness": {"baseColorFactor": list(color), "metallicFactor": metal, "roughnessFactor": rough}}
        if tex is not None: m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": self.image(*tex)}
        if emissive_tex is not None:
            m["emissiveTexture"] = {"index": self.image(*emissive_tex)}; m["emissiveFactor"] = list(emissive) if any(emissive) else [1, 1, 1]
        elif any(emissive): m["emissiveFactor"] = list(emissive)
        if alpha == "mask": m["alphaMode"] = "MASK"; m["alphaCutoff"] = 0.5
        elif alpha == "blend": m["alphaMode"] = "BLEND"
        if double: m["doubleSided"] = True
        self.j["materials"].append(m); self.matidx[name] = len(self.j["materials"]) - 1
        return self.matidx[name]

    def mesh(self, name, mesh, mats, skinned=False):
        """mats: dict matname -> material index."""
        prims = []
        for mname, p in mesh.prims.items():
            if not p['idx']: continue
            attrs = {"POSITION": self._acc(p['pos'], 5126, "VEC3", 34962, minmax=True),
                     "NORMAL": self._acc(p['nor'], 5126, "VEC3", 34962),
                     "TEXCOORD_0": self._acc(p['uv'], 5126, "VEC2", 34962)}
            if skinned:
                attrs["JOINTS_0"] = self._acc(p['j'], 5123, "VEC4", 34962)
                attrs["WEIGHTS_0"] = self._acc(p['w'], 5126, "VEC4", 34962)
            ic = 5125 if len(p['pos']) > 65535 else 5123
            prims.append({"attributes": attrs, "indices": self._acc(p['idx'], ic, "SCALAR", 34963), "material": mats[mname]})
        self.j["meshes"].append({"name": name, "primitives": prims})
        return len(self.j["meshes"]) - 1

    def node(self, name, parent=None, t=(0, 0, 0), r=None, s=None, mesh=None, skin=None, extras=None):
        n = {"name": name}
        if any(t): n["translation"] = [float(x) for x in t]
        if r is not None: n["rotation"] = [float(x) for x in r]
        if s is not None: n["scale"] = [float(x) for x in s]
        if mesh is not None: n["mesh"] = mesh
        if skin is not None: n["skin"] = skin
        if extras: n["extras"] = extras
        self.j["nodes"].append(n); i = len(self.j["nodes"]) - 1
        if parent is None: self.j["scenes"][0]["nodes"].append(i)
        else: self.j["nodes"][parent].setdefault("children", []).append(i)
        return i

    def skin(self, joints, inv_binds, root=None):
        ib = self._acc(np.array(inv_binds, np.float32).reshape(-1, 16), 5126, "MAT4")
        s = {"joints": joints, "inverseBindMatrices": ib}
        if root is not None: s["skeleton"] = root
        self.j.setdefault("skins", []).append(s); return len(self.j["skins"]) - 1

    def save(self, path):
        for k in ("textures", "images", "materials", "skins"):
            if k in self.j and not self.j[k]: del self.j[k]
        if "textures" not in self.j: self.j.pop("samplers", None)
        while len(self.bin) % 4: self.bin.append(0)
        self.j["buffers"] = [{"byteLength": len(self.bin)}]
        js = json.dumps(self.j, separators=(",", ":")).encode()
        while len(js) % 4: js += b" "
        out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(self.bin))
        out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin)
        open(path, "wb").write(out)

def simple_glb(path, mesh, matdefs, name="model", extras_nodes=()):
    """Write a static single-mesh GLB. matdefs: name -> kwargs for GLB.material. extras_nodes: [(name, pos)] marker empties."""
    g = GLB()
    mats = {m: g.material(m, **matdefs[m]) for m in mesh.prims}
    mi = g.mesh(name, mesh, mats)
    root = g.node(name, mesh=mi)
    for nm, pos in extras_nodes:
        g.node(nm, parent=root, t=pos)
    g.save(path)
    return mesh.tri_count()
