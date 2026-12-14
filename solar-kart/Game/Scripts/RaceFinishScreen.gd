class_name RaceFinishScreen
extends CanvasLayer

## Finish cinematic + race results, styled after the Solar Kart UI references
## (navy panels, glowing cyan borders, chamfered corners, slanted checkered
## banners, gold 1st-place bar, crowns, trophy card, ticker footer, gold
## chevron buttons). Rendered through its OWN clean pixel pass (a low-res
## SubViewport scaled up with nearest filtering): pixel-art look, but the text
## stays sharp because it skips the world filter's dithering/outline noise.
## pixel_scale: 1 = perfectly crisp, 2 = pixel-art (default), 3 = chunky.
##
## Sequence on crossing the line:
##   white flash + slow-motion + camera shake -> checkered wipe ->
##   "FINISH!" slam + place -> orbit camera around your kart ->
##   results panels fly in (rows stagger, podium trophy pops, confetti).

# Neon Circuit palette (Game/UI/NeonUI.gd). Gold here = podium / rewards only.
const NAVY := Color(0.02, 0.03, 0.07, 0.9)
const NAVY_ROW := Color(0.043, 0.071, 0.141, 0.92)
const CYAN := NeonUI.CYAN
const CYAN_GLOW := Color(0.13, 0.9, 1.0, 0.3)
const GOLD := NeonUI.GOLD
const GOLD_DARK := Color(1.0, 0.79, 0.24, 0.14)
const SILVER := Color(0.82, 0.86, 0.95)
const BRONZE := Color(0.88, 0.5, 0.22)
const INK := NeonUI.INK
const BOT_COLORS := NeonUI.RIVALS

# ------------------------------------------------------------ drawn widgets

static func draw_checker(ci: CanvasItem, origin: Vector2, cells_x: int, cells_y: int, cell: float, skew: float) -> void:
	for y in cells_y:
		for x in cells_x:
			var col := Color.WHITE if (x + y) % 2 == 0 else INK
			var o := origin + Vector2(x * cell - y * cell * skew, y * cell)
			ci.draw_colored_polygon(PackedVector2Array([o, o + Vector2(cell, 0), o + Vector2(cell - cell * skew, cell), o + Vector2(-cell * skew, cell)]), col)

## Slanted banner with glow border and checkered flags at both ends.
class Banner extends Control:
	var skew := 0.28
	var fill := Color(0.02, 0.03, 0.07, 0.92)
	var border := NeonUI.CYAN
	var flags := true

	func _draw() -> void:
		var s := size
		var k := s.y * skew
		var outer := PackedVector2Array([Vector2(k - 6, -6), Vector2(s.x + 6, -6), Vector2(s.x - k + 6, s.y + 6), Vector2(-6, s.y + 6)])
		draw_colored_polygon(outer, Color(border.r, border.g, border.b, 0.18))
		var poly := PackedVector2Array([Vector2(k, 0), Vector2(s.x, 0), Vector2(s.x - k, s.y), Vector2(0, s.y)])
		draw_colored_polygon(poly, fill)
		var loop := poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, border, 3.0)
		if flags:
			var cell := s.y * 0.16
			RaceFinishScreen.draw_checker(self, Vector2(k + 18, s.y * 0.26), 4, 3, cell, skew)
			RaceFinishScreen.draw_checker(self, Vector2(s.x - k - 18 - cell * 4 + cell * 3 * skew, s.y * 0.26), 4, 3, cell, skew)

class Crown extends Control:
	var col := Color(1.0, 0.8, 0.12)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var pts := PackedVector2Array([
			Vector2(0, h), Vector2(0, h * 0.3), Vector2(w * 0.25, h * 0.6), Vector2(w * 0.5, 0),
			Vector2(w * 0.75, h * 0.6), Vector2(w, h * 0.3), Vector2(w, h)])
		var shadow := PackedVector2Array()
		for p in pts:
			shadow.append(p + Vector2(3, 3))
		draw_colored_polygon(shadow, Color(0.02, 0.03, 0.1))
		draw_colored_polygon(pts, col)
		draw_rect(Rect2(0, h * 0.78, w, h * 0.22), col.darkened(0.25))

