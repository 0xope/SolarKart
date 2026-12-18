extends MenuScreen
const TiltInput := preload("res://Game/Scripts/TiltInput.gd")

## Settings: audio, graphics, gameplay and racer name. Every change is applied
## and saved immediately (GameSettings -> user://settings.cfg).

var _saved_tween: Tween

func _setup() -> void:
	GameSettings.ensure_loaded()
	%NameEdit.text_submitted.connect(_on_name_submitted)
	%NameEdit.focus_exited.connect(_commit_name)
	%WalletButton.pressed.connect(navigate.emit.bind("wallet"))
	%ResetButton.pressed.connect(_ask_reset)
	_build()

func on_enter() -> void:
	super.on_enter()
	_build()

func _build() -> void:
	%SavedPill.modulate.a = 0.0
	%NameEdit.text = PlayerData.player_name
	if PlayerData.wallet_connected:
		%WalletStatus.text = PlayerData.short_address()
		%WalletStatus.add_theme_color_override("font_color", UIKit.GREEN)
	else:
		%WalletStatus.text = "NOT CONNECTED"
		%WalletStatus.add_theme_color_override("font_color", UIKit.DIM)

	UIKit.clear(%AudioRows)
	_mute_in_header()
	_add(%AudioRows, "ico_speaker", "MASTER VOLUME", "Everything you hear", _slider(GameSettings.master_volume, "master_volume"))
	_add(%AudioRows, "ico_music", "MUSIC", "Menu and race soundtrack", _slider(GameSettings.music_volume, "music_volume"))
	_add(%AudioRows, "ico_bolt", "EFFECTS", "Engines, boosts, crashes, menus", _slider(GameSettings.sfx_volume, "sfx_volume"))
	_add(%AudioRows, "ico_music", "MENU SOUNDS", "Clicks and hover blips", _toggle(GameSettings.menu_sounds, "menu_sounds"))

	UIKit.clear(%GraphicsRows)
	_add(%GraphicsRows, "ico_eye", "PIXEL FILTER", "The retro pixel-art look", _toggle(GameSettings.pixel_filter, "pixel_filter"))
	_add(%GraphicsRows, "ico_gauge", "QUALITY", "AUTO keeps the game smooth",
		_segments(["LOW", "MED", "HIGH", "AUTO"], GameSettings.quality, "quality"))
	if GameSettings.is_desktop():
		_add(%GraphicsRows, "ico_monitor", "FULLSCREEN", "Fill the whole screen", _toggle(GameSettings.fullscreen, "fullscreen"))
		_add(%GraphicsRows, "ico_bars", "VSYNC", "Stops screen tearing", _toggle(GameSettings.vsync, "vsync"))

	UIKit.clear(%GameplayRows)
	_add(%GameplayRows, "ico_bolt", "CAMERA SHAKE", "Bumps and boosts shake the view", _toggle(GameSettings.camera_shake, "camera_shake"))
	_add(%GameplayRows, "ico_vibrate", "RUMBLE", "Controller and phone feedback",
		_segments(["OFF", "LOW", "MED", "HIGH"], GameSettings.rumble, "rumble"))
	_add(%GameplayRows, "ico_phone", "TOUCH CONTROLS", "On-screen racing buttons",
		_segments(["AUTO", "ON", "OFF"], GameSettings.touch_controls, "touch_controls"))
	if GameSettings.show_touch_controls():
		# Phone / tablet racing options (only shown where the touch buttons are used)
		_add(%GameplayRows, "ico_gauge", "AUTO GAS", "The kart speeds up by itself. Brake to slow down", _toggle(GameSettings.auto_gas, "auto_gas"))
		_add(%GameplayRows, "ico_phone", "STEERING", "Arrow buttons, or turn the phone like a wheel",
			_segments(["BUTTONS", "TILT"], 1 if GameSettings.tilt_steer else 0, "tilt_steer"))
	# Free Race
	_add(%GameplayRows, "ico_eye", "GHOST", "Free Race: replay your best run + live time gap", _toggle(GameSettings.ghost, "ghost"))
	var ai := UIKit.button("INFO", &"", "", 24)
	ai.pressed.connect(_show_ai_info)
	_add(%GameplayRows, "ico_gauge", "AI DIFFICULTY", "How the Free Race rivals adapt to you", ai)
	var tut := UIKit.button("VIEW", &"", "ico_book", 24)
	tut.pressed.connect(navigate.emit.bind("howto"))
	_add(%GameplayRows, "ico_info", "HOW TO PLAY", "Controls and pro tips", tut)

	var n := 0
	for col in [%AudioRows, %GraphicsRows, %GameplayRows]:
		for r in col.get_children():
			UIKit.pop_in(r, n * 0.03)
			n += 1

