"""Bake the Philadelphia exterior playtest. Run from project root with Shapely 2.2.
The original layout supplies road detail, the El and mission thresholds.
All coordinate pairs are X east, Z south, in metres. No network access is needed.
"""
from collections import Counter
from pathlib import Path
import json
import gzip
import math
import random
import struct
import shapely as sh
from shapely.geometry import Point, Polygon, LineString

def load(name):
    return json.loads(Path('data',name+'.json').read_text())

world=load('world')
layout=load('world_layout')
ref=json.loads(gzip.decompress(Path('tools/philadelphia_geometry.json.gz').read_bytes()))
blocks=world['blocks']
chunks=layout['chunks']
R=random.Random(1977)
stats=Counter()
fac=load('facade_meta')
zone=Polygon(world['bounds'])
plots=[Polygon(b).buffer(0) for b in ref['blocks']]
survey=json.loads(gzip.decompress(Path('tools/philadelphia_streets.json.gz').read_bytes()))
assert len(survey['curbs'])==len(blocks) and len(survey['tops'])==len(survey['uses'])==len(ref['buildings'])
layout['curbs']=survey['curbs']
bounds=[sh.orient_polygons(Polygon(r)) for r in survey['curbs']]
avenue=LineString(world['el_inside'])
streets=[(LineString(r['pts']),r['name']) for r in world['streets']]
roads=sh.STRtree([p for p,n in streets])
sh.prepare(zone)
doorways=[m['door'] for records in load('block_missions')['blocks'].values() for m in records if m.get('live') and 'door' in m]
doorways += [m['door'] for m in load('raids')['raids']]
strong=load('strongholds')['strongholds']
fronts=doorways+[m['front'] for m in strong if not m['lot']]
nearfront=sh.STRtree([Point(*d[:2]) for d in fronts])
def key(x,z):
    return '%d,%d'%(math.floor(x/layout['chunk']),math.floor(z/layout['chunk']))
def chunk(x,z):
    return chunks.setdefault(key(x,z),dict(inst={},houses=[],boxes=[],ramps=[],tris={},col=[],probe=[]))
def rnd(args):
    return [round(float(n),4 if i==2 else 3)for i,n in enumerate(args)]
def inst(m,x,z,yaw,w=1,h=1,d=1,y=.15):
    chunk(x,z)['inst'].setdefault(m,[]).append(rnd((x,z,yaw,w,h,d,y)))
    stats[m]+=1
def box(x,z,yaw,w,h,d,y):
    chunk(x,z)['boxes'].append(rnd((x,z,yaw,w,h,d,y)))
def pieces(p):
    if p.is_empty:return
    if p.geom_type=='Polygon':
        yield p
    elif hasattr(p,'geoms'):
        for v in p.geoms:yield from pieces(v)
def strip(x,z,t,w,back,front=0):
    nx,nz=math.sin(t),math.cos(t)
    return Polygon([(x+nz*u+nx*v,z-nx*u+nz*v)for u,v in [(-w/2,front),(w/2,front),(w/2,-back),(-w/2,-back)]])
def close(index,p,d):
    return len(index.query(p,predicate='dwithin',distance=d))>0
def tri(mat,a,b,c):
    x,z=(a[0]+b[0]+c[0])/3,(a[2]+b[2]+c[2])/3
    if mat=='skyline':dest=layout['skyline'].setdefault(key(x,z),[])
    elif mat=='collision':dest=chunk(x,z)['col']
    else:dest=chunk(x,z)['tris'].setdefault(mat,[])
    dest.extend(round(float(n),3) for n in (*a,*b,*c))
def cap(mat,p,y):
    for v in pieces(p):
        if v.area<.012:continue
        for t in sh.constrained_delaunay_triangles(v).geoms:
            if t.area>.00002:
                tri(mat,*[(x,y,z)for x,z in list(t.exterior.coords)[:3]])
def wall(mat,a,b,h,y=0):
    x,z=a;u,v=b
    tri(mat,(x,y,z),(u,y,v),(u,h,v))
    tri(mat,(x,y,z),(u,h,v),(x,h,z))

