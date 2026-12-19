extends Control

## Track select: postcard carousel + live pixel map + race setup.
## Track list lives in TRACKS; add a new track by adding an entry.
## "corners" = real bends of each road (a hairpin counts as one), counted from the
## race's own road data (Game/Data/Tracks/*.json) on 19 Dec 2026.
## Everything you see is in TrackScreen.tscn (look: Game/UI/Arcade/ArcadeMenu.tres).

signal navigate(screen: String)
signal toast(text: String)
signal start_race(scene_path: String)

const PIX := "res://Game/UI/Pixel/"
const ICONS := "res://Game/UI/Arcade/icons/"
const TRACKS := [
	{"name": "TROPICAL RING", "region": "SOLAR ISLANDS", "art": "tropical", "stars": 1, "length": "1.6 KM", "corners": 6, "locked": false,
	 "scene": "res://Game/Scenes/TropicalTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/KartRing/KartRing.json"},
	{"name": "SUNSET CANYON", "region": "RED DESERT", "art": "canyon", "stars": 2, "length": "2.0 KM", "corners": 10, "locked": false,
	 "scene": "res://Game/Scenes/CanyonTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/SunsetCanyon/SunsetCanyon.json"},
	{"name": "FROST PEAK", "region": "ICE VALLEY", "art": "frost", "stars": 3, "length": "2.7 KM", "corners": 9, "locked": false,
	 "scene": "res://Game/Scenes/FrostTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/FrostPeak/FrostPeak.json"},
	{"name": "DOWNTOWN DASH", "region": "SOLAR CITY", "art": "downtown", "stars": 4, "length": "2.3 KM", "corners": 13, "locked": false,
	 "scene": "res://Game/Scenes/DowntownTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/DowntownDash/DowntownDash.json"},
	{"name": "VOLCANO RUSH", "region": "EMBER PEAK", "art": "volcano", "stars": 5, "length": "2.9 KM", "corners": 17, "locked": false,
	 "scene": "res://Game/Scenes/VolcanoTrack.tscn", "json": "res://Game/Assets/enviroment/Tracks/VolcanoRush/VolcanoRush.json"},
]

var _index := 0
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
			(thumbs[i].get_node("Picture") as TextureRect).texture = load(PIX + "thumb_%s.png" % TRACKS[i]["art"])
			var lock := thumbs[i].get_node_or_null("Lock") as CanvasItem
			if lock != null:
				lock.visible = bool(TRACKS[i]["locked"])
	%ModePrev.pressed.connect(_cycle_mode.bind(-1))
	%ModeNext.pressed.connect(_cycle_mode.bind(1))
	%AIPrev.pressed.connect(_cycle_ai.bind(-1))
	%AINext.pressed.connect(_cycle_ai.bind(1))
	%ChallengesButton.pressed.connect(func(): _open_challenges(str(TRACKS[_index]["scene"])))
	_set_laps(GameSession.laps)
	_set_opponents(GameSession.opponents)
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
	for n in [%AIRow, %AILine, %ModeRow, %ModeLine, %MedalRow]:   # ranked races: fixed AI, no modes
		(n as CanvasItem).visible = free
	_refresh_mode()
	%ModeValue.text = "MODE: OBJECTIVE" if free else "MODE: COMPETITIVE"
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
	%BestCaption.text = "BEST TIME"
	%BestValue.remove_theme_color_override("font_color")
	if GameSession.mode != "competitive":
		_show_free_records(str(t["scene"]))
	var stars := %Stars.get_children()
	for s in stars.size():
		(stars[s] as TextureRect).texture = load(ICONS + ("star_on.png" if s < int(t["stars"]) else "star_off.png"))
	var locked := bool(t["locked"])
	%LockOverlay.visible = locked
	%Postcard.modulate = Color(0.45, 0.45, 0.55) if locked else Color.WHITE
	%StartButton.disabled = locked
	%StartButton.text = "LOCKED" if locked else "START RACE"
	# the map draws the race's own road (same data the online server uses),
	# falling back to the track's design file
	var road := "res://Game/Data/Tracks/%s.json" % str(t["scene"]).get_file().get_basename()
	%Minimap.set_track(road if FileAccess.file_exists(road) else str(t["json"]), locked)
	_refresh_ai()
	var thumbs := %Thumbs.get_children()
	for k in thumbs.size():
		var b := thumbs[k] as Button
		b.modulate = Color.WHITE if k == _index else Color(0.8, 0.83, 0.92)
		b.theme_type_variation = &"ArcThumbOn" if k == _index else &"ArcThumb"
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
## AUTO (adaptive, learns from your results) or a fixed level.
func _cycle_ai(dir: int) -> void:
	var i := BotDirector.MODES.find(BotDirector.mode)
	BotDirector.set_mode(BotDirector.MODES[wrapi(i + dir, 0, BotDirector.MODES.size())])
	_refresh_ai()
	if BotDirector.mode == "auto":
		toast.emit("AI RIVALS: AUTO  -  THEY LEARN FROM YOUR RESULTS")
	else:
		toast.emit("AI RIVALS: %s  -  FIXED LEVEL" % BotDirector.mode.to_upper())
	UIKit.punch(%AIValue)

