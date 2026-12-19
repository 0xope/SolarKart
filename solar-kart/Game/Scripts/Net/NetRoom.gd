class_name NetRoom
extends Node

## One room = one lobby + one match at a time (up to 6 players). NetServer
## owns the connection and puts players into rooms. The ROOM owns the result: it projects
## every reported position onto the track centre-line, counts laps itself and
## decides the finishing order. Clients only drive their own kart.
##
## Anti-cheat (phase 3), all server-side:
##   - Speed: progress along the track faster than NetProto.MAX_SPEED is
##     rejected (teleports / speed hacks gain nothing) and flagged.
##   - Sections: the track is cut into NetProto.SECTORS sections. A lap only
##     counts if every section was driven ON the road. Shortcuts = no lap.
##   - Off-road: progress made far off the road is not counted.
##   - Review: a run with repeated flags is marked "review" in the result
##     (phase 4 holds the prize of a run under review).
##   - Proof: every accepted sample (10 per second) is saved per match to
##     user://matches/ together with the result and the flags.
##   - Leavers stay in the result as LEFT (no prize).
##
## Lobby vote: each player picks a track + lap count. Most votes wins; a tie
## goes to the option picked first by the player who joined first (no dice).
## No votes = the server's default (or the rotation).
##
## Leaving: lobby = free, slot frees up, countdown stops if too few remain.
## During a match a lost / silent player is AWAY (others see "reconnecting") and can
## resume with their key; after NetProto.RESUME_WINDOW they are LEFT in the result.
## "bye" (pressed leave) = LEFT at once. Lobby: silent for IDLE_TIMEOUT s = dropped.
##
## Start (v5): LOBBY -> LOADING (everyone loads the track, sends "loaded") ->
## STARTING (shared countdown, "go") -> RACING -> DONE.
##
## Private rooms (code != "") are for friends: never used by quick match and,
## in Phase 4, never pay prizes (stops friends farming the treasury).

enum Phase { LOBBY, LOADING, STARTING, RACING, DONE }

## Loaded by path (not class name) so a fresh export / server build without an editor
## import still finds it.
const Auth := preload("res://Game/Scripts/Net/NetAuth.gd")

var code := ""                      # "" = public quick-match room, else private room code
var room_no := 0
var min_players := NetProto.MIN_PLAYERS
var lobby_wait := 20.0
var track_scene := "res://Game/Scenes/DowntownTrack.tscn"
var rotate_tracks := false
var laps := NetProto.DEFAULT_LAPS          # this match (set by the vote)
var default_laps := NetProto.DEFAULT_LAPS  # used when nobody votes

var _players := {}                  # id -> Dictionary (connected)
var _gone := {}                     # id -> Dictionary (left during the match: listed as LEFT)
var _next_id := 1
var _phase := Phase.LOBBY
var _lobby_timer := -1.0
var _lobby_bc := 0.0
var _t0_ms := 0                     # race clock zero (Time.get_ticks_msec)
var _snap_acc := 0.0
var _finish_order: Array = []
var _grace_left := INF
var _done_left := 0.0
var _match_no := 0
var _rotation_i := 0

var _track: NetTrack
static var _tracks := {}            # scene path -> NetTrack (shared by every room)
static var online_total := 0        # players connected to the whole server (set by NetServer)
var _track_ok: Array = []           # indices into NetProto.TRACK_SCENES this server can run
var _start_count := 0               # players on the grid when the match started
var _match_ids: Array = []          # who raced in the current / last match
var _load_left := 0.0               # LOADING: seconds until we start without slow loaders
var _last_order: Array = []         # last result (sent again to a player who resumes)
var _rng := RandomNumberGenerator.new()

func setup(cfg: Dictionary) -> void:
	min_players = int(cfg.get("min", min_players))
	lobby_wait = float(cfg.get("wait", lobby_wait))
	default_laps = int(cfg.get("laps", default_laps))
	rotate_tracks = bool(cfg.get("rotate", false))
	track_scene = String(cfg.get("track", track_scene))
	_track_ok = cfg.get("tracks_ok", [])
	laps = default_laps
	if rotate_tracks:
		var list := _available_tracks()
		if not list.is_empty():
			_rotation_i = room_no % list.size()     # rooms start on different tracks
			track_scene = list[_rotation_i]
	_use_track(track_scene)

func _tag() -> String:
	return "[room %d%s] " % [room_no, " " + code if code != "" else ""]

## Can a new player join right now? (lobby, or waiting for the next match)
func can_take() -> bool:
	return (_phase == Phase.LOBBY or _phase == Phase.DONE) and _waiting_count() < NetProto.MAX_PLAYERS

func lobby_count() -> int:
	return _waiting_count()

func player_count() -> int:
	return _players.size()

func is_racing() -> bool:
	return _phase == Phase.LOADING or _phase == Phase.STARTING or _phase == Phase.RACING

func _in_match() -> bool:
	return is_racing()

