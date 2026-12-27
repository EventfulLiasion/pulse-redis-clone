@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Run-PulseRedis.ps1"
if errorlevel 1 (
  echo.
  echo Pulse Redis did not start. Read the error above.
  pause
)
