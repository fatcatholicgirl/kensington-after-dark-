"""t108u BLOCK MISSIONS phase 1: 2-4 raid-style missions on every one of the 72 blocks -> data/block_missions.json
(+ the parametric interiors of the playable indoor types -> data/mission_layouts.json, compiled by build_layouts.build()).
Deterministic: same world -> same missions. Neighbouring blocks are steered away from the types already used next door.
run after build_raids.py:   python3 tools/build_missions.py"""
import json, math, random, hashlib, sys, os, copy
sys.path.insert(0, os.path.dirname(__file__))
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
exec(open('tools/build_strongholds.py').read().split("parcels =")[0])   # W, L, boxes, houses, clear(), box_d()
from shapely.geometry import Point, Polygon, LineString
import build_layouts as BL

parcels = {b['id']: [Polygon(pt) for pt in b.get('parts', [b['poly']]) if len(pt) > 2] for b in W['blocks']}
S = {s['id']: s for s in json.load(open('data/strongholds.json'))['strongholds']}
R = {r['id']: r for r in json.load(open('data/raids.json'))['raids']}
blocks = {b['id']: b for b in W['blocks']}
streets = [(s['name'], LineString(s['pts'])) for s in W['streets'] if len(s['pts']) > 1 and s.get('name')]
def street_of(p):
    q = Point(p); best = min(streets, key=lambda s: s[1].distance(q)); return best[0]

# ---------------------------------------------------------------- the 8 mission types
TYPES = {
 "rowhouse": dict(name="Row-house breach", live=True, tiers=[1, 5], marker="red door + red paper lantern",
     blurb="Hong Shing row house. Breach (charge + bang) or kick the front door, clear every floor, secure the stash."),
 "bodega": dict(name="Bodega front bust", live=True, tiers=[1, 5], marker="lit DELI GROCERY sign + green awning over a glass door",
     blurb="A corner store that sells more than hoagies. Hit the front door, clear the shop and the back, drop the store boss, take the register cash."),
 "hostage": dict(name="Hostage rescue", live=True, tiers=[2, 5], marker="white door, yellow tape across the stoop, flashing blue/white light bar on a sawhorse + up on a 3 m pole with a blue halo",
     blurb="They grabbed somebody off the block. You have a clock from the breach. Clear to the hostage and cut them loose. Don't hit the hostage."),
 "courier": dict(name="Courier car-stop", live=True, tiers=[1, 5], marker="Hong Shing car at the curb, amber hazards + orange roof beacon",
     blurb="A Hong Shing courier car makes a drop. Roll up, drop the bag man and his crew in the street, grab the package from the trunk."),
 "stash_apt": dict(name="Stash-apartment hit", live=True, tiers=[1, 5], marker="ROOMS FOR RENT sign + lit buzzer over a dark door, boarded window with a red X beside it",
     blurb="Walk-up apartment over a closed store. One narrow stair, the stash is upstairs and they WILL try to flush it."),
 "chop_shop": dict(name="Chop-shop raid", live=True, tiers=[2, 5], marker="D&R AUTO BODY sign + roll-up garage gate with a warm strip light beside a steel office door",
     blurb="Garage or warehouse stripping stolen cars. Wide open floor, lifts and parts racks for cover, crew with rifles."),
 "pursuit": dict(name="Lieutenant pursuit", live=True, tiers=[3, 5], marker="red lamp pole + red halo + NO LOITERING sign on a corner (he waits nearby)",
     blurb="A Hong Shing lieutenant bolts when you show up. Chase him through the alleys and over the rooftops before he's gone."),
 "trap_house": dict(name="Booby-trapped trap house", live=True, tiers=[2, 5], marker="plywood-boarded dark door + boarded windows with spray-painted red X's",
     blurb="Tripwires, rigged doors and dogs. Slow is smooth: check every doorway or eat a blast."),
}
ORDER = list(TYPES)
W_KIND = {   # how well each type fits a block kind
 "rowhouse":   dict(hostage=3.0, stash_apt=2.5, trap_house=3.0, courier=2.2, bodega=1.4, pursuit=2.0, chop_shop=0.4),
 "commercial": dict(bodega=4.0, stash_apt=3.0, courier=3.0, pursuit=2.0, hostage=1.6, trap_house=1.0, chop_shop=1.2),
 "industrial": dict(chop_shop=4.0, courier=3.0, pursuit=2.2, trap_house=1.6, hostage=1.4, bodega=0.6, stash_apt=0.6),
 "vacant":     dict(trap_house=3.0, pursuit=3.0, courier=3.0, chop_shop=1.0, hostage=1.0, bodega=0.3, stash_apt=0.3),
 "garage":     dict(chop_shop=5.0, courier=3.0, pursuit=1.5, trap_house=1.0, hostage=0.8, bodega=0.5, stash_apt=0.5),
}
COUNT = {1: [2], 2: [2, 3], 3: [3], 4: [3, 4], 5: [4]}
LIVE_NEW = ("bodega", "hostage", "courier")

def H(*a): return int(hashlib.sha1("|".join(map(str, a)).encode()).hexdigest()[:8], 16)

# ---------------------------------------------------------------- placement helpers
used_pts = []          # every door / car spot already taken (plus strongholds + red doors)
for s in S.values(): used_pts += [tuple(s['front'][:2]), tuple(s['anchor'])]
for r in R.values(): used_pts.append(tuple(r['door'][:2]))
def far_ok(p, r=14.0): return all(math.dist(p, q) >= r for q in used_pts)

