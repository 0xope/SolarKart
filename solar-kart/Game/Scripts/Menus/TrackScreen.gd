extends Control

## Track select: postcard carousel + live pixel map + race setup.
## Track list lives in TRACKS; add a new track by adding an entry.

signal navigate(screen: String)
signal toast(text: String)
signal start_race(scene_path: String)

const PIX := "res://Game/UI/Pixel/"
const TRACKS := [
	{"name": "TROPICAL RING", "region": "SOLAR ISLANDS", "art": "tropical", "stars": 1, "length": "1.6 KM", "corners": 8, "locked": false,
	 "scene": "res://Game/Scenes/TropicalTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/KartRing/KartRing.json"},
	{"name": "SUNSET CANYON", "region": "RED DESERT", "art": "canyon", "stars": 2, "length": "2.0 KM", "corners": 9, "locked": false,
	 "scene": "res://Game/Scenes/CanyonTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/SunsetCanyon/SunsetCanyon.json"},
	{"name": "FROST PEAK", "region": "ICE VALLEY", "art": "frost", "stars": 3, "length": "2.7 KM", "corners": 17, "locked": false,
	 "scene": "res://Game/Scenes/FrostTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/FrostPeak/FrostPeak.json"},
	{"name": "DOWNTOWN DASH", "region": "SOLAR CITY", "art": "downtown", "stars": 4, "length": "2.3 KM", "corners": 14, "locked": false,
	 "scene": "res://Game/Scenes/DowntownTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/DowntownDash/DowntownDash.json"},
	{"name": "VOLCANO RUSH", "region": "EMBER PEAK", "art": "volcano", "stars": 5, "length": "2.9 KM", "corners": 20, "locked": false,
	 "scene": "res://Game/Scenes/VolcanoTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/VolcanoRush/VolcanoRush.json"},
]

var _index := 0
var _ai_row: HBoxContainer
var _ai_value: Label
var _mode_row: HBoxContainer
var _mode_value: Label
var _medal_row: HBoxContainer
var _modal: Control = null          # challenge list overlay (MenuFlow's pad reads this)
var _laps := 3
var _opponents := 3

func _ready() -> void:
	%BackButton.pressed.connect(func(): navigate.emit("mode"))
	%PrevButton.pressed.connect(func(): _select(_index - 1))
	%NextButton.pressed.connect(func(): _select(_index + 1))
	%LapsMinus.pressed.connect(func(): _set_laps(_laps - 1))
	%LapsPlus.pressed.connect(func(): _set_laps(_laps + 1))
	%OppMinus.pressed.connect(func(): _set_opponents(_opponents - 1))
	%OppPlus.pressed.connect(func(): _set_opponents(_opponents + 1))
	%StartButton.pressed.connect(_on_start)
	var thumbs := %Thumbs.get_children()
	for i in thumbs.size():
		(thumbs[i] as BaseButton).pressed.connect(_select.bind(i))
		# thumbnails follow TRACKS order (easiest -> hardest) and only show a lock when locked
		if i < TRACKS.size():
			(thumbs[i] as Button).icon = load(PIX + "thumb_%s.png" % TRACKS[i]["art"])
			# The selected thumb uses the GoldButton look, which tints icons almost
			# black (made for small icons on cyan). A picture must keep its colours.
			# keep all 5 thumbs inside the left panel (the 5th used to slide under START RACE)
			(thumbs[i] as Button).add_theme_constant_override("icon_max_width", 150)
			(thumbs[i] as Button).custom_minimum_size = Vector2(186, 118)
			for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color", "icon_disabled_color"]:
				(thumbs[i] as Button).add_theme_color_override(c, Color.WHITE)
			var lock := thumbs[i].get_node_or_null("Lock") as CanvasItem
			if lock != null:
				lock.visible = bool(TRACKS[i]["locked"])
	_set_laps(GameSession.laps)
	_set_opponents(GameSession.opponents)
	_build_ai_row()
	_build_mode_row()
	_build_medal_row()
	_select(0)

## Esc / B: close the challenge list first, then go back to the mode screen.
func on_back() -> void:
	if _modal != null:
		_close_modal()
	else:
		navigate.emit("mode")