## Loads a track's centre-line once for all rooms. Used by NetServer at start.
static func preload_track(path: String) -> bool:
	if _tracks.has(path):
		return true
	var t := NetTrack.load_track(path)
	if t == null:
		return false
	_tracks[path] = t
	print("[server] track %s: %d points, %.0f m, road half-width %.1f m" % [path.get_file(), t.pts.size(), t.length, t.half_width])
	return true

# --- tracks --------------------------------------------------------------------

func _use_track(path: String) -> bool:
	if not preload_track(path):
		return false
	_track = _tracks[path]
	track_scene = path
	return true

func _available_tracks() -> Array:
	var out: Array = []
	for s in NetProto.TRACK_SCENES:
		if FileAccess.file_exists(NetTrack.json_path(s)) or ResourceLoader.exists(s):
			out.append(s)
	return out

func _next_track() -> void:
	if not rotate_tracks:
		return
	var list := _available_tracks()
	for i in list.size():
		_rotation_i = (_rotation_i + 1) % list.size()
		if _use_track(list[_rotation_i]):
			return

# --- main loop -----------------------------------------------------------------

func _process(delta: float) -> void:
	_poll_players(delta)
	_tick(delta)

## NetServer already checked version, ticket and can_take().
func admit(ws: WebSocketPeer, msg: Dictionary) -> void:
	var taken := {}
	for id in _lobby_ids():
		taken[int(_players[id]["slot"])] = true
	var slot := 0
	while taken.has(slot):
		slot += 1
	var nm := NetProto.clean_name(String(msg.get("name", "")))
	var taken_names := {}
	for id in _lobby_ids():
		taken_names[String(_players[id]["name"])] = true
	if taken_names.has(nm):                       # two "PLAYER123"s -> "PLAYER123 2"
		var k := 2
		var base := nm.left(NetProto.MAX_NAME - 2).strip_edges()
		while taken_names.has("%s %d" % [base, k]):
			k += 1
		nm = "%s %d" % [base, k]
	var pid := _next_id
	_next_id += 1
	_rng.randomize()
	var key := "%08x%08x" % [_rng.randi(), _rng.randi()]
	_players[pid] = {"id": pid, "ws": ws, "slot": slot, "name": nm, "rate": 0.0, "key": key,
		"away": false, "away_ms": 0, "loaded": false,
		"wallet": "", "auth": "",                   # wallet sign-in, set just below ("" = guest, not ranked)
		"pos": Vector3.ZERO, "yaw": 0.0, "spd": 0.0,
		"ct": -1.0, "fresh": false,                 # sender's clock of the last state, new since last snapshot?
		"vt": -1, "vl": 0,                          # vote: track index / laps (-1 / 0 = any)
		"ready": false,
		"look": NetProto.clean_look(msg.get("look", {})),   # kart / skin / trail / glow others see
		"last_ms": Time.get_ticks_msec()}
	var sign_in := Auth.check(String(msg.get("auth", "")))
	_players[pid]["wallet"] = sign_in["wallet"]
	_players[pid]["auth"] = sign_in["why"]
	_players[pid]["kit"] = NetProto.clean_kit(msg.get("kit", {}))
	_players[pid]["kit_bad"] = false
	_check_kit(_players[pid])
	_reset_run(_players[pid])
	print(_tag() + "+ %s (id %d, slot %d%s) | %d in room" % [nm, pid, slot, ", wallet" if String(_players[pid]["wallet"]) != "" else ", " + String(sign_in["why"]), _players.size()])
	var pick := _vote_result()
	_send(_players[pid], {
		"t": "welcome", "id": pid, "key": key, "slot": slot, "track": pick[0], "laps": pick[1],
		"min": min_players, "players": _roster(), "tracks": _track_ok,
		"lap_options": NetProto.LAP_OPTIONS, "room": code, "room_no": room_no,
		"auth": sign_in["why"],                      # tells the game why it is (not) ranked
		"board": OS.get_environment("RESULTS_URL") != "" and OS.get_environment("RESULTS_SECRET") != "",  # results saved?
	})
	_broadcast_lobby()

func _reset_run(p: Dictionary) -> void:
	p["have_s"] = false
	p["prev_s"] = 0.0
	p["laps"] = 0
	p["progress"] = 0.0
	p["finished"] = false
	p["finish_ms"] = 0
	p["acc_ms"] = 0                 # time of the last ACCEPTED sample
	p["mask"] = 0                   # sections driven on this lap (bits)
	p["last_mask"] = 0
	p["flags"] = {}                 # reason -> count
	p["review"] = bool(p.get("kit_bad", false))   # upgrades it doesn't own: no points, no SGA
	p["replay"] = []                # plain Array: appends in place (a packed array in a
	p["rec_ms"] = 0                 # Dictionary was copied on EVERY append = slow, grows each lap)
	p["fresh"] = false
	p["ct"] = -1.0
	p["grab"] = 0                   # pickups this match, as the game reports them (capped, only ever grows)

