# KENSINGTON: AFTER DARK (project "Under The El v2") — CONTEXT.md

_Updated 2026-12-04 13:05 EST: Phase 1B (Hong Shing Triad + strongholds) is deployed and PC-checked._

Full project context. Written 2026-12-04 08:30 America/New_York (EST). Box project: `/workspace/ute_v2`; PC project: `E:\UnderTheEl_v2` (PC MJ0792J3).
Deliverables: `/workspace/uploads/ute_v2_assets` = `E:\UnderTheEl_v2\uploads_ute_v2_assets`. Source of truth for design: `DESIGN_DOC.md`. Running log: `AF7_PROGRESS.md` (earlier: AF4/AF5/AF6_PROGRESS.md).

## Chat message log
The full user chat log is in **[CHAT_LOG.md](CHAT_LOG.md)** (191 messages, same folder).

## 1. Game overview and design pillars (from DESIGN_DOC.md)
- **Pitch:** a third-person, open-world tactical action game with urban survival horror, dark comedy and territory liberation, set in Kensington, Philadelphia.
- **Story:** the fictional **Black Lotus Syndicate** runs a distribution network for **Black Lotus**, a fictional synthetic narcotic. The player dismantles the syndicate, rescues residents and restores Kensington block by block.
- **Faction identity:** members are identified only by clothing, insignia, equipment and behaviour, never by ethnicity. The gang, insignia and drug are all fictional.
- **Core loop:** EXPLORE → DISCOVER → RECON → LIBERATE → RESTORE → PROGRESS. It is an open sandbox with no mandatory linear missions. Strongholds are found by exploring, civilian chatter and intel.
- **NPCs:**
  - Cartel combatants in 7 classes, difficulty 1–5: Street Dealer, Lookout, Gunman, Lotus Enforcer, Heavy Enforcer, Lieutenant, Syndicate Commander.
  - The Afflicted. States: dormant 28%, wandering 25%, disoriented 20%, curious 12%, aggressive 10%, frightened 5%, plus vocal, agitated and recovering. The player can avoid, defend (non-lethal is preferred) or help them.
  - Residents with heavy working-class Philadelphia accents. This is mandatory voice direction.
- **Weapons:** only the FN FAL, MP5 and Glock 17.
- **Strongholds:** corner grocery, auto garage, vacant rowhouses, underground, warehouse, nightclub, factory HQ, lab.
  - Stealth and direct approaches are always both valid.
  - The switch from stealth to combat is seamless, with no fail state.
- **Transformation (signature mechanic):** blocks change persistently and visibly from OCCUPIED → LIBERATED → RESTORED. This drives models, lighting, sound, animations, dialogue, traffic and spawns.
- **Territory map:**
  - Blocks are coloured by tier: green for liberated, then yellow, orange, red and dark red.
  - It shows % liberated, strongholds, POIs and district difficulty.
  - It is saved between sessions.
- **Difficulty tiers:** T1 small storefront (3–5 enemies) up to T5 HQ/lab (18–25 enemies plus a boss). Difficulty scales through AI, detection, patrols and class mix, not HP sponges.
- **Dialogue:**
  - The target is 300+ lines, with occupied, liberated and restored pools and NPC↔NPC conversations.
  - Philly slang: "wooder", "youse", "jawn", Wawa, SEPTA, "down the shore".
  - The user's sample lines are canon and used verbatim.
- **Locked art and tech rules:**
  - PS2 look: one atlas per asset, low tris, sheet-based textures, 17-bone char_rig.
  - Existing gunplay, cover and squad AI are locked.

## 2. Tech setup
- **Engine:** Godot **4.7.2 stable**, **Compatibility / OpenGL3** renderer. ANGLE is off (`force_angle_on_devices=[]`), which doubled FPS on the HD 630.
  - PC exe: `E:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe` (plus `_console.exe`).
  - Box headless exe: `/workspace/godot_box/Godot_v4.7.2-stable_linux.x86_64`.
- **Rendering:**
  - Internal render is **854×480** (16:9) in a SubViewport, upscaled nearest-neighbour (PS2 chunky).
  - Window design size is 1280×720 with stretch = keep. 16:9 fills the screen; other aspects letterbox. The launchers run fullscreen.
  - Hor+ FOV with vertical 72° (ADS 46–56°).
  - Fixed 60 Hz physics with interpolation.
- **Target hardware:** Intel **HD 630** (i7-7700) at **60+ fps**, with p95 ≤ 16.7 ms at the densest spot.
- **Main scene:** `gallery.tscn` (asset gallery). The game is `res://game.tscn` and must be passed explicitly on the command line.
- **Launchers** (in `E:\UnderTheEl_v2`):
  - `KENSINGTON.bat`: open world, title menu, fullscreen. Desktop shortcut "Kensington After Dark.lnk" points here.
  - `PLAY.bat`: street mission.
  - `RAID.bat`: rowhouse CQB raid.
  - `RANGE.bat`: test range.
  - `FEEL_TEST.bat`: latency, DPS/TTK and perf JSON.
  - `GALLERY.bat`.
  - `SHOTS_*.bat`: contact sheets.
- **CLI flags** (after `--`):
  - Modes: `--mode=mission|range|raid|open|menu`.
  - Bots and demos: `--demo=<loco|vault|aim_fire|reload|cover|melee|mission|dps|raid>` and `--walk[=el|grid|curb]` (bot walks).
  - Map and camera: `--showmap`, `--aerial=x,z,h,yaw,pitch`, `--at=x,z,yaw,y` (teleport), `--cam=side`.
  - Captures: `--shot=t1,t2 --tag=NAME` (writes `shots/look_NAME_0.png`) and `--bigshot` (2× render).
  - Tests: `--perftest=<sec>` (writes `shots/perf_<mode>.json`), `--audit` (collision audit, `shots/audit_open_TAG.json`), `--feeltest`.
  - Options: `--novsync`, `--god`/`--nogod`, `--aistats`, `--maxtime=s`.
  - Old looks: `--lookc13` / `--lookold`.
  - Perf knobs: `--lamps=N`, `--rload=m`.
- **Build chain:**
  - Open world: `tools/build_world_osm.py && tools/build_philly.py`. The order matters because build_philly rewrites data/world.json.
  - Textures: `tools/make_facades.py` and `tools/make_grime.py`.
  - Pack: `python3 tools/pack_game.py OUT.zip`, then deploy with Expand-Archive -Force into `E:\UnderTheEl_v2`. PowerShell is run directly, with no -Command wrapper.
  - Python venv on the box: `/workspace/kad_venv`.