def house_fronts(bid):
    out = []
    for h in houses:
        hp = (h[0], h[1])
        if not any(pg.buffer(0.8).contains(Point(hp)) for pg in parcels[bid]): continue
        f = (math.sin(h[2]), math.cos(h[2]))
        if not all(clear((hp[0] + f[0] * d, hp[1] + f[1] * d), 0.9) for d in (1.6, 3.0, 4.5)): continue
        sc = sum(clear((hp[0] + f[0] * d, hp[1] + f[1] * d), 1.4) for d in (2, 4, 6, 8))
        if sc < 2: continue
        out.append((sc, h, f))
    return out

def door_spot(bid, rnd):
    c = house_fronts(bid)
    rnd.shuffle(c)
    c.sort(key=lambda x: -x[0])
    for sc, h, f in c:
        side = (math.cos(h[2]), -math.sin(h[2])); off = -0.325 * h[3]
        dx, dz = h[0] + side[0] * off, h[1] + side[1] * off
        if far_ok((dx, dz)): return [round(dx, 2), round(dz, 2), round(h[2], 4)], h
    return None, None

def car_spot(bid, rnd):
    an = S[bid]['anchor'] if bid in S else blocks[bid]['c']
    c = house_fronts(bid)
    rnd.shuffle(c)
    cand = []
    for sc, h, f in c:
        for d in (5.0, 6.0, 7.0, 8.0):
            p = (h[0] + f[0] * d, h[1] + f[1] * d)
            side = (math.cos(h[2]), -math.sin(h[2]))
            ends = [(p[0] + side[0] * k, p[1] + side[1] * k) for k in (-2.4, 2.4)]
            if clear(p, 1.9) and all(clear(e, 1.2) for e in ends) and far_ok(p, 18.0) and math.dist(p, an) > 26.0:
                # crew stands on both sides of the car: room for them too
                ring = [(p[0] + f[0] * k, p[1] + f[1] * k) for k in (-2.6, 2.6)]
                if sum(clear(q, 0.7) for q in ring) >= 1:
                    cand.append((sc + (2 if d <= 6 else 0), p, h, f, d)); break
    if not cand:
        # no house front on the parcel: walk the parcel edge
        pg = max(parcels[bid], key=lambda q: q.area); cen = pg.centroid; ring = pg.exterior
        for k in range(48):
            q = ring.interpolate(k / 48, normalized=True)
            nx, nz = q.x - cen.x, q.y - cen.y; ln = math.hypot(nx, nz) or 1; f2 = (nx / ln, nz / ln)
            for d in (4.0, 6.0, 8.0):
                p = (q.x + f2[0] * d, q.y + f2[1] * d)
                ya = math.atan2(f2[0], f2[1]); side = (math.cos(ya), -math.sin(ya))
                ends = [(p[0] + side[0] * kk, p[1] + side[1] * kk) for kk in (-2.4, 2.4)]
                if clear(p, 1.9) and all(clear(e, 1.2) for e in ends) and far_ok(p, 18.0) and math.dist(p, an) > 26.0:
                    cand.append((0, p, [q.x, q.y, ya], f2, d)); break
    if not cand: return None
    cand.sort(key=lambda x: -x[0])
    _, p, h, f, d = cand[0]
    yaw = h[2] + (math.pi if rnd.random() < 0.5 else 0.0)     # parallel to the curb (vehicle length = local x, like the parked cars)
    return [round(p[0], 2), round(p[1], 2), round(yaw, 4)], [round(f[0], 3), round(f[1], 3)]

# ---------------------------------------------------------------- parametric interiors (build_layouts spec format)
X0 = -2.5
CREW_B = {1: 4, 2: 5, 3: 6, 4: 8, 5: 9}
CREW_H = {2: 6, 3: 7, 4: 8, 5: 10}
LOAD = {1: ["pistol"], 2: ["pistol", "pistol", "rusher"], 3: ["pistol", "rifleman", "rusher"], 4: ["rifleman", "rifleman", "rusher", "pistol"], 5: ["rifleman", "rifleman", "rusher"]}
LOADNAME = {1: "Glocks", 2: "Glocks + a couple of MP5s", 3: "mixed MP5s and Glocks", 4: "MP5s + a FAL or two", 5: "FALs and MP5s"}

def crew(rnd, tier, n, plan, hvt_room, lookout):
    """plan: list of rooms in fill order (repeat = more than one there). HVT is always 'heavy' in hvt_room."""
    g = [(hvt_room, "heavy", "hvt")]
    if lookout: g.append(("backalley", "pistol", "lookout"))
    i = 0
    while len(g) < n:
        rm = plan[i % len(plan)]; i += 1
        a = rnd.choice(LOAD[tier])
        fl = ("flank",) if (tier >= 3 and rnd.random() < 0.2) else ()
        g.append((rm, a) + fl)
    return g

