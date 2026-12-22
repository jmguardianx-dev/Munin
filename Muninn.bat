@echo off
cd /d "%~dp0"
if exist "%~dp0Muninn.exe" (
  start "" "%~dp0Muninn.exe"
) else (
  start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "%~dp0Muninn.ps1"
)
