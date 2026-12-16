@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0StartInternet.ps1"
if errorlevel 1 (
    pause
) else if exist ".run\KetNoi.txt" (
    pause
)
