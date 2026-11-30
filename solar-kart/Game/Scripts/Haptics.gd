class_name Haptics
extends Node

## Controller rumble (DualShock / DualSense / Xbox / Switch Pro) that feels
## like a console game, not a buzz:
##   - one-shot PULSES with an attack/decay envelope (crashes, boosts, coins...)
##   - continuous LAYERS that blend underneath (gravel, sand, lava, drifting,
##     nitro) and fade out by themselves if nobody refreshes them
##   - two motors used on purpose: STRONG (left, heavy, low thud) for impacts,
##     WEAK (right, light, high buzz) for texture, ticks and engine feel
##   - everything is mixed into one signal and sent ~30 times a second
##   - driving rumble stops while paused, scaled by Settings > RUMBLE, phones get a short
##     buzz on big hits instead
## Static API, no autoload needed:  Haptics.impact(0.7)  Haptics.play("boost")

const SEND_RATE := 1.0 / 30.0
const LAYER_TTL := 0.2           # a layer not refreshed for this long fades out

## Presets: [weak, strong, attack s, length s, delay s]. A list = several pulses.
const PRESETS := {
	"coin": [[0.18, 0.0, 0.0, 0.05, 0.0]],
	"nitro_cell": [[0.3, 0.05, 0.0, 0.08, 0.0], [0.25, 0.0, 0.0, 0.06, 0.1]],
	"boost": [[0.55, 0.35, 0.06, 0.45, 0.0]],
	"boost_pad": [[0.7, 0.45, 0.02, 0.35, 0.0]],
	"drift_tier": [[0.4, 0.0, 0.0, 0.06, 0.0]],
	"respawn": [[0.25, 0.1, 0.1, 0.35, 0.0], [0.0, 0.5, 0.0, 0.14, 0.45]],
	"countdown": [[0.25, 0.0, 0.0, 0.07, 0.0]],
	"go": [[0.6, 0.7, 0.0, 0.3, 0.0]],
	"lap": [[0.3, 0.0, 0.0, 0.06, 0.0], [0.3, 0.0, 0.0, 0.06, 0.12]],
	"final_lap": [[0.35, 0.15, 0.0, 0.07, 0.0], [0.35, 0.15, 0.0, 0.07, 0.12], [0.45, 0.25, 0.0, 0.1, 0.24]],
	"finish": [[0.5, 0.3, 0.0, 0.12, 0.0], [0.5, 0.3, 0.0, 0.12, 0.2], [0.8, 0.7, 0.0, 0.4, 0.4]],
	"eliminated": [[0.2, 0.9, 0.0, 0.5, 0.0]],
	"knockout": [[0.35, 0.25, 0.0, 0.18, 0.0]],
	"ui_move": [[0.08, 0.0, 0.0, 0.025, 0.0]],
	"ui_press": [[0.22, 0.08, 0.0, 0.05, 0.0]],
	"test": [[0.3, 0.0, 0.0, 0.1, 0.0], [0.0, 0.6, 0.0, 0.2, 0.15]],
}

static var _inst: Haptics
static var _last_buzz_ms := -10000

var _pulses: Array = []          # {w, s, a, d, t, delay}
var _layers := {}                # id -> {w, s, age}
var _send_t := 0.0
var _sent := Vector2(-1.0, -1.0)
var _last_us := 0
var _device := -1                # pad the player is actually using (-1 = all)
var _focused := true

# ------------------------------------------------------------------ static API
static func _instance() -> Haptics:
	if _inst != null and is_instance_valid(_inst):
		return _inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_inst = Haptics.new()
	_inst.name = "Haptics"
	tree.root.add_child.call_deferred(_inst)
	return _inst

## 0 = off ... 1 = full, from Settings.
static func strength() -> float:
	GameSettings.ensure_loaded()
	return GameSettings.rumble_scale()

## A named preset (see PRESETS), optionally scaled.
static func play(preset: String, scale := 1.0) -> void:
	var h := _instance()
	if h == null or strength() <= 0.0 or not PRESETS.has(preset):
		return
	for p in PRESETS[preset]:
		h._add(float(p[0]) * scale, float(p[1]) * scale, float(p[2]), float(p[3]), float(p[4]))

## Any one-shot pulse.
static func pulse(weak: float, strong: float, length: float, attack := 0.0, delay := 0.0) -> void:
	var h := _instance()
	if h != null and strength() > 0.0:
		h._add(weak, strong, attack, length, delay)

## Crash into a wall / barrier. force 0..1. A heavy thud on the strong motor
## with a short rattle on the weak one; big hits also buzz phones.
static func impact(force: float) -> void:
	force = clampf(force, 0.0, 1.0)
	if force < 0.06:
		return
	pulse(0.25 + 0.6 * force, 0.35 + 0.65 * force, 0.1 + 0.28 * force)
	pulse(0.3 * force, 0.0, 0.12, 0.0, 0.08 + 0.05 * force)          # after-rattle
	if force > 0.3:
		buzz(force)

## Kart-to-kart contact: lighter and buzzier than a wall.
static func bump(force: float) -> void:
	force = clampf(force, 0.0, 1.0)
	if force < 0.05:
		return
	pulse(0.35 + 0.45 * force, 0.15 + 0.35 * force, 0.08 + 0.12 * force)
	pulse(0.2 * force, 0.0, 0.08, 0.0, 0.07)                          # body-panel rattle
	if force > 0.25:
		buzz(0.3 + 0.6 * force)

