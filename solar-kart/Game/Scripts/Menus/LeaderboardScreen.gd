extends MenuScreen

## Leaderboard: ALL TIME / THIS WEEK / LAST WEEK boards, top-player card, your rank,
## racer cards and a live countdown to the Monday 00:00 UTC weekly reset.
## Real data: the race server reports every public online match to the website
## (web/api/results.js); the page fetches the boards (web/api/leaderboard.js).
## Only wallet players are ranked. In the editor a sample board is shown.

const TABS := ["global", "weekly", "lastweek"]        # buttons: GlobalTab, FriendsTab, WeeklyTab
const TAB_TEXT := ["ALL TIME", "THIS WEEK", "LAST WEEK"]
const TAB_ICONS := ["ico_globe", "ico_calendar", "ico_trophy"]
const POS_COLORS := [Color(1, 0.8, 0.15), Color(0.85, 0.9, 1), Color(1, 0.6, 0.3)]
const CROWNS := ["ico_crown_gold", "ico_crown_silver", "ico_crown_bronze"]

var _board := "global"
var _tick := 0.0
var _press_pos := Vector2.ZERO

func _setup() -> void:
	(%Scroll as Control).resized.connect(_fit_rows)
	var tabs := [%GlobalTab, %FriendsTab, %WeeklyTab]
	for i in tabs.size():
		(tabs[i] as Button).text = TAB_TEXT[i]
		(tabs[i] as Button).icon = UIKit.tex(TAB_ICONS[i])
		(tabs[i] as Button).pressed.connect(_select.bind(TABS[i]))
	WebBridge.on("leaderboard", _on_board)
	_select("global")

func on_enter() -> void:
	super.on_enter()
	_select(_board)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		var s := PlayerData.seconds_to_reset()
		%PoolText.text = "FINAL STANDINGS" if _board == "lastweek" else "WEEK RESETS IN %dD %02dH %02dM" % [s / 86400, (s % 86400) / 3600, (s % 3600) / 60]

func _select(board: String) -> void:
	_board = board
	var tabs := [%GlobalTab, %FriendsTab, %WeeklyTab]
	for i in tabs.size():
		var b := tabs[i] as Button
		b.theme_type_variation = &"GoldButton" if TABS[i] == board else &"TabButton"
		b.add_theme_font_size_override("font_size", 32)
	%PointsHeader.text = "TOTAL POINTS" if board == "global" else "WEEK POINTS"
	_tick = 0.0
	_on_board({"board": board, "loading": true})     # placeholder until the rows arrive
	WebBridge.request("leaderboard_request", {"board": board})

