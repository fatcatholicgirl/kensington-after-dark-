"""Green HUD silhouettes for fn_fal / mp5 / glock17, rasterized straight from the builder meshes (side view)."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
sys.path.insert(0, os.path.dirname(__file__)); sys.argv = sys.argv[:1]
import build_guns_v2 as B
GREEN = (120, 205, 150); DARK = (40, 80, 60)
for name, fn, W, H in (('fn_fal', B.fn_fal, 112, 30), ('mp5', B.mp5, 96, 32), ('glock17', B.glock17, 48, 32)):
    m, _ = fn(); tris = []
    for pr in m.all_prims():
        P = np.array(pr['pos']); I = np.array(pr['idx']).reshape(-1, 3); tris += [P[t][:, [2, 1]] for t in I]
    allp = np.vstack(tris); mn, mx = allp.min(0), allp.max(0)
    SS = 8; sc = min((W - 4) / (mx[0] - mn[0]), (H - 4) / (mx[1] - mn[1])) * SS
    big = Image.new('L', (W * SS, H * SS), 0); d = ImageDraw.Draw(big)
    ox = (W * SS - (mx[0] - mn[0]) * sc) / 2; oy = (H * SS - (mx[1] - mn[1]) * sc) / 2
    for t in tris:
        d.polygon([(ox + (p[0] - mn[0]) * sc, H * SS - oy - (p[1] - mn[1]) * sc) for p in t], fill=255)
    a = big.resize((W, H), Image.BOX).point(lambda v: 255 if v > 90 else 0)
    edge = a.filter(ImageFilter.MaxFilter(3))
    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    out.paste(Image.new('RGBA', (W, H), DARK + (200,)), mask=edge)
    out.paste(Image.new('RGBA', (W, H), GREEN + (255,)), mask=a)
    out.save(f'assets/hud/hud_icon_{name}.png'); print(name, out.size)
