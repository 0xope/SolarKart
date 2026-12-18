class_name RaceHUD
extends CanvasLayer

# Top Left
@onready var lap_label: Label = $Root/TopLeft/LapPanel/LapLabel
@onready var timer_label: Label = $Root/TopLeft/TimePanel/TimerLabel

# Top Center
@onready var cp_label: Label = $Root/TopCenter/PosPanel/CpLabel

# Top Right
@onready var coin_label: Label = $Root/TopRight/CoinPanel/CoinLabel
@onready var pause_button: Button = $Root/TopRight/PauseButton

# Bottom Left (Speedometer)
@onready var speed_label: Label = $Root/BottomLeft/SpeedPanel/SpeedLabel

# Bottom Right (Nitro)
@onready var nitro_bar: ProgressBar = $Root/BottomRight/NitroContainer/NitroBar
@onready var nitro_label: Label = $Root/BottomRight/NitroContainer/NitroLabel
@onready var segments_hbox: HBoxContainer = $Root/BottomRight/NitroContainer/SegmentsHBox

# Center & Overlays
@onready var countdown_label: Label = $Root/Center/CountdownLabel
@onready var finish_panel: Control = $Root/Center/FinishPanel
@onready var final_time_label: Label = $Root/Center/FinishPanel/VBox/FinalTimeLabel
@onready var final_coins_label: Label = $Root/Center/FinishPanel/VBox/FinalCoinsLabel
@onready var restart_button: Button = $Root/Center/FinishPanel/VBox/RestartButton
@onready var menu_button: Button = $Root/Center/FinishPanel/VBox/MenuButton
@onready var respawn_flash: ColorRect = $Root/RespawnFlash
@onready var respawn_label: Label = $Root/RespawnFlash/RespawnLabel
@onready var oob_vignette: ColorRect = $Root/OOBVignette
@onready var oob_panel: PanelContainer = $Root/OOBPanel
@onready var oob_label: Label = $Root/OOBPanel/OOBLabel

var _race_manager: Node
var _kart: Node
var _is_countdown_active := false

func _ready() -> void:
	if finish_panel:
		finish_panel.visible = false
	if countdown_label:
		countdown_label.visible = false
	# Full-screen overlays stay hidden while see-through: a hidden rect costs nothing,
	# a see-through one still makes the graphics card touch every pixel.
	if respawn_flash:
		respawn_flash.modulate.a = 0.0
		respawn_flash.visible = false
	if oob_panel:
		oob_panel.visible = false
	if oob_vignette:
		oob_vignette.modulate.a = 0.0
		oob_vignette.visible = false

	if restart_button:
		restart_button.pressed.connect(_on_restart_pressed)
	if menu_button:
		menu_button.pressed.connect(_on_menu_pressed)
	if pause_button:
		pause_button.pressed.connect(_on_menu_pressed)

	call_deferred("_connect_signals")

