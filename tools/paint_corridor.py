"""Paint a texture sheet for the mapped shops. Pillow, NumPy, Liberation fonts."""
from pathlib import Path
import json
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFont

W,H=512,352
fonts=Path('/usr/share/fonts/truetype/liberation')
palettes=[
    ('144b3f','f7df9f','bb3827'),('ae2e25','fff4ca','1a363e'),
    ('202d49','f5cb64','953422'),('ebc358','271f21','a63120'),
    ('543033','ffecae','136058'),('f6e8cc','1a3443','b6321a'),
    ('14547c','fff8ed','c43c2a'),('672433','f9db97','293343'),
    ('ecebd8','225641','b72c16'),('123839','f9ca3e','c05828')]
category={
 'market':['GROCERY','FRUIT','MILK','COLD SODA','SNACKS','PAN'],
 'food':['TAKE OUT','LUNCH','CHICKEN','RICE','COLD SODA','MENU'],
 'pizza':['SLICES','PIZZA','STEAKS','HOAGIES','WINGS','SODA'],
 'auto':['TIRES','OIL','BRAKES','PARTS','SERVICE','AUTO'],
 'rx':['RX','PHARMACY','VITAMINS','HEALTH','RX','PICK UP'],
 'mobile':['REPAIRS','PHONES','SERVICE','ACTIVATE','PLANS','DATA'],
 'pawn':['WATCHES','VALUE','CASH','OPEN','SALE','GOLD'],
 'coffee':['COFFEE','ESPRESSO','LUNCH','TAKE OUT','ICED','FRESH'],
 'deli':['HOAGIES','DELI','CHEESE','COLD CUTS','BREAD','SODA']}