func _poll_players(delta: float) -> void:
	for id in _players.keys():
		if not _players.has(id):
			continue                       # removed by a reset earlier in this loop
		var p: Dictionary = _players[id]
		var ws: WebSocketPeer = p["ws"]
		ws.poll()
		p["rate"] = maxf(0.0, float(p["rate"]) - 120.0 * delta)
		var st := ws.get_ready_state()
		# Read what arrived FIRST: a player who pressed leave sends "bye" and closes
		# right away. Checking "closed" first would miss the bye and treat a real
		# leave as a lost connection (others would wait for them to come back).
		if _read_packets(id, p, ws, st == WebSocketPeer.STATE_OPEN) \
				or (st == WebSocketPeer.STATE_CLOSED and ws.get_close_code() == NetProto.CLOSE_LEFT):
			_drop(id, "left")
			continue
		var now := Time.get_ticks_msec()
		var silent := float(now - int(p["last_ms"])) / 1000.0
		if _in_match() and id in _match_ids:
			# During a match nobody is thrown out for a slow device or a short network
			# drop: they are AWAY and may resume. Loading the track can freeze a slow
			# device for a while, so the LOADING phase allows LOAD_TIMEOUT of silence.
			var limit := NetProto.LOAD_TIMEOUT if _phase == Phase.LOADING and not bool(p["loaded"]) else NetProto.AWAY_AFTER
			if not bool(p["away"]) and (st == WebSocketPeer.STATE_CLOSED or silent > limit):
				_set_away(p, true, "connection lost" if st == WebSocketPeer.STATE_CLOSED else "no updates")
			if bool(p["away"]) and float(now - int(p["away_ms"])) / 1000.0 > NetProto.RESUME_WINDOW:
				_drop(id, "timed out")
		else:
			if st == WebSocketPeer.STATE_CLOSED:
				_drop(id, "disconnected")
			elif st == WebSocketPeer.STATE_OPEN and silent > NetProto.IDLE_TIMEOUT:
				_drop(id, "timed out")

## Handles every message waiting from one player. Returns true if they asked to
## leave (or flooded the server) and must be dropped.
func _read_packets(id: int, p: Dictionary, ws: WebSocketPeer, open: bool) -> bool:
	var kick := false
	while ws.get_available_packet_count() > 0:
		p["rate"] = float(p["rate"]) + 1.0
		p["last_ms"] = Time.get_ticks_msec()
		if bool(p["away"]) and open:
			_set_away(p, false, "")             # same socket came back (e.g. the tab was hidden)
		var raw := ws.get_packet().get_string_from_utf8()
		if float(p["rate"]) > 240.0 or raw.length() > 512:
			_flag(p, "flooding the server")
			return true
		var msg := NetProto.decode(raw)
		match String(msg.get("t", "")):
			"s":
				_on_state(p, msg)
			"vote":
				_on_vote(p, msg)
			"ping":
				_send(p, {"t": "pong", "c": msg.get("c", 0)})   # keep-alive + ping measure
			"loaded":
				if not bool(p["loaded"]):
					p["loaded"] = true
					if _phase == Phase.LOADING:
						_broadcast_loading()
			"ready":
				if _phase == Phase.LOBBY or (_phase == Phase.DONE and not (id in _match_ids)):
					p["ready"] = bool(msg.get("on", false))
					_broadcast_lobby()
			"bye":
				kick = true
	return kick

# --- lobby vote --------------------------------------------------------------------

func _on_vote(p: Dictionary, msg: Dictionary) -> void:
	if _phase != Phase.LOBBY and not (_phase == Phase.DONE and not (int(p["id"]) in _match_ids)):
		return                              # the match is locked once it starts
	var t := int(msg.get("track", -1))
	var l := int(msg.get("laps", 0))
	p["vt"] = t if t in _track_ok else -1
	p["vl"] = l if l in NetProto.LAP_OPTIONS else 0
	_broadcast_lobby()

## [track_scene, laps] the match would use right now.
func _vote_result() -> Array:
	var ids := _lobby_ids()
	ids.sort()                              # joined first = earlier in the list
	var t := _winner(ids, "vt", -1)
	var l := _winner(ids, "vl", 0)
	var path: String = NetProto.TRACK_SCENES[t] if t >= 0 else track_scene
	return [path, l if l > 0 else default_laps]

## Most votes wins. Tie: the option that was picked by the earliest-joined player.
func _winner(ids: Array, key: String, none: int) -> int:
	var count := {}
	var first := {}                         # option -> position of its earliest voter
	for i in ids.size():
		var v := int(_players[ids[i]][key])
		if v == none:
			continue
		count[v] = int(count.get(v, 0)) + 1
		if not first.has(v):
			first[v] = i
	var best := none
	for v in count:
		if best == none or int(count[v]) > int(count[best]) \
				or (int(count[v]) == int(count[best]) and int(first[v]) < int(first[best])):
			best = v
	return best

