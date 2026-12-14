# KENSINGTON: AFTER DARK — Design Doc (source of truth)
EXPLORE. DISCOVER. LIBERATE. RESTORE.

## 1. Premise
Third-person open-world tactical action with urban survival horror, dark comedy and territory liberation.
A fictional criminal syndicate — the **Black Lotus Syndicate** (fictional insignia, fictional triad-style iconography on the
faction sheet) — runs a distribution network across Kensington, Philadelphia. It makes **Black Lotus**, a fictional synthetic
narcotic (in-universe: 100x fentanyl) causing an invented neurological condition (dependency, disorientation, aggression).
Strongholds sit in vacant storefronts, garages, warehouses and abandoned buildings. Goal: dismantle the syndicate, rescue
residents, restore Kensington block by block. Faction members are identified by clothing, insignia, equipment and behavior —
never by ethnicity. Gang, insignia and drug are fictional.

## 2. Core loop
EXPLORE → DISCOVER → RECON → LIBERATE → RESTORE → PROGRESS. Open sandbox, no mandatory linear missions. Strongholds are found
by exploring, civilian chatter and intel; any order, some much harder than others.

## 3. World
Built from reference/map_kensington_blocks.jpg (E Tioga St north, D St west, E Huntingdon St SW, Frankford Ave south edge, the
El on Kensington Ave diagonal SW→NE, stations at the cyan markers, 250 m scale bar). Brick rowhouses, storefronts, El + stations,
abandoned industry, warehouses/factories, alleys, vacant lots, parking garage, corner stores, enterable interiors, backyards,
rooftops, underground, park, auto shops. Dense and interconnected. Every block: own population, atmosphere, difficulty, enemy
presence, liberation status. Free travel between occupied / liberated / restored areas.

## 4. NPC ecosystem
**A. Cartel combatants** — classes, patrols, detection, combat behavior, animations, difficulty.
**B. The Afflicted** — residents affected by Black Lotus; unpredictable, not permanently hostile. States: DORMANT 28%,
WANDERING 25%, DISORIENTED 20%, CURIOUS 12%, AGGRESSIVE 10%, FRIGHTENED 5% (initial weights, tune in playtests), plus VOCAL,
AGITATED (transitional) and RECOVERING (after treatment / liberation). Player can avoid, defend (nonlethal shove/takedown
preferred) or help (treat/assist → RECOVERING).
**C. Residents** — randomized looks, walk, chat with each other, react to combat, complain, comic relief; behavior and dialogue
follow block status. Longtime residents speak with very strong working-class Philadelphia accents (mandatory voice direction).

## 5. Enemy classes (difficulty 1–5)
| Class | Diff | Look | Role | Weapon |
|---|---|---|---|---|
| Street Dealer | 1 | track jacket w/ stripes, chain | low armor, basic | Glock |
| Lookout | 1 | hoodie, cap, radio | detects, radios alerts, weak | Glock |
| Gunman | 2 | tracksuit + insignia | standard, better accuracy | MP5 |
| Lotus Enforcer | 3 | dark tank/clothes, conical straw hat, tattoos | aggressive | MP5 |
| Heavy Enforcer | 4 | tactical vest/body armor | durable | FAL |
| Lieutenant | 4 | designer jacket, gold embroidery, sunglasses | escorted HVT | FAL |
| Syndicate Commander | 5 | unique | boss, HQ | FAL |
Sheet stats: Dealer HP100/AR10, Enforcer HP150/AR50, Boss HP200/AR100. PS2 style, 800–1300 tris, 256² textures.
Only FAL, MP5, Glock exist. Distinct silhouettes, animation, barks, equipment, stats.

## 6. Strongholds
Corner grocery, auto garage, vacant rowhouse complex, underground distribution, packaging warehouse, abandoned nightclub,
factory HQ, research lab. Both approaches always valid:
- **Stealth**: vision cones + suspicion meters, recon/binocular tagging, crouch + cover, distractions (thrown bottle/rock),
  nonlethal takedowns, optional stealth objectives, undetected bonus.
- **Direct**: existing gunplay + contextual cover, reinforcements, dynamic firefights.
Seamless stealth→combat switch, no fail state. Completing objectives liberates the block.

## 7. Transformation (signature mechanic) — persistent, visible
- **OCCUPIED**: patrols, cartel buildings, shuttered shops, distressed residents, more afflicted, trash, faction banners +
  graffiti, oppressive music, few civilians.
- **LIBERATED** (immediately): patrols gone, insignia removed, residents come out, cleanup starts, recovery van, positive lines,
  more pedestrians.
- **RESTORED** (after in-game time): shops reopen, clean streets, socializing, more traffic, better facades, warmer light,
  happier animations/dialogue, fewer afflicted, recovering residents back to normal.
Drives models/textures, lighting, sound/music, animations, dialogue, traffic, spawn rates.

## 8. Territory map
Blocks + districts. Block fields: id, status, difficulty, stronghold, cartel/civilian/afflicted populations, restoration stage,
objectives, rewards. Colors: GREEN liberated/restored, YELLOW low, ORANGE moderate, RED high, DARK RED elite. Map shows %
liberated, blocks secured/remaining, discovered strongholds, undiscovered POIs, district difficulty, completed objectives.
Saved between sessions. Campaign ends when all is liberated and the syndicate dismantled; free roam continues after.

## 9. Dialogue + Philadelphia accents
300+ ambient lines eventually; NPC↔NPC conversations; proximity, combat and status triggers; personalities (complainer,
sarcastic, politically outspoken, friendly, nostalgic, grateful); separate occupied/liberated/restored pools; cooldowns;
randomized pitch/tone. Mandatory heavy traditional Philly accent: "wooder", "youse", "jawn", "the El", Wawa, SEPTA, Eagles,
"down the shore", "friggin'", fast blunt deadpan delivery, natural swearing, generational variation, male + female voices,
oldest residents most pronounced. Lines are fictional characters' opinions, not the game's position.
User sample lines are canon and used verbatim (see scripts/game/dialogue_lines.gd).

## 10. Difficulty tiers
| Tier | Type | Enemies | Combat | Security | Rewards |
|---|---|---|---|---|---|
| T1 | small storefront | 3–5, basic AI | 15 | 10 | 15 |
| T2 | residential / larger store | 5–8, better awareness, more classes | 30 | 25 | 32 |
| T3 | distribution center | 8–12, Lotus Enforcers | 50 | 45 | 50 |
| T4 | industrial compound | 12–18, heavies + lieutenant | 75 | 70 | 78 |
| T5 | HQ / lab | 18–25, elites, commander boss | 95 | 100 | 100 |
Difficulty scales with AI intelligence, detection, patrol variety, class mix and layout — not HP sponges.

## Tech/art rules (locked)
Godot 4.7.2 Compatibility/GL, Intel HD 630, 60 fps target. 854×480 16:9 internal render, nearest upscale, Hor+ FOV (vFOV 72).
PS2 look: one atlas per asset, low tris, sheet-based textures, 17-bone char_rig. Existing mechanics (gunplay, cover, squad AI)
are locked.
