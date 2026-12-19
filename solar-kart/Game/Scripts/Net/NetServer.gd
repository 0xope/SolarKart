class_name NetServer
extends Node

## The race server: owns the WebSocket port and puts every player into a room
## (NetRoom). Each room runs its own lobby -> vote -> race -> result loop, so
## many matches run side by side.
##
## Quick match: join the public room with the most players waiting (matches
## fill and start sooner). All public lobbies full or racing -> open a new room.
## Private room: "create" makes a room with a 4-letter code; friends join with
## the code. Private rooms are never used for quick match.
## Empty rooms close after ROOM_EMPTY_CLOSE seconds. At most NetProto.MAX_ROOMS.
##
## Keep-alive: Render's free plan puts the server to sleep after 15 minutes
## without incoming traffic. Every KEEPALIVE_EVERY seconds the server opens a
## WebSocket to its own public address (RENDER_EXTERNAL_URL, or KEEPALIVE_URL),
## which counts as incoming traffic, so it never falls asleep.
##
## Phase 4 plugs the paid entry ticket into _ticket_ok().

const KEEPALIVE_EVERY := 600.0     # 10 min (Render sleeps after 15 min idle)
const ROOM_EMPTY_CLOSE := 30.0     # seconds an empty room stays open (lets a private group rematch)

var port := NetProto.DEFAULT_PORT
var min_players := NetProto.MIN_PLAYERS
var lobby_wait := 20.0
var track_scene := "res://Game/Scenes/DowntownTrack.tscn"
var rotate_tracks := false
var default_laps := NetProto.DEFAULT_LAPS

var _tcp := TCPServer.new()
var _pending: Array = []            # {ws, age}: handshake / waiting for "hello"
var _rooms: Array = []              # NetRoom
var _empty_for := {}                # NetRoom -> seconds empty
var _next_room := 1
var _track_ok: Array = []           # indices into NetProto.TRACK_SCENES this server can run
var _rng := RandomNumberGenerator.new()
var _stat_t := 0.0
var _ka_url := ""                   # wss://<name>.onrender.com, "" = off (local runs)
var _ka_in := 60.0                  # first self-ping one minute after start
var _ka_ws: WebSocketPeer
var _ka_age := 0.0

func start() -> bool:
	_rng.randomize()
	for i in NetProto.TRACK_SCENES.size():
		if NetRoom.preload_track(NetProto.TRACK_SCENES[i]):
			_track_ok.append(i)
	if not NetRoom.preload_track(track_scene):
		if _track_ok.is_empty():
			push_error("NetServer: no track data at all (run --export-tracks on a dev PC)")
			return false
		track_scene = NetProto.TRACK_SCENES[_track_ok[0]]
	var err := _tcp.listen(port)
	if err != OK:
		push_error("NetServer: cannot listen on port %d (error %d)" % [port, err])
		return false
	_ka_url = _keepalive_url()
	var auth_ok := OS.get_environment("SESSION_SECRET").length() >= 32
	var lb_ok := OS.get_environment("RESULTS_URL") != "" and OS.get_environment("RESULTS_SECRET") != ""
	print("[server] wallet sign-in check: %s | leaderboard reporting: %s" % [
		"ON" if auth_ok else "OFF (set SESSION_SECRET, same as the website)",
		("ON -> " + OS.get_environment("RESULTS_URL")) if lb_ok else "OFF (set RESULTS_URL + RESULTS_SECRET)"])
	if _ka_url != "":
		print("[server] keep-alive on: pinging %s every %d min" % [_ka_url, int(KEEPALIVE_EVERY / 60.0)])
	print("[server] v%d listening on port %d | %s | %d laps | min %d players | %s | %d tracks votable | up to %d rooms"
		% [NetProto.VERSION, port, track_scene.get_file(), default_laps, min_players,
		"rotating tracks" if rotate_tracks else "fixed track", _track_ok.size(), NetProto.MAX_ROOMS])
	return true

## Most connections allowed to wait for their "hello" at once (each gets 10 s).
const MAX_PENDING := 200

# --- main loop -----------------------------------------------------------------

func _process(delta: float) -> void:
	if not _tcp.is_listening():
		return
	while _tcp.is_connection_available():
		var peer := _tcp.take_connection()
		# Flood guard: connections that haven't said hello yet are capped. (Not per IP:
		# behind Render's proxy every player can share one address.)
		if _pending.size() >= MAX_PENDING:
			peer.disconnect_from_host()
			continue
		peer.set_no_delay(true)          # send each small update at once (no Nagle bundling)
		var ws := WebSocketPeer.new()
		if ws.accept_stream(peer) == OK:
			_pending.append({"ws": ws, "age": 0.0})
	_poll_pending(delta)
	_cleanup(delta)
	_keepalive(delta)

func _poll_pending(delta: float) -> void:
	var keep: Array = []
	for item in _pending:
		var ws: WebSocketPeer = item["ws"]
		ws.poll()
		item["age"] = float(item["age"]) + delta
		var st := ws.get_ready_state()
		var done := st == WebSocketPeer.STATE_CLOSED or float(item["age"]) > 10.0
		var admitted := false
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0 and not done:
				var msg := NetProto.decode(ws.get_packet().get_string_from_utf8())
				if String(msg.get("t", "")) == "hello":
					admitted = _route(ws, msg)
				done = true                # first frame decides: admitted or refused
		if done:
			if not admitted and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
				ws.close(1000)
		else:
			keep.append(item)
	_pending = keep

