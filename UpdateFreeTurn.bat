@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0UpdateFreeTurn.ps1" -Source "%~1"
pause
