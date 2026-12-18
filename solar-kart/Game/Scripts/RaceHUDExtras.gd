class_name RaceHUDExtras
extends CanvasLayer

## Main race HUD (built in code). Replaces the old art panels with a clean,
## animated arcade HUD and keeps the old HUD only for pause / finish / respawn
## / out-of-bounds screens.
##   Top-left : lap + race time + last lap, standings below
##   Top-right: coins pill (next to pause), minimap
##   Bottom-left : live speed gauge + nitro bar
##   Bottom-right: big race position
##   Centre: countdown, banners, WRONG WAY; bottom-centre drift meter
##   Speed lines on a layer UNDER the pixel filter so they get pixelated too.

# Neon Circuit palette (Game/UI/NeonUI.gd): cyan = you, magenta = rivals/laps, gold = money.
const NAVY := Color(0.02, 0.03, 0.07, 0.78)
const CYAN := NeonUI.CYAN
const OUT_GREY := Color(0.42, 0.45, 0.52)   # eliminated racers in the standings
const MAGENTA := NeonUI.MAGENTA
const VIOLET := NeonUI.VIOLET
const GOLD := NeonUI.GOLD
const RED := NeonUI.RED
const GREEN := NeonUI.GREEN
const MUTED := NeonUI.MUTED
const OUTLINE := NeonUI.INK
const BOT_COLORS := NeonUI.RIVALS
const TIER_COLORS := NeonUI.TIERS
const GAUGE_MAX_KMH := 200.0
const SKIN := preload("res://Game/UI/RaceHud/RaceHudSkin.gd")   # pixel panels, numerals, icons
const LAP_RED := Color("FF4A55")
const OLD_HUD_HIDE := ["Root/TopLeft", "Root/TopCenter", "Root/TopRight/CoinPanel", "Root/BottomLeft", "Root/BottomRight"]

# ------------------------------------------------------------ widgets

## The track outline (hundreds of points) is drawn once; only the racer dots
## (a child layer) are redrawn every frame.
class MiniMap extends Control:
	var pts := PackedVector2Array():
		set(v):
			pts = v
			queue_redraw()
	var dots: Array = []:
		set(v):
			dots = v
			if _dot_layer != null:
				_dot_layer.queue_redraw()
	var box_style: StyleBox
	var _dot_layer: MiniMapDots

	func _ready() -> void:
		_dot_layer = MiniMapDots.new()
		_dot_layer.map = self
		_dot_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dot_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_dot_layer)

	func _draw() -> void:
		if box_style != null:
			draw_style_box(box_style, Rect2(Vector2.ZERO, size))
		if pts.size() < 2:
			return
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(0.01, 0.02, 0.06), 15.0)
		draw_polyline(closed, Color(0.36, 0.60, 0.92), 9.0)
		draw_polyline(closed, Color(0.80, 0.93, 1.0), 3.0)
		draw_rect(Rect2(pts[0] - Vector2(5, 5), Vector2(10, 10)), Color(1, 1, 1))
		draw_rect(Rect2(pts[0] - Vector2(5, 5), Vector2(5, 5)), Color(0, 0, 0))
		draw_rect(Rect2(pts[0], Vector2(5, 5)), Color(0, 0, 0))

class MiniMapDots extends Control:
	var map: MiniMap

	func _draw() -> void:
		if map == null:
			return
		for pass_i in 2:
			for d in map.dots:
				if bool(d["player"]) != (pass_i == 1):
					continue
				var p: Vector2 = d["p"]
				var r := 8.0 if d["player"] else 6.0
				var col: Color = d["col"]
				if d["player"]:                     # you: a bright ring with a white core
					draw_circle(p, r + 8.0, Color(col.r, col.g, col.b, 0.28))
					draw_circle(p, r + 4.5, Color(0.01, 0.02, 0.06))
					draw_circle(p, r + 2.0, col)
					draw_circle(p, r - 3.5, Color.WHITE)
				else:
					draw_circle(p, r + 2.5, Color(0.01, 0.02, 0.06))
					draw_circle(p, r, col)

