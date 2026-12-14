@echo off
cd /d "%~dp0"
"E:\Godot_v4.7.2-stable_win64.exe" --path "%~dp0" --rendering-driver opengl3 -- --shots=heroes
echo Shots written to %~dp0shots
