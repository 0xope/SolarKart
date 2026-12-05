extends CanvasLayer

## Pause menu. Opened by ESC / M / the HUD pause button (via RaceHUD) or
## START on a gamepad; closed with ESC, START, B or Resume. Keeps running
## while the game is paused. Also owns the race scene's PadNav, which drives
## this menu and the results screen with a gamepad.

const MENU_SCENE := "res://Game/Scenes/Menus/MenuFlow.tscn"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	%ResumeButton.pressed.connect(resume)
	%RestartButton.pressed.connect(_on_restart)
	%MenuButton.pressed.connect(_on_menu)
	%RestartButton.visible = not GameSession.online   # no restarts inside a live online match
	_apply_neon_style()
	_add_quit_note()
	_pad = PadNav.new()
	_pad.name = "PadNav"
	_pad.release_when_idle = true
	add_child(_pad)
	_pad.setup(get_parent(), _pad_scope)
	_pad.back_pressed.connect(_on_pad_back)
	_pad.focus_moved.connect(_on_pad_focus)

var _pad: PadNav

## Neon Circuit look: shared theme on the panel, Resume as the primary (cyan) button.
func _apply_neon_style() -> void:
	var panel := %Panel as Control
	if panel.theme == null and ResourceLoader.exists("res://Game/UI/SolarKartTheme.tres"):
		panel.theme = load("res://Game/UI/SolarKartTheme.tres")
	if panel is PanelContainer:
		(panel as PanelContainer).add_theme_stylebox_override("panel", NeonUI.style(NeonUI.CYAN, Color(0.02, 0.03, 0.07, 0.94), 2, 0.0, 0.25, 16))
	(%ResumeButton as Button).theme_type_variation = &"GoldButton"

## Free Race (Race / Elimination): tell the player that quitting while behind counts.
func _add_quit_note() -> void:
	if GameSession.online:
		var on := Label.new()
		on.text = "ONLINE MATCH: THE RACE KEEPS GOING. LEAVING = NO PRIZE"
		on.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		on.add_theme_font_size_override("font_size", 18)
		on.add_theme_color_override("font_color", NeonUI.ORANGE)
		%Panel.get_node("VBox").add_child(on)
		return
	if GameSession.mode == "competitive":
		return
	FreeRaceData.ensure_loaded()
	if FreeRaceData.mode != "race" and FreeRaceData.mode != "elimination":
		return
	var note := Label.new()
	note.text = "QUITTING WHILE BEHIND COUNTS AS A LOSS"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_color", NeonUI.ORANGE)
	%Panel.get_node("VBox").add_child(note)

## Pause panel while paused, the results screen once the race is over, else nothing.
func _pad_scope() -> Control:
	if visible:
		_pad.back_hint = "RESUME"
		return %Panel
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

func toggle() -> void:
	if visible:
		resume()
	else:
		open()

func open() -> void:
	visible = true
	get_tree().paused = not GameSession.online   # online: other players keep racing, so we can't freeze
	%Panel.pivot_offset = %Panel.size * 0.5
	%Panel.scale = Vector2(0.85, 0.85)
	create_tween().tween_property(%Panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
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
