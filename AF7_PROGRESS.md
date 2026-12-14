# AF-7 progress (Phase 1 vertical slice)
- 04:58 docs written: DESIGN_DOC.md, AF7_PLAN.md. Read 4 refs (map, faction, afflicted, citizens).
- 04:59 voice steer: generic local TTS placeholders + data-driven manifest + drop-in res://audio/vo/<profile>/<line_id>.ogg|wav; export dialogue_lines.csv.
- 05:02 RE-SCOPED to Phase 1A (open world map only). Done so far: tools/build_world.py traces the map -> data/world.json (187 blocks, 2.45 m/px from 250 m bar, ~2.1x1.9 km, tiers 1-5 by distance SW->NE, 3 districts, 6 stations, 27 POIs, 11 El shops). Box venv /workspace/kad_venv (cv2, scipy, piper-tts installed for later 1D). 1B-1D not started.

## 05:18 1A step: layout + Godot open world (box-verified)
- tools/build_layout.py: modules/props/cars/lamps/El per 96 m chunk -> data/world_layout.json (213 chunks, ~12.3k instances, ~10.7k boxes); 21 m Kensington Ave corridor carved under the El; boundary rebuilt from the block union (no label bulges); A* street walk route (6.8 km) for the walk test.
- scripts/game/world.gd (--mode=open): ground, merged sidewalk/park/vacant lots (+trimesh), impostor skyline + outer ring, edge walls, 6 stations (signs, headhouses, green light), procedural 3-deck garage, MultiMesh chunk streaming (165 m load / 215 m drop, 1 chunk/frame), 8 pooled lamp spots, save/load, menu fly-by cam, aerial cam, walk bot.
- scripts/game/blocks.gd: block layer (id/tier/status/district/kind, discovery, POIs, counts, save).
- game_hud.gd: real minimap, block line (id/district/tier/status), territory map (M), title menu. main.gd: --mode=menu, M/F5/Esc, F9 only mission<->raid.
- Godot 4.7.2 linux headless installed on the BOX only (/workspace/godot_box) for fast script/walk checks. Headless walk: El corridor 1759 m done; street-grid loop 6601 m done, 192/213 chunks streamed, 4 nudges (all El columns -> route now avoids them).

## 05:36 1A step: PC verification + deliverables
- PC perf (HD 630, novsync, 854x480 SVP, foreign cmd.exe 5860 still loading the CPU ~49%):
  - street-grid walk bot 70 s: 92.8 fps avg, p50 10.7 ms, p95 13.0, p99 14.0 (71 fps), max 28.4 ms; 175 draw calls, 111k prims, GPU 6.1 ms.
  - standing at K&A/Allegheny (densest, El + storefronts) 30 s: 87.4 fps avg, p99 14.4 ms, 187 draw calls, GPU 6.7 ms.
- Outer facade ring (real rowhouse modules facing in, 14 m past the edge) replaces the blank edge wall; minimap El clip fixed; aerial/bigshot/at/mapat test args.
- Smoke: PLAY.bat, RAID.bat, KENSINGTON.bat each start, respond after 14 s, 0 SCRIPT ERROR in godot.log. Desktop shortcut "Kensington After Dark.lnk" -> E:\UnderTheEl_v2\KENSINGTON.bat (icon Godot exe,0), launch verified.
- Save/load: autosave 30 s + F5 + on quit -> user://save/kad_save.json; --continue / menu CONTINUE restores position + scouted blocks (verified headless).
- Uploads: world_overview.png (+_oblique), street_01..05, territory_map.png, main_menu.png, perf/walk json.
- 05:36 PHASE1A_READY.txt written (last). STOP.

## 05:49 1A.2 step 1: research -> PHILLY_STREETS.md
- User feedback (05:43): invisible walls, streets too wide, can walk through buildings, no road/sidewalk difference. Fix before 1B.
- Researched lot widths, house size, alleys, block subdivision, small-street widths, sidewalk zones, curbs, corner radius, crosswalks, Kensington Ave 70 ft ROW + double-column El bents, marble stoops, Kensington porches/awnings. Sources and the game values are in PHILLY_STREETS.md.

### 2026-12-04 06:00 — 1A.2 step 2: generator tools/build_philly.py runs clean
- Fixed: PLAY area was only the south half (15 m Ave corridor split the map) -> ring houses + mass walls were being built ON Kensington Ave. Now joined through the corridor.
- Fixed: route targets outside free grid (None-safe). Walk route 630 pts / 6.0 km.
- Street furniture now only placed inside the parcel's sidewalk band (was 10% in the roadway).
- Audit (python): 10084 houses, 0 touching roadway; only cars + El columns in the road.
- Stats: 267 chunks, 33.5k boxes, 5.7k stoop ramps, 2.3k cars, 1.1k poles, 751 hydrants, 940 crosswalks, 131 alleys, 352 corner stores.
- Debug plots: tools/debug_philly.py -> /workspace/kad_work/philly_dbg.png

### 2026-12-04 06:15 — 1A.2 steps 2-3: Godot world v2 + collision audit (box headless)
- world.gd rewritten for layout v2: rowhouse MultiMesh with facade shader (shaders/kad_house.gdshader, atlas front / brick sides / tar roof, lit windows), per-material surface meshes (sidewalk, brick sidewalk, granite-light curb faces, alleys, mass, yard walls, roofs), procedural stoops/awnings/poles+wires/hydrants/tree pits/crosswalk ladders, El split (deck widened 2.41x, columns moved to +-7.0 m at the curbs), station stair kiosks on the Ave sidewalk, faded Ave centre/lane lines, far impostors. Old _lots/_skyline/_edge_walls removed (no invisible walls).
- Kensington Ave blocks now grow right up to the 15 m Ave curb (they stopped up to 30 m short before).
- --audit (new): 267 chunks loaded, 44.5k probes, 54.6k collider shapes, 67.6k sweep rays -> visuals_without_collision 0, colliders_without_visual 0, invisible_walls 0 (clean=true). Player capsule r0.32 h1.8 vs model AABB 0.68 x 2.01 x 1.09.
- Bot walks (headless, 60 fps fixed): grid loop 5.6 km 0 nudges; El corridor 1.77 km 0 nudges; new --walk=curb: 40/40 road -> curb -> sidewalk -> stoop climbs.

