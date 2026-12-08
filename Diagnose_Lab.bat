@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Manage-Lab.ps1" -Mode Diagnose %*
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
