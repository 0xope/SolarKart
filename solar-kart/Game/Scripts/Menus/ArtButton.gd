extends Button

## Button drawn by a picture (child "Art"). Brightens on hover / gamepad focus and
## dims while held. MenuFlow adds the small pop and the click sound as usual.

@onready var _art := _find_art()
var _tw: Tween

func _ready() -> void:
	for s: Signal in [mouse_entered, mouse_exited, button_down, button_up, focus_entered, focus_exited, visibility_changed]:
		s.connect(_refresh)

## The picture is a child, or a sibling when the button lies over a whole panel (profile).
func _find_art() -> CanvasItem:
	var art := get_node_or_null("Art")
	return (art if art != null else get_parent().get_node_or_null("Art")) as CanvasItem

func is_lit() -> bool:
	return not disabled and (is_hovered() or has_focus(true))   # true = ignore focus left by a mouse click

func _refresh() -> void:
	if _art == null or not is_inside_tree():
		return
	var v := 1.0
	if button_pressed or get_draw_mode() == DRAW_PRESSED:
		v = 0.85
	elif is_lit():
		v = 1.22
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(_art, "self_modulate", Color(v, v, v), 0.1)
