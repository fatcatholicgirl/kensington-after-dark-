# Kensington: After Dark — Session Context (Dec 12–13, 2026)

_Handover note for the next agent. Read this with `HANDOFF_CONTEXT.md` (the older Dec 12 handoff) and `BUGS_AND_IDEAS.md` (bug list + 22 gameplay ideas). Everything below was done on the owner's PC (`E:\UnderTheEl_v2`) with the Godot 4.7.2 Windows editor binary; no box access was used this session._

Everything described as "done" was tested headlessly or in-window with the game's own CLI hooks, using **test saves only**. The live dev save was checked before and after every deploy and did not change.

---

## 0. TL;DR

Five things shipped, all live in `E:\UnderTheEl_v2` and in the friend build zip:

1. **Building fronts no longer change when you enter a raid/mission house.** (Real stoop, awning and door stay; mission signs visible; inside floor at the stoop height.)
2. **Walking in no longer needs a jump** on houses with stoops (that was a bug in my first pass, found and fixed the same day).
3. **Every enterable building is bigger** — 10 raid houses (8.6–10 m → 10.3–11.5 m wide, ~15 % deeper) and all 130 mission interiors (mostly 4.4–5.6 m → mostly 8.8–11 m wide, ~15 % deeper), with about **twice as many cover pieces** per room.
4. **Lean/peek**, **stealth meter with gradual detection**, **lower TTK both ways**, and **harder enemy AI**.
5. **Friend playtest zip** that the owner can send (folder + Godot.exe, includes README and BUGS_AND_IDEAS.md).

---

## 1. Facade fix (t160u) — "entering a house changed its outside"

### Causes found
1. `raid.gd _build_front_entry()` (stand-alone path) built its **own** landing slab, screen door and a bright porch OmniLight on the real stoop. On the block that replaced the street look.
2. `raid.gd` put the mission's shop sign/awning group (`mis_deco`) at local z = 0.02, **behind** the redrawn facade (world.gd draws the kept fronts at z ≥ 0.19).
3. Most stoop houses have the painted door at the **top of a 3-riser stoop (0.54 m)**, but the house floor sat on the sidewalk plateau (0.15 m), so the door was ~0.5 m below the painted one.
4. `_cut_inst_hidden()` deleted every instanced prop on the doorway apron, including the **awning** over the door, the **window AC units** and **graffiti** on that facade.

### Fix
- `world.gd`
  - `raid_frame()` now raises the house origin to the stoop sill when a stoop stands square in front of the door: `stoop_at(door, ang)` (pure data lookup over `chunks[].inst.stoop`, no physics), `raid_stoop`, `const STOOP_H := 0.54`.
  - `raid_cut_begin(..., keep_stoop)` stores the flag in `cut`.
  - `_cut_inst_hidden()`: awnings / `winac` / `graf` are never hidden; the stoop is kept on stoop houses.
  - The stoop's **collision ramp is dropped** on stoop houses (raid.gd lays its own walkable ramp — see §2).
  - `_build_cut_facade()` fills the doorway only from the **sill** up (`hy0`), so the bottom of the opening is flush with the floor.
