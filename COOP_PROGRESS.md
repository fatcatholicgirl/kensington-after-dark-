# CO-OP PHASE 1 (t96u) — progress log
## 2026-12-05 23:50 ET start
- PC E:\UnderTheEl_v2 scripts hashes == box /workspace/ute_v2 (ALLMATCH). No godot/KAD process running on PC.
- PC save kad_save_v3.json md5 ffcf84c21a9c15aea1c2dabb28cf6a08 (12/4 4:14 PM).
## 00:15 ET — code done, box tests
- New: scripts/game/net.gd (session, RPCs, UPnP thread, lobby text, CoopBot), net_puppet.gd (partner), net_ghost.gd (client-side replicated NPC/resident).
- Edited: main.gd (Net node, CO-OP menu item + submenu, --host/--join/--atsh/--shotkeep hooks, coop_client_start/coop_back_to_menu, raid guard, no tree pause in co-op, client never saves),
  level.gd (net, players_list, co-op down -> respawn), npc.gd (nearest player target, puppet damage, shot events), player.gd (shot event, client melee on ghosts),
  world.gd (net_client mode, foci), strongholds.gd (_dist over foci, _client_tick visuals, remote_manned HUD), game_hud.gd (menu 5 items, co-op submenu, lobby panel).
- Box backup of pre-change: backups_coop/pre_coop_scripts_data.tgz ; box save backup backups_coop/box_save_before.json
- Bugs found+fixed: client spawned inside host (both fell through map) -> spawn at host-chosen spot + puppet collision off; entity stream lost during client rebuild -> c_ready handshake; snapshot > MTU -> split 24 records/packet.
- Run C (K-034 T4 fight, host god+hold bot, client bot): client 42 hits accepted / 8 rejected (dead target / down shooter / LOS), 4 kills, hurt 17x, down+respawn 1x; client left at 75 s -> host kept playing to 108 s. 0 SCRIPT ERROR both.
- Run D: host quits at 30 s -> client "THE HOST LEFT THE GAME" back to menu. 0 errors.
- NEXT: SP regression A/B (walk, mission aistats, raid flow, menu) -> PC deploy + FPS.
## 00:20 ET — SP regression A/B (box, new vs pre-change), 0 SCRIPT ERROR
- Walk identical (262 m, 10 wp, 18 chunks); raid K-004 identical (guards=8, cleared, dead=8); mission aistats both finished 10/3 kills, 0 left; menu shows 5 items.
## 00:28–00:45 ET — PC deploy + FPS (HD 630, opengl3, --novsync, --bindlocal --noupnp, K-034 fight)
- PC deploy: all 10 files md5 == box (net.gd 4e38eaf0…). Backups: E:\UnderTheEl_v2\backups\pre_coop_p1_20261206\
- Host + windowed client (2 windows, same GPU): host 73.9 fps avg (p95 17.1 ms), client ~77 fps; client 31 hits ok, 6 kills, down+respawn 2x, ping 20 ms; host quit -> client "THE HOST LEFT THE GAME". 0 SCRIPT ERROR.
- Host + headless client: host 93.0 fps (p95 13.4 ms). Host-only same spot: 92.8 fps (p95 13.6 ms) -> hosting costs ~0 fps.
- NOTE: test host runs wrote the user's save (kad_save_v3 became a93510a3…; copy kept as backups\pre_coop_p1_20261206\save_after_test_a93510a3.json). Restored from backup after every run -> ffcf84c21a9c15aea1c2dabb28cf6a08 verified. No godot process left running.
- Box save restored from backups_coop/box_save_before.json.
- PHASE 1 DONE — waiting for user OK before phase 2.

