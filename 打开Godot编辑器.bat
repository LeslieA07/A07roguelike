@echo off
cd /d "%~dp0"
set "APPDATA=%~dp0.tools\appdata"
if not exist "%APPDATA%" mkdir "%APPDATA%"
start "" ".tools\godot\Godot_v4.4.1-stable_win64.exe" --editor --path .
