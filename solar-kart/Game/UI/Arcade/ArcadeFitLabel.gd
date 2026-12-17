@tool
extends Label

## One-line label that never wraps and never gets cut: when the text is too wide for the
## label, the letters shrink until it fits. Set the normal size with `max_size`.

const MIN_SIZE := 12

@export_range(12, 160) var max_size := 32:
	set(v):
		max_size = v
		queue_redraw()

func _ready() -> void:
	autowrap_mode = TextServer.AUTOWRAP_OFF
	clip_text = true      # the label keeps the width you gave it instead of growing with the text

## Godot redraws a label whenever its text or size changes, so this is the one place to check.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW:
		var want := fitting_size(get_theme_font("font"), text, size.x, max_size)
		if want != get_theme_font_size("font_size"):
			add_theme_font_size_override.call_deferred("font_size", want)

static func fitting_size(font: Font, s: String, width: float, biggest: int) -> int:
	var px := biggest
	while px > MIN_SIZE and font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px
