class_name OnlineScreen
extends Control

## Competitive = online match against real players (up to 6).
## Shows the match rules up front, finds a match, fills the 6 grid slots as
## players join, counts down and hands over to the race.
## Phase 2: test season - no entry fee and no prizes yet (Phase 4 adds the
## entry ticket + fixed treasury prizes; the rules text is already final).

signal navigate(screen: String)
signal toast(text: String)
signal start_race(scene_path: String)

const THEME := "res://Game/UI/SolarKartTheme.tres"
const CFG := "user://online.cfg"        # remembers the server address

enum State { IDLE, CONNECTING, LOBBY, STARTING }

static var server_url := NetProto.PUBLIC_URL if NetProto.PUBLIC_URL != "" else NetProto.DEFAULT_URL

var _net: NetClient
var _state := State.IDLE
var _slots: Array = []            # [{panel, num, name, tag}]
var _status: Label
var _sub: Label
var _main_btn: Button
var _pad_btn: Button
var _url: LineEdit
var _count: Label
var _track_art: TextureRect
var _track_name: Label
var _track_info: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(THEME):
		theme = load(THEME)
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		server_url = String(cfg.get_value("online", "server", server_url))
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--server="):
			server_url = s.substr(9)
	_build()
	_net = NetClient.shared(get_tree())
	_net.received.connect(_on_msg)
	_net.closed.connect(_on_closed)
	_net.connected.connect(_on_connected)
	Input.joy_connection_changed.connect(_on_joy_changed)
	_set_state(State.IDLE)

func _on_connected() -> void:
	if _state == State.CONNECTING:
		_status.text = "JOINING..."

func _on_joy_changed(_device: int, _connected: bool) -> void:
	_show_pad()

func on_enter() -> void:
	PadNav.ensure_actions()
	PadSlot.apply()
	_show_pad()
	if not _net.is_open():
		_set_state(State.IDLE)

func on_back() -> void:
	if _state == State.STARTING:
		return
	if _state != State.IDLE:
		_leave()
		return
	navigate.emit("mode")