class Avatar extends Control:
	var col := Color.WHITE
	var letter := "?"

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		draw_circle(c, r, NeonUI.CYAN)
		draw_circle(c, r - 4.0, col.darkened(0.35))
		draw_circle(c + Vector2(0, -r * 0.18), r * 0.42, col)
		var font := NeonUI.title_font()
		var fs := int(r * 0.9)
		var tw := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, c + Vector2(-tw * 0.5, fs * 0.38), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.02, 0.03, 0.1))
		draw_string(font, c + Vector2(-tw * 0.5, fs * 0.38), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

## Gold trophy between two checkered flags with a rotating sunburst.
class Trophy extends Control:
	var spin := 0.0

	func _draw() -> void:
		var c := size * 0.5
		for i in 12:
			var a := spin + TAU * float(i) / 12.0
			var b := a + TAU / 24.0
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a), sin(a)) * size.x * 0.48, c + Vector2(cos(b), sin(b)) * size.x * 0.48]), Color(1.0, 0.85, 0.3, 0.16))
		var gold := Color(1.0, 0.78, 0.12)
		var hi := Color(1.0, 0.93, 0.55)
		var dark := Color(0.7, 0.45, 0.05)
		# flags
		for side in [-1.0, 1.0]:
			var pole := c + Vector2(float(side) * size.x * 0.33, -size.y * 0.32)
			draw_line(pole, pole + Vector2(0, size.y * 0.6), Color(0.85, 0.85, 0.9), 5.0)
			var origin := pole + (Vector2(4, 0) if side > 0.0 else Vector2(-4 - 14.0 * 4, 0))
			RaceFinishScreen.draw_checker(self, origin, 4, 3, 14.0, 0.0)
		# cup
		var top := c + Vector2(0, -size.y * 0.3)
		var cw := size.x * 0.2
		var cup := PackedVector2Array([top + Vector2(-cw, 0), top + Vector2(cw, 0), top + Vector2(cw * 0.75, size.y * 0.25), top + Vector2(cw * 0.25, size.y * 0.36), top + Vector2(-cw * 0.25, size.y * 0.36), top + Vector2(-cw * 0.75, size.y * 0.25)])
		draw_arc(top + Vector2(-cw, size.y * 0.1), cw * 0.45, PI * 0.5, PI * 1.5, 10, dark, 9.0)
		draw_arc(top + Vector2(cw, size.y * 0.1), cw * 0.45, -PI * 0.5, PI * 0.5, 10, dark, 9.0)
		draw_colored_polygon(cup, gold)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-cw * 0.7, 6), top + Vector2(-cw * 0.35, 6), top + Vector2(-cw * 0.15, size.y * 0.3), top + Vector2(-cw * 0.3, size.y * 0.3)]), hi)
		draw_rect(Rect2(top + Vector2(-cw * 0.12, size.y * 0.36), Vector2(cw * 0.24, size.y * 0.1)), dark)
		draw_rect(Rect2(top + Vector2(-cw * 0.55, size.y * 0.46), Vector2(cw * 1.1, size.y * 0.08)), gold)
		draw_rect(Rect2(top + Vector2(-cw * 0.7, size.y * 0.54), Vector2(cw * 1.4, size.y * 0.08)), dark)
		# star
		var sc := top + Vector2(0, size.y * 0.14)
		var star := PackedVector2Array()
		for i in 10:
			var r := cw * (0.32 if i % 2 == 0 else 0.14)
			var a := -PI * 0.5 + TAU * float(i) / 10.0
			star.append(sc + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(star, hi)

## Diagonal checkered band that sweeps across the screen.
class Wipe extends Control:
	var progress := 0.0

	func _draw() -> void:
		if progress <= 0.0 or progress >= 1.0:
			return
		var cell := 54.0
		var band := 7
		var x0 := lerpf(-band * cell - size.y * 0.5, size.x + size.y * 0.5, progress)
		var rows := int(size.y / cell) + 2
		for y in rows:
			for x in band:
				var col := Color.WHITE if (x + y) % 2 == 0 else Color(0.02, 0.03, 0.1)
				var o := Vector2(x0 + x * cell - y * cell * 0.5, y * cell)
				draw_rect(Rect2(o, Vector2(cell, cell)), col)

# ------------------------------------------------------------ state

var _rm: Node
var _hud: Node
var _kart: Node3D
var _root: Control
var _flash: ColorRect
var _wipe: Wipe
var _finish_label: Label
var _place_label: Label
var _results: Control
var _dim: ColorRect
var _title: Banner
var _sub: PanelContainer
var _sub_label: Label
var _table: PanelContainer
var _rows: Array = []
var _card: PanelContainer
var _trophy: Trophy
var _winner_name: Label
var _winner_time: Label
var _ticker: Banner
var _ticker_label: Label
var _ai_label: Label
var _confetti: CPUParticles2D
var _orbit_cam: Camera3D
var _orbit_angle := 0.0
var _font: Font
var _place := 0
var _active := false
var _refresh := 0.0
var _seq := 0
var _container: SubViewportContainer
var _sv: SubViewport

@export_range(1, 4) var pixel_scale := 1   # 1 = crisp Neon Circuit look

func _ready() -> void:
	layer = 3   # above the world pixel filter and the HUD
	_font = NeonUI.title_font()
	_build()
	call_deferred("_connect")

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _connect() -> void:
	_rm = get_tree().root.find_child("RaceManager", true, false)
	_hud = get_tree().root.find_child("RaceHUDExtras", true, false)
	_kart = get_tree().root.find_child("PlayerKart", true, false) as Node3D
	if _rm == null:
		return
	_rm.race_result.connect(_on_result)
	_rm.lap_completed.connect(_on_lap)

func _on_lap(lap: int, _total: int) -> void:
	if lap <= 1:
		_reset()

# ------------------------------------------------------------ helpers

func _ls(fs: int, col: Color, outline: int = 8) -> LabelSettings:
	var s := LabelSettings.new()
	s.font = _font
	s.font_size = fs
	s.font_color = col
	s.outline_size = maxi(2, outline / 2)
	s.outline_color = INK
	s.shadow_size = 0
	s.shadow_offset = Vector2(0, 3)
	s.shadow_color = Color(0.0, 0.0, 0.03, 0.55)
	return s

func _label(text: String, fs: int, col: Color, outline: int = 8) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = _ls(fs, col, outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Chamfered (cut-corner) panel with a glowing border, like the references.
func _panel_style(bg: Color, border: Color, glow: Color, skew: float = 0.0, border_w: int = 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(clampi(border_w - 2, 1, 3))
	s.set_corner_radius_all(14)
	s.corner_detail = 1   # chamfered corners
	s.shadow_color = glow
	s.shadow_size = 14
	s.skew = Vector2(skew * 0.6, 0)
	s.anti_aliasing = true
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	return s

func _anchor(c: Control, ax: float, ay: float, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b

func _tween() -> Tween:
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	return tw

func _ordinal(n: int) -> String:
	match n:
		1: return "1ST"
		2: return "2ND"
		3: return "3RD"
		_: return "%dTH" % n

func _fmt(t: float) -> String:
	return "%02d:%02d.%02d" % [int(t / 60.0), int(fmod(t, 60.0)), int(fmod(t, 1.0) * 100.0)]

func _color_for(e: Dictionary) -> Color:
	if e["is_player"]:
		return CYAN
	return BOT_COLORS[int(e["id"]) % BOT_COLORS.size()]

func _button(text: String, primary: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 78)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 34)
	var fg := INK if primary else Color.WHITE
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	var bg := CYAN if primary else NAVY
	var edge := Color("8FF3FF") if primary else Color(0.13, 0.9, 1.0, 0.6)
	b.add_theme_stylebox_override("normal", _panel_style(bg, edge, Color(edge.r, edge.g, edge.b, 0.45), 0.2, 4))
	b.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.15), Color.WHITE, Color(1, 1, 1, 0.6), 0.2, 4))
	b.add_theme_stylebox_override("pressed", _panel_style(bg.darkened(0.25), edge, Color(0, 0, 0, 0), 0.2, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

# ------------------------------------------------------------ build

func _build() -> void:
	# Low-res render target -> scaled up with nearest filtering = pixel art.
	_container = SubViewportContainer.new()
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_container.stretch = true
	_container.stretch_shrink = maxi(1, pixel_scale)
	_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE   # only grabs clicks while results are up
	add_child(_container)
	_sv = SubViewport.new()
	_sv.transparent_bg = true
	_sv.size_2d_override_stretch = true
	_container.add_child(_sv)
	_set_live(false)   # nothing to show until the finish: don't render a full-screen layer every frame
	_container.resized.connect(_fit_viewport)
	call_deferred("_fit_viewport")

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sv.add_child(_root)

	# --- Results (hidden until the cinematic ends)
	_results = Control.new()
	_results.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results.visible = false
	_root.add_child(_results)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.0, 0.02, 0.1, 0.35)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_results.add_child(_dim)

	# Title banner: RACE (white) RESULTS (gold) between checkered flags.
	_title = Banner.new()
	_anchor(_title, 0.5, 0.0, -560, 26, 560, 136)
	_results.add_child(_title)
	var th := HBoxContainer.new()
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_theme_constant_override("separation", 18)
	th.set_anchors_preset(Control.PRESET_FULL_RECT)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(th)
	th.add_child(_label("RACE", 76, Color.WHITE, 12))
	th.add_child(_label("RESULTS", 76, CYAN, 12))

	_sub = PanelContainer.new()
	_sub.add_theme_stylebox_override("panel", _panel_style(NAVY, CYAN, CYAN_GLOW, 0.25, 4))
	_anchor(_sub, 0.5, 0.0, -380, 150, 380, 214)
	_results.add_child(_sub)
	_sub_label = _label("", 34, Color.WHITE, 8)
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub.add_child(_sub_label)

	# Results table (left).
	_table = PanelContainer.new()
	_table.add_theme_stylebox_override("panel", _panel_style(NAVY, CYAN, CYAN_GLOW))
	_anchor(_table, 0.5, 0.0, -860, 240, 210, 860)
	_results.add_child(_table)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 10)
	_table.add_child(tv)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	tv.add_child(head)
	for spec in [["#", 86], ["", 60], ["", 78], ["RACER", 0], ["TIME", 230], ["GAP", 150]]:
		var h := _label(String(spec[0]), 28, CYAN, 6)
		if int(spec[1]) > 0:
			h.custom_minimum_size = Vector2(int(spec[1]), 0)
		else:
			h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(h)
	for i in 6:
		var row := PanelContainer.new()
		row.visible = false
		tv.add_child(row)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		row.add_child(hb)
		var pos := _label("1", 44, Color.WHITE, 8)
		pos.custom_minimum_size = Vector2(86, 0)
		pos.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var crown := Crown.new()
		crown.custom_minimum_size = Vector2(60, 44)
		crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var avatar := Avatar.new()
		avatar.custom_minimum_size = Vector2(66, 66)
		avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(12, 0)
		var nm := _label("", 38, Color.WHITE, 8)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var tm := _label("", 36, Color.WHITE, 8)
		tm.custom_minimum_size = Vector2(230, 0)
		tm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var gap := _label("", 28, SILVER, 6)
		gap.custom_minimum_size = Vector2(150, 0)
		gap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for c in [pos, crown, avatar, spacer, nm, tm, gap]:
			hb.add_child(c)
		_rows.append({"panel": row, "pos": pos, "crown": crown, "avatar": avatar, "name": nm, "time": tm, "gap": gap})

	# Winner card (right) with trophy + buttons.
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _panel_style(NAVY, CYAN, CYAN_GLOW))
	_anchor(_card, 0.5, 0.0, 250, 240, 860, 860)
	_results.add_child(_card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	_card.add_child(cv)
	var ct := _label("WINNER", 44, Color.WHITE, 10)
	ct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(ct)
	_trophy = Trophy.new()
	_trophy.custom_minimum_size = Vector2(0, 175)
	cv.add_child(_trophy)
	_winner_name = _label("", 48, GOLD, 10)
	_winner_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_winner_name)
	_winner_time = _label("", 34, Color.WHITE, 8)
	_winner_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_winner_time)
	# Free Race: adaptive AI level after this race (BotDirector). Ranked: "RANKED RACE".
	_ai_label = _label("", 24, Color.WHITE, 6)
	_ai_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_ai_label)
	var gap_c := Control.new()
	gap_c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(gap_c)
	var again := _button("NEXT MATCH  >>" if GameSession.online else "RACE AGAIN  >>", true, _on_again)
	again.name = "AgainButton"          # default pad focus
	cv.add_child(again)
	var menu := _button("MAIN MENU", false, _on_menu)
	menu.name = "MenuButton"            # B on a pad jumps here
	cv.add_child(menu)

	# Footer ticker with run stats.
	_ticker = Banner.new()
	_ticker.skew = 0.4
	_anchor(_ticker, 0.5, 1.0, -760, -196, 760, -116)
	_results.add_child(_ticker)
	_ticker_label = _label("", 32, GOLD, 8)
	_ticker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ticker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ticker_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ticker.add_child(_ticker_label)

	# --- Cinematic layers (on top of results)
	_wipe = Wipe.new()
	_wipe.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_wipe)

	_finish_label = _label("FINISH!", 190, Color.WHITE, 26)
	_finish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_finish_label, 0.5, 0.5, -900, -230, 900, 20)
	_finish_label.visible = false
	_root.add_child(_finish_label)
	_place_label = _label("", 84, GOLD, 16)
	_place_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_place_label, 0.5, 0.5, -700, 20, 700, 140)
	_place_label.visible = false
	_root.add_child(_place_label)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)

	_confetti = CPUParticles2D.new()
	_confetti.emitting = false
	_confetti.amount = 160
	_confetti.lifetime = 3.2
	_confetti.position = Vector2(960, -30)
	_confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_confetti.emission_rect_extents = Vector2(980, 10)
	_confetti.direction = Vector2(0, 1)
	_confetti.spread = 25.0
	_confetti.gravity = Vector2(0, 380)
	_confetti.initial_velocity_min = 80.0
	_confetti.initial_velocity_max = 260.0
	_confetti.angular_velocity_min = -360.0
	_confetti.angular_velocity_max = 360.0
	_confetti.scale_amount_min = 9.0
	_confetti.scale_amount_max = 16.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([CYAN, NeonUI.MAGENTA, NeonUI.VIOLET, GOLD, Color.WHITE])
	_confetti.color_initial_ramp = g
	_root.add_child(_confetti)

