class_name LoadingScreen
extends Control

## Race loading screen. Loads the track in the background, shows the track
## card / minimap / loadout / tips, then swaps scenes underneath itself and
## fades out over the countdown - no black pops.
##
## Start it with:  LoadingScreen.start(get_tree(), "res://Game/Scenes/TropicalTrack.tscn")
##
## Online matches: the screen stays up after our track is built and shows the
## racers panel (who has loaded, who is still loading / reconnecting). It fades out
## when the server says GO, so every player drops onto the grid at the same moment
## and sees the same 3-2-1.

const SCENE := "res://Game/Scenes/Menus/LoadingScreen.tscn"
const MENU_SCENE := "res://Game/Scenes/Menus/MenuFlow.tscn"
const MIN_TIME := 2.8          # seconds, so the card and a tip can be read
const TIP_TIME := 3.2

## Per-track mood: accent colour + one-line pitch + a track-specific tip.
const THEMES := {
	"tropical": {"accent": Color(0.35, 1.0, 0.55), "pitch": "Palm-lined island loop with wide, fast corners. The perfect place to learn to drift.",
		"tip": ["ico_drift", "ISLAND LINE", "Wide sweepers reward long drifts - hold it through the bend for purple sparks."]},
	"canyon": {"accent": Color(1.0, 0.55, 0.2), "pitch": "Fast mesa speedway with long straights and one nasty hairpin. Sand drifts eat your speed.",
		"tip": ["ico_cone", "DODGE THE DRIFTS", "Sand patches cover half the road - aim for the clean lane beside them."]},
	"downtown": {"accent": Color(1.0, 0.8, 0.2), "pitch": "Street race through Solar City. Ninety-degree corners, a tight chicane and boost pads on the boulevards.",
		"tip": ["ico_bolt", "HIT THE PADS", "Yellow chevrons on the straights give a free speed burst - then brake early for the 90-degree corners."]},
	"volcano": {"accent": Color(1.0, 0.35, 0.1), "pitch": "The final test: five hairpins in a row, the narrowest road and lava pools that drag you to a crawl.",
		"tip": ["ico_flag", "RESPECT THE LAVA", "Each lava pool leaves one clean lane. Read ahead and pick it early."]},
	"frost": {"accent": Color(0.6, 0.9, 1.0), "pitch": "Zig-zag switchbacks down an icy mountain. Ice patches on the corners send you sliding.",
		"tip": ["ico_wheel", "SMOOTH HANDS", "Small steering inputs keep you pointed straight on the ice."]},
}

const STATUS := [
	[0.0, "LOADING TRACK"], [0.3, "PAINTING YOUR KART"], [0.55, "WARMING UP TYRES"],
	[0.8, "BUILDING THE GRID"], [0.97, "GET READY!"],
]

var scene_path := ""
var _track: Dictionary = {}
var _theme: Dictionary = {}
var _elapsed := 0.0
var _shown := 0.0
var _phase := "loading"     # loading -> building -> (online: waiting) -> done
var _online := false
var _net: NetClient
var _grid: VBoxContainer       # online racers list
var _grid_head: Label
var _grid_note: Label
var _grid_t := 0.0
var _tips: Array = []
var _tip_i := 0
var _tip_t := 0.0
var _lines: Array = []
var _rules_fixed := false       # Free Race modes other than RACE keep their rules on screen

static func start(tree: SceneTree, path: String) -> void:
	var layer := CanvasLayer.new()
	layer.name = "LoadingLayer"
	layer.layer = 120
	var ui := (load(SCENE) as PackedScene).instantiate() as LoadingScreen
	ui.scene_path = path
	layer.add_child(ui)
	tree.root.add_child(layer)

func _ready() -> void:
	PlayerData.ensure_loaded()
	_track = _find_track(scene_path)
	_theme = THEMES.get(str(_track.get("art", "tropical")), THEMES["tropical"])
	_online = GameSession.online
	_fill()
	_make_shade()
	_make_lines()
	if _online:
		_net = NetClient.shared(get_tree())
		_make_grid()
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		_fail()
		return
	ResourceLoader.load_threaded_request(scene_path, "", true)
	# Entrance: fade from black, slide the title card in.
	modulate = Color(0, 0, 0)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.45)
	%Info.position.x -= 120
	create_tween().tween_property(%Info, "position:x", %Info.position.x + 120, 0.6) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _find_track(path: String) -> Dictionary:
	var tracks: Array = preload("res://Game/Scripts/Menus/TrackScreen.gd").TRACKS
	for t in tracks:
		if t["scene"] == path:
			return t
	return tracks[0]