- **Save:** `user://save/kad_save_v3.json` (version 3, map `osm_clearfield_tioga_g_frankford`).
  - F5 saves, and the game autosaves every 30 s and on quit.
  - Godot user data: `%APPDATA%\Godot\app_userdata\Under The El v2 - Asset Library\`.

## 3. Passes done (key results)
- **Art pass:**
  - Environment kits come from the user's sheets: street, rowhouse, underground and indoor GLBs, each on one atlas.
  - Characters and heroes use the 17-bone rig. The green tactical HUD matches the target shots (ENV_READY.txt).
- **Guns (AF-4):** `build_guns_v2.py`, restyled to the reference photos.
  - FN FAL: 664 tris, olive furniture.
  - MP5: 712 tris, side-fold skeletal stock, red selector.
  - Glock 17: 296 tris.
  - Native GL instead of ANGLE took the mission from 23 to 64 fps (WEAPONS_READY.txt).
- **c11 visibility:** less fog and less glossy ground; it cost nothing in perf.
- **c13 fluid motion:** all springs use implicit Euler.
  - Bone jerk p99 went from 35 to 16.4, and camera jerk max from 2.52 to 0.205.
  - Feel: FAL TTK 0.25 s, MP5 0.283 s, input→frame 15 ms.
  - Clips are in uploads as `fluid_*`.
- **c14 lighting:** brighter ambient, moon and sodium, still a violet night (ANIM_READY.txt). `--lookc13` restores the old lighting.
- **Raid c15–c16e (AF-5):** rowhouse trap-house CQB (`raid.gd`).
  - Doors open, kick and breach, with flashbang and slow-mo.
  - 3 floors plus a basement stash, and side routes through House B and the alley.
  - c16 reworked sightlines, brightness, the front door and cover (RAID_READY.txt).
- **AI v2 (whole game):**
  - Shared `npc.gd` combat AI with cover steps, squad tokens, cached LOS and staggered updates. It is used by both the mission and the raid.
  - Validated without god mode (`--nogod --aistats`).
- **Widescreen (AF-6):** 854×480 16:9 SVP, Hor+.
  - Raid 76.8 fps, mission 78.8 fps on the HD 630.
- **1A open world (AF-7):**
  - 187 blocks traced from the map reference (2.15×1.92 km) and 6 El stations.
  - 96 m chunk streaming, territory map, title menu, save, desktop shortcut.
  - Walking 92.8 fps.
- **1A.2 Philly streets:** rebuilt to real Philly dimensions (PHILLY_STREETS.md).
  - Roads: residential 8.0 m curb to curb, little streets 5.2 m, Kensington Ave 15 m (El columns 0.5 m off the curb).
  - Sidewalks 2.3 m (3.0 m on the Ave), curb 0.15 m, corner radius 3 m, crosswalk 3 m.
  - Rowhouses: frontage 4.4–5.0 m, height 7.6/10.4 m, depth 11.5 m. Rear alley 3.2 m, yard wall 1.9 m, stoop 3×0.18 m.
  - Collision audit clean. Grid walk 5.6 km with 0 nudges.
  - PC: grid walk 74 fps, K&A 70 fps.
- **1A.3 map cut, grime, banner and compass (DONE, see below):**
  - **Bounds** come from real OSM streets, at about 0.8–1.0× scale (≈1.06 × 0.86 km, 0.71 km²):
    - Clearfield St (S), Tioga St (N), G St (W), Frankford Ave (E).
    - Corners: SW Kensington & Clearfield (0,0); SE Frankford & Clearfield (257,378); NE Frankford & Tioga (1059,-179); NW G & Tioga (113,-684).
  - **Blocks:** 72 blocks from the OSM network, tiers 15/14/15/14/14.
    - Districts: Lower Kensington T1.3 (12), Kensington & Allegheny T1.6 (13), Harrowgate T3.9 (29), G St / Tioga T3.6 (18).
  - **El and stations:** the El runs 977 m inside the map. Stations: **Allegheny** (inside) and **Tioga** (on the N edge).
  - **Edges:** facade ring on the far side of the border streets. All 40 exits are dead-end stubs with a police barricade (chain-link plus jersey barriers and cones) and backed-up cars behind it. There are no invisible walls.
  - **Data versions:** blocks, territory and save are all version 3.
  - **Grime:**
    - Facade atlas 8×4: dim warm windows, only 55% lit, blinds and sealed windows. 20% abandoned or boarded, more in higher tiers.
    - Storefronts: LAUNDROMAT, CHINESE TAKE OUT, BEER DELI, CHECK CASHING, FOOD MARKET, WIRELESS, BARBER, FOR LEASE, with roll-down shutters.
    - Lots and street furniture: 237 vacant lots with rusted chain-link, 1075 graffiti tags, 1049 window AC units, 6 awning colours, wire tangles and 59 sneakers on wires.
    - Ground: 5508 decals (litter, cracks, potholes, patches, matte puddles). No needles.
    - Lights: sodium lamps, 58 of 291 dead.
    - Under the El: rusty pillars, 55 light shafts and 16 steam manholes.
  - **HUD:**
    - GTA-style street banner (~3.2 s) with "X & Y" intersections plus block id, district and tier.
    - Persistent street label and heading under the minimap.
    - Rotating N/E/S/W compass on the minimap.
    - Territory map with the red border, border street names and an N arrow.
    - HUD scale fix for bigshot.
    - The minimap is now one cached mesh: hud_draw went from 2.2 to 1.1 ms on the PC.

### 1A.3 status: DONE (PHASE1A3_READY.txt, 2026-12-04 08:40 EST)
- Deployed to `E:\UnderTheEl_v2`.
- Collision audit clean on the box and the PC (148 chunks, 18.7k probes, 41.6k sweep rays): 0 invisible walls, 0 walk-through, 0 SCRIPT ERROR.
- Bot walks:
  - El: 965 m, 40/40 waypoints, 0 nudges.
  - Grid: 2695 m, 313/313 waypoints, 6 nudges (orbit/stuck detection added; the route points sit inside obstacles).
  - Curb: 39/40.
- Launchers: KENSINGTON, PLAY and RAID all start with 0 SCRIPT ERROR.
- Screenshots: kensington_01..07 and kensington_compare.

**PC FPS** (HD 630, 1280×720 window, novsync). The PC was at 100% CPU from other processes during every run.

| spot | avg fps | p95 ms |
|---|---|---|
| **K&A, the densest spot (final read)** | **80.9** | **14.6** |
| under the El, north | 67–76 | 15.3–17.4 |
| residential | 65.7–65.8 | 17.8–17.9 |
| corner store | 68–69 | 16.3–16.6 |
| El walk | 66–67 | 17.1–17.6 |
| grid walk | 65.8–67.3 | 17.3–17.5 |

**Still open:**
- p95 is over 16.7 ms away from K&A while the PC is loaded. Re-measure when the PC is idle.
- Grid walk route points that fall inside obstacles (6 nudges).

### Phase 1B (part 1): Hong Shing Triad + strongholds on all 72 blocks (2026-12-04, box-verified and deployed to the PC)
- **One crime faction:** the HONG SHING TRIAD (三合會, white dragon, red 洪 seal), a Chinese drug cartel from `reference/sheet_enemy_faction.jpg`. It is the design doc's Black Lotus Syndicate.
  - It owns every stronghold. There are no rival gangs.
  - The other future NPCs are only residents and the Afflicted, both deferred to a later pass on the user's order (t67u).
  - Old generic gang models are remapped in `level.spawn_npc`, so PLAY, RAID and the open world all field Hong Shing.
- **Looks:** built by `tools/build_characters.py` with NSCALE=0.5, using 256² atlases on the 17-bone rig.
  - `hst_dealer` (1567 tris): black tracksuit with white stripes, white tee, gold chain, baggy denim, white sneakers. Glock, HP 100, armor 10, speed 110%.
  - `hst_enforcer` (2438 tris): conical straw hat, black tank, tattooed arms, gold back dragon, black plate carrier, cargo pants. MP5, HP 150, armor 50.
  - `hst_boss` (1567 tris): black jacket with gold embroidery, red shirt, sunglasses, goatee. FAL, HP 200, armor 100, speed 80%.
  - Armor reduces body damage by armor/250.
  - The 7 design classes map to the 3 looks: lookout/dealer → dealer, gunman/enforcer → enforcer, lieutenant/commander → boss.
  - Comparison: `faction_compare_sheet.png`. The looks are close in palette and silhouette, with no cigarette or face detail. The tri budget of 800–1300 is not met; that waits for the 1C full models.
- **Strongholds** (`tools/build_strongholds.py` → `data/strongholds.json`, runtime in `scripts/game/strongholds.gd`):
  - 72/72 blocks: T1 15 corner fronts, T2 14 trap houses, T3 15 distribution houses, T4 14 fortified compounds, T5 14 triad HQs. Some are fortified lots.
  - 413 guards and 286 cover props in total, with spots validated against the collision layout.
  - Guards per tier: T1 3, T2 5, T3 6, T4 7 including a lieutenant, T5 8 including a commander.
  - Branding: 三合會 / HONG SHING sign, two red dragon flags and a 三合會 duffel stash (`tools/make_triad.py`).
  - Streaming: branding within 130 m, props within 90 m, guards within 62 m. At most 2 strongholds are manned at once; guards are removed past 110 m unless the alarm is up.
  - Stealth hook: a lookout with 36 m vision raises an ALARM that alerts the whole stronghold.
  - Kill every guard, then grab the duffel to LIBERATE the block. This autosaves (save v3, same format) and turns the block green on the minimap and territory map.
  - Markers: red diamonds on the minimap and territory map, plus a HUD line such as "HONG SHING STRONGHOLD K-023 T2 TRAP HOUSE 5/5 GUARDS [ALARM]".
- **Verify (box):**
  - Audit clean, 0 SCRIPT ERROR.
  - K-001 T1: cleared by the bot in 7.3 s with no god mode, HP 100.
  - K-050 T5: the HQ alarm also pulls in K-042 T4 next door, and the player dies (hard, as intended).
  - **PC (13:05 EST):** deployed to E:\\UnderTheEl_v2. Audit clean, 0 SCRIPT ERROR, launchers OK.
  - **FPS:** K&A 92.8 avg (p95 13.3 ms). T1 fight 109.8 (p95 11.3). T5+T4 fight (17 guards) 73.9 (p95 17.0, one 391 ms spawn hitch). See AF7_PROGRESS.md.

## 4. COMPLETE INVENTORY (generated by tools/make_context_inventory.py — rerun to refresh)

### 4a. Game source files (generated)

| path | size | purpose |
|---|---|---|
| `FEEL_TEST.bat` | 790 B | Automated feel test: input-to-frame latency (real OS mouse events) + DPS/TTK per weapon, then a 20 s |
| `GALLERY.bat` | 104 B |  |
| `KENSINGTON.bat` | 205 B | launcher: game.tscn --mode=menu (fullscreen) |
| `PLAY.bat` | 208 B | launcher: game.tscn --mode=mission (fullscreen) |
| `RAID.bat` | 205 B | launcher: game.tscn --mode=raid (fullscreen) |
| `RANGE.bat` | 193 B | launcher: game.tscn --mode=range |
| `SHOTS_ENV.bat` | 175 B | renders --shots=env contact sheets |
| `SHOTS_HEROES.bat` | 156 B | renders --shots=heroes contact sheets |
| `SHOTS_TARGET.bat` | 178 B | renders --shots=target contact sheets |
| `SHOTS_WEAPONS.bat` | 179 B | renders --shots=weapons contact sheets |
| `gallery.tscn` | 150 B | scene |
| `game.tscn` | 149 B | scene |
| `project.godot` | 918 B | Godot project settings (Compatibility/GL, 1280x720 window, stretch keep) |
| `data/facades.json` | 2.0 KB | facade atlas variant table (32 cells: rowhouses, abandoned, storefront types) from make_facades.py |
| `data/osm_kensington.json` | 183.2 KB | OpenStreetMap extract (ODbL): 840 street/subway ways + El station nodes for Clearfield/Tioga/G/Frankford |
| `data/strongholds.json` | 41.5 KB |  |
| `data/world.json` | 78.4 KB | open-world map data v3: REGION/bounds + border names, 72 blocks (id/tier/district/kind/polys), El + el_inside, stations, streets, mouths, spawn, walk routes, POIs (build_world_osm.py + build_philly.py) |
| `data/world_layout.json` | 3.8 MB | open-world 96 m chunk layout: MultiMesh instances (houses, props, decals, graffiti, lamps) + collision boxes per chunk (build_philly.py) |
| `scripts/assets.gd` | 2.5 KB | Runtime GLB loading (no editor import needed) + PS2-style material fix-up. |
| `scripts/char_rig.gd` | 7.8 KB | Procedural posing/animation for the UTE skinned humanoids (17 bones, rest pose = identity rotations, |
| `scripts/gallery.gd` | 50.7 KB | UNDER THE EL v2 - asset gallery. Renders at 854x480 16:9 (nearest upscale) in a night/drizzle look. |
| `scripts/hud.gd` | 2.5 KB | PS2-style HUD mock (matches the street sheet's in-engine examples): LIFE segments (bottom-left), |
| `scripts/hud_green.gd` | 5.2 KB | Green tactical HUD (matches reference/target_shot_1..4): thin health bar top-left, teal-green minimap top-right |
| `scripts/view_res.gd` | 251 B | Shared 16:9 sizes: cheap PS2-chunky internal render, and the window design size. |
| `scripts/game/actor.gd` | 23.6 KB | Procedural, layered animation for the shared 17-bone UTE rig (rest pose = identity, faces +Z, left = +X). |
| `scripts/game/audio.gd` | 2.4 KB | Tiny runtime SFX system: WAVs loaded straight from disk (no import), pooled 3D + 2D players. |
| `scripts/game/blocks.gd` | 5.9 KB | AF-7 block data layer: every block of the map with id, tier, status, district, kind (+ discovery / POIs). |
| `scripts/game/bot.gd` | 13.9 KB | Scripted input driver for verification captures and automated feel/perf tests. Drives the real player |
| `scripts/game/fx.gd` | 8.4 KB | Pooled, allocation-free combat FX: tracers, muzzle light, impact sparks/dust, blood puffs, bullet holes, |
| `scripts/game/game_hud.gd` | 25.0 KB | Gameplay HUD on top of the green tactical HUD (hud_green.gd): bloom crosshair, hitmarkers, Fortnite-style |
| `scripts/game/level.gd` | 31.3 KB | Builds and runs a playable level inside the 854x480 (16:9) SubViewport: |
| `scripts/game/main.gd` | 24.1 KB | Entry point for PLAY / RANGE / FEEL_TEST. Renders the 3D world + HUD into an 854x480 (16:9) SubViewport shown |
| `scripts/game/npc.gd` | 31.5 KB | NPCs on the shared procedural actor: K&A enemies (rifleman / rusher / pistol guard / heavy), squadmates |
| `scripts/game/player.gd` | 28.4 KB | Third-person player controller: tight Fortnite-style gunplay on a PS2-era tactical body. |
| `scripts/game/prof.gd` | 396 B | Tiny per-system CPU profiler (microseconds accumulated per frame bucket); dumped into perf_*.json. |
| `scripts/game/raid.gd` | 60.8 KB | AF-5: close-quarters indoor raid (--mode=raid). Kensington trap house under the El. |
| `scripts/game/strongholds.gd` | 8.3 KB | AF-7 Phase 1B: Hong Shing Triad strongholds, one per block (data/strongholds.json from tools/build_strongholds.py). |
| `scripts/game/weapon.gd` | 2.1 KB | Runtime weapon: the v2 GLB (body + part_mag / part_charge / part_slide), ammo, fire timing, muzzle flash, |
| `scripts/game/weapons_db.gd` | 3.1 KB | The only three weapons in the game: FN FAL (assault rifle), MP5 (SMG), Glock 17 (sidearm). |
| `scripts/game/world.gd` | 56.9 KB | AF-7 Phase 1A.2: the open-world Kensington map (--mode=open), Philly street rebuild. |
| `shaders/kad_decal.gdshader` | 851 B | KAD 1A.3 grime decals: one MultiMesh per chunk for all decal kinds; the atlas cell rides in an unused instance scale axis |
| `shaders/kad_house.gdshader` | 1.9 KB | KAD 1A.2 rowhouse: one unit box per house (x -0.5..0.5, y 0..1, z -1..0, front face at z = 0 = local normal +z). |
| `tools/build_characters.py` | 38.4 KB | Skinned low-poly humanoids (realistic proportions, ~1.8 m) with tactical gear, PS2-era fidelity. |
| `tools/build_env_indoor.py` | 20.2 KB | AF-5 indoor raid set (Kensington row-house / trap-house interior), PS2 style. |
| `tools/build_env_rowhouse.py` | 31.0 KB | Kensington row-house district set from reference/sheet_env_rowhouses.jpg -> assets/env/rh_*.glb. |
| `tools/build_env_street.py` | 26.1 KB | Street environment set from reference/sheet_env_street.jpg -> assets/env/*.glb (+ tile textures). |
| `tools/build_env_textures.py` | 20.2 KB | Environment texture set (windows, doors, metal, signs, graffiti, vehicles, train...). Writes assets/tex/*.png. |
| `tools/build_env_underground.py` | 19.0 KB | Underground facility / metro / utility set from reference/sheet_env_underground.jpg -> assets/env/ug_*.glb. |
| `tools/build_guns.py` | 22.3 KB | Low-poly weapons with a shared 256x256 atlas (nearest filtered). Guns point along +Z, Y up; origin = pistol-grip |
| `tools/build_guns_v2.py` | 24.4 KB | Weapons v2 (AF-4): FN FAL (olive polymer furniture), H&K MP5 (side-folding skeletal stock), Glock 17. |
| `tools/build_heroes.py` | 26.8 KB | Hero characters (KENSINGTON: AFTER DARK sheet language): higher-res bodies (~3-5k tris), 512x512 body atlas + |
| `tools/build_layout.py` | 16.8 KB | AF-7 1A: data/world.json -> data/world_layout.json (streamable chunks of instanced buildings/props + collision boxes). |
| `tools/build_philly.py` | 48.0 KB | AF-7 1A.2: Philly street/block generator (replaces build_layout.py). |
| `tools/build_strongholds.py` | 5.6 KB | AF-7 Phase 1B: one Hong Shing Triad stronghold per block -> data/strongholds.json. |
| `tools/build_textures.py` | 3.8 KB | Tiling environment textures (low-res, nearest-filtered in game). Output: assets/tex/*.png |
| `tools/build_world.py` | 4.8 KB | AF-7: trace reference/map_kensington_blocks.jpg -> data/world.json (real scale from the 250 m bar). |
| `tools/build_world_osm.py` | 8.7 KB | AF-7 1A.3: real-street map cut from OpenStreetMap -> data/world.json (raw blocks for tools/build_philly.py). |
| `tools/compare_env.py` | 5.4 KB | Compare boards: sheet crop / ortho front render / 3/4 render, one row per asset. |
| `tools/compare_v3.py` | 2.3 KB | Side-by-side boards: sheet views (left) vs in-engine front/side/back (right) + 3/4, face, street. |
| `tools/debug_philly.py` | 2.3 KB |  |
| `tools/envlib.py` | 5.9 KB | Helpers for sheet-projected environment assets: homography crops, bg removal, atlas packing, baked shading, GLB output. |
| `tools/make_context_inventory.py` | 6.0 KB | Generates the COMPLETE INVENTORY section of CONTEXT.md (script-made, not by hand). |
| `tools/make_facades.py` | 16.5 KB | AF-7 1A.2/1A.3: pixel-art Philly rowhouse facade atlas (8x4 cells of 96x192) + emission map + small textures. |
| `tools/make_grime.py` | 5.3 KB | AF-7 1A.3: Kensington grime textures (PS2-style, small, alpha-cut). |
| `tools/make_hud_icons_v2.py` | 1.4 KB | Green HUD silhouettes for fn_fal / mp5 / glock17, rasterized straight from the builder meshes (side view). |
| `tools/make_overview.py` | 2.3 KB | AF-7 1A: annotate the in-engine top-down render (--aerial=665,-293,1750,0,-90 --bigshot) -> world_overview.png |
| `tools/make_ref_compare.py` | 1.6 KB | Reference vs ours compare board for the three AF-4 guns -> weapons_ref_compare.png |
| `tools/make_sfx.py` | 4.8 KB | Procedural PS2-ish SFX (22.05 kHz mono 16-bit WAV) for the gunplay prototype. No samples, all synthesized. |
| `tools/make_sfx_raid.py` | 2.1 KB | AF-5 raid sfx (22.05 kHz mono 16-bit, same as tools/make_sfx.py): door kick, breach charge, flashbang, door creak, tv hum. |
| `tools/make_sheets.py` | 2.1 KB | Compose model-sheet style comparison boards from gallery shots (front/side/back/3-4 + face/gear + street + spec). |
| `tools/make_triad.py` | 2.1 KB | AF-7 1B: Hong Shing Triad branding textures (PS2 small, nearest): storefront sign, hanging flag, duffel, map icon. |
| `tools/make_turnarounds.py` | 703 B |  |
| `tools/meshlib.py` | 22.3 KB | Tiny low-poly modelling kit + GLB writer (no deps beyond numpy/PIL). |
| `tools/pack_game.py` | 731 B |  |
| `tools/paint.py` | 4.1 KB | Procedural low-res texture painting helpers (numpy/PIL). Images are float32 HxWx3 in 0..1. |
| `tools/sheet_crop.py` | 3.7 KB | Crop FRONT/SIDE/BACK/FACE/GEAR from a KENSINGTON: AFTER DARK model sheet (1500x1125) and build silhouette masks. |
| `tools/sheet_hero.py` | 31.3 KB | Sheet-driven hero builder (v3): silhouettes from the model-sheet FRONT/SIDE masks -> lofted, skinned low-poly mesh; |
| `tools/patches/refstyle_guns.py` | 8.7 KB | def olive(r, base, seed): |

### 4b. Project assets, docs, shots and backups (E:\UnderTheEl_v2 = /workspace/ute_v2) (generated)


**./** — 18 files, 261.3 KB

- `AF4_PROGRESS.md` 11.6 KB — project document
- `AF5_PROGRESS.md` 11.1 KB — project document
- `AF6_PROGRESS.md` 1.5 KB — project document
- `AF7_PLAN.md` 2.9 KB — project document
- `AF7_PROGRESS.md` 17.8 KB — project document
- `ANIM_READY.txt` 1.3 KB — phase readiness note
- `CHAT_LOG.md` 59.4 KB — project document
- `CONTEXT.md` 121.3 KB — project document
- `CONTEXT_READY.txt` 376 B — phase readiness note
- `DESIGN_DOC.md` 6.6 KB — project document
- `ENV_READY.txt` 10.0 KB — phase readiness note
- `PHASE1A2_READY.txt` 941 B — phase readiness note
- `PHASE1A3_READY.txt` 2.0 KB — phase readiness note
- `PHASE1A_NOTES.md` 2.7 KB — project document
- `PHASE1A_READY.txt` 531 B — phase readiness note
- `PHILLY_STREETS.md` 4.9 KB — project document
- `RAID_READY.txt` 3.3 KB — phase readiness note
- `WEAPONS_READY.txt` 3.3 KB — phase readiness note

**assets/characters/** — 80 files, 14.1 MB

- `assets/characters/characters.json` 3.7 KB
- `assets/characters/civ_man.glb` 259.2 KB — character model (17-bone char_rig)
- `assets/characters/civ_man_atlas.png` 83.2 KB
- `assets/characters/civ_man_civ_man_atlas.png` 83.2 KB
- `assets/characters/civ_old.glb` 266.1 KB — character model (17-bone char_rig)
- `assets/characters/civ_old_atlas.png` 81.3 KB
- `assets/characters/civ_old_civ_old_atlas.png` 81.3 KB
- `assets/characters/civ_woman.glb` 259.0 KB — character model (17-bone char_rig)
- `assets/characters/civ_woman_atlas.png` 80.6 KB
- `assets/characters/civ_woman_civ_woman_atlas.png` 80.6 KB
- `assets/characters/enemy_cap.glb` 269.4 KB — character model (17-bone char_rig)
- `assets/characters/enemy_cap_atlas.png` 78.0 KB
- `assets/characters/enemy_cap_enemy_cap_atlas.png` 78.0 KB
- `assets/characters/enemy_hoodie.glb` 249.7 KB — character model (17-bone char_rig)
- `assets/characters/enemy_hoodie_atlas.png` 76.5 KB
- `assets/characters/enemy_hoodie_enemy_hoodie_atlas.png` 76.5 KB
- `assets/characters/enemy_jacket.glb` 254.3 KB — character model (17-bone char_rig)
- `assets/characters/enemy_jacket_atlas.png` 77.5 KB
- `assets/characters/enemy_jacket_enemy_jacket_atlas.png` 77.5 KB
- `assets/characters/hero_choi.glb` 714.8 KB — character model (17-bone char_rig)
- `assets/characters/hero_choi_body.png` 247.2 KB
- `assets/characters/hero_choi_face.png` 57.2 KB
- `assets/characters/hero_choi_hero_choi_body.png` 247.2 KB
- `assets/characters/hero_choi_hero_choi_face.png` 57.2 KB
- `assets/characters/hero_ka_guard.glb` 585.0 KB — character model (17-bone char_rig)
- `assets/characters/hero_ka_guard_body.png` 254.2 KB
- `assets/characters/hero_ka_guard_face.png` 63.2 KB
- `assets/characters/hero_ka_guard_hero_ka_guard_body.png` 254.2 KB
- `assets/characters/hero_ka_guard_hero_ka_guard_face.png` 63.2 KB
- `assets/characters/hero_miller.glb` 761.5 KB — character model (17-bone char_rig)
- `assets/characters/hero_miller_body.png` 258.1 KB
- `assets/characters/hero_miller_face.png` 60.0 KB
- `assets/characters/hero_miller_hero_miller_body.png` 258.1 KB
- `assets/characters/hero_miller_hero_miller_face.png` 60.0 KB
- `assets/characters/hero_reid.glb` 741.3 KB — character model (17-bone char_rig)
- `assets/characters/hero_reid_body.png` 255.7 KB
- `assets/characters/hero_reid_face.png` 63.0 KB
- `assets/characters/hero_reid_hero_reid_body.png` 255.7 KB
- `assets/characters/hero_reid_hero_reid_face.png` 63.0 KB
- `assets/characters/hst_boss.glb` 208.8 KB — character model (17-bone char_rig)
- `assets/characters/hst_boss_atlas.png` 67.6 KB
- `assets/characters/hst_dealer.glb` 215.0 KB — character model (17-bone char_rig)
- `assets/characters/hst_dealer_atlas.png` 73.7 KB
- `assets/characters/hst_enforcer.glb` 341.3 KB — character model (17-bone char_rig)
- `assets/characters/hst_enforcer_atlas.png` 66.4 KB
- `assets/characters/op_carter.glb` 432.0 KB — character model (17-bone char_rig)
- `assets/characters/op_carter_atlas.png` 86.1 KB
- `assets/characters/op_carter_op_carter_atlas.png` 86.1 KB
- `assets/characters/op_davis.glb` 415.8 KB — character model (17-bone char_rig)
- `assets/characters/op_davis_atlas.png` 83.1 KB
- `assets/characters/op_davis_op_davis_atlas.png` 83.1 KB
- `assets/characters/op_miller.glb` 459.1 KB — character model (17-bone char_rig)
- `assets/characters/op_miller_atlas.png` 81.0 KB
- `assets/characters/op_miller_op_miller_atlas.png` 81.0 KB
- `assets/characters/op_reid.glb` 450.5 KB — character model (17-bone char_rig)
- `assets/characters/op_reid_atlas.png` 77.7 KB
- `assets/characters/op_reid_op_reid_atlas.png` 77.7 KB
- `assets/characters/op_sullivan.glb` 388.6 KB — character model (17-bone char_rig)
- `assets/characters/op_sullivan_atlas.png` 65.6 KB
- `assets/characters/op_sullivan_op_sullivan_atlas.png` 65.6 KB
- `assets/characters/v3_choi.glb` 353.4 KB — character model (17-bone char_rig)
- `assets/characters/v3_choi_body.png` 127.1 KB
- `assets/characters/v3_choi_face.png` 35.6 KB
- `assets/characters/v3_choi_v3_choi_body.png` 127.1 KB
- `assets/characters/v3_choi_v3_choi_face.png` 35.6 KB
- `assets/characters/v3_ka_guard.glb` 347.0 KB — character model (17-bone char_rig)
- `assets/characters/v3_ka_guard_body.png` 127.2 KB
- `assets/characters/v3_ka_guard_face.png` 34.3 KB
- `assets/characters/v3_ka_guard_v3_ka_guard_body.png` 127.2 KB
- `assets/characters/v3_ka_guard_v3_ka_guard_face.png` 34.3 KB
- `assets/characters/v3_miller.glb` 328.7 KB — character model (17-bone char_rig)
- `assets/characters/v3_miller_body.png` 128.4 KB
- `assets/characters/v3_miller_face.png` 30.9 KB
- `assets/characters/v3_miller_v3_miller_body.png` 128.4 KB
- `assets/characters/v3_miller_v3_miller_face.png` 30.9 KB
- `assets/characters/v3_reid.glb` 356.1 KB — character model (17-bone char_rig)
- `assets/characters/v3_reid_body.png` 132.4 KB
- `assets/characters/v3_reid_face.png` 35.1 KB
- `assets/characters/v3_reid_v3_reid_body.png` 132.4 KB
- `assets/characters/v3_reid_v3_reid_face.png` 35.1 KB

**assets/env/** — 442 files, 12.3 MB

- `assets/env/barrier_concrete.glb` 20.3 KB
- `assets/env/barrier_concrete_atlas.png` 15.8 KB — env model atlas texture
- `assets/env/barrier_concrete_barrier_concrete_atlas.png` 15.8 KB — env model atlas texture
- `assets/env/barrier_jersey_yellow.glb` 22.5 KB
- `assets/env/barrier_jersey_yellow_atlas.png` 17.9 KB — env model atlas texture
- `assets/env/barrier_jersey_yellow_barrier_jersey_yellow_atlas.png` 17.9 KB — env model atlas texture
- `assets/env/bld_rowhouse.glb` 239.6 KB
- `assets/env/bld_rowhouse_atlas.png` 178.3 KB — env model atlas texture
- `assets/env/bld_rowhouse_bld_rowhouse_atlas.png` 178.3 KB — env model atlas texture
- `assets/env/bld_rowhouse_brick.png` 11.0 KB
- `assets/env/bld_rowhouse_concrete.png` 10.8 KB
- `assets/env/bld_rowhouse_roof.png` 10.6 KB
- `assets/env/bld_shop.glb` 194.2 KB
- `assets/env/bld_shop_atlas.png` 164.4 KB — env model atlas texture
- `assets/env/bld_shop_bld_shop_atlas.png` 164.4 KB — env model atlas texture
- `assets/env/bld_shop_concrete.png` 10.8 KB
- `assets/env/bld_shop_roof.png` 10.6 KB
- `assets/env/bld_warehouse.glb` 191.8 KB
- `assets/env/bld_warehouse_atlas.png` 153.7 KB — env model atlas texture
- `assets/env/bld_warehouse_bld_warehouse_atlas.png` 153.7 KB — env model atlas texture
- `assets/env/bld_warehouse_concrete.png` 10.8 KB
- `assets/env/bld_warehouse_corrugated.png` 8.3 KB
- `assets/env/decal_puddle.png` 534 B
- `assets/env/det_ac_unit.glb` 29.0 KB
- `assets/env/det_ac_unit_atlas.png` 24.0 KB — env model atlas texture
- `assets/env/det_ac_unit_det_ac_unit_atlas.png` 24.0 KB — env model atlas texture
- `assets/env/det_elec_box.glb` 27.1 KB
- `assets/env/det_elec_box_atlas.png` 21.2 KB — env model atlas texture
- `assets/env/det_elec_box_det_elec_box_atlas.png` 21.2 KB — env model atlas texture
- `assets/env/det_meter_boxes.glb` 19.4 KB
- `assets/env/det_meter_boxes_atlas.png` 9.7 KB — env model atlas texture
- `assets/env/det_meter_boxes_det_meter_boxes_atlas.png` 9.7 KB — env model atlas texture
- `assets/env/el_section.glb` 159.5 KB — El (elevated train) structure piece
- `assets/env/el_section_atlas.png` 55.4 KB — env model atlas texture
- `assets/env/el_section_el_section_atlas.png` 55.4 KB — env model atlas texture
- `assets/env/el_section_rustdark.png` 8.6 KB — El (elevated train) structure piece
- `assets/env/env_rowhouse.json` 4.2 KB
- `assets/env/env_street.json` 2.0 KB
- `assets/env/env_underground.json` 2.3 KB
- `assets/env/fence_chainlink.glb` 36.0 KB
- `assets/env/fence_chainlink_atlas.png` 2.3 KB — env model atlas texture
- `assets/env/fence_chainlink_chainlink.png` 16.8 KB
- `assets/env/fence_chainlink_fence_chainlink_atlas.png` 2.3 KB — env model atlas texture
- `assets/env/fence_gate.glb` 35.4 KB
- `assets/env/fence_gate_atlas.png` 2.3 KB — env model atlas texture
- `assets/env/fence_gate_chainlink.png` 16.8 KB
- `assets/env/fence_gate_fence_gate_atlas.png` 2.3 KB — env model atlas texture
- `assets/env/grass_tufts.glb` 40.2 KB
- `assets/env/grass_tufts_atlas.png` 37.6 KB — env model atlas texture
- `assets/env/grass_tufts_grass_tufts_atlas.png` 37.6 KB — env model atlas texture
- `assets/env/prop_barrel.glb` 29.5 KB
- `assets/env/prop_barrel_atlas.png` 23.2 KB — env model atlas texture
- `assets/env/prop_barrel_prop_barrel_atlas.png` 23.2 KB — env model atlas texture
- `assets/env/prop_dumpster_green.glb` 31.8 KB
- `assets/env/prop_dumpster_green_atlas.png` 20.0 KB — env model atlas texture
- `assets/env/prop_dumpster_green_prop_dumpster_green_atlas.png` 20.0 KB — env model atlas texture
- `assets/env/prop_dumpster_red.glb` 38.9 KB
- `assets/env/prop_dumpster_red_atlas.png` 27.1 KB — env model atlas texture
- `assets/env/prop_dumpster_red_prop_dumpster_red_atlas.png` 27.1 KB — env model atlas texture
- `assets/env/prop_mailbox.glb` 22.9 KB
- `assets/env/prop_mailbox_atlas.png` 12.8 KB — env model atlas texture
- `assets/env/prop_mailbox_prop_mailbox_atlas.png` 12.8 KB — env model atlas texture
- `assets/env/prop_news_box.glb` 17.8 KB
- `assets/env/prop_news_box_atlas.png` 14.0 KB — env model atlas texture
- `assets/env/prop_news_box_prop_news_box_atlas.png` 14.0 KB — env model atlas texture
- `assets/env/prop_pallet.glb` 27.5 KB
- `assets/env/prop_pallet_atlas.png` 11.7 KB — env model atlas texture
- `assets/env/prop_pallet_prop_pallet_atlas.png` 11.7 KB — env model atlas texture
- `assets/env/prop_phone_booth.glb` 22.5 KB
- `assets/env/prop_phone_booth_atlas.png` 16.3 KB — env model atlas texture
- `assets/env/prop_phone_booth_prop_phone_booth_atlas.png` 16.3 KB — env model atlas texture
- `assets/env/prop_trash_bags.glb` 18.1 KB
- `assets/env/prop_trash_bags_atlas.png` 8.5 KB — env model atlas texture
- `assets/env/prop_trash_bags_prop_trash_bags_atlas.png` 8.5 KB — env model atlas texture
- `assets/env/prop_trash_can.glb` 23.3 KB
- `assets/env/prop_trash_can_atlas.png` 17.5 KB — env model atlas texture
- `assets/env/prop_trash_can_prop_trash_can_atlas.png` 17.5 KB — env model atlas texture
- `assets/env/rh_abandoned.glb` 168.5 KB — rowhouse/street kit model or texture
- `assets/env/rh_abandoned_atlas.png` 104.5 KB — env model atlas texture
- `assets/env/rh_abandoned_rh_abandoned_atlas.png` 104.5 KB — env model atlas texture
- `assets/env/rh_abandoned_rh_brick.png` 6.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_abandoned_rh_brickdark.png` 7.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_abandoned_rh_roof.png` 7.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_awning_1.glb` 32.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_awning_1_atlas.png` 14.2 KB — env model atlas texture
- `assets/env/rh_awning_1_cards.png` 14.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_awning_1_rh_awning_1_atlas.png` 14.2 KB — env model atlas texture
- `assets/env/rh_awning_2.glb` 24.1 KB — rowhouse/street kit model or texture
- `assets/env/rh_awning_2_atlas.png` 10.0 KB — env model atlas texture
- `assets/env/rh_awning_2_cards.png` 10.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_awning_2_rh_awning_2_atlas.png` 10.0 KB — env model atlas texture
- `assets/env/rh_awning_3.glb` 27.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_awning_3_atlas.png` 11.4 KB — env model atlas texture
- `assets/env/rh_awning_3_cards.png` 11.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_awning_3_rh_awning_3_atlas.png` 11.4 KB — env model atlas texture
- `assets/env/rh_barrier_concrete.glb` 20.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_barrier_concrete_atlas.png` 15.9 KB — env model atlas texture
- `assets/env/rh_barrier_concrete_rh_barrier_concrete_atlas.png` 15.9 KB — env model atlas texture
- `assets/env/rh_barrier_jersey.glb` 23.1 KB — rowhouse/street kit model or texture
- `assets/env/rh_barrier_jersey_atlas.png` 18.5 KB — env model atlas texture
- `assets/env/rh_barrier_jersey_rh_barrier_jersey_atlas.png` 18.5 KB — env model atlas texture
- `assets/env/rh_bay_window.glb` 26.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_bay_window_atlas.png` 22.1 KB — env model atlas texture
- `assets/env/rh_bay_window_rh_bay_window_atlas.png` 22.1 KB — env model atlas texture
- `assets/env/rh_cellar_door.glb` 24.3 KB — rowhouse/street kit model or texture
- `assets/env/rh_cellar_door_atlas.png` 18.1 KB — env model atlas texture
- `assets/env/rh_cellar_door_rh_cellar_door_atlas.png` 18.1 KB — env model atlas texture
- `assets/env/rh_corner.glb` 297.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_corner_atlas.png` 177.0 KB — env model atlas texture
- `assets/env/rh_corner_rh_brick.png` 6.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_corner_rh_brickdark.png` 7.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_corner_rh_corner_atlas.png` 177.0 KB — env model atlas texture
- `assets/env/rh_corner_rh_roof.png` 7.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_crate_wood.glb` 10.6 KB — rowhouse/street kit model or texture
- `assets/env/rh_crate_wood_atlas.png` 8.0 KB — env model atlas texture
- `assets/env/rh_crate_wood_rh_crate_wood_atlas.png` 8.0 KB — env model atlas texture
- `assets/env/rh_curb.glb` 7.9 KB — rowhouse/street kit model or texture
- `assets/env/rh_curb_atlas.png` 5.3 KB — env model atlas texture
- `assets/env/rh_curb_rh_curb_atlas.png` 5.3 KB — env model atlas texture
- `assets/env/rh_decal_graffiti_1.glb` 19.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_decal_graffiti_1_atlas.png` 8.9 KB — env model atlas texture
- `assets/env/rh_decal_graffiti_1_cards.png` 8.9 KB — rowhouse/street kit model or texture
- `assets/env/rh_decal_graffiti_1_rh_decal_graffiti_1_atlas.png` 8.9 KB — env model atlas texture
- `assets/env/rh_decal_graffiti_2.glb` 17.9 KB — rowhouse/street kit model or texture
- `assets/env/rh_decal_graffiti_2_atlas.png` 8.0 KB — env model atlas texture
- `assets/env/rh_decal_graffiti_2_cards.png` 8.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_decal_graffiti_2_rh_decal_graffiti_2_atlas.png` 8.0 KB — env model atlas texture
- `assets/env/rh_decal_kensington.glb` 17.6 KB — rowhouse/street kit model or texture
- `assets/env/rh_decal_kensington_atlas.png` 7.8 KB — env model atlas texture
- `assets/env/rh_decal_kensington_cards.png` 7.8 KB — rowhouse/street kit model or texture
- `assets/env/rh_decal_kensington_rh_decal_kensington_atlas.png` 7.8 KB — env model atlas texture
- `assets/env/rh_door_1.glb` 15.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_door_1_atlas.png` 10.5 KB — env model atlas texture
- `assets/env/rh_door_1_rh_door_1_atlas.png` 10.5 KB — env model atlas texture
- `assets/env/rh_door_2.glb` 13.6 KB — rowhouse/street kit model or texture
- `assets/env/rh_door_2_atlas.png` 8.7 KB — env model atlas texture
- `assets/env/rh_door_2_rh_door_2_atlas.png` 8.7 KB — env model atlas texture
- `assets/env/rh_door_3.glb` 15.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_door_3_atlas.png` 10.1 KB — env model atlas texture
- `assets/env/rh_door_3_rh_door_3_atlas.png` 10.1 KB — env model atlas texture
- `assets/env/rh_door_4.glb` 15.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_door_4_atlas.png` 10.3 KB — env model atlas texture
- `assets/env/rh_door_4_rh_door_4_atlas.png` 10.3 KB — env model atlas texture
- `assets/env/rh_dumpster.glb` 29.5 KB — rowhouse/street kit model or texture
- `assets/env/rh_dumpster_atlas.png` 17.8 KB — env model atlas texture
- `assets/env/rh_dumpster_rh_dumpster_atlas.png` 17.8 KB — env model atlas texture
- `assets/env/rh_fence_wood.glb` 35.1 KB — rowhouse/street kit model or texture
- `assets/env/rh_fence_wood_atlas.png` 15.0 KB — env model atlas texture
- `assets/env/rh_fence_wood_cards.png` 15.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_fence_wood_rh_fence_wood_atlas.png` 15.0 KB — env model atlas texture
- `assets/env/rh_fire_escape.glb` 66.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_fire_escape_atlas.png` 20.2 KB — env model atlas texture
- `assets/env/rh_fire_escape_cards.png` 20.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_fire_escape_rh_fire_escape_atlas.png` 20.2 KB — env model atlas texture
- `assets/env/rh_gate_wood.glb` 14.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_gate_wood_atlas.png` 11.6 KB — env model atlas texture
- `assets/env/rh_gate_wood_rh_gate_wood_atlas.png` 11.6 KB — env model atlas texture
- `assets/env/rh_grass.glb` 18.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_grass_atlas.png` 15.6 KB — env model atlas texture
- `assets/env/rh_grass_rh_grass_atlas.png` 15.6 KB — env model atlas texture
- `assets/env/rh_mailbox_usps.glb` 17.1 KB — rowhouse/street kit model or texture
- `assets/env/rh_mailbox_usps_atlas.png` 6.9 KB — env model atlas texture
- `assets/env/rh_mailbox_usps_rh_mailbox_usps_atlas.png` 6.9 KB — env model atlas texture
- `assets/env/rh_mailbox_wall.glb` 7.3 KB — rowhouse/street kit model or texture
- `assets/env/rh_mailbox_wall_atlas.png` 4.7 KB — env model atlas texture
- `assets/env/rh_mailbox_wall_rh_mailbox_wall_atlas.png` 4.7 KB — env model atlas texture
- `assets/env/rh_manhole.glb` 14.9 KB — rowhouse/street kit model or texture
- `assets/env/rh_manhole_atlas.png` 6.5 KB — env model atlas texture
- `assets/env/rh_manhole_cards.png` 6.5 KB — rowhouse/street kit model or texture
- `assets/env/rh_manhole_rh_manhole_atlas.png` 6.5 KB — env model atlas texture
- `assets/env/rh_milk_crate.glb` 14.6 KB — rowhouse/street kit model or texture
- `assets/env/rh_milk_crate_atlas.png` 4.9 KB — env model atlas texture
- `assets/env/rh_milk_crate_cards.png` 4.9 KB — rowhouse/street kit model or texture
- `assets/env/rh_milk_crate_rh_milk_crate_atlas.png` 4.9 KB — env model atlas texture
- `assets/env/rh_narrow.glb` 152.5 KB — rowhouse/street kit model or texture
- `assets/env/rh_narrow_atlas.png` 88.6 KB — env model atlas texture
- `assets/env/rh_narrow_rh_brick.png` 6.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_narrow_rh_brickdark.png` 7.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_narrow_rh_narrow_atlas.png` 88.6 KB — env model atlas texture
- `assets/env/rh_narrow_rh_roof.png` 7.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_pallets.glb` 44.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_pallets_atlas.png` 15.6 KB — env model atlas texture
- `assets/env/rh_pallets_cards.png` 15.6 KB — rowhouse/street kit model or texture
- `assets/env/rh_pallets_rh_pallets_atlas.png` 15.6 KB — env model atlas texture
- `assets/env/rh_parapet_bracket.glb` 48.8 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_bracket_atlas.png` 18.3 KB — env model atlas texture
- `assets/env/rh_parapet_bracket_cards.png` 18.3 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_bracket_rh_brick.png` 6.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_bracket_rh_parapet_bracket_atlas.png` 18.3 KB — env model atlas texture
- `assets/env/rh_parapet_flat.glb` 43.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_flat_atlas.png` 15.7 KB — env model atlas texture
- `assets/env/rh_parapet_flat_cards.png` 15.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_flat_rh_brick.png` 6.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_flat_rh_parapet_flat_atlas.png` 15.7 KB — env model atlas texture
- `assets/env/rh_parapet_stepped.glb` 56.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_stepped_atlas.png` 22.2 KB — env model atlas texture
- `assets/env/rh_parapet_stepped_cards.png` 22.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_stepped_rh_brick.png` 6.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_parapet_stepped_rh_parapet_stepped_atlas.png` 22.2 KB — env model atlas texture
- `assets/env/rh_poster_eviction.glb` 28.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_poster_eviction_atlas.png` 13.4 KB — env model atlas texture
- `assets/env/rh_poster_eviction_cards.png` 13.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_poster_eviction_rh_poster_eviction_atlas.png` 13.4 KB — env model atlas texture
- `assets/env/rh_poster_missing.glb` 25.8 KB — rowhouse/street kit model or texture
- `assets/env/rh_poster_missing_atlas.png` 11.9 KB — env model atlas texture
- `assets/env/rh_poster_missing_cards.png` 11.9 KB — rowhouse/street kit model or texture
- `assets/env/rh_poster_missing_rh_poster_missing_atlas.png` 11.9 KB — env model atlas texture
- `assets/env/rh_poster_torn.glb` 28.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_poster_torn_atlas.png` 13.4 KB — env model atlas texture
- `assets/env/rh_poster_torn_cards.png` 13.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_poster_torn_rh_poster_torn_atlas.png` 13.4 KB — env model atlas texture
- `assets/env/rh_railing_1.glb` 19.5 KB — rowhouse/street kit model or texture
- `assets/env/rh_railing_1_atlas.png` 8.7 KB — env model atlas texture
- `assets/env/rh_railing_1_cards.png` 8.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_railing_1_rh_railing_1_atlas.png` 8.7 KB — env model atlas texture
- `assets/env/rh_railing_2.glb` 24.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_railing_2_atlas.png` 11.2 KB — env model atlas texture
- `assets/env/rh_railing_2_cards.png` 11.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_railing_2_rh_railing_2_atlas.png` 11.2 KB — env model atlas texture
- `assets/env/rh_railing_3.glb` 17.5 KB — rowhouse/street kit model or texture
- `assets/env/rh_railing_3_atlas.png` 7.7 KB — env model atlas texture
- `assets/env/rh_railing_3_cards.png` 7.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_railing_3_rh_railing_3_atlas.png` 7.7 KB — env model atlas texture
- `assets/env/rh_rear_wall.glb` 80.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_rear_wall_atlas.png` 67.5 KB — env model atlas texture
- `assets/env/rh_rear_wall_rh_brickdark.png` 7.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_rear_wall_rh_rear_wall_atlas.png` 67.5 KB — env model atlas texture
- `assets/env/rh_recycle_bin.glb` 15.6 KB — rowhouse/street kit model or texture
- `assets/env/rh_recycle_bin_atlas.png` 8.4 KB — env model atlas texture
- `assets/env/rh_recycle_bin_rh_recycle_bin_atlas.png` 8.4 KB — env model atlas texture
- `assets/env/rh_row3.glb` 327.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_row3_atlas.png` 199.4 KB — env model atlas texture
- `assets/env/rh_row3_rh_brick.png` 6.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_row3_rh_brickdark.png` 7.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_row3_rh_roof.png` 7.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_row3_rh_row3_atlas.png` 199.4 KB — env model atlas texture
- `assets/env/rh_sedan.glb` 57.8 KB — rowhouse/street kit model or texture
- `assets/env/rh_sedan_atlas.png` 33.3 KB — env model atlas texture
- `assets/env/rh_sedan_rh_sedan_atlas.png` 33.3 KB — env model atlas texture
- `assets/env/rh_sidewalk_slab.glb` 18.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_sidewalk_slab_atlas.png` 16.2 KB — env model atlas texture
- `assets/env/rh_sidewalk_slab_rh_sidewalk_slab_atlas.png` 16.2 KB — env model atlas texture
- `assets/env/rh_stoop.glb` 26.8 KB — rowhouse/street kit model or texture
- `assets/env/rh_stoop_atlas.png` 7.1 KB — env model atlas texture
- `assets/env/rh_stoop_rh_stoop_atlas.png` 7.1 KB — env model atlas texture
- `assets/env/rh_storm_drain.glb` 6.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_storm_drain_atlas.png` 4.9 KB — env model atlas texture
- `assets/env/rh_storm_drain_rh_storm_drain_atlas.png` 4.9 KB — env model atlas texture
- `assets/env/rh_street_lamp.glb` 12.4 KB — rowhouse/street kit model or texture
- `assets/env/rh_street_lamp_atlas.png` 3.1 KB — env model atlas texture
- `assets/env/rh_street_lamp_lampglow.png` 79 B — rowhouse/street kit model or texture
- `assets/env/rh_street_lamp_lampglow_e.png` 79 B — rowhouse/street kit model or texture
- `assets/env/rh_street_lamp_rh_street_lamp_atlas.png` 3.1 KB — env model atlas texture
- `assets/env/rh_street_signs.glb` 35.1 KB — rowhouse/street kit model or texture
- `assets/env/rh_street_signs_atlas.png` 14.7 KB — env model atlas texture
- `assets/env/rh_street_signs_cards.png` 14.7 KB — rowhouse/street kit model or texture
- `assets/env/rh_street_signs_rh_street_signs_atlas.png` 14.7 KB — env model atlas texture
- `assets/env/rh_traffic_cone.glb` 8.8 KB — rowhouse/street kit model or texture
- `assets/env/rh_traffic_cone_atlas.png` 5.6 KB — env model atlas texture
- `assets/env/rh_traffic_cone_rh_traffic_cone_atlas.png` 5.6 KB — env model atlas texture
- `assets/env/rh_trash_bag.glb` 8.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_trash_bag_atlas.png` 4.0 KB — env model atlas texture
- `assets/env/rh_trash_bag_rh_trash_bag_atlas.png` 4.0 KB — env model atlas texture
- `assets/env/rh_trash_can.glb` 13.8 KB — rowhouse/street kit model or texture
- `assets/env/rh_trash_can_atlas.png` 9.2 KB — env model atlas texture
- `assets/env/rh_trash_can_rh_trash_can_atlas.png` 9.2 KB — env model atlas texture
- `assets/env/rh_utility_details.glb` 20.6 KB — rowhouse/street kit model or texture
- `assets/env/rh_utility_details_atlas.png` 11.0 KB — env model atlas texture
- `assets/env/rh_utility_details_rh_utility_details_atlas.png` 11.0 KB — env model atlas texture
- `assets/env/rh_utility_pole.glb` 35.0 KB — rowhouse/street kit model or texture
- `assets/env/rh_utility_pole_atlas.png` 4.8 KB — env model atlas texture
- `assets/env/rh_utility_pole_rh_utility_pole_atlas.png` 4.8 KB — env model atlas texture
- `assets/env/rh_window_1.glb` 11.9 KB — rowhouse/street kit model or texture
- `assets/env/rh_window_1_atlas.png` 9.4 KB — env model atlas texture
- `assets/env/rh_window_1_rh_window_1_atlas.png` 9.4 KB — env model atlas texture
- `assets/env/rh_window_2.glb` 11.3 KB — rowhouse/street kit model or texture
- `assets/env/rh_window_2_atlas.png` 8.8 KB — env model atlas texture
- `assets/env/rh_window_2_rh_window_2_atlas.png` 8.8 KB — env model atlas texture
- `assets/env/rh_window_3.glb` 14.3 KB — rowhouse/street kit model or texture
- `assets/env/rh_window_3_atlas.png` 10.6 KB — env model atlas texture
- `assets/env/rh_window_3_rh_window_3_atlas.png` 10.6 KB — env model atlas texture
- `assets/env/rh_window_4.glb` 13.5 KB — rowhouse/street kit model or texture
- `assets/env/rh_window_4_atlas.png` 10.9 KB — env model atlas texture
- `assets/env/rh_window_4_rh_window_4_atlas.png` 10.9 KB — env model atlas texture
- `assets/env/rh_window_5.glb` 12.2 KB — rowhouse/street kit model or texture
- `assets/env/rh_window_5_atlas.png` 9.7 KB — env model atlas texture
- `assets/env/rh_window_5_rh_window_5_atlas.png` 9.7 KB — env model atlas texture
- `assets/env/rubble_concrete.glb` 45.9 KB
- `assets/env/rubble_concrete_atlas.png` 41.5 KB — env model atlas texture
- `assets/env/rubble_concrete_rubble_concrete_atlas.png` 41.5 KB — env model atlas texture
- `assets/env/rubble_wood.glb` 41.7 KB
- `assets/env/rubble_wood_atlas.png` 37.3 KB — env model atlas texture
- `assets/env/rubble_wood_rubble_wood_atlas.png` 37.3 KB — env model atlas texture
- `assets/env/tile_asphalt.png` 11.6 KB — tiling environment texture
- `assets/env/tile_brick.png` 11.0 KB — tiling environment texture
- `assets/env/tile_chainlink.png` 16.8 KB — tiling environment texture
- `assets/env/tile_concrete.png` 10.8 KB — tiling environment texture
- `assets/env/tile_corrugated.png` 8.3 KB — tiling environment texture
- `assets/env/tile_hazard.png` 8.8 KB — tiling environment texture
- `assets/env/tile_rh_asphalt.png` 7.2 KB — tiling environment texture
- `assets/env/tile_rh_brick.png` 6.7 KB — tiling environment texture
- `assets/env/tile_rh_concrete.png` 5.3 KB — tiling environment texture
- `assets/env/tile_rh_hazard.png` 5.9 KB — tiling environment texture
- `assets/env/tile_rh_sidewalk.png` 4.4 KB — tiling environment texture
- `assets/env/tile_rh_siding.png` 5.7 KB — tiling environment texture
- `assets/env/tile_rh_stucco.png` 7.4 KB — tiling environment texture
- `assets/env/tile_rust.png` 8.7 KB — tiling environment texture
- `assets/env/tile_ug_chainlink.png` 28.3 KB — tiling environment texture
- `assets/env/tile_ug_concrete.png` 14.4 KB — tiling environment texture
- `assets/env/tile_ug_concrete2.png` 13.0 KB — tiling environment texture
- `assets/env/tile_ug_graffiti.png` 16.7 KB — tiling environment texture
- `assets/env/tile_ug_hazardwall.png` 16.6 KB — tiling environment texture
- `assets/env/tile_ug_lockers.png` 10.8 KB — tiling environment texture
- `assets/env/tile_ug_rust.png` 11.6 KB — tiling environment texture
- `assets/env/ug_barrels.glb` 48.0 KB
- `assets/env/ug_barrels_atlas.png` 42.2 KB — env model atlas texture
- `assets/env/ug_barrels_ug_barrels_atlas.png` 42.2 KB — env model atlas texture
- `assets/env/ug_barrier_concrete.glb` 27.5 KB
- `assets/env/ug_barrier_concrete_atlas.png` 23.0 KB — env model atlas texture
- `assets/env/ug_barrier_concrete_ug_barrier_concrete_atlas.png` 23.0 KB — env model atlas texture
- `assets/env/ug_barrier_hazard.glb` 30.9 KB
- `assets/env/ug_barrier_hazard_atlas.png` 26.4 KB — env model atlas texture
- `assets/env/ug_barrier_hazard_ug_barrier_hazard_atlas.png` 26.4 KB — env model atlas texture
- `assets/env/ug_catwalk.glb` 30.1 KB
- `assets/env/ug_catwalk_atlas.png` 5.6 KB — env model atlas texture
- `assets/env/ug_catwalk_ug_catwalk_atlas.png` 5.6 KB — env model atlas texture
- `assets/env/ug_chair.glb` 9.4 KB
- `assets/env/ug_chair_atlas.png` 885 B — env model atlas texture
- `assets/env/ug_chair_ug_chair_atlas.png` 885 B — env model atlas texture
- `assets/env/ug_crates.glb` 39.0 KB
- `assets/env/ug_crates_atlas.png` 34.1 KB — env model atlas texture
- `assets/env/ug_crates_ug_crates_atlas.png` 34.1 KB — env model atlas texture
- `assets/env/ug_dumpster.glb` 40.8 KB
- `assets/env/ug_dumpster_atlas.png` 29.0 KB — env model atlas texture
- `assets/env/ug_dumpster_ug_dumpster_atlas.png` 29.0 KB — env model atlas texture
- `assets/env/ug_electrical_panel.glb` 20.4 KB
- `assets/env/ug_electrical_panel_atlas.png` 17.8 KB — env model atlas texture
- `assets/env/ug_electrical_panel_ug_electrical_panel_atlas.png` 17.8 KB — env model atlas texture
- `assets/env/ug_exit_sign.glb` 12.9 KB
- `assets/env/ug_exit_sign_atlas.png` 10.3 KB — env model atlas texture
- `assets/env/ug_exit_sign_ug_exit_sign_atlas.png` 10.3 KB — env model atlas texture
- `assets/env/ug_fence.glb` 43.8 KB
- `assets/env/ug_fence_atlas.png` 10.7 KB — env model atlas texture
- `assets/env/ug_fence_gate.glb` 46.7 KB
- `assets/env/ug_fence_gate_atlas.png` 10.7 KB — env model atlas texture
- `assets/env/ug_fence_gate_ug_chainlink.png` 28.3 KB
- `assets/env/ug_fence_gate_ug_fence_gate_atlas.png` 10.7 KB — env model atlas texture
- `assets/env/ug_fence_ug_chainlink.png` 28.3 KB
- `assets/env/ug_fence_ug_fence_atlas.png` 10.7 KB — env model atlas texture
- `assets/env/ug_light_fluorescent.glb` 9.6 KB
- `assets/env/ug_light_fluorescent_atlas.png` 4.0 KB — env model atlas texture
- `assets/env/ug_light_fluorescent_tube.png` 79 B
- `assets/env/ug_light_fluorescent_tube_e.png` 79 B
- `assets/env/ug_light_fluorescent_ug_light_fluorescent_atlas.png` 4.0 KB — env model atlas texture
- `assets/env/ug_light_pendant.glb` 11.2 KB
- `assets/env/ug_light_pendant_atlas.png` 4.9 KB — env model atlas texture
- `assets/env/ug_light_pendant_bulb.png` 79 B
- `assets/env/ug_light_pendant_bulb_e.png` 79 B
- `assets/env/ug_light_pendant_ug_light_pendant_atlas.png` 4.9 KB — env model atlas texture
- `assets/env/ug_light_wall.glb` 23.0 KB
- `assets/env/ug_light_wall_atlas.png` 7.3 KB — env model atlas texture
- `assets/env/ug_light_wall_bulb.png` 79 B
- `assets/env/ug_light_wall_bulb_e.png` 79 B
- `assets/env/ug_light_wall_cards.png` 7.3 KB
- `assets/env/ug_light_wall_ug_light_wall_atlas.png` 7.3 KB — env model atlas texture
- `assets/env/ug_lockers.glb` 29.0 KB
- `assets/env/ug_lockers_atlas.png` 26.5 KB — env model atlas texture
- `assets/env/ug_lockers_ug_lockers_atlas.png` 26.5 KB — env model atlas texture
- `assets/env/ug_pillar.glb` 91.6 KB
- `assets/env/ug_pillar_atlas.png` 89.1 KB — env model atlas texture
- `assets/env/ug_pillar_ug_pillar_atlas.png` 89.1 KB — env model atlas texture
- `assets/env/ug_pipe_l.glb` 27.7 KB
- `assets/env/ug_pipe_l_atlas.png` 9.2 KB — env model atlas texture
- `assets/env/ug_pipe_l_ug_pipe_l_atlas.png` 9.2 KB — env model atlas texture
- `assets/env/ug_pipe_straight.glb` 24.1 KB
- `assets/env/ug_pipe_straight_atlas.png` 9.2 KB — env model atlas texture
- `assets/env/ug_pipe_straight_ug_pipe_straight_atlas.png` 9.2 KB — env model atlas texture
- `assets/env/ug_security_camera.glb` 10.4 KB
- `assets/env/ug_security_camera_atlas.png` 5.5 KB — env model atlas texture
- `assets/env/ug_security_camera_ug_security_camera_atlas.png` 5.5 KB — env model atlas texture
- `assets/env/ug_shelving.glb` 23.8 KB
- `assets/env/ug_shelving_atlas.png` 6.9 KB — env model atlas texture
- `assets/env/ug_shelving_ug_shelving_atlas.png` 6.9 KB — env model atlas texture
- `assets/env/ug_staircase.glb` 34.1 KB
- `assets/env/ug_staircase_atlas.png` 3.9 KB — env model atlas texture
- `assets/env/ug_staircase_ug_staircase_atlas.png` 3.9 KB — env model atlas texture
- `assets/env/ug_tank.glb` 52.0 KB
- `assets/env/ug_tank_atlas.png` 42.2 KB — env model atlas texture
- `assets/env/ug_tank_ug_tank_atlas.png` 42.2 KB — env model atlas texture
- `assets/env/ug_vent_fan.glb` 37.5 KB
- `assets/env/ug_vent_fan_atlas.png` 16.2 KB — env model atlas texture
- `assets/env/ug_vent_fan_cards.png` 16.2 KB
- `assets/env/ug_vent_fan_ug_vent_fan_atlas.png` 16.2 KB — env model atlas texture
- `assets/env/ug_vent_large.glb` 16.1 KB
- `assets/env/ug_vent_large_atlas.png` 13.5 KB — env model atlas texture
- `assets/env/ug_vent_large_ug_vent_large_atlas.png` 13.5 KB — env model atlas texture
- `assets/env/ug_vent_small.glb` 8.6 KB
- `assets/env/ug_vent_small_atlas.png` 6.0 KB — env model atlas texture
- `assets/env/ug_vent_small_ug_vent_small_atlas.png` 6.0 KB — env model atlas texture
- `assets/env/ug_wall_door.glb` 124.5 KB
- `assets/env/ug_wall_door_atlas.png` 94.8 KB — env model atlas texture
- `assets/env/ug_wall_door_lamp.png` 79 B
- `assets/env/ug_wall_door_lamp_e.png` 79 B
- `assets/env/ug_wall_door_ug_concrete.png` 14.4 KB
- `assets/env/ug_wall_door_ug_wall_door_atlas.png` 94.8 KB — env model atlas texture
- `assets/env/ug_wall_panel_box.glb` 94.9 KB
- `assets/env/ug_wall_panel_box_atlas.png` 68.3 KB — env model atlas texture
- `assets/env/ug_wall_panel_box_ug_concrete.png` 14.4 KB
- `assets/env/ug_wall_panel_box_ug_wall_panel_box_atlas.png` 68.3 KB — env model atlas texture
- `assets/env/ug_wall_panels.glb` 101.6 KB
- `assets/env/ug_wall_panels_atlas.png` 73.3 KB — env model atlas texture
- `assets/env/ug_wall_panels_ug_concrete.png` 14.4 KB
- `assets/env/ug_wall_panels_ug_wall_panels_atlas.png` 73.3 KB — env model atlas texture
- `assets/env/ug_wall_plain.glb` 113.0 KB
- `assets/env/ug_wall_plain_atlas.png` 89.6 KB — env model atlas texture
- `assets/env/ug_wall_plain_ug_concrete.png` 14.4 KB
- `assets/env/ug_wall_plain_ug_wall_plain_atlas.png` 89.6 KB — env model atlas texture
- `assets/env/ug_wall_tunnel.glb` 149.0 KB
- `assets/env/ug_wall_tunnel_atlas.png` 82.7 KB — env model atlas texture
- `assets/env/ug_wall_tunnel_lamp.png` 79 B
- `assets/env/ug_wall_tunnel_lamp_e.png` 79 B
- `assets/env/ug_wall_tunnel_ug_concrete.png` 14.4 KB
- `assets/env/ug_wall_tunnel_ug_concrete2.png` 13.0 KB
- `assets/env/ug_wall_tunnel_ug_floor.png` 12.6 KB
- `assets/env/ug_wall_tunnel_ug_hazardwall.png` 16.6 KB
- `assets/env/ug_wall_tunnel_ug_wall_tunnel_atlas.png` 82.7 KB — env model atlas texture
- `assets/env/ug_wall_vent.glb` 100.0 KB
- `assets/env/ug_wall_vent_atlas.png` 75.4 KB — env model atlas texture
- `assets/env/ug_wall_vent_ug_concrete.png` 14.4 KB
- `assets/env/ug_wall_vent_ug_wall_vent_atlas.png` 75.4 KB — env model atlas texture
- `assets/env/veh_police.glb` 63.1 KB — vehicle model
- `assets/env/veh_police_atlas.png` 37.4 KB — env model atlas texture
- `assets/env/veh_police_veh_police_atlas.png` 37.4 KB — env model atlas texture
- `assets/env/veh_sedan.glb` 51.5 KB — vehicle model
- `assets/env/veh_sedan_atlas.png` 27.0 KB — env model atlas texture
- `assets/env/veh_sedan_veh_sedan_atlas.png` 27.0 KB — env model atlas texture
- `assets/env/veh_suv.glb` 48.8 KB — vehicle model
- `assets/env/veh_suv_atlas.png` 24.3 KB — env model atlas texture
- `assets/env/veh_suv_veh_suv_atlas.png` 24.3 KB — env model atlas texture
- `assets/env/veh_van.glb` 72.1 KB — vehicle model
- `assets/env/veh_van_atlas.png` 47.5 KB — env model atlas texture
- `assets/env/veh_van_veh_van_atlas.png` 47.5 KB — env model atlas texture

**assets/env/indoor/** — 69 files, 7.2 MB

- `assets/env/indoor/in_bedframe.glb` 130.3 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_bedframe_in_bedframe_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_boxes.glb` 126.8 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_boxes_in_boxes_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_bulb.glb` 125.3 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_bulb_in_bulb_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_chair.glb` 129.2 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_chair_in_chair_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_coffee_table.glb` 128.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_coffee_table_in_coffee_table_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_couch.glb` 128.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_couch_in_couch_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_counter.glb` 124.4 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_counter_in_counter_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_frame.glb` 126.8 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_frame_in_door_frame_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_front.glb` 128.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_front_in_door_front_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_green.glb` 125.6 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_green_in_door_green_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_red.glb` 125.6 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_red_in_door_red_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_white.glb` 125.6 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_door_white_in_door_white_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_dresser.glb` 123.2 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_dresser_in_dresser_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_fridge.glb` 123.2 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_fridge_in_fridge_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_furnace.glb` 125.5 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_furnace_in_furnace_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_lamp.glb` 126.5 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_lamp_in_lamp_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_mattress.glb` 123.2 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_mattress_in_mattress_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_rubble.glb` 128.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_rubble_in_rubble_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_screen_door.glb` 136.4 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_screen_door_in_screen_door_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_shelf.glb` 123.2 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_shelf_in_shelf_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_stairs_up.glb` 137.5 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_stairs_up_in_stairs_up_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_stash_table.glb` 142.4 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_stash_table_in_stash_table_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_table.glb` 128.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_table_flip.glb` 128.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_table_flip_in_table_flip_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_table_in_table_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_trash.glb` 135.5 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_trash_in_trash_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_tv_crate.glb` 124.4 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_tv_crate_in_tv_crate_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_wardrobe.glb` 124.4 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_wardrobe_in_wardrobe_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_washer.glb` 125.5 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_washer_in_washer_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_window_boarded.glb` 123.4 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/in_window_boarded_in_window_boarded_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/indoor.json` 578 B — raid interior asset (indoor atlas)
- `assets/env/indoor/indoor_atlas.png` 120.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_basement.png` 18.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_carpet.png` 15.3 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_ceiling.png` 9.4 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_floor_lino.png` 5.0 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_floor_wood.png` 10.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_plaster.png` 6.1 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_wallpaper_cream.png` 8.7 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_wallpaper_green.png` 7.6 KB — raid interior asset (indoor atlas)
- `assets/env/indoor/tile_in_wallpaper_rose.png` 8.1 KB — raid interior asset (indoor atlas)

