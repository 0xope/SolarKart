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

## Letters shrink to keep the caption on one line inside the button (0 = off, else the normal size).
@export_range(0, 160) var fit_size := 0

const Fit := preload("res://Game/UI/Arcade/ArcadeFitLabel.gd")

func _ready() -> void:
	_apply_picture()
	if fit_size > 0:
		clip_text = true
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

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW and fit_size > 0:
		var box := get_theme_stylebox("normal")
		var room := size.x - box.get_margin(SIDE_LEFT) - box.get_margin(SIDE_RIGHT)
		if icon != null:   # the icon shares the row with the text
			var iw := float(icon.get_width())
			var cap := get_theme_constant("icon_max_width")
			if cap > 0:
				iw = minf(iw, float(cap))
			room -= iw + get_theme_constant("h_separation")
		var want := Fit.fitting_size(get_theme_font("font"), text, room, fit_size)
		if want != get_theme_font_size("font_size"):
			add_theme_font_size_override.call_deferred("font_size", want)