### 2026-12-04 06:37 — 1A.2 step 4: PC deploy (ute_game_a2e.zip) + perf + PC audit + smoke
- Deployed to E:\UnderTheEl_v2. Fixes since step 3: house facade shader now detects front/rear by local normal (GL compat ignored vertex COLOR -> facades rendered as plain brick); rear walls get windows; mass prism kept behind the house-front line (it poked in front of rows on curved frontages); crosswalks are per-bar continental ladders; Ave cars park only in the gaps between El column pairs; minimap clip cache (hud_draw 3.5 -> ~2 ms); brighter sidewalk/curb albedo.
- PC FPS (HD 630, 1280x720 window, 854x480 SVP, novsync; cmd PID 5860 not mine using ~49% CPU the whole time):
  spawn Ave 74.6 avg (p95 15.2 ms) | residential street 67.4 (p95 16.7) | corner-store intersection 65.2 (p95 17.2) | K&A (Allegheny station) 70.3 (p95 16.1) | walk bot grid 74.3 (p95 15.9, max 27 ms) | walk bot El 66.3 (p95 17.3, max 69 ms one chunk-build hitch).
- PC --audit: clean=true, 0 visuals w/o collision, 0 colliders w/o visual, 0 invisible walls (267 chunks, 43k probes, 53k shapes, 96k rays). godot.log: 0 SCRIPT ERROR.
- Smoke: KENSINGTON.bat / PLAY.bat / RAID.bat each start and respond; 0 SCRIPT ERROR.

### 2026-12-04 06:40 — 1A.2 step 5: screenshots + mirror
- PC street-level shots (1708x960, in-game HUD): phillystreet_01 residential one-way (parked cars, curb, sidewalk, stoops, corner DELI & GROCERY), _02 rear alley (yard walls + rowhouse rears), _03 corner-store intersection with continental crosswalks, _04 Kensington Ave under the El (columns at curb, cars between column pairs, faded double yellow), _05 player at the curb edge: 0.15 m curb, brick sidewalk, 3-riser stoops, awning, trash can. phillystreet_compare.png = 1A vs 1A.2 (rowhouse street, Ave under El).
- In /workspace/uploads/ute_v2_assets and mirrored to E:\UnderTheEl_v2\uploads_ute_v2_assets (+ perf/audit json).

## Phase 1A.3 — map cut (Clearfield / Tioga / G St / Frankford Ave) + grime & Kensington character
### 2026-12-04 06:56 — started (user feedback t55u). Plan: OSM street geometry for the new bounds -> blocks -> build_philly; grime pass; verify; deploy; shots.

### 2026-12-04 07:45 — 1A.3 step 1: map cut to real streets (OSM) + HUD street banner/compass (box)
- Real street network pulled from OpenStreetMap (api.openstreetmap.org, ODbL) -> data/osm_kensington.json (840 ways). New tools/build_world_osm.py replaces the traced-image world: bounds = centrelines of E Clearfield St (S), E Tioga St (N), G St (W), Frankford Ave (E); scale 1.0 (real metres); origin = Kensington Ave & Clearfield (SW corner). Region 0.71 km2, corners SW (0,0) K&Clearfield, SE (257,378) Frankford&Clearfield, NE (1059,-179) Frankford&Tioga, NW (113,-684) G&Tioga.
- 72 blocks (= real OSM street faces inside the bounds; little-street splits on top), tiers re-cut by progression from Clearfield/Kensington (T1) toward Tioga/Frankford (T5), K&A bumped: T1 15, T2 14, T3 15, T4 14, T5 14. Districts: Kensington & Allegheny 13, Harrowgate 29, G St / Tioga 18, Lower Kensington 12 (approximate neighbourhood labels).
- El stations kept: ALLEGHENY (inside) and TIOGA (on the north edge). Somerset/Huntingdon/Erie/Church are outside the bounds -> dropped. El inside the map = 977 m of Kensington Ave; deck continues 80 m past each edge behind barricades.
- Map edge: border streets are real streets with rowhouse fronts on their far side (facade ring); all 40 real streets that leave the map continue 40 m (Kensington Ave 70 m) as dead stubs behind a police barricade (construction fence house-front to house-front + jersey barriers + cones), backed-up traffic/police cars behind it, stub ends at a facade row. No invisible walls. Allegheny Ave 13 m and Frankford Ave 12 m wide (wide-street grow mask).
- Save versioned: user://save/kad_save_v3.json, version 3, map id osm_clearfield_tioga_g_frankford (old v1 saves are ignored, they belong to the old map).
- HUD: GTA-style street banner bottom-right (fade/slide in, ~3 s): street or "X & Y" intersection from the real OSM centrelines (needs the same street on 2 checks, 0.8 s, no corner flicker) + small "K-034 - HARROWGATE - T3" line. Persistent street label + heading (e.g. "NE 047") under the minimap. Minimap (rotates with camera) has a rotating N/E/S/W compass ring (N red) and the red map border. Territory map (M): red border with the 4 border street names + N arrow.
- HUD fix: --bigshot renders the view at 2x but the HUD CanvasLayer stayed 854x480, so in the 1A.2 shots the HUD sat in the top-left quarter (minimap top-centre, weapon panel mid-screen). CanvasLayer now scales with the view (weapon panel back bottom-right).

## 2026-12-04 07:48 — 1A.3 step 2: grime + Kensington character (in the build)
- Facade atlas now 8x4 (32 variants, tools/make_facades.py): grime splash/streaks/soot on every wall; windows dim warm emission, only ~55% lit, rest dark / blinds / cinder-block or tin sealed; rust-drip window AC. Abandoned variants 8,9,16-19: sealed, burned, L&I notice. Storefronts (bulletproof plexi + stickers, roll-down shutter variant, dimmer glass): LAUNDROMAT, CHINESE TAKE OUT, BEER DELI, CHECK CASHING ATM, FOOD MARKET, WIRELESS, BARBER SHOP, FOR LEASE. Grimy rowhouses 28-31 with faded paint patches.
- Abandoned/boarded: 20% of residential fronts (+ vacant runs 6%), higher on high-tier blocks; vacant-block chance 0.16 -> 237 vacant rubble lots with rusted chain-link.
- Placed: 1075 graffiti tags (fronts, mass walls, yard walls), 1049 window AC units, 6 mismatched awning colours, extra wire tangles + 59 sneakers on wires + service drops, 5508 decals (sidewalk litter / trash, road cracks, potholes, patches, matte puddles, oil, soot, leaves; separate under-El weights), more trash bags. No needles/syringes anywhere.
- Lights: sodium orange (1,0.55,0.2) pools, 58 of 291 lamps dead. Under the El: rust-tinted pillars/deck, 55 light shafts, 16 steaming manholes.
- Perf: decals and graffiti are one MultiMesh model each (atlas cell encoded in an unused instance scale axis, shaders/kad_decal.gdshader). Box K&A: 216 draws / 53.6k prims.

