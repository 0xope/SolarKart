class_name RaceFinishScreen
extends CanvasLayer

## Finish cinematic + race results. The results screen itself is an editable scene:
## Game/Scenes/UI/RaceResults.tscn (standings on the left, "your result" card on the
## right, status bar + buttons at the bottom). Move or restyle its nodes freely; this
## script only fills in the %Unique nodes. Rendered through its OWN clean pixel pass (a low-res
## SubViewport scaled up with nearest filtering): pixel-art look, but the text
## stays sharp because it skips the world filter's dithering/outline noise.
## pixel_scale: 1 = perfectly crisp, 2 = pixel-art (default), 3 = chunky.
##
## Sequence on crossing the line:
##   white flash + slow-motion + camera shake -> checkered wipe ->
##   "FINISH!" slam + place -> orbit camera around your kart ->
##   results panels fly in (rows stagger, podium trophy pops, confetti).

# Same arcade look as the menus (Game/UI/Arcade).
const ArcadeShape := preload("res://Game/UI/Arcade/ArcadeShape.gd")
const ARC_THEME := preload("res://Game/UI/Arcade/ArcadeMenu.tres")
const TEX_CHECKER := preload("res://Game/UI/Arcade/icons/checker.png")
const RESULTS_SCENE := preload("res://Game/Scenes/UI/RaceResults.tscn")
const ICONS := "res://Game/UI/Arcade/icons/"
const TEX_CROWNS := [preload("res://Game/UI/Arcade/icons/crown_gold.png"), preload("res://Game/UI/Arcade/icons/crown_silver.png"), preload("res://Game/UI/Arcade/icons/crown_bronze.png")]
const NAVY := Color(0.035, 0.1, 0.25, 0.97)
const NAVY_ROW := Color(0.04, 0.13, 0.28, 0.96)
const CYAN := NeonUI.CYAN
const CYAN_GLOW := Color(0.13, 0.9, 1.0, 0.3)
const GOLD := NeonUI.GOLD
const GOLD_DARK := Color(1.0, 0.79, 0.24, 0.14)
const SILVER := Color(0.82, 0.86, 0.95)
const BRONZE := Color(0.88, 0.5, 0.22)
const INK := NeonUI.INK
const BOT_COLORS := NeonUI.RIVALS

# ------------------------------------------------------------ drawn widgets

## Cut-corner box with a neon edge, the shape every menu panel uses.
static func arcade_box(bg: Color, border: Color, glow: Color, cut: Vector2, edge := 4.0) -> StyleBox:
	var s: StyleBox = ArcadeShape.new()
	s.set("fill_top", bg.lightened(0.04))
	s.set("fill_bottom", bg.darkened(0.4))
	s.set("edge_top", border.lightened(0.35))
	s.set("edge_bottom", border)
	s.set("edge_width", edge)
	s.set("glow_color", glow)
	s.set("glow_size", 14.0 if glow.a > 0.0 else 0.0)
	for c in ["top_left", "top_right", "bottom_right", "bottom_left"]:
		s.set(c, cut)
	return s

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
var _ui: Control                    # RaceResults.tscn
var _title: Control
var _sub: Control
var _sub_label: Label
var _table: Control
var _rows: Array = []
var _card: Control
var _trophy: TextureRect
var _status: Control
var _status_label: Label
var _info1: Label
var _info2: Label
var _stats: Array = []              # [{panel, icon, caption, value}]
var _extra_stat := ""               # online: "+12 PTS" once the server is done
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
	_font = ARC_THEME.get_font(&"font", &"ArcHead")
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

