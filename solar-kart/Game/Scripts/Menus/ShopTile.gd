extends PanelContainer

## One item tile (ShopTile.tscn): used by the Shop grid and the Garage strip, so items
## look the same everywhere. Layout and looks are nodes in the scene; this only fills
## them in. The whole tile is the button: click / tap, or gamepad focus + A.

signal pressed
signal focused

@onready var _name: Label = $Col/Name
@onready var _art: TextureRect = $Col/ArtBox/Art
@onready var _glow: ColorRect = $Col/ArtBox/Glow
@onready var _lock: TextureRect = $Col/ArtBox/Lock
@onready var _rarity: HBoxContainer = $Col/Bottom/RarityHolder
@onready var _price_icon: TextureRect = $Col/Bottom/Price/Icon
@onready var _value: Label = $Col/Bottom/Price/Value

var _selected := false
var _press_at := Vector2.INF       # where a click / touch began (a drag to scroll is not a tap)

func _ready() -> void:
	focus_entered.connect(func():
		_restyle()
		focused.emit())
	focus_exited.connect(_restyle)
	mouse_entered.connect(func(): self_modulate = Color(1.12, 1.12, 1.18))
	mouse_exited.connect(func(): self_modulate = Color.WHITE)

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

## title, picture, rarity ("common".."legendary"). Bottom right shows either the price
## (state_text empty) or a state such as OWNED / EQUIPPED in state_color.
## dim: greyed picture (not owned). locked: small padlock in the corner.
func show_item(title: String, art: Texture2D, rarity: String, price_text: String,
		state_text := "", state_color := Color.WHITE, dim := false, locked := false) -> void:
	_name.text = title
	_art.texture = art
	_art.modulate = Color(0.62, 0.64, 0.78) if dim else Color.WHITE
	_lock.visible = locked
	var r: Dictionary = UIKit.RARITY.get(rarity, UIKit.RARITY["common"])
	var c: Color = r["color"]
	_glow.color = Color(c.r, c.g, c.b, 0.13)
	UIKit.clear(_rarity)
	var pill := UIKit.rarity_pill(rarity, 18)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rarity.add_child(pill)
	if state_text != "":
		_price_icon.visible = false
		_value.text = state_text
		_value.add_theme_color_override("font_color", state_color)
	else:
		_price_icon.visible = true
		_value.text = price_text
		_value.remove_theme_color_override("font_color")

## Gold frame for the picked / equipped tile.
func set_selected(on: bool) -> void:
	_selected = on
	_restyle()

## Gold = picked / equipped. Gamepad focus on another tile: lit frame (RowOn).
func _restyle() -> void:
	if _selected:
		theme_type_variation = &"RowGold"
	elif has_focus():
		theme_type_variation = &"RowOn"
	else:
		theme_type_variation = &"Row"