func _vote_counts(key: String, none: int) -> Dictionary:
	var out := {}
	for id in _lobby_ids():
		var v := int(_players[id][key])
		if v != none:
			out[str(v)] = int(out.get(str(v), 0)) + 1
	return out

# --- state + anti-cheat ----------------------------------------------------------

func _on_state(p: Dictionary, msg: Dictionary) -> void:
	if _phase == Phase.LOBBY or _phase == Phase.DONE or _phase == Phase.LOADING:
		return
	var a: Variant = msg.get("p")
	if not (a is Array) or (a as Array).size() != 3:
		return
	var pos := Vector3(float(a[0]), float(a[1]), float(a[2]))
	if not pos.is_finite():
		return
	p["pos"] = pos                  # what others see (display only)
	# pickups grabbed so far (newer clients): only ever goes up, capped at what the laps
	# can hold. The website pays SGA for it (web/lib/earnings.js caps it again).
	if msg.has("g"):
		p["grab"] = clampi(maxi(int(p.get("grab", 0)), int(msg.get("g", 0))), 0, NetProto.MAX_PICKUPS_PER_LAP * maxi(laps, 1))
	p["yaw"] = float(msg.get("y", 0.0))
	p["spd"] = clampf(float(msg.get("v", 0.0)), -99.0, 99.0)
	# The sender's own clock for this sample (newer clients). Others replay the
	# kart on this clock, so server / network timing never causes stutter.
	var ct := float(msg.get("c", -1.0))
	if is_finite(ct) and ct >= 0.0 and ct > float(p["ct"]):
		p["ct"] = ct
	p["fresh"] = true
	if _phase == Phase.RACING and not bool(p["finished"]):
		_track_progress(p, pos)

func _track_progress(p: Dictionary, pos: Vector3) -> void:
	var now := Time.get_ticks_msec()
	var road := _track.half_width + NetProto.ROAD_MARGIN
	var sd := Vector2(0.0, INF)
	if bool(p["have_s"]):
		# Search near where the kart was first, so a part of the track that
		# passes close by is never mistaken for this one.
		var dt0 := float(now - int(p["acc_ms"])) / 1000.0
		sd = _track.project_near(pos, float(p["prev_s"]), NetProto.MAX_SPEED * dt0 + NetProto.SPEED_SLACK + 40.0)
	if sd.y > road:
		sd = _track.project(pos)
	var s := sd.x
	var on_road := sd.y <= road
	if not bool(p["have_s"]):
		p["have_s"] = true
		p["prev_s"] = s
		p["acc_ms"] = now
		_record(p, now, pos)
		return
	var L := _track.length
	var raw := s - float(p["prev_s"])
	var step := raw
	if step < -L * 0.5:
		step += L
	elif step > L * 0.5:
		step -= L
	var dt := maxf(0.001, float(now - int(p["acc_ms"])) / 1000.0)
	# 1) speed: forward progress faster than any legal kart is not accepted
	if step > NetProto.MAX_SPEED * dt + NetProto.SPEED_SLACK:
		_flag(p, "too fast (%.0f m in %.2f s)" % [step, dt])
		return
	# 2) off-road: forward progress made far off the road does not count
	if not on_road and step > 0.0:
		return
	# accepted
	if on_road:
		var sec := clampi(int(s / L * NetProto.SECTORS), 0, NetProto.SECTORS - 1)
		p["mask"] = int(p["mask"]) | (1 << sec)
	var full := (1 << NetProto.SECTORS) - 1
	if raw < -L * 0.5:
		# crossed the line forwards. The first crossing (from the grid) is the start.
		if int(p["laps"]) == 0 or int(p["mask"]) == full:
			p["laps"] = int(p["laps"]) + 1
		else:
			_flag(p, "lap without driving every section")
			p["review"] = true
		p["last_mask"] = full if int(p["laps"]) > 0 else int(p["mask"])
		p["mask"] = 1                    # section 0 = just past the line
	elif raw > L * 0.5:
		# backwards over the line: undo, and the previous lap stays complete
		p["laps"] = int(p["laps"]) - 1
		p["mask"] = int(p["last_mask"])
	p["prev_s"] = s
	p["acc_ms"] = now
	p["progress"] = float(int(p["laps"])) * L + s
	_record(p, now, pos)
	if int(p["laps"]) > laps:
		p["finished"] = true
		p["finish_ms"] = now - _t0_ms
		_finish_order.append(int(p["id"]))
		var place := _finish_order.size()
		var t := float(int(p["finish_ms"])) / 1000.0
		if t < (L * float(laps)) / NetProto.MAX_SPEED:
			_flag(p, "impossible race time %.1f s" % t)
			p["review"] = true
		print(_tag() + "%s finished #%d in %.2f s" % [p["name"], place, t])
		if _grace_left == INF:
			_grace_left = NetProto.FINISH_GRACE
		_broadcast({"t": "fin", "id": p["id"], "name": p["name"], "place": place,
			"time": snappedf(t, 0.001), "grace": snappedf(_grace_left, 0.1)})