def spec_bodega(mid, tier, rnd):
    arch = rnd.choice(["narrow", "corner", "basement"] if tier >= 2 else ["narrow", "basement", "narrow"])
    n = CREW_B[tier]
    lookout = tier >= 4 and rnd.random() < 0.7
    if arch == "narrow":
        Wd = rnd.choice([4.8, 5.0, 5.2, 5.4]); X1 = X0 + Wd; D = rnd.choice([12.4, 12.8, 13.2]); sx = X1 - 1.6
        rooms = [("shop", 0, X0, X1, -6.0, 0.0, "shop"), ("stock", 0, X0, sx, -D, -6.0, "stock"), ("stairs0", 0, sx, X1, -D, -6.0, "hall"),
                 ("apt", 1, X0, X1, -6.0, 0.0, "count"), ("back1", 1, X0, sx, -D, -6.0, "bed"), ("stairs1", 1, sx, X1, -D, -6.0, "hall")]
        opn = [("shop", "stock", "door", -1.2, 1.0, rnd.random() < 0.3), ("shop", "stairs0", "door", X1 - 0.8, 0.9, rnd.random() < 0.5),
               ("stairs1", "back1", "door", -D + 0.75, 0.9), ("back1", "apt", "door", -1.2, 0.9, rnd.random() < 0.4)]
        stairs = [dict(axis="z", c=X1 - 0.8, a0=-7.2, a1=-10.9, lo=0, hi=1)]
        back = [("stock", -1.0)]
        hv = rnd.choice(["apt", "stock"]); stash = "apt" if hv == "apt" else "stock"
        plan = ["shop", "shop", "stock", "back1", "apt", "stairs0", "shop", "back1"]
        name = "Narrow bodega + flat upstairs"; floors = [0, 1]
    elif arch == "corner":
        Wd = rnd.choice([7.6, 8.0, 8.4, 8.6]); X1 = X0 + Wd; D = 12.0
        dc = 2.0 + (X1 - 1.2 - 2.0) / 2
        rooms = [("shop", 0, X0, X1, -5.5, 0.0, "shop"), ("stock", 0, X0, 2.0, -D, -5.5, "stock"), ("stairs0", 0, 2.0, X1, -D, -5.5, "hall"),
                 ("count1", 1, X0, X1, -5.5, 0.0, "count"), ("office", 1, X0, 2.0, -D, -5.5, "office"), ("stairs1", 1, 2.0, X1, -D, -5.5, "hall")]
        opn = [("shop", "stock", "door", -0.5, 1.0), ("shop", "stairs0", "arch", dc, 1.2), ("stock", "stairs0", "door", -10.8, 0.9, True),
               ("stairs1", "count1", "door", dc, 1.0, rnd.random() < 0.5), ("stairs1", "office", "door", -11.3, 0.9)]
        stairs = [dict(axis="z", c=X1 - 0.6, a0=-6.7, a1=-10.4, lo=0, hi=1)]
        back = [("stock", -0.6)]
        hv = rnd.choice(["office", "count1"]); stash = rnd.choice(["stock", "count1"])
        plan = ["shop", "shop", "stock", "count1", "stairs0", "office", "shop", "count1", "stock"]
        name = "Corner deli, count room upstairs"; floors = [0, 1]
    else:
        Wd = rnd.choice([4.8, 5.0, 5.4, 5.6]); X1 = X0 + Wd; D = rnd.choice([12.0, 12.5])
        rooms = [("shop", 0, X0, X1, -6.5, 0.0, "shop"), ("stock", 0, X0, X1, -D, -6.5, "stock"),
                 ("cellar", -1, X0, X1, -D, -5.0, "base"), ("vault", -1, X0, X1, -5.0, 0.0, "count")]
        opn = [("shop", "stock", "door", 0.6, 1.0, rnd.random() < 0.4), ("cellar", "vault", "door", 0.6, 1.1, rnd.random() < 0.3)]
        stairs = [dict(axis="z", c=-1.9, a0=-10.9, a1=-7.5, lo=-1, hi=0)]
        back = [("stock", 1.0)]
        hv = "vault"; stash = "vault"
        plan = ["shop", "shop", "stock", "cellar", "shop", "stock", "cellar"]
        name = "Deli with a cellar count room"; floors = [-1, 0]
    g = crew(rnd, tier, n, plan, hv, lookout)
    return dict(id=mid, tier=tier, W=Wd, D=D, floors=floors, alley=2.5, name=name,
                desc="T%d bodega bust: %s, %d crew, boss in the %s" % (tier, name.lower(), n, hv),
                rooms=rooms, open=opn, stairs=stairs, backdoors=back, guards=g, stash=stash), arch, hv, stash

