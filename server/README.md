# Solar Kart race server

Headless Godot server for online matches (see `claude/competitive-tournament-design.md`).

## 1. Make the track data (once, and again whenever a track layout changes)
The hosted server has no 3D art, so it reads each track's centre-line from JSON:

```powershell
& "C:\Users\lopey\Downloads\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe" --headless --path "C:\Users\lopey\Documents\FreelanceGithub\SGA\Solar-Kart\solar-kart" res://Game/Scenes/Net/OnlineServer.tscn -- --export-tracks
```
This writes `solar-kart/Game/Data/Tracks/*.json`. Commit and push them.

## 2. Deploy free on Render
1. Push the repo to GitHub.
2. render.com > New > **Blueprint** > pick the repo. It reads `render.yaml` (free plan, Docker, Frankfurt).
3. Wait for the build (a few minutes). The URL looks like `https://solar-kart-server.onrender.com`.
4. In the game: COMPETITIVE > server box > `wss://solar-kart-server.onrender.com` > FIND MATCH.
   (Or put it in `NetProto.PUBLIC_URL` so it's the default.)

Free plan: sleeps after 15 min without players; the first join then takes about a minute
(the game shows "WAKING UP THE SERVER"). Files written by the server (match proofs) are lost on restart.

## Options (SERVER_ARGS)
`--min=2` players needed · `--wait=20` lobby seconds · `--laps=3` · `--track=rotate` or a scene path.
Local: run `run_online_test.ps1` in the repo root.
