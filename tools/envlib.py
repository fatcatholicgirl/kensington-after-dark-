"""Helpers for sheet-projected environment assets: homography crops, bg removal, atlas packing, baked shading, GLB output."""
import os, json, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from meshlib import Mesh, GLB, rotm

class Sheet:
    def __init__(self, path):
        self.im = Image.open(path).convert('RGB')
        self.a = np.asarray(self.im).astype(np.float32) / 255
    def warp(self, quad, w, h, ss=2):
        """quad: TL,TR,BR,BL sheet px -> w x h image (perspective rectified)."""
        W, H = w * ss, h * ss
        src = [(0, 0), (W, 0), (W, H), (0, H)]
        A = []; b = []
        for (x, y), (X, Y) in zip(src, quad):
            A.append([x, y, 1, 0, 0, 0, -X * x, -X * y]); b.append(X)
            A.append([0, 0, 0, x, y, 1, -Y * x, -Y * y]); b.append(Y)
        hc = np.linalg.solve(np.array(A, float), np.array(b, float)); Hm = np.append(hc, 1).reshape(3, 3)
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32) + 0.5
        P = np.stack([xx, yy, np.ones_like(xx)], -1) @ Hm.T
        X = P[..., 0] / P[..., 2]; Y = P[..., 1] / P[..., 2]
        out = bilinear(self.a, X, Y)
        return Image.fromarray((out * 255).astype(np.uint8)).resize((w, h), Image.BOX)
    def rect(self, box, w=None, h=None):
        im = self.im.crop(box)
        if w: im = im.resize((w, h), Image.BOX)
        return im
    def cutout(self, box, w=None, h=None, thr=0.13):
        """Crop with the dark sheet background removed (RGBA)."""
        im = self.im.crop(box); a = np.asarray(im).astype(np.float32) / 255
        border = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])
        bg = np.median(border, 0)
        d = np.abs(a - bg).sum(2)
        bglike = d < thr
        m = Image.fromarray((bglike * 255).astype(np.uint8), 'L').copy()
        H, Wd = bglike.shape
        for x in range(0, Wd, 3):
            for y in (0, H - 1):
                if m.getpixel((x, y)) == 255: ImageDraw.floodfill(m, (x, y), 128, thresh=0)
        for y in range(0, H, 3):
            for x in (0, Wd - 1):
                if m.getpixel((x, y)) == 255: ImageDraw.floodfill(m, (x, y), 128, thresh=0)
        alpha = (np.asarray(m) != 128)
        rgba = np.dstack([np.asarray(im), alpha * 255]).astype(np.uint8)
        out = Image.fromarray(rgba, 'RGBA')
        out = bleed(out)
        if w: out = out.resize((w, h), Image.NEAREST)
        return out

def bilinear(a, X, Y):
    H, W = a.shape[:2]
    X = np.clip(X - 0.5, 0, W - 1.001); Y = np.clip(Y - 0.5, 0, H - 1.001)
    x0 = X.astype(int); y0 = Y.astype(int); fx = (X - x0)[..., None]; fy = (Y - y0)[..., None]
    return a[y0, x0] * (1 - fx) * (1 - fy) + a[y0, x0 + 1] * fx * (1 - fy) + a[y0 + 1, x0] * (1 - fx) * fy + a[y0 + 1, x0 + 1] * fx * fy

def bleed(im, it=6):
    """Spread colour into transparent pixels (avoid dark fringes with mipmaps/nearest)."""
    a = np.asarray(im).astype(np.float32); rgb = a[..., :3]; m = (a[..., 3] > 127).astype(np.float32)
    acc = rgb * m[..., None]; mm = m.copy()
    for _ in range(it):
        s = np.zeros_like(acc); w = np.zeros_like(mm)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            s += np.roll(np.roll(acc, dy, 0), dx, 1); w += np.roll(np.roll(mm, dy, 0), dx, 1)
        new = (mm == 0) & (w > 0)
        acc[new] = s[new] / w[new][:, None]; mm[new] = 1
    out = np.dstack([acc, a[..., 3]]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(out, 'RGBA')

def shade(im, bottom=0.72, top=1.0, side=0.0):
    """Baked-look vertical gradient (AO toward the ground) + optional edge darkening."""
    a = np.asarray(im.convert('RGBA')).astype(np.float32)
    h, w = a.shape[:2]
    g = np.linspace(top, bottom, h)[:, None]
    g = np.where(np.linspace(0, 1, h)[:, None] > 0.82, g * (1 - 0.25 * (np.linspace(0, 1, h)[:, None] - 0.82) / 0.18), g)
    if side:
        xs = np.abs(np.linspace(-1, 1, w))[None, :]
        g = g * (1 - side * np.clip((xs - 0.8) / 0.2, 0, 1))
    a[..., :3] *= g[..., None]
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), 'RGBA')

def solid(col, n=16):
    return Image.new('RGBA', (n, n), tuple(int(c * 255) for c in col) + (255,))

def flip(im): return im.transpose(Image.FLIP_LEFT_RIGHT)

class Atlas:
    """Shelf packer: items go on the first shelf tall enough with room left, else a new shelf."""
    def __init__(self, size=512):
        self.size = size; self.img = Image.new('RGBA', (size, size), (0, 0, 0, 255))
        self.shelves = []; self.ybot = 0; self.rects = {}
    def add(self, key, im):
        im = im.convert('RGBA'); w, h = im.size
        if w > self.size: im = im.resize((self.size, max(1, h * self.size // w))); w, h = im.size
        best = None
        for sh in self.shelves:
            if sh[1] >= h and sh[2] + w <= self.size and (best is None or sh[1] < best[1]): best = sh
        if best is None:
            if self.ybot + h > self.size: raise ValueError('atlas full at ' + key)
            best = [self.ybot, h, 0]; self.shelves.append(best); self.ybot += h
        x, y = best[2], best[0]; best[2] += w
        self.img.paste(im, (x, y)); r = (x + 0.5, y + 0.5, x + w - 0.5, y + h - 0.5)
        self.rects[key] = r
        return r

def posterize(im, levels=48):
    a = np.asarray(im).astype(np.float32)
    a[..., :3] = np.round(a[..., :3] / 255 * levels) / levels * 255
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), im.mode)

def save_glb(path, name, m, atlas_img, tiles=None, alpha_atlas=False, extra_mats=None):
    g = GLB()
    mats = {'atlas': g.material(name + '_atlas', tex=(name + '_atlas', atlas_img), rough=0.9, alpha='mask' if alpha_atlas else None, double=alpha_atlas)}
    for k, (img, alpha) in (tiles or {}).items():
        mats[k] = g.material(name + '_' + k, tex=(k, img), rough=0.9, alpha='mask' if alpha else None, double=bool(alpha))
    for k, v in (extra_mats or {}).items(): mats[k] = g.material(name + '_' + k, **v)
    used = {k: v for k, v in mats.items() if k in m.prims}
    mi = g.mesh(name, m, used)
    g.node(name, mesh=mi)
    g.save(path)
    return m.tri_count()