func _flag(p: Dictionary, reason: String) -> void:
	var key := reason.get_slice(" (", 0)
	var f: Dictionary = p["flags"]
	f[key] = int(f.get(key, 0)) + 1
	if int(f[key]) == 1 or int(f[key]) % 20 == 0:
		print(_tag() + "! %s: %s (x%d)" % [p["name"], reason, int(f[key])])
	var total := 0
	for k in f:
		total += int(f[k])
	if total >= 10:
		p["review"] = true

## Proof: 10 accepted samples per second (time, x, z).
func _record(p: Dictionary, now: int, pos: Vector3) -> void:
	if now - int(p["rec_ms"]) < 100:
		return
	p["rec_ms"] = now
	var r: Array = p["replay"]
	r.append(float(now - _t0_ms) / 1000.0)
	r.append(snappedf(pos.x, 0.01))
	r.append(snappedf(pos.z, 0.01))

# --- match flow ------------------------------------------------------------------------

func _tick(delta: float) -> void:
	match _phase:
		Phase.LOBBY:
			var n := _players.size()
			if n >= min_players:
				if _lobby_timer < 0.0:
					_lobby_timer = lobby_wait
					_broadcast_lobby()
				if (n >= NetProto.MAX_PLAYERS or _all_ready()) and _lobby_timer > 3.0:
					_lobby_timer = 3.0
				_lobby_timer -= delta
				_lobby_bc += delta
				if _lobby_bc >= 1.0:
					_lobby_bc = 0.0
					_broadcast_lobby()
				if _lobby_timer <= 0.0:
					_begin()
			elif _lobby_timer >= 0.0:
				_lobby_timer = -1.0
				_broadcast_lobby()
		Phase.LOADING:
			_load_left -= delta
			if _all_loaded() or _load_left <= 0.0:
				_go()
		Phase.STARTING:
			_snapshots(delta)
			if Time.get_ticks_msec() >= _t0_ms:
				_phase = Phase.RACING
				print(_tag() + "GO")
		Phase.RACING:
			_snapshots(delta)
			if _grace_left != INF:
				_grace_left -= delta
			if _all_finished() or _grace_left <= 0.0:
				_end_race()
		Phase.DONE:
			_done_left -= delta
			if _done_left <= 0.0:
				_reset()

func _begin() -> void:
	var pick := _vote_result()
	if not _use_track(String(pick[0])):
		push_warning("NetServer: voted track has no data, keeping %s" % track_scene)
	laps = int(pick[1])
	_start_count = _players.size()
	_match_ids = _players.keys()
	_phase = Phase.LOADING
	_load_left = NetProto.LOAD_TIMEOUT
	_match_no += 1
	_t0_ms = 0
	_finish_order.clear()
	_gone.clear()
	_last_order = []
	_grace_left = INF
	for id in _players:
		_reset_run(_players[id])
		_players[id]["loaded"] = false
		_players[id]["away"] = false
		_players[id]["last_ms"] = Time.get_ticks_msec()
	print(_tag() + "match %d: %d players loading %s" % [_match_no, _players.size(), track_scene.get_file()])
	# "start" = load this track. The countdown begins with "go", once everyone has loaded.
	_broadcast({"t": "start", "track": track_scene, "laps": laps, "players": _roster(), "load_max": NetProto.LOAD_TIMEOUT})

## Everyone (still here) has loaded the track?
func _all_loaded() -> bool:
	for id in _match_ids:
		if _players.has(id) and not bool(_players[id]["loaded"]) and not bool(_players[id]["away"]):
			return false
	return true

func _loaded_count() -> int:
	var n := 0
	for id in _match_ids:
		if _players.has(id) and bool(_players[id]["loaded"]):
			n += 1
	return n

func _broadcast_loading() -> void:
	var n := 0
	for id in _match_ids:
		if _players.has(id):
			n += 1
	var ids: Array = []
	var away: Array = []
	for id in _match_ids:
		if _players.has(id):
			if bool(_players[id]["loaded"]):
				ids.append(id)
			if bool(_players[id]["away"]):
				away.append(id)
	_broadcast({"t": "loading", "ready": _loaded_count(), "total": n, "ids": ids, "away": away,
		"left": snappedf(maxf(_load_left, 0.0), 0.1)})

## Shared countdown: every client starts its 3-2-1 when this arrives.
func _go() -> void:
	_phase = Phase.STARTING
	_t0_ms = Time.get_ticks_msec() + int(NetProto.GO_DELAY * 1000.0)
	var slow: Array = []
	for id in _match_ids:
		if _players.has(id) and not bool(_players[id]["loaded"]):
			slow.append(String(_players[id]["name"]))
	print(_tag() + "GO in %.0f s | %d/%d loaded%s" % [NetProto.GO_DELAY, _loaded_count(), _match_ids.size(),
		(" | still loading: " + ", ".join(slow)) if not slow.is_empty() else ""])
	_broadcast({"t": "go", "in": NetProto.GO_DELAY})