# Raised sidewalk plates follow the surveyed curb returns, including narrow and
# angled corners. Split long slabs at stream boundaries to keep the ground local.
def slabs(mat,polygon,height):
    if polygon.is_empty:return
    scale=layout['chunk']
    l,t,r,b=[math.floor(v/scale) for v in polygon.bounds]
    for i in range(l,r+1):
        for j in range(t,b+1):
            piece=polygon.intersection(sh.box(i*scale,j*scale,(i+1)*scale,(j+1)*scale))
            cap(mat,piece,height)

def exterior_tris(f):
    return [v for i in range(0,len(f),9)
            if not zone.contains(Point(sum(f[i:i+9:3])/3,sum(f[i+2:i+9:3])/3))
            for v in f[i:i+9]]

for c in chunks.values():
    for m in ['curb','sidewalk','sidewalk_brick']:
        if m in c['tris']:c['tris'][m]=exterior_tris(c['tris'][m])
    c['col']=exterior_tris(c['col'])
for p in bounds:
    assert p.is_valid and not p.interiors
    slabs('sidewalk',p,.15)
    edge=p.exterior.segmentize(7).coords
    for a,b in zip(edge,edge[1:]):wall('curb',a,b,.15)
    inner=p.buffer(-.30,join_style=2)
    slabs('collision',inner,.15)
    # Triangulate the entire 35 cm bevel, including returns where a simple
    # one-to-one correspondence of inner/outer corners would leave a gap.
    band=p.buffer(.05,join_style=2).difference(inner).segmentize(6)
    rim=inner.boundary
    for face in sh.constrained_delaunay_triangles(band).geoms:
        tri('collision',*[(x,.15 if rim.distance(Point(x,z))<.005 else 0,z)
                          for x,z in list(face.exterior.coords)[:3]])
    stats['curbs']+=1

# Retain one short playable shell at each authored threshold. The cut system
# opens this facade and swaps in the existing interior for the duration of a job.
houses=[h for c in chunks.values()for h in c['houses']]
hs=sh.STRtree([Point(h[:2])for h in houses])
keep=set()
for X,Z,T,*_ in fronts:
    best=(1e6,None)
    for i in hs.query(Point(X,Z),predicate='dwithin',distance=11):
        x,z,t,w,h,d=houses[i][:6]
        nx,nz=math.sin(t),math.cos(t)
        side=(X-x)*nz-(Z-z)*nx
        err=abs((X-x)*nx+(Z-z)*nz)
        score=err*5+max(0,abs(side)-w/2)*5+abs(side)*.05+12*(1-math.cos(t-T))
        best=min(best,(score,i))
    if best[0]<2:keep.add(best[1])
protected=[houses[i]for i in sorted(keep)]
print('Anchored facades',len(keep),'of',len(fronts),'door and activity anchors')
oldboxes=sh.STRtree([Point(x-math.sin(t)*d/2,z-math.cos(t)*d/2) for x,z,t,w,h,d,*_ in houses])
zones=[]
for x,z,t,w,h,d,*_ in protected:zones.append(strip(x,z,t,w+.05,d+.03,1.28))
for x,z,t,*_ in fronts:zones.append(strip(x,z,t,3,.25,2.5))
for s in strong:
    if s['lot']:
        x,z,t=s['front'][:3]
        zones.append(strip(x,z,t,6,1,2.6))
for group in load('block_missions')['blocks'].values():
    for m in group:
        if 'car' in m:zones.append(Point(m['car'][:2]).buffer(2.2))
reserve=sh.STRtree(zones)
# Keep the boundary scenery, erase legacy lots and every matching collider.
stripped={'winac','graf','stoop','grass_tufts','tree','treepit','fence_chainlink'}
for c in chunks.values():
    c['houses']=[h for h in c['houses'] if not zone.contains(Point(h[:2]))]
    for m in list(c['inst']):
        if m in stripped or m.startswith('awning_'):
            c['inst'][m]=[e for e in c['inst'][m]if not zone.contains(Point(e[:2]))]
    for m in ('mass','roof','yardwall','grass','dirt','imp','alley'):
        f=c['tris'].get(m,[])
        if not f:continue
        c['tris'][m]=[n for i in range(0,len(f),9) if not zone.contains(Point(sum(f[i:i+9:3])/3,sum(f[i+2:i+9:3])/3)) for n in f[i:i+9]]
    c['ramps']=[r for r in c['ramps']if not zone.contains(Point(r[0],r[2]))]
    kept=[]
    for row in c['boxes']:
        x,z,t,w,h,d,y=row
        p=Point(x,z)
        if zone.contains(p):
            if (y==0 and h in (1.9,6.8) and d==.6) or (h==2.75 and d==.32) or (d<.8 and h<6 and w==d and abs(h-3*w/.36)<.1):continue
            if y==0 and h>=4 and close(oldboxes,p,.04):continue
        kept.append(row)
    c['boxes']=kept

