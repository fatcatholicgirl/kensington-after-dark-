import sys; sys.path.insert(0, '/workspace/ute_v2/tools')
from facade_houses import *
cells = []
cells.append(house(0, 7.6, 'L', 2, ('brick', (152, 64, 50)), door_col=(60, 34, 30), bars=False, extras=('meter', 'wires')))
cells.append(house(1, 7.6, 'R', 2, ('brick', (112, 62, 50)), door_col=(30, 58, 44), bars=True, extras=('tag',)))
cells.append(house(2, 7.6, 'L', 2, ('stone', (150, 148, 140)), door_col=(90, 30, 40), door_style='glass', storm=True, cornice_style='dentil'))
cells.append(house(3, 7.6, 'R', 2, ('paint', (150, 62, 50), (196, 184, 152), 0.3), door_col=(40, 50, 80), cornice_style='panel'))
cells.append(house(4, 7.6, 'L', 2, ('siding', (166, 176, 168)), door_col=(70, 60, 50), cornice_style='flat'))
cells.append(abandoned(8, 7.6, 'L', ('brick', (124, 60, 48))))
cells.append(abandoned(9, 7.6, 'R', ('brick', (100, 56, 46)), burned=True))
cells.append(house(6, 10.4, 'L', 3, ('brick', (140, 58, 46)), door_col=(30, 30, 34), door_style='security'))
sheet = Image.new('RGB', (CW * 4, CH * 2))
for i, c in enumerate(cells):
    rgb, em, mk = c.down()
    im = Image.fromarray((np.clip(rgb + em * 0.9, 0, 1) * 255).astype(np.uint8))
    sheet.paste(im, ((i % 4) * CW, (i // 4) * CH))
sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save('/workspace/kad_work/tex1/test_houses2.png')
