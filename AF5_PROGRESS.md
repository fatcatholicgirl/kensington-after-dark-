# AF-5 RAID progress (started 23:26)
23:27 start: base = c14 build. Surveying level/npc/bot/tools.
23:45 design plan: new mode `raid` (raid.gd builder using level helpers). Layout: street under El (z>0) -> House A (x -2.5..2.5, z 0..-14):
  ground: hallway (west, narrow) / front room (TV) / kitchen / back room (stairs up east, basement stairs west, back door z=-14);
  2nd floor y=3: east hall + bedroom front + bedroom rear; basement y=-2.8: main room + stash room (HVT, objective).
  Side routes: House B (x 2.5..7.5) open front door -> hole in party wall into kitchen; side alley x 7.5..9.5 -> back alley -> back door.
  Simple nav graph for NPC routing indoors; zones for visibility; bulbs culled by distance.
23:50 indoor assets: tools/build_env_indoor.py -> assets/env/indoor/ 18 GLBs (1042 tris total) on ONE 512 atlas (indoor_atlas.png:
  sheet crops for doors/boarded window/shelf/crate + painted mattress/couch/TV/fridge/cabinet/stash/trash), 9 tile textures
  (3 peeling+stained wallpapers, wood planks, lino, stained ceiling, carpet, plaster, basement concrete from sheet_env_underground).