## Speedometer + nitro bar. The frame is one picture and the lit segments are one
## small shader, so the whole gauge costs 2 draw calls instead of ~60.
class Gauge extends Control:
	var speed_ratio := 0.0
	var nitro_ratio := 1.0
	var boosting := false
	var t := 0.0
	var _mat: ShaderMaterial

	func _ready() -> void:
		add_child(SKIN.picture("gauge_base", Vector2.ZERO, Vector2(340, 270)))
		var lit := ColorRect.new()
		lit.size = Vector2(340, 270)
		lit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://Game/Shaders/HudGauge.gdshader")
		lit.material = _mat
		add_child(lit)
		refresh()

	func refresh() -> void:
		if _mat == null:
			return
		_mat.set_shader_parameter("speed", speed_ratio)
		_mat.set_shader_parameter("nitro", nitro_ratio)
		_mat.set_shader_parameter("boost", (0.5 + 0.5 * sin(t * 22.0)) if boosting else 0.0)

class CoinIcon extends Control:
	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 16.0, Color(0.75, 0.5, 0.05))
		draw_circle(c, 13.0, Color(1.0, 0.82, 0.2))
		draw_arc(c, 8.5, 0.0, TAU, 16, Color(0.8, 0.55, 0.08), 3.0)

class SpeedLines extends Control:
	var intensity := 0.0
	var lines: Array = []

	func _ready() -> void:
		for i in 46:
			lines.append(_fresh(randf()))

	func _fresh(r: float) -> Dictionary:
		return {"a": randf() * TAU, "r": r, "spd": randf_range(1.4, 2.6), "len": randf_range(0.08, 0.2), "w": randf_range(2.0, 5.0)}

	var _was_drawn := false

	func step(delta: float) -> void:
		if intensity < 0.02:
			if _was_drawn:            # clear once, then stop redrawing an invisible layer
				_was_drawn = false
				queue_redraw()
			return
		_was_drawn = true
		for i in lines.size():
			var l: Dictionary = lines[i]
			l["r"] = float(l["r"]) + float(l["spd"]) * delta * (0.5 + intensity)
			if float(l["r"]) > 1.0:
				lines[i] = _fresh(0.0)
		queue_redraw()

	func _draw() -> void:
		if intensity < 0.02:
			return
		var c := size * 0.5
		var max_r := c.length()
		for l in lines:
			var dir := Vector2(cos(float(l["a"])), sin(float(l["a"])))
			var r0 := lerpf(0.42, 1.0, float(l["r"])) * max_r
			var r1 := r0 + float(l["len"]) * max_r * intensity
			draw_line(c + dir * r0, c + dir * r1, Color(1, 1, 1, 0.5 * intensity), float(l["w"]))
		# Cyan boost glow around the screen edge.
		for k in 6:
			var inset := float(k) * 6.0
			draw_rect(Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0), Color(0.3, 0.85, 1.0, 0.06 * intensity * float(6 - k) / 6.0), false, 6.0)

# ------------------------------------------------------------ state

var _rm: Node
var _kart: Node
var _slow_t := 0.0
var _hint_state := ""
var _drift_tier_shown := -1
var _gauge_sig := Vector4(-1, -1, -1, -1)
var _rows: Array = []
var _minimap: MiniMap
var _gauge: Gauge
var _speed_label: Label
var _nitro_hint: Label
var _lap_value: Label
var _time_value: Label
var _last_value: Label
var _coin_label: Label
var _coin_box: Control
var _place_pic: TextureRect
var _place_total: Label
var _place_box: Control
var _count: TextureRect
var _banner: Label
var _popup: Label
var _wrong: Label
var _drift_panel: PanelContainer
var _drift_label: Label
var _pips: Array = []
var _turbo_label: Label
var _lines: SpeedLines
var _map_min := Vector2.ZERO
var _map_scale := 1.0
var _map_off := Vector2.ZERO
var _last_place := 0
var _shown_place := 0
var _last_coins := -1
var _lap_start := 0.0
var _ww_active := false
var _was_turbo := false
var _time := 0.0
var _row_player_style: StyleBox
var _row_plain_style: StyleBox
var _gameplay_nodes: Array = []
var _results: Control
var _res_sub: Label
var _res_rows: Array = []
var _podium: Array = []
var _res_stats: Label
var _results_shown := false
var _best_lap := INF
var _top_kmh := 0.0

func _ready() -> void:
	layer = 2
	_row_player_style = SKIN.box("hud_row_you", 15, Vector4(16, 3, 16, 3))
	_row_plain_style = SKIN.box("hud_row", 15, Vector4(16, 3, 16, 3))
	_build_ui()
	call_deferred("_connect")

