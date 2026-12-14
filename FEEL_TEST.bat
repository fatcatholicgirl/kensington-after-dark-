@echo off
rem Automated feel test: input-to-frame latency (real OS mouse events) + DPS/TTK per weapon, then a 20 s
rem mission perf run with live AI combat. Results: shots\feel_test.json, shots\perf_mission.json, shots\perf_range.json
cd /d E:\UnderTheEl_v2
set G="E:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
%G% --path E:\UnderTheEl_v2 --rendering-driver opengl3 res://game.tscn -- --mode=range --feeltest
%G% --path E:\UnderTheEl_v2 --rendering-driver opengl3 res://game.tscn -- --mode=mission --demo=mission --perftest=25 --novsync
%G% --path E:\UnderTheEl_v2 --rendering-driver opengl3 res://game.tscn -- --mode=range --demo=aim_fire --perftest=10 --novsync
type shots\feel_test.json
type shots\perf_mission.json
type shots\perf_range.json
pause
