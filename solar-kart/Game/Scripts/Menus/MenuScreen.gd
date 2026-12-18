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
	# Pill 1 = SGA in the wallet, pill 2 (was "gems") = coins earned by racing.
	var c := get_node_or_null("%CoinValue") as Label
	if c != null:
		c.text = UIKit.fmt(PlayerData.spendable_sga())   # wallet + unclaimed
		_set_pill_icon(c, "ico_sga")
	# Pill 2 (old race coins) is gone: SGA is the only currency.
	var g := get_node_or_null("%GemValue") as Label
	if g != null:
		var pill := g.get_parent().get_parent() as Control
		if pill != null:
			pill.visible = false

static func _set_pill_icon(value_label: Label, icon_name: String) -> void:
	var icon := value_label.get_parent().get_node_or_null("Icon") as TextureRect
	if icon != null:
		icon.texture = UIKit.tex(icon_name)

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
			if _audio.has_method("play_ui_error"):
				_audio.play_ui_error()
			elif _audio.has_method("play_oob_warning"):
				_audio.play_oob_warning()
		"tick":
			if GameSettings.menu_sounds and _audio.has_method("play_ui_tick"):
				_audio.play_ui_tick()

func sfx_tick() -> void:
	sfx("tick")

## Category the shop should open on next (set by the garage "GET" buttons).
static var shop_focus := ""
## Item the shop should open the buy window for (set by the garage "BUY" button).
static var shop_buy := ""
## Item the garage should put on the kart as a 3D preview (set by the shop "PREVIEW" button).
static var preview_item := ""

## Adds a category tab (copy of an existing one) to a tab column built in the
## scene, before `before_id`, and makes every tab `height` tall so they still fit.
func add_category_tab(column: Container, id: String, text: String, icon_name: String, before_id: String, height: float) -> void:
	if column.has_node(id):
		return
	var src := column.get_node_or_null(before_id) as Button
	if src == null:
		return
	var b := src.duplicate(0) as Button   # 0 = no signal connections copied
	b.name = id
	b.text = text
	b.icon = UIKit.tex(icon_name)
	column.add_child(b)
	column.move_child(b, src.get_index())
	for c in column.get_children():
		(c as Control).custom_minimum_size.y = height

## Horn preview (same sound the kart makes in the race).
func play_horn(horn_id: String) -> void:
	var wav := KartStyler.horn_for(horn_id)
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.volume_db = -2.0
	p.bus = &"SFX"
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

# ------------------------------------------------------------------ modal
## One centred line of text for a window.
func modal_text(text: String, size := 26) -> Label:
	var l := UIKit.line(text, size, &"ArcSub")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func open_modal(title: String, content: Control, width := 1060.0) -> PanelContainer:
	close_modal(true)
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.012, 0.035, 0.8)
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
	var head := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	head.add_child(UIKit.label(title, 50, &"ArcDialogTitle", HORIZONTAL_ALIGNMENT_CENTER))
	var accent := ColorRect.new()
	accent.color = NeonUI.CYAN
	accent.custom_minimum_size = Vector2(72, 4)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(accent)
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
	var many := defs.size() > 3   # shrink so 4-5 buttons still fit the window
	for d in defs:
		var b := UIKit.button(d[0], d[1], d[3] if d.size() > 3 else "", 24 if many else 32)
		b.custom_minimum_size = Vector2(220 if many else 280, 84)
		b.pressed.connect(d[2])
		row.add_child(b)
	return row