# ------------------------------------------------------------ helpers

func _style(border: Color, bg: Color = NAVY) -> StyleBoxFlat:
	var s := NeonUI.style(border, bg, 2, 0.0, 0.0, 8)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

func _label(text: String, font_size: int, col: Color, outline: int = 6) -> Label:
	var l := Label.new()
	l.text = text
	# Small captions use the upright body font; everything else the heavy italic.
	l.label_settings = NeonUI.label_settings(font_size, col, maxi(2, outline / 2), font_size <= 20)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # panels are nearest-filtered, text is not
	return l

func _anchor(c: Control, ax: float, ay: float, left: float, top: float, right: float, bottom: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom

func _panel(border: Color = Color.WHITE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", SKIN.box("hud_panel", 30, Vector4(24, 12, 24, 12), border))
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _pop(c: Control, from: float = 1.4) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(from, from)
	create_tween().tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _ordinal(n: int) -> String:
	match n:
		1: return "1ST"
		2: return "2ND"
		3: return "3RD"
		_: return "%dTH" % n

func _fmt_time(t: float) -> String:
	return "%02d:%02d.%02d" % [int(t / 60.0), int(fmod(t, 60.0)), int(fmod(t, 1.0) * 100.0)]

# ------------------------------------------------------------ build

func _build_ui() -> void:
	# Speed lines live UNDER the pixel filter (layer 0) so they get pixelated.
	var lines_layer := CanvasLayer.new()
	lines_layer.layer = -1
	add_child(lines_layer)
	_lines = SpeedLines.new()
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines_layer.add_child(_lines)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Top-left: lap + time
	var race := _panel()
	_anchor(race, 0.0, 0.0, 34, 22, 406, 22)
	root.add_child(race)
	_gameplay_nodes.append(race)
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 16)
	race.add_child(rh)
	var lap_box := VBoxContainer.new()
	lap_box.add_theme_constant_override("separation", -6)
	lap_box.add_child(_label("LAP", 24, LAP_RED, 6))
	_lap_value = _label("1/3", 50, Color.WHITE, 8)
	lap_box.add_child(_lap_value)
	rh.add_child(lap_box)
	var rule := ColorRect.new()
	rule.color = Color(CYAN.r, CYAN.g, CYAN.b, 0.35)
	rule.custom_minimum_size = Vector2(3, 0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.add_child(rule)
	var time_box := VBoxContainer.new()
	time_box.add_theme_constant_override("separation", -2)
	time_box.add_child(_label("TIME", 24, CYAN, 6))
	_time_value = _label("00:00.00", 38, Color.WHITE, 6)
	time_box.add_child(_time_value)
	_last_value = _label("LAST --:--.--", 21, Color("C6D6F2"), 4)
	time_box.add_child(_last_value)
	rh.add_child(time_box)

	# --- Standings (under race panel)
	var stand := PanelContainer.new()        # no outer frame: every row is its own plate
	stand.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	stand.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(stand, 0.0, 0.0, 40, 172, 382, 172)
	root.add_child(stand)
	_gameplay_nodes.append(stand)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	stand.add_child(vb)
	for i in 8:
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", _row_plain_style)
		row_panel.visible = false
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		row_panel.add_child(hb)
		var place := _label("1ST", 24, Color.WHITE)
		place.custom_minimum_size = Vector2(58, 0)
		var chip := SKIN.picture("hud_helmet", Vector2.ZERO, Vector2(36, 36))
		chip.custom_minimum_size = Vector2(36, 36)
		var nm := _label("NAME", 24, Color.WHITE)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lap := _label("1/3", 21, Color("C6D6F2"), 4)
		hb.add_child(place)
		hb.add_child(chip)
		hb.add_child(nm)
		hb.add_child(lap)
		vb.add_child(row_panel)
		_rows.append({"panel": row_panel, "place": place, "chip": chip, "name": nm, "lap": lap})

	# --- Top-right: coins pill (left of the old pause button) + minimap
	var coins := _panel()
	_anchor(coins, 1.0, 0.0, -330, 28, -105, 96)
	root.add_child(coins)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 12)
	ch.alignment = BoxContainer.ALIGNMENT_CENTER
	coins.add_child(ch)
	var icon := TextureRect.new()       # pickups are worth SGA in online matches
	icon.texture = UIKit.tex("ico_sga")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(36, 36)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ch.add_child(icon)
	_coin_label = _label("0", 38, GOLD, 6)
	ch.add_child(_coin_label)
	_coin_box = coins
	# Free races earn no SGA, so the counter only shows in online matches.
	# (Coin Rush keeps it: there the pickups are the score.)
	coins.visible = GameSession.online or (GameSession.mode != "competitive" and FreeRaceData.mode == "coin_rush")
	if coins.visible:
		_gameplay_nodes.append(coins)

	_minimap = MiniMap.new()
	_minimap.box_style = SKIN.box("hud_panel", 30)
	_minimap.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_minimap, 1.0, 0.0, -294, 122, -34, 382)
	root.add_child(_minimap)
	_gameplay_nodes.append(_minimap)

	# --- Bottom-left: speed gauge + nitro bar
	_gauge = Gauge.new()
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_gauge, 0.0, 1.0, 40, -310, 380, -40)
	root.add_child(_gauge)
	_gameplay_nodes.append(_gauge)
	_speed_label = _label("0", 68, Color.WHITE, 10)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label.position = Vector2(0, 62)
	_speed_label.size = Vector2(340, 80)
	_gauge.add_child(_speed_label)
	var kmh := _label("KM/H", 23, Color("DCE8FF"), 6)
	kmh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kmh.position = Vector2(0, 134)
	kmh.size = Vector2(340, 26)
	_gauge.add_child(kmh)
	var bolt := SKIN.picture("hud_bolt", Vector2(20, 180), Vector2(30, 36))
	_gauge.add_child(bolt)
	var nitro_lbl := _label("NITRO", 22, Color.WHITE, 6)
	nitro_lbl.position = Vector2(54, 182)
	_gauge.add_child(nitro_lbl)
	_nitro_hint = _label(nitro_hint(), 21, MUTED, 6)
	_nitro_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_nitro_hint.position = Vector2(120, 183)
	_nitro_hint.size = Vector2(198, 24)
	_gauge.add_child(_nitro_hint)

	# --- Bottom-right: big position
	var pb := HBoxContainer.new()
	pb.alignment = BoxContainer.ALIGNMENT_END
	pb.add_theme_constant_override("separation", 6)
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(pb, 1.0, 1.0, -520, -210, -50, -40)
	root.add_child(pb)
	_gameplay_nodes.append(pb)
	_place_pic = SKIN.picture("place_1", Vector2.ZERO, Vector2.ZERO)
	_place_pic.size_flags_vertical = Control.SIZE_SHRINK_END
	_place_total = _label("/4", 58, Color.WHITE, 14)
	_place_total.size_flags_vertical = Control.SIZE_SHRINK_END
	pb.add_child(_place_pic)
	pb.add_child(_place_total)
	_place_box = pb

	# --- Centre: countdown, banner, popup, wrong way
	_count = SKIN.picture("count_3", Vector2.ZERO, Vector2.ZERO)
	_anchor(_count, 0.5, 0.5, -400, -212, 400, 4)
	_count.visible = false
	root.add_child(_count)

	_banner = _label("", 84, CYAN, 14)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_banner, 0.5, 0.5, -600, -260, 600, -150)
	_banner.visible = false
	root.add_child(_banner)

	_popup = _label("", 40, GREEN, 8)
	_popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_popup, 0.5, 0.0, -400, 116, 400, 174)
	_popup.visible = false
	root.add_child(_popup)

	_wrong = _label("WRONG WAY!", 96, RED, 16)
	_wrong.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_wrong, 0.5, 0.5, -600, -60, 600, 60)
	_wrong.visible = false
	root.add_child(_wrong)

	# --- Bottom-centre: drift meter + mini-turbo flash
	_drift_panel = _panel()
	_anchor(_drift_panel, 0.5, 1.0, -170, -130, 170, -60)
	_drift_panel.modulate.a = 0.0
	root.add_child(_drift_panel)
	_gameplay_nodes.append(_drift_panel)
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 10)
	dh.alignment = BoxContainer.ALIGNMENT_CENTER
	_drift_panel.add_child(dh)
	_drift_label = _label("DRIFT", 28, Color.WHITE)
	dh.add_child(_drift_label)
	for i in 3:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(58, 18)
		pip.color = Color(1, 1, 1, 0.1)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dh.add_child(pip)
		_pips.append(pip)
	_turbo_label = _label("MINI-TURBO!", 44, MAGENTA, 10)
	_turbo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_turbo_label, 0.5, 1.0, -300, -210, 300, -145)
	_turbo_label.visible = false
	root.add_child(_turbo_label)

