# Kensington: After Dark

## [⬇ Download the full Windows game (64-bit ZIP)](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/latest/download/Kensington_After_Dark_Windows_x64.zip)

**OP4 playtest · 111 MB · Includes the game and engine**

1. Download the ZIP above. GitHub’s green **Code → Download ZIP** button gives you the developer files.
2. Right-click the game ZIP and select **Extract All**. Choose a fresh folder.
3. Open the extracted folder and run **`KensingtonAfterDark.exe`**. Keep the `.pck` file and all subfolders beside it.

Look for **BUILD 9f8c4d7-OP4** on the title screen. For co-op, both players need the same build. Open **Settings → Graphics** on the title screen or press **Esc → Graphics** in game.

### More downloads

| What you need | Download |
| --- | --- |
| Full OP4 game and release notes | [Windows playtest](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/tag/windows-op4) |
| Update an existing fe729c8, AI1, TR1, OP1, OP2 or OP3 install | [OP4 patch ZIP · 2.3 MB](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/download/windows-op4/Kensington_OP4_Update.zip) |
| Earlier playable versions | [Windows build archive](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/tag/windows-archive) |
| Older fixes and optional updates | [Patch archive](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/tag/patch-archive) |
| Trailers, raids and gameplay | [Video archive](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/tag/archive-videos) |
| Earlier development files | [Source archive](https://github.com/fatcatholicgirl/kensington-after-dark-/releases/tag/source-archive) |

To apply the patch, close the game and replace `KensingtonAfterDark.pck` beside the EXE. If you have an older version such as a9aca08 or are unsure which version you have, use the full download.

### Playing a raid

Watch for lookouts on the approach. Use **T** to change entrances where available. Crouch with **C** or **Ctrl**, then press **G** to crack a door and listen. Press **G** again to ease it open or **F** to kick. Standing **G** at an entry sets a timed flash charge.

After securing the objective, use the eight-second countdown to reload and reposition. Listen for doors creaking and boards breaking. Attackers can work their way around the back while a gunner fires through a street-facing window.

### Running from source

See the [OP4 development handoff](HANDOFF.md) for fresh workspace setup, raid tests, known issues and Windows packaging.

With Godot 4.7.2 on your PATH, run this from the directory containing `project.godot`.

```sh
godot --path . res://game.tscn -- --mode=menu
```
