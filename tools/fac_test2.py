import sys; sys.path.insert(0, '/workspace/ute_v2/tools')
from facade_stores import *
S = []
S.append((10, 7.6, dict(name='LA ESTRELLA', sub='GROCERY • DELI • LOTTERY', type='bodega', sign='box', sign_bg=(30, 100, 60), sign_fg=(255, 245, 220), font='anton', wall=('brick', (150, 66, 50)), gate='up',
        awning=dict(cols=[(190, 40, 40), (240, 235, 220)], text='FRESH PRODUCE'), extras=('cam',))))
S.append((11, 7.6, dict(name='FRESH CUTZ', type='barber', sign='channel', sign_fg=(255, 90, 90), font='yellowtail', wall=('paint', (130, 62, 48), (180, 170, 150)), pole=True, gate='half', gate_drop=0.7, gate_col=(110, 116, 112), plexi=False)))
S.append((12, 10.4, dict(name='GOLDEN DRAGON', sub='CHINESE FOOD • TAKE OUT', type='chinese', sign='box', sign_bg=(160, 24, 24), sign_fg=(255, 215, 80), font='archivo', wall=('brick', (128, 60, 48)), gate='up')))
S.append((13, 7.6, dict(name='SUDS CITY', sub='COIN LAUNDRY', type='laundry', sign='box', sign_bg=(30, 120, 190), sign_fg=(255, 255, 255), font='righteous', wall=('paint', (150, 62, 48), (170, 186, 190)), gate='none', plexi=False)))
S.append((14, 7.6, dict(name='PHILLY PAWN', sub='JEWELRY • TOOLS • ELECTRONICS', type='pawn', sign='box', sign_bg=(220, 180, 20), sign_fg=(120, 14, 14), font='slab', wall=('stone', (146, 144, 136)), gate='grille')))
S.append((15, 7.6, dict(name='CELL PHONE REPAIR', type='phone', sign='channel', sign_fg=(90, 240, 255), font='bebas', wall=('brick', (104, 56, 50)), gate='half', gate_drop=1.0, plexi=False)))
S.append((16, 7.6, dict(name='FOR LEASE', type='vacant', sign='none', wall=('brick', (116, 58, 46)), gate='down', gate_col=(98, 104, 100), door_style='gate')))
S.append((17, 10.4, dict(name='ANGELO\'S PIZZA', type='pizza', sign='box', sign_bg=(30, 120, 50), sign_fg=(250, 240, 230), font='lobster', wall=('brick', (140, 60, 46)), gate='up', awning=dict(cols=[(30, 120, 50), (245, 240, 225)], text="STEAKS • HOAGIES"))))
sheet = Image.new('RGB', (CW * 4, CH * 2))
for i, (idx, H, sp) in enumerate(S):
    c = store(idx, H, sp); rgb, em, mk = c.down()
    im = Image.fromarray((np.clip(rgb + em * 0.85, 0, 1) * 255).astype(np.uint8)); sheet.paste(im, ((i % 4) * CW, (i // 4) * CH))
sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save('/workspace/kad_work/tex1/test_stores1.png')