# ------------------------------------------------------------------ layout
func _build() -> void:
	var back := Button.new()
	back.icon = UIKit.tex("ico_back")
	back.expand_icon = true
	back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.tooltip_text = "Back"
	back.position = Vector2(36, 28)
	back.size = Vector2(120, 96)
	back.pressed.connect(on_back)
	add_child(back)

	var title := UIKit.label("ONLINE MATCH", 52, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -400
	title.offset_right = 400
	title.offset_top = 36
	title.offset_bottom = 110
	add_child(title)

	var main := UIKit.hbox(36, BoxContainer.ALIGNMENT_CENTER)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main.offset_left = 110
	main.offset_right = -110
	main.offset_top = 150
	main.offset_bottom = -50
	add_child(main)
	main.add_child(_build_rules())
	main.add_child(_build_lobby())

func _build_rules() -> Control:
	var card := UIKit.panel(&"CardGold")
	card.custom_minimum_size = Vector2(760, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(14)
	card.add_child(col)
	_track_art = UIKit.art("track_downtown", Vector2(0, 230))
	_track_art.size_flags_vertical = Control.SIZE_FILL
	col.add_child(_track_art)
	_track_name = UIKit.label("TRACK: SET BY THE SERVER", 36, &"GoldLabel")
	col.add_child(_track_name)
	_track_info = UIKit.label("UP TO 6 PLAYERS  •  REAL PLAYERS ONLY", 24, &"CyanLabel")
	col.add_child(_track_info)
	col.add_child(UIKit.spacer(0, 4))
	for r in [
		["ico_kart", "SAME KART STATS FOR EVERYONE", "Your paint and trail are yours. Speed and handling are equal."],
		["ico_trophy", "TOP 3 WIN FIXED SGA PRIZES", "Paid by the SGA treasury, never from other players' entries."],
		["ico_flag", "THE SERVER DECIDES THE RESULT", "Laps and finishing order are checked on the server."],
		["ico_check", "LEAVE BEFORE THE START FOR FREE", "Quitting during the race earns nothing."],
	]:
		var row := UIKit.hbox(16)
		row.add_child(UIKit.icon(r[0], 52))
		var t := UIKit.vbox(2)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(UIKit.label(r[1], 26))
		t.add_child(UIKit.body(r[2], 20))
		row.add_child(t)
		col.add_child(row)
	col.add_child(UIKit.spacer(0, 0, true))
	var pill := UIKit.value_pill("ico_info", "TEST SEASON  •  NO ENTRY FEE  •  NO PRIZES YET", 22, UIKit.CYAN)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(pill)
	return card

func _build_lobby() -> Control:
	var card := UIKit.panel()
	card.custom_minimum_size = Vector2(800, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(12)
	card.add_child(col)
	var head := UIKit.hbox(12)
	head.add_child(UIKit.icon("ico_friends", 48))
	head.add_child(UIKit.label("PLAYERS", 36, &"TitleLabel"))
	head.add_child(UIKit.spacer(0, 0, true))
	_count = UIKit.label("0 / %d" % NetProto.MAX_PLAYERS, 32, &"GoldLabel")
	head.add_child(_count)
	col.add_child(head)
	for i in NetProto.MAX_PLAYERS:
		var p := UIKit.panel(&"Row")
		p.custom_minimum_size = Vector2(0, 64)
		var row := UIKit.hbox(16)
		var num := UIKit.label(str(i + 1), 28, &"CyanLabel", HORIZONTAL_ALIGNMENT_CENTER)
		num.custom_minimum_size = Vector2(48, 0)
		row.add_child(num)
		var nm := UIKit.label("", 28)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		var tag := UIKit.colored("", 22, UIKit.GOLD)
		row.add_child(tag)
		p.add_child(row)
		col.add_child(p)
		_slots.append({"panel": p, "name": nm, "tag": tag})
	col.add_child(UIKit.spacer(0, 0, true))
	_status = UIKit.label("", 34, &"GoldLabel", HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_status)
	_sub = UIKit.body("", 20)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_sub)
	_main_btn = UIKit.button("FIND MATCH", &"GoldButton", "ico_globe", 34)
	_main_btn.custom_minimum_size = Vector2(0, 96)
	_main_btn.pressed.connect(_on_main)
	col.add_child(_main_btn)
	var opts := UIKit.hbox(12)
	_pad_btn = UIKit.button("", &"", "ico_gamepad", 20)
	_pad_btn.custom_minimum_size = Vector2(0, 56)
	_pad_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pad_btn.tooltip_text = "Which controller this window uses (two players on one PC)"
	_pad_btn.pressed.connect(_cycle_pad)
	opts.add_child(_pad_btn)
	_url = LineEdit.new()
	_url.text = server_url
	_url.custom_minimum_size = Vector2(300, 56)
	_url.add_theme_font_size_override("font_size", 20)
	_url.tooltip_text = "Server address"
	_url.text_changed.connect(func(t: String): server_url = t.strip_edges())
	opts.add_child(_url)
	col.add_child(opts)
	return card

# ------------------------------------------------------------------ flow
func _on_main() -> void:
	match _state:
		State.IDLE:
			_join()
		State.CONNECTING, State.LOBBY:
			_leave()

func _join() -> void:
	PlayerData.ensure_loaded()
	var cfg := ConfigFile.new()
	cfg.set_value("online", "server", server_url)
	cfg.save(CFG)
	var err := _net.join(server_url, PlayerData.player_name)
	if err != OK:
		toast.emit("BAD SERVER ADDRESS")
		return
	_set_state(State.CONNECTING)

func _leave() -> void:
	_net.leave()
	_set_state(State.IDLE)

func _on_closed(reason: String) -> void:
	if _state == State.STARTING:
		return
	if _state != State.IDLE:
		toast.emit(reason.to_upper())
	_set_state(State.IDLE)

func _on_msg(msg: Dictionary) -> void:
	if not is_visible_in_tree() and _state == State.IDLE:
		return
	match String(msg.get("t", "")):
		"busy":
			toast.emit(String(msg.get("why", "SERVER IS BUSY")).to_upper())
			_net.leave()
			_set_state(State.IDLE)
		"welcome", "lobby":
			if _state != State.STARTING:
				_set_state(State.LOBBY)
		"start":
			_begin_race()

func _begin_race() -> void:
	_set_state(State.STARTING)
	GameSession.configured = true
	GameSession.mode = "competitive"
	GameSession.track_scene = _net.track
	GameSession.laps = _net.laps
	GameSession.opponents = 0
	GameSession.online = true
	start_race.emit(_net.track)

func _set_state(s: State) -> void:
	_state = s
	_url.editable = s == State.IDLE
	_main_btn.disabled = s == State.STARTING
	match s:
		State.IDLE:
			_main_btn.text = "FIND MATCH"
			_main_btn.theme_type_variation = &"GoldButton"
			_status.text = "READY TO RACE?"
			_sub.text = "Join a match. It starts when enough players are in."
		State.CONNECTING:
			_main_btn.text = "CANCEL"
			_main_btn.theme_type_variation = &"RedButton"
			_status.text = "CONNECTING..."
			_sub.text = ""
		State.LOBBY:
			_main_btn.text = "LEAVE MATCH"
			_main_btn.theme_type_variation = &"RedButton"
			_sub.text = "Leaving before the start costs nothing."
		State.STARTING:
			_main_btn.text = "GET READY!"
			_main_btn.theme_type_variation = &"GreenButton"
			_status.text = "MATCH STARTING"
			_sub.text = ""
	_refresh()

func _refresh() -> void:
	var players: Array = _net.players if _net != null and _state != State.IDLE else []
	var by_slot := {}
	for p in players:
		if p is Dictionary:
			by_slot[int(p.get("slot", 0))] = p
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		var p: Variant = by_slot.get(i)
		var me := p != null and int(p.get("id", -1)) == _net.my_id
		(s["name"] as Label).text = String(p.get("name", "?")) if p != null else "WAITING..."
		(s["name"] as Label).modulate = Color.WHITE if p != null else Color(1, 1, 1, 0.35)
		(s["tag"] as Label).text = "YOU" if me else ""
		var want: StringName = &"CardGold" if me else &"Row"
		if (s["panel"] as PanelContainer).theme_type_variation != want:
			(s["panel"] as PanelContainer).theme_type_variation = want
	_count.text = "%d / %d" % [players.size(), NetProto.MAX_PLAYERS]
	if _state == State.LOBBY:
		if _net.starts_in >= 0.0:
			_status.text = "STARTING IN %d" % ceili(_net.starts_in)
		else:
			_status.text = "WAITING FOR PLAYERS  %d / %d" % [players.size(), _net.min_players]
	if _net != null and _net.track != "":
		var key := _net.track.get_file().get_basename().to_lower().replace("track", "")
		var art := UIKit.tex("track_" + key)
		if art != null:
			_track_art.texture = art
		_track_name.text = key.to_upper() + " CIRCUIT" if key != "" else "TRACK"
		_track_info.text = "%d LAPS  •  UP TO %d PLAYERS  •  REAL PLAYERS ONLY" % [_net.laps, NetProto.MAX_PLAYERS]

func _process(_delta: float) -> void:
	if _state == State.LOBBY and visible:
		_refresh()
	elif _state == State.CONNECTING and visible and _net.waking:
		_status.text = "WAKING UP THE SERVER..."
		_sub.text = "The free test server sleeps when nobody plays. This can take up to a minute."

# ------------------------------------------------------------------ controller (two players on one PC)
## Only the window you clicked claims the pad you press a button on.
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventJoypadButton and event.pressed):
		return
	if not get_window().has_focus() or PadSlot.device == event.device:
		return
	var was_any := PadSlot.device == PadSlot.ANY
	PadSlot.set_device(event.device)
	_show_pad()
	if not was_any:
		get_viewport().set_input_as_handled()   # switching pads: this press doesn't click anything

func _cycle_pad() -> void:
	var order: Array = [PadSlot.ANY]
	order.append_array(Input.get_connected_joypads())
	order.append(PadSlot.KEYBOARD)
	var i := order.find(PadSlot.device)
	PadSlot.set_device(order[(i + 1) % order.size()])
	_show_pad()

func _show_pad() -> void:
	if _pad_btn != null:
		_pad_btn.text = "CONTROLLER: " + PadSlot.label()