# ------------------------------------------------------------------ row builders
func _add(parent: Control, ic: String, title: String, desc: String, ctrl: Control) -> void:
	# the left column holds 8 rows (audio + graphics): slightly smaller text there
	var compact: bool = parent == %AudioRows or parent == %GraphicsRows \
		or (parent == %GameplayRows and GameSettings.show_touch_controls())    # 8 rows there on phones
	var p := UIKit.panel(&"Row")
	var r := UIKit.hbox(14)
	r.add_child(UIKit.icon(ic, 38 if compact else 44))
	var text := UIKit.vbox(-4 if compact else -2, BoxContainer.ALIGNMENT_CENTER)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(UIKit.label(title, 27 if compact else 30))
	var d := UIKit.line(desc, 18 if compact else 20)
	d.add_theme_color_override("font_color", UIKit.DIM)
	text.add_child(d)
	r.add_child(text)
	ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(ctrl)
	p.add_child(r)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	if compact:            # less padding inside the row, same look
		var sb := p.get_theme_stylebox("panel").duplicate() as StyleBox
		sb.content_margin_top = minf(sb.content_margin_top, 4.0)
		sb.content_margin_bottom = minf(sb.content_margin_bottom, 4.0)
		p.add_theme_stylebox_override("panel", sb)

func _toggle(value: bool, key: String) -> CheckButton:
	var t := CheckButton.new()
	t.button_pressed = value
	t.focus_mode = Control.FOCUS_NONE
	t.toggled.connect(_apply_setting.bind(key))
	return t

