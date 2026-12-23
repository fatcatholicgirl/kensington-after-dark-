"""t108u: BLOCK_MISSIONS.md from data/block_missions.json"""
import json, os, collections
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
d = json.load(open('data/block_missions.json')); W = json.load(open('data/world.json'))
blk = {b['id']: b for b in W['blocks']}
T = d['types']
live = collections.Counter(m['type'] for ms in d['blocks'].values() for m in ms if m['live'])
o = ["# Kensington After Dark — Block missions", "",
     f"The territory map covers {sum(live.values())} playable missions across {len(d['blocks'])} blocks. "
     "Open the map with M. Approach a marker to see its objective and controls.", "",
     f"## The {len(T)} mission types", "",
     "| Type | Playable | Tiers | World marker | Objective |", "|---|---|---|---|---|"]
for k, t in T.items():
    low, high = t['tiers']
    tier = f"T{low}" if low == high else f"T{low}–T{high}"
    o.append("| %s | %d | %s | %s | %s |" % (t['name'], live[k], tier, t['marker'], t['blurb']))
o += ["", "## Starting a mission", "",
      "At the street marker, press **T** to cycle the available doors. Confirm with **G** or D-pad Up to breach, or **F** to kick. "
      "Front entry keeps you on the stoop. Choosing a back door or fire escape moves the squad to that entrance. "
      "In co-op, both players need to be near the marker.", "",
      "During the raid, use **G** at the yellow ladder to move between the rear yard and the fire escape where available. "
      "Watch for rear and upstairs callouts during the retake. The next wave can send extra attackers around back if the front rush goes down. "
      "Finish on the street out front.", "",
      "- **Players Club** — Look for the pink crown at 835 E Allegheny Ave. Clear each floor to turn the next door light green. "
      "Defeat King and his bodyguards, then take the ledger from his desk and fight back to the street.",
      "- **Bodega Bust** — Clear the store and collect the cash from the count room.",
      "- **Courier Stop** — Approach the car with the amber hazards. Collect the package once the crew is down. "
      "If the car escapes, leave the area and return to retry.",
      "- **Stash Apartment** — The clock starts at entry. Reach and clear the stash room before time runs out. "
      "Press G to take the stash.",
      "- **Chop Shop** — Find the shop boss and collect the marked VIN book in the garage.",
      "- **Trap House** — Watch for guard dogs and marked hazards at interior doors. Use G at the prompt.",
      "- **Lieutenant Run** — Follow the runner from the red lamp. Use G within reach to tackle him "
      "before he reaches his car. Either co-op player can do this.",
      "", "See [Districts](DISTRICTS.md) for the controls, staged objectives and rank rewards.",
      "", "## Progression", "",
      "Finishing missions reduces the size of the local stronghold crew. Take the stronghold stash "
      "and clear the red-door row house where present to liberate a block.",
      "", "Mission IDs in kad_save_v3.json preserve previous clears and partial crew progress.",
      "", "## Every block", "", "| Block | Tier | Kind | District | Missions |", "|---|---|---|---|---|"]
for bid in sorted(d['blocks']):
    b = blk[bid]; ms = d['blocks'][bid]
    parts = []
    for m in ms:
        s = "%s **%s**%s" % (m['id'][-1], T[m['type']]['name'], "" if m['live'] else " (design only)")
        if m.get('building') and m['building'] != T[m['type']]['name']: s += " — %s" % m['building']
        if m.get('crew'): s += ", %d crew" % m['crew']
        if m['type'] == 'courier' and m.get('vehicle'): s += ", %s" % m['vehicle'].replace('veh_', '')
        if m['type'] == 'stash_apt' and m.get('timer'): s += ", %d s flush clock" % m['timer']
        if m['type'] == 'trap_house' and m.get('traps'): s += ", %d wires / %d rigged doors / %d dogs" % (m['traps'].get('wires', 0), m['traps'].get('doors', 0), m['traps'].get('dogs', 0))
        if m['type'] == 'pursuit' and m.get('route_len'): s += ", %d m run%s" % (m['route_len'], " over a scaffold" if m.get('roof') else "")
        if m.get('street'): s += ", %s" % m['street']
        parts.append(s)
    o.append("| %s | T%d | %s | %s | %s |" % (bid, int(b['tier']), b['kind'], b.get('district', ''), "<br>".join(parts)))
open('BLOCK_MISSIONS.md', 'w').write("\n".join(o) + "\n")
print("wrote BLOCK_MISSIONS.md", len(o), "lines")