# ------------------------------------------------------------ wiring

func _connect() -> void:
	_rm = get_tree().root.find_child("RaceManager", true, false)
	_kart = get_tree().root.find_child("PlayerKart", true, false)
	_hide_old_hud()
	if _rm == null:
		return
	_rm.countdown_tick.connect(_on_countdown)
	_rm.race_started.connect(_on_race_started)
	_rm.lap_completed.connect(_on_lap)
	_rm.race_result.connect(_on_result)
	if _rm.has_signal("wrong_way_changed"):
		_rm.wrong_way_changed.connect(func(active: bool): _ww_active = active)

func _hide_old_hud() -> void:
	var old := get_tree().root.find_child("RaceHUD", true, false)
	if old == null:
		return
	for path in OLD_HUD_HIDE:
		var n := old.get_node_or_null(NodePath(path))
		if n is CanvasItem:
			(n as CanvasItem).visible = false
	var cd := old.get_node_or_null("Root/Center/CountdownLabel")
	if cd is CanvasItem:
		(cd as CanvasItem).self_modulate.a = 0.0   # we draw our own countdown

func _racing() -> bool:
	return _rm != null and int(_rm.get("state")) == 1

func _on_countdown(text: String) -> void:
	var art: String = {"3": "count_3", "2": "count_2", "1": "count_1", "GO!": "count_go"}.get(text, "")
	if art == "":
		return
	_count.texture = SKIN.tex(art)
	_count.visible = true
	_count.modulate.a = 1.0
	_pop(_count, 1.8)

