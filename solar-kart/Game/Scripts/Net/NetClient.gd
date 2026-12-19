class_name NetClient
extends Node

## The game's single connection to the race server. It lives on the scene-tree
## root, so it survives the change from the lobby scene to the track scene.
## Use NetClient.shared(get_tree()) from anywhere.

signal connected
signal closed(reason: String)
signal received(msg: Dictionary)
signal reconnecting                 # lost the server mid-match: trying to resume
signal reconnected                  # back in the same match

static var _inst: NetClient

static func shared(tree: SceneTree) -> NetClient:
	if _inst != null and is_instance_valid(_inst):
		return _inst
	_inst = NetClient.new()
	_inst.name = "NetClient"
	_inst.process_mode = Node.PROCESS_MODE_ALWAYS   # keep the connection alive even if something pauses the tree
	tree.root.add_child.call_deferred(_inst)
	return _inst

var my_id := -1
var my_slot := -1
var my_name := "RACER"
var players: Array = []            # [{id, name, slot}] from the last lobby / start message
var track := ""
var laps := 3
var min_players := 2
var starts_in := -1.0              # lobby countdown (seconds, -1 = waiting for players)
var go_at_ms := 0                  # local clock time when controls switch on (set by "go"), 0 = not yet
var loading_ready := 0             # players who have loaded the track (LOADING phase)
var loading_total := 0
var loaded_ids: Array = []         # who has loaded the track (LOADING phase)
var away_ids: Array = []           # who is reconnecting
var load_deadline_ms := 0          # the server starts without slow loaders at this time
var my_key := ""                   # resume key from the server (rejoin the same match after a drop)
var resuming := false              # true while we try to get back into the match
var loaded_sent := false
var _resume_left := 0.0
var _last_rx_ms := 0
var started := false
var last_result: Array = []
# Lobby vote (what the server last told us)
var track_votes := {}              # "track index" -> votes
var lap_votes := {}                # "laps" -> votes
var tracks_ok: Array = []          # track indices this server can run
# My own vote, kept between matches. -1 / 0 = no preference.
var my_vote_track := -1
var my_vote_laps := 0
var _ping_acc := 0.0
var my_ready := false
var room_code := ""                # private room code ("" = public room). Kept after leaving, for rematch.
var room_no := 0
var board_on := true                # false: the server ranks us but is not set up to save results
var auth := ""                     # wallet sign-in as the server saw it: ok / no_token / server_off / bad / expired ("" = old server)
var online := 0                    # players on the whole server
var _want_room := ""
var _want_create := false
var rtt_ms := -1                   # round trip to the server (ms), -1 = not measured yet

var _ws: WebSocketPeer
var _opened := false
var _age := 0.0
var _url := ""
var _retry_in := -1.0               # free hosts sleep: keep retrying for up to WAKE_TIME
const WAKE_TIME := 75.0
var waking := false                 # true while we wait for a sleeping server to start
var _hello_name := "RACER"

func is_open() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _opened

## Accepts a few common typos/variants (https://, http://, or no scheme at all)
## and corrects them to ws:// or wss://, since a wrong scheme otherwise fails silently.
static func _fix_scheme(raw: String) -> String:
	var url := raw.strip_edges()
	if url.begins_with("wss://") or url.begins_with("ws://"):
		return url
	if url.begins_with("https://"):
		return "wss://" + url.substr(8)
	if url.begins_with("http://"):
		return "ws://" + url.substr(7)
	if url == "":
		return url
	# No scheme given (e.g. "solar-kart-server.onrender.com") -> assume secure hosted server.
	return "wss://" + url

## room: join a private room by code. create: open a new private room.
## Neither = quick match (public room).
func join(url: String, player_name: String, ticket := "", room := "", create := false) -> Error:
	leave()
	_want_room = NetProto.clean_code(room)
	_want_create = create
	_hello_name = NetProto.clean_name(player_name)
	my_name = _hello_name
	url = _fix_scheme(url)
	_url = url
	_ws = WebSocketPeer.new()
	var err := _ws.connect_to_url(url)
	if err != OK:
		_ws = null
		return err
	_no_delay(_ws)
	_opened = false
	_age = 0.0
	_ping_acc = NetProto.PING_EVERY - 0.5   # measure ping right after joining
	my_ready = false
	rtt_ms = -1
	_retry_in = -1.0
	waking = false
	started = false
	last_result = []
	_ticket = ticket
	my_key = ""
	resuming = false
	loaded_sent = false
	go_at_ms = 0
	_last_rx_ms = Time.get_ticks_msec()
	return OK

var _ticket := ""

func leave() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send_text(NetProto.encode({"t": "bye"}))
			_ws.poll()
			_ws.close(NetProto.CLOSE_LEFT, "bye")   # the close code says "left" even if the bye is lost
		_ws = null
	_opened = false
	_url = ""
	_retry_in = -1.0
	waking = false
	resuming = false
	my_key = ""
	my_id = -1
	my_slot = -1
	players = []
	starts_in = -1.0
	started = false

