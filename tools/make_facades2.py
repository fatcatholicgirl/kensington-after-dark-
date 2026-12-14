"""t110u textures phase 1: facade atlas v2 (96 cells 160x320, 8x12) + half-res emission + brick-detail tile + data/facades.json (+ facade_meta.json)
Variants 0..31 keep their old kind / height / door side (world_layout.json, stoops, mission doors depend on those); 32..92 are new.
Run from the project root:  python3 tools/make_facades2.py"""
import sys, json, os
sys.path.insert(0, os.path.dirname(__file__))
from facade_stores import *
from facade_houses import house, abandoned
from facade_ware import warehouse

COLS, ROWS = 8, 13      # t111u: row 12 = K&A corner set (96-100), 101-103 spare
V = {}      # idx -> (meta, cell)
META = {}

def H_(idx, H, side, stories, wall, **kw):
    META[idx] = dict(kind='house', H=H, door=0.17708333333333334 if side == 'L' else 0.8229166666666666, tag=kw.pop('tag', 'row'))
    V[idx] = house(idx, H, side, stories, wall, **kw)
def A_(idx, H, side, wall, **kw):
    META[idx] = dict(kind='abandoned', H=H, door=0.17708333333333334 if side == 'L' else 0.8229166666666666, tag='vacant')
    V[idx] = abandoned(idx, H, side, wall, stories=2 if H < 9 else 3, **kw)
def S_(idx, H, spec):
    META[idx] = dict(kind='store', H=H, door=0.84375, tag=spec.get('type', 'bodega'), name=spec['name'])
    V[idx] = store(idx, H, spec)
def W_(idx, spec):
    META[idx] = dict(kind='warehouse', H=9.0, door=0.13, w=9.6, tag='industrial')
    V[idx] = warehouse(idx, spec)