- `main.gd enter_raid()`: puts `cfg["stoop"]` in the raid config and passes it to `raid_cut_begin`.
- `raid.gd`: new `_build_front_inworld()` + `_street_leaf()`; on the block it builds **no** landing/screen door/porch light, and the door leaf is the same one the street showed (Hong Shing red 6-panel + lantern and seal quad, or the mission's glass / white / dark / steel-gate / boarded leaf). `mis_deco` is moved out to `FACE_Z = 0.215`.
- `raids.gd` / `missions.gd` `_show()`: the open-world door markers are lifted onto the stoop (`w.stoop_at()` + `STOOP_H`). They used to be half sunk into the steps.

### Verified
Before/after entry screenshots (not kept in the repo) on a raid house, a bodega, a stash apartment and a trap house: steps, awning and door now match the street view. `RAIDFACADE kept=N` still logs.

---

## 2. Stoop entry bug (my first pass) and fix

My first version of the raised floor left a step at the sill: the capsule stopped ~0.35 m outside the door and you had to jump. Root cause chain, in order:

1. The doorway threshold box stuck out in front of the facade → vertical face on the stoop slope.
2. Moving it back left the floor slab's own front face as a step.
3. A flat plate over the last metre blocked at its front edge.
4. A single ramp from the sidewalk to the floor was still blocked by the floor slab face at z = 0.
5. Keeping the stoop's own ramp **and** adding one produced a crease that stopped the capsule.

**Final fix (raid.gd, `_build_front_inworld()`):** the stoop's original ramp collision is dropped (world.gd) and raid.gd lays **one** walkable ramp, `ramp(exterior, -1.6, 1.25, 0.95, -0.54, 0.30, 0.0)`, plus a flat sill plate `box(exterior, Vector3(-1.6, -0.1, -0.15), Vector3(1.1, 0.2, 0.9), M.concrete)` that meets it flush at z = 0.30 and runs into the hall.

**Verified** with the new `--stoopprobe` hook (walks the player straight at the door from the sidewalk): passes on K-020, K-001-B, K-063, K-068, K-037-B, K-069-C. Raid bots clear K-020 (67 s) and K-063 (89 s).

---

## 3. Spacious floor plans + CQB cover (t160u)

### Tools (new, in `E:\UnderTheEl_v2\tools\`)
- **`fit_check.py`** — mirrors `world.gd` `raid_frame()` / `_cut_houses()` and the block parcels. A footprint is valid only if every rowhouse it overlaps is a **same-row** neighbour whose facade world.gd redraws unchanged, and the footprint stays inside its block. `best_fit()` returns the largest valid (W, D).
- **`spacious_layouts.py`** — the generator:
  - reproduces every mission spec **exactly** from `build_missions.py` (same seed + retry index, matched on the saved `lay_ver`) — this is important, see §7;
  - scales rooms with the house; door/stairs near a wall keep their distance to that wall; arches grow up to 1.35×; `kz < 1` (shrinking) keeps the **front** half and squeezes only the back half;
  - turns on the cover pass with spec key `"cqb": 2`;
  - rewrites `data/raid_layouts.json`, `data/mission_layouts.json` and the `lay_ver` fields in `data/block_missions.json`;
  - writes a log to `data/spacious_report.txt`;
  - `--raids-only` rebuilds just the 10 raid houses (fast, ~6 min).
  - **K-063** (the old hand-built AF-5 house) was replaced by a compiled 11.5 m plan.
- **`build_layouts.py`** — added `CQB` table (extra cover-capable pieces per room type, `center` placements preferred), `budget` raised when `cqb` > 0, and a fill loop that guarantees a minimum number of cover pieces per room area.

### Results

| Raid house | Width | Depth | Cover pieces |
|---|---|---|---|
| K-004 | 9.4 → 11.3 | 10.0 → 11.5 | 21 → 42 |
| K-020 | 9.2 → 11.0 | 13.0 → 14.9 | 23 → 48 |
| K-014 | 9.8 → 11.5 | 12.5 → 14.4 | 40 → 78 |
| K-022 | 10.0 → 11.5 | 14.0 → 16.1 | 33 → 62 |
| K-039 | 8.8 → 10.6 | 11.0 → 12.6 | 36 → 69 |
| K-043 | 9.8 → 11.5 | 16.6 → 19.1 | 62 → 106 |
| K-033 | 8.6 → 10.3 | 12.0 → 13.8 | 45 → 84 |
| K-045 | 9.6 → 11.5 | 12.0 → 13.8 | 49 → 93 |
| K-068 | 10.0 → 11.5 | 16.0 → 18.4 | 71 → 132 |
| K-063 | 6.0 → 11.5 | 15.5 → 17.8 | 0 (orig) → 92 |

- 130 mission interiors: 101 grew ≥ 1.6× in width, 28 grew 1.2–1.6×, 11 changed little.
- Footprint problems that already existed were fixed by *shrinking*: **K-030-C** 9.0 → 8.2 wide (ran past its block corner), **K-037-B** 15.5 → 13.3 deep and **K-069-C** 13.0 → 11.2 deep (both reached into the backs of houses on the next street; only the back half was squeezed so the front rooms keep their size). All three re-checked: 0 overlaps, in-block.
- **K-071-D is still open**: overlaps 2 houses on the next street. A valid footprint is 8.6 m deep and its stair needs more depth, so it needs a hand-made plan.

### Verified
- 5 mission interiors load and spawn (`RAIDSPAWN`, no `SCRIPT ERROR`).
- Raid bots clear K-004 (43 s) and K-020 (67 s); K-063 89 s.
- **Frame rate**: K-004 raid on HD 630, 854×480 — live 46.1 fps avg before, 45.4 after (inside noise). The cover is MultiMesh/instanced, so it is nearly free.

### Honest gap
- Only a handful of the 130 layouts were loaded, none played by hand. No full `--floorprobe` / `--floorwalk` sweep of the new plans yet.

---

## 4. Lean, stealth meter, TTK, AI (t161u)

### Lean / peek
- Keys: **hold Z / X** (physical), controller **d-pad left / right** (Q/E were taken by cover and shoulder-swap).
- `player.gd`: `lean_in`, `lean_amt`, `lean_s`; camera `side += basis.x * (-lean_s) * 0.62` and a 0.09 rad roll; 55 % move speed and no sprint while leaning.
- `actor.lean` already existed (spine/chest bends, networked in co-op).
- Enemies hit a leaning player 30 % less often (`npc.gd _fire_at`, `lean_amt > 0.3`).
- Verified with `--leantest`: camera local X goes 1.93 → 1.58 and back, exactly the intended 0.62 m swing.

### Stealth meter (gradual detection)
- `npc.gd`: `sus` per guard, `_sus_rate(t)` — suspicion per second from distance (≈0.6 s at 4 m, ≈1.2 s at 10 m, ≈2.5 s at 25 m, **instant under 2.2 m**), ×0.55 at the edge of his view, ×0.5 if you crouch, ×1.6 if you sprint, ×0.7 if you stand still, ×2.5 if he is already searching, ×4 once the breach is open.
- Above 0.45 he goes to `SEARCH` for your last position; at 1.0 he is properly alerted.
- `level.gd`: `sus_max`, `sus_t`, `detected_t`, `try_flank()`; HUD draws `NOTICED / SUSPICIOUS / DETECTED` above the crosshair and drains when nobody is looking.
- Backstabs from behind unaware guards already existed (melee F).
- Verified with `--suslog`: meter rises, fires DETECTED, decays.
- **Caveat:** in the open-world test the player was detected at ~16 m in ~1 s, faster than the formula implies (probably a closer guard). Not confirmed.

### Time to kill
| Weapon | Player dmg | Enemy dmg |
|---|---|---|
| FN FAL | 34 → **52** (2 body / 1 head) | 10 → **17** |
| MP5 | 20 → **26** (4 / 2) | 6 → **10** |
| Glock 17 | 26 → **34** (3 / 2) | 7 → **12** |
| Heavy hp | – | 220 → **180** |

- Player health regen delay 4 s → 5 s.
- Measured (60 s raid-bot run, god mode still records damage): K-004 21 → 48 dmg taken, K-020 41 → 68. Bot clears K-004 faster (53 s → 43 s).
- **Gunplay and AI were marked "locked" in the handoff; the owner explicitly asked for this on Dec 13.** Old files are in `backups/pre_lean_stealth_ttk_20261213/`.

### Enemy AI
- Reactions ~25 % faster (rusher 0.35 → 0.27 s, pistol 0.55 → 0.42, rifleman 0.5 → 0.38, heavy 0.45 → 0.34).
- Base hit chance 0.5 → 0.58, settle-on-target ramp 1.6 s → 1.2 s.
- **Callouts:** a guard who spots a player alerts unaware enemies within 14 m with line of sight to him (`_spot(t, delay, relay=false)`).
- Combat memory 6/4.5 s → 7/6 s.
- **One flanker at a time** goes round a player who has been in cover, out of sight, for 2.5 s (`level.try_flank()`, `flank_t`).
- Not yet observed in a test: the bot never camps cover long enough to trigger the flank.

---

## 5. Test hooks added (all behind CLI flags, safe to keep)

| Flag | Where | What it does |
|---|---|---|
| `--stoopprobe` | `raid.gd` | Rays down the doorway line, then a walk-bot that walks the player straight in from the sidewalk and logs `STOOPWALK t=… local=…`. |
| `--aerialtick` | `world.gd` | Keeps door markers ticking under a fixed/aerial camera (before/after shots). |
| `--suslog` | `game_hud.gd` | Prints `SUSLOG t= sus= detected= hp= lean= cam_local=` every 0.5 s. |
| `--leantest` | `player.gd` | Forces lean right for 2 s out of every 4 s. |

Existing hooks used: `--savedir=`, `--raidgo=`, `--raidbot`, `--god`, `--aistats`, `--perftest=`, `--maxtime=`, `--atmis=`, `--at=`, `--aerial=`, `--host` / `--join=` / `--bindlocal` / `--noupnp`.

---

## 6. Deployment record

- Live project: `E:\UnderTheEl_v2` (Godot: `E:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`).
- Test copy used for every risky step: `E:\UTE_spacious_test` (full assets + scripts + data; `PLAYTEST_NEW.bat` on the desktop launches it with `--savedir=playtest_new`).
- Build/tool scratch: `C:\Users\bambi\ute_stage\spacious\work` (a copy of `tools/` + `data/`), screenshots in `C:\Users\bambi\ute_stage\facade\`.
- Backups (both include the files they replaced, the first also the dev save):
  - `backups/pre_spacious_facade_20261212/` — 5 scripts, 3 data files, `build_layouts.py`, `kad_save_v3.json`.
  - `backups/pre_lean_stealth_ttk_20261213/` — 6 scripts.
- Files changed this session:
  - `scripts/game/`: `world.gd`, `raid.gd`, `main.gd`, `missions.gd`, `raids.gd`, `npc.gd`, `player.gd`, `level.gd`, `game_hud.gd`, `weapons_db.gd`.
  - `data/`: `raid_layouts.json`, `mission_layouts.json`, `block_missions.json` (only `lay_ver` changed there — verified: 0 other diff lines).
  - `tools/`: new `fit_check.py`, `spacious_layouts.py`; `build_layouts.py` (CQB pass).
  - Docs: `BUGS_AND_IDEAS.md`, this file.
- Deploy procedure used: back up → copy → `md5sum` compare both sides (**ok = 11, bad = 0** for the data pass; **ok = 6, bad = 0** for the combat pass) → dev save MD5 unchanged (`2c085394cd664725662f846951c406ea`) → smoke test.

---

## 7. Gotchas the next agent must know

1. **Never re-run `tools/build_missions.py` on this PC.** With Python 3.14 + shapely 2.2 it is not deterministic here (courier car spots move, 59 layouts differ). `spacious_layouts.py` reproduces all 130 mission specs bit-exactly instead. `block_missions.json` and `mission_layouts.json` were rebuilt through it, and the only intended change is `lay_ver`.
2. `build_layouts.py` regenerates the campaign wallpaper patches (`wp_rose` → `wp_cream` in the shipped data) as plain defaults. That cosmetic difference is expected.
3. **No export templates on this PC**, so a proper playtest export is impossible. The friend build is a folder + the Godot binary (see §8).
4. Bash heredocs turned a `\`-continued GDScript line into a literal `\n` — cost a parse-error cycle. Put long GDScript conditions on one line when patching through Python strings.
5. The game writes saves to `%APPDATA%\Godot\app_userdata\Under The El v2 - Asset Library\save\kad_save_v3.json`. Always pass `--savedir=…` for tests.
6. `main.gd _input_map()` defines the key bindings in code (not `project.godot`): adding an action means adding it to that dict.
7. Player shots start on the camera ray, so camera lean is what makes leaning actually shoot round the corner.

---

## 8. Friend playtest build

- Folder: `C:\Users\bambi\kadparts\KAD_spacious_playtest\` — `Godot.exe` (4.7.2), `project\` (assets, data, scripts, shaders, game.tscn, project.godot), `PLAY_KENSINGTON.bat`, `README.txt`, `BUGS_AND_IDEAS.md`.
- Zip: `C:\Users\bambi\kadparts\Kensington_After_Dark_spacious_playtest.zip` (~135 MB, 1 526 files, `7z t` clean).
- Launcher: `Godot.exe --path project --rendering-driver opengl3 --fullscreen res://game.tscn -- --mode=menu`.
- To refresh: copy the changed files from `E:\UnderTheEl_v2` into `KAD_spacious_playtest\project\`, then `7z a -tzip -mx=5 …` (the zip is rebuilt from the folder each time).
- Verified: starts from the folder, loads a raid house, no script errors.
- **Stale:** `C:\Users\bambi\Desktop\PLAYTEST_NEW.bat` points at `E:\UTE_spacious_test`, which does **not** have the combat changes (§4) — it is the pre-t161u build.

---

## 9. Open issues

See `BUGS_AND_IDEAS.md` for the full list. The important ones:

1. **K-071-D** still cuts into 2 houses on the next street (needs a hand-made plan: valid depth 8.6 m, stair does not fit).
2. No full `--floorprobe` / `--floorwalk` sweep of the 130 new interiors; old front-strip voids (K-009-A, K-027-A, K-032-C, K-040-A, K-048-B, K-050-D, K-062-B, K-067-C, K-069-B) and the K-031-B / K-034-B upstairs walk falls were never re-checked on the new plans.
3. TTK and AI numbers are a first pass; nobody has played them by hand.
4. The flanking guard has not been observed firing in a test.
5. Open-world stealth detection felt faster than the formula suggests (possible bug, unconfirmed).
6. Co-op has only been smoke-tested (join, puppet spawn), not played through a raid with the new AI.
7. `--floorprobe`/`--floorwalk` and the friend README co-op wording were touched; the old README claims are fixed, but the README still has no screenshots.

---

## 10. Next up (owner has not chosen yet)

- **Alarm / fight your way out** (owner asked on Dec 13 whether it is possible — **yes**, not implemented).
- The AI ideas ranked in `BUGS_AND_IDEAS.md` §B and in the chat: bark lines, covering fire while a teammate moves, room fallback lines, readable warnings + suppression, real hearing, difficulty presets.

### Alarm design sketch (feasible with what exists)
1. When the stash/objective is secured (`raid.gd secured = true`), instead of only opening the walk-out: play an alarm loop (`audio.gd` has bussed 3D/2D players), flash the room lights red, print `RAIDALARM`.
2. Spawn 4–6 "response" guards **outside** on the real street (the raid is seamless, so the street is the real block), in two groups at the front and one at the back door / fire escape. They push in through the doors using the existing `_find_cover` / `_choose_goal` / `post` logic with `post` set near the door.
3. Gate `main.raid_result()` on the player being outside **and** the response cleared (or alive and out of the house) — the exit already triggers when the player leaves the footprint, so this is a condition change, not a new system.
4. Co-op: the host spawns them; `net_ghost` already replicates host NPCs, so no protocol change (`kad-coop-4` stays).
5. Effort: **M** (about a day), mostly balance: ammo left after the clear, response count per tier, and not letting the response walk into a room the player cannot see.

---

## 11. Machine & environment (checked at the end of the session)

| | |
|---|---|
| OS | **Windows 10 Pro 64-bit, version 1607** — build 10.0.14393.2214 (mid-2016; out of Microsoft support since April 2019) |
| CPU | Intel Core i7-7700 @ 3.60 GHz — 4 cores / 8 threads |
| GPU | Intel HD Graphics 630 (integrated) |
| RAM | 15.9 GB total |
| Godot | 4.7.2 stable, GL Compatibility, `--rendering-driver opengl3`, ANGLE off |
| Shell | Command Prompt / older PowerShell (no `-Command` wrapper in the owner's notes; this session used the bash shim) |

**Implication of the OS version:** Windows 10 1607 is the floor for everything — any tool that wants WebView2, a current .NET runtime or a recent MSVC redistributable may refuse to install. Nothing built this session depends on it: Godot 4.7.2 and all the Python tooling ran fine.

**Resource snapshot while idle at the end of the session** (nothing of ours running):

| App | Processes | RAM |
|---|---|---|
| Brave (browser) | 25 | ≈ 4.0 GB |
| steamwebhelper | 6 | ≈ 0.67 GB |
| Windows Defender (MsMpEng) | 1 | ≈ 0.43 GB |
| node (exp-code agent) | 1 | ≈ 0.40 GB |
| svchost | 16 | ≈ 0.22 GB |

- CPU load 11 %, RAM 15.9 GB with **8.8 GB free**, commit 7.8 / 18.3 GB, pagefile barely used (103 MB).
- So **nothing was chewing the PC at that moment.** If the machine feels slow at other times, the usual suspects on this box are the browser (25 Brave processes) and Steam's helper; neither was heavy on CPU during the check.
- A likely reason the game feels heavier than the numbers suggest: the target is 60 fps on an **i7-7700 + HD 630**, where the GPU, not the CPU, is the limit. Raids measured 45–46 fps avg at 854×480 internal resolution.
