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

func join(url: String, player_name: String, ticket := "") -> Error:
	leave()
	_hello_name = NetProto.clean_name(player_name)
	my_name = _hello_name
	_url = url
	_ws = WebSocketPeer.new()
	var err := _ws.connect_to_url(url)
	if err != OK:
		_ws = null
		return err
	_opened = false
	_age = 0.0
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

func send_state(pos: Vector3, yaw: float, speed: float) -> void:
	if not is_open():
		return
	_ws.send_text(NetProto.encode({
		"t": "s",
		"p": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
		"y": snappedf(yaw, 0.001),
		"v": snappedf(speed, 0.1),
	}))

func _process(delta: float) -> void:
	if _retry_in >= 0.0:
		_age += delta
		_retry_in -= delta
		if _retry_in < 0.0 and _url != "":
			_ws = WebSocketPeer.new()
			if _ws.connect_to_url(_url) != OK:
				_ws = null
				_give_up()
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
					"name": _hello_name, "ticket": _ticket}))
				connected.emit()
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
		"lobby":
			players = msg.get("players", [])
			starts_in = float(msg.get("starts_in", -1.0))
			min_players = int(msg.get("min", min_players))
		"start":
			players = msg.get("players", [])
			track = String(msg.get("track", track))
			laps = int(msg.get("laps", laps))
			go_at_ms = Time.get_ticks_msec() + int(float(msg.get("in", 8.0)) * 1000.0)
			started = true
		"result":
			last_result = msg.get("order", [])
