"""Sheet-driven hero builder (v3): silhouettes from the model-sheet FRONT/SIDE masks -> lofted, skinned low-poly mesh;
albedo baked by planar projection of the FRONT/BACK/SIDE crops (+ the face close-up for the face) into a 512 body atlas
and a 256 head texture. Usage: python tools/sheet_hero.py <name> [...]   (crops from tools/sheet_crop.py)"""
import sys, os, math, json
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from meshlib import Mesh, GLB, rotm
OUT = 'assets/characters'; CROPS = 'reference/crops'
H_MODEL = 1.80
NAMES = ['hips', 'spine', 'chest', 'neck', 'head', 'upperarm_L', 'forearm_L', 'hand_L', 'upperarm_R', 'forearm_R', 'hand_R',
         'thigh_L', 'shin_L', 'foot_L', 'thigh_R', 'shin_R', 'foot_R']
PARENT = dict(hips=None, spine='hips', chest='spine', neck='chest', head='neck', upperarm_L='chest', forearm_L='upperarm_L', hand_L='forearm_L',
              upperarm_R='chest', forearm_R='upperarm_R', hand_R='forearm_R', thigh_L='hips', shin_L='thigh_L', foot_L='shin_L',
              thigh_R='hips', shin_R='thigh_R', foot_R='shin_R')
BI = {n: i for i, n in enumerate(NAMES)}

# face close-up landmarks (crop px): right eye (image-left), left eye, left ear; yaw from ear/eyes
FACE_LM = dict(reid=((100, 115), (170, 103), (285, 140)), choi=((103, 112), (170, 90), (280, 125)),
               miller=((102, 105), (170, 87), (275, 150)), ka_guard=((110, 125), (175, 108), (290, 145)))
# front-view head window landmarks (cols relative to crop centre-45, rows from crop top): eyeR, eyeL, mouth, chin row
FRONT_LM = dict(reid=((32, 41), (58, 41), (46, 64), 79), choi=((33, 43), (57, 43), (46, 66), 80),
                miller=((32, 37), (58, 37), (46, 57), 69), ka_guard=((33, 38), (57, 38), (46, 58), 72))
CLOSE_MOUTH = dict(reid=(140, 192), choi=(140, 178), miller=(135, 170), ka_guard=(140, 190))
HI = 4
SPEC = dict(
    reid=dict(title='A. REID (protagonist)', weapon='m4a1_sd', target=4400, headset=True),
    choi=dict(title='CHOI (recon)', weapon='mp5sd', target=3800, headset=True),
    miller=dict(title='MILLER (assault/support)', weapon='shotgun_870', target=5000, headset=False),
    ka_guard=dict(title='K&A DEPOT GUARD (enemy)', weapon='ak47', target=4000, headset=True),
)

def runs(row):
    r = []; on = False
    for i, v in enumerate(row):
        if v and not on: on, s = True, i
        if not v and on: on = False; r.append((s, i - 1))
    if on: r.append((s, len(row) - 1))
    return r

def fill_bg(rgb, mask, it=40):
    """Push foreground colours into the background (so projections never sample grey bg)."""
    c = rgb.copy(); m = mask.astype(np.float32)
    acc = c * m[..., None]
    for _ in range(it):
        if m.min() > 0: break
        s = np.zeros_like(acc); w = np.zeros_like(m)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            s += np.roll(np.roll(acc, dy, 0), dx, 1); w += np.roll(np.roll(m, dy, 0), dx, 1)
        new = (m == 0) & (w > 0)
        acc[new] = s[new] / w[new][:, None]; m[new] = 1
    return acc

class View:
    def __init__(self, name, v):
        im = np.asarray(Image.open(f'{CROPS}/{name}_{v}.png').convert('RGBA')).astype(np.float32)
        self.mask = im[..., 3] > 127
        self.rgb = fill_bg(im[..., :3] / 255.0, self.mask)
        self.H, self.W = self.mask.shape
        ys = np.nonzero(self.mask.any(1))[0]
        self.top, self.sole = ys[0], ys[-1]
    def row(self, Y, s): return int(round(self.sole - Y / s))
    def runs_at(self, Y, s):
        r = self.row(Y, s)
        if r < 0 or r >= self.H: return []
        return [rr for rr in runs(self.mask[r]) if rr[1] - rr[0] >= 2]
    def sample(self, col, row):
        c = np.clip(np.round(col).astype(int), 0, self.W - 1); r = np.clip(np.round(row).astype(int), 0, self.H - 1)
        inside = (col >= 0) & (col < self.W) & (row >= 0) & (row < self.H)
        return self.rgb[r, c], self.mask[r, c] & inside

def pick(rs, target):
    if not rs: return None
    return min(rs, key=lambda r: 0 if r[0] <= target <= r[1] else min(abs(r[0] - target), abs(r[1] - target)))