def shop(k,entry):
    im=Image.new('RGB',(W,H),'#262727')
    d=ImageDraw.Draw(im)
    r=random.Random(725+k)
    bg,fg,band=['#'+c for c in palettes[(k*7+k//4)%len(palettes)]]
    if entry['kind']=='coffee':bg,fg,band='#334031','#ffedbd','#ad5623'
    if entry['kind']=='rx':bg,fg,band='#195e57','#ffffff','#b52c26'
    if entry['title']=='PINK PATHER':bg,fg,band='#ab4064','#fff5d5','#5b1e43'
    cream='#f8eed0'
    frame=r.choice(['#c2c2ac','#57727a','#a8afb0','#667978','#ac967f'])
    def rect(x,y,u,v,c): d.rectangle((x,y,u,v),fill=c)
    def text(s,x,y,w,h,col,font='Sans-Bold',shadow=False):
        # Letterpress and condensed sign faces are fitted to each real bay.
        f=ImageFont.truetype(str(fonts/('Liberation'+font+'.ttf')),max(25,h*2))
        l,t,u,v=f.getbbox(s)
        mask=Image.new('L',(u-l,v-t))
        ImageDraw.Draw(mask).text((-l,-t),s,fill=255,font=f)
        mask=mask.resize((min(w,int(mask.width*h/mask.height*1.22)),h),Image.Resampling.LANCZOS)
        x=int(x-mask.width/2)
        if shadow:im.paste('#282128',(x+2,y+3,x+2+mask.width,y+3+h),mask)
        im.paste(col,(x,y,x+mask.width,y+h),mask)
    rect(0,0,511,89,bg)
    for j in [3,6,85]:rect(4,j,507,j,fg)
    if k%3!=1:
        rect(0,62,511,83,band)
        for j in range(13,75,8):
            rect(j,71,j+3,74,cream)
            rect(506-j,71,509-j,74,cream)
    font=['Sans-Bold','Serif-Bold','Sans-BoldItalic','Sans-Bold'][k%4]
    text(entry['title'],256,13,475,39,fg,font,k%3==0 and bg[1]<'d')
    text(entry['sub'],256,66,350,13,cream if k%3!=1 else fg)
    # Dark shop recess. Display case, shelf rails, in-store lighting and
    # reflected rooftops stay behind the metal storefront frame.
    rect(0,89,511,351,'#191e20')
    glass=r.choice(['#233337','#353839','#3a4241','#1f3038'])
    rect(16,101,495,303,glass)
    for x in range(26,477,100):
        rect(x,117,x+82,122,'#ffda8b')
        rect(x,117,x+82,120,'#fffdcf')
    stock=['#a15035','#ac8d31','#aa6c46','#2f745f','#afae8c','#664251','#b84c36','#788ca3']
    for y in (179,202,225,248,271,294):
        rect(23,y,484,y+2,'#898776')
        for x in range(27,480,11):
            if r.random()<.12:continue
            col=r.choice(stock)
            top=y-r.randint(9,18)
            rect(x,top,x+8,y-2,col)
            rect(x+1,top+3,x+6,top+5,'#c1bf98')
            rect(x+1,top-2,x+4,top,col)
    reflections=Image.new('RGBA',im.size)
    a=ImageDraw.Draw(reflections)
    for x in range(16,480,60):
        base=r.randrange(134,165)
        a.rectangle((x,base,x+59,302),fill=(20,30,33,90))
        for y in (base+9,base+48):
            for j in (9,36):a.rectangle((x+j,y,x+j+12,y+23),fill=(169,183,186,48))
    for x in (84,215,369,400):
        a.polygon([(x,104),(x+28,104),(x-40,300),(x-68,300)],fill=(195,217,226,36))
    im.paste(reflections,(0,0),reflections)
    rect(14,300,498,351,bg)
    for x in range(18,495,9):rect(x,304,x+2,351,'#2c3936')
    left=k%2==0
    door=23 if left else 373
    u=141 if left else 19
    v=494 if left else 371
    goods=category[entry['kind']]
    if entry['kind']=='auto':
        for y in range(102,350,7):
            rect(u,y,v,y+6,'#737775')
            rect(u,y+5,v,y+6,'#484e50')
        text('SERVICE',int((u+v)/2),178,210,32,bg)
    else:
        for j in range(3):
            x=u+11+j*112
            y=r.randrange(206,240)
            c=r.choice(['#fff5c8','#f5c94c','#e9e2d1'])
            rect(x,y,x+86,y+50,'#232829')
            rect(x+2,y+2,x+84,y+48,c)
            text(goods[(j*2+k)%6],x+43,y+6,74,10,'#a63222')
            if j==1:
                text('ATM',x+43,y+19,64,24,'#213850')
            else:
                text(goods[(j*2+k+1)%6],x+43,y+24,76,14,'#282524')
        if k%4==0:
            for x in range(u+3,v,13):rect(x,104,x+2,299,'#303334')
            for y in range(105,260,48):rect(u,y,v,y+1,'#272525')
        rect(u+35,145,u+113,176,'#1a1d28')
        d.rounded_rectangle((u+37,147,u+111,174),radius=11,outline='#4c9eff',width=2)
        text('OPEN',u+74,153,54,14,'#ff6045')
    rect(door,106,door+111,349,'#212327')
    rect(door+6,133,door+105,315,'#34404a')
    rect(door+9,136,door+101,307,'#1c2d32')
    rect(door+12,150,door+98,153,'#698084')
    text(entry['address'].split('-')[0].split()[0],door+55,109,72,16,cream)
    rect(door+30,179,door+76,220,cream)
    text('HOURS',door+53,184,40,7,'#a5372c')
    for i in range(194,214,4):rect(door+36,i,door+69,i,'#474841')
    rect(door+11,234,door+15,266,'#cfcabd')
    rect(door+2,317,door+108,338,frame)
    for x in [7,498,door,door+107,u+116,u+235]:
        rect(x,100,x+5,349 if x in (7,498,door,door+107) else 304,frame)
        rect(x,100,x+1,299,'#e5e0ce')
        rect(x+6,100,x+8,299,'#141b1d')
    for y in (93,97,99):rect(7,y,505,y+1,frame)
    # Dust, water runoff and a dark line under the roller housing.
    pixels=np.array(im,dtype=np.float32)
    rng=np.random.default_rng(671+k)
    shade=rng.uniform(.94,1.02,(1,W,1))
    shade=np.minimum(1.,shade+.025)
    pixels[90:114]*=np.linspace(.35,1.,24)[:,None,None]
    pixels[291:]*=np.linspace(1.,.56,H-291)[:,None,None]
    pixels=pixels*shade+rng.normal(0,2.7,(H,W,1))
    return Image.fromarray(np.clip(pixels,0,255).astype('uint8'))

def run():
    shops=json.loads(Path('data/corridor.json').read_text())['shops']
    sheet=Image.new('RGB',(8*W,((len(shops)+7)//8)*H))
    for i,s in enumerate(shops):
        sheet.paste(shop(i,s),(i%8*W,i//8*H))
    sheet.save('assets/kad/corridor.jpg',quality=93,subsampling=0)

if __name__=='__main__':run()