## 2026-12-04 08:00 — 1A.3 step 3: verify + deploy
- Deployed ute_1a3.zip (412 files, 12.3 MB) to E:\UnderTheEl_v2 (Expand-Archive -Force), then game_hud.gd + world.gd updates.
- Box audit: clean (148 chunks, 18.7k probes, 22k shapes, 41.6k sweep rays): 0 visuals w/o collision, 0 colliders w/o visual, 0 invisible walls. PC audit (--headless --audit): identical, clean=True, 0 SCRIPT ERROR.
- Bot walks (box headless): El corridor 965 m, 40/40 waypoints, 0 nudges; curb 39/40 (fail: ring stoop by the SW corner curb ramp, -24.5,5.9).
- HUD perf fix: minimap blocks are now one pre-triangulated world-space ArrayMesh in a clipped child Control, moved by one draw transform per frame and rebuilt only every 30 m / new block seen (was CPU clip + draw_colored_polygon per piece per frame). PC hud_draw 2.2 -> 1.1 ms/frame. Added --lamps=N / --rload=m perf knobs (no measurable gain on the PC, defaults kept 8 / 165).
- PC note: the PC runs at 100% CPU load during all tests (a cmd.exe PID 5860, started 2026-12-02 05:02, uses ~3.8 cores; Brave ~1.8 cores). Numbers swing 66-81 fps for the same spot between runs.
- Launchers: KENSINGTON.bat / PLAY.bat / RAID.bat each start Godot, alive at 22 s, 0 SCRIPT ERROR.