solids=[]
for old in protected:
    x,z,t,w,h,d=old[:6]
    chunk(x,z)['houses'].append(old)
    box(x-math.sin(t)*d/2,z-math.cos(t)*d/2,t,w,h,d,0)
    solids.append(strip(x,z,t,w,d))
# Match irregular city footprints. Leave a narrow pedestrian margin at the surveyed
# curbs and preserve reachable thresholds. No procedural row is spawned in a gap.
land=[p.buffer(-1.15,join_style=2).difference(avenue.buffer(9.75,cap_style=3)) for p in bounds]
# Use vacant parcel classifications only where both PWD and OPA agree.
# A small overlap with a neighboring building is a boundary discrepancy.
vacant=[Polygon(r[0],r[1:]).buffer(0) for r in ref["vacant"]]
empty=sh.STRtree(vacant)
models=[]
for source_id,row in enumerate(ref['buildings']):
    code,rings,H,kind,material,street,floors=row
    if not kind:
        kind={'31':'work','21':'shop','22':'shop','23':'mixed','12':'home','13':'flat'}.get(survey['uses'][source_id],'')
        if kind:stats['land_use_matches']+=1
    idx=int(code[-3:])-1
    p=Polygon(rings[0],rings[1:]).buffer(0)
    if H is None or H<1.7:H=max(2.8,3.1*floors)
    source=p.intersection(land[idx])
    for j in empty.query(p,predicate='intersects'):
        if p.intersection(vacant[j]).area > p.area*.65:
            source=Polygon()
            stats["vacant_overrides"]+=1
            break
    for j in reserve.query(source,predicate='intersects'):
        source=source.difference(zones[j])
    accepted=False
    for g in pieces(source):
        if g.area<3.4:continue
        q=g.simplify(.16).buffer(0)
        if q.geom_type!='Polygon' or q.buffer(-.55).is_empty:continue
        q=sh.orient_polygons(q)
        models.append((q,H,kind,material,street,floors,idx,survey["tops"][source_id]))
        accepted=True
    stats['mapped' if accepted else 'replaced']+=1
blocked=sh.STRtree(solids+[m[0] for m in models])
byblock=[[] for _ in blocks]
for j,s in enumerate(solids):
    k=min(range(len(plots)),key=lambda i:s.centroid.distance(plots[i]))
    byblock[k].append(s)
def clear(p,r):
    return not close(blocked,p,r) and not close(nearfront,p,r+1.35)
def choose_cell(kind,floors,H,material,street,idx):
    if kind in ('shop','mixed'):
        if street=='KENSINGTON':return R.choice([96,97,98,99,100])
        return R.choice([68,69,70,71,72,73,74,75,78,79,80,81,82,83,84,85,86,87,89,10,11,12,13])
    if kind in ('work','garage'):return R.choice([90,91,92,15])
    if floors>=3 or H>8.95:return R.choice([6,7,*range(50,58)])
    if material=='frame':return R.choice([4,28])
    # Related masonry rows with intermittent formstone or replacement siding.
    series=[[0,1,2,3,32,33,35,36],[30,31,37,38,39,40],[41,42,43,44,45,46],[5,29,32,47,48,49]]
    return R.choice(series[(idx+len(street))%4] if R.random()<.84 else [5,29,30,31,40,43])
# The atlas includes several variants of the same storefront. Avoid repeating
# its sign on adjacent bays or the opposite corner. Leave mission art intact.
shop_cells=[int(k) for k,meta in fac.items() if meta['kind']=='store' and 68<=int(k)<=100]
shop_fronts=[(x,z,fac[str(v)].get('name')) for x,z,t,w,h,d,v,*_ in protected if fac[str(v)]['kind']=='store']
def storefront(x,z,cell):
    taken={name for u,v,name in shop_fronts if (u-x)**2+(v-z)**2<27**2}
    if fac[str(cell)]['name'] in taken:
        start=round(x*3+z*7)%len(shop_cells)
        for option in shop_cells[start:]+shop_cells[:start]:
            if fac[str(option)]['name'] not in taken:
                cell=option
                break
    shop_fronts.append((x,z,fac[str(cell)]['name']))
    return cell