def spec_hostage(mid, tier, rnd):
    arch = rnd.choice(["corner", "shotgun", "trap"])
    n = CREW_H[tier]
    lookout = tier >= 3 and rnd.random() < 0.6
    if arch == "corner":
        Wd = rnd.choice([4.6, 4.8, 5.0, 5.2]); X1 = X0 + Wd; sx = X1 - 1.5
        rooms = [("front", 0, X0, X1, -5.5, 0.0, "living"), ("kitchen", 0, X0, X1, -10.0, -5.5, "kitchen"),
                 ("landing", 1, sx, X1, -10.0, 0.0, "hall"), ("fbed", 1, X0, sx, -6.6, 0.0, "bed"), ("bbed", 1, X0, sx, -10.0, -6.6, "bed")]
        opn = [("front", "kitchen", "arch", -1.2, 1.4), ("landing", "fbed", "door", -5.95, 0.9, rnd.random() < 0.3),
               ("landing", "bbed", "door", -8.6, 0.9, rnd.random() < 0.5)]
        stairs = [dict(axis="z", c=X1 - 0.65, a0=-1.5, a1=-5.2, lo=0, hi=1)]
        back = [("kitchen", 1.0)]; D = 10.0; floors = [0, 1]
        hr = rnd.choice(["fbed", "bbed", "bbed", "kitchen"])
        plan = ["front", "kitchen", "landing", "fbed", "bbed", "front", "kitchen", "fbed", "bbed"]
        name = "Two-storey corner house"
    elif arch == "shotgun":
        Wd = rnd.choice([4.4, 4.6, 4.8]); X1 = X0 + Wd; D = 13.0
        rooms = [("hall", 0, X0, -0.8, -4.5, 0.0, "hall"), ("parlor", 0, -0.8, X1, -4.5, 0.0, "living"),
                 ("dining", 0, X0, X1, -10.0, -4.5, "dining"), ("kitchen", 0, X0, X1, -13.0, -10.0, "kitchen"),
                 ("fbed", 1, X0, X1, -4.2, 0.0, "bed"), ("uphall", 1, X0, -0.3, -11.0, -4.2, "hall"),
                 ("midbed", 1, -0.3, X1, -8.6, -4.2, "bed"), ("bath", 1, -0.3, X1, -11.0, -8.6, "bath"), ("bbed", 1, X0, X1, -13.0, -11.0, "bed")]
        opn = [("hall", "parlor", "arch", -2.2, 1.4), ("hall", "dining", "arch", -1.7, 1.1), ("parlor", "dining", "arch", 0.7, 1.4),
               ("dining", "kitchen", "door", 0.2, 1.0, rnd.random() < 0.5), ("uphall", "fbed", "door", -1.4, 1.0), ("uphall", "midbed", "door", -5.0, 0.9),
               ("uphall", "bath", "door", -10.2, 0.9), ("uphall", "bbed", "door", -1.4, 1.0, rnd.random() < 0.3)]
        stairs = [dict(axis="z", c=-1.9, a0=-5.9, a1=-9.6, lo=0, hi=1)]
        back = [("kitchen", 0.9)]; floors = [0, 1]
        hr = rnd.choice(["bbed", "midbed", "kitchen", "fbed"])
        plan = ["hall", "parlor", "dining", "kitchen", "uphall", "midbed", "bbed", "fbed", "bath", "dining"]
        name = "Shotgun-hall row home"
    else:
        Wd = rnd.choice([5.0, 5.2, 5.4]); X1 = X0 + Wd; D = 12.5
        rooms = [("hall", 0, X0, -0.3, -6.5, 0.0, "hall"), ("living", 0, -0.3, X1, -6.5, 0.0, "living"), ("kitchen", 0, X0, X1, -D, -6.5, "kitchen"),
                 ("base", -1, X0, X1, -D, -5.0, "base"), ("cell", -1, X0, X1, -5.0, 0.0, "lab"),
                 ("bath", 1, X0, -0.3, -2.0, 0.0, "bath"), ("fbed", 1, -0.3, X1, -5.5, 0.0, "bed"), ("uphall", 1, X0, -0.3, -9.5, -2.0, "hall"),
                 ("midbed", 1, -0.3, X1, -9.5, -5.5, "bed"), ("bbed", 1, X0, X1, -D, -9.5, "bed")]
        opn = [("hall", "living", "arch", -1.4, 1.4), ("hall", "living", "arch", -4.6, 1.4), ("living", "kitchen", "arch", 1.3, 1.6),
               ("hall", "kitchen", "door", -0.9, 0.8, True), ("base", "cell", "door", 0.6, 1.1, rnd.random() < 0.3),
               ("uphall", "bath", "door", -0.9, 0.8), ("uphall", "fbed", "door", -3.4, 0.9), ("uphall", "midbed", "door", -7.4, 0.9, rnd.random() < 0.5),
               ("uphall", "bbed", "door", -1.4, 1.0), ("bath", "fbed", "door", -1.0, 0.8)]
        stairs = [dict(axis="z", c=-1.9, a0=-2.4, a1=-6.1, lo=0, hi=1), dict(axis="z", c=-1.9, a0=-10.9, a1=-7.5, lo=-1, hi=0)]
        back = [("kitchen", 1.2)]; floors = [-1, 0, 1]
        hr = rnd.choice(["cell", "cell", "midbed", "bbed"])
        plan = ["hall", "living", "kitchen", "base", "uphall", "fbed", "midbed", "bbed", "living", "base"]
        name = "Trap house with a cellar"
    g = crew(rnd, tier, n, [p for p in plan if p != hr] + [hr], hr, lookout)
    return dict(id=mid, tier=tier, W=Wd, D=D, floors=floors, alley=2.5, name=name,
                desc="T%d hostage rescue: %s, %d crew, hostage held in the %s" % (tier, name.lower(), n, hr),
                rooms=rooms, open=opn, stairs=stairs, backdoors=back, guards=g, stash=hr), arch, hr

def compile_spec(fn, mid, tier, seed):
    last = None
    for k in range(40):
        rnd = random.Random(seed * 131 + k)
        res = fn(mid, tier, rnd)
        S0 = res[0]
        BL.CREW = [len(S0["guards"])] * 5
        try:
            lay = BL.build(copy.deepcopy(S0))
            return lay, res, k
        except BL.Bad as e:
            last = str(e)
    raise SystemExit("could not build %s: %s" % (mid, last))


# ================================================================ t109u PHASE 2: stash apartment / chop shop / trap house / pursuit
CREW_S = {1: 4, 2: 5, 3: 6, 4: 7, 5: 8}
CREW_C = {2: 6, 3: 7, 4: 8, 5: 9}
CREW_T = {2: 5, 3: 6, 4: 7, 5: 8}
LOAD_C = {2: ["rifleman", "pistol", "rifleman"], 3: ["rifleman", "rifleman", "rusher"], 4: ["rifleman", "rifleman", "rifleman", "rusher"], 5: ["rifleman", "rifleman", "rifleman", "rusher"]}
FLUSH = {1: 90, 2: 80, 3: 72, 4: 66, 5: 60}

