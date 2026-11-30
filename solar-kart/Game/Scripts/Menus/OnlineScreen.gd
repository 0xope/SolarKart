class_name OnlineScreen
extends Control

## Competitive = online match against real players (up to 6).
## Left: track + laps vote, styled like the Free Race track screen (postcard,
## live pixel map, thumbnails, laps row). Most votes wins; a tie goes to the
## pick of whoever joined first. Your pick is remembered between matches.
## Right: the 6 grid slots (name, vote, ready), status, FIND MATCH / READY /
## LEAVE, private rooms (CREATE ROOM / JOIN with a code), controller, ping, rules.
## FIND MATCH = quick match: the server puts you in the fullest public lobby.
## Phase 2: test season - no entry fee and no prizes yet (Phase 4 adds the
## entry ticket + fixed treasury prizes; the rules text is already final).

signal navigate(screen: String)
signal toast(text: String)
signal start_race(scene_path: String)

const THEME := "res://Game/UI/SolarKartTheme.tres"
const PIX := "res://Game/UI/Pixel/"
const CFG := "user://online.cfg"        # server address, your vote, rules seen
const TRACK_SCREEN := "res://Game/Scripts/Menus/TrackScreen.gd"
const MINIMAP := "res://Game/Scripts/Menus/TrackMinimap.gd"
const RULES := [
	["ico_kart", "SAME KART STATS FOR EVERYONE", "Your paint and trail are yours. Speed and handling are equal."],
	["ico_trophy", "TOP 3 WIN FIXED SGA PRIZES", "Paid by the SGA treasury, never from other players' entries."],
	["ico_flag", "THE SERVER DECIDES THE RESULT", "Laps and finishing order are checked on the server."],
	["ico_check", "LEAVE BEFORE THE START FOR FREE", "Quitting during the race earns nothing."],
	["ico_friends", "TRACK AND LAPS BY VOTE", "Most votes wins. A tie goes to the pick of whoever joined first."],
	["ico_globe", "PRIVATE ROOMS ARE FOR FUN", "Race friends with a room code. Prizes only come from public matches."],
]

enum State { IDLE, CONNECTING, LOBBY, STARTING }

static var server_url := NetProto.PUBLIC_URL if NetProto.PUBLIC_URL != "" else NetProto.DEFAULT_URL

var _net: NetClient
var _state := State.IDLE
var _info: Array = []              # per NetProto.TRACK_SCENES index: Free Race track info (name, art, stars...)
var _vote_track := -1              # index into NetProto.TRACK_SCENES, -1 = any
var _vote_laps := 0                # 0 = any
var _modal: Control = null         # rules overlay (MenuFlow's pad reads this)
var _seen_rules := false

# vote card
var _postcard: TextureRect
var _pc_name: Label
var _pc_region: Label
var _pc_votes: Label
var _stars: HBoxContainer
var _map: Control
var _len_val: Label
var _corner_val: Label
var _thumbs: Array = []            # ANY + one Button per track, then the two laps arrows
var _laps_val: Label
var _laps_votes: Label
var _leading: Label

# lobby card
var _slots: Array = []             # [{panel, name, tag, ready}]
var _count: Label
var _status: Label
var _sub: Label
var _main_btn: Button
var _leave_btn: Button
var _pad_btn: Button
var _ping: Label
var _url: LineEdit
var _room_lbl: Label
var _room_row: HBoxContainer
var _code: LineEdit

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(THEME):
		theme = load(THEME)
	_load_track_info()
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		server_url = String(cfg.get_value("online", "server", server_url))
		_vote_track = int(cfg.get_value("online", "vote_track", -1))
		_vote_laps = int(cfg.get_value("online", "vote_laps", 0))
		_seen_rules = bool(cfg.get_value("online", "seen_rules", false))
	if _vote_track >= NetProto.TRACK_SCENES.size():
		_vote_track = -1
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--server="):
			server_url = s.substr(9)
	_build()
	_net = NetClient.shared(get_tree())
	_net.received.connect(_on_msg)
	_net.closed.connect(_on_closed)
	_net.connected.connect(_on_connected)
	_net.my_vote_track = _vote_track
	_net.my_vote_laps = _vote_laps
	Input.joy_connection_changed.connect(_on_joy_changed)
	_set_state(State.IDLE)

