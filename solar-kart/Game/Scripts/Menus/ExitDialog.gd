extends Control

## "Are you sure you want to leave Solar Kart?" window. MenuFlow opens it and listens for:
##   confirmed -> leave the game
##   closed    -> dismissed (cancel, tap outside, Esc / B)

signal confirmed
signal closed

var _done := false

func _ready() -> void:
	%CancelExit.pressed.connect(on_back)
	%Confirm.pressed.connect(_on_confirm)
	$Dim.gui_input.connect(_on_dim_input)
	modulate.a = 0.0
	var box := %Box as Control
	box.pivot_offset = box.custom_minimum_size * 0.5
	box.scale = Vector2(0.92, 0.92)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.14)
	tw.tween_property(box, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func on_back() -> void:
	if _done:
		return
	_done = true
	closed.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)

func _on_confirm() -> void:
	if _done:
		return
	_done = true
	confirmed.emit()

func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		on_back()
