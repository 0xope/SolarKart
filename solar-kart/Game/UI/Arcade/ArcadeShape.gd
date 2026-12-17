@tool
extends StyleBox

## Angled arcade panel / button shape, drawn by the engine (no picture needed, sharp at
## any size): pointed or cut corners, vertical gradient, neon edge, soft outer glow.
## Use it as any StyleBox. All main menu looks are set up in ArcadeMenu.tres.

@export var fill_top := Color("0c2350f0")
@export var fill_bottom := Color("06122cf0")
@export var edge_top := Color("7df6ff")
@export var edge_bottom := Color("12b8ff")
@export_range(0.0, 10.0, 0.5) var edge_width := 3.0
@export var glow_color := Color("19c8ff59")
@export_range(0.0, 40.0, 1.0) var glow_size := 12.0
## Lighter band across the top part (0 = off).
@export_range(0.0, 1.0, 0.01) var gloss := 0.0
@export_group("Corners (x = along the edge, y = down the side)")
@export var top_left := Vector2(28, 44)
@export var top_right := Vector2(28, 44)
@export var bottom_right := Vector2(28, 40)
@export var bottom_left := Vector2(28, 40)

func _draw(ci: RID, rect: Rect2) -> void:
	if rect.size.x < 4.0 or rect.size.y < 4.0:
		return
	var base := _outline(rect)
	if glow_size > 0.0 and glow_color.a > 0.0:
		var mid := Color(glow_color, glow_color.a * 0.38)
		_band(ci, rect, base, 0.0, glow_size * 0.35, glow_color, glow_color, mid, mid)
		_band(ci, rect, base, glow_size * 0.35, glow_size, mid, mid, Color(glow_color, 0.0), Color(glow_color, 0.0))
	var inner := _grow(base, -edge_width * 0.5)
	var cols := PackedColorArray()
	for p in inner:
		cols.append(fill_top.lerp(fill_bottom, _v(rect, p)))
	# every shape is convex, so a simple fan always works
	RenderingServer.canvas_item_add_triangle_array(ci, [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5, 0, 5, 6, 0, 6, 7], inner, cols)
	if gloss > 0.0:
		_draw_gloss(ci, rect, _grow(base, -edge_width))
	if edge_width > 0.0:   # solid line with a 1px soft rim on both sides
		var ct := Color(edge_top, 0.0)
		var cb := Color(edge_bottom, 0.0)
		_band(ci, rect, base, -1.0, 0.0, edge_top, edge_bottom, ct, cb)
		_band(ci, rect, base, -edge_width, -1.0, edge_top, edge_bottom, edge_top, edge_bottom)
		_band(ci, rect, base, -edge_width - 1.0, -edge_width, ct, cb, edge_top, edge_bottom)

func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(glow_size + 2.0)

func _v(rect: Rect2, p: Vector2) -> float:
	return clampf((p.y - rect.position.y) / rect.size.y, 0.0, 1.0)

func _outline(rect: Rect2) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	var left := minf(1.0, (rect.size.y - 4.0) / maxf(top_left.y + bottom_left.y, 1.0))
	var right := minf(1.0, (rect.size.y - 4.0) / maxf(top_right.y + bottom_right.y, 1.0))
	return PackedVector2Array([
		Vector2(a.x + top_left.x, a.y), Vector2(b.x - top_right.x, a.y),
		Vector2(b.x, a.y + top_right.y * right), Vector2(b.x, b.y - bottom_right.y * right),
		Vector2(b.x - bottom_right.x, b.y), Vector2(a.x + bottom_left.x, b.y),
		Vector2(a.x, b.y - bottom_left.y * left), Vector2(a.x, a.y + top_left.y * left),
	])

## Moves every side outwards by `d` pixels (negative = inwards) and re-joins the corners.
func _grow(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var e0 := (pts[i] - pts[(i + n - 1) % n]).normalized()
		var e1 := (pts[(i + 1) % n] - pts[i]).normalized()
		var n0 := Vector2(e0.y, -e0.x)
		var n1 := Vector2(e1.y, -e1.x)
		out.append(pts[i] + (n0 + n1) * (d / maxf(1.0 + n0.dot(n1), 0.35)))
	return out

## Ring between two outlines; each side has its own top and bottom colour.
func _band(ci: RID, rect: Rect2, base: PackedVector2Array, from: float, to: float,
		from_top: Color, from_bottom: Color, to_top: Color, to_bottom: Color) -> void:
	var a := _grow(base, from)
	var b := _grow(base, to)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var n := a.size()
	for i in n:
		pts.append(a[i])
		pts.append(b[i])
		cols.append(from_top.lerp(from_bottom, _v(rect, base[i])))
		cols.append(to_top.lerp(to_bottom, _v(rect, base[i])))
		var j := (i + 1) % n
		idx.append_array([i * 2, i * 2 + 1, j * 2, j * 2, i * 2 + 1, j * 2 + 1])
	RenderingServer.canvas_item_add_triangle_array(ci, idx, pts, cols)

func _draw_gloss(ci: RID, rect: Rect2, s: PackedVector2Array) -> void:
	var y := rect.position.y + minf(rect.size.y * 0.42, minf(s[7].y, s[2].y) - rect.position.y)
	if y <= s[0].y + 1.0:
		return
	var l := s[0].lerp(s[7], clampf((y - s[0].y) / maxf(s[7].y - s[0].y, 0.01), 0.0, 1.0))
	var r := s[1].lerp(s[2], clampf((y - s[1].y) / maxf(s[2].y - s[1].y, 0.01), 0.0, 1.0))
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([s[0], s[1], r, l]),
		PackedColorArray([Color(1, 1, 1, gloss), Color(1, 1, 1, gloss), Color(1, 1, 1, gloss * 0.2), Color(1, 1, 1, gloss * 0.2)]))