def add_stoop(x,z,t):
    nx,nz=math.sin(t),math.cos(t)
    sx,sz=x+nx*.45,z+nz*.45
    inst('stoop',sx,sz,t)
    inst('contact',sx,sz,t,2.4,1,1.8,.189)
    a=math.atan2(.54,.95)
    chunk(sx,sz)['ramps'].append([round(sx-nx*math.sin(a)*.25,3),round(.42-math.cos(a)*.25,3),round(sz-nz*math.sin(a)*.25,3),round(t,4),round(a,4),1.4,.5,1.093])
def decorate(x,z,t,w,h,v,entry=True):
    nx,nz=math.sin(t),math.cos(t)
    meta=fac[str(v)]
    off=(meta.get('door',.5)-.5)*w
    dx,dz=x+nz*off,z-nx*off
    if meta['kind']=='house' and entry and clear(Point(dx+nx*.88,dz+nz*.88),.47):
        add_stoop(dx,dz,t)
        if R.random()<.26:
            inst('porch',dx,dz,t,1,1,1,.15)
            inst('awning_'+R.choice('grwbk'),dx,dz,t,2.0,1,1,2.88)
    if meta['kind']=='house' and R.random()<.3:
        inst('winac',x+.04*nx,z+.04*nz,t,1,1,1,min(h*.62,5))
    if meta['kind']=='store' and w>=3.5 and R.random()<.56:
        inst('awning_'+R.choice('grwyb'),x,z,t,min(w-.15,6),1,1,3.02)
for x,z,t,w,h,d,v,*_ in protected:
    decorate(x,z,t,w,h,v,False)
# Street-facing bays use the existing illustrated atlas. Walls, roof, and
# collision use the same polygons. Blank party walls stay behind shared rows.
for qi,(p,H,kind,material,street,floors,idx,tone) in enumerate(models):
    byblock[idx].append(p)
    cap(('citytop','top_gray','top_pale')[tone],p,H)
    edges=[]
    for ring in [p.exterior,*p.interiors]:
        for a,b in zip(ring.coords,ring.coords[1:]):
            length=math.dist(a,b)
            if length<.015:continue
            nx,nz=(b[1]-a[1])/length,(a[0]-b[0])/length
            x,z=(a[0]+b[0])*.5,(a[1]+b[1])*.5
            wall('citywall',a,b,H)
            if length<1.78 or H<2.8:continue
            mid=Point(x,z)
            if close(blocked,Point(x+nx*.44,z+nz*.44),.1):continue
            # Rank by distance, outward direction, parcel street and panel width.
            cost=1000
            for k in roads.query(mid,predicate='dwithin',distance=45):
                road,name=streets[k]
                v=road.interpolate(road.project(mid))
                dist=mid.distance(v)
                facing=((v.x-x)*nx+(v.y-z)*nz)/max(dist,.01)
                if facing<.55:continue
                preferred=street and name.upper().startswith(street+' ')
                cost=min(cost,dist+30*(1-facing)-(8 if preferred else 0)-min(5,length)*.5)
            edges.append((cost,x,z,nx,nz,length))
    for e,(cost,x,z,nx,nz,width) in enumerate(sorted(edges)):
        t=math.atan2(nx,nz)
        if e and cost>20 and width>6 and H>5 and R.random()<.019:
            inst('mural'+str(R.randrange(3)),x+.042*nx,z+.042*nz,t,min(width-.4,12),min(H-.7,7.6),1,.46)
            continue
        if e and width>3 and cost>24 and R.random()<.14:
            inst('graf',x+.035*nx,z+.035*nz,t,min(width-.3,3.4),1.83,R.randrange(1,7),.45)
        if (cost>24 and not (width>8.6 and H>3.6 and (kind in ("work","garage") or width>19))) or width<2.35 or (e and cost>15 and width<3.1):continue
        use=kind
        if kind in ('work','garage') or (kind not in ('mixed','shop','flat') and (width>19 or H>14)):use='work'
        count=max(1,round(width/(9.4 if use=='work' else 5.8 if use in ('mixed','shop') else 4.7)))
        w=width/count
        stories=max(1,round(H/9)) if H>13 else 1
        cell=choose_cell(use,floors,H/stories,material,street,idx)
        for i in range(count):
            if i and use in ('mixed','shop') and cost<14:
                cell=choose_cell(use,floors,H/stories,material,street,idx)
            off=(i+.5-count/2)*w
            xx,zz=x+nz*off+nx*.032,z-nx*off+nz*.032
            if use in ('shop','mixed'):cell=storefront(xx,zz,cell)
            for level in range(stories):
                v=cell
                rear=e>0 and cost>6
                bay=[xx,zz,t,w,H/stories,v,int(R.random()<(.86 if use in ('shop','mixed') else .34)),R.uniform(.67,1),level*H/stories,int(rear or level>0)]
                # Window courses above the loading docks and between doors.
                # Custom alpha 1/3 selects the glazing strip in the atlas.
                panels=chunk(xx,zz).setdefault('panels',[])
                if (use=='work' and (level or (count>1 and i%3!=1))) or (level and use in ('mixed','shop')):
                    n=max(1,round(bay[4]/4.15))
                    base=bay[8]
                    bay[4]/=n
                    bay[9]=1/3
                    for row_id in range(n):
                        bay[8]=base+bay[4]*row_id
                        panels.append(rnd(bay))
                        stats['bays']+=1
                else:
                    panels.append(rnd(bay))
                    stats['bays']+=1
            if cost<15 and use!='work' and H>=4:
                inst('cornice',xx,zz,t,w*.995,H-.15,1,.15)
            if e==0 and cost<12:decorate(xx,zz,t,w,H,cell)
    # Ground-level detail along exposed industrial returns
    if len(edges)>1 and kind=='work':
        for cost,x,z,nx,nz,length in sorted(edges)[1:]:
            if length>8 and cost>26 and cost<60:
                inst('graf',x+.05*nx,z+.05*nz,math.atan2(nx,nz),4.2,2.3,R.randint(1,6),.55)
                break