## Lay the UI out in full-screen coordinates, render it at 1/pixel_scale.
## The results layer is a full-screen render target. Drawing it during the race
## (when it is empty) cost a whole extra screen per frame, which hurt a lot on the web.
func _set_live(on: bool) -> void:
	if _container == null or _sv == null:
		return
	_container.visible = on
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED

func _fit_viewport() -> void:
	if _container != null and _sv != null and _container.size.x > 0.0:
		_sv.size_2d_override = Vector2i(_container.size.round())

# ------------------------------------------------------------ finish cinematic

func _on_result(place: int, _total: int, _time: float) -> void:
	_place = place
	_active = true
	_seq += 1
	var seq := _seq
	_set_live(true)
	_make_old_hud_click_through()

	# 1) Impact: white flash, slow motion, camera shake.
	_flash.color.a = 0.9
	_tween().tween_property(_flash, "color:a", 0.0, 0.45)
	Engine.time_scale = 0.3
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.has_method("apply_shake"):
		cam.apply_shake(0.6)

	# 2) Checkered wipe sweeps across.
	_wipe.progress = 0.0
	var tw := _tween()
	tw.tween_method(_set_wipe, 0.0, 1.0, 0.85).set_trans(Tween.TRANS_SINE)

	# 3) FINISH! slams in, then the place.
	_finish_label.visible = true
	_finish_label.modulate.a = 1.0
	_finish_label.pivot_offset = _finish_label.size * 0.5
	_finish_label.scale = Vector2(3.0, 3.0)
	_tween().tween_property(_finish_label, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_place_label.text = "%s PLACE!" % _ordinal(place)
	_place_label.label_settings.font_color = GOLD if place == 1 else (SILVER if place == 2 else (BRONZE if place == 3 else CYAN))
	_place_label.visible = true
	_place_label.modulate.a = 0.0
	_place_label.pivot_offset = _place_label.size * 0.5
	_place_label.scale = Vector2(0.4, 0.4)
	var pt := _tween()
	pt.tween_interval(0.35)
	pt.tween_property(_place_label, "modulate:a", 1.0, 0.15)
	pt.parallel().tween_property(_place_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# 4) Ease back to normal speed, swing to the orbit camera, show results.
	get_tree().create_timer(1.5, true, false, true).timeout.connect(_after_slowmo.bind(seq))

func _after_slowmo(seq: int) -> void:
	if seq != _seq or not _active:
		return
	_tween().tween_method(_set_time_scale, 0.3, 1.0, 0.5)
	_start_orbit_cam()
	var ft := _tween()
	ft.tween_property(_finish_label, "modulate:a", 0.0, 0.3)
	ft.parallel().tween_property(_place_label, "modulate:a", 0.0, 0.3)
	ft.tween_callback(_hide_finish_text)
	_show_results()

func _set_wipe(v: float) -> void:
	_wipe.progress = v
	_wipe.queue_redraw()

func _set_time_scale(v: float) -> void:
	if _active:
		Engine.time_scale = v

func _hide_finish_text() -> void:
	_finish_label.visible = false
	_place_label.visible = false

func _make_old_hud_click_through() -> void:
	var old := get_tree().root.find_child("RaceHUD", true, false)
	if old == null:
		return
	var stack: Array = [old]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and not (n is BaseButton):
			(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		for c in n.get_children():
			stack.append(c)

func _start_orbit_cam() -> void:
	if _kart == null:
		return
	if _orbit_cam == null:
		_orbit_cam = Camera3D.new()
		_orbit_cam.fov = 58.0
		_orbit_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		get_tree().current_scene.add_child(_orbit_cam)
	var fwd := -_kart.global_transform.basis.z
	_orbit_angle = atan2(fwd.z, fwd.x) + 0.6   # start in front-side of the kart
	_update_orbit(0.0)
	_orbit_cam.make_current()

func _update_orbit(real_delta: float) -> void:
	if _orbit_cam == null or _kart == null:
		return
	_orbit_angle += 0.22 * real_delta
	var p := _kart.get_global_transform_interpolated().origin
	_orbit_cam.global_position = p + Vector3(cos(_orbit_angle) * 9.5, 3.4, sin(_orbit_angle) * 9.5)
	_orbit_cam.look_at(p + Vector3.UP * 1.0, Vector3.UP)

# ------------------------------------------------------------ results

func _show_results() -> void:
	if _rm == null:
		return
	_results.visible = true
	_results.modulate.a = 1.0
	_container.mouse_filter = Control.MOUSE_FILTER_STOP   # let the buttons be clicked
	var standings: Array = _rm.get_standings()
	for e in standings:
		if e["is_player"] and e.get("finished", false):
			GameSession.record_best(get_tree().current_scene.scene_file_path, float(e["time"]))
	_fill(standings)
	var place := int(_rm.get("player_place"))
	_sub_label.text = "YOU FINISHED %s!" % _ordinal(place) if place == 1 else "YOU FINISHED %s  -  RACE AGAIN!" % _ordinal(place)
	_sub_label.label_settings.font_color = GOLD if place == 1 else Color.WHITE
	var best := float(_hud.get("_best_lap")) if _hud != null else INF
	var top := float(_hud.get("_top_kmh")) if _hud != null else 0.0
	var sga_txt := "     +%d SGA TO CLAIM" % PlayerData.last_coins if PlayerData.last_coins > 0 else ""
	_ticker_label.text = "BEST LAP  %s%s     TOP SPEED  %d KM/H     +%d XP" % ["--:--.--" if best == INF else _fmt(best), sga_txt, int(top), PlayerData.last_xp]
	if GameSession.mode != "competitive":
		_apply_free_summary(place)
	_update_ai_label()
	await get_tree().process_frame
	_fly_in(_title, Vector2(0, -260), 0.0)
	_fly_in(_sub, Vector2(0, -360), 0.08)
	_fly_in(_table, Vector2(-1400, 0), 0.12)
	_fly_in(_card, Vector2(1400, 0), 0.18)
	_fly_in(_ticker, Vector2(0, 320), 0.3)
	for i in _rows.size():
		var row: PanelContainer = _rows[i]["panel"]
		row.modulate.a = 0.0
		var rt := _tween()
		rt.tween_interval(0.45 + 0.09 * float(i))
		rt.tween_property(row, "modulate:a", 1.0, 0.2)
	_trophy.pivot_offset = _trophy.size * 0.5
	_trophy.scale = Vector2(0.1, 0.1)
	var tt := _tween()
	tt.tween_interval(0.5)
	tt.tween_property(_trophy, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if place <= 3:
		_confetti.restart()
		_confetti.emitting = true
		get_tree().create_timer(2.2, true, false, true).timeout.connect(func(): _confetti.emitting = false)

## Free Race results: mode headline + footer with medal, records and challenges
## (Free Race gives no XP; it does pay coins).
func _apply_free_summary(place: int) -> void:
	var fr: Dictionary = FreeRaceData.last_result
	if fr.is_empty():
		return
	var m := str(fr.get("mode", "race"))
	var medal := int(fr.get("medal", -1))
	var medal_txt := "" if medal < 0 else str(FreeRaceData.MEDALS[medal][0])
	match m:
		"coin_rush":
			_sub_label.text = "COIN RUSH  -  %d PICKUPS!" % int(fr["coins"])
		"time_trial":
			_sub_label.text = "TIME TRIAL  -  BEST LAP %s" % FreeRaceData.fmt(float(fr["best_lap"]))
		"elimination":
			if bool(fr.get("eliminated", false)):
				_sub_label.text = "ELIMINATED  -  %s PLACE" % _ordinal(place)
			elif place == 1:
				_sub_label.text = "LAST ONE STANDING!"
	if medal >= 0:
		_sub_label.text += "   %s MEDAL" % medal_txt
		_sub_label.label_settings.font_color = FreeRaceData.MEDALS[medal][2]
	var parts: Array = []
	if m == "coin_rush":
		parts.append("PICKUPS  %d" % int(fr["coins"]))
		parts.append("BEST  %d" % int(FreeRaceData.rush_best.get(str(fr.get("track", "")), fr["coins"])))
	else:
		parts.append("BEST LAP  %s" % FreeRaceData.fmt(float(fr["best_lap"])))
	if bool(fr.get("new_record", false)) or bool(fr.get("new_best_lap", false)):
		parts.append("NEW RECORD!")
	parts.append("CHALLENGES  %d/%d" % [int(fr.get("challenges_done", 0)), FreeRaceData.CHALLENGES.size()])
	_ticker_label.text = "     ".join(parts)
	# Sounds: medal jingle first, then the "new record" sting.
	var delay := 0.9
	if medal >= 0:
		get_tree().create_timer(delay, true, false, true).timeout.connect(_play_result_sound.bind("play_medal", medal))
		delay += 1.1
	if bool(fr.get("new_record", false)) or bool(fr.get("new_best_lap", false)):
		get_tree().create_timer(delay, true, false, true).timeout.connect(_play_result_sound.bind("play_record", -1))

func _play_result_sound(method: String, arg: int) -> void:
	var audio := get_tree().root.find_child("ArcadeAudio", true, false)
	if audio == null or not audio.has_method(method):
		return
	if arg >= 0:
		audio.call(method, arg)
	else:
		audio.call(method)

func _update_ai_label() -> void:
	if GameSession.mode == "competitive":
		_ai_label.text = _rm.online_status_text() if GameSession.online and _rm != null else "RANKED RACE"
		_ai_label.label_settings.font_color = GOLD
		return
	var ch: Dictionary = BotDirector.last_change
	var line2 := "FREE RACE  -  UNRANKED"
	var fresh: Array = FreeRaceData.last_result.get("new_challenges", [])
	if not fresh.is_empty():
		line2 = ("CHALLENGE DONE: %s" % fresh[0]) if fresh.size() == 1 else ("%d CHALLENGES DONE!" % fresh.size())
		line2 += "\nFREE RACE  -  UNRANKED"
	if ch.is_empty():
		_ai_label.text = line2
		_ai_label.label_settings.font_color = Color.WHITE if fresh.is_empty() else GOLD
		return
	var tier_now := str(ch["tier_after"])
	var d := float(ch["delta"])
	var line1 := ""
	if not bool(ch.get("auto", true)):
		line1 = "AI RIVALS  %s  (FIXED)" % tier_now
	elif tier_now != str(ch["tier_before"]):
		line1 = ("AI LEVEL UP!  %s" if d > 0.0 else "AI EASED OFF  %s") % tier_now
	elif d > 0.5:
		line1 = "AI RIVALS  %s  +  GETTING TOUGHER" % tier_now
	elif d < -0.5:
		line1 = "AI RIVALS  %s  -  EASING OFF" % tier_now
	else:
		line1 = "AI RIVALS  %s" % tier_now
	_ai_label.text = line1 + "\n" + line2
	_ai_label.label_settings.font_color = ch.get("color", Color.WHITE)
	if tier_now != str(ch["tier_before"]):
		var tw := _tween()
		tw.tween_interval(1.0)
		tw.tween_callback(func(): _ai_label.pivot_offset = _ai_label.size * 0.5)
		tw.tween_property(_ai_label, "scale", Vector2(1.18, 1.18), 0.12)
		tw.tween_property(_ai_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fly_in(c: Control, from_offset: Vector2, delay: float) -> void:
	var target := c.position
	c.position = target + from_offset
	var tw := _tween()
	tw.tween_interval(delay)
	tw.tween_property(c, "position", target, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fill(standings: Array) -> void:
	var winner_time := float(standings[0].get("time", 0.0)) if standings.size() > 0 else 0.0
	var tt_laps := _time_trial_laps(_rows.size() - standings.size())
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var panel: PanelContainer = r["panel"]
		if i >= standings.size():
			var li := i - standings.size()
			if li < tt_laps.size():
				_fill_lap_row(r, tt_laps[li])      # Time Trial: lap-by-lap list under your time
			else:
				panel.visible = false
			continue
		var e: Dictionary = standings[i]
		panel.visible = true
		var out := int(e.get("elim", 0)) > 0       # Elimination: knocked out
		(r["avatar"] as Control).modulate.a = 1.0
		var place := int(e["place"])
		var is_player := bool(e["is_player"])
		var finished := bool(e.get("finished", false))
		var t := float(e.get("time", 0.0))
		var col := _color_for(e)
		(r["pos"] as Label).text = str(place)
		(r["pos"] as Label).label_settings.font_color = GOLD if place == 1 else (SILVER if place == 2 else (BRONZE if place == 3 else Color.WHITE))
		var crown: Crown = r["crown"]
		crown.visible = place <= 3 and not out
		crown.col = GOLD if place == 1 else (SILVER if place == 2 else BRONZE)
		crown.queue_redraw()
		var av: Avatar = r["avatar"]
		av.col = col
		av.letter = String(e["name"]).substr(0, 1)
		av.queue_redraw()
		(r["name"] as Label).text = String(e["name"]) + ("  (YOU)" if is_player and String(e["name"]) != "YOU" else "")
		var tl: Label = r["time"]
		tl.text = "--:--.--" if t <= 0.0 else (_fmt(t) if finished else "~" + _fmt(t))
		tl.label_settings.font_color = Color.WHITE if finished else Color(0.55, 0.62, 0.78)
		var gl: Label = r["gap"]
		gl.text = ("WINNER" if finished else "") if i == 0 else ("+%.2fs" % (t - winner_time) if t > 0.0 and winner_time > 0.0 else "")
		gl.label_settings.font_color = GOLD if i == 0 else SILVER
		if bool(e.get("dnf", false)):     # online: did not finish / left the match
			tl.text = "LEFT" if bool(e.get("left", false)) else "DNF"
			tl.label_settings.font_color = Color(1.0, 0.6, 0.55)
			gl.text = ""
		if bool(e.get("review", false)):
			gl.text = "REVIEW"
			gl.label_settings.font_color = Color(1.0, 0.75, 0.3)
		if out:
			tl.text = "OUT"
			tl.label_settings.font_color = Color(1.0, 0.4, 0.38)
			gl.text = "LAP %d" % maxi(1, int(e.get("elim_lap", 1)))
			gl.label_settings.font_color = Color(1.0, 0.6, 0.55)
		# 1st = gold bar, you = bright cyan bar, others = dark rows.
		var style: StyleBoxFlat
		if place == 1:
			style = _panel_style(GOLD_DARK, GOLD, Color(1.0, 0.75, 0.1, 0.5), 0.0, 4)
		elif is_player:
			style = _panel_style(Color(0.13, 0.9, 1.0, 0.16), CYAN, CYAN_GLOW, 0.0, 4)
		else:
			style = _panel_style(NAVY_ROW, NeonUI.LINE, Color(0, 0, 0, 0), 0.0, 3)
		if out:
			style = _panel_style(Color(0.22, 0.05, 0.08, 0.95), Color(0.85, 0.25, 0.25), Color(0.8, 0.1, 0.1, 0.35), 0.0, 3)
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		panel.add_theme_stylebox_override("panel", style)
		(r["name"] as Label).label_settings.font_color = CYAN if is_player else NeonUI.TEXT
	if standings.size() > 0:
		var w: Dictionary = standings[0]
		_winner_name.text = "YOU!" if w["is_player"] else String(w["name"])
		_winner_name.label_settings.font_color = _color_for(w)
		var wt := float(w.get("time", 0.0))
		_winner_time.text = "--:--.--" if wt <= 0.0 else _fmt(wt)

## Time Trial: [{n, t, best, gap}] for the last `max_rows` laps of the run (empty in other modes).
func _time_trial_laps(max_rows: int) -> Array:
	var fr: Dictionary = FreeRaceData.last_result
	if max_rows <= 0 or GameSession.mode == "competitive" or str(fr.get("mode", "")) != "time_trial":
		return []
	var laps: Array = fr.get("laps", [])
	if laps.is_empty():
		return []
	var best := INF
	for t in laps:
		best = minf(best, float(t))
	var out: Array = []
	for i in range(maxi(0, laps.size() - max_rows), laps.size()):
		var t := float(laps[i])
		out.append({"n": i + 1, "t": t, "best": absf(t - best) < 0.0005, "gap": t - best})
	return out

func _fill_lap_row(r: Dictionary, e: Dictionary) -> void:
	var is_best := bool(e["best"])
	(r["panel"] as PanelContainer).visible = true
	(r["crown"] as Control).visible = false
	(r["avatar"] as Control).modulate.a = 0.0
	var pos: Label = r["pos"]
	pos.text = "L%d" % int(e["n"])
	pos.label_settings.font_color = GOLD if is_best else SILVER
	var nm: Label = r["name"]
	nm.text = "LAP %d%s" % [int(e["n"]), "   BEST" if is_best else ""]
	nm.label_settings.font_color = GOLD if is_best else Color.WHITE
	var tl: Label = r["time"]
	tl.text = _fmt(float(e["t"]))
	tl.label_settings.font_color = Color.WHITE
	var gl: Label = r["gap"]
	gl.text = "" if is_best else "+%.2fs" % float(e["gap"])
	gl.label_settings.font_color = SILVER
	var style: StyleBoxFlat
	if is_best:
		style = _panel_style(GOLD_DARK, GOLD, Color(1.0, 0.75, 0.1, 0.4), 0.0, 3)
	else:
		style = _panel_style(NAVY_ROW, NeonUI.LINE, Color(0, 0, 0, 0), 0.0, 3)
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	(r["panel"] as PanelContainer).add_theme_stylebox_override("panel", style)

func _process(delta: float) -> void:
	if not _active:
		return
	var real_delta := delta / maxf(Engine.time_scale, 0.05)
	_update_orbit(real_delta)
	if _results.visible:
		_trophy.spin += real_delta * 0.4
		_trophy.queue_redraw()
		_refresh -= real_delta
		if _refresh <= 0.0 and _rm != null:
			_refresh = 0.25
			_fill(_rm.get_standings())   # bot times fill in live as they finish
			if GameSession.online:
				_online_refresh()

# ------------------------------------------------------------ buttons / reset

## Online: status line (verifying -> official) and my official place.
func _online_refresh() -> void:
	_update_ai_label()
	if String(_rm.get("server_state")) == "official":
		var place := int(_rm.get("player_place"))
		_sub_label.text = "YOU FINISHED %s!" % _ordinal(place)
		_sub_label.label_settings.font_color = GOLD if place == 1 else Color.WHITE

func _on_again() -> void:
	if GameSession.online:
		GameSession.menu_start = "online"   # online: back to the match screen, not a local restart
		GameSession.online_autojoin = true  # ...and straight into the next match
		_on_menu()
		return
	if _rm != null and _rm.has_method("restart_race"):
		_rm.restart_race()

func _on_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://Game/Scenes/Menus/MenuFlow.tscn")

func _reset() -> void:
	_active = false
	_seq += 1
	Engine.time_scale = 1.0
	_set_live(false)
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results.visible = false
	_finish_label.visible = false
	_place_label.visible = false
	_flash.color.a = 0.0
	_wipe.progress = 0.0
	_wipe.queue_redraw()
	_confetti.emitting = false
	if _orbit_cam != null:
		_orbit_cam.queue_free()
		_orbit_cam = null
	var cam := get_tree().root.find_child("ThirdPersonCamera", true, false) as Camera3D
	if cam != null:
		cam.make_current()
