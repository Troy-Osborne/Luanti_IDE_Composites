@echo off
cd /d "%~dp0"
if "%LUANTI_IDE_TOKEN%"=="" (
  echo Set LUANTI_IDE_TOKEN in this terminal first.
  exit /b 1
)
where py >nul 2>nul
if errorlevel 1 (
  python -m bridge.server %*
) else (
  py -3 -m bridge.server %*
)