def spec_stash(mid, tier, rnd):
    """walk-up over a boarded store: 2 m entry hall + ONE stair, the flat upstairs, fire escape off the back kitchen"""
    Wd = rnd.choice([5.0, 5.2, 5.4, 5.6]); X1 = X0 + Wd; D = 12.5; hx = -0.5
    rooms = [("hall", 0, X0, hx, -9.9, 0.0, "hall"), ("store", 0, hx, X1, -6.0, 0.0, "shop"), ("stock", 0, hx, X1, -9.9, -6.0, "stock"),
             ("back", 0, X0, X1, -D, -9.9, "kitchen"),
             ("fbed", 1, X0, X1, -4.2, 0.0, "bed"), ("landing", 1, X0, hx, -D, -4.2, "hall"),
             ("living", 1, hx, X1, -8.6, -4.2, "living"), ("kitchen", 1, hx, X1, -D, -8.6, "kitchen")]
    opn = [("hall", "store", "door", -3.0, 0.9, rnd.random() < 0.3), ("store", "stock", "door", 1.3, 1.0, rnd.random() < 0.5),
           ("stock", "back", "door", 1.0, 0.9), ("landing", "fbed", "door", -1.5, 0.9), ("landing", "living", "door", -4.95, 0.9, rnd.random() < 0.4),
           ("landing", "kitchen", "door", -11.2, 0.9), ("living", "kitchen", "door", 1.2, 0.9, rnd.random() < 0.5)]
    stairs = [dict(axis="z", c=-1.5, a0=-5.9, a1=-9.6, lo=0, hi=1)]
    back = [("back", 1.6)]
    fire = dict(f=1, room="kitchen", xc=1.4, sdir=1.0)
    stash = rnd.choice(["kitchen", "living", "fbed"])
    n = CREW_S[tier]; lookout = tier >= 3 and rnd.random() < 0.6
    plan = ["store", "stock", "back", "landing", "fbed", "living", "kitchen", "store", "fbed", "back"]
    g = crew(rnd, tier, n, [p for p in plan if p != stash] + [stash], stash, lookout)
    name = "Walk-up over a boarded store"
    return dict(id=mid, tier=tier, W=Wd, D=D, floors=[0, 1], alley=2.5, name=name,
                desc="T%d stash apartment: %s, %d crew, stash in the %s" % (tier, name.lower(), n, stash),
                rooms=rooms, open=opn, stairs=stairs, backdoors=back, fire=fire, guards=g, stash=stash), "walkup", stash

def spec_chop(mid, tier, rnd):
    """one-floor garage: side office (front door) + gate bay + the big work bay with lifts, cars and parts racks"""
    arch = rnd.choice(["auto-body garage", "tire shop", "warehouse bay"])
    Wd = {"auto-body garage": rnd.choice([8.6, 9.0]), "tire shop": rnd.choice([8.2, 8.6]), "warehouse bay": rnd.choice([9.2, 9.6])}[arch]
    X1 = X0 + Wd; D = {"auto-body garage": 14.0, "tire shop": 13.0, "warehouse bay": 15.5}[arch]; ox = 1.2
    rooms = [("office", 0, X0, ox, -4.5, 0.0, "office"), ("gate", 0, ox, X1, -4.5, 0.0, "garage"), ("bay", 0, X0, X1, -D, -4.5, "garage")]
    opn = [("office", "gate", "door", -2.3, 0.9, rnd.random() < 0.5), ("office", "bay", "door", -0.4, 0.9),
           ("gate", "bay", "arch", (ox + X1) / 2, min(3.0, X1 - ox - 0.6))]
    back = [("bay", rnd.choice([0.0, 2.0, 3.5]))]
    n = CREW_C[tier]; lookout = tier >= 3 and rnd.random() < 0.7
    hv = rnd.choice(["office", "bay"])
    g = [(hv, "heavy", "hvt")]
    if lookout: g.append(("backalley", "pistol", "lookout"))
    plan = ["bay", "bay", "gate", "bay", "office", "bay", "gate", "bay"]
    i = 0
    while len(g) < n:
        g.append((plan[i % len(plan)], rnd.choice(LOAD_C[tier])) + (("flank",) if tier >= 3 and rnd.random() < 0.25 else ())); i += 1
    return dict(id=mid, tier=tier, W=Wd, D=D, floors=[0], alley=2.5, name="Chop shop (%s)" % arch,
                desc="T%d chop shop: %s, %d crew (rifles), VIN book in the office" % (tier, arch, n),
                rooms=rooms, open=opn, stairs=[], backdoors=back, guards=g, stash="office"), arch, hv

def spec_trap(mid, tier, rnd):
    """the hostage-house plans, a smaller crew (the traps + dogs do the rest), the cook + his stash in the back"""
    S0, arch, hr = spec_hostage(mid, 2 if tier < 2 else tier, rnd)
    n = CREW_T[tier]
    st = {"corner": rnd.choice(["bbed", "kitchen"]), "shotgun": rnd.choice(["kitchen", "bbed", "midbed"]), "trap": rnd.choice(["cell", "base", "bbed"])}[arch]
    plan = [r[0] for r in S0["rooms"] if r[0] != st]
    rnd.shuffle(plan)
    g = crew(rnd, tier, n, plan + [st], st, tier >= 3 and rnd.random() < 0.5)
    S0.update(guards=g, stash=st, tier=tier, name={"corner": "Rigged corner house", "shotgun": "Rigged shotgun row home", "trap": "Rigged trap house + cellar"}[arch],
              desc="T%d booby-trapped house: %d crew + dogs, stash in the %s" % (tier, n, st))
    return S0, arch, st