## 2026-12-04 08:04 — 1A.3 step 4: screenshots (PC, Intel HD 630, --bigshot 1708x960)
- kensington_01 Clementine St residential grime (graffiti, boarded fronts, window AC, awning) | 02 Madison St boarded/abandoned run (K-017) | 03 Emerald & Clementine corner BARBER SHOP | 04 under the El on Kensington Ave (CHECK CASHING, PIZZA, rust pillars, dark deck) | 05 Frankford Ave edge at Frankford & Tioga (barricade in the distance) | 06 territory map (red border + 4 border street names + N arrow) | 07_hud banner "KENSINGTON AVE & ALLEGHENY AVE" + K-023 sub line + minimap compass + street label.
- kensington_compare.png: 1A.2 phillystreet_01..03 (top) vs 1A.3 kensington_01/02/04 (bottom).
- Saved to /workspace/uploads/ute_v2_assets (+ perf13/*.json) and mirrored to E:\UnderTheEl_v2\uploads_ute_v2_assets.

## 2026-12-04 08:40 — 1A.3 final verify (lean, per t63u)
- Grid walk: it had never finished because the bot circled waypoints it could not reach (it kept moving, so the stuck check never fired). WalkBot now logs "orbit" and nudges after 8 s on one waypoint. Box result: 2695 m, 313/313 waypoints, done in 432 s, 6 nudges at 4 spots: Frankford & Tioga (955,-161 / 1015,-240), (856,-376) and (461,-210). The route points there sit in an obstacle; the collision audit is clean.
- PC (world.gd deployed): audit clean=True, 148 chunks, 0/0/0. K&A densest spot 80.9 fps avg, p95 14.6 ms, p99 15.3 ms, 199 draws, with the CPU at 100% from other processes. KENSINGTON.bat launches, 0 SCRIPT ERROR.
- PHASE1A3_READY.txt written. CONTEXT.md 1A.3 section updated.

## Phase 1B — Hong Shing Triad (the only crime faction = the design doc's Black Lotus Syndicate) + strongholds on all 72 blocks
### 2026-12-04 11:00 — 1B step 1: faction characters
- User orders (t64u-t67u): one crime faction only, the HONG SHING TRIAD (三合會, white dragon, red 洪 seal) from reference/sheet_enemy_faction.jpg. It owns every stronghold. No rival gangs. No civilians/afflicted in this pass.
- tools/build_characters.py: new looks hst_dealer (black tracksuit, white stripes, white tee, gold chain, baggy denim, white sneakers), hst_enforcer (conical straw hat, black tank, tattooed arms, gold back dragon, chain, black plate carrier, black cargo, boots), hst_boss (black jacket with gold embroidery, red shirt, sunglasses, slicked hair, goatee). 256x256 atlases on the 17-bone rig. NSCALE env var (0.5) -> 1567 / 2438 / 1567 tris (budget 800-1300 not met by this pipeline; full models in 1C).
### 2026-12-04 11:15 — 1B step 2: strongholds on all 72 blocks (box, headless OK)
- tools/build_strongholds.py -> data/strongholds.json: 72/72 blocks get one stronghold. It picks the block's house front with the most open street in front (or a fortified vacant lot on the parcel edge), and every cover prop / guard / stash spot is checked against the layout collision boxes and parcels. Per tier: T1 15 corner fronts, T2 14 trap houses, T3 15 distribution houses, T4 14 fortified compounds, T5 14 triad HQs (some are lots). 413 guards and 286 cover props in total.
- Guards per tier: T1 3, T2 5, T3 6, T4 7 (lieutenant boss), T5 8 (commander boss). Design classes map to 3 looks: lookout/dealer -> hst_dealer (Glock), gunman/enforcer -> hst_enforcer (MP5), lieutenant/commander -> hst_boss (FAL). Sheet stats: HP 100/150/200, armor 10/50/100 (npc.gd armor = body damage x(1-armor/250)), speed 1.1/1.0/0.8.
- tools/make_triad.py: triad_sign (三合會 + HONG SHING + white dragon from the sheet), triad_flag (red, white dragon, 洪 seal), triad_duffel (gold 三合會). Sign over the door, 2 flags on the facade, duffel = stash.
- scripts/game/strongholds.gd: branding streams in within 130 m, props (collision + AI cover) within 90 m, guards within 62 m (max 2 manned at once, unmanned again past 110 m if no alarm). AI v2 behaviours. Lookout vision 36 m. ALARM: the first guard who becomes aware alerts the whole stronghold. Kill every guard, then walk onto the duffel -> block LIBERATED (blocks.status, autosave, minimap/territory map turn green, HUD banner). HUD line under the block line: "HONG SHING STRONGHOLD K-023 T2 TRAP HOUSE 5/5 GUARDS [ALARM]". Minimap and territory map: red diamonds (green once liberated).
- One crime faction only: level.spawn_npc maps every old gang model (enemy_hoodie/cap/jacket, v3_ka_guard) to the Hong Shing looks (heavy -> boss), so PLAY (mission) and RAID enemies are Hong Shing too. Mission texts renamed.
- Save stays v3 (same format; block status already stores liberated).
- Headless --demo=stronghold --nogod at K-001 (T1): 3 kills, liberated in 7.3 s, player HP 100. 0 SCRIPT ERROR.
### 2026-12-04 11:12 — 1B step 3: verify (box) + shots + pack; PC offline
- Box: collision audit clean (148 chunks, 0/0/0 invisible walls), 0 SCRIPT ERROR in the audit, the K&A run, the stronghold bot runs, the gallery and the shots.
- Stronghold fights (headless, --demo=stronghold --nogod):
  - K-001 T1 cleared + liberated in 7.3 s, player HP 100.
  - K-050 T5 triad HQ: the alarm spreads to K-042 T4 35 m away (15 guards). The player went down after about 20 s with 4 of 8 HQ guards dead (squad keeps fighting). T5 is hard, as designed.
- Shots (box llvmpipe, --bigshot): stronghold_t2_trap_house_k023.png, stronghold_t5_triad_hq_k050.png, stronghold_territory_map.png, faction_compare_sheet.png (sheet vs in-engine looks).
- Build: /workspace/kad_work/ute_1b.zip (427 files; pack_game.py now includes assets/characters/hst_* and characters.json), copied to uploads as ute_1b_build.zip. NOT deployed: the PC (MJ0792J3) is offline. PC FPS and launcher checks are pending.
### 2026-12-04 13:05 — 1B step 4: PC deploy (MJ0792J3 online)
- ute_1b.zip (Triad + strongholds only; no residents/infected code) extracted to E:\UnderTheEl_v2.
- PC collision audit (headless): clean, 148 chunks, 0 visuals without collision / 0 colliders without visual / 0 invisible walls, 0 SCRIPT ERROR. All 5 PC game logs: 0 SCRIPT ERROR.
- PC FPS (HD 630, 1280x720, novsync, CPU at 100% from other processes again):

| spot | avg fps | p50 ms | p95 ms | p99 ms | max ms | draws | prims | NPCs | kills |
|---|---|---|---|---|---|---|---|---|---|
| K&A (god, 20 s) | 92.8 | 10.8 | 13.3 | 14.2 | 16.8 | 211 | 55k | 7 | 0 |
| Stronghold fight K-001 T1 (bot, 30 s) | 109.8 | 9.0 | 11.3 | 12.3 | 35.2 | 174 | 38k | 5 | 3 (cleared) |
| Stronghold fight K-050 T5 HQ + K-042 T4 alarm (bot, 30 s) | 73.9 | 13.2 | 17.0 | 19.2 | 391 | 264 | 74k | 17 | 14 |

- Launchers: PLAY, KENSINGTON, RAID, RANGE, FEEL_TEST, SHOTS_ENV.bat and both desktop shortcuts (Kensington After Dark, ... - Raid) start Godot. The old asset-library bats (GALLERY, SHOTS_HEROES/TARGET/V3/WEAPONS) pointed at the Godot folder, not the exe. Path fixed, but GALLERY still does not open a window (legacy, not a game launcher).
- Gaps: the worst case (T5 + T4 = 17 guards in a firefight) has p95 17.0 ms, just over 16.7, and a single 391 ms hitch when the second stronghold mans (15 guard spawns in one frame). Fix later: stagger guard spawns over a few frames.
### 2026-12-04 13:10 — 1D (residents + Afflicted): resume point
- Status: design and planning only. No 1D code or assets are in the repo yet, so the 1B build is clean. Next: character presets in build_characters.py (from the resident and afflicted sheets), then residents.gd / afflicted.gd spawners with proximity streaming.
### 2026-12-04 13:58 — 1B.1 fix: empty strongholds (user t73u-t75u)
- Root cause: strongholds.gd only released a crew when the player was past 110 m AND that stronghold was not alarmed. The crews at the 2 strongholds next to the K&A spawn see the player right away and raise the alarm, so they never released; with MAX_MANNED = 2 those 2 slots stayed full for the whole session and no other stronghold ever spawned guards.
- Fix (scripts/game/strongholds.gd):
  - Scan every 0.5 s.
  - Full-AI crews for the 4 nearest within 70 m. Released past 120 m, or 170 m when alarmed. The alarm cools down after 30 s with nobody aware, and a nearer stronghold takes the slot of the farthest crew (an alarmed crew too, once it is past 120 m).
  - One guard spawns per frame, in the spot where its puppet stood.
  - Killed guards are remembered per stronghold for the session (dead_idx).
  - Far LOD: pooled, frozen puppet guards (actor + gun, no AI or physics, no shadows) at the nearest un-cleared strongholds within 150 m, 32 at most.
  - Idle crews more than 45 m away are paused (no AI, physics or animation); alarmed crews are paused only past 75 m.
- 1D residents/Afflicted code is behind `--residents` (off by default); the deployed game does not run it.
- Test hook: `--shroute=N` walks the player at 7 m/s past N strongholds (skipping the 2 at spawn); `--shteleport` audits all of them by teleport. Writes shots/shroute.json.
- Also: at most 2 crews run AI at once (MAX_AWAKE, nearest first); the other manned crews stand still where they are.
- PC (MJ0792J3) verification, final build (ute_1b1.zip extracted to E:\UnderTheEl_v2, final strongholds.gd):
  - 72-stronghold teleport audit (`--shroute=72 --shteleport`, god): 72/72 have guards; 413/413 guards present; minimum 3 per stronghold; at most 4 crews manned at once; slowest single guard spawn 6.3 ms; 0 SCRIPT ERROR.
  - Walk at 7 m/s past 16 strongholds away from spawn (`--shroute=16`, god; the squad follows and fights): all 16 had their full crew on arrival (3/5/6 guards each; crews manned 2-4). Of the 33 strongholds that came within 150 m on the way, 29 showed guards from a distance. K-005, K-052 and K-060 had no far puppets because of the 32-puppet cap, and K-004 was never sampled; they would get crews from 70 m.
  - Collision audit clean (148 chunks, 0/0/0), 0 SCRIPT ERROR. KENSINGTON.bat starts; game logs have 0 SCRIPT ERROR.
  - FPS (HD 630, 1280x720, novsync). The PC CPU was at 100% throughout because of an outside cmd.exe, PID 5972, with about 44,000 CPU-seconds used.

| spot | 1B (2 crews) | 1B.1 final |
|---|---|---|
| K&A, god, 25 s | 92.8 avg / p95 13.3 ms / 7 NPCs | 58.0 avg / p95 19.4 / max 22.8 / 290 draws / 20 NPCs |
| K-050 T5 + K-042 fight, 30 s | 73.9 / p95 17.0 / max 391 | 41.3 / p95 29.9 / max 65.7 (hitch gone) / 25 NPCs |

- Gap: 60 fps is NOT met with the guards now actually present. K&A has 4 crews within 70 m (20 NPCs, GPU about 10.6 ms). Next levers: lower-poly characters (still 1.6-2.4k tris against the 800-1300 budget), MAX_MANNED 3, puppets past 100 m without guns.

## 1B.2 — FPS back to 60+ on HD 630 with guards still visible (2026-12-04)
Cuts:
- Triad guards rebuilt low-poly (tools/build_characters.py LOW=1): hst_dealer/enforcer/boss 955/1214/955 tris (were 1567/2438/1567).
  New far LOD hst_*_lod.glb at 797/1011/797 tris.
- Live AI crews capped at 3 (MAX_MANNED 3). Only the 2 nearest crews (within 45 m, or 75 m when alarmed) run AI; the rest are process-disabled.
- Far stand-ins are now static meshes baked once at startup (6 templates: 3 looks x armed/unarmed) from the LOD rigs.
  They have no skeleton, no animation and no shadows, and visibility_range_end is 150 m. Beyond 100 m they carry no gun (gunless template).
- npc.gd: guards that are not aware think every 0.28–0.36 s (was 0.12–0.17 s). Idle and patrolling open-world enemies skip move_and_slide.
  Hitboxes update at 15 Hz while a guard stands still.
- Shadows on NPCs are not a cost: the open world has no shadow-casting light.

PC FPS (cmd.exe PID 5972 still at 100% CPU the whole time):
| Build | K&A avg / p95 / max | Dense K-050 fight avg / p95 / max |
|---|---|---|
| 1B (2 crews, no far guards) | 92.8 / 13.3 / – | 73.9 / 17.0 / 391 |
| 1B.1 (guards everywhere) | 58.0 / 19.4 / – (290 draws) | 41.3 / 29.9 / 65.7 |
| 1B.2 | **83.5 / 15.6 / 18.8** (288 draws, gpu 7.4, rcpu 6.5, npc 0.16 ms) | **62.1 / 21.4 / 174.7** (25 NPCs, npc_phys 1.89, actor 2.19, physics 5.3 ms) |

Verification:
- 72-stronghold teleport audit (shots/shaudit72_b2.json): 72 of 72 seen, all 72 with guards (3–8 visible each, 413 total).
  At most 3 crews manned, spawn_ms_max 5.9.
- Headless collision audit (shots/audit_open_b2.json): clean, 0 SCRIPT ERRORs.
- KENSINGTON.bat starts the game.
Gaps:
- The dense fight's p95 (21.4) is above 16.7 ms. The remaining cost there is CPU (physics plus actor/NPC scripts of about 9 ms under the 100% outside load).
- The dense fight still has one load hitch, at about 175 ms.
- Residents (1D) are still gated behind --residents and were not started.

### 2026-12-04 14:31 — 1B.2 re-measured on a clean PC (the user removed the outside CPU hog: malware task + cmd.exe 5972)
| spot | 1B.2 (CPU 100% hog) | 1B.2 clean |
|---|---|---|
| K&A, god, 25 s | 83.5 / p95 15.6 / max 18.8 | **112.7 / p95 11.4 / max 17.3** (gpu 5.9, rcpu 5.0, 278 draws) |
| K-050 dense fight, 30 s | 62.1 / p95 21.4 / max 174.7 | **84.9 / p95 15.1 / max 116.5** (25 NPCs) |

### 2026-12-04 15:10 — t81u "MAKE THE VOLUME WORK" (audio fix, shipped by itself first with residents gated off)
- Audit (before): no audio buses (no default_bus_layout.tres, nothing created in code), every player (guns, steps, hits, rain, the new voice clips)
  played on Master with hardcoded volume_db, no volume setting anywhere, no pause menu (ESC freed the mouse, 2nd ESC quit), nothing saved.
  Driver was fine: PC log shows WASAPI, device Default, 44.1 kHz; devices: USB Advanced Audio, Realtek, VG248 (Intel Display Audio).
  No --audio-driver arg in any .bat; no Dummy driver.
- Fix:
  - scripts/game/settings.gd: buses Master / SFX / Music / Voice (+ VoiceF pitch-shift → Voice), made at startup.
    Volumes 0-100 % (dB = 40·log10 v; 0 % mutes the bus); MUTE ALL; OUTPUT DEVICE (Default or any listed device).
    Saved to user://settings.cfg on every change (PC: %APPDATA%\Godot\app_userdata\Under The El v2 - Asset Library\settings.cfg) and applied
    at startup. Defaults: Master 80, SFX 85, Music/Ambience 60, Voice 100, mute off, device Default.
    Startup prints one "AUDIO driver=… device=… devices=[…] buses=[…]" line.
  - Routing: audio.gd pools (guns, steps, hits, reloads, UI, doors) → SFX; rain bed → Music; resident voices → Voice (women → VoiceF → Voice).
  - Menus: in game, ESC / P / pad START = PAUSE menu (world paused, HUD live). Title menu has a new SETTINGS item (same panel).
    Rows: MASTER, SFX, MUSIC/AMBIENCE, VOICE sliders, MUTE ALL, OUTPUT DEVICE, RESUME (BACK), SAVE & QUIT TO DESKTOP.
    Keys: W/S or ↑/↓ select, A/D or ←/→ ±5 % (hold to repeat), ENTER/SPACE toggle/activate, ESC/P close.
    Mouse: hover selects, click or drag on a bar sets it, wheel ±5 %, click buttons. Pad: D-pad/left stick move + adjust, LB/RB ±5 %, A activate, B/START close.
    Each slider change plays a short preview on that bus (voice slider plays a voice line).
- Verified on the PC: scripted input test (--audiotest: real key, pad, wheel, mouse events) changes each bus's dB, mute toggles Master, ESC resumes, cfg written;
  restart loads the saved values (box). The test values were then deleted; the PC now has the default settings.cfg.
  0 SCRIPT ERROR (audiotest, menu launch, collision audit clean). FPS unchanged: K&A 112.6 / p95 11.5, dense 79.2 / p95 16.5.

### 2026-12-04 15:20 — 1D residents + the Afflicted, voiced (ON by default; --noresidents turns it off)
- Looks: 8 residents (sheet_citizens order) + 8 Afflicted (sheet_afflicted). Rebuilt low-poly (LOW=1 NSCALE=0.5): 932-1196 tris each (were 1401-2247).
- Population (population.gd / civ.gd):
  - Blocks within 50 m spawn people; blocks past 75 m despawn. At most 10 residents + 8 Afflicted, kept 9-52 m from the player.
  - Refills every 2 s, and anyone past 70 m is recycled. A just-liberated block takes the farthest slot.
  - One person spawns per frame, and the 16 models are pre-parsed one per frame at start.
  - AI runs every frame within 22 m, every 2nd frame to 40 m, every 4th beyond. Animation is LOD'd 1/2/3/4, and nobody is drawn past 64 m. No shadows.
- Residents: WALK, CHAT (pairs on the stoop facing each other; NPC↔NPC conversations of 2-4 lines on one topic), FLEE / COWER on gunfire,
  greet the player, react to Afflicted nearby, and cheer when their block is liberated. Counts follow block status (occupied few → liberated/restored more).
- Afflicted: DORMANT 28 / WANDERING 21 + VOCAL 4 / DISORIENTED 20 / CURIOUS 12 / AGITATED→AGGRESSIVE 10 / FRIGHTENED 5 + RECOVERING.
  The player can shove (melee, nonlethal) or help (G → RECOVERING). Their lines are subtitles only (the pack has no Afflicted voice).
- Voice (voice.gd + tools/build_voice.py): the user's pack, 153 lines × 3 voices, 11 categories, copied to assets/voice (mono 56 kbps, 9.2 MB)
  plus data/voice_lines.json.
  - Each resident gets a Philly first name and a fixed voice for life. voice_01 (deep) goes to the Eagles fan, corner regular and city worker about 70 % of the time.
    Women use voice_02/03 through a pitch-shift bus, because all 3 pack voices are male (median F0 100 / 145 / 142 Hz). A chatting pair never shares a voice.
  - Triggers:
    - player within 3.2 m → 07 reactions_to_the_player (or 11 liberation if the block flipped in the last 2 min);
    - Afflicted within 9 m → 06;
    - gunfire → 08 combat (3.5 s global cooldown);
    - block liberated → 11, the first resident in earshot cheers;
    - ambient and conversations → 01/02/03/04/05/09/10, weighted by block status (cartel talk only while occupied), +SEPTA near stations,
      and by personality (Eagles fan → 09, commuter → 04, grandmom → 01/05 …).
  - Delivery: positional 3D audio from the speaker on the Voice bus, with a bottom-centre subtitle "NAME (ROLE)" + line.
    Audible within 16 m, one line at a time, recent lines are not repeated, and per-resident cooldowns of 18-30 s.
- Box --voicetest: every category fires, voice_missing 0, the liberation cheer fires.
- PC (clean CPU), residents ON:
| spot | 1B.2 clean | 1D |
|---|---|---|
| K&A, 25 s | 112.7 / p95 11.4 | **98.7 / p95 12.9 / max 28.2** (10 res + 8 afl near you) |
| K-050 dense fight, 30 s | 84.9 / p95 15.1 / max 116.5 | **81.0 / p95 16.0 / max 108.0** |
- 72-stronghold teleport audit with residents on: 72/72 manned, 413 guards, min 3, 0 SCRIPT ERROR. Collision audit clean, 0 SCRIPT ERROR.
  KENSINGTON.bat-style menu launch: 0 SCRIPT ERROR.
- Shots: uploads_ute_v2_assets/resident_lineup, resident_street_voiced, resident_vs_sheet, afflicted_lineup_states, afflicted_street,
  afflicted_vs_sheet, audio_pause_menu, audio_title_menu (.png).
- Skipped / gaps:
  - no female voice in the pack (pitch-shifted male), and no Afflicted voice (subtitles only);
  - sheet props (bags, broom, newspaper, Eagles lettering, grandmom's scarf and bag) are not modelled;
  - no sitting-on-stoop or sweeping animations; RESTORED-stage visuals and the dialogue cooldown/personality tuning need playtests;
  - the dense fight still has one 108 ms load hitch (it was there before 1D).

## Friend playtest build (t84u/t85u) - 2026-12-04 16:04 ET - DONE
- Method: real Godot 4.7.2 Windows export (release template, Compatibility/GL3), custom feature `playtest` => fullscreen + title menu by default, residents on.
  KensingtonAfterDark.exe + .pck (scripts + game.tscn) with loose assets/ data/ shaders/ beside it (assets load at runtime via AS.path_abs / AS.res_or_exe).
- Zip: /workspace/uploads/ute_v2_assets/Kensington_After_Dark_playtest.zip  84,683,871 bytes (~81 MB), 1322 files, sha256 f93aaa6a...a30f0. README.txt included.
- Excluded: reference sheets, voice_pack_src, tools, shots, backups, .godot, .import/.uid, docs, gallery.
- Saves/settings: %APPDATA%\Godot\app_userdata\Kensington After Dark Playtest\ (separate from dev saves).
- PC smoke test E:\friend_test: 0 SCRIPT ERROR; title -> new game -> residents talking, stronghold 3/3 guards, pause menu OK; F5 save landed in AppData; install folder unchanged (1322 files).
  Quit: 3 early hangs on exit (while an earlier hung instance was still alive), then 8/8 clean exits in 1-2 s. If it freezes on exit, kill it in Task Manager; the save is already written.
- Recipe: /workspace/kad_work/export/EXPORT_NOTES.md, presets copy: export_presets_playtest.cfg

## 2026-12-05 02:13 ET — SFX path fix (t90u)
- Bug: `audio.gd` used `AS.path_abs("assets/sfx")`. `FileAccess.file_exists` is false on a directory, so a project launch (`--path E:\UnderTheEl_v2`) fell back to the Godot *exe* folder. All 31 SFX streams were null: no gunshots, steps, or rain. The friend playtest export was already fine, because its fallback (assets next to the exe) is the correct path there.
- Fix (`scripts/game/audio.gd` only; no bot recording patch): probe `assets/sfx/fal_shot.wav` via `ProjectSettings.globalize_path("res://...")`, and if that file is missing, use `OS.get_executable_path()/assets/sfx`. Prints `SFX dir=... loaded=N/31 missing=...` at startup.
- Backups: `/workspace/ute_v2/backups/audio_before_sfxdir.gd` and `E:\UnderTheEl_v2\backups\audio_before_sfxdir.gd` (both the 2678-byte pre-fix file).
- Deployed to `E:\UnderTheEl_v2\scripts\game\audio.gd` (3379 bytes).
- Verified:
  - Box headless `--mode=menu --maxtime=3`: `SFX dir=/workspace/ute_v2/assets/sfx loaded=31/31 missing=none`, 0 SCRIPT ERROR.
  - PC (MJ0792J3) short headless KENSINGTON.bat-style launch (`--mode=menu --maxtime=5`, no fullscreen, closed after ~4 s): `SFX dir=E:/UnderTheEl_v2/assets/sfx loaded=31/31 missing=none`, `AUDIO driver=WASAPI`, 0 SCRIPT ERROR. No Godot left running.
- Standalone playtest zip does **not** need a rebuild: that layout already loaded SFX from next to the exe. A future export would pick up the same fix.

## 2026-12-05 03:15 ET — Row-house raids on 10 blocks (t91u)
- **Blocks (data/raids.json, generated by tools/build_raids.py, 2 per tier):**

  | Tier | Blocks | Guards |
  |---|---|---|
  | T1 | K-004, K-020 | 8 |
  | T2 | K-014, K-022 | 10 |
  | T3 | K-039, K-043 | 12 |
  | T4 | K-033, K-045 | 15 |
  | T5 | K-063, K-068 | 18 (the original crew) |

  Each block uses a rowhouse face at least 16 m from its stronghold, with a clear street in front.
- **On the street (scripts/game/raids.gd):**
  - A red door is set on the painted facade door, with a Triad seal and a red lantern. No lights are used; doors stream in within 140 m.
  - Big map and minimap show red raid icons that turn green once cleared, with a legend line "Row-house raid (red door) n/10 cleared".
- **At the door:** the prompt reads `[G] BREACH + BANG  [F] KICK  ROW HOUSE K-xxx Tn ~N INSIDE`.
  - G: fade to black, load the AF-5 raid interior, the stack plays out, then charge → flashbang → slow-mo.
  - F: kick entry, with no bang.
  - Choi and Miller stack up on the door.
- **Inside (raid.gd with RAID.cfg):**
  - Tier crew sets.
  - Boss room rotation: stash, bed2 (HVT upstairs) or back. The objective names the room.
  - Tier guns and looks:
    - T1: Glock hoodies.
    - T2: Glock/cap.
    - T3: FAL→MP5.
    - T5: FAL/MP5 jackets.
  - Wallpaper rotation per house.
- **Leaving the house:**
  - Clear it → "ROW HOUSE CLEARED" → fade back to the open world at the door.
  - Walking back out to the street → leave, uncleared. Dead guards are remembered.
  - Dying → "Choi and Miller drag you out", uncleared, dead guards kept.
- **Liberation:** a raid block needs BOTH its stronghold stash AND its row house. Either order works ("STASH SECURED - RAID THE ROW HOUSE (RED DOOR) TO LIBERATE K-xxx" / "ROW HOUSE CLEARED - NOW TAKE THE STRONGHOLD").
- **Save:** kad_save_v3 gains `"raids": {id: {cleared, dead[]}, sh_done}`.
- **Test hooks:**
  - `--raidgo=ID[:KICK]`, `--raidexit=s`, `--libtest=ID`.
  - Standalone: `--mode=raid --raidblock=ID [--raiddead=i,j]`.
  - Log lines: RAIDIN, RAIDOUT, RAIDSPAWN.
- **Box tests:**
  - World→raid→world flow: K-004 and K-014.
  - Liberation chain in both orders: K-004, K-022.
  - Partial-dead respawn: K-043 T3 with 4 dead gives 8 guards and the HVT absent.
  - Bot clears: K-063 (11 kills), K-033 (13 kills, 0 left), K-020 (8 kills, 0 left).
  - Collision audit clean.
  - 72-stronghold teleport audit: 72/72 with guards.
  - 0 SCRIPT ERROR throughout.
- **PC (HD 630). NOTE: the user's KensingtonAfterDark export (PID 6484) was running during all measurements.**
  - K&A outdoor, 25 s, A/B in the same conditions:
    - pre-raids: 76.6 avg / p95 17.9 ms;
    - raids: 76.8 avg / p95 17.6 ms (263 draws vs 262).
    - So the raids cost about 0. The drop from 98.7 comes from the second game running.
  - Raid K-063 T5, bot, 40 s: 77.8 avg / p95 18.6 ms (ground 75.2, street 70.6, upstairs 100.2). Two spikes: 122 ms at the breach and 100 ms in the front room.
  - PC headless world flow: RAIDIN/RAIDOUT OK, 0 SCRIPT ERROR.
- **Deploy:**
  - Copied: scripts/game/{raid,raids,main,world,strongholds,population,game_hud,level,voice}.gd, scripts/assets.gd, data/raids.json, tools/build_raids.py.
  - assets.gd and voice.gd carry the playtest res_or_exe changes that were only on the box. The new main.gd needs them.
  - Backups are in E:\UnderTheEl_v2\backups\pre_raids_20261205\, including the user's save. The save was restored after the tests.
- **Shots:** uploads/ute_v2_assets/raid_door_marker.png, raid_door_marker_far.png, raid_breach.png, raid_interior_fight.png, raid_entry_hallway.png, raid_territory_map.png.
- **Gaps:**
  - The interior is the same AF-5 house every time; there's no mirrored or alternate layout.
  - The breach plays on the raid scene's own street set, not the open-world street.
  - The door marker is procedural, not a model.
  - A stronghold diamond turns green on the map before the block liberates when its raid is pending.
  - F at the door kicks, but F is also the shove near residents.
  - The street exit and death exit are not bot-tested on the PC.
  - The friend export was not rebuilt and has no raids.

## 2026-12-05 04:40 ET — Unique raid house layouts (t92u) — IN PROGRESS log
- State: PC E:\UnderTheEl_v2 untouched (still the t91u build; hashes match the box pre-t92u backup). Box backup: backups_layouts/pre_layouts_scripts_data.tgz.
- Done on box: tools/layout_specs.py + tools/build_layouts.py -> data/raid_layouts.json (9 new layouts + K-063 original);
  raid.gd layout interpreter (_build_lay, _spawn_lay, per-floor groups, vislinks, in-room detours via hubs/obstacles),
  --raidaudit / --raidtp / --clearall test hooks; raids.gd "lay" save migration; main.gd passes lay; raids.json boss = layout HVT room;
  player.gd F-at-raid-door no shove; game_hud.gd amber stronghold icon + legend; bot.gd hunt unstick; tools/draw_layouts.py.
- Audit pass (before nav-detour change): all 9 new layouts 0 issues.
- Next: re-audit, bot-clear all 10 (--clearall), open-world audits, deploy, PC FPS, report.
- 05:xx ET resume: PC verified untouched (pre-t92u hashes, no raid_layouts.json on E:), nothing to restore. Fixed parse error in raid.gd _detour (untyped `c`). Re-audit with hubs/detours: 9 new layouts ok=true issues=0, 0 SCRIPT ERROR; K-063 orig baseline 10 tight-spot issues (unchanged by design). Floor-plan PNG re-rendered. Bot --clearall batch running.
- Bot nav fixes (raid.gd): stair-commit in nav_step (finish a flight instead of turning round mid-ramp when room_of flips), stairwell exit in _detour (leave a stair rect by the flight end you're level with), hub-vs-corner cheapest choice (no turning back to the hub). K-020 now clears 8/8 in 40 s. Debug "alive" guard lines in RAIDLOG when <=3 left. Re-running full --clearall batch.
- K-043 stuck behind open kitchen door leaf: leaf rects now in obst (build_layouts), _detour tests bare obstacle when standing in its padding. K-043 clears 12/12 in 91 s.
- 05:27 ET: final audit (post leaf/detour fix): 9 new layouts ok issues=0, 0 SCRIPT ERROR; K-063 baseline 10. PC backup made: E:\UnderTheEl_v2\backups\pre_layouts_20261205 (6 scripts, raids.json, AF7, save md5 FFCF84C2...). Final --clearall batch running (started 05:25).
- 05:27 ET: DEPLOYED to E:\UnderTheEl_v2 (11 files, hashes verified). Next: PC perftests K-068/K-045/K-033.
- 05:30 ET: PC perf (HD 630, novsync, inside ground floor, 25 s): K-068 119.7 fps avg / p99 10.8 ms (1 load hitch 69 ms); K-045 137.8 / p99 10.7 ms; K-033 126.4 / p99 10.4 ms (1 hitch 61 ms). 0 SCRIPT ERROR in PC logs. Save restored, md5 FFCF84C2... verified. No Godot left running.
- 05:30 ET: screenshots copied to /workspace/uploads/ute_v2_assets/raid_K-068_hq_parlor.png, raid_K-033_corner_store_shop.png, raid_K-045_twin_knockthrough_fight.png, raid_K-022_annex.png; floor plans raid_floorplans_all10.png.
- 05:34 ET: FINAL bot --clearall batch: all 10 raid_done, 0 alive, 0 SCRIPT ERROR. K-004 32.9s 8/8, K-020 45.3s 8/8, K-014 58.6s 10/10, K-022 93.3s 10/10, K-039 63.7s 12/12, K-043 85.5s 12/12, K-033 73.8s 15/15, K-045 81.4s 15/15, K-068 127.8s 18/18, K-063 78.0s 18/18. 72-stronghold audit running.
- amber pending-stronghold map shot: raid_map_amber_pending_stronghold.png (0 SCRIPT ERROR)
- 05:36 ET: save migration test (box save, restored after): pre-t92u K-004 dead=[1,2] -> 'RAIDS layout changed, crews reset: [K-004]'; same-version K-014 dead=[3] kept (9/10 spawned). 0 SCRIPT ERROR.
- 72-stronghold teleport audit (--shroute=72 --shteleport, no residents, god): 72/72 seen, 72/72 with guards visible, 0 SCRIPT ERROR; spawn max 18.6 ms (box ran it alongside 4 bot sims, earlier solo baseline 5.9 ms).

### t92u DONE — summary (2026-12-05 ~05:40 ET)
- 10 unique raid floor plans (data/raid_layouts.json from tools/layout_specs.py + build_layouts.py; plans PNG via draw_layouts.py). K-063 keeps the original AF-5 house.
- Audits: 9 new layouts 0 issues; K-063 original 10 strict tight-spot notes (unchanged baseline). Bot --clearall: all 10 cleared, 0 SCRIPT ERROR.
- PC (HD 630) inside FPS: K-068 119.7, K-033 126.4, K-045 137.8 avg (p99 <= 10.9 ms). Save restored (md5 FFCF84C2...).
- Fixes: F at raid door no longer shoves residents; pending stronghold icon amber until liberation; save migration resets crews of houses whose plan changed.
- Rollback: E:\UnderTheEl_v2\backups\pre_layouts_20261205 (box: backups_layouts/pre_layouts_scripts_data.tgz).
- Gaps: open collision audit not re-run this pass (open world untouched); friend export not rebuilt; PC perf measured ground floor at spawn of fight only (3 worst houses).