# Low-detail silhouettes follow actual groups of buildings. Preserve the gaps.
for i,group in enumerate(byblock):
    if not group:continue
    for p in pieces(sh.union_all(group).buffer(.3).simplify(.9)):
        if p.area<15:continue
        cap('imp',p,7.1)
        for a,b in zip(p.exterior.coords,p.exterior.coords[1:]):wall('imp',a,b,7.1)
# Non-playable context beyond the boundary streets. Merge adjacent roofs of
# similar height for a lightweight skyline with no extra gameplay collision.
layout['skyline']={}
bands={}
for outline,h in survey['rim']:
    bands.setdefault(max(3,round(h)),[]).append(Polygon(outline).buffer(0))
    stats['surrounding_footprints']+=1
for h,group in bands.items():
    mass=sh.union_all(group).buffer(.27,join_style=2).buffer(-.27,join_style=2)
    for p in pieces(mass.simplify(.53)):
        cap('skyline',p,h)
        for a,b in zip(p.exterior.coords,p.exterior.coords[1:]):wall('skyline',a,b,h)

# Public square. Center circle, diagonal
# walks and perimeter path traced from the 2025 municipal aerial.
park=Polygon(ref['park'])
center=park.centroid
rim=park.buffer(-3.3)
loop=center.buffer(16,quad_segs=18)
paths=[loop.difference(loop.buffer(-3.7)),rim.difference(rim.buffer(-2.35)),center.buffer(6)]
corners=list(park.minimum_rotated_rectangle.exterior.coords)
for j in range(4):
    a,b=corners[j:j+2]
    for v in (0,.5):
        dst=Point(a[0]*(1-v)+b[0]*v,a[1]*(1-v)+b[1]*v)
        paths.append(LineString([center,dst]).buffer(1.5 if v==0 else 1.14))
