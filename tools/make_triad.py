"""AF-7 1B: Hong Shing Triad branding textures (PS2 small, nearest): storefront sign, hanging flag, duffel, map icon.
三合會 characters + white dragon emblem (cropped from reference/sheet_enemy_faction.jpg) + red 洪 seal."""
from PIL import Image, ImageDraw, ImageFont, ImageOps
CJK = '/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc'
LAT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
OUT = 'assets/kad/'
ref = Image.open('reference/sheet_enemy_faction.jpg').convert('RGB')
sx, sy = ref.size[0] / 1024, ref.size[1] / 768
dragon = ref.crop((int(30 * sx), int(208 * sy), int(122 * sx), int(362 * sy)))        # white dragon emblem
g = ImageOps.grayscale(dragon); mask = g.point(lambda v: 255 if v > 120 else 0)
seal = ref.crop((int(124 * sx), int(285 * sy), int(166 * sx), int(340 * sy)))
RED = (200, 28, 24); GOLD = (214, 168, 64); BLK = (14, 12, 12)
def cjk(sz, i=0): return ImageFont.truetype(CJK, sz, index=i)
# storefront sign 256x64
s = Image.new('RGB', (256, 64), BLK); d = ImageDraw.Draw(s)
d.rectangle((2, 2, 253, 61), outline=GOLD, width=2)
d.text((12, 6), '三合會', font=cjk(42), fill=RED)
d.text((150, 12), 'HONG', font=ImageFont.truetype(LAT, 18), fill=GOLD); d.text((150, 34), 'SHING', font=ImageFont.truetype(LAT, 18), fill=GOLD)
dm = dragon.resize((30, 50)); mm = mask.resize((30, 50))
s.paste(Image.new('RGB', (30, 50), (235, 235, 230)), (220, 7), mm)
s.save(OUT + 'triad_sign.png')
# hanging flag 64x128 (red, white dragon, 洪 seal)
f = Image.new('RGB', (64, 128), RED); d = ImageDraw.Draw(f)
d.rectangle((0, 0, 63, 127), outline=GOLD, width=2)
f.paste(Image.new('RGB', (48, 80), (240, 238, 232)), (8, 8), mask.resize((48, 80)))
d.rectangle((18, 94, 46, 122), fill=(240, 238, 232)); d.text((20, 92), '洪', font=cjk(24), fill=RED)
f.save(OUT + 'triad_flag.png')
# duffel 128x64 (black canvas, gold 三合會)
u = Image.new('RGB', (128, 64), (20, 20, 22)); d = ImageDraw.Draw(u)
for y in range(0, 64, 4): d.line((0, y, 127, y), fill=(26, 26, 28))
d.text((22, 14), '三合會', font=cjk(28), fill=GOLD); d.line((0, 6, 127, 6), fill=(60, 60, 60), width=2); d.line((0, 57, 127, 57), fill=(60, 60, 60), width=2)
u.save(OUT + 'triad_duffel.png')
print('ok')
