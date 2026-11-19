@echo off
set "ROOT=%ALIENDIA_HOME%"
if not defined ROOT set "ROOT=%USERPROFILE%\aliendia"
if not exist "%ROOT%\aliendia\src\demo.mjs" (
  echo [STOP] Aliendia is NOT installed yet - %ROOT% not found.
  echo Please run install-windows.ps1 FIRST, then double-click this file.
  pause
  exit /b 1
)
cd /d "%ROOT%\aliendia"
echo Aliendia DEMO mode - fake data, no real accounts touched.
echo Open in browser: http://localhost:8788/?key=demo
echo Press Ctrl+C in this window to stop.
node src\demo.mjs
pause
