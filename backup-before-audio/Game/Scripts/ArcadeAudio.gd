class_name ArcadeAudio
extends Node

## Procedural arcade audio (no sound files needed).
## v2 upgrades:
##  - Engine: 3 seamless RPM layers + off-throttle layer, cross-faded by a
##    simulated 5-speed gearbox (rev up, shift pop, RPM drop), turbo blow-off
##    when you lift at high revs, exhaust crackle on decel.
##  - Boost: punchy whoosh + thump on activation, afterburner loop that
##    follows the boost level (works with hold-to-boost and mini-turbos).
##  - Wind rush with speed, richer tyre squeal, spatial engine for bots.

const SR := 22050
const ENGINE_PERIODS := [735, 401, 259]          # samples per cycle (exact loops)
const ENGINE_CYCLES := [16, 28, 44]              # even -> seamless half-order lump
const GEAR_TOPS := [0.2, 0.38, 0.57, 0.78, 10.0] # speed ratio where each gear tops out
const ENGINE_DB := -7.0

var _player_sfx: AudioStreamPlayer
var _player_boost: AudioStreamPlayer
var _player_skid: AudioStreamPlayer
var _engine_layers: Array = []
var _decel: AudioStreamPlayer
var _boost_loop: AudioStreamPlayer
var _wind: AudioStreamPlayer

var snd_countdown_beep: AudioStreamWAV
var snd_countdown_go: AudioStreamWAV
var snd_nitro_boost: AudioStreamWAV
var snd_coin: AudioStreamWAV
var snd_nitro_cell: AudioStreamWAV
var snd_impact_light: AudioStreamWAV
var snd_impact_heavy: AudioStreamWAV
var snd_skid_loop: AudioStreamWAV
var snd_oob_warning: AudioStreamWAV
var snd_teleport_whoosh: AudioStreamWAV
var snd_teleport_drop: AudioStreamWAV
var snd_ui_hover: AudioStreamWAV
var snd_ui_click: AudioStreamWAV
var snd_siren: AudioStreamWAV            # Free Race Elimination knock-out
var snd_medal: Array = []                # jingles: DEV, GOLD, SILVER, BRONZE
var snd_record: AudioStreamWAV           # "new record" sting
var snd_engine_layers: Array = []
var snd_decel_loop: AudioStreamWAV
var snd_boost_loop: AudioStreamWAV
var snd_wind_loop: AudioStreamWAV
var snd_blowoff: AudioStreamWAV
var snd_shift: AudioStreamWAV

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

func _ready() -> void:
	_player_sfx = _make_player("SFXPlayer")
	_player_boost = _make_player("BoostPlayer")
	_player_skid = _make_player("SkidPlayer")
	_generate_all_sounds()
	for i in snd_engine_layers.size():
		_engine_layers.append(_start_loop("EngineLayer%d" % i, snd_engine_layers[i]))
	_decel = _start_loop("EngineDecel", snd_decel_loop)
	_boost_loop = _start_loop("BoostLoop", snd_boost_loop)
	_wind = _start_loop("Wind", snd_wind_loop)
	_player_skid.stream = snd_skid_loop
	_player_skid.volume_db = -80.0
	_player_skid.play()

