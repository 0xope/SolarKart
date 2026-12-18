class_name ArcadeAudio
extends Node

## Solar Kart audio director (v3).
## - Sounds are studio-rendered files in res://Game/Assets/audio (44.1 kHz, loudness-matched),
##   so they load instantly and sound the same on desktop and web.
## - Buses (default_bus_layout.tres): Master > Music, SFX > Engine / UI / Ambience.
##   Settings set the Music and Effects levels (GameSettings.apply_global).
## - Engine: 5 RPM layers cross-faded by a simulated 5-speed gearbox + off-throttle layer,
##   shift pop, turbo blow-off, boost roar, wind and tyre squeal.
## - Music: menu theme in the menus; race theme starts on GO, switches to its
##   final-lap version on the last lap (two matched tracks, cross-faded), fades out
##   at the finish, then a win / finish sting and calm results music.
## - Track ambience (surf and birds, desert wind, city, ice wind, volcano rumble).
## Works with the web build's "sample" playback (no bus effects needed).

const DIR := "res://Game/Assets/audio/"
const ENGINE_PERIODS := [1764, 1102, 760, 551, 420]   # samples per firing at 44.1 kHz: 25 / 40 / 58 / 80 / 105 Hz
const ENGINE_FILES := ["engine_low", "engine_lowmid", "engine_mid", "engine_highmid", "engine_high"]
const ENGINE_HZ_MIN := 25.0                         # idle
const ENGINE_HZ_MAX := 104.0                        # redline
const DECEL_HZ := 44100.0 / 1103.0
const GEAR_TOPS := [0.2, 0.38, 0.57, 0.78, 10.0] # speed ratio where each gear tops out
const SR := 44100.0
const RACE_LOOP := 6.6667                          # race theme: bar 5 onwards loops (intro plays once)
const MENU_LOOP := 4.6154
const MUSIC_ON_DB := 0.0
const AMBIENCE := {"tropical": "tropical", "canyon": "canyon", "downtown": "downtown",
	"frost": "frost", "ice": "frost", "volcano": "volcano"}

var _player_skid: AudioStreamPlayer
var _engine_layers: Array = []
var _decel: AudioStreamPlayer
var _boost_loop: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _music_a: AudioStreamPlayer            # menu theme / race theme
var _music_b: AudioStreamPlayer            # race theme, final-lap version (runs in sync with A)
var _sting: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _snd := {}                             # name -> AudioStream
var _last_play := {}                       # name -> msec, stops the same sound stacking up
var _rm: Node
var _in_race := false
var _final_lap := false
var _race_music_on := false
var _paused := false
var _place := 0

var _engine_on := false
var _speed_ratio := 0.0
var _throttle_target := 0.0
var _throttle_s := 0.0
var _prev_throttle := 0.0
var _rpm := 0.2
var _gear := 0
var _shift_dip := 0.0
var _blowoff_cd := 0.0
var _boost_level := 0.0
var _flutter := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # music keeps playing (quieter) in the pause menu
	_load_all()
	for i in ENGINE_FILES.size():
		_engine_layers.append(_loop_player("EngineLayer%d" % i, _snd.get(ENGINE_FILES[i]), "Engine"))
	_decel = _loop_player("EngineDecel", _snd.get("engine_decel"), "Engine")
	_boost_loop = _loop_player("BoostLoop", _snd.get("boost_loop"), "Engine")
	_wind = _loop_player("Wind", _snd.get("wind_loop"), "SFX")
	_player_skid = _loop_player("Skid", _snd.get("skid_loop"), "SFX")
	_music_a = _player("MusicA", "Music", true)
	_music_b = _player("MusicB", "Music", true)
	_sting = _player("Sting", "Music", true)
	_ambience = _player("Ambience", "Ambience", false)
	_setup_scene.call_deferred()