## Hit a cone / crate / barrier obstacle: thump + debris rattle.
static func obstacle(force: float) -> void:
	force = clampf(force, 0.2, 1.0)
	pulse(0.4 * force, 0.6 + 0.4 * force, 0.16 + 0.12 * force)
	pulse(0.45 * force, 0.0, 0.2, 0.0, 0.12)
	buzz(force)

## Phone / tablet vibration (Android, iOS, mobile web). Scaled by the RUMBLE
## setting and rate-limited so the OS never gets spammed.
static func buzz(force: float) -> void:
	var k := strength()
	var now := Time.get_ticks_msec()
	if k <= 0.0 or now - _last_buzz_ms < 90:
		return
	_last_buzz_ms = now
	GameSettings.vibrate(clampf(force, 0.0, 1.0) * lerpf(0.6, 1.0, k))

## Continuous rumble that must be refreshed every frame (fades if not).
static func layer(id: String, weak: float, strong: float) -> void:
	var h := _instance()
	if h == null:
		return
	if weak <= 0.001 and strong <= 0.001:
		h._layers.erase(id)
		return
	h._layers[id] = {"w": weak, "s": strong, "age": 0.0}

static func clear_layers() -> void:
	var h := _instance()
	if h != null:
		h._layers.clear()

static func stop_all() -> void:
	var h := _instance()
	if h != null:
		h._pulses.clear()
		h._layers.clear()
		h._apply(0.0, 0.0, true)

# ------------------------------------------------------------------ mixer
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_us = Time.get_ticks_usec()
	Input.joy_connection_changed.connect(_on_joy_changed)

func _exit_tree() -> void:
	_apply(0.0, 0.0, true)

## Only rumble the pad that is actually being used (two pads plugged in = one shakes).
func _input(event: InputEvent) -> void:
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and not PadSlot.accepts(event.device):
		return                                    # another window's pad (two players on one PC)
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4):
		if event.device != _device:
			_apply(0.0, 0.0, true)
			_device = event.device

func _on_joy_changed(device: int, connected: bool) -> void:
	if not connected:
		Input.stop_joy_vibration(device)
		if device == _device:
			_device = -1

## Never leave a pad buzzing when the game loses focus, closes or crashes out of a scene.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_focused = false
			_pulses.clear()
			_layers.clear()
			_apply(0.0, 0.0, true)
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_focused = true
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_PREDELETE:
			for d in Input.get_connected_joypads():
				Input.stop_joy_vibration(d)

func _pads() -> Array:
	if PadSlot.device != PadSlot.ANY:
		return PadSlot.pads()                     # this window owns one pad (or none)
	var all := Input.get_connected_joypads()
	if _device >= 0 and _device in all:
		return [_device]
	return all

func _add(w: float, s: float, attack: float, length: float, delay: float) -> void:
	if _pulses.size() > 24:
		_pulses.pop_front()
	_pulses.append({"w": clampf(w, 0.0, 1.0), "s": clampf(s, 0.0, 1.0), "a": attack,
		"d": maxf(length, 0.02), "t": -delay})

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := minf(float(now - _last_us) / 1000000.0, 0.1)    # real time (ignores slow-mo)
	_last_us = now
	if not _focused and PadSlot.device == PadSlot.ANY:   # an owned pad still rumbles in the back window
		return
	if get_tree().paused:
		_layers.clear()          # driving rumble stops in the pause menu (UI ticks still play)
	var w := 0.0
	var s := 0.0
	var keep: Array = []
	for p in _pulses:
		p["t"] = float(p["t"]) + dt
		var t := float(p["t"])
		if t < 0.0:
			keep.append(p)
			continue
		var d := float(p["d"])
		if t >= d:
			continue
		var a := float(p["a"])
		var env := (t / a) if (a > 0.0 and t < a) else pow(1.0 - (t - a) / maxf(0.001, d - a), 1.6)
		w += float(p["w"]) * env
		s += float(p["s"]) * env
		keep.append(p)
	_pulses = keep
	for id in _layers.keys():
		var l: Dictionary = _layers[id]
		l["age"] = float(l["age"]) + dt
		var fade := clampf(1.0 - (float(l["age"]) - LAYER_TTL) / 0.15, 0.0, 1.0)
		if fade <= 0.0:
			_layers.erase(id)
			continue
		w += float(l["w"]) * fade
		s += float(l["s"]) * fade
	var k := strength()
	_send_t -= dt
	if _send_t <= 0.0:
		_send_t = SEND_RATE
		_apply(clampf(w * k, 0.0, 1.0), clampf(s * k, 0.0, 1.0))

func _apply(w: float, s: float, force := false) -> void:
	if w < 0.02 and s < 0.02:
		if _sent != Vector2.ZERO or force:
			for d in Input.get_connected_joypads():
				Input.stop_joy_vibration(d)
			_sent = Vector2.ZERO
		return
	if not _focused and PadSlot.device == PadSlot.ANY:   # an owned pad still rumbles in the back window
		return
	# Re-sent every tick (short duration) so it stops by itself if the game hitches.
	_sent = Vector2(w, s)
	for d in _pads():
		Input.start_joy_vibration(d, w, s, SEND_RATE * 4.0)