func _make_player(n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = n
	p.bus = "Master"
	add_child(p)
	return p

func _start_loop(n: String, stream: AudioStream) -> AudioStreamPlayer:
	var p := _make_player(n)
	p.stream = stream
	p.volume_db = -80.0
	p.play()
	return p

# ------------------------------------------------------------ public API

## Called every frame by the player kart.
func set_engine_state(speed_ratio: float, throttle: float) -> void:
	_engine_on = true
	_speed_ratio = speed_ratio
	_throttle_target = clampf(throttle, 0.0, 1.0)

## 0..1 boost strength (nitro or mini-turbo) -> afterburner loop volume.
func set_boost_level(level: float) -> void:
	_boost_level = clampf(level, 0.0, 1.0)

## Mid-RPM engine loop for bots' 3D engine sounds.
func get_bot_engine_stream() -> AudioStream:
	return snd_engine_layers[1] if snd_engine_layers.size() > 1 else null

func set_tire_skid(intensity: float) -> void:
	if _player_skid == null:
		return
	var clamped := clampf(intensity, 0.0, 1.0)
	if clamped > 0.05:
		_player_skid.volume_db = lerpf(_player_skid.volume_db, lerpf(-22.0, -7.0, clamped), 0.25)
		_player_skid.pitch_scale = lerpf(0.92, 1.2, clamped)
	else:
		_player_skid.volume_db = lerpf(_player_skid.volume_db, -80.0, 0.3)

func play_countdown_beep() -> void:
	_play_clip(snd_countdown_beep, -4.0)

func play_countdown_go() -> void:
	_play_clip(snd_countdown_go, -2.0)

## Boost kick: whoosh + thump. The sustained roar is driven by set_boost_level().
func play_nitro() -> void:
	_play_clip(snd_nitro_boost, -2.0)

func stop_nitro() -> void:
	pass   # the afterburner loop fades out with the boost level

func play_coin() -> void:
	_play_clip(snd_coin, -5.0)

func play_nitro_cell() -> void:
	_play_clip(snd_nitro_cell, -4.0)

func play_impact(heavy: bool = false) -> void:
	_play_clip(snd_impact_heavy if heavy else snd_impact_light, -3.0)

func play_oob_warning() -> void:
	_play_clip(snd_oob_warning, -4.0)

func play_teleport_whoosh() -> void:
	_play_clip(snd_teleport_whoosh, -3.0)

func play_teleport_drop() -> void:
	_play_clip(snd_teleport_drop, -2.5)

## Elimination: a rival was knocked out (two-tone wail).
func play_siren() -> void:
	_play_clip(snd_siren, -5.0)

## Medal jingle for a medal index (0 = DEV, 1 = GOLD, 2 = SILVER, 3 = BRONZE).
func play_medal(index: int) -> void:
	if index >= 0 and index < snd_medal.size():
		_play_clip(snd_medal[index], -4.0)

## "NEW RECORD!" sting: a quick rising run that ends on a bright chord.
func play_record() -> void:
	_play_clip(snd_record, -3.0)

func play_ui_hover() -> void:
	_play_clip(snd_ui_hover, -10.0)

func play_ui_click() -> void:
	_play_clip(snd_ui_click, -4.0)

func _play_clip(clip: AudioStream, vol_db: float = 0.0) -> void:
	if clip == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = clip
	p.volume_db = vol_db
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

# ------------------------------------------------------------ engine mix

func _process(delta: float) -> void:
	if not _engine_on:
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
		_play_clip(snd_shift, -9.0)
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
		_play_clip(snd_blowoff, -6.0)
		_blowoff_cd = 0.9
	_prev_throttle = _throttle_target

	var f := lerpf(26.0, 98.0, _rpm)
	var eng_load := lerpf(0.45, 1.0, _throttle_s)
	var dip := 1.0 - 0.55 * (_shift_dip / 0.12)
	for i in _engine_layers.size():
		var base := float(SR) / float(ENGINE_PERIODS[i])
		var p: AudioStreamPlayer = _engine_layers[i]
		p.pitch_scale = clampf(f / base, 0.5, 2.2)
		p.volume_db = linear_to_db(maxf(_layer_weight(f, i) * eng_load * dip * 0.9, 0.0001)) + ENGINE_DB
	_decel.pitch_scale = clampf(f / 40.0, 0.5, 2.2)
	_decel.volume_db = linear_to_db(maxf((1.0 - _throttle_s) * clampf(r * 2.0, 0.0, 1.0) * 0.7, 0.0001)) + ENGINE_DB

	_boost_loop.volume_db = linear_to_db(maxf(_boost_level * 0.85, 0.0001)) - 3.0
	_boost_loop.pitch_scale = 0.9 + 0.3 * _boost_level

	_wind.volume_db = linear_to_db(maxf(r * r * 0.55, 0.0001)) - 6.0
	_wind.pitch_scale = 0.8 + 0.5 * r

## Equal-power cross-fade between the RPM layers.
func _layer_weight(f: float, i: int) -> float:
	var centers: Array = []
	for k in ENGINE_PERIODS.size():
		centers.append(float(SR) / float(ENGINE_PERIODS[k]))
	var c: float = centers[i]
	var w := 1.0
	if f < c and i > 0:
		var prev: float = centers[i - 1]
		w = clampf((f - prev) / (c - prev), 0.0, 1.0)
	elif f > c and i < centers.size() - 1:
		var nxt: float = centers[i + 1]
		w = clampf((nxt - f) / (nxt - c), 0.0, 1.0)
	return sqrt(w)

# ------------------------------------------------------------ synthesis

## Synthesising every sound sample-by-sample takes a noticeable moment on
## phones / in the browser, and it used to happen on EVERY race load.
## Now it runs once per session; later races reuse the finished sounds.
static var _sound_cache := {}

func _generate_all_sounds() -> void:
	if not _sound_cache.is_empty():
		for k in _sound_cache:
			set(k, _sound_cache[k])
		return
	_synthesise_all()
	for prop in get_property_list():
		var n := String(prop["name"])
		if n.begins_with("snd_"):
			_sound_cache[n] = get(n)

func _synthesise_all() -> void:
	snd_countdown_beep = _make_tone(440.0, 0.18, 0.01, 0.12)
	snd_countdown_go = _make_chord([523.25, 659.25, 783.99, 1046.5], 0.45)
	snd_coin = _make_arpeggio([987.77, 1318.51, 1760.0], 0.22)
	snd_nitro_cell = _make_chord([440.0, 554.37, 659.25, 880.0], 0.35)
	snd_impact_light = _make_impact(120.0, 0.15)
	snd_impact_heavy = _make_impact(75.0, 0.3)
	snd_oob_warning = _make_tone(880.0, 0.12, 0.01, 0.08)
	snd_teleport_whoosh = _make_sweep(240.0, 1100.0, 0.35)
	snd_teleport_drop = _make_chord([110.0, 440.0, 880.0], 0.28)
	snd_ui_hover = _make_tone(1046.5, 0.04, 0.005, 0.035)
	snd_ui_click = _make_chord([659.25, 987.77], 0.14)
	snd_siren = _make_siren()
	snd_medal = [
		_make_jingle([523.25, 659.25, 783.99, 1046.5, 1318.51, 1567.98], 0.1, 0.9),   # DEV: long rising fanfare
		_make_jingle([523.25, 659.25, 783.99, 1046.5, 1318.51], 0.11, 0.8),           # GOLD
		_make_jingle([523.25, 659.25, 783.99, 1046.5], 0.12, 0.65),                   # SILVER
		_make_jingle([523.25, 659.25, 783.99], 0.13, 0.5),                            # BRONZE
	]
	snd_record = _make_jingle([783.99, 987.77, 1174.66, 1567.98, 2093.0], 0.065, 0.7, 0.5)

	snd_engine_layers = [
		_wav(_engine_layer(ENGINE_PERIODS[0], ENGINE_CYCLES[0], 7, 1.0, 0.35), true),
		_wav(_engine_layer(ENGINE_PERIODS[1], ENGINE_CYCLES[1], 7, 1.35, 0.3), true),
		_wav(_engine_layer(ENGINE_PERIODS[2], ENGINE_CYCLES[2], 6, 1.7, 0.25), true),
	]
	snd_decel_loop = _wav(_decel_layer(), true)
	snd_boost_loop = _wav(_boost_layer(), true)
	snd_wind_loop = _wav(_wind_layer(), true)
	snd_skid_loop = _wav(_skid_layer(), true)
	snd_nitro_boost = _wav(_whoosh(), false)
	snd_blowoff = _wav(_blowoff(), false)
	snd_shift = _wav(_shift_pop(), false)

func _wav(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.stereo = false
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = buf.size()
	return s

## One RPM layer: harmonic stack + 4-stroke lump + firing-synced exhaust rasp,
## soft-clipped. Length is a whole number of cycles so it loops without clicks.
func _engine_layer(period: int, cycles: int, harmonics: int, drive: float, rasp: float) -> PackedFloat32Array:
	var n := period * cycles
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phases: Array = []
	for k in harmonics:
		phases.append(randf() * TAU)
	var amps: Array = []
	for k in range(1, harmonics + 1):
		amps.append(1.0 / pow(float(k), 0.85))
	var lp := 0.0
	for i in n:
		var ph := float(i) / float(period)
		var s := 0.0
		for k in harmonics:
			s += sin(TAU * float(k + 1) * ph + float(phases[k])) * float(amps[k])
		s += 0.35 * sin(PI * ph)
		var fire := pow(0.5 + 0.5 * sin(TAU * ph), 4.0)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.4)
		s += lp * fire * rasp * 3.0
		buf[i] = tanh(s * 0.32 * drive) * 0.8
	return buf

## Off-throttle: softer tone with random exhaust crackles/pops.
func _decel_layer() -> PackedFloat32Array:
	var period := 551
	var n := period * 20
	var buf := PackedFloat32Array()
	buf.resize(n)
	var pop := 0.0
	for i in n:
		var ph := float(i) / float(period)
		var s := sin(TAU * ph) * 0.6 + sin(TAU * 2.0 * ph) * 0.25 + sin(TAU * 3.0 * ph) * 0.1
		if randf() < 0.0005:
			pop = randf_range(0.5, 0.9) * (1.0 if randf() < 0.5 else -1.0)
		s += pop * randf_range(0.4, 1.0)
		pop *= 0.93
		buf[i] = tanh(s * 0.6) * 0.7
	return buf

## Afterburner roar: filtered noise + low rumble + hiss (1 s, 60 Hz whole cycles).
func _boost_layer() -> PackedFloat32Array:
	var n := SR
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / float(SR)
		var w := randf_range(-1.0, 1.0)
		lp = lerpf(lp, w, 0.18)
		lp2 = lerpf(lp2, w, 0.03)
		var rumble := sin(TAU * 60.0 * t) * 0.35 + sin(TAU * 120.0 * t) * 0.15
		buf[i] = clampf(lp * 0.9 + lp2 * 1.2 + rumble + (w - lp) * 0.12, -1.0, 1.0) * 0.75
	return buf

func _wind_layer() -> PackedFloat32Array:
	var n := SR
	var buf := PackedFloat32Array()
	buf.resize(n)
	var a := 0.0
	var b := 0.0
	for i in n:
		var w := randf_range(-1.0, 1.0)
		a = lerpf(a, w, 0.05)
		b = lerpf(b, w, 0.12)
		buf[i] = clampf((a * 2.2 + b * 0.8), -1.0, 1.0) * 0.8
	return buf

## Tyre squeal: band noise + two wobbling tones (1 s, whole cycles -> seamless).
func _skid_layer() -> PackedFloat32Array:
	var n := SR
	var buf := PackedFloat32Array()
	buf.resize(n)
	var hi := 0.0
	var lo := 0.0
	for i in n:
		var t := float(i) / float(SR)
		var w := randf_range(-1.0, 1.0)
		hi = lerpf(hi, w, 0.35)
		lo = lerpf(lo, w, 0.05)
		var squeal := sin(TAU * 820.0 * t + 2.5 * sin(TAU * 7.0 * t)) * 0.22
		squeal += sin(TAU * 1035.0 * t + 2.0 * sin(TAU * 5.0 * t)) * 0.16
		buf[i] = clampf((hi - lo) * 0.9 + squeal, -1.0, 1.0) * 0.75
	return buf

## Boost activation: thump + rising whoosh.
func _whoosh() -> PackedFloat32Array:
	var dur := 0.8
	var n := int(SR * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / float(SR)
		var prog := t / dur
		var env := minf(t / 0.03, 1.0) * pow(1.0 - prog, 1.5)
		lp = lerpf(lp, randf_range(-1.0, 1.0), lerpf(0.05, 0.45, prog))
		phase += TAU * lerpf(180.0, 720.0, prog) / float(SR)
		var thump := sin(TAU * 55.0 * t) * exp(-t * 14.0) * 0.9
		buf[i] = clampf((lp * 1.4 + sin(phase) * 0.25) * env + thump, -1.0, 1.0)
	return buf

## Turbo blow-off valve "pssssh".
func _blowoff() -> PackedFloat32Array:
	var dur := 0.4
	var n := int(SR * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / float(SR)
		var w := randf_range(-1.0, 1.0)
		lp = lerpf(lp, w, 0.1)
		phase += TAU * lerpf(2200.0, 900.0, t / dur) / float(SR)
		buf[i] = ((w - lp) * 0.7 * exp(-t * 7.0) + sin(phase) * 0.15 * exp(-t * 9.0)) * minf(t / 0.01, 1.0)
	return buf

func _shift_pop() -> PackedFloat32Array:
	var dur := 0.09
	var n := int(SR * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(SR)
		buf[i] = sin(TAU * 130.0 * t) * exp(-t * 45.0) * 0.8 + randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.4
	return buf

# ---- Free Race sounds -----------------------------------------------------

## Two-tone police-style wail, 1 second.
func _make_siren() -> AudioStreamWAV:
	var dur := 1.0
	var n := int(SR * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(SR)
		var f := 760.0 + 230.0 * sin(TAU * 2.0 * t)
		phase += TAU * f / float(SR)
		var env := minf(t / 0.02, 1.0) * minf((dur - t) / 0.18, 1.0)
		buf[i] = (sin(phase) + 0.4 * sin(phase * 2.0) + 0.15 * sin(phase * 3.0)) * env * 0.42
	return _wav(buf, false)

## Ascending notes (one every `step` seconds) ending on a held, ringing note.
## `bright` = how much of the octave above is mixed in (sparkle).
func _make_jingle(freqs: Array, step: float, tail: float, bright := 0.35) -> AudioStreamWAV:
	var n := int(SR * (step * float(freqs.size() - 1) + tail))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for k in freqs.size():
		var start := int(SR * step * float(k))
		var last := k == freqs.size() - 1
		var span := (n - start) if last else int(SR * step * 2.4)
		var amp := 0.62 if last else 0.5
		var f := float(freqs[k])
		for i in mini(span, n - start):
			var t := float(i) / float(SR)
			var env := minf(t / 0.004, 1.0) * exp(-t * (3.2 if last else 10.0))
			var s := sin(TAU * f * t) + bright * sin(TAU * f * 2.0 * t) + 0.15 * sin(TAU * f * 3.0 * t)
			buf[start + i] += s * env * amp * 0.5
	for i in n:
		buf[i] = clampf(buf[i], -0.95, 0.95)
	return _wav(buf, false)

# ---- original one-shot generators (UI / countdown / pickups) -------------

func _make_sweep(start_freq: float, end_freq: float, duration: float) -> AudioStreamWAV:
	var n := int(SR * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in n:
		var progress := float(i) / float(n)
		phase += TAU * lerpf(start_freq, end_freq, progress) / float(SR)
		buf[i] = sin(phase) * sin(progress * PI) * 0.75
	return _wav(buf, false)

func _make_tone(freq: float, duration: float, attack: float, decay: float) -> AudioStreamWAV:
	var n := int(SR * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(SR)
		var env := t / attack if t < attack else clampf(1.0 - (t - attack) / maxf(0.001, duration - attack), 0.0, 1.0)
		buf[i] = sin(TAU * freq * t) * env * 0.7
	return _wav(buf, false)

func _make_chord(freqs: Array, duration: float) -> AudioStreamWAV:
	var n := int(SR * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(SR)
		var s := 0.0
		for f in freqs:
			s += sin(TAU * float(f) * t)
		buf[i] = (s / float(freqs.size())) * exp(-t * 5.0) * 0.8
	return _wav(buf, false)

func _make_arpeggio(freqs: Array, duration: float) -> AudioStreamWAV:
	var n := int(SR * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var note_dur := duration / float(freqs.size())
	for i in n:
		var t := float(i) / float(SR)
		var idx := mini(int(t / note_dur), freqs.size() - 1)
		buf[i] = sin(TAU * float(freqs[idx]) * t) * exp(-fmod(t, note_dur) * 12.0) * 0.75
	return _wav(buf, false)

func _make_impact(freq: float, duration: float) -> AudioStreamWAV:
	var n := int(SR * duration)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(SR)
		var f := freq * (1.0 - t / duration * 0.5)
		buf[i] = (sin(TAU * f * t) + randf_range(-0.3, 0.3)) * exp(-t * 20.0) * 0.9
	return _wav(buf, false)
