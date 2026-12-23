@echo off
setlocal EnableExtensions
chcp 65001 >nul
title ProjectRPG - Playable Prototype 0.1
set "ROOT=%~dp0"
for %%I in ("%ROOT%..\Tools\Godot\Godot_v4.8-stable_win64.exe") do set "GAME_EXE=%%~fI"
for %%I in ("%ROOT%..\Tools\Godot\Godot_v4.8-stable_win64_console.exe") do set "CONSOLE_EXE=%%~fI"
set "GAME_PROJECT=%ROOT%client\project.godot"

if not exist "%GAME_EXE%" (
  echo [ERROR] Godot 4.8 engine was not found:
  echo   "%GAME_EXE%"
  echo Keep the Tools\Godot folder next to the ProjectRPG folder.
  pause
  exit /b 1
)
if not exist "%GAME_PROJECT%" (
  echo [ERROR] Project file was not found:
  echo   "%GAME_PROJECT%"
  echo Start PLAY_GAME.bat from the ProjectRPG root folder.
  pause
  exit /b 1
)

if /I "%~1"=="--smoke-test" (
  if not exist "%CONSOLE_EXE%" (
    echo [ERROR] Console Godot was not found for smoke test:
    echo   "%CONSOLE_EXE%"
    exit /b 1
  )
  "%CONSOLE_EXE%" --headless --path "%ROOT%client" --resolution 1280x720 --quit-after 30
  exit /b %ERRORLEVEL%
)

rem Normal double-click launch uses real windowed Godot without a console.
start "" "%GAME_EXE%" --path "%ROOT%client" --windowed --resolution 1280x720
exit /b 0
