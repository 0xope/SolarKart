@echo off
REM Launches two Solar Kart windows for local multi-pad testing against the
REM hosted (Render) server. Double-click this file - no PowerShell needed.

set GODOT="C:\Users\lopey\Downloads\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe"
set PROJ="C:\Users\lopey\Documents\FreelanceGithub\SGA\SolarKart\solar-kart"

REM Set to 1 for one game per monitor (fullscreen), 0 for side-by-side on one screen.
set TWO_SCREENS=1

REM gl_compatibility = same renderer the browser build uses (WebGL). mobile = the desktop renderer.
set RENDERER=gl_compatibility

if "%TWO_SCREENS%"=="1" (
    set WIN1=--fullscreen --screen 0
    set WIN2=--fullscreen --screen 1
) else (
    set WIN1=--windowed --resolution 960x540 --position 0,60
    set WIN2=--windowed --resolution 960x540 --position 960,60
)

echo Starting game window 1 (pad 1)...
start "SolarKart-P1" %GODOT% --path %PROJ% %WIN1% --rendering-method %RENDERER% --max-fps 60 -- --pad=1 --lowgfx --perf

timeout /t 2 /nobreak >nul

echo Starting game window 2 (pad 2)...
start "SolarKart-P2" %GODOT% --path %PROJ% %WIN2% --rendering-method %RENDERER% --max-fps 60 -- --pad=2 --lowgfx --perf

echo.
echo Both windows launching. In each: PLAY ^> COMPETITIVE ^> FIND MATCH.
echo Press F3 in a race to show / hide the performance overlay.