RED, BRN, DRK = (152, 64, 50), (112, 62, 50), (92, 54, 46)
CREAM, WHITE, GREYB = (196, 184, 152), (222, 218, 206), (120, 140, 160)
# ------------------------------------------------------------------ rowhouses, 2 storey
H_(0, 7.6, 'L', 2, ('brick', RED), door_col=(60, 34, 30), extras=('meter', 'wires'))
H_(1, 7.6, 'R', 2, ('brick', BRN), door_col=(30, 58, 44), bars=True, extras=('tag',))
H_(2, 7.6, 'L', 2, ('stone', (150, 148, 140)), door_col=(90, 30, 40), door_style='glass', storm=True, cornice_style='dentil')
H_(3, 7.6, 'R', 2, ('paint', (150, 62, 50), CREAM, 0.3), door_col=(40, 50, 80), cornice_style='panel')
H_(4, 7.6, 'L', 2, ('siding', (166, 176, 168)), door_col=(70, 60, 50), cornice_style='flat', ac=0.6)
H_(5, 7.6, 'R', 2, ('brick', (162, 82, 58)), door_col=(30, 60, 40), bars=True, cornice_style='dentil', extras=('basement',))
H_(28, 7.6, 'R', 2, ('siding', (150, 150, 128)), door_col=(110, 40, 40), cornice_style='flat', ac=0.7, extras=('wires',))
H_(29, 7.6, 'L', 2, ('paint', (150, 62, 50), GREYB, 0.35), door_col=(50, 40, 60), bars=True, ac=0.5, cornice_style='bracket')
H_(30, 7.6, 'R', 2, ('stone', (112, 108, 102)), door_col=(32, 32, 36), door_style='security', bars=True, cornice_style='flat')
H_(31, 7.6, 'L', 2, ('paint', (150, 62, 50), (176, 120, 96), 0.28), door_col=(210, 200, 180), ac=0.6, cornice_style='dentil', extras=('meter',))
H_(32, 7.6, 'L', 2, ('brick', (188, 160, 112)), door_col=(40, 70, 50), shutters=(40, 64, 50), cornice_style='dentil', trim=(226, 220, 206))
H_(33, 7.6, 'L', 2, ('brick', (172, 88, 58)), door_col=(30, 90, 96), cornice_style='panel', extras=('oriel', 'meter', 'flag'))
H_(34, 7.6, 'L', 2, ('brick', (112, 64, 62)), door_col=(26, 26, 30), door_style='security', bars=True, cornice_style='bracket', extras=('tag',))
H_(35, 7.6, 'L', 2, ('paint', (140, 60, 48), (230, 226, 216), 0.18), door_col=(24, 24, 28), shutters=(28, 28, 32), cornice_style='dentil', trim=(236, 232, 222), storm=True, extras=('oriel',))
H_(36, 7.6, 'L', 2, ('brownstone', (150, 108, 84)), door_col=(40, 26, 20), cornice_style='dentil', trim=(190, 170, 140), door_style='glass')
H_(37, 7.6, 'L', 2, ('stucco', (150, 172, 152)), door_col=(60, 56, 52), cornice_style='flat', trim=(224, 222, 210), ac=0.5)
H_(38, 7.6, 'L', 2, ('paint', (146, 62, 48), (150, 190, 170), 0.3), door_col=(200, 190, 170), cornice_style='bracket', bars=True)
H_(39, 7.6, 'L', 2, ('brick', (86, 50, 44)), door_col=(70, 44, 30), bars=True, cornice_style='bracket', grime=1.5, extras=('wires', 'basement'))
H_(40, 7.6, 'L', 2, ('siding', (206, 192, 142)), door_col=(40, 64, 96), cornice_style='flat', trim=(236, 232, 220), extras=('meter',))
H_(41, 7.6, 'R', 2, ('brick', (186, 158, 110)), door_col=(110, 36, 40), cornice_style='dentil', trim=(226, 220, 206), shutters=(60, 40, 36), extras=('oriel',))
H_(42, 7.6, 'R', 2, ('brick', (146, 60, 48)), door_col=(28, 28, 30), shutters=(30, 30, 34), cornice_style='panel', storm=True, extras=('oriel',))
H_(43, 7.6, 'R', 2, ('paint', (142, 62, 48), (152, 176, 196), 0.26), door_col=(150, 40, 40), cornice_style='bracket', ac=0.5, extras=('oriel',))
H_(44, 7.6, 'R', 2, ('stone', (172, 150, 122)), door_col=(50, 70, 56), cornice_style='dentil', trim=(220, 212, 196))
H_(45, 7.6, 'R', 2, ('stucco', (218, 184, 160)), door_col=(70, 50, 40), cornice_style='flat', ac=0.6)
H_(46, 7.6, 'R', 2, ('brick', (160, 90, 60)), door_col=(34, 34, 38), door_style='security', cornice_style='bracket', bars=True, extras=('tag', 'meter'))
H_(47, 7.6, 'R', 2, ('paint', (140, 60, 48), (210, 208, 204), 0.34), door_col=(60, 80, 70), bars=True, cornice_style='panel', ac=0.5)
H_(48, 7.6, 'R', 2, ('siding', (122, 152, 182)), door_col=(210, 206, 196), cornice_style='flat', trim=(232, 230, 224), extras=('wires',))
H_(49, 7.6, 'R', 2, ('brick', (118, 54, 46)), door_col=(84, 54, 34), bars=True, cornice_style='dentil', extras=('tag', 'basement'), grime=1.4)
# ------------------------------------------------------------------ rowhouses, 3 storey
H_(6, 10.4, 'L', 3, ('brick', (140, 58, 46)), door_col=(30, 30, 34), door_style='security', extras=('oriel',))
H_(7, 10.4, 'R', 3, ('brick', (110, 66, 52)), door_col=(70, 36, 30), cornice_style='dentil', bars=True, extras=('oriel',))
H_(50, 10.4, 'L', 3, ('brick', (156, 66, 50)), door_col=(40, 70, 56), cornice_style='panel', ac=0.5, extras=('oriel',))
H_(51, 10.4, 'L', 3, ('paint', (144, 62, 48), (216, 204, 172), 0.24), door_col=(110, 36, 36), cornice_style='bracket', shutters=(40, 52, 44), extras=('oriel',))
H_(52, 10.4, 'L', 3, ('stone', (146, 142, 134)), door_col=(26, 26, 30), cornice_style='dentil', bars=True, door_style='glass')
H_(53, 10.4, 'L', 3, ('brick', (180, 152, 108)), door_col=(60, 40, 30), cornice_style='bracket', trim=(228, 222, 208), extras=('oriel',))
H_(54, 10.4, 'R', 3, ('brick', (96, 54, 46)), door_col=(32, 54, 44), cornice_style='bracket', bars=True, extras=('oriel', 'wires',))
H_(55, 10.4, 'R', 3, ('paint', (140, 60, 48), (146, 168, 190), 0.3), door_col=(210, 200, 180), cornice_style='dentil', extras=('oriel',))
H_(56, 10.4, 'R', 3, ('brick', (170, 88, 58)), door_col=(24, 24, 28), cornice_style='panel', ac=0.6, door_style='security', extras=('oriel',))
H_(57, 10.4, 'R', 3, ('stone', (166, 146, 120)), door_col=(70, 30, 36), cornice_style='dentil', trim=(222, 214, 198), extras=('oriel',))
# ------------------------------------------------------------------ vacant / boarded / sealed / burned
A_(8, 7.6, 'L', ('brick', (124, 60, 48)))
A_(9, 7.6, 'R', ('brick', (100, 56, 46)), broken_up=True)
A_(16, 7.6, 'L', ('brick', (118, 58, 46)), seal='block')
A_(17, 7.6, 'R', ('stone', (150, 146, 138)), seal='tin')
A_(18, 7.6, 'L', ('brick', (96, 52, 44)), burned=True, notice=False)
A_(19, 10.4, 'R', ('brick', (130, 64, 50)), seal='block')
A_(58, 7.6, 'L', ('brick', (160, 70, 52)), seal=None, tags=2)
A_(59, 7.6, 'L', ('paint', (130, 60, 48), (170, 166, 150), 0.5), seal='tin')
A_(60, 7.6, 'L', ('brick', (100, 56, 50)), burned=True, seal=None, tags=1, notice=False)
A_(61, 7.6, 'R', ('brick', (150, 66, 50)), seal='block', tags=4)
A_(62, 7.6, 'R', ('siding', (150, 150, 130)), seal=None, tags=2)
A_(63, 7.6, 'R', ('brick', (108, 62, 54)), burned=True, notice=False)
A_(64, 7.6, 'R', ('stone', (140, 136, 128)), seal=None, broken_up=False)
A_(65, 10.4, 'R', ('brick', (146, 62, 48)), seal=None, tags=3)
A_(66, 10.4, 'L', ('brick', (120, 58, 46)), seal='tin')
A_(67, 10.4, 'L', ('brick', (110, 54, 46)), burned=True, notice=False)
# ------------------------------------------------------------------ storefronts, 2 storey (7.6)
S_(10, 7.6, dict(name='LA ESTRELLA', sub='GROCERY • DELI • LOTTERY', type='bodega', sign='box', sign_bg=(26, 92, 150), sign_fg=(250, 248, 240), font='anton', wall=('brick', (150, 66, 50)), gate='up', extras=('cam',), riser=('tile', (36, 40, 44))))
S_(11, 7.6, dict(name='DELI & GROCERY', sub='HOT FOOD • COLD DRINKS', type='bodega', sign='box', sign_bg=(196, 36, 36), sign_fg=(255, 240, 210), font='archivo', wall=('paint', (150, 62, 48), (184, 176, 154), 0.25), gate='grille', riser=('panel', (70, 66, 60))))
S_(20, 7.6, dict(name='SUDS CITY', sub='COIN LAUNDRY', type='laundry', sign='box', sign_bg=(30, 130, 194), sign_fg=(255, 255, 255), font='righteous', wall=('paint', (150, 62, 48), (170, 160, 138), 0.2), gate='none', plexi=False, riser=('tile', (60, 70, 76))))
S_(21, 7.6, dict(name='LUCKY HOUSE', sub='CHINESE TAKE OUT • HOAGIES', type='chinese', sign='box', sign_bg=(176, 28, 28), sign_fg=(255, 216, 70), font='archivo', wall=('brick', (140, 62, 48)), gate='up', riser=('brick', (90, 50, 44)), extras=('tag',)))
S_(22, 7.6, dict(name='BEER DELI', sub='COLD BEER • ICE • SODA', type='bodega', sign='box', sign_bg=(246, 188, 24), sign_fg=(150, 18, 18), font='slab', wall=('brick', (120, 60, 48)), gate='half', gate_drop=0.6, gate_col=(100, 104, 100), riser=('tile', (30, 30, 34))))
S_(23, 7.6, dict(name='CHECK CASHING', sub='ATM • MONEY ORDERS • BILL PAY', type='check', sign='box', sign_bg=(20, 128, 70), sign_fg=(255, 255, 130), font='anton', wall=('stone', (150, 146, 138)), gate='grille', riser=('panel', (56, 60, 58)), extras=('cam',)))
S_(25, 7.6, dict(name='WIRELESS', type='phone', sign='channel', sign_fg=(190, 90, 255), font='bebas', wall=('siding', (166, 174, 168)), gate='up', plexi=False, riser=('panel', (50, 50, 60))))
S_(26, 7.6, dict(name='BARBER SHOP', sub='FADES • LINE-UPS • KIDS', type='barber', sign='box', sign_bg=(30, 50, 150), sign_fg=(255, 90, 90), font='bebas', wall=('brick', (150, 70, 52)), gate='none', pole=True, plexi=False, riser=('tile', (24, 26, 40))))
S_(27, 7.6, dict(name='FOR LEASE', type='vacant', sign='none', wall=('brick', (110, 58, 46)), gate='down', gate_col=(100, 104, 100), door_style='gate', extras=('tag',)))
S_(68, 7.6, dict(name='HAIR & BRAIDS BY KEKE', type='hair', sign='box', sign_bg=(130, 40, 120), sign_fg=(255, 220, 245), font='pacifico', wall=('paint', (146, 62, 48), (222, 200, 196), 0.22), gate='grille', plexi=False, riser=('panel', (90, 40, 80))))
S_(69, 7.6, dict(name='ZEN SMOKE & VAPE', type='smoke', sign='channel', sign_fg=(180, 110, 255), font='bungee', wall=('brick', (96, 54, 52)), gate='half', gate_drop=0.9, gate_col=(70, 70, 80), plexi=False, riser=('tile', (30, 24, 44))))
S_(70, 7.6, dict(name='DOLLAR $AVER', sub='EVERYTHING $1.25', type='dollar', sign='box', sign_bg=(250, 214, 20), sign_fg=(190, 20, 20), font='anton', wall=('brick', (140, 64, 50)), gate='up', plexi=False, riser=('tile', (60, 60, 58)), subfont='bebas'))
S_(71, 7.6, dict(name='ALLEGHENY TAX SERVICE', sub='INSURANCE • NOTARY', type='office', sign='box', sign_bg=(30, 60, 120), sign_fg=(255, 255, 255), font='lib', wall=('paint', (150, 62, 48), (196, 190, 176), 0.2), gate='none', plexi=False, riser=('panel', (60, 66, 80))))
S_(72, 7.6, dict(name='RIVER WARD SEAFOOD', sub='FRESH FISH • CARRY OUT', type='seafood', sign='painted', sign_fg=(250, 250, 240), outline=(20, 60, 130), font='lobster', wall=('paint', (150, 62, 48), (80, 130, 170), 0.15), gate='up', riser=('tile', (70, 80, 86))))
S_(73, 7.6, dict(name='CELL PHONE REPAIR', sub='UNLOCK • SCREENS • ACCESSORIES', type='phone', sign='channel', sign_fg=(90, 230, 255), font='bebas', wall=('brick', (104, 56, 50)), gate='half', gate_drop=1.0, gate_col=(110, 112, 116), plexi=False))
S_(74, 7.6, dict(name='SLICE HOUSE', sub='PIZZA • STEAKS • WINGS', type='pizza', sign='box', sign_bg=(24, 110, 52), sign_fg=(255, 248, 236), font='lobster', wall=('brick', (146, 64, 50)), gate='up', awning=dict(cols=[(24, 110, 52), (244, 240, 226)], text='OPEN LATE')))
S_(75, 7.6, dict(name='CASH-N-GOLD PAWN', sub='WE BUY GOLD • LOANS', type='pawn', sign='box', sign_bg=(24, 24, 30), sign_fg=(255, 214, 40), font='anton', wall=('stone', (140, 136, 128)), gate='grille', riser=('panel', (50, 46, 44)), extras=('cam',)))
S_(76, 7.6, dict(name='VACANT', type='vacant', sign='none', wall=('brick', (126, 62, 48)), gate='down', gate_col=(90, 94, 92), door_style='gate', plexi=False, upper_boarded=True, upper_broken=True, p_on=0.0, extras=('tag',), grime=1.7))
S_(77, 7.6, dict(name='FAITH TEMPLE', sub='MINISTRIES • ALL ARE WELCOME', type='church', sign='box', sign_bg=(240, 236, 226), sign_fg=(40, 40, 120), font='libserif', wall=('paint', (146, 62, 48), (206, 198, 180), 0.18), gate='none', plexi=False, riser=('panel', (90, 40, 40)), subfont='lib'))
# ------------------------------------------------------------------ storefronts, 3 storey (10.4)
S_(12, 10.4, dict(name='MINI MARKET', sub='LOTTERY • CIGARS • SNACKS', type='bodega', sign='box', sign_bg=(240, 204, 30), sign_fg=(30, 30, 30), font='anton', wall=('brick', (130, 60, 48)), gate='up', riser=('tile', (44, 36, 30))))
S_(13, 10.4, dict(name='QUICK CASH', sub='CHECK CASHING • PAYDAY LOANS', type='check', sign='box', sign_bg=(20, 120, 60), sign_fg=(250, 250, 250), font='russo', wall=('stone', (140, 140, 136)), gate='grille', riser=('panel', (56, 62, 58)), extras=('cam',)))
S_(14, 10.4, dict(name='PIZZA & WINGS', sub='DELIVERY • HOAGIES • WATER ICE', type='pizza', sign='box', sign_bg=(176, 30, 30), sign_fg=(255, 230, 120), font='slab', wall=('brick', (120, 62, 50)), gate='up', awning=dict(cols=[(176, 30, 30), (244, 238, 222)], text='STEAKS • HOAGIES')))
S_(24, 10.4, dict(name='FOOD MARKET', sub='FRUIT • VEGETABLES • MEAT', type='bodega', sign='box', sign_bg=(222, 62, 22), sign_fg=(255, 255, 255), font='archivo', wall=('brick', (126, 60, 48)), gate='half', gate_drop=0.7, gate_col=(116, 118, 114)))
S_(78, 10.4, dict(name='TIO PEPE MINI MARKET', type='bodega', sign='painted', sign_fg=(250, 236, 140), outline=(120, 24, 24), font='chango', wall=('paint', (148, 64, 50), (176, 40, 40), 0.22), gate='grille', plexi=False, extras=('tag',)))
S_(79, 10.4, dict(name='ALLEGHENY CHECK CASHING', sub='NO ID? NO PROBLEM — SEE TELLER', type='check', sign='channel', sign_fg=(130, 255, 120), font='anton', wall=('brick', (104, 58, 50)), gate='half', gate_drop=0.8, gate_col=(94, 100, 98)))
S_(80, 10.4, dict(name='NEW CHINA KITCHEN', sub='LUNCH SPECIAL $5.99', type='chinese', sign='box', sign_bg=(24, 24, 26), sign_fg=(255, 70, 50), font='bungee', wall=('brick', (146, 66, 52)), gate='up', awning=dict(cols=[(196, 34, 34), (210, 170, 40)], text='TAKE OUT', stripe=0.2)))
S_(81, 10.4, dict(name='WASH WORLD', sub='LAUNDROMAT • OPEN 24 HRS', type='laundry', sign='box', sign_bg=(240, 240, 236), sign_fg=(20, 80, 170), font='racing', wall=('paint', (146, 62, 48), (150, 180, 160), 0.25), gate='none', plexi=False, riser=('tile', (70, 76, 84))))
S_(82, 10.4, dict(name="KING'S CUTS", sub='BARBERSHOP • EST. 1998', type='barber', sign='channel', sign_fg=(255, 220, 90), font='bebas', wall=('brick', (112, 60, 52)), gate='grille', pole=True, plexi=False))
S_(83, 10.4, dict(name='PHILLY PAWN & JEWELRY', type='pawn', sign='box', sign_bg=(236, 196, 24), sign_fg=(100, 16, 16), font='slab', sub='CASH FOR GOLD • GUNS NOT ACCEPTED', wall=('stone', (150, 146, 136)), gate='grille', extras=('cam',)))
S_(84, 10.4, dict(name='ISLAND WIRELESS', sub='PREPAID • UNLOCKING', type='phone', sign='box', sign_bg=(20, 130, 140), sign_fg=(255, 245, 200), font='righteous', wall=('brick', (138, 64, 52)), gate='up', plexi=False))
S_(85, 10.4, dict(name='M&M DELI GROCERY', type='bodega', sign='box', sign_bg=(20, 90, 40), sign_fg=(255, 250, 230), font='slab', wall=('brick', (146, 66, 52)), gate='up', awning=dict(cols=[(20, 90, 40), (246, 242, 230)], text='FRESH SANDWICHES'), riser=('tile', (30, 40, 34))))
S_(86, 10.4, dict(name='HOAGIE HOUSE', sub='CHEESESTEAKS • HOAGIES • FRIES', type='pizza', sign='box', sign_bg=(240, 230, 200), sign_fg=(170, 30, 30), font='slab', wall=('brick', (124, 62, 50)), gate='half', gate_drop=0.6, gate_col=(112, 116, 112)))
S_(87, 10.4, dict(name='JR AUTO PARTS', sub='BATTERIES • TIRES • WIPERS', type='autoparts', sign='box', sign_bg=(210, 30, 30), sign_fg=(255, 255, 255), font='anton', wall=('brick', (116, 60, 50)), gate='half', gate_drop=0.9, gate_col=(80, 84, 86), plexi=False))
S_(88, 10.4, dict(name='FOR RENT', type='vacant', sign='none', wall=('paint', (146, 62, 48), (140, 138, 130), 0.4), gate='down', gate_col=(84, 90, 88), door_style='gate', upper_broken=True, p_on=0.1, extras=('tag', 'wires'), grime=1.6))
S_(89, 10.4, dict(name='BEER & SODA', sub='DISTRIBUTOR • CASES • KEGS', type='bodega', sign='box', sign_bg=(30, 44, 110), sign_fg=(255, 210, 50), font='russo', wall=('brick', (142, 62, 48)), gate='half', gate_drop=0.65, gate_col=(110, 112, 108)))
# ------------------------------------------------------------------ industrial (9.6 m, door at 0.13)
W_(15, dict(wall=('brick', (124, 66, 52)), wins=3, tags=4, sign=dict(bg=(196, 190, 176), fg=(60, 56, 52), text='DELAWARE VALLEY TEXTILE')))
W_(90, dict(wall=('cinder', (150, 146, 138)), wins=3, tags=5, ghost='COLD DRINKS • ICE', dock_col=(100, 104, 108)))
W_(91, dict(wall=('brick', (140, 76, 56)), wins=4, arched=True, tags=3, ghost='K&S  MACHINE', sign=dict(bg=(24, 40, 70), fg=(240, 230, 200), text='KOSLOW & SONS MACHINE')))
W_(92, dict(wall=('corrugated', (128, 134, 134), (116, 60, 48)), wins=2, tags=4, dock_col=(112, 80, 60), door_col=(60, 70, 84)))

