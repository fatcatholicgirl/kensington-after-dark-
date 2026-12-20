# Kensington After Dark | Streets audio playtest

## What you are hearing

The FAL uses two shots captured at 1.5 m behind the rifle and 25 m in front of it. The MP5 uses a recorded double shot from 2 m and 75 m behind it. The Glock 17 uses outdoor range recordings and separate recordings of the pistol being handled. The sound designer's edits isolate individual reports, shape the transients, and add short street reflections.

The player MP5 and Glock 17 have **hybrid suppressed mixes**. Each uses its own weapon recording plus the sound of a suppressed 9 mm SIG Sauer P226. Neither source for the MP5 or Glock documents a suppressor. The original stealth, ammo and damage rules still apply.

Inside houses, rain and traffic drop in level. Doors, footfalls, reloads and shots reflect off the room. A wall between the player and a gun can take the high frequencies out of the shot. Under the El, shots reflect off the viaduct. Each moving train carries its own rail sound. Pitch and volume follow its speed and fade as it stops at the platform.

Use the SFX slider for combat and movement. Music / Ambience controls rain, street wash, trains and TV hum. Voice controls residents. The original voice recordings remain in place. A low cut and compressor even out their levels, and the second voice bus applies less pitch shifting.

## Recording credits and use

- Pole Position Production, FN FAL 7.62x51mm and Heckler & Koch MP5 9mm. Recorded close and distant perspectives from the [Sonniss GameAudioGDC 2016 bundle](https://sonniss.com/gameaudiogdc/). The [Sonniss game audio license](https://sonniss.com/gdc-bundle-license/) covers their use in this game. The recordings remain the property of their creators. Do not extract or distribute them as effects or use them for AI training.
- gezortenplotz, [glock17_02.wav](https://freesound.org/people/gezortenplotz/sounds/34982/), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Individual shots were cut, filtered, mixed with room reflections, and layered with additional recordings.
- Benthran, [Pistol - Glock 17 Handling](https://freesound.org/people/Benthran/sounds/880542/) and areniporgen, [SIG Sauer P226 (Suppressed)](https://freesound.org/people/areniporgen/sounds/828790/), both CC0.
- The game's resident dialogue comes from the existing project voice pack.

Additional sources under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) were edited, layered, filtered or looped for this build.

| Creator | Source | Use |
| --- | --- | --- |
| kurt | [Gunshots](https://opengameart.org/content/gunshots) | Blast and flashbang transients |
| SpringySpringo | [Gun reload sounds](https://opengameart.org/content/gun-reload-sounds) | Magazine, bolt and selector cues |
| rubberduck | [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx) | Impacts, doors, splashes, explosions and metalwork |
| Kenney Vleugels | [RPG sounds](https://opengameart.org/content/50-rpg-sound-effects) | Footsteps, clothing, latches and object handling |
| pauliuw | [Dog sounds](https://opengameart.org/content/dog-sounds) | Barks and growls |
| Ylmir | [Rain loopable](https://opengameart.org/content/rain-loopable) | Stereo rain |

## Rebuilding the game audio

The game ships with all processed sounds. Developers can recreate the bank from the licensed sources with Godot 4.7.2, FFmpeg, Python, NumPy and SciPy.

1. Create a local input folder outside the game. Use the last segment of each OpenGameArt URL as the subfolder name. Extract audio files directly inside those subfolders. Preserve the URL-encoded spaces in the kurt filenames.
2. Put the clean pairs from Pole Position Production into the gdc subfolder with the filenames referenced in tools/build_field_audio.py. The official 2016 bundle contains them in part 3 of 6.
3. In a freesound subfolder, name the high-quality MP3 versions of sounds 34982, 880542 and 828790 g17info.mp3, g17reload.mp3 and 828790.mp3 respectively.
4. From the project root run `python3 tools/build_field_audio.py /path/to/input`. This renders the loose PCM cues under assets/sfx and bakes the shot mixes into scripts/game/weapon_audio.res for the engine. Export this resource with the scripts and keep the full assets/sfx folder beside the executable.
5. Run `godot --headless --audio-driver Dummy --fixed-fps 60 -s tools/check_audio.gd -- --mode=open --savedir=audio_check --god`. Repeat with `--daysky`. The checks cover loading, variations, mixer setup, street and room transitions, weather and occlusion.
