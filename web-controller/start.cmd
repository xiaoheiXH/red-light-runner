@echo off
set "WEB_ROOT=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%WEB_ROOT%start.ps1"
if errorlevel 1 pause
