extends CanvasLayer

## Pause menu (PauseMenu.tscn - every button, row and slider is a node you can edit).
## Opened by ESC / M / the HUD pause button (via RaceHUD) or START on a gamepad; closed
## with ESC, START, B or RESUME. Keeps running while the game is paused.
##
## Left: RESUME / RESTART / MAIN MENU. Right: quick settings in three tabs:
##   CONTROLS  touch buttons on/off, steering (buttons / tilt), tilt sensitivity, AUTO GAS,
##             button size + see-through (live preview: the menu fades while you drag)
##   SOUND     mute, master, music, effects
##   GAME      camera shake, rumble, quality, ghost
## Every change is saved at once (GameSettings) and applied live.
## Also owns the race scene's PadNav, which drives this menu and the results screen.

const MENU_SCENE := "res://Game/Scenes/Menus/MenuFlow.tscn"
const TiltInput := preload("res://Game/Scripts/TiltInput.gd")

const TAB_PAGES := {"TabControls": "ControlsPage", "TabAudio": "AudioPage", "TabGame": "GamePage"}

var _pad: PadNav
var _tab := "TabControls"
var _syncing := false             # true while the menu fills its controls (no "changed" sounds)
var _audio: Node = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	%ResumeButton.pressed.connect(resume)
	%RestartButton.pressed.connect(_on_restart)
	%MenuButton.pressed.connect(_on_menu)
	%RestartButton.visible = not GameSession.online   # no restarts inside a live online match
	for t in TAB_PAGES:
		(get_node("%" + t) as Button).pressed.connect(_show_tab.bind(t))
	_wire_settings()
	_set_quit_note()
	_pad = PadNav.new()
	_pad.name = "PadNav"
	_pad.release_when_idle = true
	add_child(_pad)
	_pad.setup(get_parent(), _pad_scope)
	_pad.back_pressed.connect(_on_pad_back)
	_pad.focus_moved.connect(_on_pad_focus)

# ------------------------------------------------------------------ settings wiring
func _wire_settings() -> void:
	# CONTROLS
	_segment(["TouchAuto", "TouchOn", "TouchOff"], func(i): GameSettings.touch_controls = i)
	_segment(["SteerButtons", "SteerTilt"], func(i):
		GameSettings.tilt_steer = i == 1
		if GameSettings.tilt_steer:
			TiltInput.start())           # iPhone: the next tap asks for motion-sensor permission
	_slider(%TiltSlider, %TiltValue, func(v): GameSettings.tilt_sens = v / 100.0)
	%AutoGas.toggled.connect(func(on): _change(func(): GameSettings.auto_gas = on))
	_slider(%SizeSlider, %SizeValue, func(v): GameSettings.touch_scale = v / 100.0, true)
	_slider(%OpacitySlider, %OpacityValue, func(v): GameSettings.touch_opacity = v / 100.0, true)
	%ResetButtons.pressed.connect(func():
		_change(func(): GameSettings.reset_touch_layout())
		_sync())
	# SOUND
	%MuteAll.toggled.connect(func(on): _change(func(): GameSettings.mute_all = on))
	_slider(%MasterSlider, %MasterValue, func(v): GameSettings.master_volume = v / 100.0)
	_slider(%MusicSlider, %MusicValue, func(v): GameSettings.music_volume = v / 100.0)
	_slider(%SfxSlider, %SfxValue, func(v): GameSettings.sfx_volume = v / 100.0)
	# GAME
	%CameraShake.toggled.connect(func(on): _change(func(): GameSettings.camera_shake = on))
	_segment(["Rumble0", "Rumble1", "Rumble2", "Rumble3"], func(i):
		GameSettings.rumble = i
		GameSettings.vibration = i > 0
		Haptics.play("test"))
	_segment(["Quality0", "Quality1", "Quality2", "Quality3"], func(i):
		GameSettings.quality = i
		GameSettings.auto_level = -1)
	%Ghost.toggled.connect(func(on): _change(func(): GameSettings.ghost = on))

## A row of buttons where one is picked (gold).
func _segment(names: Array, apply: Callable) -> void:
	for i in names.size():
		(get_node("%" + str(names[i])) as Button).pressed.connect(func():
			_change(apply.bind(i))
			_sync())

