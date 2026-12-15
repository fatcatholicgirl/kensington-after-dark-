"""t160u SPACIOUS + CQB pass for every enterable house (10 raid houses + every block-mission interior).
- rebuilds each house's floor plan wider / deeper (as far as its real block allows, see fit_check.py: the footprint may
  only overlap same-row neighbours whose facades world.gd redraws unchanged, and must stay inside its block),
- rooms scale with the house; doors / stairs near a wall keep their distance to that wall, arches grow a little,
- turns on the CQB cover pass in build_layouts (spec key "cqb"),
- K-063 (the old hand-built AF-5 house) gets a real compiled floor plan so it can be widened like the rest.
Mission specs are reproduced exactly from build_missions.py (same seed + retry index, matched on the saved lay_ver), so
doors, crews, objectives and courier cars do not move; only lay_ver changes in block_missions.json.
run:  python tools/spacious_layouts.py            (writes data/raid_layouts.json, mission_layouts.json, block_missions.json)
"""
import json, math, random, hashlib, sys, os, copy
sys.path.insert(0, os.path.dirname(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)
import build_layouts as BL
import fit_check as FC
from layout_specs import SPECS, X0

# ---------------------------------------------------------------- mission spec functions (no placement run)
src = open('tools/build_missions.py', encoding='utf-8').read()
cut = src.index("FALLBACK = []")
MG = {"__file__": os.path.abspath('tools/build_missions.py'), "__name__": "bm_specs"}
exec(compile(src[:cut], 'build_missions.py', 'exec'), MG)
FN = {"bodega": MG["spec_bodega"], "stash_apt": MG["spec_stash"], "chop_shop": MG["spec_chop"], "trap_house": MG["spec_trap"]}

def ver_of(S): return "v2-" + hashlib.sha1(json.dumps(S, sort_keys=True).encode()).hexdigest()[:8]

def mission_spec(m):
    seed = MG["H"](m['id'], m['type'])
    for k in range(40):
        res = FN[m['type']](m['id'], int(m['tier']), random.Random(seed * 131 + k))
        if ver_of(res[0]) == m['lay_ver']: return res[0]
    return None

# ---------------------------------------------------------------- K-063: compiled replacement for the hand-built house
K063 = dict(id="K-063", tier=5, W=9.6, D=15.5, floors=[-1, 0, 1], alley=2.5, barricade=True,
  fire=dict(room="bbed", f=1, xc=1.0, sdir=1),
  name="Hagert St breach house", desc="T5 the E. Hagert St house, rebuilt wide: hall + front room, kitchen, back room, House B knocked through, basement stash, four bedrooms",
  rooms=[("hall", 0, -2.5, -0.3, -6.5, 0.0, "hall"), ("front", 0, -0.3, 3.4, -6.5, 0.0, "living"), ("kitchen", 0, -2.5, 3.4, -11.5, -6.5, "kitchen"),
         ("back", 0, -2.5, 3.4, -15.5, -11.5, "dining"), ("twin", 0, 3.4, 7.1, -15.5, 0.0, "count"),
         ("base", -1, -2.5, 7.1, -15.5, -5.0, "base"), ("stash", -1, -2.5, 7.1, -5.0, 0.0, "lab"),
         ("bath", 1, -2.5, -0.3, -2.0, 0.0, "bath"), ("fbed", 1, -0.3, 3.4, -5.5, 0.0, "bed"), ("uphall", 1, -2.5, -0.3, -12.0, -2.0, "hall"),
         ("midbed", 1, -0.3, 3.4, -9.0, -5.5, "bed"), ("bed2", 1, -0.3, 3.4, -12.0, -9.0, "bed"), ("bbed", 1, -2.5, 3.4, -15.5, -12.0, "bed"),
         ("sbed", 1, 3.4, 7.1, -15.5, 0.0, "bed")],
  open=[("hall", "front", "arch", -1.4, 1.4), ("hall", "front", "arch", -4.6, 1.4), ("front", "kitchen", "arch", 1.5, 1.6),
        ("hall", "kitchen", "door", -0.9, 0.8, True), ("kitchen", "back", "door", 1.0, 1.0), ("front", "twin", "hole", -3.4, 1.3),
        ("back", "twin", "door", -13.5, 1.0), ("base", "stash", "door", 0.6, 1.1),
        ("uphall", "bath", "door", -0.9, 0.8), ("uphall", "fbed", "door", -3.4, 0.9), ("uphall", "midbed", "door", -7.4, 0.9, True),
        ("uphall", "bed2", "door", -10.5, 0.9), ("uphall", "bbed", "door", -1.4, 1.0), ("bath", "fbed", "door", -1.0, 0.8),
        ("midbed", "sbed", "door", -7.0, 0.9), ("bbed", "sbed", "door", -13.8, 0.9)],
  stairs=[dict(axis="z", c=-1.9, a0=-2.4, a1=-6.1, lo=0, hi=1), dict(axis="z", c=-1.9, a0=-10.9, a1=-7.5, lo=-1, hi=0)],
  backdoors=[("back", 1.0)],
  guards=[("hall", "pistol"), ("front", "rifleman"), ("front", "rusher"), ("twin", "rifleman"), ("twin", "pistol", "flank"), ("kitchen", "pistol"),
          ("back", "rifleman"), ("back", "rusher"), ("uphall", "pistol"), ("fbed", "rifleman"), ("midbed", "pistol"), ("bed2", "rifleman"),
          ("bbed", "rifleman"), ("sbed", "rifleman"), ("sbed", "rusher"), ("base", "rifleman"), ("stash", "heavy", "hvt"), ("backalley", "pistol", "lookout")],
  stash="stash")

# ---------------------------------------------------------------- the transform
def anchor(v, lo, hi, lo2, hi2, keep=1.5):
    if v - lo <= keep: return lo2 + (v - lo)
    if hi - v <= keep: return hi2 - (hi - v)
    return lo2 + (v - lo) * (hi2 - lo2) / (hi - lo)

def spacious(S, Wn, Dn, cqb):
    S = copy.deepcopy(S)
    kx = Wn / S["W"]; kz = Dn / S["D"]
    sx = lambda x: round(X0 + (x - X0) * kx, 3)
    if kz < 1.0:
        # shrinking (footprint reached into the next street): keep the front half as it is, squeeze only the back half,
        # so the small front rooms (office / stash room) keep their size
        h = S["D"] / 2.0; kb = (Dn - h) / h
        sz = lambda z: round(z if z >= -h else -h + (z + h) * kb, 3)
    else:
        sz = lambda z: round(z * kz, 3)
    old = {r[0]: r for r in S["rooms"]}
    S["rooms"] = [(n, f, sx(x0), sx(x1), sz(zb), sz(zf), t) for (n, f, x0, x1, zb, zf, t) in S["rooms"]]
    new = {r[0]: r for r in S["rooms"]}
    def shared(a, b, R):
        ra = R[a][2:6]; rb = R[b][2:6]
        if abs(ra[2] - rb[3]) < 1e-6 or abs(ra[3] - rb[2]) < 1e-6: return "x", max(ra[0], rb[0]), min(ra[1], rb[1])
        return "z", max(ra[2], rb[2]), min(ra[3], rb[3])
    opn = []
    for o in S["open"]:
        A, B, kind, cen, w = o[:5]
        ax, lo, hi = shared(A, B, old); _, lo2, hi2 = shared(A, B, new)
        c2 = anchor(cen, lo, hi, lo2, hi2)
        if kind in ("arch", "hole"): w = round(min(w * min(1.35, math.sqrt(kx if ax == "x" else kz)), hi2 - lo2 - 0.5), 2)
        c2 = min(max(c2, lo2 + 0.13 + w / 2), hi2 - 0.13 - w / 2)
        opn.append((A, B, kind, round(c2, 3), w) + tuple(o[5:]))
    S["open"] = opn
    st2 = []
    for s in S["stairs"]:
        s = dict(s)
        ax = s["axis"]; lo_f = s["lo"]
        mid = (s["a0"] + s["a1"]) / 2
        # the lower room the stair stands in
        rn = None
        for (n, f, x0, x1, zb, zf, t) in old.values():
            px, pz = (s["c"], mid) if ax == "z" else (mid, s["c"])
            if f == lo_f and x0 - 1e-6 <= px <= x1 + 1e-6 and zb - 1e-6 <= pz <= zf + 1e-6: rn = n; break
        o_ = old[rn]; n_ = new[rn]
        if ax == "z":
            s["c"] = round(anchor(s["c"], o_[2], o_[3], n_[2], n_[3]), 3)
            m2 = anchor(mid, o_[4], o_[5], n_[4], n_[5])
        else:
            s["c"] = round(anchor(s["c"], o_[4], o_[5], n_[4], n_[5]), 3)
            m2 = anchor(mid, o_[2], o_[3], n_[2], n_[3])
        s["a0"] = round(s["a0"] + m2 - mid, 3); s["a1"] = round(s["a1"] + m2 - mid, 3)
        st2.append(s)
    S["stairs"] = st2
    S["backdoors"] = [(rn, round(anchor(xc, old[rn][2], old[rn][3], new[rn][2], new[rn][3]), 3)) for (rn, xc) in S.get("backdoors", [])]
    if S.get("fire"):
        fr = dict(S["fire"]); rn = fr["room"]
        fr["xc"] = round(anchor(fr["xc"], old[rn][2], old[rn][3], new[rn][2], new[rn][3]), 3); S["fire"] = fr
    S["W"] = round(Wn, 3); S["D"] = round(Dn, 3)
    if cqb: S["cqb"] = cqb
    return S

def targets(W0, D0):
    Wt = min(max(W0 * 1.75, 8.8), 11.0) if W0 < 8 else min(W0 * 1.2, 11.5)
    return round(Wt, 1), round(D0 * 1.15, 1)

def fit(door, W0, D0):
    Wt, Dt = targets(W0, D0)
    Wf, Df, good, bid = FC.best_fit(door, Wt, Dt, W0, D0)
    if not good:
        # the CURRENT footprint already chops a house on another street / pokes out of its block: the biggest valid
        # footprint down to 85 % width / 80 % depth; if even that fails the house keeps its size (reported)
        F = FC.frame(door); LH = FC.local_houses(F, 60.0); _, poly = FC.block_of(F)
        best = None
        Dc = D0
        while Dc >= D0 * 0.8 - 1e-6:
            Wc = W0
            while Wc >= W0 * 0.85 - 1e-6:
                if FC.ok(F, LH, poly, Wc, Dc):
                    if best is None or Wc * Dc > best[0] * best[1]: best = (Wc, Dc)
                    break
                Wc = round(Wc - 0.2, 2)
            Dc = round(Dc - 0.2, 2)
        if best: return best[0], best[1], True
        return W0, D0, False
    return Wf, Df, good

def compile_one(S0, door, log, mutate=None):
    W0, D0 = S0["W"], S0["D"]
    Wf, Df, good = fit(door, W0, D0)
    tries = []
    for frac in (1.0, 0.75, 0.5, 0.25):
        Wn = round(W0 + (Wf - W0) * frac, 1) if Wf >= W0 else Wf
        Dn = round(D0 + (Df - D0) * frac, 1) if Df >= D0 else Df
        for (wn, dn) in ((Wn, Dn), (Wn, min(D0, Dn))):
            for cqb in (2, 1):
                if (wn, dn, cqb) in tries: continue
                tries.append((wn, dn, cqb))
                S = spacious(S0, wn, dn, cqb)
                if mutate: S = mutate(S)
                BL.CREW = [len(S["guards"])] * 5
                try:
                    lay = BL.build(copy.deepcopy(S))
                    log.append("%-8s W %4.1f->%4.1f  D %4.1f->%4.1f  cqb %d  fit=%s  props %d" % (S0["id"], W0, wn, D0, dn, cqb, good, len(lay["props"])))
                    return lay
                except BL.Bad as e:
                    last = str(e)
    for cqb in (2, 1, 0):         # last resort: the house keeps its size
        S = spacious(S0, W0, D0, cqb)
        if mutate: S = mutate(S)
        BL.CREW = [len(S["guards"])] * 5
        try:
            lay = BL.build(copy.deepcopy(S))
            log.append("%-8s W %4.1f (kept)  D %4.1f (kept)  cqb %d  fit=%s  props %d  KEPT SIZE: %s" % (S0["id"], W0, D0, cqb, good, len(lay["props"]), last))
            return lay
        except BL.Bad as e:
            last = str(e)
    raise SystemExit("could not build %s spacious: %s" % (S0["id"], last))

def main():
    R = {r['id']: r for r in json.load(open('data/raids.json'))['raids']}
    BMD = json.load(open('data/block_missions.json', encoding='utf-8'))
    old_m = json.load(open('data/mission_layouts.json'))['layouts']
    log = []
    # raid houses
    lays = {}
    for S in SPECS + [K063]:
        S0 = copy.deepcopy(S)
        lays[S0["id"]] = compile_one(S0, R[S0["id"]]['door'], log)
    with open('data/raid_layouts.json', 'w') as f: json.dump({"layouts": lays}, f, separators=(",", ":"))
    if "--raids-only" in sys.argv:
        print(chr(10).join(log)); return
    # block missions
    mlays = {}; miss = []
    for bid, ms in BMD['blocks'].items():
        for m in ms:
            if m['id'] not in old_m: continue
            # Staged jobs use the finished plans from district_layouts.py.
            if m['type'] not in FN:
                mlays[m['id']] = old_m[m['id']]
                continue
            S0 = mission_spec(m)
            if S0 is None: miss.append(m['id']); continue
            lay = compile_one(S0, m['door'], log)
            lay['mission'] = old_m[m['id']].get('mission', m['type'])
            mlays[m['id']] = lay
            m['lay_ver'] = lay['ver']
    if miss: raise SystemExit("could not reproduce mission specs: %s" % miss)
    with open('data/mission_layouts.json', 'w') as f: json.dump({"layouts": mlays}, f, separators=(",", ":"))
    json.dump(BMD, open('data/block_missions.json', 'w', encoding='utf-8'), indent=1)
    open('data/spacious_report.txt', 'w').write("\n".join(log) + "\n")
    print("\n".join(log))
    print("raid houses %d, mission interiors %d" % (len(lays), len(mlays)))

if __name__ == "__main__":
    main()