func _on_board(data: Dictionary) -> void:
	if str(data.get("board", "")) != _board:
		return
	var rows: Array = data.get("rows", [])
	var weekly := _board != "global"
	UIKit.clear(%Rows)
	for i in rows.size():
		var row := _make_row(i, rows[i], weekly)
		%Rows.add_child(row)
		UIKit.pop_in(row, 0.03 * mini(i, 12))
	%Scroll.scroll_vertical = 0
	_fit_rows.call_deferred()
	%TopRankIcon.visible = not rows.is_empty()
	%TopRank.visible = not rows.is_empty()
	if rows.is_empty():
		var msg := "NO RANKINGS YET  -  WIN ONLINE MATCHES TO TOP THE BOARD"
		if bool(data.get("loading", false)):
			msg = "LOADING..."
		elif data.has("error"):
			msg = str(data["error"]).to_upper()
		elif _board == "lastweek":
			msg = "NO RACES LAST WEEK"
		var empty := UIKit.line(msg, 30, &"ArcInfo")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size = Vector2(0, 120)
		empty.add_theme_color_override("font_color", UIKit.RED if data.has("error") else UIKit.DIM)
		%Rows.add_child(empty)
		%TopName.text = "-"
		%TopPoints.text = "-"
	if rows.size() > 0:
		var top: Dictionary = rows[0]
		var rank := PlayerData.rank_for_points(int(top["points"]), weekly)
		%TopName.text = str(top["name"]).to_upper()
		%TopRankIcon.texture = UIKit.tex("rank_" + rank)
		%TopRank.text = UIKit.RANKS[rank]["text"]
		%TopRank.add_theme_color_override("font_color", UIKit.RANKS[rank]["color"])
		%TopPoints.text = UIKit.fmt(int(top["points"])) + " PTS"
		UIKit.punch(%Trophy, 1.06)
	var me: Dictionary = data.get("me", {})
	%MeRow.visible = not bool(data.get("loading", false))
	%MyRankIcon.visible = not me.is_empty()
	%MyRank.visible = not me.is_empty()
	if me.is_empty():
		%MyPos.text = "-"
		%MyPoints.text = ""
		if PlayerData.rank_problem != "":
			%MyName.text = PlayerData.rank_problem          # last online match was not ranked: say why
		elif PlayerData.last_rank_pts >= 0:
			%MyName.text = "LAST RACE RANKED: SAVING, CHECK BACK SOON"  # server sent it a moment ago
		elif not WebBridge.is_web():
			%MyName.text = "SAMPLE BOARD: THE WEB GAME HAS THE REAL ONE"
		elif PlayerData.wallet_connected:
			%MyName.text = "FINISH AN ONLINE MATCH TO GET RANKED"
		else:
			%MyName.text = "CONNECT A WALLET + PLAY ONLINE TO GET RANKED"
	else:
		var my_rank := PlayerData.rank_for_points(int(me.get("points", 0)), weekly)
		%MyPos.text = str(me.get("position", "-"))
		%MyName.text = str(me.get("name", PlayerData.player_name)).to_upper()
		%MyRankIcon.texture = UIKit.tex("rank_" + my_rank)
		%MyRank.text = UIKit.RANKS[my_rank]["text"]
		%MyRank.add_theme_color_override("font_color", UIKit.RANKS[my_rank]["color"])
		%MyPoints.text = UIKit.fmt(int(me.get("points", 0)))

## Rows share the list's height exactly, so no row is ever cut in half at the bottom.
func _fit_rows() -> void:
	var room: float = (%Scroll as Control).size.y
	var rows: Array = (%Rows as Node).get_children().filter(func(c): return c is PanelContainer)
	if room <= 0.0 or rows.is_empty():
		return
	var sep := float((%Rows as VBoxContainer).get_theme_constant("separation"))
	var n := maxi(1, floori((room + sep) / (66.0 + sep)))
	var h := floorf((room - sep * float(n - 1)) / float(n))
	for r in rows:
		(r as Control).custom_minimum_size.y = h

func _make_row(i: int, r: Dictionary, weekly: bool) -> PanelContainer:
	var is_me := bool(r.get("me", false))
	var p := UIKit.panel(&"RowGold" if i == 0 or is_me else &"Row")
	p.custom_minimum_size = Vector2(0, 66)
	var row := UIKit.hbox(12)
	var pos := UIKit.label(str(i + 1), 34, &"", HORIZONTAL_ALIGNMENT_CENTER)
	pos.custom_minimum_size = Vector2(90, 0)
	if i < 3:
		pos.add_theme_color_override("font_color", POS_COLORS[i])
		pos.add_theme_font_size_override("font_size", 40)
	row.add_child(pos)
	if i < 3:
		row.add_child(UIKit.icon(CROWNS[i], 48))
	else:
		row.add_child(UIKit.spacer(48, 0))
	row.add_child(UIKit.icon("ico_helmet", 48))
	var nm := UIKit.label(str(r["name"]).to_upper(), 30)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	if is_me:
		nm.add_theme_color_override("font_color", UIKit.GOLD)
	row.add_child(nm)
	var rank := PlayerData.rank_for_points(int(r["points"]), weekly)
	var rank_box := UIKit.hbox(10)
	rank_box.custom_minimum_size = Vector2(270, 0)
	rank_box.add_child(UIKit.icon("rank_" + rank, 44))
	rank_box.add_child(UIKit.colored(UIKit.RANKS[rank]["text"], 26, UIKit.RANKS[rank]["color"]))
	row.add_child(rank_box)
	var pts := UIKit.label(UIKit.fmt(int(r["points"])), 34, &"", HORIZONTAL_ALIGNMENT_RIGHT)
	pts.custom_minimum_size = Vector2(200, 0)
	row.add_child(pts)
	p.add_child(row)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.gui_input.connect(_on_row_input.bind(i, r, weekly))
	p.set_meta("pad_focus", true)   # PadNav: rows can be selected with a gamepad
	return p