## AWAY: still in the race (and the result), shown as reconnecting to the others.
func _set_away(p: Dictionary, on: bool, why: String) -> void:
	if bool(p["away"]) == on:
		return
	p["away"] = on
	if on:
		p["away_ms"] = Time.get_ticks_msec()
		print(_tag() + "~ %s away (%s)" % [p["name"], why])
		_broadcast({"t": "away", "id": p["id"], "name": p["name"]})
	else:
		print(_tag() + "~ %s is back" % p["name"])
		_broadcast({"t": "back", "id": p["id"], "name": p["name"]})
	if _phase == Phase.LOADING:
		_broadcast_loading()

## A player's game reconnected with its key: swap in the new connection and carry on.
func try_resume(ws: WebSocketPeer, key: String) -> bool:
	if key.length() < 8:
		return false
	for id in _players:
		var p: Dictionary = _players[id]
		if String(p["key"]) != key:
			continue
		var old: WebSocketPeer = p["ws"]
		if old != ws and old.get_ready_state() == WebSocketPeer.STATE_OPEN:
			old.close(1000)
		p["ws"] = ws
		p["last_ms"] = Time.get_ticks_msec()
		p["rate"] = 0.0
		var phase_name: String = ["lobby", "loading", "starting", "racing", "done"][_phase]
		var go_in := float(_t0_ms - Time.get_ticks_msec()) / 1000.0 if _t0_ms > 0 else 999.0
		_send(p, {"t": "resumed", "id": id, "key": key, "slot": p["slot"], "track": track_scene, "laps": laps,
			"phase": phase_name, "go_in": snappedf(go_in, 0.01), "players": _match_roster(),
			"my_laps": int(p["laps"]), "order": _last_order})
		_set_away(p, false, "")
		print(_tag() + "~ %s resumed (%s)" % [p["name"], phase_name])
		return true
	return false

func _match_roster() -> Array:
	var out: Array = []
	for id in _match_ids:
		if _players.has(id):
			out.append({"id": id, "name": _players[id]["name"], "slot": _players[id]["slot"], "away": _players[id]["away"],
				"look": _players[id].get("look", {})})
	return out

func _all_ready() -> bool:
	for id in _lobby_ids():
		if not bool(_players[id].get("ready", false)):
			return false
	return not _players.is_empty()

func _all_finished() -> bool:
	if _players.is_empty():
		return true
	for id in _players:
		if not bool(_players[id]["finished"]):
			return false
	return true

func _end_race() -> void:
	var everyone := {}
	everyone.merge(_players)
	everyone.merge(_gone)
	var rows: Array = []
	for id in _finish_order:
		if everyone.has(id):
			rows.append(everyone[id])
	var racing: Array = []
	var left: Array = []
	for id in everyone:
		var p: Dictionary = everyone[id]
		if bool(p["finished"]):
			continue
		if _gone.has(id):
			left.append(p)
		else:
			racing.append(p)
	racing.sort_custom(func(a, b): return float(a["progress"]) > float(b["progress"]))
	rows.append_array(racing)
	rows.append_array(left)
	var order: Array = []
	for i in rows.size():
		var p: Dictionary = rows[i]
		var fin := bool(p["finished"])
		var quit := _gone.has(int(p["id"])) and not fin
		var ranked := String(p.get("wallet", "")) != "" and code == ""
		order.append({"id": p["id"], "name": p["name"], "place": i + 1, "fin": fin,
			"time": snappedf(float(int(p["finish_ms"])) / 1000.0, 0.001) if fin else -1.0,
			"left": quit, "review": bool(p["review"]),
			"pts": NetProto.points_for(i + 1, _start_count, fin, quit, bool(p["review"])) if ranked else 0,
			"ranked": ranked})
	print(_tag() + "RESULT: ", JSON.stringify(order))
	_last_order = order
	_save_proof(order, everyone)
	_report(order, everyone)
	_broadcast({"t": "result", "order": order})
	_phase = Phase.DONE
	_done_left = 15.0