## Name / art / stars / length per track, taken from the Free Race track list.
func _load_track_info() -> void:
	var list: Array = []
	var scr: Variant = load(TRACK_SCREEN)
	if scr is Script:
		list = (scr as Script).get_script_constant_map().get("TRACKS", [])
	for path in NetProto.TRACK_SCENES:
		var found := {}
		for t in list:
			if t is Dictionary and String(t.get("scene", "")) == path:
				found = t
		if found.is_empty():
			found = {"name": NetProto.track_title(path), "region": "", "art": NetProto.track_key(path),
				"stars": 1, "length": "--", "corners": "--", "json": ""}
		_info.append(found)

func _on_connected() -> void:
	if _state == State.CONNECTING:
		_status.text = "JOINING..."

func _on_joy_changed(_device: int, _connected: bool) -> void:
	_show_pad()

func on_enter() -> void:
	PadNav.ensure_actions()
	PadSlot.apply()
	_show_pad()
	_set_state(State.LOBBY if _net.is_open() else State.IDLE)
	if GameSession.online_autojoin:          # NEXT MATCH on the results screen
		GameSession.online_autojoin = false
		if not _net.is_open():
			_join(_net.room_code)                # private room: back to the same friends
	elif not _seen_rules:
		_open_rules()

func on_back() -> void:
	if _modal != null:
		_close_rules()
		return
	if _state == State.STARTING:
		return
	if _state != State.IDLE:
		_leave()
		return
	navigate.emit("mode")

# ================================================================== layout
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
	main.offset_top = 140
	main.offset_bottom = -40
	add_child(main)
	main.add_child(_build_vote())
	main.add_child(_build_lobby())

