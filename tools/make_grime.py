"""AF-7 1A.3: Kensington grime textures (PS2-style, small, alpha-cut).
assets/kad/decals.png  4x2 cells of 128 px: 0 litter, 1 cracks, 2 pothole, 3 puddle, 4 oil stain, 5 soot/grime, 6 asphalt patch, 7 leaves+wrappers
assets/kad/steam.png   soft puff (alpha)    assets/kad/awning_b/y/k.png  more mismatched awnings"""
import random, math
from PIL import Image, ImageDraw, ImageFilter
R = random.Random(1933)
S = 128
atl = Image.new('RGBA', (S * 4, S * 2), (0, 0, 0, 0))
def cell(i):
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0)); return im, ImageDraw.Draw(im)
def put(i, im): atl.paste(im, ((i % 4) * S, (i // 4) * S))
# 0 litter: paper scraps, cans, cups, wrappers, bottle caps (no needles)
im, d = cell(0)
for k in range(26):
    x, y = R.randint(6, S - 10), R.randint(6, S - 10); t = R.random()
    if t < 0.4: d.rectangle([x, y, x + R.randint(3, 7), y + R.randint(2, 5)], fill=R.choice([(220, 218, 205, 255), (200, 196, 170, 255), (240, 240, 235, 255)]))
    elif t < 0.6: d.ellipse([x, y, x + 5, y + 3], fill=R.choice([(180, 30, 30, 255), (40, 90, 170, 255), (200, 200, 205, 255), (30, 120, 50, 255)]))
    elif t < 0.75: d.polygon([(x, y), (x + 6, y + 1), (x + 4, y + 5), (x - 1, y + 4)], fill=R.choice([(240, 190, 40, 255), (230, 60, 40, 255), (250, 250, 250, 255)]))
    elif t < 0.88: d.rectangle([x, y, x + 2, y + 6], fill=(90, 140, 70, 255))
    else: d.point((x, y), fill=(150, 150, 150, 255))
put(0, im)
# 1 cracks: branching dark lines
im, d = cell(1)
def crack(x, y, a, L, w):
    for s in range(L):
        nx, ny = x + math.cos(a) * 3, y + math.sin(a) * 3
        d.line([x, y, nx, ny], fill=(18, 18, 20, 255), width=w); x, y = nx, ny; a += R.uniform(-0.5, 0.5)
        if R.random() < 0.08 and L > 6: crack(x, y, a + R.choice([-1, 1]) * R.uniform(0.6, 1.2), L // 2, 1)
        if not (2 < x < S - 2 and 2 < y < S - 2): return
for k in range(3): crack(R.randint(20, 100), R.randint(20, 100), R.uniform(0, 6.28), 30, 2)
put(1, im)
# 2 pothole: dark irregular patch, rim, gravel
im, d = cell(2)
pts = [(64 + math.cos(a) * R.uniform(34, 50), 64 + math.sin(a) * R.uniform(28, 44)) for a in [i * 6.283 / 14 for i in range(14)]]
d.polygon(pts, fill=(58, 56, 54, 255)); d.polygon([(64 + (x - 64) * 0.8, 64 + (y - 64) * 0.8) for x, y in pts], fill=(30, 29, 30, 255))
for k in range(60):
    x, y = 64 + R.uniform(-30, 30), 64 + R.uniform(-24, 24); d.point((x, y), fill=(90, 88, 84, 255))
put(2, im)
# 3 puddle: matte dark water, faint grey sheen band (no mirror)
im, d = cell(3)
pts = [(64 + math.cos(a) * R.uniform(40, 60), 64 + math.sin(a) * R.uniform(26, 44)) for a in [i * 6.283 / 16 for i in range(16)]]
d.polygon(pts, fill=(22, 24, 30, 255))
for k in range(6): y = R.randint(40, 90); d.line([30, y, 100, y + R.randint(-4, 4)], fill=(52, 56, 66, 255), width=1)
put(3, im)
# 4 oil stain: blotchy semi-dark
im, d = cell(4)
for k in range(9):
    x, y, r = 64 + R.uniform(-26, 26), 64 + R.uniform(-18, 18), R.uniform(10, 24)
    d.ellipse([x - r, y - r * 0.7, x + r, y + r * 0.7], fill=(26, 24, 26, 255))
im = Image.composite(im, Image.new('RGBA', (S, S), (0, 0, 0, 0)), im.split()[3].point(lambda v: 255 if v > 0 and R.random() < 0.8 else 0))
put(4, im)
# 5 soot/grime: speckled
im, d = cell(5)
for k in range(1400):
    x, y = R.gauss(64, 24), R.gauss(64, 18)
    if 0 <= x < S and 0 <= y < S: d.point((x, y), fill=(30, 28, 26, 255))
put(5, im)
# 6 asphalt patch (repair): darker rectangle with seam
im, d = cell(6)
d.rectangle([14, 30, 114, 98], fill=(40, 40, 44, 255)); d.rectangle([14, 30, 114, 98], outline=(24, 24, 26, 255), width=3)
for k in range(80): d.point((R.randint(16, 112), R.randint(32, 96)), fill=(60, 60, 64, 255))
put(6, im)
# 7 dead leaves + wrappers + cigarette butts
im, d = cell(7)
for k in range(40):
    x, y = R.randint(4, S - 8), R.randint(4, S - 8)
    if R.random() < 0.6: d.ellipse([x, y, x + 5, y + 3], fill=R.choice([(110, 70, 30, 255), (90, 60, 30, 255), (130, 100, 40, 255)]))
    elif R.random() < 0.5: d.rectangle([x, y, x + 3, y + 1], fill=(235, 225, 200, 255))
    else: d.rectangle([x, y, x + 6, y + 4], fill=R.choice([(220, 40, 40, 255), (30, 30, 30, 255), (250, 250, 250, 255)]))
put(7, im)
atl.save('assets/kad/decals.png')
# steam puff (white, soft alpha)
st = Image.new('RGBA', (64, 64), (0, 0, 0, 0)); d = ImageDraw.Draw(st)
for k in range(30):
    x, y, r = 32 + R.gauss(0, 7), 36 + R.gauss(0, 9), R.uniform(6, 13)
    d.ellipse([x - r, y - r, x + r, y + r], fill=(235, 235, 235, 40))
st = st.filter(ImageFilter.GaussianBlur(3)); st.save('assets/kad/steam.png')
for nm, (a, b) in {'b': ((40, 70, 140), (215, 215, 205)), 'y': ((200, 160, 40), (90, 60, 30)), 'k': ((40, 40, 42), (120, 30, 30))}.items():
    im = Image.new('RGB', (32, 32)); d = ImageDraw.Draw(im)
    for k in range(8): d.rectangle([k * 4, 0, k * 4 + 1, 31], fill=a); d.rectangle([k * 4 + 2, 0, k * 4 + 3, 31], fill=b)
    for k in range(40): x, y = R.randint(0, 31), R.randint(0, 31); im.putpixel((x, y), tuple(int(v * 0.7) for v in im.getpixel((x, y))))
    im.save('assets/kad/awning_%s.png' % nm)
print('ok')
# graffiti atlas (3 x 2 cells of 128 x 64) from assets/tex/graffiti_0..5.png -> one material / one MultiMesh per chunk
ga = Image.new('RGBA', (384, 128), (0, 0, 0, 0))
for i in range(6):
    ga.paste(Image.open('assets/tex/graffiti_%d.png' % i).convert('RGBA'), ((i % 3) * 128, (i // 3) * 64))
ga.save('assets/kad/graffiti_atlas.png')
print('graffiti atlas')