**assets/guns/** — 48 files, 2.6 MB

- `assets/guns/ak47.glb` 92.1 KB
- `assets/guns/ak47_guns_atlas.png` 58.8 KB
- `assets/guns/casing_556.glb` 65.3 KB
- `assets/guns/casing_556_guns_atlas.png` 58.8 KB
- `assets/guns/fn_fal.glb` 104.8 KB — FN FAL rifle model (low-poly, ref-styled)
- `assets/guns/fn_fal_guns2_atlas.png` 39.5 KB
- `assets/guns/glock17.glb` 71.2 KB — Glock 17 pistol model
- `assets/guns/glock17_guns2_atlas.png` 39.5 KB
- `assets/guns/guns.json` 261 B
- `assets/guns/guns2_atlas.png` 39.5 KB
- `assets/guns/guns_atlas.png` 58.8 KB
- `assets/guns/guns_v2.json` 98 B
- `assets/guns/m4a1.glb` 115.2 KB
- `assets/guns/m4a1_acog.glb` 133.2 KB
- `assets/guns/m4a1_acog_guns_atlas.png` 58.8 KB
- `assets/guns/m4a1_guns_atlas.png` 58.8 KB
- `assets/guns/m4a1_sd.glb` 126.4 KB
- `assets/guns/m4a1_sd_guns_atlas.png` 58.8 KB
- `assets/guns/m9.glb` 74.7 KB
- `assets/guns/m9_guns_atlas.png` 58.8 KB
- `assets/guns/m9_sd.glb` 77.5 KB
- `assets/guns/m9_sd_guns_atlas.png` 58.8 KB
- `assets/guns/mag_ak.glb` 63.8 KB
- `assets/guns/mag_ak_guns_atlas.png` 58.8 KB
- `assets/guns/mag_fal.glb` 48.0 KB
- `assets/guns/mag_fal_guns2_atlas.png` 39.5 KB
- `assets/guns/mag_glock.glb` 44.4 KB
- `assets/guns/mag_glock_guns2_atlas.png` 39.5 KB
- `assets/guns/mag_m9.glb` 61.4 KB
- `assets/guns/mag_m9_guns_atlas.png` 58.8 KB
- `assets/guns/mag_mp5.glb` 44.8 KB
- `assets/guns/mag_mp5_guns2_atlas.png` 39.5 KB
- `assets/guns/mag_stanag.glb` 65.0 KB
- `assets/guns/mag_stanag_guns_atlas.png` 58.8 KB
- `assets/guns/mp5.glb` 108.1 KB — MP5 SMG model
- `assets/guns/mp5_guns2_atlas.png` 39.5 KB
- `assets/guns/mp5sd.glb` 95.6 KB
- `assets/guns/mp5sd_guns_atlas.png` 58.8 KB
- `assets/guns/muzzle_flash_1.glb` 7.5 KB
- `assets/guns/muzzle_flash_1_flash_front.png` 2.1 KB
- `assets/guns/muzzle_flash_1_flash_side.png` 1.3 KB
- `assets/guns/muzzle_flash_2.glb` 7.8 KB
- `assets/guns/muzzle_flash_2_flash_front.png` 2.1 KB
- `assets/guns/muzzle_flash_2_flash_side.png` 1.4 KB
- `assets/guns/shell_12g.glb` 64.7 KB
- `assets/guns/shell_12g_guns_atlas.png` 58.8 KB
- `assets/guns/shotgun_870.glb` 81.1 KB
- `assets/guns/shotgun_870_guns_atlas.png` 58.8 KB

**assets/hud/** — 13 files, 22.9 KB

- `assets/hud/hud_icon_ak47.png` 2.0 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_icon_fn_fal.png` 431 B — HUD art (icons/portraits/panels)
- `assets/hud/hud_icon_glock17.png` 343 B — HUD art (icons/portraits/panels)
- `assets/hud/hud_icon_m4a1_sd.png` 1.9 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_icon_m9.png` 1.7 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_icon_mp5.png` 508 B — HUD art (icons/portraits/panels)
- `assets/hud/hud_icon_mp5sd.png` 1.9 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_icon_shotgun_870.png` 1.2 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_pistol.png` 2.5 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_portrait_choi.png` 2.6 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_portrait_ka_guard.png` 2.6 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_portrait_miller.png` 2.7 KB — HUD art (icons/portraits/panels)
- `assets/hud/hud_portrait_reid.png` 2.6 KB — HUD art (icons/portraits/panels)

**assets/kad/** — 15 files, 573.2 KB

- `assets/kad/awning_b.png` 330 B — awning colour texture
- `assets/kad/awning_g.png` 114 B — awning colour texture
- `assets/kad/awning_k.png` 330 B — awning colour texture
- `assets/kad/awning_r.png` 113 B — awning colour texture
- `assets/kad/awning_w.png` 110 B — awning colour texture
- `assets/kad/awning_y.png` 334 B — awning colour texture
- `assets/kad/crosswalk.png` 1006 B
- `assets/kad/decals.png` 7.5 KB — ground decal atlas 4x2: litter, cracks, pothole, puddle, oil, soot, patch, leaves
- `assets/kad/facade_atlas.png` 496.3 KB
- `assets/kad/facade_emis.png` 19.4 KB
- `assets/kad/graffiti_atlas.png` 27.3 KB — graffiti tag atlas 3x2
- `assets/kad/steam.png` 3.4 KB — manhole steam card
- `assets/kad/triad_duffel.png` 2.2 KB
- `assets/kad/triad_flag.png` 7.5 KB
- `assets/kad/triad_sign.png` 7.4 KB

**assets/sfx/** — 32 files, 827.4 KB

- `assets/sfx/breach_boom.wav` 77.6 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/casing.wav` 6.5 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/charge.wav` 17.3 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/door_creak.wav` 34.5 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/door_kick.wav` 30.2 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/dry_fire.wav` 5.2 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/fal_shot.wav` 38.8 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/fal_shot_far.wav` 38.8 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/flashbang.wav` 94.8 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/glock_shot.wav` 25.9 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/glock_shot_far.wav` 25.9 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/headshot.wav` 21.6 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/hit_body.wav` 6.5 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/hitmarker.wav` 3.5 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/hk_slap.wav` 17.3 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/hurt.wav` 10.8 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/impact.wav` 6.5 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/kill.wav` 21.6 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/mag_in.wav` 10.8 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/mag_out.wav` 13.0 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/melee.wav` 8.7 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/mp5_shot.wav` 21.6 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/mp5_shot_far.wav` 21.6 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/rain_loop.wav` 172.3 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/slide_rack.wav` 10.8 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/step_0.wav` 5.2 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/step_1.wav` 5.2 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/step_2.wav` 5.2 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/switch.wav` 10.8 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/tv_hum.wav` 43.1 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/ui.wav` 5.2 KB — sound effect (generated by make_sfx*.py)
- `assets/sfx/whiz.wav` 10.8 KB — sound effect (generated by make_sfx*.py)

**assets/tex/** — 98 files, 470.3 KB

- `assets/tex/ac_unit.png` 1.7 KB
- `assets/tex/asphalt.png` 24.5 KB
- `assets/tex/asphalt_lane.png` 25.8 KB
- `assets/tex/asphalt_lane_wet.png` 1.2 KB
- `assets/tex/asphalt_wet.png` 1.3 KB
- `assets/tex/barrel_blue.png` 2.9 KB
- `assets/tex/barrel_rust.png` 3.3 KB
- `assets/tex/brick_brown.png` 25.9 KB
- `assets/tex/brick_dark.png` 25.1 KB
- `assets/tex/brick_painted.png` 24.9 KB
- `assets/tex/brick_red.png` 26.6 KB
- `assets/tex/car_beige.png` 6.8 KB
- `assets/tex/car_blue.png` 6.6 KB
- `assets/tex/car_green.png` 6.2 KB
- `assets/tex/car_maroon.png` 6.0 KB
- `assets/tex/car_parts.png` 603 B
- `assets/tex/car_parts_emit.png` 145 B
- `assets/tex/chainlink.png` 1.7 KB
- `assets/tex/cobble.png` 26.1 KB
- `assets/tex/concrete.png` 7.1 KB
- `assets/tex/concrete_dirty.png` 6.4 KB
- `assets/tex/cornice.png` 938 B
- `assets/tex/corrugated.png` 6.4 KB
- `assets/tex/corrugated_blue.png` 6.6 KB
- `assets/tex/crate.png` 2.2 KB
- `assets/tex/door_black.png` 3.2 KB
- `assets/tex/door_green.png` 3.4 KB
- `assets/tex/door_red.png` 3.6 KB
- `assets/tex/dumpster_blue.png` 6.6 KB
- `assets/tex/dumpster_green.png` 6.6 KB
- `assets/tex/forklift_yellow.png` 2.0 KB
- `assets/tex/graffiti_0.png` 5.4 KB — graffiti source texture
- `assets/tex/graffiti_1.png` 5.6 KB — graffiti source texture
- `assets/tex/graffiti_2.png` 4.2 KB — graffiti source texture
- `assets/tex/graffiti_3.png` 3.8 KB — graffiti source texture
- `assets/tex/graffiti_4.png` 3.7 KB — graffiti source texture
- `assets/tex/graffiti_5.png` 5.2 KB — graffiti source texture
- `assets/tex/lamp_glow.png` 82 B
- `assets/tex/lamp_glow_emit.png` 82 B
- `assets/tex/light_cone.png` 1.2 KB
- `assets/tex/marble.png` 1.8 KB
- `assets/tex/metal_dark.png` 1.3 KB
- `assets/tex/metal_galv.png` 1.9 KB
- `assets/tex/mural_city.png` 8.1 KB
- `assets/tex/pallet.png` 2.2 KB
- `assets/tex/plywood.png` 2.2 KB
- `assets/tex/pole_wood.png` 2.0 KB
- `assets/tex/rollup.png` 4.7 KB
- `assets/tex/rollup_green.png` 4.5 KB
- `assets/tex/roof_tar.png` 5.0 KB
- `assets/tex/rubber.png` 387 B
- `assets/tex/sidewalk.png` 7.0 KB
- `assets/tex/sign_atm.png` 3.9 KB
- `assets/tex/sign_atm_emit.png` 3.2 KB
- `assets/tex/sign_bay_a.png` 3.1 KB
- `assets/tex/sign_el_station.png` 5.9 KB
- `assets/tex/sign_el_station_emit.png` 5.1 KB
- `assets/tex/sign_food_market.png` 7.2 KB
- `assets/tex/sign_food_market_emit.png` 6.8 KB
- `assets/tex/sign_liquor.png` 3.9 KB
- `assets/tex/sign_liquor_emit.png` 3.5 KB
- `assets/tex/sign_no_parking.png` 2.3 KB
- `assets/tex/sign_septa.png` 1.4 KB
- `assets/tex/sign_septa_emit.png` 1.2 KB
- `assets/tex/sign_street_kensington.png` 3.4 KB
- `assets/tex/sign_street_somerset.png` 3.2 KB
- `assets/tex/sign_warehouse.png` 7.2 KB
- `assets/tex/steel_el.png` 7.8 KB
- `assets/tex/steel_rust.png` 6.9 KB
- `assets/tex/storefront_lit.png` 796 B
- `assets/tex/storefront_lit_emit.png` 681 B
- `assets/tex/tarp.png` 1.4 KB
- `assets/tex/ties.png` 1.9 KB
- `assets/tex/train_front.png` 173 B
- `assets/tex/train_front_emit.png` 125 B
- `assets/tex/train_side.png` 4.1 KB
- `assets/tex/train_side_emit.png` 167 B
- `assets/tex/trashbag.png` 1.0 KB
- `assets/tex/truck_red.png` 6.7 KB
- `assets/tex/truck_white.png` 5.4 KB
- `assets/tex/water_tower.png` 7.7 KB
- `assets/tex/window_boarded.png` 2.9 KB
- `assets/tex/window_boarded_emit.png` 84 B
- `assets/tex/window_dark_0.png` 2.4 KB
- `assets/tex/window_dark_0_emit.png` 84 B
- `assets/tex/window_dark_1.png` 2.4 KB
- `assets/tex/window_dark_1_emit.png` 84 B
- `assets/tex/window_dark_2.png` 2.4 KB
- `assets/tex/window_dark_2_emit.png` 84 B
- `assets/tex/window_lit_0.png` 2.5 KB
- `assets/tex/window_lit_0_emit.png` 217 B
- `assets/tex/window_lit_1.png` 2.5 KB
- `assets/tex/window_lit_1_emit.png` 232 B
- `assets/tex/window_lit_2.png` 2.7 KB
- `assets/tex/window_lit_2_emit.png` 434 B
- `assets/tex/window_lit_3.png` 2.7 KB
- `assets/tex/window_lit_3_emit.png` 322 B
- `assets/tex/wire.png` 77 B

**backups/** — 14 files, 265.2 KB

- `backups/assets_before_share.gd` 2.2 KB
- `backups/audio_before_af5.gd` 2.4 KB
- `backups/bot_before_af5.gd` 8.0 KB
- `backups/build_guns_v2_before_parts.py` 20.9 KB
- `backups/build_guns_v2_before_refstyle.py` 22.3 KB
- `backups/gallery_before_guns_v2.gd` 47.7 KB
- `backups/hud_before_af5.gd` 6.8 KB
- `backups/level_before_af5.gd` 27.0 KB
- `backups/level_before_c14.gd` 25.5 KB
- `backups/level_before_visibility.gd` 24.5 KB
- `backups/main_before_af5.gd` 16.9 KB
- `backups/main_before_c14.gd` 16.8 KB
- `backups/npc_before_af5.gd` 16.4 KB
- `backups/player_before_af5.gd` 27.8 KB

**backups/game_1830/** — 12 files, 119.7 KB

- `backups/game_1830/actor.gd` 18.7 KB
- `backups/game_1830/audio.gd` 2.4 KB
- `backups/game_1830/bot.gd` 5.5 KB
- `backups/game_1830/fx.gd` 6.8 KB
- `backups/game_1830/game_hud.gd` 6.8 KB
- `backups/game_1830/level.gd` 23.9 KB
- `backups/game_1830/main.gd` 12.4 KB
- `backups/game_1830/npc.gd` 15.2 KB
- `backups/game_1830/player.gd` 22.5 KB
- `backups/game_1830/prof.gd` 396 B
- `backups/game_1830/weapon.gd` 2.1 KB
- `backups/game_1830/weapons_db.gd` 3.1 KB — weapons deliverable

**backups/game_before_prof/** — 11 files, 115.4 KB

- `backups/game_before_prof/actor.gd` 18.5 KB
- `backups/game_before_prof/audio.gd` 2.4 KB
- `backups/game_before_prof/bot.gd` 5.5 KB
- `backups/game_before_prof/fx.gd` 6.7 KB
- `backups/game_before_prof/game_hud.gd` 6.6 KB
- `backups/game_before_prof/level.gd` 22.5 KB
- `backups/game_before_prof/main.gd` 11.1 KB
- `backups/game_before_prof/npc.gd` 15.1 KB
- `backups/game_before_prof/player.gd` 22.2 KB
- `backups/game_before_prof/weapon.gd` 1.9 KB
- `backups/game_before_prof/weapons_db.gd` 3.1 KB — weapons deliverable

**backups/game_c8/** — 12 files, 127.7 KB

- `backups/game_c8/actor.gd` 20.0 KB
- `backups/game_c8/audio.gd` 2.4 KB
- `backups/game_c8/bot.gd` 6.8 KB
- `backups/game_c8/fx.gd` 8.4 KB
- `backups/game_c8/game_hud.gd` 6.8 KB
- `backups/game_c8/level.gd` 24.5 KB
- `backups/game_c8/main.gd` 13.1 KB
- `backups/game_c8/npc.gd` 16.3 KB
- `backups/game_c8/player.gd` 24.0 KB
- `backups/game_c8/prof.gd` 396 B
- `backups/game_c8/weapon.gd` 2.1 KB
- `backups/game_c8/weapons_db.gd` 3.1 KB — weapons deliverable

**backups/guns_before_refstyle/** — 46 files, 2.6 MB

- `backups/guns_before_refstyle/ak47.glb` 92.1 KB
- `backups/guns_before_refstyle/ak47_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/casing_556.glb` 65.3 KB
- `backups/guns_before_refstyle/casing_556_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/fn_fal.glb` 101.7 KB
- `backups/guns_before_refstyle/fn_fal_guns2_atlas.png` 43.5 KB
- `backups/guns_before_refstyle/glock17.glb` 72.9 KB
- `backups/guns_before_refstyle/glock17_guns2_atlas.png` 43.5 KB
- `backups/guns_before_refstyle/guns2_atlas.png` 43.5 KB
- `backups/guns_before_refstyle/guns_v2.json` 98 B
- `backups/guns_before_refstyle/m4a1.glb` 115.2 KB
- `backups/guns_before_refstyle/m4a1_acog.glb` 133.2 KB
- `backups/guns_before_refstyle/m4a1_acog_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/m4a1_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/m4a1_sd.glb` 126.4 KB
- `backups/guns_before_refstyle/m4a1_sd_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/m9.glb` 74.7 KB
- `backups/guns_before_refstyle/m9_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/m9_sd.glb` 77.5 KB
- `backups/guns_before_refstyle/m9_sd_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/mag_ak.glb` 63.8 KB
- `backups/guns_before_refstyle/mag_ak_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/mag_fal.glb` 52.1 KB
- `backups/guns_before_refstyle/mag_fal_guns2_atlas.png` 43.5 KB
- `backups/guns_before_refstyle/mag_glock.glb` 48.5 KB
- `backups/guns_before_refstyle/mag_glock_guns2_atlas.png` 43.5 KB
- `backups/guns_before_refstyle/mag_m9.glb` 61.4 KB
- `backups/guns_before_refstyle/mag_m9_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/mag_mp5.glb` 48.9 KB
- `backups/guns_before_refstyle/mag_mp5_guns2_atlas.png` 43.5 KB
- `backups/guns_before_refstyle/mag_stanag.glb` 65.0 KB
- `backups/guns_before_refstyle/mag_stanag_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/mp5.glb` 101.5 KB
- `backups/guns_before_refstyle/mp5_guns2_atlas.png` 43.5 KB
- `backups/guns_before_refstyle/mp5sd.glb` 95.6 KB
- `backups/guns_before_refstyle/mp5sd_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/muzzle_flash_1.glb` 7.5 KB
- `backups/guns_before_refstyle/muzzle_flash_1_flash_front.png` 2.1 KB
- `backups/guns_before_refstyle/muzzle_flash_1_flash_side.png` 1.3 KB
- `backups/guns_before_refstyle/muzzle_flash_2.glb` 7.8 KB
- `backups/guns_before_refstyle/muzzle_flash_2_flash_front.png` 2.1 KB
- `backups/guns_before_refstyle/muzzle_flash_2_flash_side.png` 1.4 KB
- `backups/guns_before_refstyle/shell_12g.glb` 64.7 KB
- `backups/guns_before_refstyle/shell_12g_guns_atlas.png` 58.8 KB
- `backups/guns_before_refstyle/shotgun_870.glb` 81.1 KB
- `backups/guns_before_refstyle/shotgun_870_guns_atlas.png` 58.8 KB

**backups/guns_before_v2/** — 34 files, 1.9 MB

- `backups/guns_before_v2/ak47.glb` 92.1 KB
- `backups/guns_before_v2/ak47_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/casing_556.glb` 65.3 KB
- `backups/guns_before_v2/casing_556_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/guns.json` 261 B
- `backups/guns_before_v2/guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/m4a1.glb` 115.2 KB
- `backups/guns_before_v2/m4a1_acog.glb` 133.2 KB
- `backups/guns_before_v2/m4a1_acog_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/m4a1_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/m4a1_sd.glb` 126.4 KB
- `backups/guns_before_v2/m4a1_sd_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/m9.glb` 74.7 KB
- `backups/guns_before_v2/m9_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/m9_sd.glb` 77.5 KB
- `backups/guns_before_v2/m9_sd_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/mag_ak.glb` 63.8 KB
- `backups/guns_before_v2/mag_ak_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/mag_m9.glb` 61.4 KB
- `backups/guns_before_v2/mag_m9_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/mag_stanag.glb` 65.0 KB
- `backups/guns_before_v2/mag_stanag_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/mp5sd.glb` 95.6 KB
- `backups/guns_before_v2/mp5sd_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/muzzle_flash_1.glb` 7.5 KB
- `backups/guns_before_v2/muzzle_flash_1_flash_front.png` 2.1 KB
- `backups/guns_before_v2/muzzle_flash_1_flash_side.png` 1.3 KB
- `backups/guns_before_v2/muzzle_flash_2.glb` 7.8 KB
- `backups/guns_before_v2/muzzle_flash_2_flash_front.png` 2.1 KB
- `backups/guns_before_v2/muzzle_flash_2_flash_side.png` 1.4 KB
- `backups/guns_before_v2/shell_12g.glb` 64.7 KB
- `backups/guns_before_v2/shell_12g_guns_atlas.png` 58.8 KB
- `backups/guns_before_v2/shotgun_870.glb` 81.1 KB
- `backups/guns_before_v2/shotgun_870_guns_atlas.png` 58.8 KB

**backups/uploads_wpn_before_refstyle/** — 32 files, 5.3 MB

- `backups/uploads_wpn_before_refstyle/weapons_atlas_x2.png` 54.8 KB — weapons deliverable
- `backups/uploads_wpn_before_refstyle/weapons_lineup.png` 66.3 KB — weapons deliverable
- `backups/uploads_wpn_before_refstyle/weapons_ref_compare.png` 833.2 KB — weapons deliverable
- `backups/uploads_wpn_before_refstyle/weapons_turnaround_fn_fal.png` 612.0 KB — weapons deliverable
- `backups/uploads_wpn_before_refstyle/weapons_turnaround_glock17.png` 442.0 KB — weapons deliverable
- `backups/uploads_wpn_before_refstyle/weapons_turnaround_mp5.png` 628.7 KB — weapons deliverable
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_left.png` 41.5 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_q34.png` 116.0 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_q34b.png` 82.7 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_reid_rifle_aim.png` 158.6 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_reid_rifle_aim_close.png` 188.2 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_reid_rifle_ready.png` 159.5 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_reid_rifle_ready_close.png` 197.9 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_side.png` 42.6 KB
- `backups/uploads_wpn_before_refstyle/wpn_fn_fal_top.png` 15.1 KB
- `backups/uploads_wpn_before_refstyle/wpn_glock17_left.png` 32.4 KB
- `backups/uploads_wpn_before_refstyle/wpn_glock17_q34.png` 117.5 KB
- `backups/uploads_wpn_before_refstyle/wpn_glock17_q34b.png` 74.0 KB
- `backups/uploads_wpn_before_refstyle/wpn_glock17_reid_pistol_aim.png` 153.9 KB
- `backups/uploads_wpn_before_refstyle/wpn_glock17_reid_pistol_aim_close.png` 222.9 KB
- `backups/uploads_wpn_before_refstyle/wpn_glock17_side.png` 33.5 KB
- `backups/uploads_wpn_before_refstyle/wpn_glock17_top.png` 14.1 KB
- `backups/uploads_wpn_before_refstyle/wpn_lineup.png` 66.3 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_left.png` 32.1 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_q34.png` 110.5 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_q34b.png` 77.9 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_reid_rifle_aim.png` 157.1 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_reid_rifle_aim_close.png` 216.6 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_reid_rifle_ready.png` 157.3 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_reid_rifle_ready_close.png` 230.0 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_side.png` 31.9 KB
- `backups/uploads_wpn_before_refstyle/wpn_mp5_top.png` 15.2 KB

**backups_af6/** — 7 files, 112.7 KB

- `backups_af6/gallery.gd` 50.3 KB
- `backups_af6/game_hud.gd` 7.4 KB
- `backups_af6/hud.gd` 2.5 KB
- `backups_af6/hud_green.gd` 5.2 KB
- `backups_af6/main.gd` 18.3 KB
- `backups_af6/player.gd` 28.2 KB
- `backups_af6/project.godot` 756 B

**backups_c15l/** — 16 files, 274.8 KB

- `backups_c15l/actor.gd` 23.6 KB
- `backups_c15l/audio.gd` 2.4 KB
- `backups_c15l/bot.gd` 12.4 KB
- `backups_c15l/build_env_indoor.py` 14.9 KB
- `backups_c15l/build_env_indoor_c16pre.py` 18.3 KB
- `backups_c15l/fx.gd` 8.4 KB
- `backups_c15l/game_hud.gd` 7.4 KB
- `backups_c15l/level.gd` 27.8 KB
- `backups_c15l/main.gd` 17.5 KB
- `backups_c15l/npc.gd` 18.7 KB
- `backups_c15l/player.gd` 28.1 KB
- `backups_c15l/prof.gd` 396 B
- `backups_c15l/raid.gd` 44.5 KB — AF-5 raid deliverable
- `backups_c15l/raid_pre_layout.gd` 45.1 KB — AF-5 raid deliverable
- `backups_c15l/weapon.gd` 2.1 KB
- `backups_c15l/weapons_db.gd` 3.1 KB — weapons deliverable

**reference/** — 18 files, 6.4 MB

- `reference/gun_ref_fal.jpg` 107.9 KB — user gun photo reference
- `reference/gun_ref_glock17.jpg` 169.1 KB — user gun photo reference
- `reference/gun_ref_mp5.jpg` 126.5 KB — user gun photo reference
- `reference/map_kensington_blocks.jpg` 121.6 KB — user map reference (blocks, El, stations)
- `reference/sheet_afflicted.jpg` 600.4 KB — user concept/character sheet
- `reference/sheet_choi.jpg` 330.9 KB — user concept/character sheet
- `reference/sheet_citizens.jpg` 648.1 KB — user concept/character sheet
- `reference/sheet_enemy_faction.jpg` 590.6 KB — user concept/character sheet
- `reference/sheet_env_rowhouses.jpg` 529.3 KB — user concept/character sheet
- `reference/sheet_env_street.jpg` 412.5 KB — user concept/character sheet
- `reference/sheet_env_underground.jpg` 456.4 KB — user concept/character sheet
- `reference/sheet_ka_guard.jpg` 349.9 KB — user concept/character sheet
- `reference/sheet_miller.jpg` 351.9 KB — user concept/character sheet
- `reference/sheet_reid.jpg` 363.3 KB — user concept/character sheet
- `reference/target_shot_1.jpg` 388.2 KB — user target look screenshot
- `reference/target_shot_2.jpg` 362.8 KB — user target look screenshot
- `reference/target_shot_3.jpg` 354.2 KB — user target look screenshot
- `reference/target_shot_4.jpg` 306.5 KB — user target look screenshot

**reference/crops/** — 24 files, 2.7 MB

- `reference/crops/choi_back.png` 126.5 KB
- `reference/crops/choi_face.png` 98.1 KB
- `reference/crops/choi_facewin.png` 76.4 KB
- `reference/crops/choi_front.png` 134.8 KB
- `reference/crops/choi_gear.png` 90.3 KB
- `reference/crops/choi_side.png` 82.2 KB
- `reference/crops/ka_guard_back.png` 161.5 KB
- `reference/crops/ka_guard_face.png` 107.7 KB
- `reference/crops/ka_guard_facewin.png` 79.5 KB
- `reference/crops/ka_guard_front.png` 170.2 KB
- `reference/crops/ka_guard_gear.png` 107.1 KB
- `reference/crops/ka_guard_side.png` 105.0 KB
- `reference/crops/miller_back.png` 152.8 KB
- `reference/crops/miller_face.png` 99.1 KB
- `reference/crops/miller_facewin.png` 79.7 KB
- `reference/crops/miller_front.png` 166.4 KB
- `reference/crops/miller_gear.png` 110.8 KB
- `reference/crops/miller_side.png` 107.0 KB
- `reference/crops/reid_back.png` 166.6 KB
- `reference/crops/reid_face.png` 107.7 KB
- `reference/crops/reid_facewin.png` 86.3 KB
- `reference/crops/reid_front.png` 172.1 KB
- `reference/crops/reid_gear.png` 104.0 KB
- `reference/crops/reid_side.png` 106.8 KB

**shots/** — 423 files, 63.4 MB

- `shots/.gdignore` 0 B
- `shots/audit_open_a13.json` 547 B
- `shots/audit_open_b1.json` 547 B
- `shots/audit_open_box1.json` 646 B
- `shots/audit_open_box2.json` 547 B
- `shots/audit_open_box3.json` 547 B
- `shots/audit_open_box4.json` 547 B
- `shots/cast_back.png` 19.8 KB
- `shots/cast_civilians.png` 235.2 KB
- `shots/cast_faces_a.png` 231.2 KB
- `shots/cast_faces_b.png` 235.9 KB
- `shots/cast_faces_c.png` 230.1 KB
- `shots/cast_lineup.png` 200.6 KB
- `shots/cast_squad_a.png` 236.8 KB
- `shots/cast_squad_b_enemies.png` 279.9 KB
- `shots/env_barrier_concrete_34.png` 75.1 KB
- `shots/env_barrier_concrete_front.png` 49.3 KB
- `shots/env_barrier_jersey_yellow_34.png` 89.9 KB
- `shots/env_barrier_jersey_yellow_front.png` 55.9 KB
- `shots/env_bld_rowhouse_34.png` 274.9 KB
- `shots/env_bld_rowhouse_front.png` 187.8 KB
- `shots/env_bld_shop_34.png` 309.3 KB
- `shots/env_bld_shop_front.png` 156.9 KB
- `shots/env_bld_warehouse_34.png` 250.7 KB
- `shots/env_bld_warehouse_front.png` 193.4 KB
- `shots/env_compare_rh_buildings.png` 928.1 KB
- `shots/env_compare_rh_decals.png` 194.2 KB
- `shots/env_compare_rh_doors_windows.png` 287.9 KB
- `shots/env_compare_rh_modules.png` 499.6 KB
- `shots/env_compare_rh_street_props.png` 447.5 KB
- `shots/env_compare_street_buildings.png` 620.7 KB
- `shots/env_compare_street_details.png` 628.0 KB
- `shots/env_compare_street_props.png` 500.4 KB
- `shots/env_compare_street_terrain.png` 266.9 KB
- `shots/env_compare_street_vehicles.png` 257.9 KB
- `shots/env_compare_ug_lights.png` 222.2 KB
- `shots/env_compare_ug_props.png` 549.6 KB
- `shots/env_compare_ug_structures.png` 565.6 KB
- `shots/env_compare_ug_walls.png` 1.0 MB
- `shots/env_det_ac_unit_34.png` 102.7 KB
- `shots/env_det_ac_unit_front.png` 32.8 KB
- `shots/env_det_elec_box_34.png` 88.0 KB
- `shots/env_det_elec_box_front.png` 38.9 KB
- `shots/env_det_meter_boxes_34.png` 72.6 KB
- `shots/env_det_meter_boxes_front.png` 22.9 KB
- `shots/env_el_section_34.png` 106.6 KB
- `shots/env_el_section_front.png` 73.8 KB
- `shots/env_fence_chainlink_34.png` 236.4 KB
- `shots/env_fence_chainlink_front.png` 146.6 KB
- `shots/env_fence_gate_34.png` 225.1 KB
- `shots/env_fence_gate_front.png` 136.8 KB
- `shots/env_grass_tufts_34.png` 72.6 KB
- `shots/env_grass_tufts_front.png` 91.1 KB
- `shots/env_group_buildings.png` 95.6 KB
- `shots/env_group_details.png` 49.8 KB
- `shots/env_group_props.png` 53.0 KB
- `shots/env_group_rh_buildings.png` 141.5 KB
- `shots/env_group_rh_doors_windows.png` 58.8 KB
- `shots/env_group_rh_modules.png` 51.4 KB
- `shots/env_group_rh_props.png` 43.4 KB
- `shots/env_group_rh_street.png` 22.5 KB
- `shots/env_group_rh_surfaces_decals.png` 33.6 KB
- `shots/env_group_terrain.png` 56.8 KB
- `shots/env_group_ug_lights.png` 29.6 KB
- `shots/env_group_ug_props.png` 46.9 KB
- `shots/env_group_ug_structures.png` 45.1 KB
- `shots/env_group_ug_walls.png` 101.6 KB
- `shots/env_group_vehicles.png` 39.4 KB
- `shots/env_prop_barrel_34.png` 67.9 KB
- `shots/env_prop_barrel_front.png` 33.5 KB
- `shots/env_prop_dumpster_green_34.png` 84.0 KB
- `shots/env_prop_dumpster_green_front.png` 32.7 KB
- `shots/env_prop_dumpster_red_34.png` 87.3 KB
- `shots/env_prop_dumpster_red_front.png` 44.7 KB
- `shots/env_prop_mailbox_34.png` 66.6 KB
- `shots/env_prop_mailbox_front.png` 20.8 KB
- `shots/env_prop_news_box_34.png` 65.8 KB
- `shots/env_prop_news_box_front.png` 31.7 KB
- `shots/env_prop_pallet_34.png` 98.3 KB
- `shots/env_prop_pallet_front.png` 47.9 KB
- `shots/env_prop_phone_booth_34.png` 79.7 KB
- `shots/env_prop_phone_booth_front.png` 35.8 KB
- `shots/env_prop_trash_bags_34.png` 53.6 KB
- `shots/env_prop_trash_bags_front.png` 47.0 KB
- `shots/env_prop_trash_can_34.png` 49.4 KB
- `shots/env_prop_trash_can_front.png` 28.3 KB
- `shots/env_rh_abandoned_34.png` 357.5 KB
- `shots/env_rh_abandoned_front.png` 235.3 KB
- `shots/env_rh_awning_1_34.png` 58.2 KB
- `shots/env_rh_awning_1_front.png` 49.7 KB
- `shots/env_rh_awning_2_34.png` 50.7 KB
- `shots/env_rh_awning_2_front.png` 43.4 KB
- `shots/env_rh_awning_3_34.png` 43.8 KB
- `shots/env_rh_awning_3_front.png` 45.6 KB
- `shots/env_rh_barrier_concrete_34.png` 73.4 KB
- `shots/env_rh_barrier_concrete_front.png` 47.3 KB
- `shots/env_rh_barrier_jersey_34.png` 91.5 KB
- `shots/env_rh_barrier_jersey_front.png` 49.8 KB
- `shots/env_rh_bay_window_34.png` 88.5 KB
- `shots/env_rh_bay_window_front.png` 66.5 KB
- `shots/env_rh_cellar_door_34.png` 145.3 KB
- `shots/env_rh_cellar_door_front.png` 52.2 KB
- `shots/env_rh_corner_34.png` 290.1 KB
- `shots/env_rh_corner_front.png` 218.9 KB
- `shots/env_rh_crate_wood_34.png` 44.9 KB
- `shots/env_rh_crate_wood_front.png` 18.3 KB
- `shots/env_rh_curb_34.png` 20.6 KB
- `shots/env_rh_curb_front.png` 19.3 KB
- `shots/env_rh_decal_graffiti_1_34.png` 36.4 KB
- `shots/env_rh_decal_graffiti_1_front.png` 17.6 KB
- `shots/env_rh_decal_graffiti_2_34.png` 27.3 KB
- `shots/env_rh_decal_graffiti_2_front.png` 14.8 KB
- `shots/env_rh_decal_kensington_34.png` 41.1 KB
- `shots/env_rh_decal_kensington_front.png` 35.4 KB
- `shots/env_rh_door_1_34.png` 61.7 KB
- `shots/env_rh_door_1_front.png` 25.6 KB
- `shots/env_rh_door_2_34.png` 59.7 KB
- `shots/env_rh_door_2_front.png` 26.2 KB
- `shots/env_rh_door_3_34.png` 64.4 KB
- `shots/env_rh_door_3_front.png` 28.0 KB
- `shots/env_rh_door_4_34.png` 59.8 KB
- `shots/env_rh_door_4_front.png` 31.7 KB
- `shots/env_rh_dumpster_34.png` 76.3 KB
- `shots/env_rh_dumpster_front.png` 29.7 KB
- `shots/env_rh_fence_wood_34.png` 76.0 KB
- `shots/env_rh_fence_wood_front.png` 32.8 KB
- `shots/env_rh_fire_escape_34.png` 46.1 KB
- `shots/env_rh_fire_escape_front.png` 31.2 KB
- `shots/env_rh_gate_wood_34.png` 47.6 KB
- `shots/env_rh_gate_wood_front.png` 26.6 KB
- `shots/env_rh_grass_34.png` 40.0 KB
- `shots/env_rh_grass_front.png` 33.4 KB
- `shots/env_rh_mailbox_usps_34.png` 29.8 KB
- `shots/env_rh_mailbox_usps_front.png` 15.8 KB
- `shots/env_rh_mailbox_wall_34.png` 30.4 KB
- `shots/env_rh_mailbox_wall_front.png` 14.3 KB
- `shots/env_rh_manhole_34.png` 22.0 KB
- `shots/env_rh_manhole_front.png` 45.5 KB
- `shots/env_rh_milk_crate_34.png` 48.6 KB
- `shots/env_rh_milk_crate_front.png` 12.0 KB
- `shots/env_rh_narrow_34.png` 355.1 KB
- `shots/env_rh_narrow_front.png` 234.5 KB
- `shots/env_rh_pallets_34.png` 110.4 KB
- `shots/env_rh_pallets_front.png` 29.3 KB
- `shots/env_rh_parapet_bracket_34.png` 69.2 KB
- `shots/env_rh_parapet_bracket_front.png` 49.0 KB
- `shots/env_rh_parapet_flat_34.png` 68.6 KB
- `shots/env_rh_parapet_flat_front.png` 40.3 KB
- `shots/env_rh_parapet_stepped_34.png` 74.9 KB
- `shots/env_rh_parapet_stepped_front.png` 55.9 KB
- `shots/env_rh_poster_eviction_34.png` 47.4 KB
- `shots/env_rh_poster_eviction_front.png` 24.4 KB
- `shots/env_rh_poster_missing_34.png` 44.7 KB
- `shots/env_rh_poster_missing_front.png` 23.3 KB
- `shots/env_rh_poster_torn_34.png` 47.3 KB
- `shots/env_rh_poster_torn_front.png` 24.8 KB
- `shots/env_rh_railing_1_34.png` 65.2 KB
- `shots/env_rh_railing_1_front.png` 15.2 KB
- `shots/env_rh_railing_2_34.png` 64.6 KB
- `shots/env_rh_railing_2_front.png` 6.9 KB
- `shots/env_rh_railing_3_34.png` 69.0 KB
- `shots/env_rh_railing_3_front.png` 15.7 KB
- `shots/env_rh_rear_wall_34.png` 137.9 KB
- `shots/env_rh_rear_wall_front.png` 96.8 KB
- `shots/env_rh_recycle_bin_34.png` 46.4 KB
- `shots/env_rh_recycle_bin_front.png` 19.8 KB
- `shots/env_rh_row3_34.png` 277.4 KB
- `shots/env_rh_row3_front.png` 265.9 KB
- `shots/env_rh_sedan_34.png` 47.3 KB
- `shots/env_rh_sedan_front.png` 41.3 KB
- `shots/env_rh_sidewalk_slab_34.png` 26.0 KB
- `shots/env_rh_sidewalk_slab_front.png` 26.6 KB
- `shots/env_rh_stoop_34.png` 142.8 KB
- `shots/env_rh_stoop_front.png` 26.8 KB
- `shots/env_rh_storm_drain_34.png` 25.1 KB
- `shots/env_rh_storm_drain_front.png` 48.8 KB
- `shots/env_rh_street_lamp_34.png` 30.1 KB
- `shots/env_rh_street_lamp_front.png` 25.3 KB
- `shots/env_rh_street_signs_34.png` 43.4 KB
- `shots/env_rh_street_signs_front.png` 29.4 KB
- `shots/env_rh_traffic_cone_34.png` 40.4 KB
- `shots/env_rh_traffic_cone_front.png` 27.9 KB
- `shots/env_rh_trash_bag_34.png` 72.7 KB
- `shots/env_rh_trash_bag_front.png` 28.1 KB
- `shots/env_rh_trash_can_34.png` 40.6 KB
- `shots/env_rh_trash_can_front.png` 19.3 KB
- `shots/env_rh_utility_details_34.png` 37.4 KB
- `shots/env_rh_utility_details_front.png` 31.4 KB
- `shots/env_rh_utility_pole_34.png` 22.3 KB
- `shots/env_rh_utility_pole_front.png` 12.8 KB
- `shots/env_rh_window_1_34.png` 60.4 KB
- `shots/env_rh_window_1_front.png` 23.0 KB
- `shots/env_rh_window_2_34.png` 55.3 KB
- `shots/env_rh_window_2_front.png` 21.6 KB
- `shots/env_rh_window_3_34.png` 65.8 KB
- `shots/env_rh_window_3_front.png` 23.4 KB
- `shots/env_rh_window_4_34.png` 63.5 KB
- `shots/env_rh_window_4_front.png` 24.8 KB
- `shots/env_rh_window_5_34.png` 60.0 KB
- `shots/env_rh_window_5_front.png` 22.5 KB
- `shots/env_rubble_concrete_34.png` 85.2 KB
- `shots/env_rubble_concrete_front.png` 72.0 KB
- `shots/env_rubble_wood_34.png` 82.5 KB
- `shots/env_rubble_wood_front.png` 68.7 KB
- `shots/env_street_composite.png` 266.5 KB
- `shots/env_street_top.png` 181.7 KB
- `shots/env_street_wide.png` 222.1 KB
- `shots/env_ug_barrels_34.png` 97.4 KB
- `shots/env_ug_barrels_front.png` 57.9 KB
- `shots/env_ug_barrier_concrete_34.png` 102.5 KB
- `shots/env_ug_barrier_concrete_front.png` 64.9 KB
- `shots/env_ug_barrier_hazard_34.png` 112.1 KB
- `shots/env_ug_barrier_hazard_front.png` 67.5 KB
- `shots/env_ug_catwalk_34.png` 51.2 KB
- `shots/env_ug_catwalk_front.png` 14.6 KB
- `shots/env_ug_chair_34.png` 15.6 KB
- `shots/env_ug_chair_front.png` 7.1 KB
- `shots/env_ug_crates_34.png` 131.1 KB
- `shots/env_ug_crates_front.png` 68.2 KB
- `shots/env_ug_dumpster_34.png` 90.3 KB
- `shots/env_ug_dumpster_front.png` 50.9 KB
- `shots/env_ug_electrical_panel_34.png` 75.3 KB
- `shots/env_ug_electrical_panel_front.png` 41.2 KB
- `shots/env_ug_exit_sign_34.png` 28.0 KB
- `shots/env_ug_exit_sign_front.png` 39.3 KB
- `shots/env_ug_fence_34.png` 203.8 KB
- `shots/env_ug_fence_front.png` 116.0 KB
- `shots/env_ug_fence_gate_34.png` 213.1 KB
- `shots/env_ug_fence_gate_front.png` 137.9 KB
- `shots/env_ug_light_fluorescent_34.png` 21.7 KB
- `shots/env_ug_light_fluorescent_front.png` 38.9 KB
- `shots/env_ug_light_pendant_34.png` 11.6 KB
- `shots/env_ug_light_pendant_front.png` 35.6 KB
- `shots/env_ug_light_wall_34.png` 40.7 KB
- `shots/env_ug_light_wall_front.png` 17.1 KB
- `shots/env_ug_lockers_34.png` 121.2 KB
- `shots/env_ug_lockers_front.png` 55.4 KB
- `shots/env_ug_pillar_34.png` 154.2 KB
- `shots/env_ug_pillar_front.png` 113.0 KB
- `shots/env_ug_pipe_l_34.png` 74.3 KB
- `shots/env_ug_pipe_l_front.png` 21.0 KB
- `shots/env_ug_pipe_straight_34.png` 37.6 KB
- `shots/env_ug_pipe_straight_front.png` 25.3 KB
- `shots/env_ug_security_camera_34.png` 13.8 KB
- `shots/env_ug_security_camera_front.png` 68.5 KB
- `shots/env_ug_shelving_34.png` 135.3 KB
- `shots/env_ug_shelving_front.png` 32.6 KB
- `shots/env_ug_staircase_34.png` 84.0 KB
- `shots/env_ug_staircase_front.png` 15.1 KB
- `shots/env_ug_tank_34.png` 110.8 KB
- `shots/env_ug_tank_front.png` 49.5 KB
- `shots/env_ug_vent_fan_34.png` 35.9 KB
- `shots/env_ug_vent_fan_front.png` 54.7 KB
- `shots/env_ug_vent_large_34.png` 37.5 KB
- `shots/env_ug_vent_large_front.png` 55.8 KB
- `shots/env_ug_vent_small_34.png` 22.7 KB
- `shots/env_ug_vent_small_front.png` 32.3 KB
- `shots/env_ug_wall_door_34.png` 246.9 KB
- `shots/env_ug_wall_door_front.png` 140.9 KB
- `shots/env_ug_wall_panel_box_34.png` 196.0 KB
- `shots/env_ug_wall_panel_box_front.png` 105.2 KB
- `shots/env_ug_wall_panels_34.png` 187.0 KB
- `shots/env_ug_wall_panels_front.png` 108.8 KB
- `shots/env_ug_wall_plain_34.png` 230.7 KB
- `shots/env_ug_wall_plain_front.png` 140.8 KB
- `shots/env_ug_wall_tunnel_34.png` 273.5 KB
- `shots/env_ug_wall_tunnel_front.png` 94.5 KB
- `shots/env_ug_wall_vent_34.png` 194.2 KB
- `shots/env_ug_wall_vent_front.png` 112.1 KB
- `shots/env_veh_police_34.png` 68.1 KB
- `shots/env_veh_police_front.png` 55.5 KB
- `shots/env_veh_sedan_34.png` 43.5 KB
- `shots/env_veh_sedan_front.png` 38.9 KB
- `shots/env_veh_suv_34.png` 35.5 KB
- `shots/env_veh_suv_front.png` 25.7 KB
- `shots/env_veh_van_34.png` 72.9 KB
- `shots/env_veh_van_front.png` 58.1 KB
- `shots/first_character_34.png` 151.7 KB
- `shots/first_character_back.png` 105.5 KB
- `shots/first_character_front.png` 124.4 KB
- `shots/first_character_head.png` 137.0 KB
- `shots/first_character_street.png` 345.3 KB
- `shots/guns_ak_shotgun_closeup.png` 183.0 KB
- `shots/guns_lineup.png` 122.3 KB
- `shots/guns_m4_closeup.png` 214.4 KB
- `shots/guns_pistols_mags_closeup.png` 133.9 KB
- `shots/hst_boss_34.png` 40.9 KB
- `shots/hst_boss_back.png` 25.1 KB
- `shots/hst_boss_face.png` 40.1 KB
- `shots/hst_boss_facefront.png` 31.8 KB
- `shots/hst_boss_front.png` 36.0 KB
- `shots/hst_boss_side.png` 22.6 KB
- `shots/hst_boss_street.png` 351.1 KB
- `shots/hst_dealer_34.png` 44.8 KB
- `shots/hst_dealer_back.png` 28.8 KB
- `shots/hst_dealer_face.png` 41.6 KB
- `shots/hst_dealer_facefront.png` 32.4 KB
- `shots/hst_dealer_front.png` 38.1 KB
- `shots/hst_dealer_side.png` 24.6 KB
- `shots/hst_dealer_street.png` 356.2 KB
- `shots/hst_enforcer_34.png` 47.0 KB
- `shots/hst_enforcer_back.png` 32.7 KB
- `shots/hst_enforcer_face.png` 53.3 KB
- `shots/hst_enforcer_facefront.png` 53.7 KB
- `shots/hst_enforcer_front.png` 40.3 KB
- `shots/hst_enforcer_side.png` 29.6 KB
- `shots/hst_enforcer_street.png` 356.3 KB
- `shots/hudicon_ak47.png` 29.9 KB
- `shots/hudicon_m4a1_sd.png` 32.0 KB
- `shots/hudicon_m9.png` 21.5 KB
- `shots/hudicon_mp5sd.png` 26.6 KB
- `shots/hudicon_shotgun_870.png` 17.2 KB
- `shots/look__0.png` 213.8 KB
- `shots/look_boxt_0.png` 199.6 KB
- `shots/look_k13_01_0.png` 292.6 KB
- `shots/look_k13_02_0.png` 249.2 KB
- `shots/look_k13_03_0.png` 227.4 KB
- `shots/look_k13_04_0.png` 209.8 KB
- `shots/look_k13_05_0.png` 258.1 KB
- `shots/look_k13_06_0.png` 102.2 KB
- `shots/look_k13_07_0.png` 238.7 KB
- `shots/look_mmchk_0.png` 237.8 KB
- `shots/look_sh23_0.png` 242.1 KB
- `shots/look_sh23b_0.png` 446.1 KB
- `shots/look_sh50_0.png` 379.6 KB
- `shots/look_sh50a_0.png` 298.6 KB
- `shots/look_sh50b_0.png` 162.4 KB
- `shots/look_sh50f_0.png` 607.1 KB
- `shots/look_shmap_0.png` 184.2 KB
- `shots/look_shmapf_0.png` 190.0 KB
- `shots/perf_open.json` 911 B
- `shots/poses_34.png` 192.5 KB
- `shots/poses_aim_close.png` 278.9 KB
- `shots/poses_side.png` 151.9 KB
- `shots/rh_wet_avenue.png` 240.7 KB
- `shots/rh_wet_corner.png` 233.1 KB
- `shots/rh_wet_street_reid.png` 293.5 KB
- `shots/target_compare.png` 1.2 MB
- `shots/target_mimic_shot1.png` 348.2 KB
- `shots/target_mimic_shot4.png` 322.5 KB
- `shots/tex_sheet.png` 410.7 KB
- `shots/ug_composite.png` 348.1 KB
- `shots/ug_composite_wide.png` 345.0 KB
- `shots/v2_choi_34.png` 165.1 KB
- `shots/v2_choi_back.png` 107.8 KB
- `shots/v2_choi_face.png` 152.5 KB
- `shots/v2_choi_front.png` 136.2 KB
- `shots/v2_choi_gear.png` 173.1 KB
- `shots/v2_choi_sheet.png` 1.0 MB
- `shots/v2_choi_side.png` 128.8 KB
- `shots/v2_choi_street.png` 341.0 KB
- `shots/v2_heroes_lineup.png` 177.5 KB
- `shots/v2_ka_guard_34.png` 168.2 KB
- `shots/v2_ka_guard_back.png` 112.6 KB
- `shots/v2_ka_guard_face.png` 145.9 KB
- `shots/v2_ka_guard_front.png` 142.2 KB
- `shots/v2_ka_guard_gear.png` 178.6 KB
- `shots/v2_ka_guard_sheet.png` 1.1 MB
- `shots/v2_ka_guard_side.png` 133.6 KB
- `shots/v2_ka_guard_street.png` 341.6 KB
- `shots/v2_miller_34.png` 171.2 KB
- `shots/v2_miller_back.png` 111.5 KB
- `shots/v2_miller_face.png` 165.4 KB
- `shots/v2_miller_front.png` 140.8 KB
- `shots/v2_miller_gear.png` 185.4 KB
- `shots/v2_miller_sheet.png` 1.1 MB
- `shots/v2_miller_side.png` 138.3 KB
- `shots/v2_miller_street.png` 340.5 KB
- `shots/v2_reid_34.png` 168.6 KB
- `shots/v2_reid_back.png` 114.2 KB
- `shots/v2_reid_face.png` 162.0 KB
- `shots/v2_reid_front.png` 140.5 KB
- `shots/v2_reid_gear.png` 182.4 KB
- `shots/v2_reid_sheet.png` 1.1 MB
- `shots/v2_reid_side.png` 132.9 KB
- `shots/v2_reid_street.png` 339.7 KB
- `shots/v3_choi_34.png` 84.7 KB
- `shots/v3_choi_back.png` 86.6 KB
- `shots/v3_choi_compare.png` 1.0 MB
- `shots/v3_choi_face.png` 87.0 KB
- `shots/v3_choi_facefront.png` 86.6 KB
- `shots/v3_choi_front.png` 95.5 KB
- `shots/v3_choi_side.png` 61.6 KB
- `shots/v3_choi_street.png` 348.0 KB
- `shots/v3_ka_guard_34.png` 95.1 KB
- `shots/v3_ka_guard_back.png` 92.9 KB
- `shots/v3_ka_guard_compare.png` 1.1 MB
- `shots/v3_ka_guard_face.png` 89.2 KB
- `shots/v3_ka_guard_facefront.png` 86.2 KB
- `shots/v3_ka_guard_front.png` 101.8 KB
- `shots/v3_ka_guard_side.png` 68.1 KB
- `shots/v3_ka_guard_street.png` 350.9 KB
- `shots/v3_miller_34.png` 98.7 KB
- `shots/v3_miller_back.png` 95.8 KB
- `shots/v3_miller_compare.png` 1.1 MB
- `shots/v3_miller_face.png` 91.3 KB
- `shots/v3_miller_facefront.png` 89.4 KB
- `shots/v3_miller_front.png` 108.1 KB
- `shots/v3_miller_side.png` 68.6 KB
- `shots/v3_miller_street.png` 349.2 KB
- `shots/v3_reid_34.png` 95.3 KB
- `shots/v3_reid_back.png` 95.0 KB
- `shots/v3_reid_compare.png` 1.1 MB
- `shots/v3_reid_face.png` 90.1 KB
- `shots/v3_reid_facefront.png` 87.9 KB
- `shots/v3_reid_front.png` 103.6 KB
- `shots/v3_reid_side.png` 68.0 KB
- `shots/v3_reid_street.png` 350.5 KB
- `shots/walk_open_box.json` 3.4 KB
- `shots/walk_open_box_el.json` 312 B
- `shots/walk_open_box_grid.json` 442 B
- `shots/walk_open_curb13.json` 469 B
- `shots/walk_open_curbbox.json` 266 B
- `shots/walk_open_curbbox4.json` 266 B
- `shots/walk_open_el13.json` 231 B
- `shots/walk_open_elbox.json` 232 B
- `shots/walk_open_elbox4.json` 232 B
- `shots/walk_open_grid13e.json` 539 B
- `shots/walk_open_gridbox.json` 275 B
- `shots/walk_open_gridbox4.json` 275 B
- `shots/wpn_shots.zip` 2.4 MB
- `shots/wpn_shots_r3.zip` 2.5 MB
- `shots/wpn_shots_r4.zip` 2.5 MB

**shots/wpn/** — 26 files, 2.7 MB

- `shots/wpn/wpn_fn_fal_left.png` 41.5 KB
- `shots/wpn/wpn_fn_fal_q34.png` 116.0 KB
- `shots/wpn/wpn_fn_fal_q34b.png` 82.7 KB
- `shots/wpn/wpn_fn_fal_reid_rifle_aim.png` 158.6 KB
- `shots/wpn/wpn_fn_fal_reid_rifle_aim_close.png` 188.2 KB
- `shots/wpn/wpn_fn_fal_reid_rifle_ready.png` 159.5 KB
- `shots/wpn/wpn_fn_fal_reid_rifle_ready_close.png` 197.9 KB
- `shots/wpn/wpn_fn_fal_side.png` 42.6 KB
- `shots/wpn/wpn_fn_fal_top.png` 15.1 KB
- `shots/wpn/wpn_glock17_left.png` 32.4 KB
- `shots/wpn/wpn_glock17_q34.png` 117.5 KB
- `shots/wpn/wpn_glock17_q34b.png` 74.0 KB
- `shots/wpn/wpn_glock17_reid_pistol_aim.png` 153.9 KB
- `shots/wpn/wpn_glock17_reid_pistol_aim_close.png` 222.9 KB
- `shots/wpn/wpn_glock17_side.png` 33.5 KB
- `shots/wpn/wpn_glock17_top.png` 14.1 KB
- `shots/wpn/wpn_lineup.png` 66.3 KB
- `shots/wpn/wpn_mp5_left.png` 32.1 KB
- `shots/wpn/wpn_mp5_q34.png` 110.5 KB
- `shots/wpn/wpn_mp5_q34b.png` 77.9 KB
- `shots/wpn/wpn_mp5_reid_rifle_aim.png` 157.1 KB
- `shots/wpn/wpn_mp5_reid_rifle_aim_close.png` 216.6 KB
- `shots/wpn/wpn_mp5_reid_rifle_ready.png` 157.3 KB
- `shots/wpn/wpn_mp5_reid_rifle_ready_close.png` 230.0 KB
- `shots/wpn/wpn_mp5_side.png` 31.9 KB
- `shots/wpn/wpn_mp5_top.png` 15.2 KB

**tools/** — 1 files, 0 B

- `tools/.gdignore` 0 B

### 4c. Uploads folder deliverables (/workspace/uploads/ute_v2_assets = E:\UnderTheEl_v2\uploads_ute_v2_assets) (generated)


**uploads/./** — 263 files, 226.7 MB

- `uploads/.first_character_sent` 189 B
- `uploads/AF4_PROGRESS.md` 11.6 KB — project document
- `uploads/AF5_PROGRESS.md` 10.7 KB — project document
- `uploads/AF6_PROGRESS.md` 1.5 KB — project document
- `uploads/AF7_PROGRESS.md` 13.8 KB — project document
- `uploads/ANIM_READY.txt` 1.3 KB — phase readiness note
- `uploads/CHAT_LOG.md` 59.4 KB — project document
- `uploads/CONTEXT.md` 121.3 KB — project document
- `uploads/CONTEXT_READY.txt` 376 B — phase readiness note
- `uploads/ENV_READY.txt` 10.0 KB — phase readiness note
- `uploads/FIRST_CHARACTER_READY.txt` 1.2 KB — phase readiness note
- `uploads/FIRST_CHARACTER_READY_v2.txt` 1.4 KB
- `uploads/PHASE1A2_READY.txt` 941 B — phase readiness note
- `uploads/PHASE1A3_READY.txt` 2.0 KB — phase readiness note
- `uploads/PHASE1A_NOTES.md` 2.7 KB — project document
- `uploads/PHASE1A_READY.txt` 531 B — phase readiness note
- `uploads/PHILLY_STREETS.md` 4.9 KB — project document
- `uploads/RAID_READY.txt` 3.3 KB — phase readiness note
- `uploads/V2_CHARACTER_READY.txt` 1.4 KB — phase readiness note
- `uploads/V3_CHARACTER_READY.txt` 1.8 KB — phase readiness note
- `uploads/WEAPONS_READY.txt` 3.3 KB — phase readiness note
- `uploads/anim_slice_aim_fire.mp4` 1.7 MB
- `uploads/anim_slice_reload.mp4` 1.9 MB
- `uploads/anim_slice_reload_fal.gif` 2.8 MB
- `uploads/audit_open_pc_a2.json` 547 B
- `uploads/brightness_compare.png` 1.6 MB
- `uploads/compare_cover.mp4` 5.0 MB
- `uploads/compare_reload.mp4` 6.4 MB
- `uploads/compare_strafe_fire.mp4` 1.6 MB
- `uploads/compare_walk_turn.mp4` 10.4 MB
- `uploads/env_compare_rh_buildings.png` 928.1 KB
- `uploads/env_compare_rh_decals.png` 194.2 KB
- `uploads/env_compare_rh_doors_windows.png` 287.9 KB
- `uploads/env_compare_rh_modules.png` 499.6 KB
- `uploads/env_compare_rh_street_props.png` 447.5 KB
- `uploads/env_compare_street_buildings.png` 620.7 KB
- `uploads/env_compare_street_details.png` 628.0 KB
- `uploads/env_compare_street_props.png` 500.4 KB
- `uploads/env_compare_street_terrain.png` 266.9 KB
- `uploads/env_compare_street_vehicles.png` 257.9 KB
- `uploads/env_compare_ug_lights.png` 222.2 KB
- `uploads/env_compare_ug_props.png` 549.6 KB
- `uploads/env_compare_ug_structures.png` 565.6 KB
- `uploads/env_compare_ug_walls.png` 1.0 MB
- `uploads/env_group_buildings.png` 95.6 KB
- `uploads/env_group_details.png` 49.8 KB
- `uploads/env_group_props.png` 53.0 KB
- `uploads/env_group_rh_buildings.png` 141.5 KB
- `uploads/env_group_rh_doors_windows.png` 58.8 KB
- `uploads/env_group_rh_modules.png` 51.4 KB
- `uploads/env_group_rh_props.png` 43.4 KB
- `uploads/env_group_rh_street.png` 22.5 KB
- `uploads/env_group_rh_surfaces_decals.png` 33.6 KB
- `uploads/env_group_terrain.png` 56.8 KB
- `uploads/env_group_ug_lights.png` 29.6 KB
- `uploads/env_group_ug_props.png` 46.9 KB
- `uploads/env_group_ug_structures.png` 45.1 KB
- `uploads/env_group_ug_walls.png` 101.6 KB
- `uploads/env_group_vehicles.png` 39.4 KB
- `uploads/env_street_composite.png` 266.5 KB
- `uploads/env_street_wide.png` 222.1 KB
- `uploads/faction_compare_sheet.png` 824.8 KB
- `uploads/filmstrip_final_aim_fire.png` 280.3 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_final_cover_peek.png` 289.3 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_final_melee.png` 383.8 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_final_mission.png` 281.2 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_final_reload.png` 264.5 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_final_strafe_fire.png` 259.2 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_final_vault.png` 251.6 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_final_walk.png` 263.9 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_fluid_aim_fire.png` 280.9 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_fluid_benchmark.png` 234.1 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_fluid_cover.png` 280.2 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_fluid_mission.png` 296.6 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_fluid_reload.png` 265.5 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_fluid_strafe_fire.png` 260.9 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_fluid_walk_turn.png` 259.4 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_raid_breach.png` 358.4 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_raid_full.png` 332.2 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_raid_stairs.png` 333.0 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_slice_aim_fire.png` 981.6 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_slice_loco.png` 884.9 KB — c13 fluid-motion clip/filmstrip
- `uploads/filmstrip_slice_reload.png` 925.8 KB — c13 fluid-motion clip/filmstrip
- `uploads/final_aim_fire.mp4` 4.5 MB
- `uploads/final_cover_peek.mp4` 3.2 MB
- `uploads/final_melee.mp4` 1.5 MB
- `uploads/final_mission.mp4` 11.5 MB
- `uploads/final_reload.mp4` 4.6 MB
- `uploads/final_strafe_fire.mp4` 1.1 MB
- `uploads/final_vault.mp4` 1.6 MB
- `uploads/final_walk.mp4` 6.9 MB
- `uploads/first_character_34.png` 151.7 KB
- `uploads/first_character_atlas.png` 77.7 KB
- `uploads/first_character_back.png` 105.5 KB
- `uploads/first_character_front.png` 124.4 KB
- `uploads/first_character_head.png` 137.0 KB
- `uploads/first_character_street.png` 345.3 KB
- `uploads/fluid_aim_fire.mp4` 4.5 MB — c13 fluid-motion clip/filmstrip
- `uploads/fluid_benchmark.mp4` 5.8 MB — c13 fluid-motion clip/filmstrip
- `uploads/fluid_cover.mp4` 3.4 MB — c13 fluid-motion clip/filmstrip
- `uploads/fluid_mission.mp4` 14.3 MB — c13 fluid-motion clip/filmstrip
- `uploads/fluid_reload.mp4` 4.3 MB — c13 fluid-motion clip/filmstrip
- `uploads/fluid_strafe_fire.mp4` 1.1 MB — c13 fluid-motion clip/filmstrip
- `uploads/fluid_walk_turn.mp4` 6.9 MB — c13 fluid-motion clip/filmstrip
- `uploads/kensington_01.png` 614.9 KB — Phase 1A.3 screenshot
- `uploads/kensington_02.png` 584.5 KB — Phase 1A.3 screenshot
- `uploads/kensington_03.png` 585.2 KB — Phase 1A.3 screenshot
- `uploads/kensington_04.png` 519.8 KB — Phase 1A.3 screenshot
- `uploads/kensington_05.png` 630.3 KB — Phase 1A.3 screenshot
- `uploads/kensington_06.png` 166.9 KB — Phase 1A.3 screenshot
- `uploads/kensington_07_hud.png` 558.3 KB — Phase 1A.3 screenshot
- `uploads/kensington_compare.png` 1.2 MB — 1A.2 vs 1A.3 comparison
- `uploads/main_menu.png` 293.1 KB
- `uploads/pc_hd630_rh_wet_street_reid.png` 300.6 KB
- `uploads/pc_hd630_target_mimic_shot1.png` 348.4 KB
- `uploads/pc_hd630_v2_heroes_lineup.png` 176.4 KB
- `uploads/pc_hd630_v3_reid_34.png` 95.2 KB
- `uploads/perf_open_KA_a2.json` 922 B
- `uploads/perf_open_allegheny_af7.json` 899 B
- `uploads/perf_open_cornerstore_a2.json` 922 B
- `uploads/perf_open_walk_af7.json` 1.2 KB
- `uploads/perf_open_walkel_a2.json` 1.1 KB
- `uploads/perf_open_walkgrid_a2.json` 1.2 KB
- `uploads/phillystreet_01.png` 545.5 KB — Phase 1A.2 screenshot
- `uploads/phillystreet_02.png` 372.4 KB — Phase 1A.2 screenshot
- `uploads/phillystreet_03.png` 626.0 KB — Phase 1A.2 screenshot
- `uploads/phillystreet_04.png` 736.1 KB — Phase 1A.2 screenshot
- `uploads/phillystreet_05.png` 481.2 KB — Phase 1A.2 screenshot
- `uploads/phillystreet_compare.png` 1.4 MB — Phase 1A.2 screenshot
- `uploads/raid_breach.mp4` 2.0 MB — AF-5 raid deliverable
- `uploads/raid_full.mp4` 11.6 MB — AF-5 raid deliverable
- `uploads/raid_overview.png` 50.8 KB — AF-5 raid deliverable
- `uploads/raid_stairs.mp4` 2.5 MB — AF-5 raid deliverable
- `uploads/raid_v2_breach.mp4` 3.1 MB — AF-5 raid deliverable
- `uploads/raid_v2_compare.png` 2.5 MB — AF-5 raid deliverable
- `uploads/raid_v2_full.mp4` 9.8 MB — AF-5 raid deliverable
- `uploads/raid_v2_overview.png` 76.9 KB — AF-5 raid deliverable
- `uploads/rh_wet_avenue.png` 240.7 KB
- `uploads/rh_wet_corner.png` 233.1 KB
- `uploads/rh_wet_street_reid.png` 293.5 KB
- `uploads/street_01_el_kensington_ave.png` 365.5 KB — Phase 1A screenshot
- `uploads/street_02_rowhouse_block_T3.png` 320.1 KB — Phase 1A screenshot
- `uploads/street_03_tioga_storefronts_T4.png` 316.3 KB — Phase 1A screenshot
- `uploads/street_04_park_lower_kensington.png` 168.2 KB — Phase 1A screenshot
- `uploads/street_05_parking_garage.png` 345.9 KB — Phase 1A screenshot
- `uploads/stronghold_t2_trap_house_k023.png` 446.1 KB
- `uploads/stronghold_t5_triad_hq_k050.png` 607.1 KB
- `uploads/stronghold_territory_map.png` 190.0 KB
- `uploads/target_compare.png` 1.2 MB
- `uploads/target_mimic_shot1.png` 348.2 KB
- `uploads/target_mimic_shot4.png` 322.5 KB
- `uploads/territory_map.png` 108.4 KB
- `uploads/ug_composite.png` 348.1 KB
- `uploads/ug_composite_wide.png` 345.0 KB
- `uploads/ute_1b_build.zip` 12.2 MB
- `uploads/ute_game_af7.zip` 10.4 MB
- `uploads/ute_game_c16.zip` 5.7 MB
- `uploads/v2_choi_34.png` 165.1 KB
- `uploads/v2_choi_back.png` 107.8 KB
- `uploads/v2_choi_face.png` 152.5 KB
- `uploads/v2_choi_front.png` 136.2 KB
- `uploads/v2_choi_gear.png` 173.1 KB
- `uploads/v2_choi_sheet.png` 1.0 MB
- `uploads/v2_choi_side.png` 128.8 KB
- `uploads/v2_choi_street.png` 341.0 KB
- `uploads/v2_heroes_lineup.png` 177.5 KB
- `uploads/v2_ka_guard_34.png` 168.2 KB
- `uploads/v2_ka_guard_back.png` 112.6 KB
- `uploads/v2_ka_guard_face.png` 145.9 KB
- `uploads/v2_ka_guard_front.png` 142.2 KB
- `uploads/v2_ka_guard_gear.png` 178.6 KB
- `uploads/v2_ka_guard_sheet.png` 1.1 MB
- `uploads/v2_ka_guard_side.png` 133.6 KB
- `uploads/v2_ka_guard_street.png` 341.6 KB
- `uploads/v2_miller_34.png` 171.2 KB
- `uploads/v2_miller_back.png` 111.5 KB
- `uploads/v2_miller_face.png` 165.4 KB
- `uploads/v2_miller_front.png` 140.8 KB
- `uploads/v2_miller_gear.png` 185.4 KB
- `uploads/v2_miller_sheet.png` 1.1 MB
- `uploads/v2_miller_side.png` 138.3 KB
- `uploads/v2_miller_street.png` 340.5 KB
- `uploads/v2_reid_34.png` 168.6 KB
- `uploads/v2_reid_back.png` 114.2 KB
- `uploads/v2_reid_face.png` 162.0 KB
- `uploads/v2_reid_front.png` 140.5 KB
- `uploads/v2_reid_gear.png` 182.4 KB
- `uploads/v2_reid_sheet.png` 1.1 MB
- `uploads/v2_reid_side.png` 132.9 KB
- `uploads/v2_reid_street.png` 339.7 KB
- `uploads/v3_choi_34.png` 84.7 KB
- `uploads/v3_choi_back.png` 86.6 KB
- `uploads/v3_choi_compare.png` 1.0 MB
- `uploads/v3_choi_face.png` 87.0 KB
- `uploads/v3_choi_facefront.png` 86.6 KB
- `uploads/v3_choi_front.png` 95.5 KB
- `uploads/v3_choi_side.png` 61.6 KB
- `uploads/v3_choi_street.png` 348.0 KB
- `uploads/v3_ka_guard_34.png` 95.1 KB
- `uploads/v3_ka_guard_back.png` 92.9 KB
- `uploads/v3_ka_guard_compare.png` 1.1 MB
- `uploads/v3_ka_guard_face.png` 89.2 KB
- `uploads/v3_ka_guard_facefront.png` 86.2 KB
- `uploads/v3_ka_guard_front.png` 101.8 KB
- `uploads/v3_ka_guard_side.png` 68.1 KB
- `uploads/v3_ka_guard_street.png` 350.9 KB
- `uploads/v3_miller_34.png` 98.7 KB
- `uploads/v3_miller_back.png` 95.8 KB
- `uploads/v3_miller_compare.png` 1.1 MB
- `uploads/v3_miller_face.png` 91.3 KB
- `uploads/v3_miller_facefront.png` 89.4 KB
- `uploads/v3_miller_front.png` 108.1 KB
- `uploads/v3_miller_side.png` 68.6 KB
- `uploads/v3_miller_street.png` 349.2 KB
- `uploads/v3_reid_34.png` 95.3 KB
- `uploads/v3_reid_back.png` 95.0 KB
- `uploads/v3_reid_compare.png` 1.1 MB
- `uploads/v3_reid_face.png` 90.1 KB
- `uploads/v3_reid_facefront.png` 87.9 KB
- `uploads/v3_reid_front.png` 103.6 KB
- `uploads/v3_reid_side.png` 68.0 KB
- `uploads/v3_reid_street.png` 350.5 KB
- `uploads/visibility_compare.png` 1.2 MB
- `uploads/walk_curb_stoop_a2.json` 266 B
- `uploads/walk_grid_a2.json` 275 B
- `uploads/walk_test_el_headless.json` 312 B
- `uploads/walk_test_streetgrid_headless.json` 442 B
- `uploads/weapons_atlas_x2.png` 54.8 KB — weapons deliverable
- `uploads/weapons_lineup.png` 65.6 KB — weapons deliverable
- `uploads/weapons_ref_compare.png` 833.2 KB — weapons deliverable
- `uploads/weapons_turnaround_fn_fal.png` 291.6 KB — weapons deliverable
- `uploads/weapons_turnaround_glock17.png` 285.3 KB — weapons deliverable
- `uploads/weapons_turnaround_mp5.png` 289.0 KB — weapons deliverable
- `uploads/widescreen_mission.png` 433.4 KB — AF-6 16:9 screenshot
- `uploads/widescreen_raid.png` 544.0 KB — AF-6 16:9 screenshot
- `uploads/world_overview.png` 512.2 KB
- `uploads/world_overview_oblique.png` 2.1 MB
- `uploads/wpn_fn_fal_left.png` 39.8 KB
- `uploads/wpn_fn_fal_q34.png` 113.6 KB
- `uploads/wpn_fn_fal_q34b.png` 83.1 KB
- `uploads/wpn_fn_fal_reid_rifle_aim.png` 158.5 KB
- `uploads/wpn_fn_fal_reid_rifle_aim_close.png` 187.5 KB
- `uploads/wpn_fn_fal_reid_rifle_ready.png` 159.4 KB
- `uploads/wpn_fn_fal_reid_rifle_ready_close.png` 198.2 KB
- `uploads/wpn_fn_fal_side.png` 40.7 KB
- `uploads/wpn_fn_fal_top.png` 14.8 KB
- `uploads/wpn_glock17_left.png` 29.8 KB
- `uploads/wpn_glock17_q34.png` 114.6 KB
- `uploads/wpn_glock17_q34b.png` 74.9 KB
- `uploads/wpn_glock17_reid_pistol_aim.png` 154.0 KB
- `uploads/wpn_glock17_reid_pistol_aim_close.png` 222.8 KB
- `uploads/wpn_glock17_side.png` 30.9 KB
- `uploads/wpn_glock17_top.png` 14.1 KB
- `uploads/wpn_lineup.png` 65.6 KB
- `uploads/wpn_mp5_left.png` 36.6 KB
- `uploads/wpn_mp5_q34.png` 114.0 KB
- `uploads/wpn_mp5_q34b.png` 77.4 KB
- `uploads/wpn_mp5_reid_rifle_aim.png` 156.9 KB
- `uploads/wpn_mp5_reid_rifle_aim_close.png` 215.8 KB
- `uploads/wpn_mp5_reid_rifle_ready.png` 157.3 KB
- `uploads/wpn_mp5_reid_rifle_ready_close.png` 230.9 KB
- `uploads/wpn_mp5_side.png` 36.8 KB
- `uploads/wpn_mp5_top.png` 15.6 KB

**uploads/perf13/** — 7 files, 7.7 KB

- `uploads/perf13/perf13_el_n.json` 964 B — 1A.3 PC perf JSON
- `uploads/perf13/perf13_ka.json` 963 B — 1A.3 PC perf JSON
- `uploads/perf13/perf13_resid.json` 962 B — 1A.3 PC perf JSON
- `uploads/perf13/perf13_store.json` 960 B — 1A.3 PC perf JSON
- `uploads/perf13/perf13_table.json` 1.5 KB — 1A.3 PC perf JSON
- `uploads/perf13/perf13_walk_el.json` 1.2 KB — 1A.3 PC perf JSON
- `uploads/perf13/perf13_walk_grid.json` 1.2 KB — 1A.3 PC perf JSON

_Inventory: 78 source files, 1491 project asset/doc/shot/backup files, 1839 files total (excl. .import/.uid caches)._

## 5. Known gaps
- **1B (Hong Shing + strongholds):**
  - The worst-case firefight (T5 HQ + T4 alarm, 17 guards) has p95 17.0 ms and a 391 ms hitch when guards spawn. Fix: stagger the spawns. Legacy GALLERY.bat does not open.
  - Character tris are 1567/2438/1567 against the sheet's 800–1300.
  - The looks are palette/texture variants: no cigarette, simple faces, and the plate carrier hides the enforcer's back dragon.
  - Strongholds are fronts/lots on the street, not enterable interiors. The raid interior is not reused yet.
  - Guard counts are below the design doc (T5 has 8, not 18–25), for performance.
  - There is no detection meter, only the lookout and alarm. No stealth takedowns.
  - The sign reads greyish at night.
  - The player-death flow in the open world was not reviewed.
  - Stronghold props register AI cover once and are never unloaded.
- **1A.3 leftovers:** p95 under load off-K&A, and 6 grid-walk nudges where route points sit in obstacles.
- **PC load:** a `cmd.exe` (PID 5860, started 2026-12-02 05:02, parent gone, no path shown) uses about 3.8 cores nonstop, and Brave uses about 1.8. The CPU sits at 100%, which makes FPS swing between 66 and 81 for the same spot. **The user should check what this process is.** It was not killed.
- **Curb walk:** 1 of 40 fails, at the SW-corner ring stoop near (-24.5, 5.9).
- **Map and art:**
  - District names are approximate.
  - No park inside the new bounds.
  - The Tioga station sits on the edge.
  - Frankford Ave looks narrow.
  - The faded-paint patches look odd.
  - Crosswalk paint is very noisy up close.
  - Storefront glass is still fairly flat and bright.
  - No pigeons or ambient life yet.
- **Dialogue:** DESIGN_DOC mentions `scripts/game/dialogue_lines.gd`, but that file does not exist yet. Dialogue is 1D work.
- **Not built yet:** stealth, strongholds, transformation, enemy class models, the Afflicted and civilians (1B–1D).

## 5b. State at 2026-12-04 15:20 (1B.2 + audio fix + 1D)
- Audio: scripts/game/settings.gd sets up buses Master/SFX/Music/Voice(+VoiceF) and saves volumes to user://settings.cfg.
  Opened from the PAUSE menu (ESC / P / pad START) or title SETTINGS. All players are routed to buses. Test hook: --audiotest.
- 1D residents + Afflicted ON by default (--noresidents = off). Code: population.gd (streaming, triggers, conversations), civ.gd (one person),
  voice.gd (user voice pack: data/voice_lines.json + assets/voice, built by tools/build_voice.py).
  Hooks: --voicetest (box only; flips a block's status without saving), --popshow[=res|afl], --popfocus=resident|afflicted[:STATE], --popdebug.
  Stats go to shots/pop_stats.json (with --perftest/--voicetest/--popdebug).
- Characters: cit_*/afl_*/hst_* are LOW=1 NSCALE=0.5 (~0.9-1.2k tris), and hst_*_lod.glb is NSCALE=0.3.
- PC FPS (clean CPU): K&A 98.7 / p95 12.9, dense K-050 fight 81.0 / p95 16.0. All 72 strongholds manned.

