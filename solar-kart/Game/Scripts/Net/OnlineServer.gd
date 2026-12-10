extends Node

## Entry point of the headless server scene. Options after "--":
##   --port=9080  (or the PORT environment variable, used by hosts like Render)
##   --min=2  --wait=20  --laps=3
##   --track=res://Game/Scenes/DowntownTrack.tscn   or   --track=rotate
##   --export-tracks   write Game/Data/Tracks/*.json for the hosted server, then quit

func _ready() -> void:
	Engine.max_fps = 60
	# The server has no physics (it only reads positions), so don't tick it 60x a
	# second: frees CPU on small hosts (Render's free plan has a tenth of a core).
	Engine.physics_ticks_per_second = 10
	Engine.max_physics_steps_per_frame = 1
	var args := OS.get_cmdline_user_args()
	if "--export-tracks" in args:
		_export_tracks()
		return
	var srv := NetServer.new()
	srv.name = "NetServer"
	var env_port := OS.get_environment("PORT")
	if env_port.is_valid_int():
		srv.port = int(env_port)
	for a in args:
		var kv := String(a).lstrip("-").split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"port": srv.port = int(kv[1])
			"min": srv.min_players = clampi(int(kv[1]), 1, NetProto.MAX_PLAYERS)
			"wait": srv.lobby_wait = maxf(float(kv[1]), 1.0)
			"laps": srv.default_laps = clampi(int(kv[1]), 1, 9)
			"track":
				if kv[1] == "rotate":
					srv.rotate_tracks = true
				else:
					srv.track_scene = kv[1]
	add_child(srv)
	if not srv.start():
		get_tree().quit(1)

## Dev PC only: read each track scene's TrackPath and save the centre-line as JSON.
func _export_tracks() -> void:
	var ok := 0
	for s in NetProto.TRACK_SCENES:
		var t := NetTrack.from_scene(s)
		if t == null:
			print("[export] skip %s (no TrackPath)" % s.get_file())
			continue
		var err := t.save_json()
		print("[export] %s -> %s  (%d points, %.0f m) %s" % [s.get_file(), NetTrack.json_path(s), t.pts.size(), t.length, "OK" if err == OK else "ERROR %d" % err])
		if err == OK:
			ok += 1
	print("[export] done: %d tracks. Commit Game/Data/Tracks/ to git." % ok)
	get_tree().quit(0 if ok > 0 else 1)
