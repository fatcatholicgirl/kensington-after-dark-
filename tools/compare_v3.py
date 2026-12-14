"""Side-by-side boards: sheet views (left) vs in-engine front/side/back (right) + 3/4, face, street."""
import sys
from PIL import Image, ImageDraw, ImageFont
f = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 18)
F = ImageFont.truetype('/usr/share/fonts/truetype/sand-box/google/Anton/Anton-Regular.ttf', 40)
def fit(im, h):
    return im.resize((max(1, im.width * h // im.height), h))
def autocrop(im, pad=16):
    import numpy as np
    a = np.asarray(im.convert('RGB')).astype(int)
    bg = a[5, 5]; d = abs(a - bg).sum(2) > 40
    d[:40] = False
    ys, xs = d.nonzero()
    if len(xs) == 0: return im
    return im.crop((max(0, xs.min() - pad), max(0, ys.min() - pad), min(im.width, xs.max() + pad), min(im.height, ys.max() + pad)))
for n in sys.argv[1:]:
    sheet = Image.open(f'reference/sheet_{n}.jpg').convert('RGB')
    W, H = 1900, 1180
    b = Image.new('RGB', (W, H), (30, 30, 30)); d = ImageDraw.Draw(b)
    d.text((20, 10), f'{n.upper()}  -  sheet (left) vs in-engine Godot render (right)', font=F, fill=(230, 220, 195))
    b.paste(fit(sheet.crop((370, 215, 1110, 935)), 560), (10, 70)); d.text((14, 634), 'SHEET front / side / back', font=f, fill=(200, 200, 190))
    x = 960
    for v in ['front', 'side', 'back']:
        im = fit(autocrop(Image.open(f'shots/v3_{n}_{v}.png').convert('RGB')), 560)
        b.paste(im, (x, 70)); x += im.width + 8
    d.text((964, 634), 'IN-ENGINE front / side / back', font=f, fill=(200, 200, 190))
    b.paste(fit(sheet.crop((1113, 122, 1477, 447)), 300), (10, 670)); d.text((14, 974), 'SHEET face', font=f, fill=(200, 200, 190))
    b.paste(fit(Image.open(f'shots/v3_{n}_face.png').convert('RGB').crop((160, 60, 864, 690)), 300), (360, 670)); d.text((364, 974), 'IN-ENGINE face', font=f, fill=(200, 200, 190))
    b.paste(fit(sheet.crop((20, 90, 370, 1080)), 480), (720, 670)); d.text((724, 1154), 'SHEET 3/4', font=f, fill=(200, 200, 190))
    b.paste(fit(autocrop(Image.open(f'shots/v3_{n}_34.png').convert('RGB')), 480), (900, 670)); d.text((904, 1154), 'IN-ENGINE 3/4', font=f, fill=(200, 200, 190))
    b.paste(fit(Image.open(f'shots/v3_{n}_street.png').convert('RGB'), 360), (1300, 700)); d.text((1304, 1066), 'IN-ENGINE night street', font=f, fill=(200, 200, 190))
    b.save(f'shots/v3_{n}_compare.png'); print('board', n)
