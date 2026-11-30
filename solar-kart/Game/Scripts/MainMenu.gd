class_name MainMenu
extends Control

@export var track_scene_path := "res://Game/Scenes/TropicalTrack.tscn"

# Currency & profile state
var coins: int = 1250
var gems: int = 50
var current_kart: String = "Red Fury"
var player_name: String = "Player123"

# Audio helper
var _audio: Node

# Buttons
@onready var background: TextureRect = $Background
@onready var buttons_layer: Control = $ButtonsLayer

@onready var btn_play: Button = $ButtonsLayer/PlayButton
@onready var btn_leaderboard: Button = $ButtonsLayer/LeaderboardButton
@onready var btn_garage: Button = $ButtonsLayer/GarageButton
@onready var btn_shop: Button = $ButtonsLayer/ShopButton
@onready var btn_wallet: Button = $ButtonsLayer/WalletButton
@onready var btn_how_to_play: Button = $ButtonsLayer/HowToPlayButton
@onready var btn_settings: Button = $ButtonsLayer/SettingsButton
@onready var btn_profile: Button = $ButtonsLayer/ProfileButton
@onready var btn_coin_plus: Button = $ButtonsLayer/CoinPlusButton
@onready var btn_gem_plus: Button = $ButtonsLayer/GemPlusButton

# Modals
@onready var modals_layer: Control = $ModalsLayer
@onready var backdrop: ColorRect = $ModalsLayer/Backdrop
@onready var modal_leaderboard: PanelContainer = $ModalsLayer/LeaderboardModal
@onready var modal_garage: PanelContainer = $ModalsLayer/GarageModal
@onready var modal_shop: PanelContainer = $ModalsLayer/ShopModal
@onready var modal_wallet: PanelContainer = $ModalsLayer/WalletModal
@onready var modal_how_to_play: PanelContainer = $ModalsLayer/HowToPlayModal
@onready var modal_settings: PanelContainer = $ModalsLayer/SettingsModal
@onready var modal_profile: PanelContainer = $ModalsLayer/ProfileModal

var _active_modal: Control = null

func _ready() -> void:
	# Initialize audio
	_audio = ArcadeAudio.new()
	_audio.name = "ArcadeAudio"
	add_child(_audio)

	# Connect interactive buttons
	_setup_buttons()

	# Connect modal close & action buttons
	_setup_modal_buttons()

	# Hide all modals initially
	if modals_layer:
		modals_layer.visible = false

	if backdrop:
		backdrop.modulate.a = 0.0
		if not backdrop.gui_input.is_connected(_on_backdrop_gui_input):
			backdrop.gui_input.connect(_on_backdrop_gui_input)

	for m in [modal_leaderboard, modal_garage, modal_shop, modal_wallet, modal_how_to_play, modal_settings, modal_profile]:
		if m != null:
			m.visible = false

func _setup_buttons() -> void:
	var buttons: Array[Button] = [
		btn_play, btn_leaderboard, btn_garage, btn_shop,
		btn_wallet, btn_how_to_play, btn_settings, btn_profile,
		btn_coin_plus, btn_gem_plus
	]

	for btn in buttons:
		if btn == null:
			continue
		var is_play: bool = (btn == btn_play)
		var enter_cb = _on_button_hover.bind(btn, is_play)
		
		if not btn.mouse_entered.is_connected(enter_cb):
			btn.mouse_entered.connect(enter_cb)
		var exit_cb = _on_button_unhover.bind(btn)
		
		if not btn.mouse_exited.is_connected(exit_cb):
			btn.mouse_exited.connect(exit_cb)

	# Connect actions
	if btn_play and not btn_play.pressed.is_connected(_on_play_pressed):
		btn_play.pressed.connect(_on_play_pressed)
	if btn_leaderboard and not btn_leaderboard.pressed.is_connected(_on_leaderboard_pressed):
		btn_leaderboard.pressed.connect(_on_leaderboard_pressed)
	if btn_garage and not btn_garage.pressed.is_connected(_on_garage_pressed):
		btn_garage.pressed.connect(_on_garage_pressed)
	if btn_shop and not btn_shop.pressed.is_connected(_on_shop_pressed):
		btn_shop.pressed.connect(_on_shop_pressed)
	if btn_wallet and not btn_wallet.pressed.is_connected(_on_wallet_pressed):
		btn_wallet.pressed.connect(_on_wallet_pressed)
	if btn_how_to_play and not btn_how_to_play.pressed.is_connected(_on_how_to_play_pressed):
		btn_how_to_play.pressed.connect(_on_how_to_play_pressed)
	if btn_settings and not btn_settings.pressed.is_connected(_on_settings_pressed):
		btn_settings.pressed.connect(_on_settings_pressed)
	if btn_profile and not btn_profile.pressed.is_connected(_on_profile_pressed):
		btn_profile.pressed.connect(_on_profile_pressed)
	if btn_coin_plus and not btn_coin_plus.pressed.is_connected(_on_shop_pressed):
		btn_coin_plus.pressed.connect(_on_shop_pressed)
	if btn_gem_plus and not btn_gem_plus.pressed.is_connected(_on_shop_pressed):
		btn_gem_plus.pressed.connect(_on_shop_pressed)

func _on_leaderboard_pressed() -> void: _open_modal(modal_leaderboard)

func _on_garage_pressed() -> void: _open_modal(modal_garage)

func _on_shop_pressed() -> void: _open_modal(modal_shop)

func _on_wallet_pressed() -> void: _open_modal(modal_wallet)

func _on_how_to_play_pressed() -> void: _open_modal(modal_how_to_play)

