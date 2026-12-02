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

## Competitive is live: online matches against real players.
func _enable_competitive() -> void:
	%CompeteButton.disabled = false
	%CompeteButton.text = "PLAY ONLINE  >>"
	var card: Control = %CompeteCard
	var overlay := card.get_node_or_null("SoonOverlay") as CanvasItem
	if overlay != null:
		overlay.visible = false
	var row := card.get_node_or_null("Row") as CanvasItem
	if row != null:
		row.modulate = Color.WHITE
	_set_text(card, "Row/Text/Desc", "Race up to 5 real players online.\nTop 3 win fixed SGA prizes.")
	_set_text(card, "Row/Text/Feature0/Text", "Fixed SGA prizes")
	_set_text(card, "Row/Text/Feature1/Text", "Real players only")
	_set_text(card, "Row/Text/Feature2/Text", "Same kart stats")

func _set_text(root: Node, path: String, text: String) -> void:
	var l := root.get_node_or_null(path) as Label
	if l != null:
		l.text = text

func _on_compete_card_input(event: InputEvent) -> void:
	# Competitive is locked in the scene (CompeteButton.disabled). Tapping the card just explains.
	if %CompeteButton.disabled and event is InputEventMouseButton and event.pressed:
		toast.emit("COMPETITIVE RACING IS COMING SOON")

func _pick(mode: String) -> void:
	if mode == "competitive" and %CompeteButton.disabled:
		return
	GameSession.mode = mode
	navigate.emit("online" if mode == "competitive" else "track")