# ------------------------------------------------------------------ t111u: Kensington & Allegheny corner run (forced by tools/ka_layout.py, not in the retarget pools)
KA_BRICK, KA_TRIM = (176, 84, 56), (236, 234, 228)
S_(96, 10.4, dict(name="KING'S DISCOUNT", sub='CONFERENCE STORE', type='bodega', sign='box', sign_bg=(26, 72, 176), sign_fg=(255, 255, 255), font='anton', sign_x0=0.82,
                  narrow=dict(bg=(30, 96, 200), fg=(255, 255, 255), text='K'), oriel2=(176, 212, 178), wall=('brick', KA_BRICK), trim=KA_TRIM, munt=1, gate='up', p_on=0.7,
                  cornice='dentil', riser=('tile', (40, 44, 48)), vig=0.35))
S_(97, 10.4, dict(name="KING'S DISCOUNT", sub='CLOTHING • SHOES • BEDDING', type='bodega', sign='box', sign_bg=(248, 208, 30), sign_fg=(28, 40, 128), font='anton',
                  wall=('brick', KA_BRICK), trim=KA_TRIM, munt=1, gate='up', p_on=0.6, cornice='dentil', vig=0.35))
S_(98, 10.4, dict(name='K&A RESTAURANT', type='pizza', sign='none', wall=('brick', KA_BRICK), trim=KA_TRIM, munt=1, gate='up', p_on=0.6, cornice='dentil',
                  awning=dict(cols=[(28, 70, 160)], text='BREAKFAST • LUNCH • DINNER', top=3.75, drop=1.2, stripe=4.8, slope_text='K&A RESTAURANT', tcol=(250, 250, 250))))
