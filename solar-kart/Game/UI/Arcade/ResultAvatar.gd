@tool
extends Control

## Round racer badge for the results table: coloured ring + first letter of the name.
## RaceFinishScreen sets `color` and `letter` for each row.

@export var color := Color(0.13, 0.9, 1.0):
	set(v):
		color = v
		queue_redraw()
@export var letter := "R":
	set(v):
		letter = v
		queue_redraw()

func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	draw_circle(c, r, Color(0.02, 0.06, 0.16))
	draw_circle(c, r - 3.0, color.darkened(0.35))
	draw_circle(c, r - 7.0, color)
	draw_arc(c, r - 1.5, 0.0, TAU, 40, color.lightened(0.45), 3.0, true)
	var font := get_theme_font("font", &"ArcHead")
	var fs := int(r * 1.05)
	var t := letter.substr(0, 1).to_upper()
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var base := c + Vector2(-w.x * 0.5, font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.25 + 1.0)
	draw_string_outline(font, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.02, 0.06, 0.16))
	draw_string(font, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