func _on_row_input(e: InputEvent, i: int, r: Dictionary, weekly: bool) -> void:
	# Gamepad / keyboard: A (ui_accept) on a focused row opens it.
	if e.is_action_pressed("ui_accept") and not e.is_echo():
		get_viewport().set_input_as_handled()
		_open_row(i, r, weekly)
		return
	# Open on release, and only if the finger didn't drag (so scrolling the list never opens cards).
	if not (e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		return
	var mb := e as InputEventMouseButton
	if mb.pressed:
		_press_pos = mb.global_position
		return
	if mb.global_position.distance_to(_press_pos) > 24.0:
		return
	_open_row(i, r, weekly)

func _open_row(i: int, r: Dictionary, weekly: bool) -> void:
	if bool(r.get("me", false)):
		navigate.emit("profile")
		return
	sfx("click")
	var pts := int(r["points"])
	var rank := PlayerData.rank_for_points(pts, weekly)
	var body := UIKit.vbox(14, BoxContainer.ALIGNMENT_CENTER)
	var top := UIKit.hbox(24, BoxContainer.ALIGNMENT_CENTER)
	var well := UIKit.panel(&"Well")
	well.add_child(UIKit.icon("ico_helmet", 120))
	top.add_child(well)
	var info := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	info.add_child(UIKit.label(str(r["name"]).to_upper(), 48, &"TitleLabel"))
	var rr := UIKit.hbox(10)
	rr.add_child(UIKit.icon("rank_" + rank, 48))
	rr.add_child(UIKit.colored(UIKit.RANKS[rank]["text"], 30, UIKit.RANKS[rank]["color"]))
	info.add_child(rr)
	info.add_child(UIKit.colored("#%d  •  %s %s" % [i + 1, UIKit.fmt(pts), "WEEK PTS" if weekly else "PTS"], 28, UIKit.GOLD))
	if str(r.get("wallet", "")) != "":
		info.add_child(UIKit.colored(str(r["wallet"]), 20, UIKit.DIM))
	top.add_child(info)
	body.add_child(top)
	if r.has("matches"):
		var chips := UIKit.hbox(14, BoxContainer.ALIGNMENT_CENTER)
		for c in [["MATCHES", int(r.get("matches", 0))], ["WINS", int(r.get("wins", 0))], ["PODIUMS", int(r.get("podiums", 0))]]:
			var cp := UIKit.panel(&"Pill")
			var cc := UIKit.vbox(-4, BoxContainer.ALIGNMENT_CENTER)
			cc.add_child(UIKit.colored(c[0], 18, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
			cc.add_child(UIKit.label(UIKit.fmt(c[1]), 34, &"", HORIZONTAL_ALIGNMENT_CENTER))
			cp.add_child(cc)
			cp.custom_minimum_size = Vector2(190, 0)
			chips.add_child(cp)
		body.add_child(chips)
	var gap := 0
	if gap > 0:
		body.add_child(UIKit.colored("%s PTS AHEAD OF YOU - WIN ONLINE MATCHES TO CATCH UP!" % UIKit.fmt(gap), 22, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(modal_buttons([["CLOSE", &"TabButton", close_modal]]))
	open_modal("RACER CARD", body, 860)