## Cut-corner panel with a glowing border. skew > 0 = pointed button / pill shape.
func _panel_style(bg: Color, border: Color, glow: Color, skew: float = 0.0, border_w: int = 5) -> StyleBox:
	var s := arcade_box(bg, border, glow, Vector2(30, 34) if border_w >= 5 else Vector2(18, 26), clampf(border_w - 1.0, 2.0, 4.0))
	if skew > 0.0:
		s.set("top_right", Vector2(9, 12))
		s.set("bottom_left", Vector2(9, 12))
	s.content_margin_left = 24
	s.content_margin_right = 24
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
	_ui = RESULTS_SCENE.instantiate()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results.add_child(_ui)
	_title = _ui.get_node("%TitleBanner")
	_sub = _ui.get_node("%Headline")
	_sub_label = _ui.get_node("%HeadlineText")
	_table = _ui.get_node("%Standings")
	_card = _ui.get_node("%YouCard")
	_trophy = _ui.get_node("%Trophy")
	_status = _ui.get_node("%StatusBar")
	_status_label = _ui.get_node("%StatusText")
	_info1 = _ui.get_node("%InfoLine1")
	_info2 = _ui.get_node("%InfoLine2")
	for row in _ui.get_node("%Rows").get_children():
		var h := row.get_node("H")
		_rows.append({"panel": row, "pos": h.get_node("Pos"), "crown": h.get_node("Crown"), "avatar": h.get_node("Avatar"),
			"name": h.get_node("Name"), "time": h.get_node("Time"), "gap": h.get_node("Gap")})
	for st in _ui.get_node("%Stats").get_children():
		_stats.append({"panel": st, "icon": st.get_node("H/Icon"), "caption": st.get_node("H/Text/Caption"), "value": st.get_node("H/Text/Value")})
	var again: Button = _ui.get_node("%AgainButton")
	again.text = "NEXT MATCH" if GameSession.online else "RACE AGAIN"
	again.pressed.connect(_on_again)
	(_ui.get_node("%MenuButton") as Button).pressed.connect(_on_menu)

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
	_ui.add_child(_confetti)          # falls behind the panels and buttons, over the dimmed world
	_ui.move_child(_confetti, 1)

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
	_set_text(_sub_label, "YOU FINISHED %s!" % _ordinal(place) if place == 1 else "YOU FINISHED %s  -  RACE AGAIN!" % _ordinal(place), GOLD if place == 1 else Color.WHITE)
	_fill_hero(place, standings)
	_extra_stat = ""
	var best := float(_hud.get("_best_lap")) if _hud != null else INF
	var top := float(_hud.get("_top_kmh")) if _hud != null else 0.0
	var tiles: Array = [["stopwatch", "BEST LAP", "--:--.--" if best == INF else _fmt(best), Color.WHITE],
		["gauge", "TOP SPEED", "%d KM/H" % int(top), Color.WHITE]]
	if PlayerData.last_xp > 0:
		tiles.append(["star_on", "XP", "+%d" % PlayerData.last_xp, GOLD])
	if PlayerData.last_coins > 0:
		tiles.append(["coin", "SGA TO CLAIM", "+%d" % PlayerData.last_coins, GOLD])
	_set_stats(tiles)
	if GameSession.mode != "competitive":
		_apply_free_summary(place)
	_update_ai_label()
	await get_tree().process_frame
	_fly_in(_title, Vector2(0, -260), 0.0)
	_fly_in(_sub, Vector2(0, -360), 0.08)
	_fly_in(_table, Vector2(-1400, 0), 0.12)
	_fly_in(_card, Vector2(1400, 0), 0.18)
	_fly_in(_status, Vector2(0, 320), 0.3)
	for b in [_ui.get_node("%MenuButton"), _ui.get_node("%AgainButton")]:
		_fly_in(b, Vector2(0, 320), 0.34)
	for i in _rows.size():
		var row: Control = _rows[i]["panel"]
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

## Colour + text for a label of the results scene (theme colour override, so the node stays editable).
func _set_text(l: Label, text: String, col = null) -> void:
	l.text = text
	if col is Color:
		l.add_theme_color_override("font_color", col)
	else:
		l.remove_theme_color_override("font_color")

