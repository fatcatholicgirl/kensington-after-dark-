# AF-7 Phase 1 plan — playable vertical slice (base: deployed AF-6 build)
Order chosen so every step leaves a runnable game (I get interrupted often).
1. Docs (DESIGN_DOC, this plan, AF7_PROGRESS).
2. World data: tools/build_world.py traces the map ref → data/world.json (boundary polygon, street centerlines, block
   polygons with id/tier/pops/stronghold, El line + stations, POIs) at real scale (250 m bar ≈ 72 px → ~3.47 m/px).
3. Open world mode (--mode=open): scripts/game/world.gd builds chunks (64 m cells) from world.json with the env kit
   (rowhouse/shop/warehouse glbs, El sections, lights) + visibility ranges + cheap impostor boxes far away; SW third dense.
   Player + squad spawn SW near Huntingdon station.
4. Blocks + save: scripts/game/blocks.gd (status occupied/liberated/restored, restore timer, discovered flags) ↔
   user://save/kad_save.json.
5. Territory map screen (M) in green HUD style.
6. Stealth: vision cones + suspicion meter over heads, alert levels, lookout radio → reinforcements, crouch quieter, takedown
   from behind (F when unaware + behind), thrown distraction (T bottle), binocular tag (B / hold aim+E) with marker.
7. New NPC models: tools/build_npcs.py (17-bone rig, 256 atlas, ~1k tris): dealer, lookout, gunman, enforcer (conical hat),
   heavy, lieutenant; 4 afflicted; 4 citizens. Afflicted state machine + citizens ambient; pooled by distance.
8. Strongholds: T1 corner grocery (4), T2 auto garage (7), T3/T4 = existing raid rowhouse (entered from world marker →
   loads raid; on completion block liberated).
9. Transformation dressing per block (banners/graffiti/trash/shutters ↔ clean/open/warm light/van), dialogue pools.
10. Dialogue system + ≥120 lines + subtitles + TTS check (piper/espeak) → placeholder VO or grunt barks.
11. Main menu + KENSINGTON.bat + desktop shortcut.
12. Bot playthrough (T1 stealth, T2 combat), save/load check, perf, screenshots, deploy, PHASE1_READY.txt last.

## RE-SCOPE (05:02): split into sequential phases, each delivered + reported separately
- **1A (this run)**: whole open-world map (boundary + street grid at real scale, El/Kensington Ave/stations, rowhouses,
  storefronts, alleys, vacant lots, park, warehouses, garage), walkable end to end with streaming/visibility ranges at 60 fps
  on HD 630; block data layer (IDs, tiers, status) + territory map (M) + save/load; main menu + KENSINGTON.bat + desktop
  shortcut; world_overview.png, 3-4 street shots, territory_map.png; deploy; PHASE1A_READY.txt.
- **1B**: strongholds + stealth (T1 grocery, T2 garage, raid as T3/T4, liberation trigger, transformation).
- **1C**: new enemy character models (faction sheet classes).
- **1D**: afflicted + civilians + dialogue system (generic TTS placeholders, drop-in VO manifest
  res://audio/vo/<voice_profile>/<line_id>.ogg|wav, dialogue_lines.csv export).


## STATUS (05:36) - Phase 1A DONE, stopped. 1B / 1C / 1D not started (see re-scope above).