## Slider + "100%" label. Size / see-through sliders fade the menu while dragged so the
## buttons behind it can be seen changing.
func _slider(s: HSlider, value_label: Label, apply: Callable, preview := false) -> void:
	s.value_changed.connect(func(v: float):
		value_label.text = "%d%%" % int(round(v))
		if not _syncing:
			apply.call(v)
			_applied(false, false))      # (sliders: no scene re-scan while dragging)
	s.drag_ended.connect(func(_changed: bool):
		_click()
		if preview:
			_preview(false))
	if preview:
		s.drag_started.connect(_preview.bind(true))

func _change(apply: Callable) -> void:
	if _syncing:
		return
	apply.call()
	_applied(true)

## Save + apply a change everywhere that cares, right now.
func _applied(with_click: bool, whole_scene := true) -> void:
	GameSettings.save()
	GameSettings.apply_global()
	var scene := get_tree().current_scene
	if scene != null and whole_scene:
		GameSettings.apply_scene(scene)      # quality / shadows / pixel look
	var tc := get_parent().get_node_or_null("TouchControls")
	if tc != null and tc.has_method("apply_settings"):
		tc.apply_settings()
	if with_click:
		_click()
	_refresh_rows()

## Live preview while dragging BUTTON SIZE / OPACITY: everything but the settings panel fades.
func _preview(on: bool) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(%Dim, "color:a", 0.0 if on else 0.84, 0.15)
	tw.tween_property(%Actions, "modulate:a", 0.0 if on else 1.0, 0.15)
	tw.tween_property(%Header, "modulate:a", 0.0 if on else 1.0, 0.15)
	tw.tween_property(%Options, "modulate:a", 0.55 if on else 1.0, 0.15)   # see the right-hand buttons through it

## Fill every control from the saved settings (without triggering changes).
func _sync() -> void:
	_syncing = true
	_pick(["TouchAuto", "TouchOn", "TouchOff"], GameSettings.touch_controls)
	_pick(["SteerButtons", "SteerTilt"], 1 if GameSettings.tilt_steer else 0)
	%TiltSlider.value = round(GameSettings.tilt_sens * 100.0)
	%AutoGas.set_pressed_no_signal(GameSettings.auto_gas)
	%SizeSlider.value = round(GameSettings.touch_scale * 100.0)
	%OpacitySlider.value = round(GameSettings.touch_opacity * 100.0)
	%MuteAll.set_pressed_no_signal(GameSettings.mute_all)
	%MasterSlider.value = round(GameSettings.master_volume * 100.0)
	%MusicSlider.value = round(GameSettings.music_volume * 100.0)
	%SfxSlider.value = round(GameSettings.sfx_volume * 100.0)
	%CameraShake.set_pressed_no_signal(GameSettings.camera_shake)
	_pick(["Rumble0", "Rumble1", "Rumble2", "Rumble3"], GameSettings.rumble)
	_pick(["Quality0", "Quality1", "Quality2", "Quality3"], GameSettings.quality)
	%Ghost.set_pressed_no_signal(GameSettings.ghost)
	_syncing = false
	_refresh_rows()

func _pick(names: Array, index: int) -> void:
	for i in names.size():
		(get_node("%" + str(names[i])) as Button).theme_type_variation = &"GoldButton" if i == index else &"TabButton"

## Rows that only make sense in some cases.
func _refresh_rows() -> void:
	var touch := GameSettings.show_touch_controls()
	var tilt_ok := TiltInput.supported()
	%SteerRow.visible = touch and tilt_ok
	%TiltRow.visible = touch and tilt_ok and GameSettings.tilt_steer
	for r in [%GasRow, %SizeRow, %OpacityRow, %ResetButtons]:
		r.visible = touch
	%NoTouch.visible = not touch
	%GhostRow.visible = not GameSession.online and GameSession.mode != "competitive"
	%Hint.visible = not DisplayServer.is_touchscreen_available()

func _show_tab(tab: String) -> void:
	if tab != _tab:
		_click()
	_tab = tab
	for t in TAB_PAGES:
		(get_node("%" + t) as Button).theme_type_variation = &"GoldButton" if t == tab else &"TabButton"
		(get_node("%" + str(TAB_PAGES[t])) as Control).visible = t == tab

func _click() -> void:
	if _syncing or not GameSettings.menu_sounds:
		return
	if _audio == null:
		_audio = get_tree().root.find_child("ArcadeAudio", true, false)
	if _audio != null and _audio.has_method("play_ui_click"):
		_audio.play_ui_click()