## Right card: big place, trophy / medal, your time.
func _fill_hero(place: int, standings: Array) -> void:
	var pcol := GOLD if place == 1 else (SILVER if place == 2 else (BRONZE if place == 3 else CYAN))
	_set_text(_ui.get_node("%Place"), _ordinal(place), pcol)
	var n := maxi(standings.size(), int(_rm.get("total_racers")) if _rm.get("total_racers") != null else 0)
	_set_text(_ui.get_node("%OfRacers"), "OF %d RACERS" % n if n > 1 else "SOLO RUN")
	var icon := "trophy_big" if place == 1 else ("medal_silver" if place == 2 else ("medal_bronze" if place == 3 else "flag"))
	_trophy.texture = load(ICONS + icon + ".png")
	var my_t := 0.0
	var done := false
	for e in standings:
		if e["is_player"]:
			my_t = float(e.get("time", 0.0))
			done = bool(e.get("finished", false))
	_set_text(_ui.get_node("%MyTime"), "--:--.--" if my_t <= 0.0 else (_fmt(my_t) if done else "~" + _fmt(my_t)))

## Up to 4 stat tiles: [icon, caption, value, colour]. Unused tiles are hidden.
func _set_stats(tiles: Array) -> void:
	if _extra_stat != "":
		tiles = tiles.slice(0, 3) + [["trophy", "LEADERBOARD", _extra_stat, GOLD]]
	for i in _stats.size():
		var s: Dictionary = _stats[i]
		(s["panel"] as Control).visible = i < tiles.size()
		if i >= tiles.size():
			continue
		var tl: Array = tiles[i]
		(s["icon"] as TextureRect).texture = load(ICONS + String(tl[0]) + ".png")
		_set_text(s["caption"], String(tl[1]))
		_set_text(s["value"], String(tl[2]), tl[3])
	_last_tiles = tiles

var _last_tiles: Array = []

## Free Race results: mode headline + tiles with medal, records and challenges
## (Free Race gives no XP; it does pay coins).
func _apply_free_summary(place: int) -> void:
	var fr: Dictionary = FreeRaceData.last_result
	if fr.is_empty():
		return
	var m := str(fr.get("mode", "race"))
	var medal := int(fr.get("medal", -1))
	var medal_txt := "" if medal < 0 else str(FreeRaceData.MEDALS[medal][0])
	var head := _sub_label.text
	match m:
		"coin_rush":
			head = "COIN RUSH  -  %d PICKUPS!" % int(fr["coins"])
		"time_trial":
			head = "TIME TRIAL  -  BEST LAP %s" % FreeRaceData.fmt(float(fr["best_lap"]))
		"elimination":
			if bool(fr.get("eliminated", false)):
				head = "ELIMINATED  -  %s PLACE" % _ordinal(place)
			elif place == 1:
				head = "LAST ONE STANDING!"
	if medal >= 0:
		_set_text(_sub_label, head + "   %s MEDAL" % medal_txt, FreeRaceData.MEDALS[medal][2])
	else:
		_set_text(_sub_label, head, _sub_label.get_theme_color("font_color"))
	var record := bool(fr.get("new_record", false)) or bool(fr.get("new_best_lap", false))
	var tiles: Array = []
	if m == "coin_rush":
		tiles.append(["coin", "PICKUPS", str(int(fr["coins"])), GOLD])
		tiles.append(["trophy", "BEST", str(int(FreeRaceData.rush_best.get(str(fr.get("track", "")), fr["coins"]))), Color.WHITE])
	else:
		tiles.append(["stopwatch", "NEW RECORD!" if record else "BEST LAP", FreeRaceData.fmt(float(fr["best_lap"])), GOLD if record else Color.WHITE])
		tiles.append(_last_tiles[1] if _last_tiles.size() > 1 else ["gauge", "TOP SPEED", "-", Color.WHITE])
	if medal >= 0:
		tiles.append(["medal_" + ["bronze", "silver", "gold", "dev"][clampi(medal, 0, 3)], "MEDAL", medal_txt, FreeRaceData.MEDALS[medal][2]])
	tiles.append(["target_gold", "CHALLENGES", "%d/%d" % [int(fr.get("challenges_done", 0)), FreeRaceData.CHALLENGES.size()], Color.WHITE])
	_set_stats(tiles)
	# Sounds: medal jingle first, then the "new record" sting.
	var delay := 0.9
	if medal >= 0:
		get_tree().create_timer(delay, true, false, true).timeout.connect(_play_result_sound.bind("play_medal", medal))
		delay += 1.1
	if record:
		get_tree().create_timer(delay, true, false, true).timeout.connect(_play_result_sound.bind("play_record", -1))