func _on_settings_pressed() -> void: _open_modal(modal_settings)

func _on_profile_pressed() -> void: _open_modal(modal_profile)

func _setup_modal_buttons() -> void:
	var modals := [modal_leaderboard, modal_garage, modal_shop, modal_wallet, modal_how_to_play, modal_settings, modal_profile]
	for m in modals:
		if m == null:
			continue

		var close_btn: Button = m.find_child("CloseButton", true, false) as Button
		if close_btn != null and not close_btn.pressed.is_connected(close_active_modal):
			close_btn.pressed.connect(close_active_modal)

	# Garage Equip buttons
	if modal_garage:
		var card1_btn := modal_garage.get_node_or_null("VBox/KartsHBox/KartCard1/CardVBox/EquipButton") as Button
		var card2_btn := modal_garage.get_node_or_null("VBox/KartsHBox/KartCard2/CardVBox/EquipButton") as Button

		if card1_btn:
			card1_btn.pressed.connect(func():
				_equip_kart("Red Fury", card1_btn, card2_btn)
			)

		if card2_btn:
			card2_btn.pressed.connect(func():
				_equip_kart("Sand Hopper", card2_btn, card1_btn)
			)

	# Shop claim / buy buttons
	if modal_shop:
		var item1_btn := modal_shop.get_node_or_null("VBox/Item1/BuyButton") as Button
		var item2_btn := modal_shop.get_node_or_null("VBox/Item2/BuyButton") as Button
		var item3_btn := modal_shop.get_node_or_null("VBox/Item3/BuyButton") as Button
		if item1_btn:
			item1_btn.pressed.connect(func(): _claim_shop_reward(500, 0))
		if item2_btn:
			item2_btn.pressed.connect(func(): _claim_shop_reward(1500, 0))
		if item3_btn:
			item3_btn.pressed.connect(func(): _claim_shop_reward(0, 50))

	# Profile name edit
	if modal_profile:
		var name_edit := modal_profile.get_node_or_null("VBox/NameEdit") as LineEdit
		
		if name_edit:
			name_edit.text_changed.connect(func(new_text: String):
				if new_text.strip_edges() != "":
					player_name = new_text.strip_edges()
			)

func _equip_kart(kart_name: String, active_btn: Button, other_btn: Button) -> void:
	current_kart = kart_name
	if _audio != null and _audio.has_method("play_ui_click"):
		_audio.play_ui_click()
	if active_btn:
		active_btn.text = "✔ EQUIPPED"
	if other_btn:
		other_btn.text = "SWITCH TO " + ("SAND HOPPER" if kart_name == "Red Fury" else "RED FURY")

func _claim_shop_reward(coin_gain: int, gem_gain: int) -> void:
	coins += coin_gain
	gems += gem_gain
	if _audio != null and _audio.has_method("play_coin"):
		_audio.play_coin()
	elif _audio != null and _audio.has_method("play_ui_click"):
		_audio.play_ui_click()

func _on_button_hover(btn: Button, is_play: bool) -> void:
	if _audio != null and _audio.has_method("play_ui_hover"):
		_audio.play_ui_hover()

	btn.pivot_offset = btn.size * 0.5
	var tween := create_tween()
	var target_scale := Vector2(1.025, 1.025) if is_play else Vector2(1.02, 1.02)
	tween.tween_property(btn, "scale", target_scale, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_button_unhover(btn: Button) -> void:
	btn.pivot_offset = btn.size * 0.5
	var tween := create_tween()
	tween.tween_property(btn, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_play_pressed() -> void:
	if _audio != null and _audio.has_method("play_ui_click"):
		_audio.play_ui_click()

	btn_play.pivot_offset = btn_play.size * 0.5
	var tween := create_tween()
	tween.tween_property(btn_play, "scale", Vector2(0.96, 0.96), 0.08)
	tween.tween_property(btn_play, "scale", Vector2(1.04, 1.04), 0.14)
	tween.tween_callback(func():
		var flash := ColorRect.new()
		flash.color = Color(1, 1, 1, 0)
		flash.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(flash)

		var f_tween := flash.create_tween()
		f_tween.tween_property(flash, "color:a", 1.0, 0.32)
		f_tween.tween_callback(func():
			get_tree().change_scene_to_file(track_scene_path)
		)
	)

func _open_modal(modal: Control) -> void:
	if modal == null:
		return

	if _audio != null and _audio.has_method("play_ui_click"):
		_audio.play_ui_click()

	if _active_modal != null and _active_modal != modal:
		_active_modal.visible = false

	_active_modal = modal
	modals_layer.visible = true
	modal.visible = true
	modal.pivot_offset = modal.size * 0.5
	modal.scale = Vector2(0.92, 0.92)
	modal.modulate.a = 0.0

	var tween := create_tween()
	tween.parallel().tween_property(backdrop, "modulate:a", 1.0, 0.2)
	tween.parallel().tween_property(modal, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(modal, "modulate:a", 1.0, 0.18)

func close_active_modal() -> void:
	if _active_modal == null:
		return

	if _audio != null and _audio.has_method("play_ui_hover"):
		_audio.play_ui_hover()

	var modal := _active_modal
	_active_modal = null

	var tween := create_tween()
	tween.parallel().tween_property(backdrop, "modulate:a", 0.0, 0.18)
	tween.parallel().tween_property(modal, "scale", Vector2(0.95, 0.95), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(modal, "modulate:a", 0.0, 0.18)
	tween.tween_callback(func():
		modal.visible = false
		modals_layer.visible = false
	)

func _on_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_active_modal()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _active_modal != null:
			close_active_modal()