def smooth(a, k=1):
    a = np.asarray(a, float); out = a.copy()
    for i in range(len(a)):
        lo, hi = max(0, i - k), min(len(a), i + k + 1); out[i] = a[lo:hi].mean(0)
    return out

def ring(cx, y, cz, rx, rzf, rzb, n, ex=2.4, t0=math.pi):
    pts = []
    for k in range(n + 1):
        t = t0 + 2 * math.pi * (k % n) / n
        s_, c_ = math.sin(t), math.cos(t)
        x = math.copysign(abs(s_) ** (2 / ex), s_) * rx
        z = math.copysign(abs(c_) ** (2 / ex), c_) * (rzf if c_ >= 0 else rzb)
        pts.append((cx + x, y, cz + z))
    return pts

class Hero:
    def __init__(self, name):
        self.name = name
        self.F, self.S, self.B = View(name, 'front'), View(name, 'side'), View(name, 'back')
        self.s = H_MODEL / (self.F.sole - self.F.top)
        self.sS = H_MODEL / (self.S.sole - self.S.top); self.sB = H_MODEL / (self.B.sole - self.B.top)
        s = self.s
        def legmid(V, sc):
            rs = V.runs_at(0.42, sc); rs = sorted(rs, key=lambda r: r[1] - r[0], reverse=True)[:2]; rs.sort()
            return (rs[0][1] + rs[1][0]) / 2 if len(rs) == 2 else V.W / 2
        self.cxF = legmid(self.F, s); self.cxB = legmid(self.B, self.sB)
        sr = self.S.runs_at(0.40, self.sS); sr = max(sr, key=lambda r: r[1] - r[0]); self.czS = (sr[0] + sr[1]) / 2
        self.make_face_window()
        # landmarks
        Y = 0.5
        while Y < 1.2:
            r = self.F.row(Y, s)
            if self.F.mask[r, int(round(self.cxF))] and self.F.mask[r, int(round(self.cxF)) - 2] and self.F.mask[r, int(round(self.cxF)) + 2]: break
            Y += s
        self.crotch = Y
        Y = 1.50; self.armpit = None
        while Y > 1.0:
            rs = self.F.runs_at(Y, s)
            mid = [r for r in rs if r[0] <= self.cxF <= r[1]]
            if mid and len([r for r in rs if r[1] < mid[0][0]]) and len([r for r in rs if r[0] > mid[0][1]]): self.armpit = Y; break
            Y -= s
        self.armpit = self.armpit or 1.30
        self.top = H_MODEL
        # neck: narrowest torso-run between 1.40 and 1.66
        best = (9, 1.5)
        Y = 1.42
        while Y < 1.68:
            r = pick(self.F.runs_at(Y, s), self.cxF)
            if r and (r[1] - r[0]) * s < best[0]: best = ((r[1] - r[0]) * s, Y)
            Y += s
        self.neck = best[1]
        Y = self.neck; self.shoulder = self.neck - 0.08
        while Y > self.armpit:
            r = pick(self.F.runs_at(Y, s), self.cxF)
            if r and (r[1] - r[0]) * s > 0.36: self.shoulder = Y; break
            Y -= s
        print(name, 'crotch %.3f armpit %.3f shoulder %.3f neck %.3f' % (self.crotch, self.armpit, self.shoulder, self.neck))

    def make_face_window(self):
        """4x upscaled front-view head window with the face close-up affinely registered (eyes+mouth) into the face oval."""
        F = self.F; ox = F.W // 2 - 45
        win = Image.fromarray((F.rgb[0:90, ox:ox + 90] * 255).astype(np.uint8)).resize((90 * HI, 90 * HI), Image.BICUBIC)
        win = np.asarray(win).astype(np.float32) / 255
        face = np.asarray(Image.open(f'{CROPS}/{self.name}_face.png').convert('RGB')).astype(np.float32) / 255
        (e0, e1, mo, chin) = FRONT_LM[self.name]; c0, c1, _ = FACE_LM[self.name]; cm = CLOSE_MOUTH[self.name]
        src = np.array([e0, e1, mo], float); dst = np.array([c0, c1, cm], float)     # front-window -> close-up
        Mx = np.linalg.solve(np.c_[src, np.ones(3)], dst)                          # 3x2 affine
        yy, xx = np.mgrid[0:90 * HI, 0:90 * HI].astype(np.float32) / HI
        pts = np.stack([xx, yy, np.ones_like(xx)], -1) @ Mx
        fx = np.clip(pts[..., 0], 0, face.shape[1] - 1.001); fy = np.clip(pts[..., 1], 0, face.shape[0] - 1.001)
        x0 = fx.astype(int); y0 = fy.astype(int); ax = (fx - x0)[..., None]; ay = (fy - y0)[..., None]
        warped = (face[y0, x0] * (1 - ax) * (1 - ay) + face[y0, x0 + 1] * ax * (1 - ay) + face[y0 + 1, x0] * (1 - ax) * ay + face[y0 + 1, x0 + 1] * ax * ay)
        cx = (e0[0] + e1[0]) / 2; cy = (e0[1] + chin) / 2 - 1
        rx = (e1[0] - e0[0]) * 0.86; ry = (chin - e0[1]) * 0.5 + 9
        d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
        w = np.clip((1.0 - d) / 0.25, 0, 1)[..., None]
        # match colour statistics to the front view inside the oval
        inside = d < 0.8
        warped = (warped - warped[inside].mean(0)) * (win[inside].std(0) / (warped[inside].std(0) + 1e-6)) * 0.9 + win[inside].mean(0)
        self.face_win = np.clip(win * (1 - w * 0.35) + warped * w * 0.35, 0, 1); self.face_ox = ox
        Image.fromarray((self.face_win * 255).astype(np.uint8)).save(f'{CROPS}/{self.name}_facewin.png')

    # world <-> image
    def fX(self, X): return self.cxF + X / self.s
    def bX(self, X): return self.cxB - X / self.sB
    def sZ(self, Z): return self.czS + Z / self.sS

    def extents_front(self, Y, target_col, V=None, sc=None):
        V = V or self.F; sc = sc or self.s
        r = pick(V.runs_at(Y, sc), target_col)
        return r

    def side_ext(self, Y, target):
        return pick(self.S.runs_at(Y, self.sS), target)

    # --------------------------------------------------------------- skeleton
    def skeleton(self, arms):
        sh = H_MODEL / 1.83
        J = {}
        hipY = self.crotch + 0.075
        J['hips'] = (0, hipY, 0); J['spine'] = (0, hipY + 0.11, 0); J['chest'] = (0, (hipY + 0.11 + self.shoulder) / 2, 0)
        J['neck'] = (0, self.neck - 0.04, -0.01); J['head'] = (0, self.neck + 0.035, 0.0)
        for side, sx in (('L', 1), ('R', -1)):
            a = arms[side]
            def at(Yq):
                i = int(np.argmin([abs(r[0] - Yq) for r in a])); return a[i]
            shY = self.shoulder - 0.045
            top = at(shY)
            J['upperarm_' + side] = (top[1] - sx * 0.01, shY, -0.015)
            e = at(shY - 0.28); J['forearm_' + side] = (e[1], shY - 0.28, -0.03)
            w = at(shY - 0.53); J['hand_' + side] = (w[1], shY - 0.53, -0.005)
        for side, sx in (('L', 1), ('R', -1)):
            lx = self.legs[side]
            def lat(Yq):
                i = int(np.argmin([abs(r[0] - Yq) for r in lx])); return lx[i][1]
            J['thigh_' + side] = (lat(self.crotch - 0.05), self.crotch + 0.045, 0)
            J['shin_' + side] = (lat(0.50 * sh), 0.50 * sh, 0.012)
            J['foot_' + side] = (lat(0.11), 0.085, -0.03)
        self.J = {k: np.array(v, float) for k, v in J.items()}

    def wts_torso(self, Y):
        J = self.J
        if Y < J['hips'][1] + 0.03: return BI['hips']
        if Y < J['spine'][1] + 0.04: return (BI['spine'], BI['hips'], 0.5)
        if Y < J['chest'][1] - 0.04: return (BI['spine'], BI['chest'], 0.6)
        if Y < J['neck'][1] - 0.02: return BI['chest']
        return (BI['neck'], BI['chest'], 0.6)

    def wts_leg(self, Y, side):
        J = self.J; t, s_, f = BI['thigh_' + side], BI['shin_' + side], BI['foot_' + side]
        if Y > J['thigh_' + side][1] - 0.06: return (t, BI['hips'], 0.6)
        if Y > J['shin_' + side][1] + 0.05: return t
        if Y > J['shin_' + side][1] - 0.05: return (s_, t, 0.5)
        if Y > 0.13: return s_
        if Y > 0.07: return (f, s_, 0.5)
        return f

    def wts_arm(self, Y, side):
        J = self.J; u, f, h = BI['upperarm_' + side], BI['forearm_' + side], BI['hand_' + side]
        if Y > J['upperarm_' + side][1] - 0.05: return (u, BI['chest'], 0.6)
        if Y > J['forearm_' + side][1] + 0.04: return u
        if Y > J['forearm_' + side][1] - 0.04: return (f, u, 0.5)
        if Y > J['hand_' + side][1] + 0.02: return f
        return (h, f, 0.7)

    # --------------------------------------------------------------- geometry from masks
    def build(self):
        s = self.s; F = self.F
        # legs (tracked from knee up and down)
        self.legs = {}
        for side, sx in (('L', 1), ('R', -1)):
            rs = F.runs_at(0.42, s); rs = sorted(rs, key=lambda r: r[1] - r[0], reverse=True)[:2]; rs.sort()
            start = rs[1] if sx > 0 else rs[0]
            rowsd = []
            for direction in (1, -1):
                c = (start[0] + start[1]) / 2; Y = 0.42
                while (Y < self.crotch - 0.005) if direction > 0 else (Y > 0.0):
                    r = pick([q for q in F.runs_at(Y, s) if (q[0] + q[1]) / 2 * 1 > 0], c)
                    if r is None: break
                    # don't let a run swallow both legs or a hand: clamp to the leg's side of the centre
                    a, b = r
                    if sx > 0: a = max(a, self.cxF + 1)
                    else: b = min(b, self.cxF - 1)
                    w = (b - a) * s
                    if rowsd and w > rowsd[-1][3] * 1.25 + 0.01:      # sudden widening (hand/holster): clamp
                        a, b = (c - rowsd[-1][3] / 2 / s, c + rowsd[-1][3] / 2 / s)
                    X0, X1 = (a - self.cxF) * s, (b - self.cxF) * s
                    rowsd.append((Y, (X0 + X1) / 2, (X1 - X0) / 2, (b - a) * s))
                    c = (a + b) / 2; Y += direction * 0.012
            rowsd.sort(key=lambda q: q[0])
            Yv = np.array([q[0] for q in rowsd]); Cv = np.array([q[1] for q in rowsd]); Wv = np.array([q[2] for q in rowsd])
            ref = np.median(Wv[(Yv > 0.25) & (Yv < 0.6)])
            # thigh may be wider than the shin, but hands/holsters must not inflate it
            cap = np.where(Yv > 0.6, ref * (1.0 + 0.3 * np.clip((Yv - 0.6) / max(0.05, self.crotch - 0.6), 0, 1)), ref * 1.2)
            cap = np.where(Yv < 0.16, ref * 1.6, cap)
            Wc = np.minimum(Wv, cap)
            # centre: robust smooth fit above the ankles
            sel = Yv > 0.16
            cf = np.polyfit(Yv[sel], Cv[sel], 2)
            Cc = np.where(sel, np.polyval(cf, Yv), Cv)
            # the inner edge is reliable (crotch gap), keep it: shift centre outward when the width was capped
            inner = Cv - sx * Wv
            Cc = np.where(Wv > cap, inner + sx * Wc, Cc)
            self.legs[side] = [(y, c, w) for y, c, w in zip(Yv, Cc, Wc)]
        # arms: outer silhouette edge from the shoulder down to the fingertips; width from rows where the arm is a separate run
        arms = {}; self.arm_outer = {}
        def leg_outer(Y, side, sx):
            L = self.legs[side]; i = int(np.argmin([abs(q[0] - Y) for q in L])); return abs(L[i][1] + sx * L[i][2])
        for side, sx in (('L', 1), ('R', -1)):
            rows = []; Y = self.shoulder - 0.01
            while Y > 0.5:
                rs = F.runs_at(Y, s)
                if not rs: break
                edge = max(r[1] for r in rs) if sx > 0 else min(r[0] for r in rs)
                outer = (edge - self.cxF) * s
                if Y < self.crotch + 0.12 and abs(outer) < leg_outer(Y, side, sx) + 0.012: break
                orun = [r for r in rs if (r[1] == edge if sx > 0 else r[0] == edge)][0]
                sep = not (orun[0] <= self.cxF <= orun[1])
                wsep = (orun[1] - orun[0]) * s / 2 if sep else None
                rows.append((Y, outer, wsep)); Y -= 0.012
            seps = [w for (y, o, w) in rows if w is not None and y > rows[-1][0] + 0.2 and w < 0.08]
            ah = float(np.median(seps)) if len(seps) >= 4 else 0.055
            ah = min(max(ah, 0.058), 0.07)
            out = []
            for (y, o, w) in rows:
                hw = min(w, ah * 1.1) if (w is not None) else ah
                if y < rows[-1][0] + 0.12: hw = min(hw, 0.05)        # hand
                out.append((y, o - sx * hw, hw))
            Yv = np.array([q[0] for q in out]); Cv = np.array([q[1] for q in out]); Wv = np.array([q[2] for q in out])
            cf = np.polyfit(Yv, Cv, 2)
            Wm = np.array([np.median(Wv[max(0, i - 2):i + 3]) for i in range(len(Wv))])
            ytop = self.shoulder - 0.09; ctop = float(np.polyval(cf, ytop))
            arms[side] = [(y, (float(np.polyval(cf, y)) if y < ytop else ctop), w) for y, w in zip(Yv, Wm)]
            self.arm_outer[side] = {round(y, 4): o for (y, o, w) in rows}
            self.arm_half = getattr(self, 'arm_half', {}); self.arm_half[side] = ah
        self.arms = arms
        self.skeleton(arms)

    # ---------------------------------------------------------------- mesh
    def make_mesh(self):
        m = Mesh(); m.tex_size = (512, 512)
        self.parts = []   # (mat, P grid, rect, texsize)
        s = self.s
        def add(mat, rings, rect, bones, tex=512):
            P = np.array(rings, float)
            R, C = P.shape[:2]
            u0, v0, u1, v1 = rect
            U = np.zeros((R, C, 2))
            for r in range(R):
                for c in range(C):
                    U[r, c] = ((u0 + (u1 - u0) * c / (C - 1)) / tex, (v0 + (v1 - v0) * r / (R - 1)) / tex)
            m.grid(mat, P, U, smooth=True, close_u=True, bones_rows=bones)
            self.parts.append((mat, P, rect, tex))
        # ---- torso
        Ys = list(np.arange(self.crotch - 0.09, self.shoulder + 0.001, 0.028)) + [self.shoulder + 0.025, (self.shoulder + self.neck) / 2 - 0.01, self.neck - 0.035]
        prof = []
        maxw = 0
        for Y in Ys:
            r = self.extents_front(Y, self.cxF)
            X0, X1 = (r[0] - self.cxF) * s, (r[1] - self.cxF) * s
            if Y < self.armpit - 0.02:
                maxw = max(maxw, 0)
            z = self.side_ext(Y, self.czS)
            Z0, Z1 = (z[0] - self.czS) * self.sS, (z[1] - self.czS) * self.sS
            prof.append([(X0 + X1) / 2, (X1 - X0) / 2, (Z0 + Z1) / 2, (Z1 - Z0) / 2])
        prof = np.array(prof)
        # clamp torso half-width below the armpit to the armpit width (hands/holster merging)
        ia = int(np.argmin(np.abs(np.array(Ys) - (self.armpit - 0.03))))
        ah = (self.arm_half['L'] + self.arm_half['R']) / 2
        armL = self.arms['L']; armR = self.arms['R']
        def arm_at(A, Y):
            if not A or Y > A[0][0] + 0.02 or Y < A[-1][0]: return None
            i = int(np.argmin([abs(q[0] - Y) for q in A])); return A[i]
        for i in range(len(Ys)):
            Y = Ys[i]
            if Y > self.shoulder: continue
            aL, aR = arm_at(armL, Y), arm_at(armR, Y)
            if aL is None or aR is None: continue
            # torso may not reach past the arms' inner edges (+ a little overlap)
            lim = (min(aL[1] - aL[2], -(aR[1] + aR[2]))) + 0.045
            prof[i, 1] = min(prof[i, 1], max(lim, 0.12))
        # arms overlap the torso in the side view: limit depth
        prof[:, 3] = np.minimum(prof[:, 3], 0.16)
        prof[:, 0] = 0
        def louter(side, sx, Y):
            L = self.legs[side]; i = int(np.argmin([abs(q[0] - Y) for q in L])); return abs(L[i][1] + sx * L[i][2])
        lo = max(louter('L', 1, self.crotch), louter('R', -1, self.crotch))
        for i, Y in enumerate(Ys):   # hips must cover the thigh tops
            if Y < self.crotch + 0.12: prof[i, 1] = max(prof[i, 1], lo + 0.008)
        for i, Y in enumerate(Ys):   # collar / neck rings above the shoulder line
            if Y > self.shoulder + 0.01:
                t = min(1, (Y - self.shoulder) / max(0.01, self.neck - self.shoulder))
                prof[i, 1] = min(prof[i, 1], 0.115 - 0.045 * t); prof[i, 3] = min(prof[i, 3], 0.10 - 0.03 * t)
        prof = smooth(prof, 1)
        rings = [ring(p[0], Y, p[2], p[1], p[3], p[3], 22, 2.7 if Y < self.armpit else 2.3) for Y, p in zip(Ys, prof)]
        rings.insert(0, ring(0, Ys[0] - 0.01, prof[0, 2], prof[0, 1] * 0.3, prof[0, 3] * 0.3, prof[0, 3] * 0.3, 22))
        Yall = [Ys[0] - 0.01] + Ys
        add('body', rings, (0, 0, 256, 208), [self.wts_torso(Y) for Y in Yall])
        self.torso_prof = (Ys, prof)
        # ---- head (front width, side depth)
        Yh = list(np.arange(self.neck - 0.06, H_MODEL - 0.008, 0.0125))
        hp = []
        zc_prev = None
        for Y in Yh:
            r = self.extents_front(Y, self.cxF)
            X0, X1 = (r[0] - self.cxF) * s, (r[1] - self.cxF) * s
            z = self.side_ext(Y, self.czS if zc_prev is None else self.sZ(zc_prev))
            Z0, Z1 = (z[0] - self.czS) * self.sS, (z[1] - self.czS) * self.sS
            hp.append([(X0 + X1) / 2, (X1 - X0) / 2, (Z0 + Z1) / 2, (Z1 - Z0) / 2]); zc_prev = (Z0 + Z1) / 2
        hp = np.array(hp)
        hp[:, 0] = 0
        # neck rows: the collar is in the silhouette - make the neck itself slimmer, the collar is the torso top
        for i, Y in enumerate(Yh):
            if Y < self.neck + 0.05: hp[i, 1] = min(hp[i, 1], 0.06); hp[i, 3] = min(hp[i, 3], 0.065)
        hp = smooth(hp, 1)
        self.head_prof = (Yh, hp)
        rings = [ring(p[0], Y, p[2], p[1], p[3], p[3], 26, 2.2) for Y, p in zip(Yh, hp)]
        rings.append(ring(0, H_MODEL, hp[-1, 2], 0.005, 0.005, 0.005, 26))
        rings = rings[::-1]   # top -> bottom (v grows down)
        Yr = [H_MODEL] + Yh[::-1]
        add('head', rings, (0, 0, 256, 256), [BI['head'] if Y > self.neck + 0.03 else (BI['neck'], BI['head'], 0.5) for Y in Yr], tex=256)
        # ---- legs
        rects = {'L': (128, 208, 256, 464), 'R': (0, 208, 128, 464)}
        for side in ('L', 'R'):
            L = self.legs[side]
            Yl = list(np.arange(0.012, self.crotch + 0.02, 0.04))
            pr = []
            for Y in Yl:
                i = int(np.argmin([abs(q[0] - Y) for q in L])); _, cx, rx = L[i]
                z = self.side_ext(Y, self.czS)
                Z0, Z1 = (z[0] - self.czS) * self.sS, (z[1] - self.czS) * self.sS
                if Y > 0.14:   # both legs overlap in the side view; above the feet use a leg-sized depth around the leg centre
                    zc = (Z0 + Z1) / 2; rz = min((Z1 - Z0) / 2, rx * 1.15 + 0.01)
                else:
                    zc = (Z0 + Z1) / 2; rz = (Z1 - Z0) / 2
                pr.append([cx, rx, zc, rz])
            pr = np.array(pr); pr = smooth(pr, 1)
            rings = [ring(p[0], Y, p[2], p[1], p[3], p[3], 14, 2.3 if Y > 0.14 else 3.0) for Y, p in zip(Yl, pr)]
            rings.insert(0, ring(pr[0, 0], 0.0, pr[0, 2], pr[0, 1] * 0.6, pr[0, 3] * 0.8, pr[0, 3] * 0.8, 14, 3.0))
            Yr = [0.0] + Yl
            rings = rings[::-1]; Yr = Yr[::-1]
            add('body', rings, rects[side], [self.wts_leg(Y, side) for Y in Yr])
        # ---- arms (from shoulder top to fingertips)
        rects = {'L': (352, 0, 432, 232), 'R': (432, 0, 512, 232)}
        for side, sx in (('L', 1), ('R', -1)):
            A = self.arms[side]
            Ytop = self.shoulder
            Ya = list(np.arange(A[-1][0], Ytop - 0.02, 0.035)) + [Ytop - 0.02, Ytop]
            pr = []
            for Y in Ya:
                i = int(np.argmin([abs(q[0] - Y) for q in A])); _, cx, rx = A[i]
                if Y > Ytop - 0.05: rx *= 0.75 if Y >= Ytop else 0.92; cx -= sx * (0.02 if Y >= Ytop else 0.006)
                pr.append([cx, rx, -0.02, rx * 1.05])
            pr = np.array(pr); pr = smooth(pr, 1)
            rings = [ring(p[0], Y, p[2], p[1], p[3], p[3], 10, 2.1) for Y, p in zip(Ya, pr)]
            rings.insert(0, ring(pr[0, 0], Ya[0] - 0.02, pr[0, 2], pr[0, 1] * 0.4, pr[0, 3] * 0.4, pr[0, 3] * 0.4, 10))
            Yr = [Ya[0] - 0.02] + Ya
            rings = rings[::-1]; Yr = Yr[::-1]
            add('body', rings, rects[side], [self.wts_arm(Y, side) for Y in Yr])
        self.m = m
        return m

    # ---------------------------------------------------------------- texture bake
    def bake(self):
        body = np.zeros((512, 512, 3), np.float32); bw = np.zeros((512, 512), np.float32)
        head = np.zeros((256, 256, 3), np.float32); hw = np.zeros((256, 256), np.float32)
        face = np.asarray(Image.open(f'{CROPS}/{self.name}_face.png').convert('RGB')).astype(np.float32) / 255
        lm = FACE_LM[self.name]
        for mat, P, rect, tex in self.parts:
            R, C = P.shape[:2]
            # normals on the grid (central differences)
            dU = np.roll(P, -1, 1) - np.roll(P, 1, 1); dU[:, 0] = P[:, 1] - P[:, -2]; dU[:, -1] = dU[:, 0]
            dV = np.zeros_like(P); dV[1:-1] = P[2:] - P[:-2]; dV[0] = P[1] - P[0]; dV[-1] = P[-1] - P[-2]
            N = np.cross(dU, dV)
            cen = P.mean(1, keepdims=True)
            sgn = np.sign((N * (P - cen)).sum(2, keepdims=True)); sgn[sgn == 0] = 1; N *= sgn
            N /= np.linalg.norm(N, axis=2, keepdims=True) + 1e-9
            u0, v0, u1, v1 = rect
            uu, vv = np.meshgrid(np.arange(u0, u1) + 0.5, np.arange(v0, v1) + 0.5)
            cf = (uu - u0) / (u1 - u0) * (C - 1); rf = (vv - v0) / (v1 - v0) * (R - 1)
            c0 = np.clip(np.floor(cf).astype(int), 0, C - 2); r0 = np.clip(np.floor(rf).astype(int), 0, R - 2)
            fc = (cf - c0)[..., None]; fr = (rf - r0)[..., None]
            def bil(G):
                return (G[r0, c0] * (1 - fc) * (1 - fr) + G[r0, c0 + 1] * fc * (1 - fr) + G[r0 + 1, c0] * (1 - fc) * fr + G[r0 + 1, c0 + 1] * fc * fr)
            X = bil(P); n = bil(N); n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-9
            col = np.zeros(X.shape[:2] + (3,), np.float32); wsum = np.zeros(X.shape[:2], np.float32) + 1e-6
            def acc(rgb, ok, w):
                nonlocal col, wsum
                w = w * ok
                col += rgb * w[..., None]; wsum += w
            # front
            fcx = self.fX(X[..., 0]); fry = self.F.sole - X[..., 1] / self.s
            rgb, ok = self.F.sample(fcx, fry)
            if mat == 'head':
                wx = (fcx - self.face_ox) * HI; wy = fry * HI
                inw = (wx >= 0) & (wx < 90 * HI - 1) & (wy >= 0) & (wy < 90 * HI - 1)
                hi = self.face_win[np.clip(wy.astype(int), 0, 90 * HI - 1), np.clip(wx.astype(int), 0, 90 * HI - 1)]
                rgb = np.where(inw[..., None], hi, rgb)
            acc(rgb, ok, np.clip(n[..., 2], 0, 1) ** 3)
            rgb, ok = self.B.sample(self.bX(X[..., 0]), self.B.sole - X[..., 1] / self.sB); acc(rgb, ok, np.clip(-n[..., 2], 0, 1) ** 3)
            # side view shows the character's right side (-X); reuse it mirrored for the left side, lower weight
            rgb, ok = self.S.sample(self.sZ(X[..., 2]), self.S.sole - X[..., 1] / self.sS)
            acc(rgb, ok, np.clip(-n[..., 0], 0, 1) ** 3 * 1.0 + np.clip(n[..., 0], 0, 1) ** 3 * 0.55)
            if mat == 'head':
                # close-up: camera yawed toward the character's left by theta, rolled; calibrated on the eyes/ear
                (ex0, ey0), (ex1, ey1), (erx, ery) = lm
                Yh, hp = self.head_prof
                eyeY = H_MODEL - 0.135
                i = int(np.argmin(np.abs(np.array(Yh) - eyeY))); zf = hp[i, 2] + hp[i, 3]; zc = hp[i, 2]
                Pe = np.array([0, eyeY, zf - 0.012]); Pear = np.array([hp[i, 1] * 0.95, eyeY - 0.012, zc - 0.01])
                roll = math.atan2(ey1 - ey0, ex1 - ex0)
                de = math.hypot(ex1 - ex0, ey1 - ey0)
                emx, emy = (ex0 + ex1) / 2, (ey0 + ey1) / 2
                # solve theta from ear/eye ratio: (dx c + dz s)/(0.064 c) = earDist/eyeDist
                ear_d = ((erx - emx) * math.cos(roll) + (ery - emy) * math.sin(roll))
                ratio = ear_d / de; dx = Pear[0] - Pe[0]; dz = -(Pear[2] - Pe[2])
                th = math.atan2(ratio * 0.064 - dx, dz); th = min(max(th, 0.2), 0.9)
                k = de / (0.064 * math.cos(th))
                rvec = np.array([math.cos(th), 0, -math.sin(th)]); dvec = np.array([math.sin(th), 0, math.cos(th)])
                q = X - Pe
                hx = (q @ rvec) * k; hy = -q[..., 1] * k
                cr, sr = math.cos(roll), math.sin(roll)
                fcol = emx + hx * cr - hy * sr; frow = emy + hx * sr + hy * cr
                fi = np.clip(np.round(fcol).astype(int), 0, face.shape[1] - 1); fj = np.clip(np.round(frow).astype(int), 0, face.shape[0] - 1)
                okf = (fcol > 2) & (fcol < face.shape[1] - 3) & (frow > 2) & (frow < face.shape[0] - 3)
                okf &= X[..., 1] > (H_MODEL - 0.265)     # only above the chin/collar
                wf = np.clip(n @ dvec, 0, 1) ** 2 * 0.0
                acc(face[fj, fi] * 0.92, okf, wf)
                self.face_cal = dict(theta_deg=math.degrees(th), k=k, roll_deg=math.degrees(roll))
            out = col / wsum[..., None]
            if mat == 'head': head[v0:v1, u0:u1] = out; hw[v0:v1, u0:u1] = 1
            else: body[v0:v1, u0:u1] = out; bw[v0:v1, u0:u1] = 1
        # dilate gaps, posterize lightly
        def finish(img, w):
            m = w > 0
            img = fill_bg(img, m, 8)
            img = np.round(img * 40) / 40
            return np.clip(img, 0, 1)
        body = finish(body, bw); head = finish(head, hw)
        # solid swatches for small gear meshes (headset/mic): 448..512 x 448..512
        body[448:480, 448:480] = (0.07, 0.07, 0.075); body[480:512, 448:480] = (0.16, 0.16, 0.15); body[448:480, 480:512] = (0.17, 0.15, 0.13)
        self.body_img = Image.fromarray((body * 255).astype(np.uint8)); self.head_img = Image.fromarray((head * 255).astype(np.uint8))

    def gear(self):
        if not SPEC[self.name]['headset']: return
        m = self.m; Yh, hp = self.head_prof; hb = BI['head']
        eyeY = H_MODEL - 0.135
        i = int(np.argmin(np.abs(np.array(Yh) - eyeY))); hx = hp[i, 1]; zc = hp[i, 2]; zf = hp[i, 2] + hp[i, 3]
        ear = np.array((hx + 0.004, eyeY - 0.02, zc - 0.005))
        m.box('gear', ear + (0.004, 0, 0), (0.014, 0.032, 0.024), uv=(452, 452, 476, 476), bones=hb, bevel=0.005)
        p1 = ear + (0.012, -0.03, 0.03); p2 = np.array((0.035, eyeY - 0.085, zf - 0.005))
        m.cyl('gear', ear + (0.012, -0.012, 0.01), p1, .004, seg=5, uv=(452, 452, 476, 476), bones=hb)
        m.cyl('gear', p1, p2, .004, seg=5, uv=(452, 452, 476, 476), bones=hb)
        m.cyl('gear', p2, p2 + (-0.018, 0, 0.004), .008, seg=6, uv=(452, 484, 476, 508), bones=hb)

    def brim(self):
        if self.name != 'ka_guard': return
        m = self.m; Yh, hp = self.head_prof; hb = BI['head']
        Yb = H_MODEL - 0.075
        i = int(np.argmin(np.abs(np.array(Yh) - Yb))); zf = hp[i, 2] + hp[i, 3]; rx = hp[i, 1]
        poly = [(-rx * 0.95, 0), (rx * 0.95, 0), (rx * 0.8, 0.055), (rx * 0.35, 0.078), (-rx * 0.35, 0.078), (-rx * 0.8, 0.055)]
        m.extrude('gear', poly, 0.008, origin=(0, Yb, zf - 0.03), R=rotm(80, 0, 0), uv=(484, 452, 508, 476), bones=hb)

    def save(self):
        os.makedirs(OUT, exist_ok=True)
        hid = 'v3_' + self.name
        self.body_img.save(f'{OUT}/{hid}_body.png'); self.head_img.save(f'{OUT}/{hid}_face.png')
        g = GLB()
        mats = {'body': g.material(hid + '_body', tex=(hid + '_body', self.body_img), rough=0.85),
                'gear': g.material(hid + '_gear', tex=(hid + '_body', self.body_img), rough=0.6),
                'head': g.material(hid + '_head', tex=(hid + '_face', self.head_img), rough=0.75)}
        mi = g.mesh(hid, self.m, mats, skinned=True)
        root = g.node(hid); jn = {}
        for n in NAMES:
            par = PARENT[n]
            rel = self.J[n] - (self.J[par] if par else 0)
            jn[n] = g.node(n, parent=jn[par] if par else root, t=rel)
        ibm = []
        for n in NAMES:
            Mx = np.eye(4); Mx[:3, 3] = -self.J[n]; ibm.append(Mx.T.flatten())
        sk = g.skin([jn[n] for n in NAMES], ibm, root=jn['hips'])
        g.node(hid + '_mesh', parent=root, mesh=mi, skin=sk)
        g.save(f'{OUT}/{hid}.glb')
        tris = {k: len(p['idx']) // 3 for k, p in self.m.prims.items()}
        return hid, self.m.tri_count(), tris

if __name__ == '__main__':
    meta_p = f'{OUT}/characters.json'
    meta = json.load(open(meta_p)) if os.path.exists(meta_p) else {}
    for n in sys.argv[1:] or list(SPEC):
        h = Hero(n); h.build(); h.make_mesh(); h.bake(); h.gear(); h.brim()
        hid, nt, tris = h.save()
        meta[hid] = dict(name=SPEC[n]['title'], tris=nt, tris_by_material=tris, weapon=SPEC[n]['weapon'], target_tris=SPEC[n]['target'],
                         textures='512 body + 256 head (projected from sheet)', face_cal=getattr(h, 'face_cal', None))
        print(hid, nt, tris, h.face_cal)
    json.dump(meta, open(meta_p, 'w'), indent=1)