path=sh.union_all(paths).intersection(park)
cap('green',park,.181)
cap('walk',path,.203)
# Give commercial, industrial and transportation parcels their own paved yards.
yards=sh.union_all([Polygon(r[0],r[1:]).buffer(0) for use,r in survey["surfaces"]])
for i,block in enumerate(blocks):
    if i==69:continue
    for parcel in pieces(bounds[i]):
        interior=parcel.buffer(-2.12)
        if interior.is_empty:continue
        if block['kind'] in ('rowhouse','vacant'):
            slabs('earth',interior.difference(yards),.161)
            slabs('paving',interior.intersection(yards),.161)
        else:slabs('paving',interior,.161)
# Mark the open area of each parcel with a strip of earth and sparse grass.
# Retain old mission shells even when a property's use changed.
ground=sh.union_all([g.buffer(-.45) for g in bounds]).difference(park)
for i,p in enumerate(vacant):
    site=p.intersection(ground)
    for j in blocked.query(site,predicate="intersects"):
        site=site.difference(blocked.geometries[j])
    if site.area<4:continue
    stats["open_parcels"]+=1
    cap("earth",site,.176)
    cap("green",site.buffer(-.55,join_style=2),.183)
    x0,z0,x1,z1=site.bounds
    for j in range(min(48,round(site.area/7))):
        x,z=R.uniform(x0,x1),R.uniform(z0,z1)
        if site.contains(Point(x,z)) and clear(Point(x,z),.6):
            inst("grass_tufts",x,z,R.random()*6.28,1,.8,1,.186)
# Replace synthetic poles and relocate parked cars together with their bodies.
# Keep objective vehicles and the tested Russell St cover positions anchored.
pavement=sh.union_all(bounds)
sh.prepare(pavement)
kerbs=sh.STRtree([p.exterior for p in bounds])
def curb_frame(pt):
    i=kerbs.nearest(pt)
    line=kerbs.geometries[i]
    s=line.project(pt)
    q=line.interpolate(s)
    a,b=[line.interpolate((s+off)%line.length) for off in (-1.1,1.1)]
    yaw=math.atan2(a.y-b.y,b.x-a.x)
    return i,s,q,yaw,math.sin(-yaw),-math.cos(yaw)

targets=[Point(m['car'][:2]) for group in load('block_missions')['blocks'].values() for m in group if 'car' in m]
anchors=sh.STRtree(targets+[Point(x,z) for x,z in [(302.18,-541.53),(334.25,-536.06),(402.40,-524.45),(421.12,-521.26)]])
cars={'rh_sedan','veh_sedan','veh_suv','veh_van'}
outdated={'pole','wire','sneakers','rh_street_lamp','rh_street_lamp_dead'}
parking=[]
car_boxes=[]
hydrants=[]
for c in chunks.values():
    for name,items in c['inst'].items():
        if name not in outdated|cars|{'cwbar','hydrant'}:continue
        retained=[]
        for e in items:
            p=Point(e[:2])
            if not zone.contains(p):
                retained.append(e)
            elif name in cars:
                parking.append((name,e))
            elif name=='hydrant':
                hydrants.append(p)
            elif name=='cwbar' and (e[6]>.1 or not pavement.intersects(strip(*e[:4],e[5]/2,e[5]/2))):
                retained.append(e)
        c['inst'][name]=retained
    retained=[]
    for row in c['boxes']:
        x,z,t,w,h,d,y=row
        if zone.contains(Point(x,z)):
            if y==.15 and (w,h) in ((.32,9.2),(.34,6.6),(.36,.8)):continue
            if y==.02 and w>4 and h in (1.4,1.83,2.08):
                car_boxes.append(row)
                continue
        retained.append(row)
    c['boxes']=retained

centers=sh.STRtree([Point(b[:2]) for b in car_boxes])
fixtures=sh.STRtree([strip(x,z,t,w,d/2,d/2) for c in chunks.values() for x,z,t,w,h,d,y in c['boxes'] if h>.55])
placed=[]
def park_car(name,e,b):
    x,z,t,w,h,d,y=b
    p=Point(e[:2])
    pinned=close(anchors,p,.08)
    if not pinned:
        i,s,q,yaw,nx,nz=curb_frame(p)
        if p.distance(q)>4.3 or abs(math.cos(t-yaw))<.94:return
        t=yaw if math.cos(t-yaw)>0 else yaw+math.pi
        x,z=q.x+nx*(d/2+.16),q.y+nz*(d/2+.16)
    body=strip(x,z,t,w,d/2,d/2)
    if not pinned and (pavement.intersects(body) or close(blocked,body,.25) or close(reserve,body,.18)
                       or close(fixtures,body,.12) or any(body.distance(v)<.42 for v in placed)):return
    inst(name,x,z,t,*e[3:])
    box(x,z,t,w,h,d,y)
    inst('contact',x,z,t,w*1.32,1,d*1.52,.026)
    placed.append(body)
    stats['anchored_cars' if pinned else 'curb_parked']+=1
