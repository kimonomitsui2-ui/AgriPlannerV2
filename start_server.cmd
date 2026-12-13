@echo off
title Agri Planner - PocketBase server
cd /d "%~dp0backend"

if not exist "pocketbase.exe" goto :missing
if not exist "pb_data\data.db" (
  echo.
  echo  WARNING: backend\pb_data\data.db is missing. The server would start EMPTY.
  echo  Press Ctrl+C now to abort, or wait 10 seconds to continue.
  echo.
  timeout /t 10
)

echo.
echo   Agri Planner server : http://0.0.0.0:8091
echo   Admin dashboard     : http://127.0.0.1:8091/_/
echo   Web app             : http://127.0.0.1:8091/
echo.
echo   Keep this window open while testing. Ctrl+C stops the server.
echo.
pocketbase.exe serve --http=0.0.0.0:8091

echo.
echo Server stopped with exit code %ERRORLEVEL%.
pause
exit /b 0

:missing
echo.
echo  ERROR: pocketbase.exe was not found in the backend folder.
echo  Unzip the entire package and keep backend\pb_data next to it.
echo.
pause
exit /b 1
