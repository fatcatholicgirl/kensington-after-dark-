# AF-6 — 16:9 widescreen (from c16e)
- 04:47 start. Internal render will be 854x480 (nearest upscale, PS2-chunky). Window design 1280x720, stretch keep (16:9 fills, other aspects letterbox). Hor+ FOV: keep vertical 72 / ADS 46-56, Camera3D.KEEP_HEIGHT. HUD already uses size.x/y; will size the control to the new SubViewport. PLAY.bat/RAID.bat --fullscreen kept.
- 04:48 AF-6 code: 854x480 SubViewport, project 1280x720 stretch=keep, Hor+ KEEP_HEIGHT (vFOV 72 / ADS 46-56), HUD sized to SVP, black letterbox bars, gallery matched. Next: pack, deploy, shots + perf.
- 04:47 AF-6 code landed: 854x480 SubViewport, project 1280x720 stretch=keep, Hor+ KEEP_HEIGHT (vFOV 72 / ADS 46-56), HUD sized to SVP, black letterbox, gallery matched. PLAY/RAID --fullscreen kept.
- 04:48 packed ute_game_af6.zip, deployed to E:\UnderTheEl_v2. Bats still have --fullscreen.
- 04:49 screenshots: look_wsm_0 / look_wsr_0 are 854x480, HUD in corners, not stretched, not grey. Saved as widescreen_mission.png and widescreen_raid.png.
- 04:52 perf (nogod, novsync, perftest=70, HD 630): raid 76.8 fps avg p99 24.4 ms svp=854x480 window=1280x720, 3 hall hitches ~9s (52-133 ms). mission 78.8 fps avg p99 18.3 ms. vs c16e loaded 66.4/69.3 and quieter 91.7/76.7. Still 60+ overall; raid street subsection 54 fps avg (startup + wider FOV).
- 04:53 smoke: RAID.bat and PLAY.bat alive, 0 script errors, --fullscreen kept. FEEL_TEST.bat finished 84s, 0 script errors, feel_test.json written (lat ~16 ms, DPS all 3 weapons 100% acc).
- 04:54 mirrored screenshots + AF6_PROGRESS.md to uploads. Done.