parking.sort(key=lambda v:not close(anchors,Point(v[1][:2]),.08))
matched=set()
for name,e in parking:
    p=Point(e[:2])
    j=centers.nearest(p)
    assert p.distance(centers.geometries[j])<.05 and j not in matched,(name,e,car_boxes[j])
    matched.add(j)
    park_car(name,e,car_boxes[j])
for j,row in enumerate(car_boxes):
    if j not in matched:box(*row)
parked=sh.STRtree(placed)

# Place poles from Street_Poles. SM fixtures are mounted beneath the El,
# while WP fixtures share the wooden utility pole with the overhead line.
signals=sh.STRtree([Point(x,z) for x,z,kind in survey['controls'] if kind=='Signalized'])
supports=[[] for p in bounds]
occupied=[]
def room(p):
    return (clear(p,.45) and not close(nearfront,p,3.3) and not close(reserve,p,.3)
            and not close(fixtures,p,.47) and not close(parked,p,.62)
            and not any(p.distance(other)<.88 for other in occupied))
for x,z,typ,lit,ft in survey['poles']:
    p=Point(x,z)
    if typ=='SM' and lit and avenue.distance(p)<6.45:
        inst('el_light',x,z,math.atan2(-world['el_frame']['t'][1],world['el_frame']['t'][0]),y=world.get('el_col_top',5.65)-.17)
        continue
    if typ not in ('WP','C20','C13','SLA','SLF','D30','MAP'):continue
    i,s,q,yaw,nx,nz=curb_frame(p)
    if not pavement.contains(p) or p.distance(q)<.3:
        if p.distance(q)>1.6:continue
        x,z=q.x-nx*.46,q.y-nz*.46
        p=Point(x,z)
    if not pavement.contains(p) or not room(p):continue
    if typ in ('C20','C13'):
        center_pt=signals.geometries[signals.nearest(p)]
        if p.distance(center_pt)>19 or center_pt.distance(Point(208,-149))<4:continue
        # The model's mast extends along local -X.
        inst('ka_signal_pole',x,z,yaw-math.pi*.5)
        box(x,z,0,.3,6.6,.3,.15)
    elif typ=='WP':
        inst('pole',x,z,yaw)
        box(x,z,0,.32,9.2,.32,.15)
        supports[i].append((s,x,z,yaw))
        if lit:inst('arm_light',x,z,yaw+math.pi*.5,y=.15+ft*.3048)
    elif lit:
        scale=(ft or 25)*.3048/6.3
        inst('rh_street_lamp',x,z,yaw+math.pi*.5,1,scale)
        box(x,z,0,.34,6.6*scale,.34,.15)
    else:continue
    occupied.append(p)
for group in supports:
    group.sort()
    for (_,x,z,t),(_,u,v,r) in zip(group,group[1:]+group[:1]):
        length=math.hypot(u-x,v-z)
        yaw=math.atan2(z-v,u-x)
        if 6<length<48 and min(math.cos(yaw-t),math.cos(yaw-r))>.91:
            inst('wire',(x+u)*.5,(z+v)*.5,yaw,length,1,1,8.49)
for p in hydrants:
    i,s,q,t,nx,nz=curb_frame(p)
    if p.distance(q)>3.6:continue
    x,z=q.x-.49*nx,q.y-.49*nz
    if not room(Point(x,z)):continue
    inst('hydrant',x,z,t)
    box(x,z,0,.36,.8,.36,.15)
    occupied.append(Point(x,z))

# Tree diameters from the municipal inventory. Keep pedestrian access clear.
obstacles=sh.STRtree([Point(e[0],e[1]) for c in chunks.values() for m,v in c['inst'].items()
                      if m in ('stoop','pole','hydrant','rh_street_lamp','ka_signal_pole') for e in v])
