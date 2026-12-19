class_name RemoteKart
extends Node3D

## Another player's kart: a smooth replay of what that player drove.
##
## Snapshot interpolation on the SENDER's clock: every sample carries the time
## it was taken on the other player's machine (forwarded by the server), so the
## kart is replayed exactly as it was driven, even if the network or the server
## bunches packets together. We draw it a short, ADAPTIVE delay in the past:
## a clean connection gets ~0.1 s, a jittery one (Wi-Fi, mobile data, a busy
## PC) automatically gets more buffer instead of stuttering.
## Between samples the path is a smooth curve (Hermite), not straight lines.
## No physics body: your own kart pushes itself away from it (soft contact),
## and the other player's game does the same on their side.

const MODEL := "res://Game/Assets/kart/Cars/SandHopper/SandHopper_godot_-z.glb"
const TAG_COLORS := [Color("ffd23f"), Color("3fd0ff"), Color("ff6b6b"), Color("7dff7a"), Color("d27bff"), Color("ffa63f")]
const MIN_DELAY := 0.085           # seconds behind the newest sample (clean connection)
const MAX_DELAY := 0.35            # cap for very jittery connections
const MAX_EXTRAPOLATE := 0.25
const TELEPORT := 30.0             # metres between samples = respawn, snap instead of sliding
const MAX_BUF := 40

var player_id := -1
var racer_name := ""

var _buf: Array = []               # [sender_t, pos, yaw], oldest first
var _vel := Vector3.ZERO
# Clock + jitter estimate for THIS sender (sender_t - local_t).
var _offset := 0.0
var _have_offset := false
var _jitter := 0.02                # packet lateness most packets stay under (s, ~90th percentile)
var _late: PackedFloat32Array = PackedFloat32Array()   # recent lateness samples (~2 s)
var _interval := 0.05              # smoothed time between samples (s)
var _delay := 0.12                 # current playback delay (s), eased towards the target
var _render_t := -1.0              # playback clock on the sender's timeline

## look: that player's kart / skin / trail / glow (NetProto.clean_look), {} = default kart.
func setup(id: int, display_name: String, slot: int, look := {}) -> void:
	player_id = id
	racer_name = display_name
	var packed := load(MODEL) as PackedScene
	if packed != null:
		var m := packed.instantiate()
		m.name = "KartModel"
		add_child(m)
	_dress(look)
	var tag := Label3D.new()
	tag.text = display_name
	tag.font_size = 56
	tag.pixel_size = 0.012
	tag.outline_size = 14
	tag.modulate = TAG_COLORS[slot % TAG_COLORS.size()]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.position = Vector3(0, 3.2, 0)
	add_child(tag)
	_tag = tag

var _tag: Label3D
var away := false
var _trail: Node3D

## Shows the cosmetics that player bought: their kart, paint, trail and underglow.
func _dress(look: Dictionary) -> void:
	if look.is_empty():
		return
	var kart := str(look.get("kart", ""))
	var model := get_node_or_null("KartModel") as Node3D
	if kart != "":
		model = KartStyler.swap_model(self, kart)
	if model != null:
		KartStyler.apply_paint(model, KartStyler.paint_for(look))
		KartStyler.batch(model, true)   # online karts move as one piece: ~9 draws instead of 42
	_trail = KartStyler.make_trail(str(look.get("trail", "")))
	if _trail != null:
		_trail.position = Vector3(0, 0.3, KartStyler.rear_z(kart))
		add_child(_trail)
	var glow := KartStyler.make_glow(str(look.get("glow", "")))
	if glow != null:
		add_child(glow)

## The player lost their connection and is reconnecting: show a see-through ghost.
func set_away(on: bool) -> void:
	away = on
	for n in find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).transparency = 0.6 if on else 0.0
	if _tag != null:
		_tag.text = racer_name + ("  ...RECONNECTING" if on else "")

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # moved in _process
	add_to_group("remote_kart")
	_setup_engine_audio.call_deferred()

## Rival's engine: same 3D engine loop as the bots, pitch follows their network speed.
const ENGINE_TOP_SPEED := 32.0
var _engine: AudioStreamPlayer3D
var _engine_speed := 0.0

func _setup_engine_audio() -> void:
	var aa := get_tree().root.find_child("ArcadeAudio", true, false)
	if aa == null or not aa.has_method("get_bot_engine_stream"):
		return
	var stream: AudioStream = aa.get_bot_engine_stream()
	if stream == null:
		return
	_engine = AudioStreamPlayer3D.new()
	_engine.name = "EngineAudio"
	_engine.stream = stream
	_engine.unit_size = 9.0
	_engine.max_distance = 110.0
	_engine.volume_db = -3.0
	_engine.bus = &"Engine"
	_engine.panning_strength = 1.3
	add_child(_engine)
	_engine.play(randf() * 0.9)

func _update_engine_audio(delta: float) -> void:
	if _engine == null:
		return
	_engine_speed = lerpf(_engine_speed, _vel.length(), clampf(delta * 6.0, 0.0, 1.0))
	_engine.pitch_scale = lerpf(0.65, 1.9, clampf(_engine_speed / ENGINE_TOP_SPEED, 0.0, 1.3))
	_engine.volume_db = -14.0 if away else -3.0

static func _local_now() -> float:
	return float(Time.get_ticks_usec()) / 1000000.0

