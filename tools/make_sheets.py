"""Compose model-sheet style comparison boards from gallery shots (front/side/back/3-4 + face/gear + street + spec)."""
import json, sys
from PIL import Image, ImageDraw, ImageFont
F = ImageFont.truetype('/usr/share/fonts/truetype/sand-box/google/Anton/Anton-Regular.ttf', 44)
f = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 18)
meta = json.load(open('assets/characters/characters.json'))
for hid in ['hero_reid', 'hero_choi', 'hero_miller', 'hero_ka_guard']:
    tag = hid[5:]; m = meta[hid]
    W, H = 1920, 1200
    sh = Image.new('RGB', (W, H), (34, 34, 32)); d = ImageDraw.Draw(sh)
    d.text((30, 18), 'KENSINGTON: AFTER DARK  -  ' + m['name'].upper(), font=F, fill=(225, 215, 190))
    d.text((32, 82), f"{m['role']}   |   {m['tris']} tris (target ~{m['target_tris']})   |   {m['textures']}   |   weapon: {m['weapon']}", font=f, fill=(170, 170, 160))
    views = ['front', 'side', 'back', '34']
    for i, v in enumerate(views):
        im = Image.open(f'shots/v2_{tag}_{v}.png').convert('RGB').crop((272, 40, 752, 768)).resize((360, 546))
        sh.paste(im, (30 + i * 375, 120))
        d.text((34 + i * 375, 672), v.upper().replace('34', '3/4 ARMED'), font=f, fill=(200, 200, 190))
    for i, v in enumerate(['face', 'gear']):
        im = Image.open(f'shots/v2_{tag}_{v}.png').convert('RGB').crop((192, 24, 832, 744)).resize((300, 338))
        sh.paste(im, (1540 if i == 0 else 1540, 120 + i * 370))
        d.text((1544, 462 + i * 370), v.upper(), font=f, fill=(200, 200, 190))
    im = Image.open(f'shots/v2_{tag}_street.png').convert('RGB').resize((640, 480))
    sh.paste(im, (30, 705))
    d.text((34, 1170), 'IN-ENGINE: night street, 640x480 internal, nearest', font=f, fill=(200, 200, 190))
    for k, (nm, tex) in enumerate([('body 512', f'assets/characters/{hid}_body.png'), ('face 256', f'assets/characters/{hid}_face.png')]):
        t = Image.open(tex).convert('RGB').resize((440, 440) if k == 0 else (220, 220), Image.NEAREST)
        x = 700 if k == 0 else 1160
        sh.paste(t, (x, 720)); d.text((x, 1166), nm + ' texture', font=f, fill=(200, 200, 190))
    sh.save(f'shots/v2_{tag}_sheet.png')
    print('sheet', tag)