# ------------------------------------------------------------------ build the card
func _fill() -> void:
	var accent: Color = _theme["accent"]
	%Art.texture = UIKit.tex("track_" + str(_track.get("art", "tropical")))
	%Region.text = str(_track.get("region", ""))
	%Region.add_theme_color_override("font_color", accent)
	%TrackName.text = str(_track.get("name", "RACE"))
	%Tagline.text = _theme["pitch"]
	for i in 5:
		%Stars.add_child(UIKit.icon("ico_star" if i < int(_track.get("stars", 1)) else "ico_star_off", 44))
	var competitive := GameSession.mode == "competitive"
	FreeRaceData.ensure_loaded()
	var fmode := "race" if competitive else FreeRaceData.mode
	%ModeLabel.text = "ONLINE MATCH" if competitive else ("FREE RACE" if fmode == "race" else "FREE RACE  -  " + FreeRaceData.mode_name(fmode))
	%ModeIcon.texture = UIKit.tex("ico_sga" if competitive else "ico_flag")
	# LAPS / RACERS chips follow the mode (Coin Rush is timed, Time Trial is solo, ...)
	var laps_txt := str(GameSession.laps)
	var racers_txt := str(GameSession.opponents + 1)
	if GameSession.online:
		racers_txt = str(maxi(NetClient.shared(get_tree()).players.size(), 1))
	match fmode:
		"time_trial":
			racers_txt = "SOLO"
		"coin_rush":
			laps_txt = "2:00"
			racers_txt = "SOLO"
		"elimination":
			var opp := maxi(GameSession.opponents, 2)
			racers_txt = str(opp + 1)
			laps_txt = str(maxi(2, opp))
	for c in [["LENGTH", str(_track.get("length", "-"))], ["CORNERS", str(_track.get("corners", "-"))],
			["LAPS" if fmode != "coin_rush" else "TIME", laps_txt], ["RACERS", racers_txt]]:
		var p := UIKit.panel(&"Pill")
		var col := UIKit.vbox(-4, BoxContainer.ALIGNMENT_CENTER)
		col.add_child(UIKit.colored(c[0], 18, accent, HORIZONTAL_ALIGNMENT_CENTER))
		col.add_child(UIKit.label(c[1], 34, &"", HORIZONTAL_ALIGNMENT_CENTER))
		p.add_child(col)
		p.custom_minimum_size = Vector2(170, 0)
		%Chips.add_child(p)
	var best := GameSession.best_for(scene_path)
	%Best.text = "BEST " + ("--:--.--" if best <= 0.0 else "%d:%05.2f" % [int(best / 60.0), fmod(best, 60.0)])
	%Minimap.set("road_color", accent.lerp(Color.WHITE, 0.55))
	%Minimap.call_deferred("set_track", str(_track.get("json", "")), false)

	# loadout
	var lo := PlayerData.equipped
	var kart := PlayerData.kart_info(str(lo.get("kart", "red_fury")))
	var skin := PlayerData.item(str(lo.get("skin", "")))
	var art := PlayerData.loadout_art(lo)
	%KartArt.texture = UIKit.tex(art)
	%Rider.texture = UIKit.tex(art)
	%List.add_child(UIKit.label(str(kart["name"]), 34, &"TitleLabel"))
	for row in [["ico_palette", skin.get("name", "STOCK PAINT")],
			["ico_rainbow", PlayerData.item(str(lo.get("trail", ""))).get("name", "NO TRAIL")],
			["ico_glow", PlayerData.item(str(lo.get("glow", ""))).get("name", "NO GLOW")],
			["ico_horn", PlayerData.item(str(lo.get("horn", "horn_classic"))).get("name", "CLASSIC")]]:
		var r := UIKit.hbox(10)
		r.add_child(UIKit.icon(row[0], 30))
		r.add_child(UIKit.label(str(row[1]), 22))
		%List.add_child(r)
	var lv := UIKit.colored("LV %d  •  %s" % [PlayerData.level(), PlayerData.player_name], 20, UIKit.DIM)
	%List.add_child(lv)

	# tips: track tip first, then the general ones
	_tips = [_theme["tip"]]
	for t in preload("res://Game/Scripts/Menus/HowToPlayScreen.gd").TIPS:
		_tips.append(t)
	# Free Race: explain the mode. RACE gets its rules as the first tip; the other
	# modes keep their rules on screen the whole time (that's what you need to know).
	if not competitive:
		var info: Dictionary = FreeRaceData.MODE_INFO[fmode]
		var rules := ["\n".join(info["rules"])]
		var rule_tip := [str(info["icon"]), "HOW %s WORKS" % FreeRaceData.mode_name(fmode), rules[0]]
		if fmode == "race":
			_tips.push_front(rule_tip)
		else:
			_tips = [rule_tip]
			_rules_fixed = true
	_show_tip(0)