# ------------------------------------------------------------ loading
func _load_all() -> void:
	if not _cache.is_empty():
		_snd = _cache
		return
	var sfx := ["engine_low", "engine_lowmid", "engine_mid", "engine_highmid", "engine_high", "engine_decel", "coin_2", "coin_3", "boost_loop", "wind_loop", "skid_loop",
		"nitro_boost", "coin", "nitro_cell", "impact_light", "impact_heavy", "countdown_beep", "countdown_go",
		"oob_warning", "teleport_whoosh", "teleport_drop", "siren", "lap", "position_up", "position_down",
		"shift", "blowoff", "ui_hover", "ui_click", "ui_back", "ui_error", "ui_purchase", "ui_toast", "ui_whoosh", "ui_tick"]
	for n in sfx:
		_snd[n] = _load(DIR + "sfx/%s.wav" % n)
	for n in ["finish_line", "medal_dev", "medal_gold", "medal_silver", "medal_bronze", "record"]:
		_snd[n] = _load(DIR + "sfx/%s.ogg" % n)
	for n in ["menu_theme", "race_theme", "race_theme_final_lap", "sting_win", "sting_finish", "sting_final_lap"]:
		_snd[n] = _load(DIR + "music/%s.ogg" % n)
	# loops: engine/tyres/wind loop whole-file; music loops after its intro
	for n in ENGINE_FILES + ["engine_decel", "boost_loop", "wind_loop", "skid_loop"]:
		var w := _snd.get(n) as AudioStreamWAV
		if w != null:       # whole file loops, last sample included (no tick at the seam)
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = roundi(w.get_length() * w.mix_rate)
	for pair in [["menu_theme", MENU_LOOP], ["race_theme", RACE_LOOP], ["race_theme_final_lap", RACE_LOOP]]:
		var o := _snd.get(pair[0]) as AudioStreamOggVorbis
		if o != null:
			o.loop = true
			o.loop_offset = pair[1]
	_cache = _snd

static var _cache := {}

func _load(path: String) -> AudioStream:
	return load(path) as AudioStream if ResourceLoader.exists(path) else null

func _player(n: String, bus: String, always: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = n
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	if always:
		p.process_mode = Node.PROCESS_MODE_ALWAYS
	else:
		p.process_mode = Node.PROCESS_MODE_PAUSABLE   # engine, tyres, ambience go quiet in the pause menu
	add_child(p)
	return p

func _loop_player(n: String, stream: AudioStream, bus: String) -> AudioStreamPlayer:
	var p := _player(n, bus, false)
	p.stream = stream
	p.volume_db = -80.0
	if stream != null:
		p.play()
	return p

# ------------------------------------------------------------ scene setup
func _setup_scene() -> void:
	var scene := get_tree().current_scene
	_rm = scene.find_child("RaceManager", true, false) if scene != null else null
	_in_race = _rm != null
	if not _in_race:
		_play_music("menu_theme", 1.2)
		return
	for s in [["race_started", _on_race_started], ["lap_completed", _on_lap], ["placement_changed", _on_place],
			["race_result", _on_result], ["countdown_tick", _on_countdown]]:
		if _rm.has_signal(s[0]) and not _rm.is_connected(s[0], s[1]):
			_rm.connect(s[0], s[1])
	# track ambience from the scene's name (TropicalTrack -> tropical ...)
	var key := String(scene.scene_file_path.get_file().get_basename()).to_lower()
	for k in AMBIENCE:
		if key.contains(k):
			var amb := _load(DIR + "amb/amb_%s.ogg" % AMBIENCE[k]) as AudioStreamOggVorbis
			if amb != null:
				amb.loop = true
				_ambience.stream = amb
				_ambience.volume_db = -80.0
				_ambience.play()
				_fade(_ambience, 0.0, 2.0)
			break

# ------------------------------------------------------------ music
func _play_music(n: String, fade_in := 0.8, from := 0.0) -> void:
	var s: AudioStream = _snd.get(n)
	if s == null:
		return
	_kill_music_tween()
	_music_b.stop()
	_music_a.stream = s
	_music_a.volume_db = -60.0 if fade_in > 0.0 else MUSIC_ON_DB
	_music_a.play(from)
	if fade_in > 0.0:
		_fade(_music_a, MUSIC_ON_DB, fade_in)

## Race theme with its final-lap twin running in sync (silent until the last lap).
func _start_race_music() -> void:
	var a: AudioStream = _snd.get("race_theme")
	if a == null:
		return
	_kill_music_tween()
	_final_lap = false
	_race_music_on = true
	_music_a.stream = a
	_music_a.volume_db = MUSIC_ON_DB
	_music_b.stream = _snd.get("race_theme_final_lap")
	_music_b.volume_db = -80.0
	_music_a.play()
	if _music_b.stream != null:
		_music_b.play()

func _to_final_lap() -> void:
	if _final_lap or not _race_music_on:
		return
	_final_lap = true
	_play_sting("sting_final_lap")
	_duck(-7.0, 0.15, 1.6)
	if _music_b.stream != null and _music_b.playing:
		_fade(_music_b, MUSIC_ON_DB, 1.4)
		_fade(_music_a, -80.0, 1.6)

func stop_music(fade_out := 1.0) -> void:
	_race_music_on = false
	_fade(_music_a, -80.0, fade_out, true)
	_fade(_music_b, -80.0, fade_out, true)

func _play_sting(n: String, vol_db := 0.0) -> void:
	var s: AudioStream = _snd.get(n)
	if s == null:
		return
	_sting.stream = s
	_sting.volume_db = vol_db
	_sting.play()

## Music dips for a moment so a sting or big moment reads clearly.
func _duck(db: float, down: float, hold: float) -> void:
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0:
		return
	var base := GameSettings.bus_db("Music")
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(bus, v), base, base + db, down)
	tw.tween_interval(hold)
	tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(bus, v), base + db, base, 0.8)