# --- upgrades: only what the wallet really bought -----------------------------------
## Garage upgrades make a kart faster, and they live in the game's save, which a player
## can edit. So the levels a racer says it has are checked against what its wallet bought
## (web/api/inventory.js, asked with RESULTS_SECRET). More than it owns = flagged for
## review: still races, but no leaderboard points and no SGA. Guests (no wallet sign-in)
## can't prove anything, so they must race without upgrades.
func _check_kit(p: Dictionary) -> void:
	var levels: Array = (p["kit"] as Dictionary)["up"]
	var any := false
	for l in levels:
		any = any or int(l) > 0
	if not any:
		return
	var w := String(p.get("wallet", ""))
	if w == "":
		_kit_bad(p, "upgrades without a wallet sign-in")
		return
	var url := _inventory_url()
	var key := OS.get_environment("RESULTS_SECRET").strip_edges()
	if url == "" or key == "":
		return                          # website not linked: can't check, don't punish
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	var pid := int(p["id"])
	http.request_completed.connect(func(result: int, status: int, _h: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if not _players.has(pid) or result != HTTPRequest.RESULT_SUCCESS or status != 200:
			if result != HTTPRequest.RESULT_SUCCESS or status != 200:
				print(_tag() + "upgrade check: website did not answer (%d / HTTP %d), not checked" % [result, status])
			return
		var d: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not (d is Dictionary) or not ((d as Dictionary).get("items") is Array):
			return
		var pl: Dictionary = _players[pid]
		var kit: Dictionary = pl["kit"]
		var have := NetProto.owned_levels((d as Dictionary)["items"], String(kit["kart"]))
		for i in 4:
			if int(kit["up"][i]) > int(have[i]):
				_kit_bad(pl, "upgrades not bought (%s > %s)" % [str(kit["up"]), str(have)])
				return)
	var err := http.request("%s?wallet=%s" % [url, w.uri_encode()], ["Authorization: Bearer " + key])
	if err != OK:
		http.queue_free()

func _kit_bad(p: Dictionary, why: String) -> void:
	p["kit_bad"] = true
	p["review"] = true
	print(_tag() + "%s flagged: %s" % [p["name"], why])

## INVENTORY_URL, else RESULTS_URL with /api/results -> /api/inventory.
static func _inventory_url() -> String:
	var u := OS.get_environment("INVENTORY_URL").strip_edges()
	if u != "":
		return u
	var r := OS.get_environment("RESULTS_URL").strip_edges()
	return r.replace("/api/results", "/api/inventory") if r.ends_with("/api/results") else ""

# --- leaderboard: send the official result to the website ---------------------------
## RESULTS_URL (e.g. https://<site>/api/results) + RESULTS_SECRET on the race server.
## Only wallet players are listed; the website adds their points (private rooms: none).
static var _boot := ""

func _report(order: Array, everyone: Dictionary) -> void:
	var url := OS.get_environment("RESULTS_URL").strip_edges()
	var key := OS.get_environment("RESULTS_SECRET").strip_edges()
	if url == "" or key == "":
		print(_tag() + "leaderboard: NOT sent (RESULTS_URL / RESULTS_SECRET not set on this server)")
		return
	if code != "":
		print(_tag() + "leaderboard: not sent (private room, never ranked)")
		return
	var rows: Array = []
	for o in order:
		var p: Dictionary = everyone.get(int(o["id"]), {})
		var w := String(p.get("wallet", ""))
		if w == "":
			continue
		rows.append({"wallet": w, "name": o["name"], "place": o["place"], "pts": o["pts"],
			"fin": o["fin"], "left": o["left"], "review": o["review"], "grab": int(p.get("grab", 0))})
	if rows.is_empty():
		print(_tag() + "leaderboard: not sent (no player had a verified wallet sign-in%s)"
			% ("" if Auth.secret().length() >= 32 else " - SESSION_SECRET is not set on this server"))
		return
	if _boot == "":
		_rng.randomize()
		_boot = "%x" % _rng.randi()
	var body := JSON.stringify({"match": "%s-r%d-m%d-%d" % [_boot, room_no, _match_no, int(Time.get_unix_time_from_system())],
		"private": false, "players_at_start": _start_count, "track": track_scene.get_file(), "laps": laps, "rows": rows})
	_post_result(url, key, body, 0)

func _post_result(url: String, key: String, body: String, attempt: int) -> void:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(func(result: int, status: int, _h: PackedStringArray, _b: PackedByteArray):
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and status >= 200 and status < 300:
			print(_tag() + "leaderboard: result sent (%s)" % _b.get_string_from_utf8().left(200))
		elif attempt < 4:
			print(_tag() + "leaderboard: send failed (result %d / HTTP %d: %s), retrying" % [result, status, _b.get_string_from_utf8().left(120)])
			get_tree().create_timer(5.0 * (attempt + 1)).timeout.connect(_post_result.bind(url, key, body, attempt + 1))
		else:
			push_warning("NetRoom: could not send the result to the leaderboard"))
	var err := http.request(url, ["Content-Type: application/json", "Authorization: Bearer " + key], HTTPClient.METHOD_POST, body)
	if err != OK:
		http.queue_free()

## Everything needed to settle a dispute later: result, flags and every run.
func _save_proof(order: Array, everyone: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://matches"))
	var runs := {}
	for id in everyone:
		var p: Dictionary = everyone[id]
		runs[str(id)] = {"name": p["name"], "flags": p["flags"], "review": p["review"],
			"laps": p["laps"], "samples_t_x_z": p["replay"]}
	var path := "user://matches/match_%d_r%d_%d.json" % [int(Time.get_unix_time_from_system()), room_no, _match_no]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": NetProto.VERSION, "track": track_scene, "laps": laps,
		"players_at_start": _start_count, "room": room_no, "private": code != "", "result": order, "runs": runs}))
	print(_tag() + "proof saved: ", ProjectSettings.globalize_path(path))