# ------------------------------------------------------------------ vote card
func _build_vote() -> Control:
	var card := UIKit.panel(&"CardGold")
	card.custom_minimum_size = Vector2(820, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(12)
	card.add_child(col)

	var head := UIKit.hbox(12)
	head.add_child(UIKit.icon("ico_flag", 44))
	head.add_child(UIKit.label("VOTE: TRACK & LAPS", 34, &"TitleLabel"))
	head.add_child(UIKit.spacer(0, 0, true))
	_pc_votes = UIKit.colored("", 24, UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(_pc_votes)
	col.add_child(head)

	# Postcard with name / region / stars on top, like the Free Race screen.
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(0, 250)
	frame.clip_contents = true
	col.add_child(frame)
	_postcard = TextureRect.new()
	_postcard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_postcard.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_postcard.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(_postcard)
	var shade := ColorRect.new()
	shade.color = Color(0, 0.01, 0.06, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -96
	frame.add_child(shade)
	var over := UIKit.hbox(12)
	over.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	over.offset_left = 18
	over.offset_right = -18
	over.offset_top = -92
	over.offset_bottom = -6
	frame.add_child(over)
	var names := UIKit.vbox(0, BoxContainer.ALIGNMENT_CENTER)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pc_name = UIKit.label("", 40, &"GoldLabel")
	names.add_child(_pc_name)
	_pc_region = UIKit.colored("", 20, UIKit.CYAN)
	names.add_child(_pc_region)
	over.add_child(names)
	_stars = UIKit.hbox(4, BoxContainer.ALIGNMENT_CENTER)
	for i in 5:
		_stars.add_child(UIKit.icon("ico_star_off", 30))
	over.add_child(_stars)

	# Live map + stats
	var mid := UIKit.hbox(16)
	var map_panel := UIKit.panel(&"Row")
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map = Control.new()
	var ms: Variant = load(MINIMAP)
	if ms is Script:
		_map.set_script(ms)
	_map.custom_minimum_size = Vector2(0, 170)
	map_panel.add_child(_map)
	mid.add_child(map_panel)
	var stats := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	stats.custom_minimum_size = Vector2(240, 0)
	_len_val = _stat_row(stats, "LENGTH")
	_corner_val = _stat_row(stats, "CORNERS")
	mid.add_child(stats)
	col.add_child(mid)

	# Thumbnails: ANY + one per track, each with a vote badge.
	var thumbs := UIKit.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	var any := UIKit.button("ANY", &"", "", 24)
	any.custom_minimum_size = Vector2(104, 80)
	any.tooltip_text = "No preference: go with the others"
	any.pressed.connect(_pick_track.bind(-1))
	thumbs.add_child(any)
	_thumbs.append(any)
	for i in NetProto.TRACK_SCENES.size():
		var b := UIKit.button("", &"", "", 20)
		b.custom_minimum_size = Vector2(118, 80)
		var th := PIX + "thumb_%s.png" % String(_info[i].get("art", ""))
		if ResourceLoader.exists(th):
			b.icon = load(th)
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			b.text = NetProto.track_key(NetProto.TRACK_SCENES[i]).to_upper()
		b.tooltip_text = String(_info[i].get("name", ""))
		b.pressed.connect(_pick_track.bind(i))
		thumbs.add_child(b)
		_thumbs.append(b)
	col.add_child(thumbs)

	# LAPS  (2 VOTES)  [<] 3 [>]
	var lr := UIKit.hbox(14)
	lr.add_child(UIKit.label("LAPS", 30, &"BodyLabel"))
	_laps_votes = UIKit.colored("", 22, UIKit.DIM)
	_laps_votes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lr.add_child(_laps_votes)
	var lp := UIKit.button("<", &"", "", 34)
	lp.custom_minimum_size = Vector2(72, 72)
	lp.pressed.connect(_step_laps.bind(-1))
	lr.add_child(lp)
	_laps_val = UIKit.label("", 30, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_laps_val.custom_minimum_size = Vector2(150, 72)
	_laps_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lr.add_child(_laps_val)
	var ln := UIKit.button(">", &"GreenButton", "", 34)
	ln.custom_minimum_size = Vector2(72, 72)
	ln.pressed.connect(_step_laps.bind(1))
	lr.add_child(ln)
	col.add_child(lr)
	_thumbs.append(lp)        # kept in the list so they lock with the rest at the start
	_thumbs.append(ln)

	_leading = UIKit.label("", 26, &"GoldLabel", HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_leading)
	return card

func _stat_row(parent: Control, caption: String) -> Label:
	var row := UIKit.vbox(0)
	row.add_child(UIKit.colored(caption, 18, UIKit.DIM))
	var v := UIKit.label("--", 30, &"TitleLabel")
	row.add_child(v)
	parent.add_child(row)
	return v

# ------------------------------------------------------------------ lobby card
func _build_lobby() -> Control:
	var card := UIKit.panel()
	card.custom_minimum_size = Vector2(800, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(12)
	card.add_child(col)
	var head := UIKit.hbox(12)
	head.add_child(UIKit.icon("ico_friends", 44))
	head.add_child(UIKit.label("PLAYERS", 34, &"TitleLabel"))
	head.add_child(UIKit.spacer(0, 0, true))
	_count = UIKit.label("0 / %d" % NetProto.MAX_PLAYERS, 32, &"GoldLabel")
	head.add_child(_count)
	col.add_child(head)
	_room_lbl = UIKit.colored("", 20, UIKit.CYAN)
	col.add_child(_room_lbl)
	for i in NetProto.MAX_PLAYERS:
		var p := UIKit.panel(&"Row")
		p.custom_minimum_size = Vector2(0, 56)
		var row := UIKit.hbox(14)
		var num := UIKit.label(str(i + 1), 28, &"CyanLabel", HORIZONTAL_ALIGNMENT_CENTER)
		num.custom_minimum_size = Vector2(44, 0)
		row.add_child(num)
		var nm := UIKit.label("", 28)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		row.add_child(nm)
		var tag := UIKit.colored("", 20, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		row.add_child(tag)
		var rdy := UIKit.colored("", 22, UIKit.GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
		rdy.custom_minimum_size = Vector2(96, 0)
		row.add_child(rdy)
		p.add_child(row)
		col.add_child(p)
		_slots.append({"panel": p, "name": nm, "tag": tag, "ready": rdy})
	col.add_child(UIKit.spacer(0, 0, true))
	_status = UIKit.label("", 34, &"GoldLabel", HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_status)
	_sub = UIKit.body("", 20)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_sub)
	var btns := UIKit.hbox(12)
	_main_btn = UIKit.button("FIND MATCH", &"GoldButton", "ico_globe", 34)
	_main_btn.custom_minimum_size = Vector2(0, 92)
	_main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_btn.pressed.connect(_on_main)
	btns.add_child(_main_btn)
	_leave_btn = UIKit.button("LEAVE", &"RedButton", "", 28)
	_leave_btn.custom_minimum_size = Vector2(200, 92)
	_leave_btn.pressed.connect(_leave)
	btns.add_child(_leave_btn)
	col.add_child(btns)
	var opts := UIKit.hbox(10)
	_pad_btn = UIKit.button("", &"", "ico_gamepad", 18)
	_pad_btn.custom_minimum_size = Vector2(0, 54)
	_pad_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pad_btn.tooltip_text = "Which controller this window uses (two players on one PC)"
	_pad_btn.pressed.connect(_cycle_pad)
	opts.add_child(_pad_btn)
	var rules := UIKit.button("RULES", &"TabButton", "ico_info", 18)
	rules.custom_minimum_size = Vector2(150, 54)
	rules.pressed.connect(_open_rules)
	opts.add_child(rules)
	_ping = UIKit.colored("", 18, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_ping.custom_minimum_size = Vector2(120, 0)
	opts.add_child(_ping)
	col.add_child(opts)
	# Private rooms: [CODE] [JOIN ROOM] [CREATE ROOM]
	_room_row = UIKit.hbox(10)
	_code = LineEdit.new()
	_code.placeholder_text = "ROOM CODE"
	_code.max_length = NetProto.ROOM_CODE_LEN
	_code.custom_minimum_size = Vector2(190, 54)
	_code.add_theme_font_size_override("font_size", 24)
	_code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code.text_submitted.connect(func(_t: String): _join_code())
	_room_row.add_child(_code)
	var jb := UIKit.button("JOIN ROOM", &"", "ico_friends", 20)
	jb.custom_minimum_size = Vector2(0, 54)
	jb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jb.pressed.connect(_join_code)
	_room_row.add_child(jb)
	var cb := UIKit.button("CREATE ROOM", &"TabButton", "", 20)
	cb.custom_minimum_size = Vector2(0, 54)
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.tooltip_text = "Open a private room and share its code with friends"
	cb.pressed.connect(func(): _join("", true))
	_room_row.add_child(cb)
	col.add_child(_room_row)
	_url = LineEdit.new()
	_url.text = server_url
	_url.custom_minimum_size = Vector2(0, 46)
	_url.add_theme_font_size_override("font_size", 18)
	_url.tooltip_text = "Server address"
	_url.text_changed.connect(func(t: String): server_url = t.strip_edges())
	col.add_child(_url)
	return card

# ================================================================== vote
func _in_room() -> bool:
	return _net != null and _state != State.IDLE and _net.is_open()

func _track_allowed(i: int) -> bool:
	if i < 0:
		return true
	if _in_room() and not _net.tracks_ok.is_empty():
		return i in _net.tracks_ok
	return true

func _pick_track(i: int) -> void:
	if not _track_allowed(i):
		toast.emit("THIS SERVER HAS NO DATA FOR THAT TRACK YET")
		return
	_vote_track = i
	_send_vote()
	_postcard.pivot_offset = _postcard.size * 0.5
	_postcard.scale = Vector2(0.94, 0.94)
	create_tween().tween_property(_postcard, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _step_laps(dir: int) -> void:
	var list: Array = [0]
	list.append_array(NetProto.LAP_OPTIONS)
	_vote_laps = list[posmod(list.find(_vote_laps) + dir, list.size())]
	_send_vote()
	UIKit.punch(_laps_val)

func _send_vote() -> void:
	_save_cfg()
	_net.send_vote(_vote_track, _vote_laps)
	_refresh()

func _save_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("online", "server", server_url)
	cfg.set_value("online", "vote_track", _vote_track)
	cfg.set_value("online", "vote_laps", _vote_laps)
	cfg.set_value("online", "seen_rules", _seen_rules)
	cfg.save(CFG)

func _votes_for(d: Dictionary, key: int) -> int:
	return int(d.get(str(key), 0))

func _plural(n: int, word: String) -> String:
	return "%d %s%s" % [n, word, "" if n == 1 else "S"]

## Short text for a player's vote, e.g. "CANYON 3L".
func _vote_short(vt: int, vl: int) -> String:
	if vt < 0 and vl <= 0:
		return "ANY"
	var t := NetProto.track_key(NetProto.TRACK_SCENES[vt]).to_upper() if vt >= 0 and vt < NetProto.TRACK_SCENES.size() else "ANY"
	return ("%s %s" % [t, "%dL" % vl if vl > 0 else ""]).strip_edges()

## Postcard / map show YOUR pick (or the leader if you picked ANY);
## the banner shows what is winning right now.
func _show_vote() -> void:
	var room := _in_room()
	var tv: Dictionary = _net.track_votes if room else {}
	var lv: Dictionary = _net.lap_votes if room else {}
	var shown := _vote_track
	if shown < 0 and room:
		shown = NetProto.TRACK_SCENES.find(_net.track)
	var info: Dictionary = _info[shown] if shown >= 0 else {}
	var art := PIX + "track_%s.png" % String(info.get("art", "downtown"))
	if ResourceLoader.exists(art):
		_postcard.texture = load(art)
	_postcard.modulate = Color.WHITE if shown >= 0 else Color(0.55, 0.6, 0.75)
	_pc_name.text = String(info.get("name", "ANY TRACK"))
	if _vote_track < 0:
		_pc_region.text = "NO PREFERENCE  •  " + ("SHOWING THE LEADER" if room else "GO WITH THE OTHERS")
	else:
		_pc_region.text = String(info.get("region", ""))
	var stars := int(info.get("stars", 0))
	for s in _stars.get_child_count():
		(_stars.get_child(s) as TextureRect).texture = UIKit.tex("ico_star" if s < stars else "ico_star_off")
	_len_val.text = str(info.get("length", "--"))
	_corner_val.text = str(info.get("corners", "--"))
	if _map.has_method("set_track"):
		var key := str(shown)
		if String(_map.get_meta("shown", "")) != key:
			_map.set_meta("shown", key)
			_map.call("set_track", String(info.get("json", "")), shown < 0)
	_pc_votes.text = _plural(_votes_for(tv, _vote_track), "VOTE") if room and _vote_track >= 0 else ""
	# thumbnails: selected = gold, vote-count badge, tracks the server can't run = dimmed
	var can := _state != State.STARTING
	for k in NetProto.TRACK_SCENES.size() + 1:
		var b: Button = _thumbs[k]
		var ti := k - 1
		var sel := ti == _vote_track
		var want: StringName = &"GoldButton" if sel else &""
		if b.theme_type_variation != want:
			b.theme_type_variation = want
		var ok := _track_allowed(ti)
		b.disabled = not can or not ok
		b.modulate = Color.WHITE if sel else (Color(0.6, 0.65, 0.8) if ok else Color(0.4, 0.4, 0.45, 0.6))
		UIKit.set_badge(b, _votes_for(tv, ti) if room and ti >= 0 else 0)
	for k in range(NetProto.TRACK_SCENES.size() + 1, _thumbs.size()):
		(_thumbs[k] as Button).disabled = not can
	# laps
	_laps_val.text = "ANY" if _vote_laps <= 0 else str(_vote_laps)
	if room and _vote_laps > 0:
		_laps_votes.text = "(%s)" % _plural(_votes_for(lv, _vote_laps), "VOTE")
	else:
		_laps_votes.text = "" if room else "1 • 3 • 5 OR ANY"
	# leader banner
	if room:
		var i := NetProto.TRACK_SCENES.find(_net.track)
		var lead := String(_info[i].get("name", "")) if i >= 0 else NetProto.track_title(_net.track)
		_leading.text = ("NEXT RACE: " if _state == State.STARTING else "LEADING: ") + "%s  •  %s" % [lead, _plural(_net.laps, "LAP")]
	else:
		_leading.text = "MOST VOTES WINS  •  JOIN TO VOTE"

# ================================================================== flow
func _on_main() -> void:
	match _state:
		State.IDLE:
			_join()
		State.CONNECTING:
			_leave()
		State.LOBBY:
			_net.send_ready(not _net.my_ready)
			_refresh()

func _join_code() -> void:
	var c := NetProto.clean_code(_code.text)
	if c.length() != NetProto.ROOM_CODE_LEN:
		toast.emit("TYPE THE %d-LETTER ROOM CODE" % NetProto.ROOM_CODE_LEN)
		return
	_join(c)

## room "" + create false = quick match.
func _join(room := "", create := false) -> void:
	PlayerData.ensure_loaded()
	_save_cfg()
	var err := _net.join(server_url, PlayerData.player_name, "", room, create)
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
		"left":
			if _state == State.LOBBY and String(msg.get("during", "lobby")) == "lobby":
				toast.emit("%s LEFT THE LOBBY" % String(msg.get("name", "A PLAYER")))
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
	_url.visible = s == State.IDLE
	_room_row.visible = s == State.IDLE
	_main_btn.disabled = s == State.STARTING
	_leave_btn.visible = s == State.LOBBY
	match s:
		State.IDLE:
			_main_btn.text = "FIND MATCH"
			_main_btn.theme_type_variation = &"GoldButton"
			_status.text = "READY TO RACE?"
			_sub.text = "Quick match with anyone, or create a private room for friends."
		State.CONNECTING:
			_main_btn.text = "CANCEL"
			_main_btn.theme_type_variation = &"RedButton"
			_status.text = "CONNECTING..."
			_sub.text = ""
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
	var ready_n := 0
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		var p: Variant = by_slot.get(i)
		var me := p != null and int(p.get("id", -1)) == _net.my_id
		var rdy := p != null and bool(p.get("rdy", false))
		if rdy:
			ready_n += 1
		(s["name"] as Label).text = (String(p.get("name", "?")) + ("  (YOU)" if me else "")) if p != null else "WAITING..."
		(s["name"] as Label).modulate = Color.WHITE if p != null else Color(1, 1, 1, 0.35)
		(s["tag"] as Label).text = _vote_short(int(p.get("vt", -1)), int(p.get("vl", 0))) if p != null else ""
		(s["ready"] as Label).text = "READY" if rdy else ""
		var want: StringName = &"CardGold" if me else &"Row"
		if (s["panel"] as PanelContainer).theme_type_variation != want:
			(s["panel"] as PanelContainer).theme_type_variation = want
	_count.text = "%d / %d" % [players.size(), NetProto.MAX_PLAYERS]
	if _state == State.LOBBY:
		if _net.starts_in >= 0.0:
			_status.text = "STARTING IN %d" % ceili(_net.starts_in)
		else:
			_status.text = "WAITING FOR PLAYERS  %d / %d" % [players.size(), _net.min_players]
		_main_btn.text = "NOT READY" if _net.my_ready else "I'M READY"
		var mv: StringName = &"" if _net.my_ready else &"GreenButton"
		if _main_btn.theme_type_variation != mv:
			_main_btn.theme_type_variation = mv
		if ready_n > 0:
			_sub.text = "%d / %d READY  •  EVERYONE READY = START IN 3 s" % [ready_n, players.size()]
		else:
			_sub.text = "Vote, then press READY. Leaving before the start costs nothing."
	if _state == State.IDLE or _state == State.CONNECTING:
		_room_lbl.text = "QUICK MATCH OR PRIVATE ROOM"
	elif _net.room_code != "":
		_room_lbl.text = "PRIVATE ROOM  %s  •  SHARE THIS CODE  •  NO PRIZES" % _net.room_code
	else:
		_room_lbl.text = "PUBLIC ROOM %d  •  %d PLAYERS ONLINE" % [_net.room_no, maxi(_net.online, players.size())]
	_show_vote()
	_ping.text = ("PING %d ms" % _net.rtt_ms) if _state != State.IDLE and _net.rtt_ms >= 0 else ""

func _process(_delta: float) -> void:
	if _state == State.LOBBY and visible:
		_refresh()
	elif _state == State.CONNECTING and visible and _net.waking:
		_status.text = "WAKING UP THE SERVER..."
		_sub.text = "The free test server sleeps when nobody plays. This can take up to a minute."

# ================================================================== rules overlay
func _open_rules() -> void:
	if _modal != null:
		return
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.06, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var box := UIKit.panel(&"CardGold")
	box.custom_minimum_size = Vector2(980, 0)
	var col := UIKit.vbox(12)
	col.add_child(UIKit.label("MATCH RULES", 46, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.colored("UP TO %d REAL PLAYERS  •  NO BOTS" % NetProto.MAX_PLAYERS, 22, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	for r in RULES:
		var row := UIKit.panel(&"Row")
		var hb := UIKit.hbox(16)
		hb.add_child(UIKit.icon(r[0], 48))
		var t := UIKit.vbox(0, BoxContainer.ALIGNMENT_CENTER)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(UIKit.label(r[1], 26))
		t.add_child(UIKit.colored(r[2], 19, UIKit.DIM))
		hb.add_child(t)
		row.add_child(hb)
		col.add_child(row)
	var pill := UIKit.value_pill("ico_info", "TEST SEASON  •  NO ENTRY FEE  •  NO PRIZES YET", 20, UIKit.CYAN)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(pill)
	var close := UIKit.button("GOT IT", &"GoldButton", "", 32)
	close.custom_minimum_size = Vector2(300, 84)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(_close_rules)
	col.add_child(close)
	box.add_child(col)
	center.add_child(box)
	add_child(overlay)
	_modal = overlay
	overlay.modulate.a = 0.0
	box.pivot_offset = Vector2(490, 320)
	box.scale = Vector2(0.88, 0.88)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(overlay, "modulate:a", 1.0, 0.16)
	tw.tween_property(box, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	close.grab_focus.call_deferred()

func _close_rules() -> void:
	if _modal == null:
		return
	if not _seen_rules:
		_seen_rules = true
		_save_cfg()
	var m := _modal
	_modal = null
	var tw := create_tween()
	tw.tween_property(m, "modulate:a", 0.0, 0.14)
	tw.tween_callback(m.queue_free)

# ================================================================== controller (two players on one PC)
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