func _fade(p: AudioStreamPlayer, to_db: float, t: float, stop_after := false) -> void:
	if p == null:
		return
	if p.has_meta("fade"):
		var old := p.get_meta("fade") as Tween
		if old != null and old.is_valid():
			old.kill()       # one fade per player: the newest wins
	var tw := create_tween()
	tw.set_ignore_time_scale(true)     # the finish slow-mo must not slow the music fades
	tw.tween_property(p, "volume_db", to_db, t).set_trans(Tween.TRANS_SINE)
	if stop_after:
		tw.tween_callback(p.stop)
	p.set_meta("fade", tw)

func _kill_music_tween() -> void:
	for p in [_music_a, _music_b]:
		if p.has_meta("fade"):
			var old := p.get_meta("fade") as Tween
			if old != null and old.is_valid():
				old.kill()

# ------------------------------------------------------------ race events
func _on_countdown(text: String) -> void:
	if text == "3" or text == "READY":
		_reset_race_music()

func _reset_race_music() -> void:
	if _race_music_on or _music_a.playing:
		stop_music(0.6)
	_final_lap = false

func _on_race_started() -> void:
	_start_race_music()

func _on_lap(lap: int, total: int) -> void:
	if total >= 99:
		return
	if lap <= 1:               # race restart
		_reset_race_music()
		return
	if lap == total:
		_to_final_lap()
	else:
		_play_clip("lap", 0.0, "SFX")

func _on_place(place: int, _total: int) -> void:
	if _place > 0 and place != _place and _race_music_on:
		_play_clip("position_up" if place < _place else "position_down", 0.0, "SFX", 350)
	_place = place

func _on_result(place: int, _total: int, _time_s: float) -> void:
	_race_music_on = false
	_play_clip("finish_line", 0.0, "SFX")
	stop_music(1.2)
	var win := place >= 1 and place <= 3
	get_tree().create_timer(1.0, true, false, true).timeout.connect(func():
		_play_sting("sting_win" if win else "sting_finish"))
	# calm results music after the sting
	get_tree().create_timer(5.5, true, false, true).timeout.connect(func():
		if not _race_music_on:
			_play_music("menu_theme", 2.5, MENU_LOOP))

# ------------------------------------------------------------ public API (called by gameplay code)

## Called every frame by the player kart.
func set_engine_state(speed_ratio: float, throttle: float) -> void:
	_engine_on = true
	_speed_ratio = speed_ratio
	_throttle_target = clampf(throttle, 0.0, 1.0)

## 0..1 boost strength (nitro or mini-turbo) -> afterburner loop volume.
func set_boost_level(level: float) -> void:
	_boost_level = clampf(level, 0.0, 1.0)

## Mid-RPM engine loop for bots' and online rivals' 3D engine sounds.
func get_bot_engine_stream() -> AudioStream:
	return _snd.get("engine_mid")

func set_tire_skid(intensity: float) -> void:
	if _player_skid == null:
		return
	var c := clampf(intensity, 0.0, 1.0)
	if c > 0.05:
		_player_skid.volume_db = lerpf(_player_skid.volume_db, lerpf(-16.0, 0.0, c), 0.25)
		_player_skid.pitch_scale = lerpf(0.94, 1.12, c)
	else:
		_player_skid.volume_db = lerpf(_player_skid.volume_db, -80.0, 0.3)

