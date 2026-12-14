"""Procedural low-res texture painting helpers (numpy/PIL). Images are float32 HxWx3 in 0..1."""
import numpy as np, math
from PIL import Image

def rng(seed): return np.random.default_rng(seed)

def canvas(w, h, col=(0.5, 0.5, 0.5)):
    a = np.zeros((h, w, 3), np.float32); a[:] = col; return a

def hexc(s):
    s = s.lstrip('#'); return tuple(int(s[i:i + 2], 16) / 255 for i in (0, 2, 4))

def to_img(a, alpha=None):
    a = np.clip(a, 0, 1)
    if alpha is not None:
        return Image.fromarray((np.dstack([a, np.clip(alpha, 0, 1)[..., None]]) * 255).astype(np.uint8), 'RGBA')
    return Image.fromarray((a * 255).astype(np.uint8), 'RGB')

def value_noise(w, h, cell, seed, octaves=1):
    r = rng(seed); out = np.zeros((h, w), np.float32); amp = 1.0; tot = 0
    for o in range(octaves):
        c = max(1, cell // (2 ** o))
        gw, gh = w // c + 2, h // c + 2
        g = r.random((gh, gw)).astype(np.float32)
        ys = np.arange(h) / c; xs = np.arange(w) / c
        y0 = ys.astype(int); x0 = xs.astype(int); fy = (ys - y0)[:, None]; fx = (xs - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; cc = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
        out += amp * (a * (1 - fx) * (1 - fy) + b * fx * (1 - fy) + cc * (1 - fx) * fy + d * fx * fy)
        tot += amp; amp *= 0.5
    return out / tot

def region(img, r):
    u0, v0, u1, v1 = r; return img[v0:v1, u0:u1]

def fill(img, r, col): region(img, r)[:] = col

def noise(img, r, amt, seed, cell=1, octaves=1, mono=True):
    reg = region(img, r); h, w = reg.shape[:2]
    if cell <= 1:
        n = rng(seed).random((h, w) if mono else (h, w, 3)).astype(np.float32)
    else:
        n = value_noise(w, h, cell, seed, octaves)
    if n.ndim == 2: n = n[..., None]
    reg += (n - 0.5) * 2 * amt

def mul(img, r, m):
    reg = region(img, r); reg *= (m[..., None] if np.ndim(m) == 2 else m)

def vgrad(img, r, top, bottom):
    reg = region(img, r); h = reg.shape[0]
    g = np.linspace(top, bottom, h, dtype=np.float32)[:, None, None]; reg *= g

def hgrad_center(img, r, center, edge):
    """Darken towards left/right edges (fake wrap-around AO / side shading)."""
    reg = region(img, r); w = reg.shape[1]
    x = np.abs(np.linspace(-1, 1, w, dtype=np.float32))
    reg *= (center + (edge - center) * x ** 2)[None, :, None]

def rect(img, x0, y0, x1, y1, col, a=1.0):
    x0, y0, x1, y1 = map(int, (x0, y0, x1, y1))
    if x1 <= x0 or y1 <= y0: return
    s = img[y0:y1, x0:x1]; s[:] = s * (1 - a) + np.array(col, np.float32) * a

def hline(img, x0, x1, y, col, a=1.0): rect(img, x0, y, x1, y + 1, col, a)
def vline(img, x, y0, y1, col, a=1.0): rect(img, x, y0, x + 1, y1, col, a)

def blobs(img, r, cols, count, size, seed, aspect=1.0):
    """Organic camo blobs."""
    reg = region(img, r); h, w = reg.shape[:2]
    R = rng(seed)
    yy, xx = np.mgrid[0:h, 0:w]
    for i in range(count):
        cx, cy = R.random() * w, R.random() * h
        rad = size * (0.5 + R.random())
        col = np.array(cols[i % len(cols)], np.float32)
        for dx in (-w, 0, w):
            d = ((xx - cx - dx) / (rad * aspect)) ** 2 + ((yy - cy) / rad) ** 2
            wob = value_noise(w, h, max(2, int(rad / 2)), seed + i) * 0.9
            m = d < (0.6 + wob)
            reg[m] = col

def weave(img, r, amt=0.05, period=2):
    reg = region(img, r); h, w = reg.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    reg *= (1 + amt * (((xx // period + yy // period) % 2) * 2 - 1))[..., None]

def molle(img, r, col_dark, spacing=4, band=2):
    """Horizontal PALS webbing rows with stitch gaps."""
    reg = region(img, r); h, w = reg.shape[:2]
    for y in range(1, h, spacing):
        for yy in range(y, min(h, y + band)):
            reg[yy, :] = reg[yy, :] * 0.55 + np.array(col_dark) * 0.45
        for x in range(0, w, 6):
            if y + band < h: reg[y:y + band, x] *= 0.6
        if y + band < h: reg[y + band, :] *= 1.15

def edge_wear(img, r, amt=0.2, seed=0, width=1):
    reg = region(img, r)
    reg[:width] *= 1 + amt; reg[-width:] *= 1 - amt; reg[:, :width] *= 1 + amt * 0.5; reg[:, -width:] *= 1 - amt * 0.5

def save(a, path, alpha=None):
    to_img(a, alpha).save(path)
