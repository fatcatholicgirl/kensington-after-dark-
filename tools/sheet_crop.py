"""Crop FRONT/SIDE/BACK/FACE/GEAR from a KENSINGTON: AFTER DARK model sheet (1500x1125) and build silhouette masks.
Writes reference/crops/<name>_{front,side,back,face,gear}.png (RGBA, background alpha=0)."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw

VIEW_BAND = (370, 215, 1110, 935)   # x0,y0,x1,y1 holding the three ortho views
FACE = (1113, 122, 1477, 447); GEAR = (1113, 491, 1477, 784)

def bg_mask(a, gap_cols):
    """a: HxWx3 float. gap_cols: columns that are background. Returns bool bg mask via flood fill from borders."""
    H, W, _ = a.shape
    sat0 = a.max(2) - a.min(2); lum0 = a.mean(2)
    cand = (sat0 < 10) & (lum0 > 125)
    bgrow = np.zeros((H, 3), np.float32); last = np.array([150, 148, 147], np.float32)
    for y in range(H):
        px = a[y][cand[y]]
        if len(px) > 20: last = np.median(px, axis=0)
        bgrow[y] = last
    d = a - bgrow[:, None, :]
    lum = np.abs(d.mean(2)); chroma = np.abs(d - d.mean(2, keepdims=True)).sum(2)
    sat = a.max(2) - a.min(2)
    bglike = (lum < 22) & (chroma < 16)
    # soft floor shadows: neutral, mid-grey
    bglike |= (sat < 9) & (a.mean(2) > 92) & (np.arange(H)[:, None] > H * 0.86)
    im = Image.fromarray((bglike * 255).astype(np.uint8), 'L').copy()
    for x in range(0, W, 4):
        for y in (0, H - 1):
            if im.getpixel((x, y)) == 255: ImageDraw.floodfill(im, (x, y), 128, thresh=0)
    for y in range(0, H, 4):
        for x in (0, W - 1):
            if im.getpixel((x, y)) == 255: ImageDraw.floodfill(im, (x, y), 128, thresh=0)
    return np.asarray(im) == 128

def largest_cc(mask):
    im = Image.fromarray((mask * 255).astype(np.uint8), 'L').copy()
    best = None; H, W = mask.shape; lab = np.asarray(im).copy()
    cur = 50; sizes = {}
    ys, xs = np.nonzero(lab == 255)
    for y, x in zip(ys[::97], xs[::97]):
        if lab[y, x] != 255: continue
        cur += 1
        if cur > 254: break
        tmp = Image.fromarray(lab, 'L').copy(); ImageDraw.floodfill(tmp, (int(x), int(y)), cur, thresh=0); lab = np.asarray(tmp).copy()
        sizes[cur] = int((lab == cur).sum())
    if not sizes: return mask
    k = max(sizes, key=sizes.get)
    keep = lab == k
    for kk, s in sizes.items():   # keep big secondary parts (e.g. a detached hand) too
        if kk != k and s > 0.01 * sizes[k]: keep |= lab == kk
    return keep

def crop_sheet(path, name, outdir):
    im = Image.open(path).convert('RGB'); A = np.asarray(im).astype(np.float32)
    x0, y0, x1, y1 = VIEW_BAND
    band = A[y0:y1, x0:x1]
    # find the 3 figures by column occupancy of non-bg pixels
    bg = bg_mask(band, [2, 3, band.shape[1] - 3])
    fg = ~bg
    cols = fg[: int(band.shape[0] * 0.95)].sum(0) > 3
    runs = []; on = False
    for i, c in enumerate(cols):
        if c and not on: on, s = True, i
        if not c and on:
            on = False
            if i - s > 30: runs.append((s, i))
    if on and len(cols) - s > 30: runs.append((s, len(cols)))
    assert len(runs) == 3, runs
    out = {}
    for (s, e), view in zip(runs, ('front', 'side', 'back')):
        m = largest_cc(fg[:, s:e])
        ys = np.nonzero(m.any(1))[0]
        sub = band[ys[0]:ys[-1] + 1, s:e]; mm = m[ys[0]:ys[-1] + 1]
        rgba = np.dstack([sub, mm * 255]).astype(np.uint8)
        Image.fromarray(rgba, 'RGBA').save(os.path.join(outdir, f'{name}_{view}.png'))
        out[view] = (s + x0, ys[0] + y0, e + x0, ys[-1] + y0 + 1)
    im.crop(FACE).save(os.path.join(outdir, f'{name}_face.png'))
    im.crop(GEAR).save(os.path.join(outdir, f'{name}_gear.png'))
    return out

if __name__ == '__main__':
    od = 'reference/crops'; os.makedirs(od, exist_ok=True)
    for n in sys.argv[1:] or ['reid', 'choi', 'miller', 'ka_guard']:
        print(n, crop_sheet(f'reference/sheet_{n}.jpg', n, od))