## Players in the lobby. While the last result is shown (DONE) that is only
## the ones who joined for the NEXT match, not the ones who just raced.
func _lobby_ids() -> Array:
	var out: Array = []
	for id in _players:
		if _phase != Phase.DONE or not (id in _match_ids):
			out.append(id)
	return out

func _waiting_count() -> int:
	return _lobby_ids().size()

## After the result: close the last match's players (they rejoin with NEXT
## MATCH), keep anyone who already joined for the next one.
func _reset() -> void:
	for id in _players.keys():
		if id in _match_ids:
			(_players[id]["ws"] as WebSocketPeer).close(1000)
			_players.erase(id)
	for id in _players:
		_reset_run(_players[id])
		_players[id]["ready"] = false
	_match_ids.clear()
	_gone.clear()
	_phase = Phase.LOBBY
	_lobby_timer = -1.0
	_finish_order.clear()
	_grace_left = INF
	laps = default_laps
	_next_track()
	print(_tag() + "ready for the next match (%s) | %d already waiting" % [track_scene.get_file(), _players.size()])
	_broadcast_lobby()

func _drop(id: int, why: String) -> void:
	if not _players.has(id):
		return
	var p: Dictionary = _players[id]
	print(_tag() + "- %s (%s)" % [p["name"], why])
	var ws: WebSocketPeer = p["ws"]
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.close(1000)
	_players.erase(id)
	if (_phase == Phase.LOADING or _phase == Phase.STARTING or _phase == Phase.RACING) and not bool(p["finished"]):
		_gone[id] = p                       # stays in the result as LEFT
	elif _phase == Phase.RACING and bool(p["finished"]):
		_gone[id] = p                       # finished, then closed the game: keep the result
	var racing := 0
	for k in _players:
		if not bool(_players[k]["finished"]):
			racing += 1
	var in_lobby := _phase == Phase.LOBBY or (_phase == Phase.DONE and not (id in _match_ids))
	_broadcast({"t": "left", "id": id, "name": p["name"], "why": why,
		"during": "lobby" if in_lobby else "match", "racing": racing})
	if in_lobby:
		_broadcast_lobby()
	if _phase != Phase.LOBBY and _players.is_empty():
		if _phase == Phase.RACING or _phase == Phase.STARTING:
			_end_race()
		_reset()
	elif _phase == Phase.LOADING:
		_broadcast_loading()

# --- sending -----------------------------------------------------------------------------

## Sends only karts that reported a NEW position since the last snapshot.
## (Re-sending an old position with a newer time made remote karts freeze for a
## tick and then jump double - the main cause of "laggy" opponents.)
## Each row carries the sender's own clock (index 8) when the client sent one.
func _snapshots(delta: float) -> void:
	var step := 1.0 / NetProto.TICK_HZ
	_snap_acc += delta
	if _snap_acc < step - 0.001:
		return
	_snap_acc = minf(_snap_acc - step, step)   # keep the leftover: a steady 20/s, not ~15/s
	var k: Array = []
	for id in _players:
		var p: Dictionary = _players[id]
		if not bool(p["fresh"]):
			continue
		p["fresh"] = false
		var pos: Vector3 = p["pos"]
		var row := [id, snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01),
			snappedf(float(p["yaw"]), 0.001), snappedf(float(p["spd"]), 0.1),
			clampi(int(p["laps"]), 0, 99), 1 if bool(p["finished"]) else 0]
		if float(p["ct"]) >= 0.0:
			row.append(snappedf(float(p["ct"]), 0.001))
		k.append(row)
	if k.is_empty():
		return
	_broadcast({"t": "snap", "rt": float(Time.get_ticks_msec() - _t0_ms) / 1000.0, "k": k})

func _roster() -> Array:
	var out: Array = []
	for id in _lobby_ids():
		out.append({"id": id, "name": _players[id]["name"], "slot": _players[id]["slot"],
			"vt": _players[id]["vt"], "vl": _players[id]["vl"], "rdy": _players[id].get("ready", false),
			"look": _players[id].get("look", {})})
	return out

func _broadcast_lobby() -> void:
	var pick := _vote_result()
	_broadcast({"t": "lobby", "players": _roster(), "min": min_players, "track": pick[0], "laps": pick[1],
		"track_votes": _vote_counts("vt", -1), "lap_votes": _vote_counts("vl", 0), "tracks": _track_ok,
		"room": code, "room_no": room_no, "online": online_total,
		"starts_in": maxf(_lobby_timer, 0.0) if _lobby_timer >= 0.0 else -1.0})

func _broadcast(d: Dictionary) -> void:
	var text := NetProto.encode(d)
	for id in _players:
		var ws: WebSocketPeer = _players[id]["ws"]
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.send_text(text)

func _send(p: Dictionary, d: Dictionary) -> void:
	var ws: WebSocketPeer = p["ws"]
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetProto.encode(d))

func _send_raw(ws: WebSocketPeer, d: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetProto.encode(d))
		ws.poll()