S_(99, 10.4, dict(name='KENSINGTON VARIETY', sub='HOUSEWARES • PHONE CARDS', type='bodega', sign='box', sign_bg=(244, 242, 236), sign_fg=(190, 30, 30), font='anton',
                  wall=('brick', KA_BRICK), trim=KA_TRIM, munt=1, gate='half', gate_drop=0.5, gate_col=(120, 124, 126), p_on=0.5, cornice='dentil',
                  awning=dict(cols=[(200, 34, 34), (246, 244, 238)], text='OPEN 7 DAYS', top=2.6, drop=0.75, tcol=(200, 30, 30))))
S_(100, 10.4, dict(name='LA FAMILIA BAKERY', sub='PAN • CAFE • PASTELES', type='pizza', sign='box', sign_bg=(196, 40, 40), sign_fg=(255, 240, 200), font='slab',
                   wall=('paint', (150, 62, 48), (204, 184, 148), 0.15), trim=KA_TRIM, munt=1, gate='half', gate_drop=0.6, p_on=0.5, cornice='bracket'))

def build():
    N = COLS * ROWS
    atlas = np.zeros((ROWS * CH, COLS * CW, 4), np.uint8)
    emis = np.zeros((ROWS * CH, COLS * CW, 3), np.uint8)
    fill_idx = sorted(V.keys())
    # unused cells: tarnished brick, so a stray index is never a hole
    spare = house(95, 7.6, 'L', 2, ('brick', (120, 60, 48)))
    for i in range(N):
        c = V.get(i, spare if i not in V else None)
        rgb, em, mk = c.down()
        x0, y0 = (i % COLS) * CW, (i // COLS) * CH
        atlas[y0:y0 + CH, x0:x0 + CW, :3] = (np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)
        atlas[y0:y0 + CH, x0:x0 + CW, 3] = (np.clip(mk, 0, 1) * 255 + 0.5).astype(np.uint8)
        emis[y0:y0 + CH, x0:x0 + CW] = (np.clip(em, 0, 1) * 255 + 0.5).astype(np.uint8)
    return atlas, emis

def brick_detail(n=256):
    """seamless grey brick relief: 4 bricks x 8 courses (0.84 m x 0.60 m), running bond; mean 0.5 (the shader multiplies by 2)"""
    rng = np.random.RandomState(99)
    S = 4; N = n * S
    bw, bh = N // 4, N // 8
    img = np.zeros((N, N), np.float32)
    mortar_v, mortar_h = int(N * 0.012), int(N * 0.017)
    yy, xx = np.mgrid[0:N, 0:N]
    row = yy // bh
    xo = (xx + (row % 2) * (bw // 2)) % N
    col = xo // bw
    by = yy % bh; bx = xo % bw
    val = rng.rand(8, 4).astype(np.float32)
    v = val[row % 8, col % 4]
    base = 0.56 + (v - 0.5) * 0.22
    inb = (by >= mortar_h) & (bx >= mortar_v)
    # bevel: top edge lit, bottom edge shaded; slight face roughness
    ed = np.minimum(by - mortar_h, bh - by).astype(np.float32); ed = np.clip(ed / (bh * 0.18), 0, 1)
    face = base + (0.06 * (1 - np.clip((by - mortar_h) / (bh * 0.25), 0, 1))) - 0.07 * (1 - np.clip((bh - by) / (bh * 0.22), 0, 1))
    face *= (0.86 + 0.14 * ed)
    face *= (0.90 + 0.10 * np.clip(np.minimum(bx - mortar_v, bw - bx) / (bw * 0.06), 0, 1))
    img = np.where(inb, face, 0.26)
    # grain (periodic)
    f = np.fft.fft2(rng.randn(N, N)); fy = np.fft.fftfreq(N)[:, None]; fx = np.fft.fftfreq(N)[None, :]
    g = np.real(np.fft.ifft2(f * np.exp(-(fx ** 2 + fy ** 2) * (N * 0.06) ** 2)))
    g = g / g.std()
    img = img * (1 + g * np.where(inb, 0.10, 0.18))
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), 'L').resize((n, n), Image.LANCZOS)
    a = np.asarray(im, np.float32); a = a * (127.5 / a.mean())
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'L').convert('RGB')

if __name__ == '__main__':
    atlas, emis = build()
    os.makedirs('assets/kad', exist_ok=True)
    Image.fromarray(atlas, 'RGBA').save('assets/kad/facade_atlas.png', optimize=True)
    Image.fromarray(emis).resize((emis.shape[1] // 2, emis.shape[0] // 2), Image.BOX).save('assets/kad/facade_emis.png', optimize=True)
    brick_detail().save('assets/kad/brick_detail.png')
    FAC = []
    for i in range(COLS * ROWS):
        m = META.get(i)
        if m is None: m = dict(kind='house', H=7.6, door=0.17708333333333334)
        e = dict(H=m['H'], door=m['door'], kind=m['kind'])
        if 'w' in m: e['w'] = m['w']
        FAC.append(e)
    json.dump(FAC, open('data/facades.json', 'w'), indent=1)
    json.dump({str(i): META[i] for i in sorted(META)}, open('data/facade_meta.json', 'w'), indent=0)
    print('variants', len(META), 'cells', COLS * ROWS, 'atlas', atlas.shape)