# ---------------------------------------------------------------- pursuit route: grid A* over open ground (alleys preferred on the alley run)
import heapq
def route_from(p0, rnd, prefer_alley, length=(95.0, 140.0)):
    G = 2.0
    def cell(p): return (int(round(p[0] / G)), int(round(p[1] / G)))
    def pt(c): return (c[0] * G, c[1] * G)
    cache = {}
    def ok(c):
        if c not in cache: cache[c] = clear(pt(c), 1.1)
        return cache[c]
    def cost(c):
        if not prefer_alley: return 1.0
        k = ('a',) + c
        if k not in cache: cache[k] = 0.55 if not clear(pt(c), 4.0) else 1.0      # tight between buildings = alley-ish
        return cache[k]
    # pick a goal: a clear point 95-140 m away, try a few headings
    for tries in range(24):
        a = rnd.random() * math.tau; L_ = rnd.uniform(*length)
        goal = (p0[0] + math.cos(a) * L_, p0[1] + math.sin(a) * L_)
        if not clear(goal, 2.4): continue
        s, gc = cell(p0), cell(goal)
        if not ok(s): continue
        openl = [(0.0, s)]; came = {s: None}; gs = {s: 0.0}; n = 0
        while openl and n < 9000:
            _, c = heapq.heappop(openl); n += 1
            if c == gc: break
            for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
                nb = (c[0] + dx, c[1] + dz)
                if not ok(nb): continue
                if dx and dz and not (ok((c[0] + dx, c[1])) and ok((c[0], c[1] + dz))): continue
                g2 = gs[c] + (1.414 if dx and dz else 1.0) * cost(nb)
                if g2 < gs.get(nb, 1e18):
                    gs[nb] = g2; came[nb] = c
                    heapq.heappush(openl, (g2 + math.dist(nb, gc) * 0.55, nb))
        if gc not in came: continue
        path = []; c = gc
        while c is not None: path.append(pt(c)); c = came[c]
        path.reverse()
        # string-pull: keep a point only where the straight line would cut a building
        out = [path[0]]; i = 0
        while i < len(path) - 1:
            j = len(path) - 1
            while j > i + 1:
                a0, b0 = out[-1], path[j]; segs = max(2, int(math.dist(a0, b0) / 1.0))
                if all(clear((a0[0] + (b0[0] - a0[0]) * k / segs, a0[1] + (b0[1] - a0[1]) * k / segs), 0.9) for k in range(segs + 1)): break
                j -= 1
            out.append(path[j]); i = j
        tot = sum(math.dist(out[k], out[k + 1]) for k in range(len(out) - 1))
        if tot < 70.0: continue
        return [[round(q[0], 2), round(q[1], 2)] for q in out], round(tot, 1)
    return None, 0.0

def roof_span(route, rnd):
    """rooftop run: the longest straight leg >= 22 m gets a 3.2 m scaffold-and-roof deck with stairs up / down"""
    best = None
    for k in range(1, len(route) - 1):
        a, b = route[k], route[k + 1]; L_ = math.dist(a, b)
        if L_ >= 22.0 and (best is None or L_ > best[2]): best = (k, k + 1, L_)
    if best is None: return None
    a, b = route[best[0]], route[best[1]]; L_ = best[2]
    u = ((b[0] - a[0]) / L_, (b[1] - a[1]) / L_)
    s0 = rnd.uniform(1.0, max(1.0, L_ - 21.0)); dl = min(L_ - s0 - 0.5, rnd.uniform(18.0, 24.0))
    p = (a[0] + u[0] * s0, a[1] + u[1] * s0); q = (a[0] + u[0] * (s0 + dl), a[1] + u[1] * (s0 + dl))
    # the deck needs 2.6 m of clear width all along
    segs = int(dl)
    if not all(clear((p[0] + u[0] * k, p[1] + u[1] * k), 1.4) for k in range(segs + 1)): return None
    return dict(a=[round(p[0], 2), round(p[1], 2)], b=[round(q[0], 2), round(q[1], 2)], h=3.2, w=2.6, ramp=7.0)

# ---------------------------------------------------------------- assign types per block (neighbour-aware)
order = sorted(blocks, key=lambda b: (blocks[b]['c'][0] + blocks[b]['c'][1] * 0.37))
assigned = {}
def neigh(bid):
    c = blocks[bid]['c']
    return [o for o in blocks if o != bid and math.dist(c, blocks[o]['c']) < 170.0]