func _on_race_started() -> void:
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(_count, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _count.visible = false)

func _on_lap(lap: int, total: int) -> void:
	var now := float(_rm.get("race_time"))
	if lap <= 1:
		_banner.visible = false
		_last_place = 0
		_best_lap = INF
		_top_kmh = 0.0
		_hide_results()
		_lap_start = 0.0
		_last_value.text = "LAST --:--.--"
		return
	_last_value.text = "LAST " + _fmt_time(now - _lap_start)
	_best_lap = minf(_best_lap, now - _lap_start)
	_lap_start = now
	if total >= 99:
		return
	if lap == total:
		_show_banner("FINAL LAP!", MAGENTA)
	else:
		_show_banner("LAP %d/%d" % [lap, total], CYAN)

## How to fire nitro on this device: touch button, controller or keyboard.
static func nitro_hint() -> String:
	if GameSettings.show_touch_controls():
		return "HOLD NITRO"
	if not Input.get_connected_joypads().is_empty():
		return "HOLD  A"
	return "HOLD SPACE"

func _on_result(place: int, _total: int, _time_s: float) -> void:
	_ww_active = false
	_best_lap = minf(_best_lap, float(_rm.get("race_time")) - _lap_start)
	call_deferred("_hide_old_finish")
	for n in _gameplay_nodes:
		(n as CanvasItem).visible = false   # clean frame for the finish cinematic
	_lines.intensity = 0.0

func _show_banner(text: String, col: Color) -> void:
	_banner.text = text
	_banner.label_settings.font_color = col
	_banner.visible = true
	_banner.modulate.a = 1.0
	_pop(_banner, 1.5)
	var tw := create_tween()
	tw.tween_interval(1.65)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _banner.visible = false)

func _show_popup(text: String, col: Color) -> void:
	_popup.text = text
	_popup.label_settings.font_color = col
	_popup.visible = true
	_popup.modulate.a = 1.0
	_pop(_popup, 1.3)
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(_popup, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func(): _popup.visible = false)

# ------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	_time += delta
	if _rm == null:
		return
	if _minimap.pts.is_empty() and _rm.has_method("get_track_points"):
		_init_minimap(_rm.get_track_points())
	_update_race_panel()
	# Standings, place and minimap dots change slowly: 10 times a second is plenty
	# (doing it every frame cost several ms per frame in the browser).
	_slow_t -= delta
	if _slow_t <= 0.0:
		_slow_t = 0.1
		var standings: Array = _rm.get_standings() if _rm.has_method("get_standings") else []
		_update_standings(standings)
		_update_position(standings)
		_update_minimap(standings)
	_update_gauge(delta)
	_update_drift()
	_wrong.visible = _ww_active and _racing()
	if _wrong.visible:
		_wrong.modulate.a = 0.55 + 0.45 * sin(_time * 12.0)

