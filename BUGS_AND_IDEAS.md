# Kensington: After Dark — Bug List & Gameplay Addition Ideas
_Dec 12, 2026 — solo-dev review after the handoff (HANDOFF_CONTEXT.md)._

## A. Bugs / known issues

### Fixed in the t160u pass (spacious + facade)
1. **Facade changed when entering a building** — the raid removed the real stoop, awning and clutter, added its own landing, screen door and bright porch light, hid the mission sign behind the redrawn facade, and put the door ~0.5 m below the painted door on stoop houses. Now the real stoop and awning stay, the floor sits at the stoop sill, and the door is the same one the street showed.
2. **Open-world door markers sunk into stoops** — the red door / mission doors were drawn at ground level behind the steps on 34 stoop houses. They now sit on top of the stoop.
3. **K-063 still 6 m wide** — the hand-built house now has a compiled 11.5 m plan.
4. **Footprints cutting houses on the next street** — K-037-B (depth 15.5→13.3) and K-069-C (13.0→11.2) chopped the backs of houses on the next street; only their back half was shortened, so the front rooms keep their size. K-030-C ran past its block corner (width 9.0→8.2). All three were re-checked: 0 overlaps.
   **Still open: K-071-D** (corner deli) overlaps 2 houses on the next street. A valid footprint would be 8.6 m deep, and its stair needs more depth than that, so it needs a hand-made plan.
5. **Narrow mission interiors (4.4–5.6 m)** — the mission plans are now mostly 8.8–11 m wide and about 15 % deeper, with roughly twice the cover.

### Open
5b. **Stoop houses needed a jump to enter** (first test build) — fixed: one walkable ramp from the sidewalk to the sill. A walk test passes on K-020, K-001-B, K-063, K-068, K-037-B and K-069-C, and raid bots clear K-020 (67 s) and K-063 (89 s).
6. Floor voids at the front strip (K-009-A, K-027-A, K-032-C, K-040-A, K-048-B, K-050-D, K-062-B, K-067-C, K-069-B) were never re-swept. They are probably affected by the new plans, so they need one `--floorprobe` sweep.
7. Upstairs walk falls in K-031-B / K-034-B (uphall). These need a re-check on the new plans.
8. Hand-patched wallpaper (`wp_rose`→`wp_cream`) in the old data was not in the tools, so it was lost on rebuild. This is cosmetic.
9. `build_missions.py` is not reproducible on the PC: Python 3.14 and shapely 2.2 move the courier cars. Use `tools/spacious_layouts.py` (reproduces every spec exactly) instead of re-running it.
10. The co-op smoke test doesn't print the `kad-coop-4` version.
11. The friend README is stale (dated Dec 10).
12. With an aerial / fixed test camera, the door markers don't tick. `--aerialtick` test hook added.
13. Startup warnings: SDR white level (harmless driver warning) and an anchor/size warning in `main.gd:195` (`_build`).
14. Design-doc features are still missing: the stealth meter and takedowns, RESTORED-stage visuals, stronghold interiors, and the 300+ ambient lines (459 clips exist but are not all wired).

## A2. Done in t161u (Dec 13)
- **Lean / peek** (idea 1): hold Z / X (d-pad left/right). The camera and shot line slide 0.62 m out and roll a little, you move at 55 % speed with no sprint, and enemy hit chance on you is x0.7 while leaning.
- **Stealth meter + gradual detection** (part of idea 7): an unaware guard builds suspicion before he spots you. It depends on distance, facing, crouch, speed and whether he is searching. Above 45 % he goes to look. HUD shows NOTICED / SUSPICIOUS / DETECTED. Takedowns from behind already existed.
- **Lower TTK**: player FAL 34->52, MP5 20->26 (head x2), Glock 26->34; enemy FAL 10->17, MP5 6->10, Glock 7->12; heavy 220->180 hp; regen delay 4->5 s. Measured over 60 s with the raid bot: the player takes ~2x the damage (K-004 21->48, K-020 41->68).
- **Enemy AI**: reactions ~25 % faster, base hit chance 0.5->0.58, faster settle on target, callouts to guards within 14 m with line of sight, combat memory 4.5/6 s -> 6/7 s, one flanker at a time when the player camps cover out of sight for 2.5 s.
- Gunplay / cover / squad AI were listed as locked in the handoff. The owner asked for these changes on Dec 13. Backup: `backups/pre_lean_stealth_ttk_20261213/`.

## B. Gameplay addition ideas (ranked: impact ÷ effort)

### Close-quarters combat (fits the new spacious houses)
1. **Lean / peek from cover** (Q/E) — short lean with a reduced hitbox. This pays off the new cover pieces immediately.
2. **Destructible cover tiers** — tables and boxes splinter after N hits, while counters and fridges hold. Rooms change as the fight goes on.
3. **Door control kit** — door wedge (blocks an enemy flank), mirror gun (peek under a door, reveals the room for 3 s), slicing the pie with a "check corner" stance.
4. **Flashbang / stinger as a throwable** — reuse the breach-bang FX; enemies in the cone are stunned for 3 s.
5. **Squad orders at a door** — "stack", "breach & clear left/right", "hold". Reuses the existing stack points.
6. **Kill-house score** — time, accuracy, civilians safe, no damage → S/A/B/C grade per house, with a best time saved per block.

### Open world / progression
7. **Stealth meter + takedowns** (design doc) — a crouch-walk eye icon and a silent takedown from behind. Raids can then start quiet.
8. **Intel loop** — interrogating a downed dealer reveals the next stronghold's layout (a mini-map of the rooms) or the guard count.
9. **RESTORED visuals** — liberated blocks get lights on, fewer boards, residents on stoops and a corner store reopening. These are the visible rewards.
10. **Heat / retaliation** — clearing too fast triggers a Hong Shing counter-raid on a liberated block (defend the block mission type).
11. **Day/night choice** — night raids get fewer guards awake but are darker. Day raids put more civilians in the street.
12. **Loadout locker at a safehouse** — attachments only for the locked three guns: suppressor, red dot and light on the MP5 / FAL / Glock.

### Characters / world life
13. **Resident tips** — Philly-accent voice lines that point to a nearby mission ("them boys on Hagert, yo"). Uses the voice pack.
14. **Afflicted outreach** — escort a recovering resident to a clinic for a block reputation bonus (non-combat mission type).
15. **Boss variety** — each T5 boss gets a gimmick: armour, runs for a car, holds a hostage, or has a dog handler.

### Co-op
16. **Two-door breach** — one player front, one player back door, synced "3-2-1".
17. **Downed / revive** instead of instant fail for the partner.
18. **Shared ping marker** (middle mouse) — point out enemies and doors.

### Quick wins (< 1 day each)
19. Hit-marker and kill-confirm sound polish.
20. "Room cleared" callouts from the squad, per room.
21. Ammo pickups on dead enemies of matching guns.
22. Photo mode (freeze, free camera, PS2 filter).