func _play_result_sound(method: String, arg: int) -> void:
	var audio := get_tree().root.find_child("ArcadeAudio", true, false)
	if audio == null or not audio.has_method(method):
		return
	if arg >= 0:
		audio.call(method, arg)
	else:
		audio.call(method)

## Info lines on the card (AI level, challenge done) + the status bar (ranked / unranked).
func _update_ai_label() -> void:
	if GameSession.mode == "competitive":
		var online := GameSession.online and _rm != null
		_set_text(_status_label, _rm.online_status_text() if online else "RANKED RACE", GOLD)
		_set_text(_info1, "ONLINE MATCH" if online else "RANKED RACE", CYAN)
		_set_text(_info2, "RESULT CHECKED BY THE RACE SERVER" if online else "")
		return
	_set_text(_status_label, "FREE RACE  •  UNRANKED")
	var ch: Dictionary = BotDirector.last_change
	var fresh: Array = FreeRaceData.last_result.get("new_challenges", [])
	var done_txt := ""
	if not fresh.is_empty():
		done_txt = ("CHALLENGE DONE: %s" % fresh[0]) if fresh.size() == 1 else ("%d CHALLENGES DONE!" % fresh.size())
	if ch.is_empty():
		_set_text(_info1, done_txt if done_txt != "" else "PRACTICE RACE", GOLD if done_txt != "" else Color.WHITE)
		_set_text(_info2, "")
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
	_set_text(_info1, line1, ch.get("color", Color.WHITE))
	_set_text(_info2, done_txt, GOLD)
	if tier_now != str(ch["tier_before"]):
		var tw := _tween()
		tw.tween_interval(1.0)
		tw.tween_callback(func(): _info1.pivot_offset = _info1.size * 0.5)
		tw.tween_property(_info1, "scale", Vector2(1.18, 1.18), 0.12)
		tw.tween_property(_info1, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fly_in(c: Control, from_offset: Vector2, delay: float) -> void:
	var target := c.position
	c.position = target + from_offset
	var tw := _tween()
	tw.tween_interval(delay)
	tw.tween_property(c, "position", target, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Rows share the table's height: few racers = taller rows, 6 rows = compact.
func _size_rows(count: int) -> void:
	var box := _ui.get_node("%Rows") as VBoxContainer
	var room := box.size.y
	if room <= 0.0:
		return
	var sep := float(box.get_theme_constant("separation"))
	var h := clampf((room - sep * float(count - 1)) / float(maxi(count, 1)), 60.0, 116.0)
	for r in _rows:
		(r["panel"] as Control).custom_minimum_size.y = h

func _fill(standings: Array) -> void:
	var winner_time := float(standings[0].get("time", 0.0)) if standings.size() > 0 else 0.0
	var tt_laps := _time_trial_laps(_rows.size() - standings.size())
	_size_rows(mini(_rows.size(), standings.size() + tt_laps.size()))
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
		_set_text(r["pos"], str(place), GOLD if place == 1 else (SILVER if place == 2 else (BRONZE if place == 3 else Color.WHITE)))
		var crown: TextureRect = r["crown"]
		crown.modulate.a = 1.0 if place <= 3 and not out else 0.0      # keeps the columns lined up
		crown.texture = TEX_CROWNS[clampi(place - 1, 0, 2)]
		var av: Control = r["avatar"]
		av.set("color", col)
		av.set("letter", String(e["name"]).substr(0, 1))
		_set_text(r["name"], String(e["name"]) + ("  (YOU)" if is_player and String(e["name"]) != "YOU" else ""), CYAN if is_player else NeonUI.TEXT)
		var tl: Label = r["time"]
		_set_text(tl, "--:--.--" if t <= 0.0 else (_fmt(t) if finished else "~" + _fmt(t)), Color.WHITE if finished else Color(0.55, 0.62, 0.78))
		var gl: Label = r["gap"]
		_set_text(gl, ("WINNER" if finished else "") if i == 0 else ("+%.2fs" % (t - winner_time) if t >= winner_time and winner_time > 0.0 else ""), GOLD if i == 0 else SILVER)
		if bool(e.get("dnf", false)):     # online: did not finish / left the match
			_set_text(tl, "LEFT" if bool(e.get("left", false)) else "DNF", Color(1.0, 0.6, 0.55))
			gl.text = ""
		if bool(e.get("review", false)):
			_set_text(gl, "REVIEW", Color(1.0, 0.75, 0.3))
		if out:
			_set_text(tl, "OUT", Color(1.0, 0.4, 0.38))
			_set_text(gl, "LAP %d" % maxi(1, int(e.get("elim_lap", 1))), Color(1.0, 0.6, 0.55))
		# 1st = gold row, you = bright cyan row, others = dark rows (theme styles: ArcSlotMe / ArcSlotOn / ArcSlot).
		panel.remove_theme_stylebox_override("panel")
		panel.theme_type_variation = &"ArcSlotMe" if place == 1 else (&"ArcSlotOn" if is_player else &"ArcSlot")
		if out:
			panel.add_theme_stylebox_override("panel", _panel_style(Color(0.22, 0.05, 0.08, 0.95), Color(0.85, 0.25, 0.25), Color(0.8, 0.1, 0.1, 0.35), 0.0, 3))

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
	var panel: PanelContainer = r["panel"]
	panel.visible = true
	(r["crown"] as Control).modulate.a = 0.0
	(r["avatar"] as Control).modulate.a = 0.0
	_set_text(r["pos"], "L%d" % int(e["n"]), GOLD if is_best else SILVER)
	_set_text(r["name"], "LAP %d%s" % [int(e["n"]), "   BEST" if is_best else ""], GOLD if is_best else Color.WHITE)
	_set_text(r["time"], _fmt(float(e["t"])), Color.WHITE)
	_set_text(r["gap"], "" if is_best else "+%.2fs" % float(e["gap"]), SILVER)
	panel.remove_theme_stylebox_override("panel")
	panel.theme_type_variation = &"ArcSlotMe" if is_best else &"ArcSlot"

func _process(delta: float) -> void:
	if not _active:
		return
	var real_delta := delta / maxf(Engine.time_scale, 0.05)
	_update_orbit(real_delta)
	if _results.visible:
		_refresh -= real_delta
		if _refresh <= 0.0 and _rm != null:
			_refresh = 0.25
			_fill(_rm.get_standings())   # bot times fill in live as they finish
			if GameSession.online:
				_online_refresh()

# ------------------------------------------------------------ buttons / reset

## Online: status line (verifying -> official), my official place and leaderboard points.
func _online_refresh() -> void:
	_update_ai_label()
	if String(_rm.get("server_state")) == "official":
		var place := int(_rm.get("player_place"))
		_set_text(_sub_label, "YOU FINISHED %s!" % _ordinal(place), GOLD if place == 1 else Color.WHITE)
		_fill_hero(place, _rm.get_standings())
		if _extra_stat == "":
			# Leaderboard points (decided by the race server). Not ranked: the status bar says why.
			_extra_stat = ("+%d PTS" % PlayerData.last_rank_pts) if PlayerData.last_rank_pts >= 0 and PlayerData.rank_problem == "" else "NOT RANKED"
			_set_stats(_last_tiles)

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
