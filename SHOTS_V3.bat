@echo off
cd /d "%~dp0"
"E:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --path "%~dp0" --rendering-driver opengl3 -- --shots=v3
echo Shots written to %~dp0shots