func _make_shade() -> void:
	# left-to-right dark wash so text reads over any postcard, plus a bottom fade
	var g := Gradient.new()
	g.set_color(0, Color(0.01, 0.02, 0.08, 0.92))
	g.set_color(1, Color(0.01, 0.02, 0.08, 0.25))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	%Shade.texture = gt
	%Shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	%Shade.stretch_mode = TextureRect.STRETCH_SCALE
	var bottom := ColorRect.new()
	bottom.color = Color(0.01, 0.02, 0.08, 0.55)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -430
	%Shade.add_child(bottom)

func _make_lines() -> void:
	# pixel speed streaks rushing past in the track's accent colour
	var accent: Color = _theme["accent"]
	for i in 26:
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var long := randf_range(80, 340)
		r.size = Vector2(long, 4 if i % 3 else 8)
		r.color = Color(accent.r, accent.g, accent.b, randf_range(0.12, 0.4)) if i % 2 else Color(1, 1, 1, randf_range(0.08, 0.25))
		r.position = Vector2(randf_range(0, 1920), randf_range(0, 1080))
		r.set_meta("speed", randf_range(900, 2400))
		%Lines.add_child(r)
		_lines.append(r)

func _show_tip(i: int) -> void:
	_tip_i = i % _tips.size()
	var t: Array = _tips[_tip_i]
	%TipIcon.texture = UIKit.tex(t[0])
	%TipTitle.text = "PRO TIP  •  " + str(t[1])
	%TipText.text = str(t[2])
	%TipText.modulate.a = 0.0
	create_tween().tween_property(%TipText, "modulate:a", 1.0, 0.3)
	UIKit.punch(%TipIcon, 1.2)

# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	_elapsed += delta
	# Ken Burns drift on the postcard
	%Art.pivot_offset = %Art.size * 0.5
	var z := 1.06 + 0.04 * sin(_elapsed * 0.35)
	%Art.scale = Vector2(z, z)
	%Art.position.x = sin(_elapsed * 0.22) * 18.0
	var w := size.x
	for r in _lines:
		var c := r as ColorRect
		c.position.x -= float(c.get_meta("speed")) * delta
		if c.position.x < -c.size.x:
			c.position = Vector2(w + randf_range(0, 300), randf_range(0, size.y))
	_tip_t += delta
	if _tip_t >= TIP_TIME and not _rules_fixed:
		_tip_t = 0.0
		_show_tip(_tip_i + 1)
	if _phase == "loading":
		var prog := []
		var st := ResourceLoader.load_threaded_get_status(scene_path, prog)
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_fail()
			return
		var real: float = float(prog[0]) if prog.size() > 0 else 0.0
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			real = 1.0
		# never faster than MIN_TIME, never ahead of the real load
		var target := minf(real, _elapsed / MIN_TIME) * 0.88
		_set_progress(move_toward(_shown, target, delta * 0.9))
		if st == ResourceLoader.THREAD_LOAD_LOADED and _shown >= 0.879:
			_phase = "building"
			_build_race()
	elif _phase == "building":
		_set_progress(move_toward(_shown, 0.96, delta * 0.4))
	elif _phase == "waiting":
		_wait_tick(delta)
	if _online and _grid != null and _phase != "done":
		_grid_t -= delta
		if _grid_t <= 0.0:
			_grid_t = 0.25
			_refresh_grid()

func _set_progress(v: float) -> void:
	_shown = clampf(v, 0.0, 1.0)
	var bar_w: float = %Bar.size.x
	%Fill.offset_right = maxf(40.0, bar_w * _shown)
	%Rider.position.x = clampf(bar_w * _shown - 80.0, -40.0, bar_w - 150.0)
	%Rider.position.y = -66.0 + absf(sin(_elapsed * 18.0)) * -3.0
	%Percent.text = "%d%%" % int(round(_shown * 100.0))
	var text := ""
	for s in STATUS:
		if _shown >= float(s[0]):
			text = s[1]
	var dots := ".".repeat(int(_elapsed * 3.0) % 4) if _shown < 0.97 else ""
	%Status.text = text + dots

# ------------------------------------------------------------------ hand-off
func _build_race() -> void:
	var packed := ResourceLoader.load_threaded_get(scene_path) as PackedScene
	if packed == null:
		_fail()
		return
	# Let the "BUILDING" frame draw, then swap. The heavy track build happens
	# behind this screen because the layer lives on the root, not the scene.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_packed(packed)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	# Online: stay up until the server's GO, so everyone hits the grid together.
	if _online and _net != null and _net.go_at_ms == 0 and (_net.is_open() or _net.resuming):
		_phase = "waiting"
		_set_progress(0.97)
		return
	_reveal()

