@tool
extends StyleBox

## Reusable arcade panel / button shape for the menus: cut corners, vertical
## gradient, one neon edge and a soft, controlled glow. It is a normal StyleBox,
## so it works in the theme, on PanelContainers and as any Button state.
## The colours used by the menus are set once in SolarKartTheme.tres (Arcade*).

@export var fill_top := Color(0.063, 0.106, 0.212, 0.94)
@export var fill_bottom := Color(0.027, 0.047, 0.11, 0.94)
@export var edge_color := Color("22E5FF")
@export_range(0.0, 8.0, 0.5) var edge_width := 3.0
## Corner cut in pixels: x = top-left, y = top-right, z = bottom-right, w = bottom-left.
@export var cut := Vector4(22, 22, 22, 22)
@export_range(0.0, 40.0, 1.0) var glow_size := 0.0
@export_range(0.0, 1.0, 0.01) var glow_alpha := 0.0
## Lighter band across the top half (0 = off).
@export_range(0.0, 1.0, 0.01) var gloss := 0.0
## Checkered-flag pattern that fades in from both ends (0 = off).
@export_range(0.0, 1.0, 0.01) var checker_alpha := 0.0
@export var checker_cell := 18.0
@export var checker_columns := 6

func _draw(ci: RID, rect: Rect2) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	if glow_size > 0.0 and glow_alpha > 0.0:
		# two bands: bright near the edge, then a long soft tail
		var g := Color(edge_color, edge_color.a * glow_alpha)
		_ring(ci, rect, 0.0, glow_size * 0.35, g, Color(g, g.a * 0.4))
		_ring(ci, rect, glow_size * 0.35, glow_size, Color(g, g.a * 0.4), Color(g, 0.0))
	var inner := _shape(rect, edge_width * 0.5)
	var cols := PackedColorArray()
	for p in inner:
		cols.append(fill_top.lerp(fill_bottom, clampf((p.y - rect.position.y) / rect.size.y, 0.0, 1.0)))
	RenderingServer.canvas_item_add_polygon(ci, inner, cols)
	if checker_alpha > 0.0:
		_checker(ci, rect)
	if gloss > 0.0:
		_gloss(ci, rect)
	if edge_width > 0.0:
		# solid ring with a 1px feather on each side (smooth at any screen scale)
		_ring(ci, rect, -1.0, 0.0, edge_color, Color(edge_color, 0.0))
		_ring(ci, rect, -edge_width, -1.0, edge_color, edge_color)
		_ring(ci, rect, -edge_width - 1.0, -edge_width, Color(edge_color, 0.0), edge_color)

func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(glow_size + 1.0)

## The 8 corner points, `inset` pixels inside the rect (negative = outside).
func _shape(rect: Rect2, inset: float) -> PackedVector2Array:
	var r := rect.grow(-inset)
	var most := minf(rect.size.x, rect.size.y) * 0.5
	var k := inset * 0.586          # keeps the edge the same width on the cuts
	var a := maxf(minf(cut.x, most) - k, 0.01)
	var b := maxf(minf(cut.y, most) - k, 0.01)
	var c := maxf(minf(cut.z, most) - k, 0.01)
	var d := maxf(minf(cut.w, most) - k, 0.01)
	var e := r.end
	var p := r.position
	return PackedVector2Array([
		Vector2(p.x + a, p.y), Vector2(e.x - b, p.y),
		Vector2(e.x, p.y + b), Vector2(e.x, e.y - c),
		Vector2(e.x - c, e.y), Vector2(p.x + d, e.y),
		Vector2(p.x, e.y - d), Vector2(p.x, p.y + a),
	])

## Band between two outlines, `from` and `to` pixels outside the rect.
func _ring(ci: RID, rect: Rect2, from: float, to: float, c_from: Color, c_to: Color) -> void:
	var a := _shape(rect, -from)
	var b := _shape(rect, -to)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var n := a.size()
	for i in n:
		pts.append(a[i])
		pts.append(b[i])
		cols.append(c_from)
		cols.append(c_to)
		var j := (i + 1) % n
		idx.append_array([i * 2, i * 2 + 1, j * 2, j * 2, i * 2 + 1, j * 2 + 1])
	RenderingServer.canvas_item_add_triangle_array(ci, idx, pts, cols)

func _gloss(ci: RID, rect: Rect2) -> void:
	var s := _shape(rect, edge_width)
	var mid := rect.position.y + rect.size.y * 0.46
	var top := PackedVector2Array([s[7], s[0], s[1], s[2]])
	if mid <= maxf(s[7].y, s[2].y):
		return
	top.append(Vector2(s[2].x, mid))
	top.append(Vector2(s[7].x, mid))
	var cols := PackedColorArray()
	for p in top:
		var t := clampf((p.y - rect.position.y) / (mid - rect.position.y), 0.0, 1.0)
		cols.append(Color(1, 1, 1, lerpf(gloss, gloss * 0.25, t)))
	RenderingServer.canvas_item_add_polygon(ci, top, cols)

func _checker(ci: RID, rect: Rect2) -> void:
	var rows := int((rect.size.y - edge_width * 2.0 - 4.0) / checker_cell)
	var y0 := rect.position.y + (rect.size.y - rows * checker_cell) * 0.5
	var pad := maxf(maxf(cut.x, cut.w), maxf(cut.y, cut.z)) + 4.0
	for col in checker_columns:
		var alpha := checker_alpha * (1.0 - float(col) / float(checker_columns))
		for row in rows:
			if (col + row) % 2 == 1:
				continue
			var y := y0 + row * checker_cell
			var sz := Vector2(checker_cell, checker_cell)
			var left := rect.position.x + pad + col * checker_cell
			var right := rect.end.x - pad - (col + 1) * checker_cell
			RenderingServer.canvas_item_add_rect(ci, Rect2(Vector2(left, y), sz), Color(1, 1, 1, alpha))
			RenderingServer.canvas_item_add_rect(ci, Rect2(Vector2(right, y), sz), Color(1, 1, 1, alpha))
