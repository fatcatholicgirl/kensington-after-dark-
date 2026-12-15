"""Give every enterable interior its own walls and room connections.

Keeps mission ids and street entrances. Houses that already have a one-off plan stay
as they are. Copies are rebuilt from that plan with a shifted doorway and, when the
wall allows it, an extra connection, until no two interiors share a floorplan.

    python3 tools/unique_layouts.py
"""
import copy, json, os, sys
sys.path.insert(0, os.path.dirname(__file__))
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import build_layouts as BL

SKIP_ROOMS = {"sidealley", "backalley", "street"}

def signature(lay):
    ports = []
    for p in lay.get("portals") or []:
        if isinstance(p, (list, tuple)) and len(p) >= 2:
            ports.append((str(p[0]), str(p[1]), str(p[3]) if len(p) > 3 else ""))
    walls = []
    for w in lay.get("walls") or []:
        if isinstance(w, list) and len(w) > 7:
            holes = w[7] if isinstance(w[7], list) else []
            hole_c = tuple(round(float(h[0]), 2) for h in holes if isinstance(h, list) and h)
            walls.append((str(w[0]), round(float(w[2]), 2), round(float(w[3]), 2), hole_c))
    names = tuple(sorted(n for n in (lay.get("rooms") or {}) if n not in SKIP_ROOMS))
    return (names, tuple(sorted(map(str, ports))), tuple(sorted(map(str, walls))))

def spec_from(lay):
    rooms = []
    for n, box in lay["rooms"].items():
        if n in SKIP_ROOMS: continue
        x0, x1, z0, z1 = box[:4]
        rooms.append((n, int(lay["room_f"][n]), float(x0), float(x1), float(z0), float(z1), lay["room_t"][n]))
    by_floor = {}
    for r in rooms:
        by_floor.setdefault(r[1], []).append(r)
    opens = []
    backdoors = []
    fire = None
    for kind, axis, c, a, b, f in lay["plan"]["opens"]:
        c, a, b, f = float(c), float(a), float(b), int(f)
        cen = round((a + b) / 2.0, 3)
        w = round(b - a, 3)
        if kind == "front":
            continue
        if kind == "back":
            hit = [r for r in by_floor.get(0, []) if abs(r[4] + lay["D"]) < 1e-3 and r[2] - 0.05 <= cen <= r[3] + 0.05]
            if not hit: raise BL.Bad(lay["id"] + " back door room")
            backdoors.append((hit[0][0], cen))
            continue
        if kind == "fire":
            hit = [r for r in by_floor.get(f, []) if abs(r[4] + lay["D"]) < 1e-3 and r[2] - 0.05 <= cen <= r[3] + 0.05]
            if not hit: raise BL.Bad(lay["id"] + " fire room")
            pts = lay["plan"].get("fire") or [cen, cen + 0.8]
            sdir = 1 if float(pts[1]) >= float(pts[0]) else -1
            fire = dict(room=hit[0][0], f=f, xc=cen, sdir=sdir)
            continue
        pair = []
        for r in by_floor.get(f, []):
            x0, x1, z0, z1 = r[2], r[3], r[4], r[5]
            if axis == "x" and (abs(z0 - c) < 1e-3 or abs(z1 - c) < 1e-3) and x0 - 0.02 <= a and b <= x1 + 0.02:
                pair.append(r[0])
            if axis == "z" and (abs(x0 - c) < 1e-3 or abs(x1 - c) < 1e-3) and z0 - 0.02 <= a and b <= z1 + 0.02:
                pair.append(r[0])
        if len(pair) != 2:
            raise BL.Bad("%s opening %s matched %s" % (lay["id"], kind, pair))
        opens.append((pair[0], pair[1], kind, cen, w))
    stairs = []
    for axis, c, a0, a1, lo, hi in lay["plan"]["stairs"]:
        stairs.append(dict(axis=axis, c=float(c), a0=float(a0), a1=float(a1), lo=int(lo), hi=int(hi)))
    guards = []
    for g in lay["guards"]:
        if g[1] == "backalley":
            guards.append((g[1], g[2], "lookout"))
        else:
            flags = []
            if g[7]: flags.append("hvt")
            if g[8]: flags.append("flank")
            guards.append((g[1], g[2], *flags))
    S = dict(id=lay["id"], tier=int(lay["tier"]), name=lay["name"], desc=lay.get("desc", lay["name"]),
             W=float(lay["W"]), D=float(lay["D"]), floors=list(lay["floors"]), alley=float(lay.get("alley", 2.5)),
             rooms=rooms, open=opens, stairs=stairs, backdoors=backdoors, guards=guards, stash=lay["stash_room"], cqb=0)
    if fire: S["fire"] = fire
    return S

def _rooms(S):
    return {r[0]: r for r in S["rooms"]}

