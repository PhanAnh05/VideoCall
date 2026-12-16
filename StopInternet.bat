@echo off
cd /d "%~dp0"
if exist ".run" echo stop > ".run\stop-internet"
