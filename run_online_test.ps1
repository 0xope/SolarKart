# Solar Kart - online test on ONE PC: starts the race server + 2 small game windows.
# No Godot editor needed (the editor + debugger slow the game down a lot).
#   Window 1 = pad 1 on screen 1, Window 2 = pad 2 on screen 2 (see $TwoScreens).
# Run from PowerShell:   powershell -ExecutionPolicy Bypass -File .\run_online_test.ps1
# Stop: close the two game windows and the server window.

$GodotDir = "C:\Users\lopey\Downloads\Godot_v4.7-stable_win64.exe"
$Server   = Join-Path $GodotDir "Godot_v4.7-stable_win64_console.exe"   # shows the server log
$Game     = Join-Path $GodotDir "Godot_v4.7-stable_win64.exe"
$Proj     = Join-Path $PSScriptRoot "solar-kart"
$Lobby    = "res://Game/Scenes/Net/OnlineLobby.tscn"
$Port     = 9080
# $true  = one game per monitor, fullscreen (laptop screen + external monitor)
# $false = both games side by side on one screen
$TwoScreens = $true

if (-not (Test-Path $Server)) { Write-Host "Godot not found at $Server - edit `$GodotDir at the top of this file."; exit 1 }
if (-not (Test-Path (Join-Path $Proj "project.godot"))) { Write-Host "Project not found at $Proj"; exit 1 }

function Test-Port { (Test-NetConnection -ComputerName 127.0.0.1 -Port $Port -WarningAction SilentlyContinue).TcpTestSucceeded }

if (Test-Port) {
    Write-Host "A server is already running on port $Port - using it."
} else {
    Write-Host "Starting server (its window stays open so you can read any error)..."
    # cmd /k keeps the window open even if Godot stops with an error
    Start-Process cmd -ArgumentList "/k `"`"$Server`" --headless --path `"$Proj`" res://Game/Scenes/Net/OnlineServer.tscn -- --port=$Port --min=2 --wait=10`""
    $ok = $false
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 500
        if (Test-Port) { $ok = $true; break }
    }
    if (-not $ok) {
        Write-Host "The server did not start within 30 s. Look at the server window for the error and send it to Claude."
        exit 1
    }
    Write-Host "Server is ready."
}

Write-Host "Starting game window 1 (pad 1)..."
if ($TwoScreens) { $Win1 = "--fullscreen --screen 0"; $Win2 = "--fullscreen --screen 1" }
else             { $Win1 = "--windowed --resolution 960x540 --position 0,60"; $Win2 = "--windowed --resolution 960x540 --position 960,60" }
Start-Process $Game -ArgumentList "--path `"$Proj`" $Win1 --max-fps 60 -- --pad=1 --lowgfx --server=ws://127.0.0.1:$Port"
Start-Sleep -Seconds 2
Write-Host "Starting game window 2 (pad 2)..."
Start-Process $Game -ArgumentList "--path `"$Proj`" $Win2 --max-fps 60 -- --pad=2 --lowgfx --server=ws://127.0.0.1:$Port"

Write-Host "Done. In both windows: PLAY > COMPETITIVE > FIND MATCH."
