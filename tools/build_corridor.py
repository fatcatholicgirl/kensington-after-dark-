"""Rebuild lane paths and sign placements from game data. Requires Shapely 2.2."""
import collections
import gzip
import json
import math
from pathlib import Path

import shapely as sh
from shapely.ops import nearest_points, substring
from shapely import LineString, Point, Polygon

def read(name):
    return json.loads(Path(name).read_text())

world = read('data/world.json')
city = json.loads(gzip.decompress(Path('data/philadelphia.world').read_bytes()[4:]))
chunks = city['chunks']
region = Polygon(world['bounds'])
roads = collections.defaultdict(list)
for street in world['streets']:
    roads[street['name']].append(LineString(street['pts']))
roads = {name:sh.line_merge(sh.union_all(edges)) for name,edges in roads.items()}

def coordinates(lat,lon):
    lat0,lon0 = world['osm_origin_latlon']
    x,z = world['origin_offset']
    return (lon-lon0)*111320*math.cos(math.radians(lat0))-x, (lat0-lat)*110540-z

def outline(x,z,yaw,width,height,depth,y):
    c,s = math.cos(yaw), math.sin(yaw)
    return Polygon([(x+dx*c+dz*s,z-dx*s+dz*c) for dx in (-width/2,width/2)
                    for dz in (-depth/2,depth/2)]).convex_hull

def paths():
    # Search each street in the original OSM travel direction. In X east /
    # Z south coordinates positive offset_curve is the driver's right.
    obstructions = [Polygon(loop) for loop in city['curbs']]
    for chunk in chunks.values():
        for b in chunk['boxes']:
            if b[6]<2 and b[6]+b[4]>.24:
                obstructions.append(outline(*b))
    index = sh.STRtree(obstructions)
    ways = collections.defaultdict(list)
    for way in read('data/osm_kensington.json')['ways']:
        if len(way['pts'])<2 or not way['name']: continue
        name = way['name'].removeprefix('East ').replace(' Street',' St').replace(' Avenue',' Ave')
        ways[name].append((LineString([coordinates(*p) for p in way['pts']]),way['oneway']))
    lanes = []
    for name, road in roads.items():
        if not ways[name]: continue
        for stretch in sh.get_parts(road.intersection(region.buffer(36))):
            if stretch.length < 190: continue
            # Mixed streets can have a short one-way continuation at one end.
            # The through route must respect that segment.
            seg,one = max(ways[name],key=lambda r:r[0].intersection(stretch.buffer(.2)).length *
                          (100 if r[1] in ('yes','-1') else 1))
            a,b = (stretch.project(Point(p)) for p in (seg.coords[0],seg.coords[-1]))
            if (a>b) != (one=='-1'): stretch=stretch.reverse()
            two = name in ('Kensington Ave','Allegheny Ave','Frankford Ave','Tioga St','Clearfield St')
            for direction in range(2 if two else 1):
                line = stretch.reverse() if direction else stretch
                target = 1.95 if two else 0
                # Leave a continuous capsule of pavement clear for the whole
                # vehicle. Use the street centre where legal on narrow roads.
                offsets = ([1.95,1.65,2.25,1.38,2.55] if two else [0,.3,-.3,.6,-.6,.9,-.9,1.2,-1.2])
                points = []
                last=target
                for i in range(0,int(line.length),3):
                    p=line.interpolate(i)
                    u=line.interpolate(max(0,i-2))
                    v=line.interpolate(i+2)
                    angle=math.atan2(v.y-u.y,v.x-u.x)
                    choices=sorted(offsets,key=lambda j:abs(j-last)*.7+abs(j-target))
                    # The stopped K&A bus extends into the southbound lane. Ease
                    # across to pass it while keeping two disjoint swept widths.
                    if name=='Kensington Ave':
                        d=Point(218.157,-159.119).distance(p)
                        blend=max(0,min(1,(26-d)/15))
                        choices=[target+blend*(.72 if direction==0 else -2.03)] if blend else choices
                    for off in choices:
                        x,z=p.x-math.sin(angle)*off,p.y+math.cos(angle)*off
                        test=outline(x,z,-angle,6.1,1,2.24,0)
                        if len(index.query(test,predicate='intersects')): continue
                        if points and abs(off-last)>.45:continue
                        points.append((x,z))
                        last=off
                        break
                    else:
                        if len(points)>62: lanes.append((name,points))
                        points=[]
                        last=target
                if len(points)>62: lanes.append((name,points))
    result=[]
    for name,points in lanes:
        line = LineString(points).simplify(.06)
        # Sweep a slightly oversized van at half-metre intervals using the
        # same two-point tangent as the game. Trim blocked ends (hydrants,
        # projecting bumpers) before rounding the route to centimetres.
        start=0
        for i in range(math.ceil(line.length*2)+1):
            t=i*.5
            a=line.interpolate(max(0,t-2.4))
            b=line.interpolate(t+2.4)
            p=line.interpolate(t)
            vehicle=outline(p.x,p.y,math.atan2(a.y-b.y,b.x-a.x),5.52,2,2.08,0)
            if t<line.length and not len(index.query(vehicle,predicate='intersects')): continue
            end=min(line.length,t-3)
            if end-start>180:
                pts=substring(line,start,end).coords
                result.append(dict(name=name,points=[[round(x,2),round(z,2)] for x,z in pts]))
            start=t+3
    return result


def businesses():
    meta=read('data/facade_meta.json')
    # Only decorate ordinary street panels, never the protected mission shells.
    bays = [(key,i,row) for key,c in chunks.items() for i,row in enumerate(c.get('panels',[]))
            if row[9]==0 and row[8]==0 and 3.1<row[3]<12.6 and row[4]>3.7]
    index = sh.STRtree([Point(b[2][:2]) for b in bays])
    used = set()
    selected = []
    for addr,name,tag,kind,x,z in read('tools/kensington_shops.json'):
        road_name=addr.split(' ',1)[1].removeprefix('E ').title()
        if road_name not in roads: continue
        road=roads[road_name]
        site=Point(x,z)
        anchor=nearest_points(site,road)[1]
        best=22.
        choice=None
        for j in index.query(site,predicate='dwithin',distance=38):
            if j in used: continue
            key,i,row=bays[j]
            px,pz,yaw,width,h,cell,*_=row
            point=Point(px,pz)
            nearest=nearest_points(point,road)[1]
            if nearest.distance(point)>18 or nearest.distance(point)<2: continue
            if (px-nearest.x)*(x-anchor.x)+(pz-nearest.y)*(z-anchor.y)<=0:continue
            angle=math.sin(yaw)*(nearest.x-px)+math.cos(yaw)*(nearest.y-pz)
            if angle<nearest.distance(point)*.72:continue
            along=anchor.distance(nearest)
            if along>12:continue
            shop=meta[str(int(cell))]['kind']=='store'
            cost=along+.19*site.distance(point)+(0 if shop else 3.1)
            if cost<best:choice,best=j,cost
        if choice is None:continue
        used.add(choice)
        key,i,row=bays[choice]
        selected.append(dict(chunk=key,index=i,address=addr,title=name,sub=tag,kind=kind,front=row[:5]))
    return selected

if __name__=='__main__':
    lanes=paths()
    shops=businesses()
    print(len(lanes),'lanes',len(shops),'shops')
    Path('data/corridor.json').write_text(json.dumps(dict(lanes=lanes,shops=shops),ensure_ascii=False,indent=1)+'\n')