func play_countdown_beep() -> void:
	_play_clip("countdown_beep", 0.0, "SFX")

func play_countdown_go() -> void:
	_play_clip("countdown_go", 0.0, "SFX")

## Boost kick: ignition thump + whoosh. The sustained roar follows set_boost_level().
func play_nitro() -> void:
	_play_clip("nitro_boost", 0.0, "SFX", 120)

func stop_nitro() -> void:
	pass   # the roar fades out with the boost level

## Pickup: one of 3 takes; grabbing coins in quick succession climbs a semitone each
## time (up to a fifth), so a line of coins plays a rising run.
func play_coin() -> void:
	if not _in_race:
		play_ui_purchase()
		return
	var now := Time.get_ticks_msec()
	_coin_streak = (_coin_streak + 1) if now - _coin_last < 1200 else 0
	_coin_last = now
	var take: String = ["coin", "coin_2", "coin_3"][randi() % 3]
	if _snd.get(take) == null:
		take = "coin"
	_play_clip(take, 0.0, "SFX", 30, 0.0, pow(2.0, float(mini(_coin_streak, 7)) / 12.0))

var _coin_streak := 0
var _coin_last := -100000

func play_nitro_cell() -> void:
	_play_clip("nitro_cell", 0.0, "SFX", 60)

func play_impact(heavy: bool = false) -> void:
	_play_clip("impact_heavy" if heavy else "impact_light", 0.0, "SFX", 90, 0.08)

func play_oob_warning() -> void:
	_play_clip("oob_warning", 0.0, "SFX", 150)

func play_teleport_whoosh() -> void:
	_play_clip("teleport_whoosh", 0.0, "SFX")

func play_teleport_drop() -> void:
	_play_clip("teleport_drop", 0.0, "SFX")

## Elimination: a rival was knocked out.
func play_siren() -> void:
	_play_clip("siren", 0.0, "SFX", 400)

## Medal jingle for a medal index (0 = DEV, 1 = GOLD, 2 = SILVER, 3 = BRONZE).
func play_medal(index: int) -> void:
	var names := ["medal_dev", "medal_gold", "medal_silver", "medal_bronze"]
	if index >= 0 and index < names.size():
		_play_clip(names[index], 0.0, "SFX")

## "NEW RECORD!" sting.
func play_record() -> void:
	_play_clip("record", 0.0, "SFX")

func play_ui_hover() -> void:
	_play_clip("ui_hover", 0.0, "UI", 45)

func play_ui_click() -> void:
	_play_clip("ui_click", 0.0, "UI", 40)

func play_ui_back() -> void:
	_play_clip("ui_back", 0.0, "UI", 40)

func play_ui_error() -> void:
	_play_clip("ui_error", 0.0, "UI", 120)

func play_ui_purchase() -> void:
	_play_clip("ui_purchase", 0.0, "UI", 200)

func play_ui_toast() -> void:
	_play_clip("ui_toast", 0.0, "UI", 150)

func play_ui_whoosh() -> void:
	_play_clip("ui_whoosh", 0.0, "UI", 120)

func play_ui_tick() -> void:
	_play_clip("ui_tick", 0.0, "UI", 50)

## Menus: fade the menu theme out before a race loads.
func fade_out_all(t := 0.5) -> void:
	stop_music(t)
	_fade(_ambience, -80.0, t)

## One-shot. `min_gap_ms` stops rapid repeats stacking into noise; `pitch_var` adds
## small random pitch changes so repeated sounds (coins, bumps) don't feel copy-pasted.
func _play_clip(n: String, vol_db := 0.0, bus := "SFX", min_gap_ms := 0, pitch_var := 0.0, pitch := 1.0) -> void:
	var clip: AudioStream = _snd.get(n)
	if clip == null:
		return
	var now := Time.get_ticks_msec()
	if min_gap_ms > 0 and now - int(_last_play.get(n, -100000)) < min_gap_ms:
		return
	_last_play[n] = now
	var p := AudioStreamPlayer.new()
	p.stream = clip
	p.volume_db = vol_db
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_var, pitch_var))
	if bus == "UI":
		p.process_mode = Node.PROCESS_MODE_ALWAYS   # menu clicks work in the pause menu
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

