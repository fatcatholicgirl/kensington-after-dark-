# KENSINGTON: AFTER DARK - Phase 1A (open world) notes

Launch: desktop "Kensington After Dark" (-> E:\UnderTheEl_v2\KENSINGTON.bat, fullscreen, title menu).
PLAY.bat (street mission) and RAID.bat (row-house raid) are unchanged and still work; F9 still swaps them.

## Controls (open world)
- WASD move, Shift sprint, mouse aim / LMB fire / RMB ADS, Ctrl crouch, Space jump, R reload, V melee (same as before)
- M territory map (Esc or M closes; the game keeps running behind it)
- F5 quick save (also autosaves every 30 s and on quit)
- Esc frees the mouse, Esc again saves and quits; F10 saves and quits
- Menu: W/S or arrows + Enter, mouse, or pad A. NEW GAME wipes the save, CONTINUE loads it.

## World
- 187 blocks traced from reference/map_kensington_blocks.jpg at 2.45 m/px (about 2.15 x 1.92 km). The El runs 1.79 km
  up Kensington Ave with 6 stations: Huntingdon, Somerset, Cambria, Allegheny, Westmoreland, Tioga.
- Block kinds: rowhouse 122, commercial 30 (along the El), industrial 24, vacant 9, park (K-013), garage (K-012).
- Every block has an id (K-001..), tier 1-5 (rising to the NE and north), district (Lower Kensington /
  Frankford Corridor / Tioga-D St), kind and status ("occupied" for now; liberation comes in 1B).
- Data: data/world.json (blocks, El, stations, POIs, edge, walk route) and data/world_layout.json (96 m chunks of
  instances + collision boxes). Both are rebuilt by tools/build_world.py + tools/build_layout.py.

## Tech
- scripts/game/world.gd (--mode=open): one MultiMesh per model per chunk. Chunks within 165 m are loaded, at most
  one built per frame, and they are dropped past 215 m. One merged impostor skyline, a facade ring past the edge,
  8 pooled lamp spotlights and invisible edge walls.
- scripts/game/blocks.gd: block layer, scouting, POIs, counts and save.
- Test args: --walk=el|grid, --at=x,z,yawdeg, --aerial=x,z,h,yaw,pitch, --bigshot, --showmap, --mapat=s, --continue.

## Known gaps (honest)
- No enemies, civilians or dialogue in the open world yet (1B/1C/1D). POIs are "?" markers with nothing at them, and
  strongholds read 0.
- Station stairs are concrete headhouse boxes with signs. The platforms can't be reached and there are no trains.
- The garage is a procedural 3-deck shell. Only the ground floor is walkable (no ramp).
- Block interiors are a dark impostor prism. Buildings can't be entered (only the raid house).
- The traced map has some odd blocks where map labels sat (merged or notched shapes), and alleys are only as wide as
  the trace.
- The squad can bump the player for a moment at spawn. The walk bot needed 1-4 nudges at El columns (fixed in the route).
- Perf was measured with the foreign cmd.exe (PID 5860) loading the CPU at about 49%.