func _update_race_panel() -> void:
	var total := int(_rm.get("total_laps"))
	if total >= 99:   # Free Race Coin Rush: timed, no lap limit
		_lap_value.text = str(int(_rm.get("current_lap")))
	else:
		_lap_value.text = "%d/%d" % [mini(int(_rm.get("current_lap")), total), total]
	if int(_rm.get("state")) != 3:   # freeze on FINISHED
		_time_value.text = _fmt_time(snappedf(float(_rm.get("race_time")), 0.05))
	var coins := int(_rm.get("coins"))
	if coins != _last_coins:
		if _last_coins >= 0 and coins > _last_coins:
			_pop(_coin_box, 1.2)
		_last_coins = coins
		_coin_label.text = str(coins)

func _color_for(entry: Dictionary) -> Color:
	if entry["is_player"]:
		return CYAN
	return BOT_COLORS[int(entry["id"]) % BOT_COLORS.size()]

func _update_standings(standings: Array) -> void:
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var panel: PanelContainer = row["panel"]
		if i >= standings.size():
			panel.visible = false
			row["sig"] = ""
			continue
		var e: Dictionary = standings[i]
		panel.visible = true
		var is_player := bool(e["is_player"])
		var out := int(e.get("elim", 0)) > 0          # knocked out (Elimination mode)
		var lap_txt := "OUT" if out else "%d/%d" % [int(e["lap"]), int(_rm.get("total_laps"))]
		# Only touch the UI when this row actually changed: re-applying a style
		# override every frame forces Godot to re-layout the HUD every frame.
		var sig := "%s|%s|%s|%s|%d|%s" % [e["place"], e["name"], lap_txt, is_player, int(e.get("id", 0)), out]
		if row.get("sig", "") == sig:
			continue
		row["sig"] = sig
		(row["place"] as Label).text = _ordinal(int(e["place"]))
		(row["name"] as Label).text = String(e["name"])
		(row["lap"] as Label).text = lap_txt
		var tint := CYAN if is_player else NeonUI.TEXT
		if out:
			tint = OUT_GREY
		(row["name"] as Label).label_settings.font_color = tint
		(row["place"] as Label).label_settings.font_color = tint
		(row["lap"] as Label).modulate = OUT_GREY if out else Color.WHITE
		(row["chip"] as TextureRect).modulate = OUT_GREY if out else _color_for(e)
		panel.modulate.a = 0.6 if out else 1.0
		panel.add_theme_stylebox_override("panel", _row_player_style if is_player and not out else _row_plain_style)

func _update_position(standings: Array) -> void:
	var place := 0
	for e in standings:
		if e["is_player"]:
			place = int(e["place"])
	if place == 0:
		return
	_place_total.text = "/%d" % standings.size()
	if place != _shown_place:
		_place_pic.texture = SKIN.tex("place_%d" % clampi(place, 1, 8))
		if _shown_place != 0:
			_pop(_place_box, 1.25)
		_shown_place = place
	if _racing() and _last_place != 0 and place != _last_place:
		if place < _last_place:
			_show_popup("OVERTAKE!  %s" % _ordinal(place), GREEN)
		else:
			_show_popup("OVERTAKEN  %s" % _ordinal(place), RED)
	_last_place = place

func _init_minimap(track: PackedVector3Array) -> void:
	if track.size() < 2:
		return
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for p in track:
		mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.z))
		mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.z))
	var box := _minimap.size
	if box.x < 10.0:
		box = Vector2(260, 260)
	var pad := 34.0
	var span := maxf(mx.x - mn.x, mx.y - mn.y)
	_map_scale = (minf(box.x, box.y) - pad * 2.0) / maxf(span, 1.0)
	_map_min = mn
	_map_off = (box - (mx - mn) * _map_scale) * 0.5
	var pts := PackedVector2Array()
	for p in track:
		pts.append(_to_map(p))
	_minimap.pts = pts

func _to_map(p: Vector3) -> Vector2:
	return (Vector2(p.x, p.z) - _map_min) * _map_scale + _map_off