func on_enter() -> void:
	_close_modal(true)
	FreeRaceData.ensure_loaded()
	BotDirector.ensure_loaded()
	if SafeSave.last_notice != "":                 # a save file was damaged: say what happened
		toast.emit(SafeSave.last_notice)
		SafeSave.last_notice = ""
	var free := GameSession.mode != "competitive"
	if _ai_row != null:
		_ai_row.visible = free            # ranked races use fixed AI
	if _mode_row != null:
		_mode_row.visible = free          # Free Race modes
	if _medal_row != null:
		_medal_row.visible = free
	_refresh_mode()
	%ModeValue.text = "COMPETITIVE" if GameSession.mode == "competitive" else "FREE RACE"
	%ModeValue.theme_type_variation = &"GoldLabel" if GameSession.mode == "competitive" else &"CyanLabel"
	_select(_index)

func _select(i: int) -> void:
	_index = wrapi(i, 0, TRACKS.size())
	var t: Dictionary = TRACKS[_index]
	%Postcard.texture = load(PIX + "track_%s.png" % t["art"])
	%TrackName.text = t["name"]
	%Region.text = t["region"]
	%LengthValue.text = t["length"]
	%CornersValue.text = str(t["corners"])
	var best := GameSession.best_for(t["scene"]) if t["scene"] != "" else 0.0
	%BestValue.text = "--:--.--" if best <= 0.0 else "%02d:%02d.%02d" % [int(best / 60.0), int(fmod(best, 60.0)), int(fmod(best, 1.0) * 100.0)]
	if GameSession.mode != "competitive":
		_show_free_records(str(t["scene"]))
	var stars := %Stars.get_children()
	for s in stars.size():
		(stars[s] as TextureRect).texture = load(PIX + ("ico_star.png" if s < int(t["stars"]) else "ico_star_off.png"))
	var locked := bool(t["locked"])
	%LockOverlay.visible = locked
	%Postcard.modulate = Color(0.45, 0.45, 0.55) if locked else Color.WHITE
	%StartButton.disabled = locked
	%StartButton.text = "LOCKED" if locked else "START RACE  >>"
	%Minimap.set_track(t["json"], locked)
	_refresh_ai()
	var thumbs := %Thumbs.get_children()
	for k in thumbs.size():
		var b := thumbs[k] as Button
		b.modulate = Color.WHITE if k == _index else Color(0.6, 0.65, 0.8)
		b.theme_type_variation = &"GoldButton" if k == _index else &""
	# Little bounce on the postcard when switching.
	%Postcard.pivot_offset = %Postcard.size * 0.5
	%Postcard.scale = Vector2(0.94, 0.94)
	create_tween().tween_property(%Postcard, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _set_laps(v: int) -> void:
	_laps = clampi(v, 1, 9)
	%LapsValue.text = str(_laps)
	_refresh_mode()

func _set_opponents(v: int) -> void:
	_opponents = clampi(v, 0, 3)
	%OppValue.text = str(_opponents)
	_refresh_mode()

# ------------------------------------------------------------------ AI rivals (Free Race)
## Extra setup row: AUTO (adaptive, learns from your results) or a fixed level.
func _build_ai_row() -> void:
	var opp_row := %OppValue.get_parent() as Control
	_ai_row = UIKit.hbox(14)
	_ai_row.name = "AIRow"
	var cap := UIKit.label("AI RIVALS", 30, &"BodyLabel")
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_row.add_child(cap)
	var prev := UIKit.button("<", &"", "", 34)
	prev.name = "AIPrev"
	prev.custom_minimum_size = Vector2(72, 72)
	prev.pressed.connect(_cycle_ai.bind(-1))
	_ai_row.add_child(prev)
	_ai_value = UIKit.label("", 24, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_ai_value.custom_minimum_size = Vector2(190, 72)
	_ai_row.add_child(_ai_value)
	var nxt := UIKit.button(">", &"GreenButton", "", 34)
	nxt.name = "AINext"
	nxt.custom_minimum_size = Vector2(72, 72)
	nxt.pressed.connect(_cycle_ai.bind(1))
	_ai_row.add_child(nxt)
	opp_row.get_parent().add_child(_ai_row)
	opp_row.get_parent().move_child(_ai_row, opp_row.get_index() + 1)
	%Minimap.custom_minimum_size.y = 270.0   # make room for the extra row
	_refresh_ai()

func _cycle_ai(dir: int) -> void:
	var i := BotDirector.MODES.find(BotDirector.mode)
	BotDirector.set_mode(BotDirector.MODES[wrapi(i + dir, 0, BotDirector.MODES.size())])
	_refresh_ai()
	if BotDirector.mode == "auto":
		toast.emit("AUTO: THE AI LEARNS FROM YOUR RESULTS")
	UIKit.punch(_ai_value)

func _refresh_ai() -> void:
	if _ai_value == null:
		return
	var t: Dictionary = TRACKS[_index]
	var r := BotDirector.effective(str(t["scene"]))
	var tier := BotDirector.tier(r)
	if BotDirector.mode == "auto":
		_ai_value.text = "AUTO\n%s" % tier["name"]
	else:
		_ai_value.text = BotDirector.mode.to_upper()
	_ai_value.add_theme_color_override("font_color", tier["color"])

# ------------------------------------------------------------------ Free Race modes + records
func _setup_row(caption: String, prev_cb: Callable, next_cb: Callable, value_w: float) -> Array:
	var row := UIKit.hbox(14)
	var cap := UIKit.label(caption, 30, &"BodyLabel")
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cap)
	var prev := UIKit.button("<", &"", "", 34)
	prev.custom_minimum_size = Vector2(72, 72)
	prev.pressed.connect(prev_cb)
	row.add_child(prev)
	var val := UIKit.label("", 22, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	val.custom_minimum_size = Vector2(value_w, 72)
	row.add_child(val)
	var nxt := UIKit.button(">", &"GreenButton", "", 34)
	nxt.custom_minimum_size = Vector2(72, 72)
	nxt.pressed.connect(next_cb)
	row.add_child(nxt)
	return [row, val]

func _build_mode_row() -> void:
	var made := _setup_row("MODE", _cycle_mode.bind(-1), _cycle_mode.bind(1), 230.0)
	_mode_row = made[0]
	_mode_row.name = "ModeRow"
	_mode_value = made[1]
	var vb := %LapsValue.get_parent().get_parent() as Control
	vb.add_child(_mode_row)
	vb.move_child(_mode_row, (%LapsValue.get_parent() as Control).get_index())   # first setup row
	%Minimap.custom_minimum_size.y = 210.0
	_refresh_mode()

func _cycle_mode(dir: int) -> void:
	var i := FreeRaceData.MODES.find(FreeRaceData.mode)
	FreeRaceData.set_mode(FreeRaceData.MODES[wrapi(i + dir, 0, FreeRaceData.MODES.size())])
	_refresh_mode()
	toast.emit(str(FreeRaceData.MODE_INFO[FreeRaceData.mode]["tip"]))
	UIKit.punch(_mode_value)

## Rows that don't apply to the chosen mode are dimmed and locked.
func _refresh_mode() -> void:
	if _mode_value == null:
		return
	FreeRaceData.ensure_loaded()
	var free := GameSession.mode != "competitive"
	var m := FreeRaceData.mode if free else "race"
	_mode_value.text = FreeRaceData.mode_name(m)
	_mode_value.add_theme_color_override("font_color", UIKit.GOLD if m != "race" else UIKit.CYAN)
	var no_bots := m == "time_trial" or m == "coin_rush"
	_lock_row(%OppValue.get_parent(), no_bots)
	_lock_row(_ai_row, no_bots)
	_lock_row(%LapsValue.get_parent(), m == "coin_rush" or m == "elimination")
	if m == "coin_rush":
		%LapsValue.text = "2:00"
	elif m == "elimination":
		%LapsValue.text = "AUTO"
	else:
		%LapsValue.text = str(_laps)
	if no_bots:
		%OppValue.text = "0"
	else:
		%OppValue.text = str(maxi(_opponents, 2) if m == "elimination" else _opponents)

func _lock_row(row: Node, locked: bool) -> void:
	if row == null:
		return
	(row as CanvasItem).modulate = Color(1, 1, 1, 0.35) if locked else Color.WHITE
	for c in row.get_children():
		if c is BaseButton:
			(c as BaseButton).disabled = locked

## Under the track postcard: medal target times + challenge progress.
func _build_medal_row() -> void:
	_medal_row = UIKit.hbox(16, BoxContainer.ALIGNMENT_CENTER)
	_medal_row.name = "MedalRow"
	var stats := %BestValue.get_parent().get_parent() as Control
	stats.get_parent().add_child(_medal_row)
	var frame := %Postcard.get_parent() as Control
	frame.custom_minimum_size.y = 392.0     # make room for the row

func _show_free_records(track: String) -> void:
	if _medal_row == null:
		return
	FreeRaceData.ensure_loaded()
	UIKit.clear(_medal_row)
	var best := float(FreeRaceData.best_lap.get(track, 0.0))
	var have := FreeRaceData.medal_for_lap(track, best)
	%BestValue.text = FreeRaceData.fmt(best)
	if have >= 0:
		%BestValue.add_theme_color_override("font_color", FreeRaceData.MEDALS[have][2])
	else:
		%BestValue.remove_theme_color_override("font_color")
	(%BestValue.get_parent().get_child(0) as Label).text = "BEST LAP"
	for i in FreeRaceData.MEDALS.size():
		var md: Array = FreeRaceData.MEDALS[i]
		var got := have >= 0 and have <= i
		var l := UIKit.colored("%s %s" % [md[0], FreeRaceData.fmt(FreeRaceData.medal_time(track, i))], 18,
			md[2] if got else Color(md[2].r, md[2].g, md[2].b, 0.45))
		_medal_row.add_child(l)
	var ch := UIKit.button("CHALLENGES %d/%d  >" % [FreeRaceData.done_count(track), FreeRaceData.CHALLENGES.size()], &"TabButton", "", 18)
	ch.custom_minimum_size = Vector2(0, 40)
	ch.pressed.connect(_open_challenges.bind(track))
	_medal_row.add_child(ch)

# ------------------------------------------------------------------ challenge list
func _open_challenges(track: String) -> void:
	_close_modal(true)
	FreeRaceData.ensure_loaded()
	var tname := ""
	for t in TRACKS:
		if t["scene"] == track:
			tname = str(t["name"])
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.06, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var box := UIKit.panel(&"CardGold")
	box.custom_minimum_size = Vector2(900, 0)
	var col := UIKit.vbox(12)
	col.add_child(UIKit.label("CHALLENGES  %d/%d" % [FreeRaceData.done_count(track), FreeRaceData.CHALLENGES.size()], 46, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.colored(tname, 24, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	for c in FreeRaceData.CHALLENGES:
		var done := FreeRaceData.is_done(track, str(c["id"]))
		var row := UIKit.panel(&"Row")
		var hb := UIKit.hbox(14)
		hb.add_child(UIKit.icon("ico_star" if done else "ico_star_off", 40))
		var text := UIKit.vbox(-2, BoxContainer.ALIGNMENT_CENTER)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_child(UIKit.colored(str(c["name"]), 26, UIKit.GOLD if done else UIKit.WHITE))
		text.add_child(UIKit.colored(str(c["desc"]), 18, UIKit.DIM))
		hb.add_child(text)
		hb.add_child(UIKit.colored("DONE" if done else "TO DO", 24, UIKit.GREEN if done else UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT))
		row.add_child(hb)
		col.add_child(row)
	var close := UIKit.button("CLOSE", &"TabButton", "", 32)
	close.custom_minimum_size = Vector2(280, 84)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(_close_modal)
	col.add_child(close)
	box.add_child(col)
	center.add_child(box)
	add_child(overlay)
	_modal = overlay
	overlay.modulate.a = 0.0
	box.pivot_offset = Vector2(450, 300)
	box.scale = Vector2(0.88, 0.88)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(overlay, "modulate:a", 1.0, 0.16)
	tw.tween_property(box, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_dim_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		_close_modal()

func _close_modal(instant := false) -> void:
	if _modal == null:
		return
	var m := _modal
	_modal = null
	if instant:
		m.queue_free()
		return
	var tw := create_tween()
	tw.tween_property(m, "modulate:a", 0.0, 0.14)
	tw.tween_callback(m.queue_free)

func _on_start() -> void:
	var t: Dictionary = TRACKS[_index]
	if bool(t["locked"]):
		toast.emit("THIS TRACK IS COMING SOON")
		return
	GameSession.configured = true
	GameSession.track_scene = t["scene"]
	GameSession.laps = _laps
	GameSession.opponents = _opponents
	if GameSession.mode != "competitive" and FreeRaceData.mode == "elimination":
		GameSession.opponents = maxi(_opponents, 2)
	start_race.emit(t["scene"])
