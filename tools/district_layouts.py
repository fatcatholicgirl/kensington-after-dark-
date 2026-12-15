"""Rebuild repeated interiors without moving a street entrance or changing a lot.

Run python3 tools/district_layouts.py to update the data or pass --check to audit it.
No asset downloads or map regeneration are needed.
"""
import argparse
import json
from itertools import combinations
from pathlib import Path
from random import Random

import build_layouts as bl

DATA = Path(__file__).resolve().parents[1] / 'data'
SPECIAL = ('intel', 'sabotage', 'hvt', 'escort', 'defend')


def footprint(plan):
    # Normalize to the parcel, quantize to eighths and discard names, props and doors.
    return tuple(sorted((floor, *(round((x - plan['X0']) * 8 / plan['W']) for x in plan['rooms'][name][:2]),
                         *(round(z * 8 / plan['D']) for z in plan['rooms'][name][2:4]))
                        for name, floor in plan['room_f'].items()))


def partition(rng, lot, protected, count):
    """Split along either axis, leaving landings and squad entry space intact."""
    rooms = [lot]
    while len(rooms) < count:
        options = []
        for box in rooms:
            for axis in (0, 2):
                lower, upper = box[axis:axis+2]
                for fraction in (0.32, 0.4, 0.5, 0.6, 0.68):
                    cut = round(lower + fraction * (upper-lower), 2)
                    if min(cut-lower, upper-cut) < (2.72 if axis == 0 else 2.94):
                        continue
                    if any(bl.rect_overlap(box, rect) and rect[axis] < cut < rect[axis+1]
                           for rect in protected):
                        continue
                    options.append((box, axis, cut))
        if not options:
            break
        box, axis, cut = rng.choice(options)
        rooms.remove(box)
        left, right = list(box), list(box)
        left[axis+1], right[axis] = cut, cut
        rooms.extend((left, right))
    if len(rooms) < 3:
        raise bl.Bad('insufficient rooms')
    return rooms


def connect(rng, rooms):
    """Randomized spanning tree per floor with occasional shortcuts."""
    candidates = []
    for (a, u), (b, v) in combinations(rooms.items(), 2):
        for i, j in ((0, 2), (2, 0)):
            if u[i] != v[i+1] and v[i] != u[i+1]:
                continue
            low, high = max(u[j], v[j]), min(u[j+1], v[j+1])
            width = rng.choice((1.45, 1.75)) if high-low > 2.2 and rng.random() < .33 else 1.08
            margin = width * .5 + .2
            if high-low >= margin*2:
                ctr = round(rng.uniform(low+margin, high-margin), 2)
                candidates.append((a, b, 'arch' if width > 1.2 else 'door', ctr, width))
    rng.shuffle(candidates)
    group = {r:r for r in rooms}
    doors = []
    for edge in candidates:
        a, b = edge[:2]
        if group[a] != group[b]:
            group = {r:group[a] if g == group[b] else g for r, g in group.items()}
        elif rng.random() > .36:
            continue
        doors.append(edge)
    if len(set(group.values())) > 1:
        raise bl.Bad('disconnected floor')
    return doors


def garage_plan(rng, lot):
    # Keep a full-length service bay with smaller offices down one side, or
    # a wide workshop with a row of rooms behind it.
    left, right, rear, front = lot
    if front-rear < 12:
        # Compact corner lot: one deep bay behind two storefront rooms.
        split = round(rng.uniform(-4.4, -3.3), 2)
        x = round(rng.uniform(left+3.2, right-3.2), 2)
        return [(left, right, rear, split), (left, x, split, front), (x, right, split, front)]
    if rng.random() < .5:
        strip = round(rng.uniform(3.16, min(4.5, right-left-5.4)), 2)
        if rng.random() < .5:
            bay, offices = (left, right-strip, rear, front), (right-strip, right, rear, front)
        else:
            bay, offices = (left+strip, right, rear, front), (left, left+strip, rear, front)
    else:
        split = round(rear * rng.uniform(.50,.72), 2)
        bay, offices = (left, right, split, front), (left, right, rear, split)
    return [bay, *partition(rng, offices, [], rng.randint(3,4))]


def has_vehicle(plan):
    return any(prop[1] in ('car_lift', 'veh_sedan') for prop in plan['props'])