23:55 code: scripts/game/raid.gd (builder + director: rooms/portals nav, doors open/kick/breach, flashbang stun, slow-mo,
  squad stack + breadcrumbs, room visibility + bulb culling (<=4 omni), indoor blend (fog 0.85->0.12, warmer ambient,
  camera dist x0.7), timer/end screen, BOT_ROUTE). Hooks: level.gd (mode raid), npc.gd (post/stun/nav _go, raid goals),
  player.gd (indoor cam, melee kicks doors), game_hud.gd (prompt, flash, raid stats), main.gd ("use"=G, F9 mission
  select), audio.gd (+door_kick/breach_boom/flashbang/door_creak from tools/make_sfx_raid.py), bot.gd demo "raid".
  RAID.bat added. Backups: backups/*_before_af5.gd. Packed /workspace/ute_game_c15a.zip (first test build).
00:40 bot iterations c15a..f on PC: no script errors. Fixed: shelf blocking kitchen door, TV crate blocking front->kitchen
  doorway, NPC-opened doors swinging into the 2F hall (doors now swing one fixed way), Miller stuck at stack point on the
  neighbour stoop (stack moved right of the door + progress-based squad catch-up), bot unstick (skip waypoint after 4 s
  no progress). c15f: FULL BOT RUN COMPLETES in ~111 s (breach -> hall/front/kitchen/back -> stairs -> bed2/bed1 ->
  basement -> stash; HVT KIA, stash secured; 17/18 down, alley lookout left), squad followed to the basement.

## 01:10 — c15l perf (character/gun prewarm)
- Deployed c15l; perftest seed 1 novsync: avg 62.8 fps, p99 27.6 ms, GPU 7.4 ms, render CPU 6.2 ms, physics 4.6 ms, 252 draw calls.
- by_area: street 51 fps (includes startup), ground 56, upstairs 80, basement 66.
- Spikes >50 ms remain: hall at ~9.2 s (175/75/151 ms) and kitchen at ~22–23 s (55/160 ms) — first-time GL shader variants at the first firefight indoors; prewarm did not remove them. Accepted as a known gap.
- Bot run completes: raid_done=true, 71.9 s mission time, 17 kills, no script errors.

## 00:18 — smoke tests + capture attempt
- c15l already deployed (raid.gd mtime 12:11 AM ET). RAID.bat and PLAY.bat present and point at E:\UnderTheEl_v2 with opengl3.
- Smoke (console exe, no script errors; only Godot GLES3 shutdown leaks: PagedAllocator / unfreed SceneShaderGLES3 / texture leak — engine exit, not our scripts):
  - mission --demo=mission --perftest=20 --novsync: fps_avg 62.8
  - range --demo=aim_fire --maxtime=8
  - raid --maxtime=8
  - range --feeltest wrote shots\feel_test.json at 12:12 AM ET
- First raid_full write-movie was aborted mid-run: 484 frames (~16 s) at 1280x960 Theora, file not finalized (duration N/A). Starting a fresh capture with --seed=1.


## 00:28 — clips + overview (c15l, no new features)
- Smoke (earlier this hour) already cleared PLAY/RAID/RANGE/feeltest: no script errors. c15l remains the deployed build. RAID.bat / PLAY.bat unchanged and working.
- Full movie: Godot --write-movie, 2780 frames, 92.67 s @ 30 fps (1280x960 window; game is 640x480 SubViewport upscaled). Recorded in 5:42. First aborted capture (16 s, unfinalized) discarded.
- Encoded raid_full.mp4 640x480 h264, 92.67 s, 11.6 MB (under 15 MB). Cuts: raid_breach.mp4 4.0–16.5 s (stack + G charge/bang + hall), raid_stairs.mp4 40.0–53.0 s (climb + 2F). Frames checked via 1 fps contact + filmstrips: not grey, not broken. End card "RAID COMPLETE" at ~88–92 s. Bot run completes.
- Filmstrips: filmstrip_raid_{full,breach,stairs}.png (8-wide). Overview: raid_overview.png (3-floor plan from ROOMS/guards).
- Gap: Godot movie-maker audio is silent (ogv and mp4 both mean_volume -91 dB). Visuals are the deliverable.
- Files staged in /workspace/uploads/ute_v2_assets/ and mirrored to E:\UnderTheEl_v2\uploads_ute_v2_assets. RAID_READY.txt next (last).


## 00:31 — RAID_READY.txt written last
- Mirrored clips already in E:\UnderTheEl_v2\uploads_ute_v2_assets\.
- RAID_READY.txt written to /workspace/uploads/ute_v2_assets/ and /workspace/ute_v2/, then copied last to E:\UnderTheEl_v2\RAID_READY.txt and E:\UnderTheEl_v2\uploads_ute_v2_assets\RAID_READY.txt (12:26 AM ET).
- AF-5 closeout complete on c15l. No new features this pass.


# c16 (user feedback 02:53 AM): sightlines, brightness, front door, more cover
## 02:55 — start. Backed up c15l scripts to backups_c15l/. Plan: (1) cover system audit, (2) layout rework in raid.gd, (3) lights, (4) front door, (5) cover registration + AI, (6) bot route, (7) test/perf, (8) deliverables.
## 02:58 — added scope (parent): whole-game AI upgrade (teammate + enemy AI, shared npc.gd/squad), validate street mission + raid with bot WITHOUT god mode (survival, damage taken, player/squad kill split), keep 60+ fps (cache LOS, stagger AI updates). Report AI changes.
- Layout decisions (c16): House A widened to x -2.5..3.5 (left neighbour rh_row3 ends at x=-2.6 so only widen right); House B x 3.5..7.5; alleys unchanged. Hall 1.8 m wide straight z 0..-11 (hall->kitchen open), arches in hall|front wall, half-wall pass-through front room|kitchen at z=-6, wider doors (scaled glb, 1.2 m), basement = one big room w/ pillars + stash alcove w/ wide door, 2F hall 2 m with railing around stairwell + sill pass-through into bed2.
- Order of work: (A) read npc.gd / bot.gd, AI upgrade; (B) raid layout+lights+door+cover; (C) non-god bot validation; (D) captures/deliverables.
## 03:10 — AI v2 design (npc.gd / level.gd / bot.gd; shared by street mission + raid)
Enemy: attack tokens (<=3 shooters at once, 2 when player hp<55, level.attack_ok), cover entries w/ hide spot + peek spot (level.cover_list; hide crouched, peek = stand/step out, blind-fire from hide), retreat when hp<34% (to cover far from threat / ally), push when player reloads (one pusher at a time), flank via side routes (raid flank_goal), reaction delay on re-acquire, accuracy falloff w/ distance + shooter/target motion, goals use last_seen when no LOS (no wall-hack), staggered think + budgeted cover searches.
Squad: stack L/R entry plan, own sectors, cover use, keep out of doorways + player's line of fire, face unwatched directions, stuck recovery, tuned dmg so they get kills but don't solo.
Validation: --nogod flag; telemetry level.dmg_taken / hp_min / kills split -> shots/ai_stats_<mode>.json.
## 03:40 — AI v2 code written (npc.gd _combat_ai/_cover_step/_squad, level tokens + cover_list, --nogod/--aistats). Next: pack as c16a-ai, deploy, run mission --nogod bot to catch script errors (layout still c15l).
## 04:10 — c16 layout spec frozen (see code). House A x-2.5..3.5; hall x-2.5..-0.7 (1.8 m) with 2 arches into front room; half-wall pass-through z=-6; kitchen opens hall->kitchen; 1.2 m doors (kitchen/bed2 start open); stairs up x2.7 (bottom z-15, top z-11.3), down x-1.85 (top z-14.7, bottom z-10.5); basement open hall w/ 6 pillars + stash room (z0..-5.5, door x0..1.2 + arch); 2F hall x1.5..3.5, rail round stairwell, sill windows into bed1/bed2. New assets: dresser, wardrobe, washer, dryer, boxes, bedframe, flipped table, lamp, screen door, door frame, rubble. AI v2 compiled OK in mission --nogod bot run (10 player kills, 0 squad kills, dmg taken 34 -> AI too soft/squad too passive; tune after raid rebuild).
- 03:11 c16 layout: wrote splice drafts /tmp/layout_{rooms,door,house}.gd (rooms/portals, door(w,start_open), _build_house/_houseb/_alleys w/ cover helpers). Next: reconcile with raid.gd helper signatures, splice.
- 03:13 c16: spliced ROOMS/PORTALS/door()/_build_house/_houseb/_alleys into raid.gd (backup backups_c15l/raid_pre_layout.gd). Next: street cover+brightness, guards, squad_task/flank, route, visibility, prewarm.
- 03:14 c16: raid.gd layout complete (guards, squad_task sectors, flank_goal, route, brightness, lights, street cover). Next: pack c16b, compile + raid run on PC, fix.
- 03:23 c16: raid run1: no script errors, enemy AI engages (enemy_hit 8, dmg 14 in 150s); bot got stuck inside flipped table (trimesh) -> pc() now box collision. rerun.
- 03:26 c16 raid nogod run3: finished 127s, survived, dmg 115, hp_min 52, kills player 15 squad 0 (squad_hit 8) -> squad dmg x1.0, burst x0.6; stairs bottom moved to z-14.6 (entry strip), appliances moved.
- 03:29 c16: stoop landing lowered to 0.14 (squad Choi stuck outside on a 0.2 lip).
- 03:31 c16: raid nogod r5: bot died on basement stairs (hp_min -1, 88s), kills squad 0. Added bot human reaction delay (0.3-0.55s) + hurt retreat (raid/hunt).
- 03:39 c16: raid nogod r7 OK (75s, hp_min 42, dmg163, player17 squad0); mission nogod m2 OK (hp_min 68, dmg126, player 9 squad 0, squad 53 hits spread as assists). squad dmg x2.2, split-fire targeting, entry shock token cap.
- 03:44 c16: raid r8 (71s, hp_min 60, player16 squad1); mission m3 with x2.2: squad 10 / player 0 (too strong) -> squad dmg raid x3.0, mission x1.5. Added --covdump (shots/cover_dump.json) for the overview.
- 03:49 c16 r9 raid nogod: survived 82s hp_min 24 dmg137 player16 squad1 (6%); cover objects=77 spots=284. m4 mission: player12 squad0 dmg12. ONE adjust: squad raid dmg x4 + acc x1.8; mission dmg x1.9. then stop tuning.
- 03:50 c16: raid_v2_overview.png generated from covdump (77 objs/284 spots).
- 03:55 c16 final validation (after the single adjust): raid r10 survived 82s hp_min 50 dmg121 player17 squad0; mission m5 survived hp_min 80 dmg48 player6 squad7 (all hostiles dead). Tuning stopped.
- 04:06 c16: found front door texture (sheet crop) read as a dark cabinet from the street (same in c15l) -> new painted red 6-panel in_door_front.glb (brass knob/deadbolt/number plate); rebuilt indoor GLBs/atlas (1662 tris). Movie recorded earlier with old texture; re-record after verifying.
- 04:08 c16: ROOT CAUSE of muddled door/window/prop textures since c15: indoor GLB UVs baked with Mesh.tex_size 256 (atlas is 512) -> all indoor prop UVs 2x. Fixed in build_env_indoor.py (tex_size 512 at construction), GLBs rebuilt.
- 04:10 c16: GLB-door still showed atlas mosaic from street; front door leaf + frame now built procedurally (plain red panel door, brass hardware) in raid.gd.
- 04:34 c16e FINAL: door leaf+frame procedural merged meshes (red 6-panel door, brass); deployed; RAID.bat/PLAY.bat smoke OK (0 script errors). Perf c16e (nogod, novsync, perftest=70, PC loaded by foreign cmd.exe 5860 ~49% CPU): raid 66.4 fps avg p99 23.7 ms; mission 69.3 fps p99 22.8 ms. Non-god raid: survived, hp_min 43, dmg 155, player 15 / squad 3. Videos skipped further per user.