## Phase 4: check the paid entry ticket here (single-use, issued by the wallet backend).
func _ticket_ok(_ticket: String) -> bool:
	return true

## Put a new player in a room. Returns false (and tells them why) if refused.
func _route(ws: WebSocketPeer, msg: Dictionary) -> bool:
	if int(msg.get("ver", 0)) != NetProto.VERSION:
		return _refuse(ws, "Update the game (version mismatch).")
	if not _ticket_ok(String(msg.get("ticket", ""))):
		return _refuse(ws, "Entry ticket not valid.")
	# A game that lost its connection mid-match comes back with its key.
	var key := String(msg.get("resume", ""))
	if key != "":
		for r in _rooms:
			if (r as NetRoom).try_resume(ws, key):
				return true
		return _refuse(ws, "That match is over.")
	var room: NetRoom = null
	var want := NetProto.clean_code(String(msg.get("room", "")))
	if bool(msg.get("create", false)):
		room = _new_room(true)
		if room == null:
			return _refuse(ws, "The server is full right now. Try again in a few minutes.")
	elif want != "":
		room = _find_code(want)
		if room == null:
			return _refuse(ws, "No room with code %s." % want)
		if not room.can_take():
			return _refuse(ws, "Room %s is racing or full. Try again when the race ends." % want)
	else:
		room = _quick_match()
		if room == null:
			room = _new_room(false)
		if room == null:
			return _refuse(ws, "All rooms are busy. Try again in a minute.")
	room.admit(ws, msg)
	_empty_for.erase(room)
	return true

## Public room with the most players already waiting (fills matches fastest).
## A room still in its lobby beats one showing the last result.
func _quick_match() -> NetRoom:
	var best: NetRoom = null
	var best_score := -1
	for r in _rooms:
		var room := r as NetRoom
		if room.code != "" or not room.can_take():
			continue
		var score := room.lobby_count() * 2 + (1 if room._phase == NetRoom.Phase.LOBBY else 0)
		if score > best_score:
			best = room
			best_score = score
	return best

func _find_code(c: String) -> NetRoom:
	for r in _rooms:
		if (r as NetRoom).code == c:
			return r
	return null

func _new_room(private: bool) -> NetRoom:
	if _rooms.size() >= NetProto.MAX_ROOMS:
		return null
	var room := NetRoom.new()
	room.room_no = _next_room
	_next_room += 1
	room.name = "Room%d" % room.room_no
	if private:
		room.code = _make_code()
	room.setup({"min": min_players, "wait": lobby_wait, "laps": default_laps, "rotate": rotate_tracks,
		"track": track_scene, "tracks_ok": _track_ok})
	add_child(room)
	_rooms.append(room)
	print("[server] opened room %d%s | %d rooms" % [room.room_no, " (private " + room.code + ")" if private else "", _rooms.size()])
	return room

## Random code for a private room (only a name for the room: it decides nothing in a race).
func _make_code() -> String:
	for attempt in 50:
		var c := ""
		for i in NetProto.ROOM_CODE_LEN:
			c += NetProto.ROOM_CODE_CHARS[_rng.randi_range(0, NetProto.ROOM_CODE_CHARS.length() - 1)]
		if _find_code(c) == null:
			return c
	return "R%03d" % _next_room

## Close rooms that stayed empty; keep the online count up to date.
func _cleanup(delta: float) -> void:
	var total := 0
	for r in _rooms.duplicate():
		var room := r as NetRoom
		var n := room.player_count()
		total += n
		if n > 0:
			_empty_for.erase(room)
			continue
		var t := float(_empty_for.get(room, 0.0)) + delta
		_empty_for[room] = t
		if t >= ROOM_EMPTY_CLOSE:
			_rooms.erase(room)
			_empty_for.erase(room)
			print("[server] closed empty room %d | %d rooms" % [room.room_no, _rooms.size()])
			room.queue_free()
	NetRoom.online_total = total
	_stat_t += delta
	if _stat_t >= 60.0:
		_stat_t = 0.0
		var racing := 0
		for r in _rooms:
			if (r as NetRoom).is_racing():
				racing += 1
		print("[server] %d players online | %d rooms (%d racing)" % [total, _rooms.size(), racing])

# --- keep-alive (self-ping) --------------------------------------------------------

func _keepalive_url() -> String:
	var u := OS.get_environment("KEEPALIVE_URL")
	if u == "":
		u = OS.get_environment("RENDER_EXTERNAL_URL")     # set by Render, e.g. https://x.onrender.com
	u = u.strip_edges()
	if u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	return u

func _keepalive(delta: float) -> void:
	if _ka_url == "":
		return
	if _ka_ws != null:
		_ka_ws.poll()
		_ka_age += delta
		var st := _ka_ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			_ka_ws.send_text(NetProto.encode({"t": "keepalive"}))
			_ka_ws.poll()
			_ka_ws.close(1000)
			_ka_ws = null
		elif st == WebSocketPeer.STATE_CLOSED or _ka_age > 30.0:
			print("[server] keep-alive: could not reach %s (will retry)" % _ka_url)
			_ka_ws = null
			_ka_in = 60.0
		return
	_ka_in -= delta
	if _ka_in > 0.0:
		return
	_ka_in = KEEPALIVE_EVERY
	_ka_age = 0.0
	_ka_ws = WebSocketPeer.new()
	if _ka_ws.connect_to_url(_ka_url) != OK:
		_ka_ws = null

func _refuse(ws: WebSocketPeer, why: String) -> bool:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetProto.encode({"t": "busy", "why": why}))
		ws.poll()
	return false
