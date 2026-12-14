"""AF-7 1A: annotate the in-engine top-down render (--aerial=665,-293,1750,0,-90 --bigshot) -> world_overview.png
Usage: kad_venv/bin/python tools/make_overview.py top.png world.json out.png"""
import json, math, sys
from collections import defaultdict
from PIL import Image, ImageDraw, ImageFont, ImageEnhance
src, wj, out = sys.argv[1:4]
W = json.load(open(wj))
im = Image.open(src).convert('RGB'); w, h = im.size
mpp = 1750 * math.tan(math.radians(30)) / (h / 2)
im = ImageEnhance.Contrast(ImageEnhance.Brightness(im).enhance(2.1)).enhance(1.15)
def P(x, z): return (w / 2 + (x - 665) / mpp, h / 2 + (z + 293) / mpp)
x0 = int(P(-430, 0)[0]); x1 = int(P(1760, 0)[0]); im = im.crop((x0, 0, x1, h))
def Q(x, z): p = P(x, z); return (p[0] - x0, p[1])
d = ImageDraw.Draw(im)
B = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
F = ImageFont.truetype(B, 22); f = ImageFont.truetype(B, 15)
S = dict(stroke_width=3, stroke_fill=(0, 0, 0))
ef = W['el_frame']; a = ef['a']; t = ef['t']; L = ef['len']
d.line([Q(*a), Q(a[0] + t[0] * L, a[1] + t[1] * L)], fill=(90, 200, 240), width=4)
for i, s in enumerate(W['stations']):
    q = Q(*s); d.rectangle([q[0] - 6, q[1] - 6, q[0] + 6, q[1] + 6], fill=(235, 245, 255), outline=(0, 0, 0))
    d.text((q[0] + 10, q[1] - 22), W['station_names'][i], font=f, fill=(200, 235, 255), **S)
q = Q(*W['spawn']); d.ellipse([q[0] - 9, q[1] - 9, q[0] + 9, q[1] + 9], outline=(120, 255, 150), width=3)
d.text((q[0] - 70, q[1] + 10), 'START (squad)', font=f, fill=(140, 255, 160), **S)
for b in W['blocks']:
    if b['kind'] in ('park', 'garage'):
        q = Q(*b['c']); d.text((q[0] - 30, q[1] - 8), 'PARK' if b['kind'] == 'park' else 'GARAGE', font=f, fill=(255, 240, 170), **S)
dc = defaultdict(list)
for b in W['blocks']: dc[b['district']].append(b['c'])
for k, v in dc.items():
    cx = sum(p[0] for p in v) / len(v); cz = sum(p[1] for p in v) / len(v)
    q = Q(cx - 60, cz + 90) if k == 'Lower Kensington' else Q(cx, cz)
    d.text((q[0] - 90, q[1]), k.upper(), font=F, fill=(255, 210, 120), stroke_width=4, stroke_fill=(0, 0, 0))
d.text((16, 12), 'KENSINGTON: AFTER DARK  -  PHASE 1A OPEN WORLD', font=F, fill=(240, 240, 230), **S)
d.text((16, 42), 'in-engine top-down render  -  %d blocks  -  %.2f km El, 6 stations  -  %.1f x %.1f km' % (len(W['blocks']), L / 1000, 2.15, 1.92), font=f, fill=(220, 230, 220), **S)
im.save(out); print(out, im.size)
