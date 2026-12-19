extends PanelContainer

## One item in the showroom dock (ShowroomCard.tscn), used by the Shop and the Garage
## so items look the same everywhere. Layout and looks are nodes in the scene; this
## only fills them in. The whole card is the button: click / tap, or gamepad focus + A.
## The picked card lifts up and turns gold; its glow and bottom bar show the rarity.

signal pressed
signal focused

@onready var _name: Label = $Box/Name
@onready var _art: TextureRect = $Box/Art
@onready var _glow: TextureRect = $Box/Glow
@onready var _icon: TextureRect = $Box/Bottom/Icon
@onready var _value: Label = $Box/Bottom/Value
@onready var _badge: Control = $Box/Badge
@onready var _check: TextureRect = $Box/Check
@onready var _lock: TextureRect = $Box/Lock
@onready var _bar: ColorRect = $RarityBar

var _selected := false
var _press_at := Vector2.INF     # where a click / touch began (a drag to scroll is not a tap)
var _lift: Tween

func _ready() -> void:
	focus_entered.connect(func():
		_restyle()
		focused.emit())
	focus_exited.connect(_restyle)
	mouse_entered.connect(func(): self_modulate = Color(1.15, 1.15, 1.2))
	mouse_exited.connect(func(): self_modulate = Color.WHITE)
	resized.connect(func(): pivot_offset = Vector2(size.x * 0.5, size.y))

func _gui_input(e: InputEvent) -> void:
	var down := false
	var up := false
	var at := Vector2.ZERO
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		down = e.pressed
		up = not e.pressed
		at = (e as InputEventMouseButton).position
	elif e is InputEventScreenTouch:
		down = e.pressed
		up = not e.pressed
		at = (e as InputEventScreenTouch).position
	if down:
		_press_at = at
	elif up and _press_at != Vector2.INF:
		var tap := _press_at.distance_to(at) < 24.0
		_press_at = Vector2.INF
		if tap and Rect2(Vector2.ZERO, size).has_point(at):
			accept_event()
			pressed.emit()
	elif e.is_action_pressed("ui_accept"):
		accept_event()
		pressed.emit()

## title, picture, rarity ("common".."legendary"). Bottom line: the price (state_text
## empty) or a state such as OWNED / EQUIPPED in state_color.
## dim: greyed picture (not owned). locked: padlock. checked: green tick (equipped).
## badge: small red corner tag such as NEW ("" = none).
func show_item(title: String, art: Texture2D, rarity: String, price_text: String,
		state_text := "", state_color := Color.WHITE, dim := false, locked := false,
		checked := false, badge := "") -> void:
	_name.text = title
	_art.texture = art
	_art.modulate = Color(0.6, 0.62, 0.76) if dim else Color.WHITE
	var r: Dictionary = UIKit.RARITY.get(rarity, UIKit.RARITY["common"])
	var c: Color = r["color"]
	_glow.modulate = Color(c.r, c.g, c.b, 0.55)
	_bar.color = c
	_lock.visible = locked
	_check.visible = checked
	_badge.visible = badge != ""
	($Box/Badge/Text as Label).text = badge
	if state_text != "":
		_icon.visible = false
		_value.text = state_text
		_value.add_theme_color_override("font_color", state_color)
	else:
		_icon.visible = true
		_value.text = price_text
		_value.remove_theme_color_override("font_color")

## Gold frame + lifted for the picked / equipped card.
func set_selected(on: bool) -> void:
	if on == _selected and is_node_ready():
		return
	_selected = on
	_restyle()
	if _lift != null and _lift.is_valid():
		_lift.kill()
	_lift = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_lift.tween_property(self, "scale", Vector2(1.05, 1.05) if on else Vector2.ONE, 0.22)

func is_selected() -> bool:
	return _selected

## Gold = picked / equipped. Gamepad focus on another card: lit frame (RowOn).
func _restyle() -> void:
	if _selected:
		theme_type_variation = &"RowGold"
	elif has_focus():
		theme_type_variation = &"RowOn"
	else:
		theme_type_variation = &"Row"
