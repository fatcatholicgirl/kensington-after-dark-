"""Three original flat-colour, screen-printed city wall paintings for the baked blocks."""
from PIL import Image,ImageDraw
import math,random
for i in range(3):
    rnd=random.Random(305+i)
    ink,foam,rose,fire,sun,fog,surf,blue=('#173644','#eee4bd','#a8393a','#ed6c39','#ffc75c','#a4c6a4','#37877e','#305168')
    im=Image.new('RGB',(768,512),[surf,ink,blue][i])
    d=ImageDraw.Draw(im)
    def disk(x,y,r,c): d.ellipse((x-r,y-r,x+r,y+r),fill=c)
    def poly(c,*pts):d.polygon(pts,c)
    if i==0:
        for y,c in enumerate([sun,fire,rose,blue]):d.rectangle((0,100*y,768,100*(y+1)),c)
        disk(530,168,125,foam)
        for x in range(0,770,33):
            h=rnd.randint(200,310)
            d.rectangle((x,h,x+35,410),ink)
            for y in range(h+11,390,19):
                if rnd.random()<.6:d.rectangle((x+8,y,x+20,y+5),sun)
        for x in [438,495]:
            poly(ink,(x,300),(x,166),(x+21,83),(x+42,166),(x+42,300))
            poly(blue,(x,300),(x,166),(x+21,83),(x+21,300))
        for k in range(5):
            x,y=10+115*k,85+50*k
            poly(ink,(x,y),(x+40,y),(x+40,512),(x,512))
            d.line((x,y+40,x+130,y+200),fill=ink,width=24)
            d.line((x+125,y+74,x+15,y+173),fill=ink,width=24)
        poly(ink,(0,31),(768,360),(768,396),(0,109))
        d.line((0,54,769,373),fill=foam,width=7)
        d.line((0,91,769,390),fill=surf,width=7)
    if i==1:
        for j in range(11):
            x,y=rnd.randint(0,769),rnd.randint(0,513)
            for a in range(13):
                t=a*math.tau/13
                disk(x+67*math.cos(t),y+67*math.sin(t),25,[rose,fire,sun,fog][j%4])
            disk(x,y,49,ink);disk(x,y,34,foam)
        poly(ink,(90,421),(303,302),(100,24),(347,146),(451,291),(557,176),(694,228),(591,234),(499,355),(288,406))
        poly(foam,(99,405),(328,307),(158,77),(332,166),(448,309),(561,196),(689,227),(575,223),(487,338),(307,382))
        disk(562,211,6,ink)
        for j in range(5):d.line((187+25*j,104+11*j,340+18*j,299),fill=blue,width=7)
    if i==2:
        for r,c in [(294,surf),(242,ink),(210,fire),(180,rose),(123,sun),(83,foam)]:disk(378,245,r,c)
        for n in range(7):
            x=36+n*109;y=rnd.randint(221,318)
            poly(ink,(x,y),(x+52,y-41),(x+104,y),(x+104,515),(x,515))
            d.rectangle((x+5,y+1,x+99,512),[sun,rose,fog,fire,surf][n%5])
            for a in range(2):
                for b in range(2):
                    u=x+17+42*a;v=y+22+72*b
                    d.rectangle((u,v,u+28,v+51),ink);d.rectangle((u+5,v+5,u+22,v+24),foam)
        for j in range(4):
            d.arc((-27,447+j*21,849,571+j*21),180,360,fill=[ink,foam,surf,ink][j],width=17)
    for j in range(3400):
        x,y=rnd.randrange(768),rnd.randrange(512)
        if j%7==0:d.line((x,y,x+4,y),fill=fog,width=1)
        else:d.point((x,y),fill=ink)
    for y in range(8,512,17):
        d.line((0,y,768,y),fill=ink)
        for x in range(16*(y%2),768,36):d.line((x,y,x,y+5),fill=ink)
    d.rectangle((1,1,766,510),outline=ink,width=8)
    im.save('assets/kad/mural%d.png'%i)
