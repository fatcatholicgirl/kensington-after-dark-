import sys
from PIL import Image, ImageDraw
src, out = sys.argv[1], sys.argv[2]
for g, pose in (('fn_fal', 'rifle'), ('mp5', 'rifle'), ('glock17', 'pistol')):
    names = [f'wpn_{g}_side.png', f'wpn_{g}_q34.png', f'wpn_{g}_top.png', f'wpn_{g}_reid_{pose}_aim.png']
    ims = [Image.open(f'{src}/{n}').convert('RGB').resize((640, 480)) for n in names]
    b = Image.new('RGB', (1280, 960)); d = ImageDraw.Draw(b)
    for k, (im, t) in enumerate(zip(ims, ['side', '3/4', 'top', "in Reid's hands"])):
        b.paste(im, ((k % 2) * 640, (k // 2) * 480)); d.text(((k % 2) * 640 + 8, (k // 2) * 480 + 6), f'{g.upper()}  {t}', fill=(230, 240, 230))
    b.save(f'{out}/weapons_turnaround_{g}.png')
print('ok')
