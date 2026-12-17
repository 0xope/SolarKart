class_name WalletGate
extends Control

## Window shown when a player without a wallet picks Competitive.
## Competitive (entry fee + SGA prizes) always needs a connected wallet.
## Same look as the game's other modal windows. MenuFlow listens for:
##   continue_competitive -> wallet connected, go on to the online lobby
##   play_free            -> player chose a free race instead
##   closed               -> dismissed (cancel, tap outside, Esc)

signal continue_competitive
signal play_free
signal closed

const CARD_W := 1060.0

var _title: Label
var _body: VBoxContainer
var _done := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.012, 0.035, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := UIKit.panel(&"CardGold")
	box.custom_minimum_size = Vector2(CARD_W, 0)
	var col := UIKit.vbox(18)
	var head := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	_title = UIKit.label("", 50, &"ArcDialogTitle", HORIZONTAL_ALIGNMENT_CENTER)
	head.add_child(_title)
	var accent := ColorRect.new()
	accent.color = NeonUI.CYAN
	accent.custom_minimum_size = Vector2(72, 4)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(accent)
	col.add_child(head)
	_body = UIKit.vbox(16)
	col.add_child(_body)
	box.add_child(col)
	center.add_child(box)

	WebBridge.on("wallet_state", _on_wallet_state)
	if PlayerData.wallet_connected:
		_build_connected()
	else:
		_build_ask()

	modulate.a = 0.0
	box.pivot_offset = Vector2(CARD_W * 0.5, 200)
	box.scale = Vector2(0.85, 0.85)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.16)
	tw.tween_property(box, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _buttons(defs: Array) -> HBoxContainer:
	var row := UIKit.hbox(24, BoxContainer.ALIGNMENT_CENTER)
	for d in defs:
		var b := UIKit.button(d[0], d[1], "", 30)
		b.custom_minimum_size = Vector2(300, 84)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(d[2])
		row.add_child(b)
	return row

func _build_ask() -> void:
	UIKit.clear(_body)
	_title.text = "WALLET NEEDED"
	var t := UIKit.line("Competitive races pay real SGA prizes, so you need a wallet to enter and to receive your winnings.", 24)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(t)
	_body.add_child(WalletPicker.new())
	_body.add_child(_buttons([
		["CANCEL", &"TabButton", dismiss],
		["FREE RACE", &"TabButton", _close_then.bind(play_free)],
	]))

func _build_connected() -> void:
	UIKit.clear(_body)
	_title.text = "WALLET CONNECTED"
	var wname := PlayerData.wallet_name.to_upper() if PlayerData.wallet_name != "" else "WALLET"
	_body.add_child(UIKit.label("%s  ·  %s" % [wname, PlayerData.short_address()], 28, &"CyanLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var pill_row := UIKit.hbox(0, BoxContainer.ALIGNMENT_CENTER)
	pill_row.add_child(UIKit.value_pill("ico_sga", UIKit.fmt(PlayerData.coins) + " SGA", 28, UIKit.GOLD))
	_body.add_child(pill_row)
	var row := _buttons([["CONTINUE", &"GoldButton", _close_then.bind(continue_competitive)]])
	_body.add_child(row)
	(row.get_child(0) as Button).call_deferred("grab_focus")

func _on_wallet_state(_d: Dictionary) -> void:
	if _done or not is_inside_tree():
		return
	if PlayerData.wallet_connected:
		_build_connected()

func dismiss() -> void:
	_close_then(closed)

func _close_then(sig: Signal) -> void:
	if _done:
		return
	_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.14)
	tw.tween_callback(_emit_and_free.bind(sig))

func _emit_and_free(sig: Signal) -> void:
	sig.emit()
	queue_free()

func _on_dim_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		dismiss()

## MenuFlow forwards Esc / Android back here.
func on_back() -> void:
	dismiss()
