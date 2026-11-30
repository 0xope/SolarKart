extends Control

## Phase-1 test screen: type a name + server address, join, wait for the match
## to fill, race. (Phase 2 replaces this with the real styled lobby.)

const DEFAULT_URL := "ws://127.0.0.1:9080"
const MENU := "res://Game/Scenes/Menus/MenuFlow.tscn"

var _net: NetClient
var _name_edit: LineEdit
var _url_edit: LineEdit
var _join_btn: Button
var _status: Label
var _roster: Label
var _pad_btn: Button
#
#& "C:\Users\lopey\Downloads\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe" --headless --path "C:\Users\lopey\Documents\FreelanceGithub\SGA\Solar-Kart\solar-kart" res://Game/Scenes/Net/OnlineServer.tscn -- --port=9080 --min=2 --wait=10
func _ready() -> void:
	GameSession.online = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("14182b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(640, 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	box.add_child(_title("ONLINE RACE  (TEST LOBBY)"))
	_name_edit = _edit(box, "YOUR NAME", "RACER%d" % (randi() % 90 + 10))
	_url_edit = _edit(box, "SERVER", DEFAULT_URL)
	var pc := Label.new()
	pc.text = "CONTROLLER  (click this window, then press any button on your pad)"
	box.add_child(pc)
	_pad_btn = Button.new()
	_pad_btn.custom_minimum_size = Vector2(0, 52)
	_pad_btn.focus_mode = Control.FOCUS_NONE
	_pad_btn.pressed.connect(_cycle_pad)
	box.add_child(_pad_btn)
	_join_btn = Button.new()
	_join_btn.text = "JOIN"
	_join_btn.custom_minimum_size = Vector2(0, 64)
	_join_btn.pressed.connect(_on_join)
	box.add_child(_join_btn)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 28)
	_status.text = "Enter a name and join."
	box.add_child(_status)
	_roster = Label.new()
	_roster.add_theme_font_size_override("font_size", 26)
	box.add_child(_roster)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(0, 56)
	back.pressed.connect(_on_back)
	box.add_child(back)
	PadNav.ensure_actions()
	PadSlot.apply()
	_show_pad()
	Input.joy_connection_changed.connect(func(_d, _c): _show_pad())
	_net = NetClient.shared(get_tree())
	_net.received.connect(_on_msg)
	_net.closed.connect(_on_closed)

# --- controller --------------------------------------------------------------

## Only the window you clicked (focused) claims the pad you press a button on.
func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton and event.pressed):
		return
	if not get_window().has_focus():
		return
	if PadSlot.device == event.device:
		return
	PadSlot.set_device(event.device)
	_show_pad()
	get_viewport().set_input_as_handled()   # the claiming press doesn't also click a button

## Mouse: ANY -> PAD 1 -> PAD 2 ... -> KEYBOARD ONLY -> ANY
func _cycle_pad() -> void:
	var order: Array = [PadSlot.ANY]
	order.append_array(Input.get_connected_joypads())
	order.append(PadSlot.KEYBOARD)
	var i := order.find(PadSlot.device)
	PadSlot.set_device(order[(i + 1) % order.size()])
	_show_pad()

func _show_pad() -> void:
	if _pad_btn != null:
		_pad_btn.text = PadSlot.label()

func _title(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 44)
	return l

func _edit(parent: Control, caption: String, value: String) -> LineEdit:
	var c := Label.new()
	c.text = caption
	parent.add_child(c)
	var e := LineEdit.new()
	e.text = value
	e.custom_minimum_size = Vector2(0, 52)
	e.add_theme_font_size_override("font_size", 28)
	parent.add_child(e)
	return e

func _on_join() -> void:
	_join_btn.disabled = true
	_status.text = "Connecting..."
	var err := _net.join(_url_edit.text.strip_edges(), _name_edit.text)
	if err != OK:
		_status.text = "Bad server address."
		_join_btn.disabled = false

func _on_closed(reason: String) -> void:
	_status.text = reason
	_roster.text = ""
	_join_btn.disabled = false

func _on_msg(msg: Dictionary) -> void:
	match String(msg.get("t", "")):
		"busy":
			_status.text = String(msg.get("why", "Server is busy."))
			_join_btn.disabled = false
		"welcome", "lobby":
			_show_lobby()
		"start":
			_begin_race()

func _show_lobby() -> void:
	var lines: Array = []
	for p in _net.players:
		lines.append("%d.  %s%s" % [int(p.get("slot", 0)) + 1, String(p.get("name", "?")),
			"   (you)" if int(p.get("id", -1)) == _net.my_id else ""])
	_roster.text = "\n".join(lines)
	if _net.starts_in >= 0.0:
		_status.text = "Race starts in %d s  (%d players)" % [ceili(_net.starts_in), _net.players.size()]
	else:
		_status.text = "Waiting for players... %d / %d needed" % [_net.players.size(), _net.min_players]

func _begin_race() -> void:
	GameSession.configured = true
	GameSession.mode = "competitive"
	GameSession.track_scene = _net.track
	GameSession.laps = _net.laps
	GameSession.opponents = 0
	GameSession.online = true
	get_tree().change_scene_to_file(_net.track)

func _on_back() -> void:
	_net.leave()
	get_tree().change_scene_to_file(MENU)
