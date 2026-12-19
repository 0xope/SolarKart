extends Control

## Pixel-style live map of the selected track, with a little kart dot
## running laps around it. Locked tracks show a "?" silhouette.

@export var road_color := Color(0.85, 0.9, 1.0)
@export var edge_color := Color(0.02, 0.03, 0.1)
@export var dot_color := Color(1.0, 0.8, 0.15)
@export var px := 6.0

var _pts := PackedVector2Array()
var _len := 0.0
var _t := 0.0
var _locked := false

var _raw := PackedVector2Array()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_rebuild()

func set_track(json_path: String, locked: bool) -> void:
	_locked = locked
	_raw = PackedVector2Array()
	if json_path != "" and FileAccess.file_exists(json_path):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(json_path)) == OK and json.data is Dictionary:
			# track design file: centerLine [{x, y, z}], race road data: points [[x, y, z]]
			var line: Variant = json.data.get("centerLine", json.data.get("points", []))
			if line is Array:
				for p in line:
					if p is Dictionary:
						_raw.append(Vector2(float(p.get("x", 0.0)), float(p.get("z", 0.0))))
					elif p is Array and p.size() >= 3:
						_raw.append(Vector2(float(p[0]), float(p[2])))
	_rebuild()

## Fit the track into this control's current size on a pixel grid.
func _rebuild() -> void:
	_pts = PackedVector2Array()
	_len = 0.0
	if _raw.size() > 1 and size.x > 10.0 and size.y > 10.0:
		var mn := _raw[0]
		var mx := _raw[0]
		for p in _raw:
			mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
			mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
		var pad := px * 3.0
		var sc := minf((size.x - pad * 2.0) / maxf(mx.x - mn.x, 1.0), (size.y - pad * 2.0) / maxf(mx.y - mn.y, 1.0))
		var off := (size - (mx - mn) * sc) * 0.5
		for p in _raw:
			_pts.append(((p - mn) * sc + off).snapped(Vector2(px, px)))
		for i in _pts.size():
			_len += _pts[i].distance_to(_pts[(i + 1) % _pts.size()])
	queue_redraw()

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	if _locked or _pts.size() < 2:
		var font := ThemeDB.fallback_font
		var fs := int(size.y * 0.5)
		var w := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2((size.x - w) * 0.5, size.y * 0.68)
		draw_string_outline(font, pos, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, edge_color)
		draw_string(font, pos, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.5, 0.58, 0.8))
		return
	# Chunky pixel road: dark outline pass, then light road pass.
	for pass_i in 2:
		var s := px * (2.6 if pass_i == 0 else 1.4)
		var col := edge_color if pass_i == 0 else road_color
		for i in _pts.size():
			var a := _pts[i]
			var b := _pts[(i + 1) % _pts.size()]
			var steps := int(a.distance_to(b) / px) + 1
			for k in steps:
				var p := a.lerp(b, float(k) / float(steps)).snapped(Vector2(px, px))
				draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), col)
	# Checkered start block.
	var st := _pts[0]
	for y in 2:
		for x in 2:
			draw_rect(Rect2(st + Vector2(x * px - px, y * px - px), Vector2(px, px)), Color.WHITE if (x + y) % 2 == 0 else edge_color)
	# Kart dot lapping the track.
	var d := fmod(_t * 0.18, 1.0) * _len
	for i in _pts.size():
		var a := _pts[i]
		var b := _pts[(i + 1) % _pts.size()]
		var l := a.distance_to(b)
		if d <= l:
			var p := a.lerp(b, d / maxf(l, 0.001)).snapped(Vector2(px, px))
			draw_rect(Rect2(p - Vector2(px * 2.5, px * 2.5) * 0.5, Vector2(px * 2.5, px * 2.5)), edge_color)
			draw_rect(Rect2(p - Vector2(px * 1.5, px * 1.5) * 0.5, Vector2(px * 1.5, px * 1.5)), dot_color)
			break
		d -= l
