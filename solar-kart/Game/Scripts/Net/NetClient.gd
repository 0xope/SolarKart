class_name NetClient
extends Node

## The game's single connection to the race server. It lives on the scene-tree
## root, so it survives the change from the lobby scene to the track scene.
## Use NetClient.shared(get_tree()) from anywhere.

signal connected
signal closed(reason: String)
signal received(msg: Dictionary)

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
var go_at_ms := 0                  # local clock time when controls switch on (set by "start")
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
	return OK

var _ticket := ""

func leave() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send_text(NetProto.encode({"t": "bye"}))
			_ws.poll()
			_ws.close(1000)
		_ws = null
	_opened = false
	_url = ""
	_retry_in = -1.0
	waking = false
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

## sim_t: the sender's own simulation clock (seconds) for this sample. Other
## players replay our kart on THIS clock, so uneven network / server timing
## never shows up as stutter on their screen.
func send_state(pos: Vector3, yaw: float, speed: float, sim_t := -1.0) -> void:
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
	_ws.send_text(NetProto.encode(d))

func _process(delta: float) -> void:
	if _retry_in >= 0.0:
		_age += delta
		_retry_in -= delta
		if _retry_in < 0.0 and _url != "":
			_ws = WebSocketPeer.new()
			if _ws.connect_to_url(_url) != OK:
				_ws = null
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
			if _age > 6.0:
				waking = true
			if _age > WAKE_TIME:
				_give_up()
		WebSocketPeer.STATE_OPEN:
			if not _opened:
				_opened = true
				_ws.send_text(NetProto.encode({"t": "hello", "ver": NetProto.VERSION,
					"name": _hello_name, "ticket": _ticket, "room": _want_room, "create": _want_create}))
				_want_create = false        # a reconnect must not open a second room
				connected.emit()
			_ping_acc += delta
			if _ping_acc >= NetProto.PING_EVERY:
				_ping_acc = 0.0
				_ws.send_text(NetProto.encode({"t": "ping", "c": Time.get_ticks_msec()}))   # keep-alive + ping
			while _ws != null and _ws.get_available_packet_count() > 0:
				var msg := NetProto.decode(_ws.get_packet().get_string_from_utf8())
				if not msg.is_empty():
					_handle(msg)
					received.emit(msg)
		WebSocketPeer.STATE_CLOSED:
			var was_open := _opened
			_ws = null
			_opened = false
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

func _give_up() -> void:
	_ws = null
	_url = ""
	_retry_in = -1.0
	waking = false
	closed.emit("Could not reach the server.")

func _handle(msg: Dictionary) -> void:
	match String(msg.get("t", "")):
		"welcome":
			my_id = int(msg.get("id", -1))
			my_slot = int(msg.get("slot", 0))
			track = String(msg.get("track", ""))
			laps = int(msg.get("laps", 3))
			min_players = int(msg.get("min", 2))
			players = msg.get("players", [])
			tracks_ok = _ints(msg.get("tracks", []))
			room_code = String(msg.get("room", ""))
			room_no = int(msg.get("room_no", 0))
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
			go_at_ms = Time.get_ticks_msec() + int(float(msg.get("in", 8.0)) * 1000.0)
			started = true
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