def redesign(old, seed):
    rng = Random(seed)
    spec = {k:old[k] for k in ('id', 'tier', 'W', 'D', 'floors', 'alley', 'name', 'desc')}
    kind = old['mission']
    floors = spec['floors']
    depth = spec['D']
    left, right = bl.X0, bl.X0 + spec['W']
    keep = {f:[] for f in floors}
    keep[0].append((left, .52, -2.7, 0))
    stairs = []
    sides = [left+.72, right-.72]
    rng.shuffle(sides)
    for lo, hi in zip(floors, floors[1:]):
        x = round(sides.pop(), 2)
        front = round(rng.uniform(-depth+5.72, -3.25), 2)
        back = round(front-3.75, 2)
        ends = [front, back]
        rng.shuffle(ends)
        stairs.append(dict(axis='z', c=x, a0=ends[0], a1=ends[1], lo=lo, hi=hi))
        for f in (lo, hi):
            keep[f].append((x-.64, x+.64, back-1.45, front+1.45))
    rooms, doors, levels = {}, [], {}
    for f in floors:
        lot = (left, right, -depth, 0)
        parts = garage_plan(rng, lot) if kind == 'chop_shop' else partition(rng, lot, keep[f], rng.randint(3, 6))
        layer = {'room%d'%i:r for i,r in enumerate(parts, start=len(rooms))}
        rooms.update(layer)
        levels.update({n:f for n in layer})
        doors.extend(connect(rng, layer))
    entry = next(n for n,r in rooms.items() if r[0] == left and r[3] == 0 and levels[n] == 0)
    def rear(f):
        choices = [n for n,r in rooms.items() if levels[n] == f and r[2] == -depth]
        n = rng.choice(choices)
        return n, round((rooms[n][0]+rooms[n][1])/2, 2)
    if kind == 'chop_shop' and depth < 12:
        # Put both customer doors along one aisle, away from the service lift.
        doors = [('room1', 'room0', 'arch', -1.1, 1.4),
                 ('room1', 'room2', 'door', -1.9, 1.08)]
    if old['plan']['fire']:
        n, x = rear(1)
        spec['fire'] = dict(room=n, f=1, xc=x, sdir=1 if x < 2.56 else -1)
    def area(n):
        a,b,c,d = rooms[n]
        return (b-a)*(d-c)
    upper = old['room_f'][old['stash_room']]
    if kind in SPECIAL:
        upper = 0 if kind == 'defend' else 1
    sites = [n for n in rooms if levels[n] == upper and n != entry]
    if kind == 'chop_shop':
        sites = [n for n in sites if n != 'room0']
    stash = max(sites, key=lambda n: rng.uniform(.5, 1.5)*area(n))
    decor = {-1:['base','stock','lab'], 0:['kitchen','dining','living','office','stock'],
             1:['office','bed','bed','living','bath']}
    types = {n:rng.choice(decor[f]) for n,f in levels.items()}
    types[entry] = {'bodega':'shop','chop_shop':'garage','stash_apt':'shop',
                    'defend':'shop'}.get(kind, rng.choice(['hall','living']))
    if kind == 'chop_shop':
        types['room0'] = 'garage'
    types[stash] = {'sabotage':'lab', 'escort':'bed', 'intel':'office', 'defend':'count',
                    'hvt':'office'}.get(kind,old['room_t'][old['stash_room']])
    guards = []
    posts = sorted(rooms, key=lambda n: (n == stash, n == entry, -rng.uniform(.4,1.5)*area(n)))
    for g in old['guards']:
        if g[1] == 'backalley':
            guards.append(('backalley',g[2],'lookout'))
        elif g[7]:
            guards.append((stash,g[2],'hvt'))
        else:
            guards.append((posts[0],g[2],*(['flank'] if g[8] else [])))
            posts.append(posts.pop(0))
    spec.update(rooms=[(n,levels[n],*r,types[n]) for n,r in rooms.items()], open=doors,
                guards=guards, stairs=stairs, stash=stash, backdoors=[rear(0)], cqb=1)
    if kind == 'chop_shop' and depth < 12:
        spec['backdoors'] = [('room0', -1.1)]
    bl.CREW = [len(guards)] * 5
    new = bl.build(spec)
    if kind == 'chop_shop' and not has_vehicle(new):
        raise bl.Bad('no space for a vehicle')
    new['mission'] = kind
    return new


def check(p):
    reached = {p['entry']}
    for _ in p['room_f']:
        for a,b,*_ in p['portals']:
            if a in p['room_f'] and b in p['room_f'] and (a in reached or b in reached):
                reached.update([a,b])
    assert reached == set(p['room_f']), (p['id'], 'requires exterior shortcut')
    assert p['stash_room'] in reached and p['hvt_room'] in reached
    assert p['id'] and sum(bool(g[7]) for g in p['guards']) == 1


def main(check_only):
    path = DATA / 'mission_layouts.json'
    mp = DATA / 'block_missions.json'
    blocks = json.loads(mp.read_text())
    records = {m['id']:m for block in blocks['blocks'].values() for m in block}
    layouts = json.loads(path.read_text())['layouts']
    houses = json.loads((DATA / 'raid_layouts.json').read_text())['layouts']
    used = set()
    changes = 0
    for key, p in [*houses.items(), *layouts.items()]:
        if footprint(p) in used or (p.get('mission') == 'chop_shop' and not has_vehicle(p)):
            if check_only or key in houses:
                raise ValueError('Repeated room geometry or missing service bay at '+key)
            print('Rebuilding', key, flush=True)
            last = 'duplicate geometry'
            for attempt in range(250):
                try:
                    candidate = redesign(p, key + '/district/' + str(attempt))
                    if footprint(candidate) not in used:
                        check(candidate)
                        break
                except bl.Bad as err:
                    last = str(err)
            else:
                raise ValueError((key,last))
            p = layouts[key] = candidate
            records[key]['lay_ver'] = p['ver']
            changes += 1
        check(p)
        used.add(footprint(p))
        if key in layouts:
            if p['mission'] in ('intel', 'sabotage'):
                for floor in ([0, 1] if p['mission'] == 'intel' else [0]):
                    assert any(floor == f and n not in (p['entry'], p['stash_room'])
                               for n, f in p['room_f'].items()), (key, 'no objective site')
            assert p['ver'] == records[key]['lay_ver'] and p['mission'] == records[key]['type'], key
    if changes:
        path.write_text(json.dumps({'layouts': layouts}, separators=(',',':')))
        mp.write_text(json.dumps(blocks, indent=1))
    print(f'{len(used)} distinct room arrangements, {changes} rebuilt. All rooms connected indoors.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    main(parser.parse_args().check)