## Fade away onto the grid (the countdown is already running underneath).
func _reveal() -> void:
	if _phase == "done":
		return
	_phase = "done"
	_set_progress(1.0)
	%Status.add_theme_color_override("font_color", UIKit.GOLD)
	UIKit.punch(%Status, 1.15)
	var tw := create_tween()
	tw.tween_property(%Flash, "color:a", 0.55, 0.08)
	tw.tween_property(%Flash, "color:a", 0.0, 0.25)
	tw.tween_interval(0.25)
	tw.tween_property(self, "modulate:a", 0.0, 0.45)
	tw.tween_callback(get_parent().queue_free)

func _fail() -> void:
	_phase = "failed"
	%Status.text = "COULDN'T LOAD THIS TRACK - BACK TO MENU"
	%Status.add_theme_color_override("font_color", UIKit.RED)
	await get_tree().create_timer(2.2).timeout
	get_tree().change_scene_to_file(MENU_SCENE)
	await get_tree().process_frame
	get_parent().queue_free()

# ------------------------------------------------------------------ online: racers panel
func _make_grid() -> void:
	$MapPanel.visible = false
	var panel := UIKit.panel(&"Well")
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -640.0
	panel.offset_top = 230.0
	panel.offset_right = -80.0
	panel.offset_bottom = 650.0
	add_child(panel)
	var col := UIKit.vbox(10)
	panel.add_child(col)
	var head := UIKit.hbox(10)
	head.add_child(UIKit.icon("ico_flag", 34))
	var t := UIKit.label("RACERS", 30, &"TitleLabel")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_grid_head = UIKit.colored("", 24, UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(_grid_head)
	col.add_child(head)
	_grid = UIKit.vbox(8)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_grid)
	_grid_note = UIKit.colored("", 20, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_grid_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_grid_note)
	_refresh_grid()

func _refresh_grid() -> void:
	if _net == null or _grid == null:
		return
	UIKit.clear(_grid)
	var rows: Array = _net.players.duplicate()
	rows.sort_custom(func(a, b): return int(a.get("slot", 0)) < int(b.get("slot", 0)))
	var ready := 0
	var dots := ".".repeat(int(_elapsed * 3.0) % 4)
	for p in rows:
		var id := int(p.get("id", -1))
		var me := id == _net.my_id
		var loaded := id in _net.loaded_ids or (me and _net.loaded_sent and _phase == "waiting")
		var away := id in _net.away_ids
		if loaded:
			ready += 1
		var r := UIKit.panel(&"RowGold" if me else &"Row")
		var h := UIKit.hbox(12)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(14, 40)
		dot.color = RemoteKart.TAG_COLORS[int(p.get("slot", 0)) % RemoteKart.TAG_COLORS.size()]
		h.add_child(dot)
		var nm := UIKit.label(String(p.get("name", "?")) + ("  (YOU)" if me else ""), 26)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		var st: Label
		if away:
			st = UIKit.colored("RECONNECTING" + dots, 20, UIKit.RED, HORIZONTAL_ALIGNMENT_RIGHT)
		elif loaded:
			st = UIKit.colored("READY", 22, UIKit.GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
			h.add_child(UIKit.icon("ico_check", 28))
		else:
			st = UIKit.colored("LOADING" + dots, 20, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		st.custom_minimum_size = Vector2(170, 0)
		h.add_child(st)
		r.add_child(h)
		_grid.add_child(r)
	_grid_head.text = "%d/%d READY" % [ready, rows.size()]
	if _phase == "waiting":
		var secs := maxi(0, ceili(float(_net.load_deadline_ms - Time.get_ticks_msec()) / 1000.0))
		_grid_note.text = "Everyone starts together. Waiting for slower devices (max %d s)." % secs if ready < rows.size() \
			else "ALL RACERS READY"
	else:
		_grid_note.text = "Everyone starts at the same moment, once all racers have loaded."

func _wait_tick(_delta: float) -> void:
	if _net == null or not is_instance_valid(_net):
		_reveal()
		return
	if _net.resuming:
		%Status.text = "RECONNECTING" + ".".repeat(int(_elapsed * 3.0) % 4)
		%Status.add_theme_color_override("font_color", UIKit.RED)
		return
	if not _net.is_open():
		_reveal()                         # lost: let the race scene show what happened
		return
	%Status.remove_theme_color_override("font_color")
	if _net.go_at_ms > 0:
		%Status.text = "GET READY!"
		_set_progress(1.0)
		_reveal()
		return
	var total := maxi(_net.players.size(), 1)
	var ready := _net.loaded_ids.size()
	_set_progress(0.9 + 0.09 * float(ready) / float(total))
	%Status.text = ("WAITING FOR RACERS  %d/%d" % [ready, total]) + ".".repeat(int(_elapsed * 3.0) % 4)
	%Percent.text = "%d/%d" % [ready, total]