## 6. Standing user preferences
- **Look and performance:**
  - PS2-era low-poly look, but it must read as real Philadelphia/Kensington.
  - Street scale can be slightly under 1:1 but must look right.
  - No invisible walls and no walking through buildings.
  - Clear road / curb / sidewalk distinction.
  - Must run 60+ fps on Intel HD 630.
- **Content:**
  - Grime and Kensington character, done tastefully, with no needles or syringes.
  - The faction, drug and insignia are fictional, and enemies are identified by gear and behaviour, never ethnicity.
  - Heavy, authentic Philly accents. The user's voice pack (voice_pack_src, 459 clips) is wired in (1D).
  - Locked: gunplay, cover, squad AI, and only the FAL, MP5 and Glock.
- **Map:** keep it small (Clearfield / Tioga / G / Frankford) to lock in feel first, then expand.
- **How to work:**
  - The user is interrupted often, so work in small steps and log each one to AF7_PROGRESS.md.
  - Write the *_READY.txt last, and report honestly with real numbers and gaps.
  - Never start the next phase unasked.
  - Deploy to `E:\UnderTheEl_v2` with PowerShell directly. Take screenshots on the PC and mirror them to `uploads_ute_v2_assets`.

## 7. Next steps (in order)
1. **1A.3 follow-ups (optional):**
   - Re-measure p95 when the PC is idle.
   - Move grid-walk route points out of obstacles.
2. **1B part 2:** deploy and PC-check 1B; enterable stronghold interiors (reuse raid.gd); detection meter and takedowns; transformation (LIBERATED→RESTORED visuals).
   Original 1B items: **strongholds, stealth and transformation.**
   - Stronghold interiors per tier.
   - Vision cones, suspicion meters, recon tagging, distractions and non-lethal takedowns.
   - Liberation, then OCCUPIED→LIBERATED→RESTORED world changes, saved to the territory map.
3. **1C: enemy models.** The 7 cartel classes with distinct silhouettes, gear and barks (800–1300 tris, 256² textures).
4. **1D: the Afflicted, civilians and dialogue.**
   - The Afflicted state machine.
   - Resident NPCs.
   - `dialogue_lines.csv` (300+ lines with occupied/liberated/restored pools and the user's canon lines verbatim) plus a voice manifest. Use generic placeholder voices until the user sends AI voices.
5. **Map expansion:** grow beyond Clearfield/Tioga/G/Frankford with the same OSM pipeline.
6. **Follow-ups:**
   - Pigeons and ambient life.
   - A park.
   - Wider Frankford Ave.
   - Storefront glass variety.
   - District naming check.