# ------------------------------------------------------------------ race info + notes
func _set_race_info() -> void:
	var parts: Array[String] = []
	var scene := get_tree().current_scene
	if scene != null:
		var nm := str(PlayerData.TRACK_NAMES.get(NetProto.track_key(scene.scene_file_path), ""))
		if nm != "":
			parts.append(nm)
	var rm := get_tree().root.find_child("RaceManager", true, false)
	if rm != null and rm.get("current_lap") != null:
		var laps := int(rm.get("total_laps"))
		if laps > 0 and laps < 99:
			parts.append("LAP %d/%d" % [clampi(int(rm.get("current_lap")), 1, laps), laps])
		var racers := int(rm.get("total_racers"))
		if racers > 1:
			parts.append("%s OF %d" % [PlayerData.ordinal(int(rm.get("player_place"))), racers])
	if GameSession.online:
		parts.append("ONLINE")
	%RaceInfo.text = "   -   ".join(parts)
	%RaceInfo.visible = not parts.is_empty()

## Free Race (Race / Elimination) or online: tell the player what leaving means.
func _set_quit_note() -> void:
	var text := ""
	if GameSession.online:
		text = "ONLINE MATCH: THE RACE KEEPS GOING. LEAVING = NO PRIZE"
	elif GameSession.mode != "competitive":
		FreeRaceData.ensure_loaded()
		if FreeRaceData.mode == "race" or FreeRaceData.mode == "elimination":
			text = "QUITTING WHILE BEHIND COUNTS AS A LOSS"
	%Note.text = text
	%Note.visible = text != ""

# ------------------------------------------------------------------ gamepad
## Pause menu while paused, the results screen once the race is over, else nothing.
func _pad_scope() -> Control:
	if visible:
		_pad.back_hint = "RESUME"
		return %Body
	var r := _results_root()
	if r != null:
		_pad.back_hint = "MENU"
	return r

func _results_root() -> Control:
	var fin := get_parent().get_node_or_null("RaceFinishScreen")
	if fin != null:
		var r: Variant = fin.get("_results")
		if is_instance_valid(r) and r is Control and (r as Control).visible:
			return r as Control
	return null

## B: resume when paused; on the results screen jump to MAIN MENU (A confirms).
func _on_pad_back() -> void:
	if visible:
		resume()
		return
	var r := _results_root()
	if r != null:
		var menu := r.find_child("MenuButton", true, false) as Control
		if menu != null:
			menu.grab_focus()

func _on_pad_focus(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(c, "scale", Vector2(1.05, 1.05), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.14)

# ------------------------------------------------------------------ open / close
func toggle() -> void:
	if visible:
		resume()
	else:
		open()

func open() -> void:
	visible = true
	get_tree().paused = not GameSession.online   # online: other players keep racing, so we can't freeze
	_set_race_info()
	_sync()
	_show_tab("TabControls" if GameSettings.show_touch_controls() else "TabAudio")
	%Dim.color.a = 0.84
	%Actions.modulate.a = 1.0
	%Header.modulate.a = 1.0
	# pop in: each panel fades in from 96% size, a beat apart (scale + fade only, so the
	# containers keep full control of the layout)
	var i := 0
	for c: Control in [%Header, %Actions, %Options]:
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2(0.96, 0.96)
		c.modulate.a = 0.0
		var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.set_ignore_time_scale(true)
		tw.tween_property(c, "scale", Vector2.ONE, 0.24).set_delay(i * 0.04)
		tw.tween_property(c, "modulate:a", 1.0, 0.16).set_delay(i * 0.04)
		i += 1
	%ResumeButton.grab_focus()

func resume() -> void:
	visible = false
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	# Gamepad: START toggles, B closes.
	if event.is_action_pressed("pause_menu") and event is InputEventJoypadButton:
		if not visible and _race_over():
			return
		toggle()
		get_viewport().set_input_as_handled()
		return
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.keycode == KEY_P or event.keycode == KEY_M):
		resume()
		get_viewport().set_input_as_handled()

func _race_over() -> bool:
	var rm := get_tree().root.find_child("RaceManager", true, false)
	if rm == null or rm.get("state") == null:
		return false
	return int(rm.get("state")) == 3   # RaceManager.RaceState.FINISHED

func _abandon_race() -> void:
	var rm := get_tree().root.find_child("RaceManager", true, false)
	if rm != null and rm.has_method("abandon"):
		rm.abandon()

func _on_restart() -> void:
	_abandon_race()
	resume()
	Engine.time_scale = 1.0
	var rm := get_tree().root.find_child("RaceManager", true, false)
	if rm != null and rm.has_method("restart_race"):
		rm.restart_race()

func _on_menu() -> void:
	_abandon_race()
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(MENU_SCENE)