# CO-OP PHASE 2 (t97u/t98u) — started 2026-12-06 02:25 ET
- Box backup: backups_coop/pre_coop_p2_scripts_data.tgz ; box save backups_coop/box_save_before_p2.json
- Plan: A save safety (test runs -> user://testsave/), B streaming around both players (no leash), C revives, D client pickups,
  E client markers/minimap/partner, F co-op raids (host-auth, client raid mode, ghosts, door/breach/phase sync), G export.
## 02:55 ET — phase 2 code pass 1 + first box test
- Save safety: world.gd SAVE is now a static var; main._save_redirect(): any launch arg other than --mode/--windowed/--fullscreen
  (or --savedir=NAME) -> user://testsave[_NAME]/kad_save_v3.json (prints SAVEPATH). Plain launches (bats, playtest exe) unchanged.
- Streaming: world._stream loads/drops chunks by min distance over host + partner (stream_foci); population spawns/culls around
  both; residents/Afflicted react to the NEAREST living player (Afflicted bite the partner -> h_hurt); host marks blocks the
  partner walks past as discovered. Leash off by default (--leash=M for tests).
- Revives (net.gd): down -> BLEED_S 30 s, partner holds [G] 2.5 s within 2.2 m -> up at 50 hp; bleed-out -> respawn beside
  partner; both down -> both up after 5 s at the host spawn (raid: the stack). Bot revives (revive_hold).
- Client pickups: host ids + h_pk/h_pkgone, client claim c_pk -> host checks partner within 3.5 m -> h_pkok -> ammo.
- Client HUD: enemy markers + minimap dots from ghosts (ghost LOS check 4 Hz), partner cyan dot on both minimaps + squad panel.
- Box R1 (K-034 fight, host god hold bot, client bot, --bleed=20): client down 2x -> host bot revived 2x (NETREVIVE_GIVE/NETREVIVED),
  pickup claim ok id=4, 34 hits ok, 4 kills, host quit -> client menu. 0 SCRIPT ERROR. SAVEPATH = testsave on both.
## 03:20 ET — co-op raids working on box
- Flow: either player at a red door [G]/[F] -> host gate (both alive + within 40 m of the door, else message on both screens)
  -> host h_raid_go(cfg) -> both fade into the same house (client: raid.gd netc mode, no AI, ghosts) -> both in the stack
  (client CLIENT_STACK beside Choi/Miller) -> either fires G breach (charge+bang+slow-mo) / F kick (client input -> host
  c_raid_in -> raid.use/kick_door; host broadcasts h_raidfx BOOM/KICK + h_raidst 5 Hz phase/doors/objective/left).
  Leaving: both on the street (z>5) or house cleared -> host exit_raid -> h_raid_out -> client rebuilds open world beside host.
- R2 K-004 T1: host raid bot breached + cleared (8/8, RAIDOUT cleared), client 32 hits ok / 6 kills / 3 pickups, both back out. 0 errors.
- R3 K-068 T5 (18 guards, 4 floors): CLIENT bot kicked the front door (NETRAID_INPUT KICK) -> GO GO GO on both; fought to 2nd floor
  (26 hits ok, 3 kills); bot didn't finish the HQ in 380 s (same as SP bot). 0 errors.
## 03:15 ET — resumed after interrupt; state: PC NOT deployed yet (still phase-1 files), PC backup made at
   E:\UnderTheEl_v2\backups\pre_coop_p2_20261206 (scripts/game, hud_green.gd, data, save). User save ffcf84c2... OK. No game procs.
- R4 all 10 houses in one co-op session (--raidseq, --raidexit=22, client kicks each door): K-004,K-014,K-020,K-022,K-033,K-039,
  K-043,K-045,K-063,K-068 -> RAIDIN/RAIDOUT on host AND client every time, 10 client breach inputs accepted, client 100 hits/20 kills.
  Shared progress: host & client NETSCENE identical at end: raids_cleared=10 liberated=1 (K-004 via --libtest stash + raid) seen=20 sh_done=1. 0 errors.
- SP regression box (new code): walk identical (262 m, 10 wp, 18 chunks); raid K-004 identical (guards=8, cleared, dead=8).
  Mission A/B (pre-p2 vs p2) both unfinished at 300 s under box load avg 8 (not comparable) -> redo on PC.
## 03:35 ET — far apart + raid gate (box R5)
- Host at K-034 fight, client teleported to K-020 (~495 m away): host streams both areas (chunks 20 vs ~10 solo, 18 residents),
  client fought the K-020 crew alone (54 hits ok, 9 kills, ghosts 11-38), host raid attempt at K-043 refused:
  "YOUNGBOL: GET WITHIN 40 M OF THE RED DOOR (495 M OUT)". 0 errors. (First tries fell through: the test spot was inside a house
  footprint - test hook fixed to stream before landing + street spot.)
- Fixed: stale phase-1 co-op objective text; partner minimap marker pinned at 40 m.

## 03:25 ET — screenshots done (box R6/R7/R8)
- Added test hook --coopbot_down=T (client bot takes lethal hit once). R8: client down 4x, host hold-bot revived 3x, 0 errors.
- Shots in /workspace/uploads/ute_v2_assets/: coop_breach_stack.png (r6c_0), coop_raid_interior.png (r3c_5 K-068), coop_revive.png (r8c_3), coop_client_minimap.png (r7c_0).
- Deploy zip rebuilt: kad_work/coop2/coop_p2.zip + coop_p2.md5. NEXT: PC deploy.

## 03:26 ET — DEPLOYED p2 scripts to PC (13 files, md5 verified 0 mismatches). Dev save ffcf84c2 OK (Under The El v2 - Asset Library). NEXT: PC FPS tests.

## 03:39 ET — PC FPS far apart (~495 m, K-034 vs (103,-340)): host + headless client 89.3 avg p99 15.8ms (host streams 18 chunks; host-only baseline 98.8; SP same spot 82.1/phase1 92.8 -> noise); two windowed copies on ONE HD 630: host 65.2 / client 85.5. SP open K-068 raid 120.9 (= co-op host-only 120.9). SP mission mode 127.6. Leash stays OFF. 0 SCRIPT ERROR; all SAVEPATH testsave; dev save ffcf84c2 OK. NEXT: export rebuild.

## 03:40 ET — export built on box: export_p2/out (exe md5 590b7729 same template, pck ef168500 505 KB incl net*.gd), core zip kad_export_core_p2.zip 39.6 MB copied to C:\Users\bambi\kadparts. NEXT: assemble on PC (rename zip -> _prev, folder, assets), soak.

## 03:51 ET — EXPORT DONE + SOAK PASSED (see kad_work/export_p2/EXPORT_NOTES.md). zip 81,116,647 B; _prev kept. Dev save ffcf84c2 OK, box save 52811b9e OK, no test processes left. Added hook --coopbot_down. PHASE 2 COMPLETE — report sent.
