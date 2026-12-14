"""Reference vs ours compare board for the three AF-4 guns -> weapons_ref_compare.png"""
import sys
from PIL import Image, ImageChops, ImageDraw
import numpy as np
shots, ref, out = sys.argv[1], sys.argv[2], sys.argv[3]
def crop(im, pad=24):
    a = np.asarray(im.convert('RGB')).astype(int); bg = a[2, 2]
    m = np.abs(a - bg).sum(2) > 30
    ys, xs = np.where(m)
    if len(xs) == 0: return im
    return im.crop((max(0, xs.min() - pad), max(0, ys.min() - pad), min(im.width, xs.max() + pad), min(im.height, ys.max() + pad)))
def fit(im, w, h):
    s = min(w / im.width, h / im.height); im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.NEAREST if s > 1 else Image.LANCZOS)
    c = Image.new('RGB', (w, h), (58, 58, 62)); c.paste(im, ((w - im.width) // 2, (h - im.height) // 2)); return c
rows = [('fal', 'fn_fal', 'FN FAL'), ('mp5', 'mp5', 'MP5'), ('glock17', 'glock17', 'GLOCK 17')]
W, H = 600, 330
board = Image.new('RGB', (W * 3 + 40, H * 3 + 70), (30, 30, 34)); d = ImageDraw.Draw(board)
for c, t in enumerate(['REFERENCE (user)', 'OURS - side (ortho)', 'OURS - in Reid\'s hands (HD 630)']):
    d.text((10 + c * (W + 10) + 10, 12), t, fill=(200, 220, 200))
for r, (rn, gn, label) in enumerate(rows):
    y = 40 + r * (H + 10)
    imgs = [Image.open(f'{ref}/gun_ref_{rn}.jpg').convert('RGB'), crop(Image.open(f'{shots}/wpn_{gn}_side.png')), Image.open(f'{shots}/wpn_{gn}_reid_' + ('pistol' if gn == 'glock17' else 'rifle') + '_aim_close.png')]
    for c, im in enumerate(imgs):
        board.paste(fit(im, W, H), (10 + c * (W + 10), y))
    d.text((16, y + 6), label, fill=(255, 255, 255))
board.save(out); print(out, board.size)