## Pick a track (index into NetProto.TRACK_SCENES, -1 = any) and laps (0 = any).
func send_vote(track_idx: int, lap_count: int) -> void:
	my_vote_track = track_idx
	my_vote_laps = lap_count
	if is_open():
		_ws.send_text(NetProto.encode({"t": "vote", "track": track_idx, "laps": lap_count}))

## READY in the lobby: when everyone is ready the countdown drops to 3 s.
func send_ready(on: bool) -> void:
	my_ready = on
	if is_open():
		_ws.send_text(NetProto.encode({"t": "ready", "on": on}))

## The track is loaded and the kart is on the grid. The server starts the shared
## countdown once every player has sent this (or after NetProto.LOAD_TIMEOUT).
func send_loaded() -> void:
	loaded_sent = true
	if is_open():
		_ws.send_text(NetProto.encode({"t": "loaded"}))

## sim_t: the sender's own simulation clock (seconds) for this sample. Other
## players replay our kart on THIS clock, so uneven network / server timing
## never shows up as stutter on their screen.
## Our equipped kart / skin / trail / glow, for the other players' screens.
static func _my_look() -> Dictionary:
	var out := {}
	for k in NetProto.LOOK_KEYS:
		var v := str(PlayerData.equipped.get(k, ""))
		if v != "" and PlayerData.is_owned(v):
			out[k] = v
	return out

## The kart we race with and its upgrade levels [speed, accel, nitro, handling]. The race
## server checks them against what the wallet really bought (web/api/inventory.js).
static func _my_kit() -> Dictionary:
	var kart := str(PlayerData.equipped.get("kart", "red_fury"))
	return {"kart": kart, "up": PlayerData.upgrade_levels(kart).duplicate()}

## grabbed: pickups so far this match (the website pays SGA for them, server-capped).
func send_state(pos: Vector3, yaw: float, speed: float, sim_t := -1.0, grabbed := -1) -> void:
	if not is_open():
		return
	var d := {
		"t": "s",
		"p": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
		"y": snappedf(yaw, 0.001),
		"v": snappedf(speed, 0.1),
	}
	if sim_t >= 0.0:
		d["c"] = snappedf(sim_t, 0.001)
	if grabbed >= 0:
		d["g"] = grabbed
	_ws.send_text(NetProto.encode(d))

func _process(delta: float) -> void:
	if _retry_in >= 0.0:
		_age += delta
		_retry_in -= delta
		if resuming:
			_resume_left -= delta
			if _resume_left <= 0.0:
				_fail_resume("Connection lost.")
				return
		if _retry_in < 0.0 and _url != "":
			if resuming:
				_age = 0.0                  # each resume attempt gets its own 5 s
			_ws = WebSocketPeer.new()
			if _ws.connect_to_url(_url) != OK:
				_ws = null
				if resuming:
					_retry_in = 1.5
				else:
					_give_up()
			else:
				_no_delay(_ws)
		return
	if _ws == null:
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_age += delta
			if resuming:
				_resume_left -= delta
				if _resume_left <= 0.0:
					_fail_resume("Connection lost.")
				elif _age > 5.0:            # this attempt hangs: try a fresh one
					_ws = null
					_retry_in = 0.5
				return
			if _age > 6.0:
				waking = true
			if _age > WAKE_TIME:
				_give_up()
		WebSocketPeer.STATE_OPEN:
			if not _opened:
				_opened = true
				_last_rx_ms = Time.get_ticks_msec()
				var hello := {"t": "hello", "ver": NetProto.VERSION,
					"name": _hello_name, "ticket": _ticket, "room": _want_room, "create": _want_create,
					"auth": PlayerData.session_token,     # wallet sign-in: ranked on the leaderboard
					"look": _my_look(),                   # what the others see us drive
					"kit": _my_kit()}                     # upgrade levels: the race server checks them
				if resuming:
					hello["resume"] = my_key
				_ws.send_text(NetProto.encode(hello))
				_want_create = false        # a reconnect must not open a second room
				if not resuming:
					connected.emit()
			_ping_acc += delta
			if _ping_acc >= NetProto.PING_EVERY:
				_ping_acc = 0.0
				_ws.send_text(NetProto.encode({"t": "ping", "c": Time.get_ticks_msec()}))   # keep-alive + ping
			while _ws != null and _ws.get_available_packet_count() > 0:
				_last_rx_ms = Time.get_ticks_msec()
				var msg := NetProto.decode(_ws.get_packet().get_string_from_utf8())
				if not msg.is_empty():
					_handle(msg)
					received.emit(msg)
			# A connection can die without closing (phone switches network, router drop).
			# Mid-race the server talks 20x a second: silence means it's gone, so resume.
			if _ws != null and started and go_at_ms > 0 and not resuming \
					and Time.get_ticks_msec() - _last_rx_ms > int(NetProto.SERVER_SILENT * 1000.0):
				_ws = null
				_opened = false
				_start_resume()
		WebSocketPeer.STATE_CLOSED:
			var was_open := _opened
			_ws = null
			_opened = false
			if resuming:
				_retry_in = 1.5            # keep trying until the resume window runs out
				return
			if was_open and started and my_key != "" and _url != "":
				_start_resume()
				return
			if not was_open and _url != "" and _age < WAKE_TIME:
				waking = _age > 2.0
				_retry_in = 3.0            # a sleeping free server answers after ~1 min
				return
			closed.emit("Connection lost." if was_open else "Could not reach the server.")