# ------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	# pause: music steps back, the world goes quiet (its players pause with the tree)
	var paused := get_tree().paused
	if paused != _paused:
		_paused = paused
		var bus := AudioServer.get_bus_index("Music")
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, GameSettings.bus_db("Music") + (-9.0 if paused else 0.0))
	if paused or not _engine_on:
		return
	_throttle_s = move_toward(_throttle_s, _throttle_target, delta * 6.0)
	_blowoff_cd = maxf(0.0, _blowoff_cd - delta)
	_shift_dip = maxf(0.0, _shift_dip - delta)

	# Gearbox: rev through each gear, pop + RPM drop on upshift.
	var r := clampf(_speed_ratio, 0.0, 1.3)
	var hi: float = GEAR_TOPS[_gear]
	if r > hi and _gear < GEAR_TOPS.size() - 1:
		_gear += 1
		_shift_dip = 0.12
		_play_clip("shift", -2.0, "Engine")
	elif _gear > 0 and r < float(GEAR_TOPS[_gear - 1]) - 0.04:
		_gear -= 1
	var lo := 0.0 if _gear == 0 else float(GEAR_TOPS[_gear - 1])
	hi = minf(float(GEAR_TOPS[_gear]), 1.25)
	var in_gear := clampf((r - lo) / maxf(hi - lo, 0.01), 0.0, 1.15)
	var target_rpm := lerpf(0.32, 1.0, in_gear)
	if r < 0.04:
		target_rpm = 0.2 + 0.45 * _throttle_s   # idle / free-revving on the grid
	_rpm = move_toward(_rpm, target_rpm, delta * (3.5 if target_rpm > _rpm else 2.0))

	# Turbo blow-off when lifting at high revs.
	if _prev_throttle > 0.5 and _throttle_target < 0.1 and _rpm > 0.55 and _blowoff_cd <= 0.0:
		_play_clip("blowoff", -1.0, "Engine")
		_blowoff_cd = 0.9
	_prev_throttle = _throttle_target

	# tiny slow wobble: a real engine never holds a perfectly steady note
	_flutter = lerpf(_flutter, randf_range(-1.0, 1.0), clampf(delta * 9.0, 0.0, 1.0))
	var f := lerpf(ENGINE_HZ_MIN, ENGINE_HZ_MAX, _rpm) * (1.0 + 0.006 * _flutter) \
		* lerpf(0.6, 1.0, clampf(Engine.time_scale, 0.0, 1.0))   # slow-mo: engines drop in pitch
	var eng_load := lerpf(0.5, 1.0, _throttle_s)
	var dip := 1.0 - 0.5 * (_shift_dip / 0.12)
	for i in _engine_layers.size():
		var base := SR / float(ENGINE_PERIODS[i])
		var p: AudioStreamPlayer = _engine_layers[i]
		p.pitch_scale = clampf(f / base, 0.5, 2.2)
		p.volume_db = linear_to_db(maxf(_layer_weight(f, i) * eng_load * dip, 0.0001))
	_decel.pitch_scale = clampf(f / DECEL_HZ, 0.5, 2.2)
	_decel.volume_db = linear_to_db(maxf((1.0 - _throttle_s) * clampf(r * 2.0, 0.0, 1.0) * 0.9, 0.0001))

	_boost_loop.volume_db = linear_to_db(maxf(_boost_level, 0.0001))
	_boost_loop.pitch_scale = 0.9 + 0.25 * _boost_level

	_wind.volume_db = linear_to_db(maxf(r * r * 0.8, 0.0001))
	_wind.pitch_scale = 0.85 + 0.4 * r

## Equal-power cross-fade between the RPM layers.
func _layer_weight(f: float, i: int) -> float:
	var c := SR / float(ENGINE_PERIODS[i])
	var w := 1.0
	if f < c and i > 0:
		var prev := SR / float(ENGINE_PERIODS[i - 1])
		w = clampf((f - prev) / (c - prev), 0.0, 1.0)
	elif f > c and i < ENGINE_PERIODS.size() - 1:
		var nxt := SR / float(ENGINE_PERIODS[i + 1])
		w = clampf((nxt - f) / (nxt - c), 0.0, 1.0)
	return sqrt(w)
