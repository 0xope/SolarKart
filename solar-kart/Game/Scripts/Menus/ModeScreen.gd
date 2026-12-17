extends Control

signal navigate(screen: String)
signal toast(text: String)

@export var COMPETITIVE_ENABLED := false

func _ready() -> void:
	%BackButton.pressed.connect(func(): navigate.emit("title"))
	%FreeButton.pressed.connect(_pick.bind("free"))
	%CompeteButton.pressed.connect(_pick.bind("competitive"))
	%CompeteCard.gui_input.connect(_on_compete_card_input)
	if COMPETITIVE_ENABLED:
		_enable_competitive()
	_link_highlight(%FreeButton, %FreeCard)
	_link_highlight(%CompeteButton, %CompeteCard)
	item_rect_changed.connect(_pin_backdrop)

## The painted background stays put while the screen slides in and out.
func _pin_backdrop() -> void:
	$Backdrop.position = -position

## The card lights up a little while its button is hovered or picked with a gamepad.
func _link_highlight(button: Button, card: Control) -> void:
	var update := func() -> void:
		var lit := not button.disabled and (button.is_hovered() or button.has_focus(true))
		card.theme_type_variation = &"ArcCardHot" if lit else &"ArcCard"
	for s: Signal in [button.mouse_entered, button.mouse_exited, button.focus_entered, button.focus_exited, visibility_changed]:
		s.connect(update)

## Competitive is live: online matches against real players.
func _enable_competitive() -> void:
	%CompeteButton.disabled = false
	%CompeteCard.get_node("SoonOverlay").visible = false

func _on_compete_card_input(event: InputEvent) -> void:
	# Competitive is locked in the scene (CompeteButton.disabled). Tapping the card just explains.
	if %CompeteButton.disabled and event is InputEventMouseButton and event.pressed:
		toast.emit("COMPETITIVE RACING IS COMING SOON")

func _pick(mode: String) -> void:
	if mode == "competitive" and %CompeteButton.disabled:
		return
	GameSession.mode = mode
	navigate.emit("online" if mode == "competitive" else "track")