## Send small packets right away instead of letting TCP bundle them (Nagle's
## algorithm adds up to ~40-200 ms on some systems). Browsers do this themselves.
static func _no_delay(ws: WebSocketPeer) -> void:
	if ws != null and not OS.has_feature("web"):
		ws.set_no_delay(true)

## Lost the server during a match: reconnect and rejoin the same race.
func _start_resume() -> void:
	if resuming:
		return
	resuming = true
	_resume_left = NetProto.RESUME_WINDOW - 5.0
	_retry_in = 0.3
	_age = 0.0
	print("[net] connection lost mid-match: reconnecting...")
	reconnecting.emit()

func _fail_resume(reason: String) -> void:
	resuming = false
	_ws = null
	_opened = false
	_url = ""
	_retry_in = -1.0
	closed.emit(reason)

func _give_up() -> void:
	_ws = null
	_url = ""
	_retry_in = -1.0
	waking = false
	closed.emit("Could not reach the server.")

func _handle(msg: Dictionary) -> void:
	match String(msg.get("t", "")):
		"busy":
			if resuming:
				_fail_resume(String(msg.get("why", "Connection lost.")))
		"resumed":
			resuming = false
			my_id = int(msg.get("id", my_id))
			my_slot = int(msg.get("slot", my_slot))
			track = String(msg.get("track", track))
			laps = int(msg.get("laps", laps))
			var go_in := float(msg.get("go_in", 999.0))
			if go_in < 900.0:
				go_at_ms = Time.get_ticks_msec() + int(go_in * 1000.0)
			if loaded_sent:
				send_loaded()               # the server may still be waiting for us
			if String(msg.get("phase", "")) == "done":
				last_result = msg.get("order", [])
			print("[net] back in the match (%s)" % String(msg.get("phase", "")))
			reconnected.emit()
		"welcome":
			my_id = int(msg.get("id", -1))
			my_key = String(msg.get("key", ""))
			my_slot = int(msg.get("slot", 0))
			track = String(msg.get("track", ""))
			laps = int(msg.get("laps", 3))
			min_players = int(msg.get("min", 2))
			players = msg.get("players", [])
			tracks_ok = _ints(msg.get("tracks", []))
			room_code = String(msg.get("room", ""))
			room_no = int(msg.get("room_no", 0))
			auth = String(msg.get("auth", ""))
			board_on = bool(msg.get("board", true))
			_want_room = room_code
			track_votes = {}
			lap_votes = {}
			if my_vote_track >= 0 or my_vote_laps > 0:
				send_vote(my_vote_track, my_vote_laps)   # re-send my pick for this match
		"lobby":
			players = msg.get("players", [])
			starts_in = float(msg.get("starts_in", -1.0))
			min_players = int(msg.get("min", min_players))
			track = String(msg.get("track", track))
			laps = int(msg.get("laps", laps))
			track_votes = msg.get("track_votes", {})
			lap_votes = msg.get("lap_votes", {})
			tracks_ok = _ints(msg.get("tracks", tracks_ok))
			online = int(msg.get("online", online))
		"start":
			players = msg.get("players", [])
			track = String(msg.get("track", track))
			laps = int(msg.get("laps", laps))
			go_at_ms = 0                    # set by "go" once everyone has loaded
			loaded_sent = false
			loading_ready = 0
			loading_total = players.size()
			loaded_ids = []
			away_ids = []
			load_deadline_ms = Time.get_ticks_msec() + int(float(msg.get("load_max", NetProto.LOAD_TIMEOUT)) * 1000.0)
			started = true
		"loading":
			loading_ready = int(msg.get("ready", 0))
			loading_total = int(msg.get("total", loading_total))
			loaded_ids = _ints(msg.get("ids", []))
			away_ids = _ints(msg.get("away", []))
			load_deadline_ms = Time.get_ticks_msec() + int(float(msg.get("left", 0.0)) * 1000.0)
		"go":
			# Everyone gets this at (almost) the same moment. Half the round trip is
			# already gone by the time it arrives, so start that much sooner.
			var lag := clampi(rtt_ms / 2, 0, 300) if rtt_ms > 0 else 0
			go_at_ms = Time.get_ticks_msec() + int(float(msg.get("in", NetProto.GO_DELAY)) * 1000.0) - lag
		"result":
			last_result = msg.get("order", [])
			my_ready = false
		"pong":
			rtt_ms = Time.get_ticks_msec() - int(msg.get("c", Time.get_ticks_msec()))

static func _ints(a: Variant) -> Array:
	var out: Array = []
	if a is Array:
		for v in a:
			out.append(int(v))
	return out