FALLBACK = []
DEFER = []           # t109u phase 2 types: placed in a 2nd pass so phase-1 doors / cars never move
out_blocks = {}; layouts = {}; stats = {t: 0 for t in ORDER}; live_n = {t: 0 for t in ORDER}
for bid in order:
    b = blocks[bid]; t = int(b['tier']); kind = b['kind']
    rnd = random.Random(H("kad-missions", bid))
    n = rnd.choice(COUNT[t])
    types = []
    if bid in R: types.append("rowhouse")
    nb = neigh(bid)
    def wt(ty):
        if ty == "rowhouse": return 0.0
        lo, hi = TYPES[ty]['tiers']
        if not (lo <= t <= hi): return 0.0
        w = W_KIND.get(kind, W_KIND['rowhouse']).get(ty, 0.5)
        for o in nb:
            if ty in assigned.get(o, []): w *= 0.45
            if assigned.get(o, [None])[0] == ty: w *= 0.5
        return w
    # at least one type that is playable today on every block
    base = list(types)
    for attempt in range(8):
      types = list(base)
      while len(types) < n:
        need_live = not any(x in LIVE_NEW for x in types)
        pool = [ty for ty in ORDER if ty not in types and wt(ty) > 0 and (ty in LIVE_NEW or not need_live)]
        if not pool: break
        tot = sum(wt(x) for x in pool); r = rnd.random() * tot
        for ty in pool:
            r -= wt(ty)
            if r <= 0: break
        types.append(ty)
      if not any(sorted(assigned.get(o, [])) == sorted(types) for o in nb): break
    assigned[bid] = types
    ms = []
    for k, ty in enumerate(types):
        mid = "%s-%s" % (bid, "ABCD"[k])
        m = dict(id=mid, block=bid, type=ty, tier=t, live=TYPES[ty]['live'], district=b.get('district', ''))
        seed = H(mid, ty)
        mr = random.Random(seed)
        if ty == "rowhouse":
            r0 = R[bid]
            m.update(door=r0['door'], building=r0.get('layout', 'row house'), entry="front door (breach charge + bang, or kick)",
                     crew=[8, 10, 12, 15, 18][t - 1], loadout=LOADNAME[t], objective="Clear the house, drop the HVT, secure the stash",
                     street=street_of(r0['door'][:2]), note="existing unique house (t92u layout)")
        elif ty in ("bodega", "hostage"):
            door, h = door_spot(bid, mr)
            if door is None:
                m['live'] = False; m['note'] = "no free house front on this block - design only"
            else:
                used_pts.append(tuple(door[:2]))
                if ty == "bodega":
                    lay, res, tries = compile_spec(spec_bodega, mid, t, seed)
                    S0, arch, hv, stash = res
                    m.update(building=S0['name'], entry="glass front door (breach + bang, or kick)", crew=len(S0['guards']), loadout=LOADNAME[t],
                             objective="Drop the store boss (%s) and take the register cash (%s)" % (hv, stash), arch=arch)
                else:
                    lay, res, tries = compile_spec(spec_hostage, mid, t, seed)
                    S0, arch, hr = res
                    tm = {2: 180, 3: 165, 4: 150, 5: 135}[t]
                    m.update(building=S0['name'], entry="front door (breach + bang, or kick)", crew=len(S0['guards']), loadout=LOADNAME[t],
                             objective="Free the hostage in the %s within %d s of the breach - don't hit the hostage" % (hr, tm), timer=tm, arch=arch,
                             hostage_model=mr.choice(["cit_commuter", "cit_corner", "afl_oldwoman", "afl_flannel", "afl_puffer"]))
                lay['mission'] = ty
                layouts[mid] = lay
                m.update(door=door, wall=mr.choice(['wp_green', 'wp_rose', 'wp_cream']), lay_ver=lay['ver'], street=street_of(door[:2]))
        elif ty == "courier":
            cs = car_spot(bid, mr)
            if cs is None:
                m['live'] = False; m['note'] = "no clear curb on this block - design only"
            else:
                car, f = cs
                used_pts.append(tuple(car[:2]))
                nc = {1: 3, 2: 4, 3: 5, 4: 6, 5: 7}[t]
                veh = mr.choice(["veh_sedan", "veh_suv", "veh_van"] if t >= 3 else ["veh_sedan", "veh_sedan", "veh_suv"])
                stop = mr.choice(["double-parked drop", "curbside hand-off", "idling at the corner"])
                arch = ["heavy"] + [mr.choice(LOAD[t]) for _ in range(nc - 1)]
                m.update(car=car, out=f, vehicle=veh, building=stop, entry="street approach - start shooting or get spotted",
                         crew=nc, crew_arch=arch, loadout=LOADNAME[t], objective="Drop the bag man + crew, grab the package from the trunk",
                         street=street_of(car[:2]))
        else:
            DEFER.append((bid, k, m, seed))
            m.update(building={"stash_apt": "walk-up over a store", "chop_shop": mr.choice(["auto-body garage", "tire shop", "warehouse bay"]),
                               "pursuit": mr.choice(["alley run", "rooftop run", "under-the-El run"]), "trap_house": "boarded row house"}[ty],
                     crew={1: 4, 2: 5, 3: 7, 4: 8, 5: 10}[t], loadout=LOADNAME[t],
                     objective={"stash_apt": "Get upstairs before they flush the stash", "chop_shop": "Clear the bay, tag the stolen cars",
                                "pursuit": "Catch the lieutenant before he reaches his ride", "trap_house": "Disarm the traps, clear the house"}[ty],
                     entry={"stash_apt": "buzzer door, narrow stair", "chop_shop": "roll-up gate or the side office door",
                            "pursuit": "he runs, you follow", "trap_house": "front door or a board-up window"}[ty],
                     note="phase 2 (design only)", live=False)
        ms.append(m)
    out_blocks[bid] = ms
    if not any(m['live'] and m['type'] in LIVE_NEW for m in ms):
        FALLBACK.append(bid)

# blocks whose playable pick could not be placed: swap the failed one for a courier stop (any curb will do)
for bid in FALLBACK:
    t = int(blocks[bid]['tier']); ms = out_blocks[bid]
    k = next(i for i, m in enumerate(ms) if m['type'] in LIVE_NEW or not m['live'] or i == len(ms) - 1)
    mid = ms[k]['id']; mr = random.Random(H(mid, "courier-fb"))
    cs = car_spot(bid, mr)
    if cs:
        car, f = cs; used_pts.append(tuple(car[:2]))
        nc = {1: 3, 2: 4, 3: 5, 4: 6, 5: 7}[t]
        ms[k] = dict(id=mid, block=bid, type="courier", tier=t, live=True, district=blocks[bid].get('district', ''), car=car, out=f,
                     vehicle="veh_sedan", building="curbside hand-off", entry="street approach - start shooting or get spotted", crew=nc,
                     crew_arch=["heavy"] + [mr.choice(LOAD[t]) for _ in range(nc - 1)], loadout=LOADNAME[t],
                     objective="Drop the bag man + crew, grab the package from the trunk", street=street_of(car[:2]), note="fallback (no free house front)")
        assigned[bid][k] = "courier"
    print("fallback", bid, "->", ms[k]['type'], ms[k]['live'])