func _on_menu_pressed() -> void:
	var pause := get_tree().root.find_child("PauseMenu", true, false)
	if pause != null and pause.has_method("toggle"):
		pause.toggle()
		return
	get_tree().change_scene_to_file("res://Game/Scenes/Menus/MenuFlow.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M or event.keycode == KEY_ESCAPE:
			_on_menu_pressed()
		elif event.keycode == KEY_R:
			if finish_panel and finish_panel.visible:
				_on_restart_pressed()

func _connect_signals() -> void:
	_race_manager = get_tree().root.find_child("RaceManager", true, false)
	_kart = get_tree().root.find_child("PlayerKart", true, false)

	if _race_manager != null:
		_race_manager.countdown_tick.connect(_on_countdown_tick)
		_race_manager.race_started.connect(_on_race_started)
		_race_manager.lap_completed.connect(_on_lap_completed)
		_race_manager.race_finished.connect(_on_race_finished)
		_race_manager.coins_changed.connect(_on_coins_changed)
		_race_manager.checkpoint_passed.connect(_on_checkpoint_passed)
		_race_manager.respawn_triggered.connect(_on_respawn_triggered)
		_race_manager.out_of_bounds_tick.connect(_on_out_of_bounds_tick)
		if _race_manager.has_signal("placement_changed"):
			_race_manager.placement_changed.connect(_on_placement_changed)
		if _race_manager.has_signal("race_result"):
			_race_manager.race_result.connect(_on_race_result)

	if _kart != null and "nitro" in _kart and _kart.nitro != null:
		_kart.nitro.charge_changed.connect(_on_nitro_charge_changed)
		_on_nitro_charge_changed(_kart.nitro.current_charge, _kart.nitro.max_charge)

func _process(delta: float) -> void:
	if _race_manager != null and _race_manager.get("state") == 1: # RACING
		var t: float = float(_race_manager.get("race_time"))
		_update_timer_display(t)

	if _kart != null and _kart.has_method("forward_speed"):
		var spd: float = maxf(0.0, _kart.forward_speed() * 3.6) # m/s to km/h
		if speed_label:
			speed_label.text = "%d" % int(spd)

	if _kart != null and _kart.has_method("is_nitro_active"):
		if _kart.is_nitro_active():
			if nitro_label:
				nitro_label.text = ">>> BOOSTING! <<<"
				nitro_label.modulate = Color(1.0, 0.4, 0.1)
		else:
			if nitro_label:
				nitro_label.text = "NITRO [%s]" % RaceHUDExtras.nitro_hint().trim_prefix("HOLD").strip_edges()
				nitro_label.modulate = Color(0.2, 0.85, 1.0)

func _update_timer_display(t: float) -> void:
	if timer_label == null:
		return
	var minutes := int(t / 60.0)
	var seconds := int(fmod(t, 60.0))
	var centiseconds := int(fmod(t, 1.0) * 100.0)
	timer_label.text = "%02d:%02d.%02d" % [minutes, seconds, centiseconds]

func _on_countdown_tick(text: String) -> void:
	if countdown_label == null:
		return
	countdown_label.text = text
	countdown_label.visible = true
	countdown_label.scale = Vector2(1.4, 1.4)
	countdown_label.modulate = Color(1.0, 0.85, 0.2) if text != "GO!" else Color(0.2, 1.0, 0.4)

	var tween := create_tween()
	tween.tween_property(countdown_label, "scale", Vector2(1.0, 1.0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_race_started() -> void:
	var tween := create_tween()
	tween.tween_interval(0.6)
	tween.tween_property(countdown_label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func(): countdown_label.visible = false)

func _on_lap_completed(lap: int, total: int) -> void:
	if lap_label:
		lap_label.text = "%d/%d" % [lap, total]
	if finish_panel:
		finish_panel.visible = false

func _on_checkpoint_passed(index: int, total: int) -> void:
	# Live race position is shown in cp_label instead (see _on_placement_changed).
	pass

func _on_placement_changed(place: int, total: int) -> void:
	if cp_label:
		cp_label.text = "%s / %d" % [_ordinal(place), total]
		cp_label.modulate = Color(1.0, 0.85, 0.2) if place == 1 else Color(1.0, 1.0, 1.0)

func _on_race_result(place: int, total: int, final_time: float) -> void:
	if finish_panel:
		finish_panel.visible = true
	var minutes := int(final_time / 60.0)
	var seconds := int(fmod(final_time, 60.0))
	var centiseconds := int(fmod(final_time, 1.0) * 100.0)
	if final_time_label:
		final_time_label.text = "%s PLACE  of  %d" % [_ordinal(place), total]
		final_time_label.modulate = Color(1.0, 0.85, 0.2) if place == 1 else Color(0.85, 0.9, 1.0)
	if final_coins_label and _race_manager != null:
		final_coins_label.text = "TIME %02d:%02d.%02d" % [minutes, seconds, centiseconds]

func _ordinal(n: int) -> String:
	match n:
		1: return "1ST"
		2: return "2ND"
		3: return "3RD"
		_: return "%dTH" % n

func _on_coins_changed(count: int) -> void:
	if coin_label:
		coin_label.text = "%d" % count

func _on_nitro_charge_changed(current: float, max_val: float) -> void:
	if nitro_bar:
		nitro_bar.max_value = max_val
		nitro_bar.value = current

	if segments_hbox:
		var frac = clampf(current / maxf(1.0, max_val), 0.0, 1.0)
		var active_count = int(ceil(frac * 5.0))
		for i in range(segments_hbox.get_child_count()):
			var seg: Control = segments_hbox.get_child(i) as Control
			if seg:
				if i < active_count:
					seg.modulate = Color(1.0, 1.0, 1.0, 1.0)
				else:
					seg.modulate = Color(0.2, 0.4, 0.6, 0.25)

func _on_out_of_bounds_tick(remaining: float, is_active: bool) -> void:
	if oob_panel == null or oob_label == null:
		return
	if is_active:
		oob_panel.visible = true
		oob_label.text = "⚠️ OUT OF TRACK! RETURN: %.1fs" % maxf(0.0, remaining)
		if remaining <= 1.0:
			oob_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.2))
		else:
			oob_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.15))
		if oob_vignette:
			oob_vignette.visible = true
			oob_vignette.modulate.a = 0.45 + 0.25 * sin(Time.get_ticks_msec() * 0.015)
	else:
		oob_panel.visible = false
		if oob_vignette:
			oob_vignette.modulate.a = 0.0
			oob_vignette.visible = false

func _on_respawn_triggered() -> void:
	if oob_panel:
		oob_panel.visible = false
	if oob_vignette:
		oob_vignette.modulate.a = 0.0
		oob_vignette.visible = false
	if respawn_flash:
		respawn_flash.visible = true
		respawn_flash.modulate.a = 0.92
		var tween := create_tween()
		tween.tween_property(respawn_flash, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_callback(respawn_flash.hide)

func _on_race_finished(final_time: float) -> void:
	if finish_panel:
		finish_panel.visible = true
	var minutes := int(final_time / 60.0)
	var seconds := int(fmod(final_time, 60.0))
	var centiseconds := int(fmod(final_time, 1.0) * 100.0)
	if final_time_label:
		final_time_label.text = "FINAL TIME: %02d:%02d.%02d" % [minutes, seconds, centiseconds]
	if final_coins_label and _race_manager != null:
		final_coins_label.text = "PICKUPS: %d" % int(_race_manager.get("coins"))

func _on_restart_pressed() -> void:
	if finish_panel:
		finish_panel.visible = false
	if _race_manager != null and _race_manager.has_method("restart_race"):
		_race_manager.restart_race()