lots=sh.STRtree(bounds)
for x,z,dbh in ref['trees']:
    p=Point(x,z)
    if not close(lots,p,.34) or not clear(p,.28) or close(nearfront,p,3.15) or close(obstacles,p,.65):continue
    if park.contains(p) and p.distance(path)<.16:continue
    s=min(2.24,.86+.059*dbh)
    inst('tree',x,z,R.random()*6.28,s,s,s)
    inst('contact',x,z,0,3.7*s,1,3.6*s,.19)
    if not park.contains(p):inst('treepit',x,z,0,min(1,s),1,min(1,s),.171)
    box(x,z,0,.32*s,3*s,.32*s,.15)
# Seating and litter bins in pairs just outside the path.
for i in range(8):
    ang=math.pi*(i+.43)/4
    x,z=center.x+math.sin(ang)*17.6,center.y+math.cos(ang)*17.6
    if path.distance(Point(x,z))<.6:continue
    inst('seat',x,z,ang+math.pi,1,1,1,.19)
    box(x,z,ang+math.pi,1.85,.86,.6,.19)
    inst('rh_trash_can',x+math.cos(ang)*1.37,z-math.sin(ang)*1.37,ang)
    box(x+math.cos(ang)*1.37,z-math.sin(ang)*1.37,0,.56,.85,.56,.18)
# Distinct street blades on the closest existing posts at mapped intersections.
posts=[(x,z)for c in chunks.values()for model in ('pole','rh_street_lamp','ka_signal_pole')for x,z,*rest in c['inst'].get(model,[])]
posttree=sh.STRtree([Point(p) for p in posts])
used=set()
for i,(road,name) in enumerate(streets):
    for q in roads.query(road,predicate='intersects'):
        other,label=streets[q]
        if q<=i or name==label:continue
        pt=road.intersection(other)
        if pt.geom_type!='Point' or zone.distance(pt)>2:continue
        m=posttree.nearest(pt)
        x,z=posts[m]
        if pt.distance(Point(x,z))>18 or m in used:continue
        used.add(m)
        for k,(street,caption) in enumerate([(road,name),(other,label)]):
            a,b=street.coords[0],street.coords[-1]
            yaw=math.atan2(a[1]-b[1],b[0]-a[0])
            chunk(x,z).setdefault('blades',[]).append([x,z,round(yaw,4),caption.upper(),3.55-.38*k])
        stats['signed_junctions']+=1
# The previous El model ran its repeating supports straight across side street mouths.
# Drop both visible members and matching plinth colliders in the cartway.
el=world['el_frame']
exclude=[]
for c in chunks.values():
    for x,z,t,w,h,d,y in c['boxes']:
        if y!=0 or h!=1.4 or w!=1.1 or d!=1.1:continue
        pt=Point(x,z)
        cross=[j for j in roads.query(pt,predicate='dwithin',distance=5.8)
               if streets[j][1]!='Kensington Ave' and streets[j][0].distance(pt)<(5.75 if streets[j][1]=='Allegheny Ave' else 3.6)]
        if cross:exclude.append(pt)
if exclude:
    hits=sh.STRtree(exclude)
    for c in chunks.values():
        c['boxes']=[b for b in c['boxes']if not (b[6]==0 and b[4] in (1.4,5.6) and close(hits,Point(b[:2]),.05))]
    for p in exclude:
        x,z=p.x-el['a'][0],p.y-el['a'][1]
        layout.setdefault('open_spans',[]).append([round(x*axis[0]+z*axis[1],2) for axis in (el['t'],el['n'])])
stats['open_spans']=len(exclude)
# Remove inaccessible original lots' loose props from inside new buildings.

for c in chunks.values():
    for m,v in c['inst'].items():
        if m in ('rubble_wood','rubble_concrete','prop_trash_bags'):
            c['inst'][m]=[e for e in v if not close(blocked,Point(e[:2]),.25)]
    c['boxes']=[b for b in c['boxes'] if not (b[6]==.15 and b[4] in (.69,.87,1.13) and close(blocked,Point(b[:2]),.25))]
layout['city']=1
layout['counts']=dict(stats)
print(stats)
blob=json.dumps(layout,separators=(',',':'),allow_nan=False).encode('utf8')
Path('data/philadelphia.world').write_bytes(struct.pack('<I',len(blob))+gzip.compress(blob,compresslevel=4,mtime=0))