func _refresh_ai() -> void:
	var t: Dictionary = TRACKS[_index]
	var r := BotDirector.effective(str(t["scene"]))
	var tier := BotDirector.tier(r)
	if BotDirector.mode == "auto":
		%AIValue.text = "AUTO %s" % tier["name"]      # always one line
	else:
		%AIValue.text = BotDirector.mode.to_upper()
	%AIValue.add_theme_color_override("font_color", tier["color"])

# ------------------------------------------------------------------ Free Race modes + records
func _cycle_mode(dir: int) -> void:
	var i := FreeRaceData.MODES.find(FreeRaceData.mode)
	FreeRaceData.set_mode(FreeRaceData.MODES[wrapi(i + dir, 0, FreeRaceData.MODES.size())])
	_refresh_mode()
	toast.emit(str(FreeRaceData.MODE_INFO[FreeRaceData.mode]["tip"]))
	UIKit.punch(%GameModeValue)

## Rows that don't apply to the chosen mode are dimmed and locked.
func _refresh_mode() -> void:
	FreeRaceData.ensure_loaded()
	var free := GameSession.mode != "competitive"
	var m := FreeRaceData.mode if free else "race"
	%GameModeValue.text = FreeRaceData.mode_name(m)
	%GameModeValue.add_theme_color_override("font_color", Color("ffd21a"))
	var no_bots := m == "time_trial" or m == "coin_rush"
	_lock_row(%OppValue.get_parent(), no_bots)
	_lock_row(%AIRow, no_bots)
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
	(row as CanvasItem).modulate = Color(1, 1, 1, 0.35) if locked else Color.WHITE
	for c in row.get_children():
		if c is BaseButton:
			(c as BaseButton).disabled = locked

## Under the track name: best lap, medal target times (bright = earned) + challenge progress.
func _show_free_records(track: String) -> void:
	FreeRaceData.ensure_loaded()
	var best := float(FreeRaceData.best_lap.get(track, 0.0))
	var have := FreeRaceData.medal_for_lap(track, best)
	%BestCaption.text = "BEST LAP"
	%BestValue.text = FreeRaceData.fmt(best)
	if have >= 0:
		%BestValue.add_theme_color_override("font_color", FreeRaceData.MEDALS[have][2])
	for i in FreeRaceData.MEDALS.size():
		var medal := %MedalRow.get_node(str(FreeRaceData.MEDALS[i][0]).capitalize()) as Control
		(medal.get_node("Text/Time") as Label).text = FreeRaceData.fmt(FreeRaceData.medal_time(track, i))
		medal.modulate = Color.WHITE if have >= 0 and have <= i else Color(1, 1, 1, 0.72)
	%ChallengesButton.text = "CHALLENGES %d/%d" % [FreeRaceData.done_count(track), FreeRaceData.CHALLENGES.size()]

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
	var box := UIKit.panel(&"ArcDialog")
	box.custom_minimum_size = Vector2(900, 0)
	var col := UIKit.vbox(12)
	col.add_child(UIKit.label("CHALLENGES  %d/%d" % [FreeRaceData.done_count(track), FreeRaceData.CHALLENGES.size()], 50, &"ArcDialogTitle", HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.label(tname, 30, &"ArcRegion", HORIZONTAL_ALIGNMENT_CENTER))
	for c in FreeRaceData.CHALLENGES:
		var done := FreeRaceData.is_done(track, str(c["id"]))
		var row := UIKit.panel(&"ArcSlotOn" if done else &"ArcSlot")
		row.custom_minimum_size.y = 72.0
		var hb := UIKit.hbox(14)
		hb.add_child(UIKit.icon("ico_star" if done else "ico_star_off", 40))
		var text := UIKit.vbox(-2, BoxContainer.ALIGNMENT_CENTER)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_child(UIKit.label(str(c["name"]), 30, &"ArcTaglineText" if done else &"ArcInfo"))
		text.add_child(UIKit.label(str(c["desc"]), 20, &"ArcSub"))
		hb.add_child(text)
		hb.add_child(UIKit.label("DONE" if done else "TO DO", 28, &"ArcRegion" if done else &"ArcCaption", HORIZONTAL_ALIGNMENT_RIGHT))
		row.add_child(hb)
		col.add_child(row)
	var close := UIKit.button("CLOSE", &"ArcCancel", "", 34)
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
