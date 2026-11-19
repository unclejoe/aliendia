@echo off
set "ROOT=%ALIENDIA_HOME%"
if not defined ROOT set "ROOT=%USERPROFILE%\aliendia"
if not exist "%ROOT%\aliendia\src\hub.mjs" (
  echo [STOP] Aliendia is NOT installed yet - %ROOT% not found.
  echo Please run install-windows.ps1 FIRST.
  pause
  exit /b 1
)
if not exist "%ROOT%\aliendia\data" mkdir "%ROOT%\aliendia\data"
cd /d "%ROOT%\aliendia"
echo This opens Aliendia's DEDICATED Chrome (separate profile).
echo Log in to each platform yourself, then close it and run 3-doctor.bat.
node src\hub.mjs login
pause
