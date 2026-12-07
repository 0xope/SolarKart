class_name OnboardingScreen
extends Control

## First visit (web): 1) pick a racer name (required), 2) connect a wallet
## (optional - skip = free races only), 3) summary. Shown once by MenuFlow,
## over the title screen. Saved in PlayerData.onboarded.
## Uses the game's own theme (SolarKartTheme / NeonUI) like every other menu window.

signal finished

const CARD_W := 900.0

var _step := 1
var _title: Label
var _progress: HBoxContainer
var _content: VBoxContainer
var _name_edit: LineEdit
var _name_hint: Label
var _name_count: Label
var _continue: Button

func _ready() -> void:
	PlayerData.ensure_loaded()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.012, 0.035, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var box := UIKit.panel(&"CardGold")
	box.custom_minimum_size = Vector2(CARD_W, 0)
	var col := UIKit.vbox(18)
	# header: title + cyan accent + step bar (same as the game's modal windows)
	var head := UIKit.vbox(8, BoxContainer.ALIGNMENT_CENTER)
	_title = UIKit.label("", 46, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	head.add_child(_title)
	var accent := ColorRect.new()
	accent.color = NeonUI.CYAN
	accent.custom_minimum_size = Vector2(72, 4)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(accent)
	_progress = UIKit.hbox(0, BoxContainer.ALIGNMENT_CENTER)
	head.add_child(_progress)
	col.add_child(head)
	_content = UIKit.vbox(16)
	col.add_child(_content)
	box.add_child(col)
	center.add_child(box)

	WebBridge.on("wallet_state", _on_wallet_state)
	# Name already saved (e.g. the page reopened inside a wallet app): go on from the wallet step.
	_show_step(2 if PlayerData.has_custom_name() else 1)

	modulate.a = 0.0
	box.pivot_offset = Vector2(CARD_W * 0.5, 200)
	box.scale = Vector2(0.9, 0.9)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.2)
	tw.tween_property(box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# ------------------------------------------------------------------ steps
func _show_step(step: int) -> void:
	_step = step
	UIKit.clear(_content)
	UIKit.clear(_progress)
	_progress.add_child(UIKit.segments(step, 3, Vector2(54, 10)))
	match step:
		1: _build_name()
		2: _build_wallet()
		_: _build_done()
	UIKit.pop_in(_content)

## Button row, like the game's modal buttons.
func _buttons(defs: Array) -> HBoxContainer:
	var row := UIKit.hbox(24, BoxContainer.ALIGNMENT_CENTER)
	for d in defs:
		var b := UIKit.button(d[0], d[1], "", 32)
		b.custom_minimum_size = Vector2(300, 84)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(d[2])
		row.add_child(b)
	return row

# ---- step 1: name (required)
func _build_name() -> void:
	_title.text = "WELCOME, RACER"
	var intro := UIKit.body("Pick your racer name. Rivals see it on the grid and on the leaderboard.", 26)
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(intro)
	_content.add_child(UIKit.spacer(0, 6))
	_content.add_child(UIKit.label("RACER NAME", 22, &"CyanLabel"))
	_name_edit = LineEdit.new()
	_name_edit.max_length = PlayerData.NAME_MAX
	_name_edit.placeholder_text = "TYPE YOUR NAME"
	_name_edit.custom_minimum_size = Vector2(0, 88)
	_name_edit.context_menu_enabled = false
	_name_edit.add_theme_font_size_override("font_size", 36)
	if PlayerData.has_custom_name():
		_name_edit.text = PlayerData.player_name
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_t): _submit_name())
	_content.add_child(_name_edit)
	var meta := UIKit.hbox(8)
	_name_hint = UIKit.colored("", 22, UIKit.DIM)
	_name_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.add_child(_name_hint)
	_name_count = UIKit.colored("", 22, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	meta.add_child(_name_count)
	_content.add_child(meta)
	_content.add_child(UIKit.spacer(0, 6))
	var row := _buttons([["CONTINUE", &"GoldButton", _submit_name]])
	_continue = row.get_child(0) as Button
	_content.add_child(row)
	_on_name_changed(_name_edit.text)
	_name_edit.call_deferred("grab_focus")

func _on_name_changed(text: String) -> void:
	var t := text.strip_edges()
	var err := PlayerData.name_error(t)
	var ok := err == ""
	var bad := t.length() > 0 and not ok
	if ok:
		_name_hint.text = "LOOKS GOOD"
	elif bad:
		_name_hint.text = err.to_upper()
	else:
		_name_hint.text = "LETTERS, NUMBERS AND _ ONLY. %d-%d CHARACTERS." % [PlayerData.NAME_MIN, PlayerData.NAME_MAX]
	_name_hint.add_theme_color_override("font_color", UIKit.RED if bad else (UIKit.GREEN if ok else UIKit.DIM))
	_name_count.text = "%d/%d" % [t.length(), PlayerData.NAME_MAX]
	_continue.disabled = not ok

func _submit_name() -> void:
	var t := _name_edit.text.strip_edges()
	if PlayerData.name_error(t) != "":
		UIKit.punch(_name_edit, 1.03)
		return
	PlayerData.set_player_name(t)
	# Already connected (silent reconnect on the web page)? Skip to the summary.
	_show_step(3 if PlayerData.wallet_connected else 2)

# ---- step 2: wallet (optional)
func _build_wallet() -> void:
	_title.text = "CONNECT WALLET"
	var intro := UIKit.body("Optional. Skip it and race for free. Competitive races and SGA prizes need a wallet.", 24)
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(intro)
	_content.add_child(WalletPicker.new())
	_content.add_child(_buttons([["BACK", &"TabButton", _show_step.bind(1)], ["SKIP FOR NOW", &"TabButton", _show_step.bind(3)]]))

# ---- step 3: summary
func _build_done() -> void:
	_title.text = "YOU'RE ON THE GRID"
	_content.add_child(UIKit.label(PlayerData.player_name.to_upper(), 40, &"CyanLabel", HORIZONTAL_ALIGNMENT_CENTER))
	_content.add_child(_status_row(true, "ico_flag", "FREE RACES", "Practice. No entry fee, no prizes."))
	var on := PlayerData.wallet_connected
	_content.add_child(_status_row(on, "ico_trophy", "COMPETITIVE + SGA PRIZES",
		("Connected  " + PlayerData.short_address()) if on else "Connect a wallet to unlock."))
	_content.add_child(UIKit.spacer(0, 6))
	var defs := [["BACK", &"TabButton", _show_step.bind(2)]]
	if not on:
		defs = [["CONNECT WALLET", &"TabButton", _show_step.bind(2)]]
	defs.append(["START RACING", &"GoldButton", _finish])
	var row := _buttons(defs)
	_content.add_child(row)
	(row.get_child(row.get_child_count() - 1) as Button).call_deferred("grab_focus")

func _status_row(unlocked: bool, icon_name: String, title: String, sub: String) -> PanelContainer:
	var p := UIKit.panel(&"Row")
	var r := UIKit.hbox(16)
	r.add_child(UIKit.icon(icon_name, 48))
	var t := UIKit.vbox(2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UIKit.label(title, 28))
	t.add_child(UIKit.colored(sub, 20, UIKit.DIM))
	r.add_child(t)
	r.add_child(UIKit.colored("UNLOCKED" if unlocked else "LOCKED", 24, UIKit.GREEN if unlocked else UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	p.add_child(r)
	return p

func _on_wallet_state(_d: Dictionary) -> void:
	if not is_inside_tree():
		return
	if _step == 2 and PlayerData.wallet_connected:
		_show_step(3)
	elif _step == 3:
		_show_step(3)   # refresh lock state

func _finish() -> void:
	PlayerData.onboarded = true
	PlayerData.save()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_callback(_done)

func _done() -> void:
	finished.emit()
	queue_free()

## MenuFlow forwards Esc / Android back here while onboarding is open.
func on_back() -> void:
	if _step > 1:
		_show_step(_step - 1)