## Current playback buffer in ms (shown in the online stats line).
func buffer_ms() -> int:
	return roundi(_delay * 1000.0)

func push(sender_t: float, pos: Vector3, yaw: float) -> void:
	if not _buf.is_empty() and sender_t <= float(_buf[-1][0]):
		return                                  # old / duplicate packet
	_track_clock(sender_t)
	if _buf.is_empty():
		global_position = pos
		rotation.y = yaw
	elif pos.distance_to(_buf[-1][1]) > TELEPORT:
		_buf.clear()                            # respawn: jump, don't slide across the map
		global_position = pos
		rotation.y = yaw
		_render_t = -1.0
	if not _buf.is_empty():
		var gap := sender_t - float(_buf[-1][0])
		if gap > 0.0 and gap < 0.5:
			_interval = lerpf(_interval, gap, 0.1)
	_buf.append([sender_t, pos, yaw])
	while _buf.size() > MAX_BUF:
		_buf.pop_front()
	if _buf.size() >= 2:
		var a: Array = _buf[-2]
		var b: Array = _buf[-1]
		var dt := float(b[0]) - float(a[0])
		if dt > 0.001:
			_vel = ((b[1] as Vector3) - (a[1] as Vector3)) / dt

## Learns how far the sender's clock is from ours and how unevenly packets come in.
## The fastest packet sets the baseline; how late the others are = jitter.
func _track_clock(sender_t: float) -> void:
	var off := sender_t - _local_now()
	if not _have_offset:
		_offset = off
		_have_offset = true
		return
	if off > _offset:
		_offset = off                           # a faster packet: less delay than we thought
	else:
		_offset = lerpf(_offset, off, 0.01)     # follow slow clock drift
	# How late was this packet compared to the fastest one? Keep ~2 s of these
	# and buffer for the 90th percentile: covers normal jitter, while a rare lag
	# spike is bridged by a short extrapolation instead of delaying everything.
	_late.append(_offset - off)
	if _late.size() > 40:
		_late.remove_at(0)
	var sorted := _late.duplicate()
	sorted.sort()
	var p90 := sorted[mini(int(float(sorted.size()) * 0.9), sorted.size() - 1)]
	_jitter = lerpf(_jitter, p90, 0.3 if p90 > _jitter else 0.05)

## For soft contact (PlayerKart reads this like a bot's velocity).
func net_velocity() -> Vector3:
	return _vel

func _process(delta: float) -> void:
	_update_engine_audio(delta)
	if _trail != null:
		_trail.set("emitting", _engine_speed > 7.0 and not away)
	if _buf.is_empty():
		return
	# Playback delay: one send interval + enough room for the measured jitter.
	var want := clampf(_interval + _jitter + 0.02, MIN_DELAY, MAX_DELAY)
	_delay = move_toward(_delay, want, delta * (0.5 if want > _delay else 0.08))
	var target_t := _local_now() + _offset - _delay
	# Advance our own playback clock smoothly (never jump back, never stall):
	# small timing errors are absorbed by running 10% faster / slower for a moment.
	if _render_t < 0.0 or absf(target_t - _render_t) > 0.5:
		_render_t = target_t
	else:
		_render_t += delta * clampf(1.0 + (target_t - _render_t) * 2.0, 0.9, 1.1)
	var t := _render_t
	# drop samples we will never need again (keep one older than t)
	while _buf.size() > 3 and float(_buf[1][0]) <= t:
		_buf.pop_front()
	var first: Array = _buf[0]
	var last: Array = _buf[-1]
	if t <= float(first[0]):
		_place(first[1], first[2])
		return
	if t >= float(last[0]):
		var ahead := minf(t - float(last[0]), MAX_EXTRAPOLATE)
		_place((last[1] as Vector3) + _vel * ahead, last[2])
		return
	for i in range(_buf.size() - 1):
		var a: Array = _buf[i]
		var b: Array = _buf[i + 1]
		var ta := float(a[0])
		var tb := float(b[0])
		if t >= ta and t <= tb:
			var span := maxf(tb - ta, 0.0001)
			var f := (t - ta) / span
			_place(_hermite(i, f, span), lerp_angle(float(a[2]), float(b[2]), f))
			return

## Smooth curve through the samples (cubic Hermite, Catmull-Rom style tangents
## for uneven sample times). Follows the real racing line through corners
## instead of cutting them with straight segments.
func _hermite(i: int, f: float, span: float) -> Vector3:
	var p0: Vector3 = _buf[i][1]
	var p1: Vector3 = _buf[i + 1][1]
	var m0 := _tangent(i)
	var m1 := _tangent(i + 1)
	var f2 := f * f
	var f3 := f2 * f
	return p0 * (2.0 * f3 - 3.0 * f2 + 1.0) + m0 * (span * (f3 - 2.0 * f2 + f)) \
		+ p1 * (-2.0 * f3 + 3.0 * f2) + m1 * (span * (f3 - f2))

## Velocity at sample i from its neighbours (m/s).
func _tangent(i: int) -> Vector3:
	var lo := maxi(i - 1, 0)
	var hi := mini(i + 1, _buf.size() - 1)
	var dt := float(_buf[hi][0]) - float(_buf[lo][0])
	if hi == lo or dt <= 0.0001:
		return Vector3.ZERO
	return ((_buf[hi][1] as Vector3) - (_buf[lo][1] as Vector3)) / dt

func _place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation.y = yaw