# ---------------------------------------------------------------- t109u 2nd pass: place + compile the phase-2 types
for (bid, k, m, seed) in DEFER:
    ty = m['type']; t = int(m['tier']); mr = random.Random(H(m['id'], ty, "p2"))
    if ty in ("stash_apt", "chop_shop", "trap_house"):
        door, h = door_spot(bid, mr)
        if door is None:
            m['note'] = "no free house front on this block - design only"; continue
        used_pts.append(tuple(door[:2]))
        if ty == "stash_apt":
            lay, res, tries = compile_spec(spec_stash, m['id'], t, seed)
            S0, arch, st = res
            m.update(building=S0['name'], entry="buzzer door (front), back door or the fire escape", crew=len(S0['guards']), loadout=LOADNAME[t],
                     objective="Get to the stash (%s) before they flush it - %d s from the breach" % (st, FLUSH[t]), timer=FLUSH[t], arch=arch)
        elif ty == "chop_shop":
            lay, res, tries = compile_spec(spec_chop, m['id'], t, seed)
            S0, arch, hv = res
            m.update(building=S0['name'], entry="office door (front) or the back door", crew=len(S0['guards']), loadout="rifles - " + LOADNAME[t],
                     objective="Clear the bay, drop the shop boss (%s), grab the VIN book (office)" % hv, arch=arch)
        else:
            lay, res, tries = compile_spec(spec_trap, m['id'], t, seed)
            S0, arch, st = res
            nw = {2: 2, 3: 3, 4: 3, 5: 4}[t]; nd = {2: 1, 3: 1, 4: 2, 5: 3}[t]; ng = {2: 1, 3: 2, 4: 2, 5: 3}[t]
            m.update(building=S0['name'], entry="front door or the back door", crew=len(S0['guards']), loadout=LOADNAME[t],
                     objective="Cut the tripwires, check the doors, clear the house, take the stash (%s)" % st, arch=arch,
                     traps=dict(wires=nw, doors=nd, dogs=ng))
        lay['mission'] = ty
        layouts[m['id']] = lay
        m.update(door=door, wall=mr.choice(['wp_green', 'wp_rose', 'wp_cream']), lay_ver=lay['ver'], street=street_of(door[:2]),
                 live=True, note="phase 2")
    elif ty == "pursuit":
        door, h = door_spot(bid, mr)
        if door is None:
            m['note'] = "no free corner on this block - design only"; continue
        f = (math.sin(door[2]), math.cos(door[2]))
        start = (door[0] + f[0] * 3.0, door[1] + f[1] * 3.0)
        variant = mr.choice(["alley run", "rooftop run", "alley run", "rooftop run", "under-the-El run"])
        rt, ln = route_from(start, mr, variant != "rooftop run")
        if rt is None:
            m['note'] = "no clear escape route - design only"; continue
        roof = roof_span(rt, mr) if variant == "rooftop run" else None
        if variant == "rooftop run" and roof is None: variant = "alley run"
        used_pts.append(tuple(door[:2]))
        end = rt[-1]; prev = rt[-2]; ya = math.atan2(end[1] - prev[1], end[0] - prev[0])
        nc = {3: 3, 4: 4, 5: 5}[t]
        m.update(door=door, start=[round(start[0], 2), round(start[1], 2)], route=rt, route_len=ln, roof=roof,
                 ride=[end[0], end[1], round(-ya, 4)], building=variant, entry="he runs, you follow", crew=nc,
                 crew_arch=[mr.choice(LOAD[t]) for _ in range(nc)], loadout=LOADNAME[t],
                 objective="Drop or tackle the lieutenant before he reaches his ride (%d m run)" % int(ln),
                 street=street_of(door[:2]), live=True, note="phase 2")
    for kk in ("note",):
        pass

for bid, ms in out_blocks.items():
    for m in ms:
        stats[m['type']] += 1
        if m['live']: live_n[m['type']] += 1
# neighbour variety check: how many adjacent pairs share the exact same type set
same = sum(1 for a in blocks for o in neigh(a) if a < o and sorted(assigned[a]) == sorted(assigned[o]))
pairs = sum(1 for a in blocks for o in neigh(a) if a < o)
print("missions per type:", stats)
print("playable now:", {k: v for k, v in live_n.items() if v})
print("total missions %d on %d blocks; neighbour pairs with an identical mix: %d / %d" % (sum(stats.values()), len(out_blocks), same, pairs))
types_out = {k: {kk: vv for kk, vv in v.items()} for k, v in TYPES.items()}
json.dump({"version": 1, "types": types_out, "blocks": {k: out_blocks[k] for k in sorted(out_blocks)}}, open('data/block_missions.json', 'w'), indent=1)
json.dump({"layouts": layouts}, open('data/mission_layouts.json', 'w'), separators=(",", ":"))
print("wrote data/block_missions.json", os.path.getsize('data/block_missions.json'), "data/mission_layouts.json", os.path.getsize('data/mission_layouts.json'), "layouts", len(layouts))
