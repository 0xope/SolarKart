@tool
extends Button

## Reusable main menu button (ArcadeNavButton.tscn and friends). The look comes from the
## theme (ArcadeMenu.tres); the caption is the normal Button text. Adds an icon on the
## left and shows the hover look while picked with a gamepad / keyboard.
## Click sound, hover pop and press squash come from MenuFlow, like every other button.

@export var picture: Texture2D:
	set(v):
		picture = v
		_apply_picture()

func _ready() -> void:
	_apply_picture()
	if Engine.is_editor_hint():
		return
	focus_entered.connect(_refresh)
	focus_exited.connect(_refresh)
	visibility_changed.connect(_refresh)

func _apply_picture() -> void:
	var icon_rect := get_node_or_null("Icon") as TextureRect
	if icon_rect != null and picture != null:
		icon_rect.texture = picture

func _refresh() -> void:
	if has_focus(true):      # true = ignore focus left behind by a mouse click
		add_theme_stylebox_override("normal", get_theme_stylebox("hover"))
	else:
		remove_theme_stylebox_override("normal")