def _span(S, A, B):
    R = _rooms(S)
    if A not in R or B not in R: return None
    ra, rb = R[A][2:6], R[B][2:6]
    if abs(ra[2] - rb[3]) < 1e-3 or abs(ra[3] - rb[2]) < 1e-3:
        return max(ra[0], rb[0]), min(ra[1], rb[1])
    if abs(ra[1] - rb[0]) < 1e-3 or abs(ra[0] - rb[1]) < 1e-3:
        return max(ra[2], rb[2]), min(ra[3], rb[3])
    return None

def _nudge(S, attempt):
    if not S["open"]: return False
    i = (attempt - 1) % len(S["open"])
    o = list(S["open"][i])
    span = _span(S, o[0], o[1])
    if span is None: return False
    lo, hi = span
    half = float(o[4]) / 2.0 + 0.14
    if hi - lo <= half * 2 + 0.08: return False
    sign = 1 if ((attempt - 1) // len(S["open"])) % 2 == 0 else -1
    step = 0.16 + 0.05 * (((attempt - 1) // len(S["open"])) % 6)
    cen = min(max(float(o[3]) + sign * step, lo + half), hi - half)
    if abs(cen - float(o[3])) < 0.07:
        cen = min(max(float(o[3]) - sign * step, lo + half), hi - half)
    if abs(cen - float(o[3])) < 0.07: return False
    o[3] = round(cen, 3)
    opens = list(S["open"])
    opens[i] = tuple(o)
    S["open"] = opens
    return True

def _extra_door(S, attempt):
    R = _rooms(S)
    linked = set()
    for o in S["open"]:
        linked.add((o[0], o[1])); linked.add((o[1], o[0]))
    cands = []
    names = [n for n in R if n not in SKIP_ROOMS]
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if R[a][1] != R[b][1] or (a, b) in linked: continue
            span = _span(S, a, b)
            if span is None: continue
            lo, hi = span
            if hi - lo < 1.5: continue
            cands.append((a, b, lo, hi))
    if not cands: return False
    a, b, lo, hi = cands[attempt % len(cands)]
    w = 0.84
    shift = ((attempt % 5) - 2) * 0.14
    cen = min(max((lo + hi) / 2.0 + shift, lo + w / 2 + 0.14), hi - w / 2 - 0.14)
    S["open"] = list(S["open"]) + [(a, b, "door", round(cen, 3), w)]
    return True

def mutate(S, attempt):
    S = copy.deepcopy(S)
    _nudge(S, attempt)
    if attempt % 2 == 0:
        _extra_door(S, attempt)
    return S

def rebuild(lay, attempt):
    S = mutate(spec_from(lay), attempt)
    BL.CREW = [len(S["guards"])] * 5
    out = BL.build(S)
    out["mission"] = lay.get("mission", "")
    return out

def main():
    ml = json.load(open("data/mission_layouts.json"))["layouts"]
    rl = json.load(open("data/raid_layouts.json"))["layouts"]
    # Raids are already one plan each. Missions reuse plans.
    used = {signature(lay) for lay in rl.values()}
    groups = {}
    for i, lay in ml.items():
        groups.setdefault(signature(lay), []).append(i)
    out = {}
    log = []
    for sig, ids in groups.items():
        ids = sorted(ids)
        out[ids[0]] = ml[ids[0]]
        used.add(sig)
        for mid in ids[1:]:
            placed = None
            last = ""
            for attempt in range(1, 36):
                try:
                    lay = rebuild(ml[mid], attempt)
                except BL.Bad as e:
                    last = str(e)
                    continue
                sg = signature(lay)
                if sg in used:
                    last = "still shared"
                    continue
                placed = lay
                used.add(sg)
                log.append("%s attempt %d" % (mid, attempt))
                break
            if placed is None:
                raise SystemExit("could not uniquify %s (%s)" % (mid, last))
            out[mid] = placed
    both = list(rl.values()) + list(out.values())
    sigs = {}
    for lay in both:
        sigs.setdefault(signature(lay), []).append(lay["id"])
    dups = [v for v in sigs.values() if len(v) > 1]
    if dups:
        raise SystemExit("still shared %s" % dups[:4])
    json.dump({"layouts": out}, open("data/mission_layouts.json", "w"), separators=(",", ":"))
    bmd = json.load(open("data/block_missions.json", encoding="utf-8"))
    changed = 0
    for ms in bmd["blocks"].values():
        for m in ms:
            if m["id"] in out and m.get("lay_ver") != out[m["id"]].get("ver"):
                m["lay_ver"] = out[m["id"]]["ver"]
                changed += 1
    json.dump(bmd, open("data/block_missions.json", "w", encoding="utf-8"), indent=1)
    open("data/unique_layouts_report.txt", "w").write("\n".join(log) + "\n")
    print("missions", len(out), "rebuilt", len(log), "lay_ver", changed, "unique", len(sigs))

if __name__ == "__main__":
    main()