func _update_minimap(standings: Array) -> void:
	if _minimap.pts.is_empty():
		return
	var dots: Array = []
	for e in standings:
		dots.append({"p": _to_map(e["pos"]), "col": OUT_GREY if int(e.get("elim", 0)) > 0 else _color_for(e), "player": e["is_player"]})
	_minimap.dots = dots                # redraws only the dot layer

func _update_gauge(delta: float) -> void:
	if _kart == null or not _kart.has_method("forward_speed"):
		return
	var kmh := maxf(0.0, float(_kart.forward_speed()) * 3.6)
	_speed_label.text = "%d" % int(kmh)
	if _racing():
		_top_kmh = maxf(_top_kmh, kmh)
	_gauge.speed_ratio = lerpf(_gauge.speed_ratio, clampf(kmh / GAUGE_MAX_KMH, 0.0, 1.0), 12.0 * delta)
	_gauge.t = _time
	var nitro: Node = _kart.get("nitro")
	var boost := float(_kart.boost_level()) if _kart.has_method("boost_level") else 0.0
	if nitro != null:
		_gauge.nitro_ratio = float(nitro.charge_ratio())
		var active := bool(nitro.is_active())
		_gauge.boosting = active
		# LabelSettings changes re-shape the text: only on a state change. The
		# "ready" pulse uses self_modulate, which costs nothing.
		var state := "boost" if active else ("ready" if bool(nitro.is_ready()) else "charge")
		if state != _hint_state:
			_hint_state = state
			match state:
				"boost":
					_nitro_hint.text = "BOOST!"
					_nitro_hint.label_settings.font_color = Color.WHITE
				"ready":
					_nitro_hint.text = nitro_hint()
					_nitro_hint.label_settings.font_color = Color.WHITE
				_:
					_nitro_hint.text = "CHARGING"
					_nitro_hint.label_settings.font_color = Color("9FB4DA")
		_nitro_hint.self_modulate = CYAN.lerp(Color.WHITE, 0.5 + 0.5 * sin(_time * 6.0)) if state == "ready" else Color.WHITE
	# Redraw the gauge only when it visibly changes (boost keeps it animating).
	var sig := Vector4(snappedf(_gauge.speed_ratio, 0.004), snappedf(_gauge.nitro_ratio, 0.01), 1.0 if _gauge.boosting else 0.0, 0.0)
	if sig != _gauge_sig or _gauge.boosting:
		_gauge_sig = sig
		_gauge.refresh()
	# Speed lines: strong during boost, faint near top speed.
	var top_speed := clampf((kmh / 3.6 - 30.0) / 10.0, 0.0, 1.0) * 0.25
	_lines.intensity = lerpf(_lines.intensity, maxf(boost, top_speed), 8.0 * delta)
	_lines.step(delta)

func _update_drift() -> void:
	if _kart == null or not _kart.has_method("is_drifting"):
		return
	var drifting: bool = _kart.is_drifting()
	var tier: int = _kart.drift_tier()
	_drift_panel.modulate.a = move_toward(_drift_panel.modulate.a, 1.0 if drifting else 0.0, 0.15)
	if tier != _drift_tier_shown:          # colours only change with the tier
		_drift_tier_shown = tier
		for i in _pips.size():
			var pip: ColorRect = _pips[i]
			pip.color = TIER_COLORS[i] if tier > i else Color(1, 1, 1, 0.1)
		_drift_label.label_settings.font_color = TIER_COLORS[tier - 1] if tier > 0 else Color.WHITE
	var turbo: bool = _kart.mini_turbo_active()
	if turbo and not _was_turbo:
		_turbo_label.visible = true
		_turbo_label.modulate.a = 1.0
		_pop(_turbo_label, 1.4)
		var tw := create_tween()
		tw.tween_interval(0.5)
		tw.tween_property(_turbo_label, "modulate:a", 0.0, 0.3)
		tw.tween_callback(func(): _turbo_label.visible = false)
	_was_turbo = turbo

# ------------------------------------------------------------ finish helpers
# (The results screen itself lives in RaceFinishScreen.gd, under the pixel filter.)

func _hide_old_finish() -> void:
	var old := get_tree().root.find_child("RaceHUD", true, false)
	if old != null:
		var fp := old.get_node_or_null("Root/Center/FinishPanel")
		if fp is CanvasItem:
			(fp as CanvasItem).visible = false

func _hide_results() -> void:
	_results_shown = false
	for n in _gameplay_nodes:
		(n as CanvasItem).visible = true
