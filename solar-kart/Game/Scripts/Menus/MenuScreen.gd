class_name MenuScreen
extends Control

## Base for the menu screens run by MenuFlow: navigation signals, the shared
## header (back button + coin/gem pills), a simple modal and sound helpers.

signal navigate(screen: String)
signal toast(text: String)

## Where the back button / Esc goes.
@export var back_target := "title"

var _modal: Control = null
var _audio: Node = null

func _ready() -> void:
	PlayerData.ensure_loaded()
	var back := get_node_or_null("%BackButton") as BaseButton
	if back != null:
		back.pressed.connect(go_back)
	WebBridge.on("wallet_state", _on_wallet_state_header)
	_setup()
	refresh_header()

## Override in screens instead of _ready.
func _setup() -> void:
	pass

## Called by MenuFlow when the screen slides in.
func on_enter() -> void:
	refresh_header()

## Called by MenuFlow on Esc / Android back. Return true if handled here.
func on_back() -> bool:
	if _modal != null:
		close_modal()
		return true
	go_back()
	return true

func go_back() -> void:
	navigate.emit(back_target)

func _on_wallet_state_header(_d: Dictionary) -> void:
	refresh_header()

func refresh_header() -> void:
	var c := get_node_or_null("%CoinValue") as Label
	if c != null:
		c.text = UIKit.fmt(PlayerData.coins)
	var g := get_node_or_null("%GemValue") as Label
	if g != null:
		g.text = UIKit.fmt(PlayerData.gems)

# ------------------------------------------------------------------ sounds
func sfx(kind: String) -> void:
	if _audio == null:
		_audio = get_tree().root.find_child("ArcadeAudio", true, false)
	if _audio == null:
		return
	match kind:
		"click":
			if GameSettings.menu_sounds and _audio.has_method("play_ui_click"):
				_audio.play_ui_click()
		"coin":
			if _audio.has_method("play_coin"):
				_audio.play_coin()
		"nitro":
			if _audio.has_method("play_nitro_cell"):
				_audio.play_nitro_cell()
		"error":
			if _audio.has_method("play_oob_warning"):
				_audio.play_oob_warning()

## Horn preview (same sound the kart makes in the race).
func play_horn(pitch: float) -> void:
	var wav := KartStyler.horn_stream(pitch)
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.volume_db = -6.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

# ------------------------------------------------------------------ modal
func open_modal(title: String, content: Control, width := 760.0) -> PanelContainer:
	close_modal(true)
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.06, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var box := UIKit.panel(&"CardGold")
	box.custom_minimum_size = Vector2(width, 0)
	var col := UIKit.vbox(18)
	var head := UIKit.hbox(14, BoxContainer.ALIGNMENT_CENTER)
	head.add_child(UIKit.icon("ico_flag", 44))
	head.add_child(UIKit.label(title, 46, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var flag_r := UIKit.icon("ico_flag", 44)
	flag_r.flip_h = true
	head.add_child(flag_r)
	col.add_child(head)
	col.add_child(content)
	box.add_child(col)
	center.add_child(box)
	add_child(overlay)
	_modal = overlay
	overlay.modulate.a = 0.0
	box.pivot_offset = Vector2(width * 0.5, 200)
	box.scale = Vector2(0.85, 0.85)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(overlay, "modulate:a", 1.0, 0.16)
	tw.tween_property(box, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return box

func _on_dim_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		close_modal()

func close_modal(instant := false) -> void:
	if _modal == null:
		return
	var m := _modal
	_modal = null
	if instant:
		m.queue_free()
		return
	var tw := create_tween()
	tw.tween_property(m, "modulate:a", 0.0, 0.14)
	tw.tween_callback(m.queue_free)

## Row of buttons for modals: [["TEXT", &"Variation", callable], ...]
func modal_buttons(defs: Array) -> HBoxContainer:
	var row := UIKit.hbox(24, BoxContainer.ALIGNMENT_CENTER)
	for d in defs:
		var b := UIKit.button(d[0], d[1], d[3] if d.size() > 3 else "", 32)
		b.custom_minimum_size = Vector2(280, 84)
		b.pressed.connect(d[2])
		row.add_child(b)
	return row
