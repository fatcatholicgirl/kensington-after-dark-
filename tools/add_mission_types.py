"""Add intel, sabotage, HVT, escort and defend missions at unused house fronts.

Existing mission ids and entrances are left where they are. Each new interior is
rebuilt from a plan that fits that doorway, then shifted until its walls are unique.

    python3 tools/add_mission_types.py
"""
import json, os, random, sys
sys.path.insert(0, os.path.dirname(__file__))
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import build_layouts as BL
import fit_check as FC
import unique_layouts as U

TYPES = ["intel", "sabotage", "hvt", "escort", "defend"]
PER = 3
INFO = {
    "intel": dict(name="Evidence grab", marker="manila case-file card beside the door",
                  blurb="A row house is holding the syndicate's books. Bag the case file and get it out.",
                  building="walk-up with the books", objective="Bag the case file, then fight out."),
    "sabotage": dict(name="Stash sabotage", marker="red drum and a painted X",
                     blurb="Rig the product so this address cannot cook another batch, then leave before the retake.",
                     building="cook-house", objective="Arm the charge on the stash, then fight out."),
    "hvt": dict(name="HVT takedown", marker="small gold lamp over a dark door",
                blurb="A Hong Shing shot-caller is inside. Drop the target and fight back to the street.",
                building="target's house", objective="Drop the target and extract."),
    "escort": dict(name="Escort", marker="blue ribbon and tape on the stoop",
                   blurb="Someone who will testify is being held. Cut them loose and walk them out.",
                   building="holding house", objective="Free the escort and walk them to the street."),
    "defend": dict(name="Hold the corner", marker="sandbags stacked at the stoop",
                   blurb="A neighbour opened the door. Secure the post and hold it through the counterattack.",
                   building="neighbour's house", objective="Secure the post and survive the retake."),
}

def load_ns():
    src = open("tools/build_missions.py", encoding="utf-8").read()
    cut = src.index("# ---------------------------------------------------------------- parametric interiors")
    ns = {"__file__": os.path.abspath("tools/build_missions.py"), "__name__": "bm"}
    exec(compile(src[:cut], "bm", "exec"), ns)
    return ns

def fits(door, lay):
    F = FC.frame(door)
    LH = FC.local_houses(F, 60.0)
    _bid, poly = FC.block_of(F)
    return FC.ok(F, LH, poly, float(lay["W"]), float(lay["D"]))

def main():
    ns = load_ns()
    bmd = json.load(open("data/block_missions.json", encoding="utf-8"))
    ml = json.load(open("data/mission_layouts.json"))["layouts"]
    rl = json.load(open("data/raid_layouts.json"))["layouts"]
    for ms in bmd["blocks"].values():
        for m in ms:
            if m.get("door"):
                ns["used_pts"].append(tuple(m["door"][:2]))
    used = {U.signature(lay) for lay in list(ml.values()) + list(rl.values())}
    templates = sorted(ml.values(), key=lambda L: float(L["W"]) * float(L["D"]))
    made = {t: 0 for t in TYPES}
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    salt = 3
    for bid in sorted(bmd["blocks"]):
        if all(made[t] >= PER for t in TYPES):
            break
        ms = bmd["blocks"][bid]
        used_letters = {m["id"].rsplit("-", 1)[-1] for m in ms}
        nxt = next((ch for ch in letters if ch not in used_letters), None)
        if nxt is None:
            continue
        ty = next(t for t in TYPES if made[t] < PER)
        door, _h = ns["door_spot"](bid, random.Random(salt * 17 + len(bid)))
        if door is None:
            continue
        template = next((lay for lay in templates if fits(door, lay)), None)
        if template is None:
            continue
        placed = None
        for attempt in range(1, 40):
            try:
                lay = U.rebuild(template, attempt + salt)
            except BL.Bad:
                continue
            lay["id"] = "%s-%s" % (bid, nxt)
            lay["name"] = INFO[ty]["building"]
            lay["desc"] = INFO[ty]["blurb"]
            lay["mission"] = ty
            # rebuild stamps the template id into the spec before build; force the new id's ver by a no-op field
            sg = U.signature(lay)
            if sg in used:
                continue
            placed = lay
            used.add(sg)
            break
        if placed is None:
            continue
        # ver was hashed from the template id. Stamp a fresh ver so saves can tell the plan apart.
        import hashlib
        placed["ver"] = "v2-" + hashlib.sha1(("new|" + placed["id"] + "|" + placed["ver"]).encode()).hexdigest()[:8]
        tier = int(ns["blocks"][bid]["tier"])
        info = INFO[ty]
        rec = dict(id=placed["id"], block=bid, type=ty, tier=tier, live=True,
                   district=ns["blocks"][bid].get("district", ""), door=door, wall="wp_cream",
                   lay_ver=placed["ver"], street=ns["street_of"](door[:2]), building=info["building"],
                   entry="front door (breach + bang, or kick)", crew=len(placed["guards"]),
                   loadout="mixed MP5s and Glocks", objective=info["objective"])
        if ty == "escort":
            rec["hostage_model"] = "cit_commuter"
        ms.append(rec)
        ml[placed["id"]] = placed
        ns["used_pts"].append(tuple(door[:2]))
        made[ty] += 1
        salt += 1
        print("added", placed["id"], ty, "door", door, "from", template["id"])
    if any(made[t] < PER for t in TYPES):
        raise SystemExit("short: %s" % made)
    for ty in TYPES:
        bmd["types"][ty] = dict(name=INFO[ty]["name"], live=True, tiers=[1, 5], marker=INFO[ty]["marker"], blurb=INFO[ty]["blurb"])
    json.dump({"layouts": ml}, open("data/mission_layouts.json", "w"), separators=(",", ":"))
    json.dump(bmd, open("data/block_missions.json", "w", encoding="utf-8"), indent=1)
    print("added", made)

if __name__ == "__main__":
    main()
