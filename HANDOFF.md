# Kensington: After Dark · OP4 development handoff

**Start with [main](https://github.com/fatcatholicgirl/kensington-after-dark-/tree/main).** The Windows playtest is tagged [`windows-op4`](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/tag/windows-op4) at game commit [`9f8c4d7`](https://github.com/fatcatholicgirl/kensington-after-dark-/commit/9f8c4d7b0d4d8205d9b6e08568f954f3ae30e5f8). The next commit, `9bbd9b0`, added the download README. Use the tag to reproduce OP4 and check newer commits before continuing development. Earlier `CONTEXT*` and phase notes describe older builds.

## First five minutes in a fresh workspace

If the project is already checked out, start in the folder containing `project.godot`. Otherwise run these commands. The trailing hyphen in the repository name is intentional.

```bash
git clone --single-branch --branch main https://github.com/fatcatholicgirl/kensington-after-dark-.git kensington
cd kensington
```

Use **Godot 4.7.2 stable**, standard GDScript build, GL Compatibility. **The default scene opens the asset gallery.** Launch `game.tscn` explicitly. Some older Windows launchers contain machine-specific drive paths.

```bash
git status --short --branch
git log -3 --oneline
df -h .
godot --version
godot --headless --path . --import
godot --path . res://game.tscn -- --mode=menu
```

For a windowed playtest with a separate save, run one of these from a graphical desktop.

```bash
# Start on the street to test the approach, lookouts and patrols.
godot --path . res://game.tscn -- --mode=open --windowed --savedir=handoff_street

# Jump directly to the K-004 breach to test the interior and retake.
godot --path . res://game.tscn -- --mode=open --windowed --savedir=handoff_raid --raidgo=K-004:KICK
```

Use normal damage for playtesting. Wine is only needed to run the Windows executable on Linux. Keep old downloads on [GitHub Releases](https://github.com/fatcatholicgirl/kensington-after-dark-/releases). Multiple extracted builds, Wine installations and raw video captures filled the previous workspace.

## What the game should feel like

Kensington is an open-world squad shooter set around Philadelphia’s elevated railway. The raid starts on the block. Scout the house, get past lookouts, choose an entrance, clear rooms, secure the objective, defend against a retake and get back outside. **Difficulty should come from enemy decisions, positioning and timing. Keep time to kill unchanged when tuning the pace.**

| Situation | OP4 behavior to preserve |
| --- | --- |
| Street approach | Patrol pairs can call for help. Lookouts can warn the house. Try a quiet route and a loud approach to the same address. |
| Breaching | **T** selects available entrances. Crouch with **C** or **Ctrl** and press **G** to crack a door, then **G** again to ease it open. **F** kicks. Standing **G** at the entry sets a 2.25-second flash charge. An enemy forcing an interior door gives a 1.1-second warning. Stunning the guard interrupts the push. |
| Movement and equipment | Base indoor speeds are 2.25 walking, 3.65 sprinting and 1.5 crouched. Outdoor movement stays separate. Player magazines hold 35 FAL, 50 suppressed MP5 and 27 suppressed Glock 17 rounds. **H** throws one of five frags. Crouching shortens the toss. Frags can destroy exposed interior doors. |
| Retake | Eight seconds to prepare, then normally three waves of four. Pairs stagger their entry. The next wave waits 8–13 seconds after the previous wave finishes spawning, depending on survivors. Expect rear doors, fire escapes where available, flashbangs and fire through broken street windows. Close intact doors with **G**. Use **G** near the secured objective for roof access when prompted. |
| Boss raid | Players Club is **K-013-D**, the pink crown at 835 E Allegheny. Clear three floors, reach the office, take the ledger and escape. Test the stairs in both directions and retry after a partial clear. |

Also preserve the pause-menu graphics settings, minimap rotation, soft cover transitions, NPC traffic and walkable El cars between Tioga and Allegheny. For performance comparisons, use **F3** and repeat the same route at the same graphics settings.

## Regression checks

Run these individually from the project root after import. The test scripts check their specific `--savedir` names. Expect a zero exit on the development branch. The archived OP4 build predates the roof fixes below.

```bash
godot --headless --fixed-fps 60 -s tools/check_enemy_ai.gd -- --mode=open --savedir=ai_checks
godot --headless --fixed-fps 60 -s tools/check_tactical_raids.gd -- --mode=open --savedir=tactical_checks
godot --headless --fixed-fps 60 -s tools/check_street_patrols.gd -- --mode=open --savedir=street_checks
godot --headless --fixed-fps 60 -s tools/check_sniper_cue.gd -- --mode=open --savedir=sniper_checks
godot --headless --fixed-fps 60 -s tools/check_retake.gd -- --mode=open --savedir=retake_checks
godot --headless --fixed-fps 60 -s tools/check_infiltration.gd -- --mode=open --savedir=recon_checks --full
godot --headless --fixed-fps 60 -s tools/check_raid_entries.gd -- --mode=open --god --savedir=entry_checks --full
godot --headless --fixed-fps 60 -s tools/check_raid_combat.gd -- --mode=open --god --savedir=combat_checks --live --full
```

**Last verified results** — 51 AI checks, 39 tactical checks, street patrols and frags, 347 infiltration checks, 209 alternate entrances, two retakes, Players Club and street window fire passed. The club walk test now budgets time for the slower walking speed. Two-player checks covered host and client window opening and clear shot paths. Both players need the same build. OP4 uses `kad-coop-19`.

**Roof fixes since OP4** — K-017, K-041 and K-072 had no row house within 25 m. These lots now use a nearby building on the same block from `data/philadelphia.world` for the ladder and both snipers. At K-071, a taller building blocked the second sniper from the playable street. That guard now stands left of the ladder on the same roof. Existing guard indices are unchanged.

At K-007, K-023, K-030 and K-049, intervening buildings blocked the old test positions. The guards were reachable from farther along the street. The combat test now checks ladder travel in both directions and samples a wider arc at 6–24 m. Each kill requires walkable ground inside the map, camera clearance, a clear shot to the guard’s body and normal weapon damage. Recheck all 72 roofs and 156 interiors after changing the city layout.

**Pacing reference** — One automated, normal-damage K-004 comparison logged 37.1 seconds before and 51.9 seconds after the pacing pass. The interval between the first and twelfth attacker spawns grew from 15.5 to 25.5 seconds. Treat these as observations from one comparison. The `--live` combat test advances timers directly, so use actual gameplay for timing comparisons.

## Code map

All script names below are relative to `scripts/game/`.

| Area | Start here |
| --- | --- |
| Launch, saves, world, missions | `main.gd`, `level.gd`, `world.gd`, `missions.gd`, `raids.gd` |
| Lookouts, patrols, combat AI | `infiltration.gd`, `patrols.gd`, `npc.gd`, `strongholds.gd` |
| Entries, objectives, boss | `raid.gd`, `raid_job.gd`, `players_club.gd`, `club_layout.gd` |
| Waves, flashbangs, window suppression | `retake.gd`, `retake_flash.gd`, `raid_window.gd` |
| Movement, shots, damage | `player.gd`, `actor.gd`, `weapon.gd`, `weapons_db.gd`, `frag.gd` |
| Co-op and presentation | `net.gd`, `net_ghost.gd`, `net_puppet.gd`, `game_hud.gd`, `graphics_settings.gd` |
| Neighborhood and El | `city.gd`, `shopfronts.gd`, `traffic.gd`, `transit.gd`, `rail_passenger.gd` |

The project’s `data/` folder contains `strongholds.json`, `raids.json`, `raid_layouts.json`, `mission_layouts.json`, `block_missions.json`, `world_layout.json` and `corridor.json`. Check the relevant layout and the runtime geometry together when investigating collision or line of sight.

## Windows packaging and distribution

- [Full OP4 ZIP](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/download/windows-op4/Kensington_After_Dark_Windows_x64.zip) · [OP4 patch](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/download/windows-op4/Kensington_OP4_Update.zip) · [Release notes and SHA-256 checksums](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/tag/windows-op4)
- Extract the full ZIP and launch `KensingtonAfterDark.exe`. Keep the external PCK, assets and data beside it. The title screen should show **BUILD 9f8c4d7-OP4**. The patch replaces the PCK for fe729c8, AI1, TR1 and OP1–OP3. Use the full game for a9aca08.
- The OP4 build used a **separate staging project**. Its export preset and Wine harness were local to the old workspace. To recreate it, stage `game.tscn`, `scripts/` and `project.godot`. In that copy, set the main scene to `res://game.tscn` and project name to `Kensington After Dark Streets Playtest` for save compatibility. Set the build label in the staged `game_hud.gd`.
- Use the Godot 4.7.2 Windows Desktop x86-64 preset with custom feature `playtest`, all resources, `scripts/gallery.gd` excluded, and a separate PCK. For a compatible script-only update, run `godot --headless --export-pack "Windows Desktop" ../KensingtonAfterDark.pck` from the imported staging project. Test that PCK in a fresh copy of the full release. Ship changed external assets or data with the build when needed.
- Before releasing, test a clean extraction, restart with saved graphics settings, check minimap turns, play a raid and verify co-op. Compare the patch PCK with the full ZIP’s PCK. Verify the public download against its checksum. Keep the full Windows filename `Kensington_After_Dark_Windows_x64.zip` so the README’s latest-download link stays valid.