## MUTE ALL sits in the AUDIO header (frees a row for the music / effects sliders).
func _mute_in_header() -> void:
	var head := get_node_or_null("Audio/Col/Head") as HBoxContainer
	if head == null:
		_add(%AudioRows, "ico_speaker", "MUTE ALL", "All sounds and music off", _toggle(GameSettings.mute_all, "mute_all"))
		return
	var old := head.get_node_or_null("Mute")
	if old != null:
		old.free()
	var box := UIKit.hbox(10)
	box.name = "Mute"
	var l := UIKit.label("MUTE ALL", 26, &"CyanLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	box.add_child(l)
	var t := _toggle(GameSettings.mute_all, "mute_all")
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(t)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(box)

func _slider(value: float, key := "master_volume") -> Control:
	var box := UIKit.hbox(16)
	var pct := UIKit.label("%d%%" % int(round(value * 100.0)), 28, &"GoldLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	pct.custom_minimum_size = Vector2(80, 0)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.value = round(value * 100.0)
	s.custom_minimum_size = Vector2(260, 40)
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(_on_volume.bind(pct, key))
	box.add_child(pct)
	box.add_child(s)
	return box

func _segments(options: Array, selected: int, key: String) -> HBoxContainer:
	var row := UIKit.hbox(4)
	row.set_meta("pad_no_tabs", true)   # a setting, not screen tabs (PadNav LB/RB)
	for i in options.size():
		var b := UIKit.button(options[i], &"GoldButton" if i == selected else &"TabButton", "", 24)
		b.custom_minimum_size = Vector2(84, 54)
		b.pressed.connect(_on_segment.bind(row, i, key))
		row.add_child(b)
	return row

func _on_segment(row: HBoxContainer, index: int, key: String) -> void:
	for k in row.get_child_count():
		var b := row.get_child(k) as Button
		b.theme_type_variation = &"GoldButton" if k == index else &"TabButton"
		b.add_theme_font_size_override("font_size", 24)
	_apply_setting(index, key)

func _apply_setting(value: Variant, key: String) -> void:
	match key:
		"menu_sounds": GameSettings.menu_sounds = bool(value)
		"mute_all": GameSettings.mute_all = bool(value)
		"pixel_filter": GameSettings.pixel_filter = bool(value)
		"fullscreen": GameSettings.fullscreen = bool(value)
		"vsync": GameSettings.vsync = bool(value)
		"camera_shake": GameSettings.camera_shake = bool(value)
		"ghost": GameSettings.ghost = bool(value)
		"vibration":
			GameSettings.vibration = bool(value)
			GameSettings.vibrate(0.6)
		"rumble":
			GameSettings.rumble = int(value)
			GameSettings.vibration = GameSettings.rumble > 0
			Haptics.play("test")              # feel the new strength right away
			GameSettings.vibrate(0.6)
		"quality":
			GameSettings.quality = int(value)
			GameSettings.auto_level = -1
		"touch_controls": GameSettings.touch_controls = int(value)
		"auto_gas": GameSettings.auto_gas = bool(value)
		"tilt_steer":
			GameSettings.tilt_steer = int(value) == 1
			if GameSettings.tilt_steer:
				TiltInput.start()     # iPhone: the next tap asks for motion-sensor permission
	sfx("click")
	_changed()

# ------------------------------------------------------------------ actions
func _on_volume(v: float, pct: Label, key := "master_volume") -> void:
	pct.text = "%d%%" % int(v)
	match key:
		"music_volume": GameSettings.music_volume = v / 100.0
		"sfx_volume": GameSettings.sfx_volume = v / 100.0
		_: GameSettings.master_volume = v / 100.0
	_changed()
	if key != "music_volume":
		sfx_tick()   # hear the new level while dragging

func _changed() -> void:
	GameSettings.apply_global()
	GameSettings.apply_scene(get_tree().current_scene)
	GameSettings.save()
	if _saved_tween != null:
		_saved_tween.kill()
	%SavedPill.modulate.a = 1.0
	_saved_tween = create_tween()
	_saved_tween.tween_interval(1.2)
	_saved_tween.tween_property(%SavedPill, "modulate:a", 0.0, 0.4)

func _on_name_submitted(_t: String) -> void:
	_commit_name()

func _commit_name() -> void:
	var clean := ""
	for ch in %NameEdit.text.strip_edges().to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_":
			clean += ch
	if clean.length() < 3:
		%NameEdit.text = PlayerData.player_name
		toast.emit("NAME NEEDS 3+ LETTERS OR NUMBERS")
		return
	%NameEdit.text = clean
	if clean != PlayerData.player_name:
		PlayerData.set_player_name(clean.left(PlayerData.NAME_MAX))
		_changed()
		toast.emit("RACER NAME SAVED")

# ------------------------------------------------------------------ Free Race info + data
func _show_ai_info() -> void:
	BotDirector.ensure_loaded()
	var body := UIKit.vbox(10)
	var now := BotDirector.tier(BotDirector.effective(GameSession.track_scene))
	var cur := "AUTO" if BotDirector.mode == "auto" else BotDirector.mode.to_upper()
	body.add_child(UIKit.colored("RIVALS RIGHT NOW:  %s  (%s)" % [now["name"], cur], 28, now["color"], HORIZONTAL_ALIGNMENT_CENTER))
	for line in [
		"AUTO  -  The rivals learn from you. Win and they get faster and cleaner. Lose or quit while behind and they ease off.",
		"EASY / NORMAL / HARD / INSANE  -  A fixed level that never changes. Pick it on the track screen.",
		"LEVELS  -  ROOKIE, AMATEUR, PRO, ELITE, LEGEND. Every track has its own level too, so a new track starts a bit easier.",
		"Winning by a lot raises the level more than winning by a nose.",
		"Online matches are real players only, so this level never applies there.",
	]:
		body.add_child(modal_text(line, 22))
	body.add_child(modal_buttons([
		["RESET FREE RACE DATA", &"RedButton", _ask_reset_free],
		["CLOSE", &"TabButton", close_modal],
	]))
	open_modal("AI DIFFICULTY", body, 1440)

func _ask_reset_free() -> void:
	var body := UIKit.vbox(24)
	body.add_child(modal_text("Delete your Free Race medals, best laps, ghosts, challenges and AI level?", 26))
	body.add_child(modal_text("Coins, XP and your profile are NOT touched.", 26))
	body.add_child(modal_buttons([
		["CANCEL", &"TabButton", close_modal],
		["DELETE", &"RedButton", _do_reset_free],
	]))
	open_modal("RESET FREE RACE", body)

func _do_reset_free() -> void:
	close_modal()
	FreeRaceData.reset_all()
	BotDirector.reset_all()
	toast.emit("FREE RACE DATA RESET")

func _ask_reset() -> void:
	var body := UIKit.vbox(24)
	body.add_child(modal_text("Put every setting back to its default value?", 26))
	body.add_child(modal_buttons([
		["CANCEL", &"TabButton", close_modal],
		["RESET", &"RedButton", _do_reset],
	]))
	open_modal("RESET SETTINGS", body)

func _do_reset() -> void:
	close_modal()
	GameSettings.reset_defaults()
	GameSettings.apply_scene(get_tree().current_scene)
	_build()
	toast.emit("SETTINGS RESET")
