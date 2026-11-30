class_name RemoteKart
extends Node3D

## Another player's kart: a smooth replay of what the server sends.
## Snapshot interpolation: we draw every remote kart a fixed 0.12 s in the
## past, between two real server samples, so movement stays smooth even when
## packets arrive unevenly. Only extrapolate briefly if packets stop.
## No physics body: your own kart pushes itself away from it (soft contact),
## and the other player's game does the same on their side.

const MODEL := "res://Game/Assets/kart/Cars/SandHopper/SandHopper_godot_-z.glb"
const TAG_COLORS := [Color("ffd23f"), Color("3fd0ff"), Color("ff6b6b"), Color("7dff7a"), Color("d27bff"), Color("ffa63f")]
const DELAY := 0.12                # seconds behind the newest server time
const MAX_EXTRAPOLATE := 0.25
const TELEPORT := 30.0             # metres between samples = respawn, snap instead of sliding

## Server clock estimate shared by all remote karts (set by OnlineRace).
static var _offset := 0.0          # server_time - local_time
static var _have_offset := false

static func reset_clock() -> void:
	_have_offset = false

static func on_server_time(server_t: float) -> void:
	var off := server_t - _local_now()
	if not _have_offset:
		_offset = off
		_have_offset = true
	elif off > _offset:
		_offset = off                       # a faster packet: less delay than we thought
	else:
		_offset = lerpf(_offset, off, 0.02) # drift slowly towards later packets

static func _local_now() -> float:
	return float(Time.get_ticks_usec()) / 1000000.0

static func render_time() -> float:
	return _local_now() + _offset - DELAY

var player_id := -1
var racer_name := ""

var _buf: Array = []               # [server_t, pos, yaw], oldest first
var _vel := Vector3.ZERO

func setup(id: int, display_name: String, slot: int) -> void:
	player_id = id
	racer_name = display_name
	var packed := load(MODEL) as PackedScene
	if packed != null:
		add_child(packed.instantiate())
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

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # moved in _process
	add_to_group("remote_kart")

func push(server_t: float, pos: Vector3, yaw: float) -> void:
	if not _buf.is_empty() and server_t <= float(_buf[-1][0]):
		return                                  # old / duplicate packet
	if _buf.is_empty():
		global_position = pos
		rotation.y = yaw
	elif pos.distance_to(_buf[-1][1]) > TELEPORT:
		_buf.clear()                            # respawn: jump, don't slide across the map
		global_position = pos
		rotation.y = yaw
	_buf.append([server_t, pos, yaw])
	while _buf.size() > 40:
		_buf.pop_front()
	if _buf.size() >= 2:
		var a: Array = _buf[-2]
		var b: Array = _buf[-1]
		var dt := float(b[0]) - float(a[0])
		if dt > 0.001:
			_vel = ((b[1] as Vector3) - (a[1] as Vector3)) / dt

## For soft contact (PlayerKart reads this like a bot's velocity).
func net_velocity() -> Vector3:
	return _vel

func _process(_delta: float) -> void:
	if _buf.is_empty():
		return
	var t := render_time()
	# drop samples we will never need again (keep one older than t)
	while _buf.size() > 2 and float(_buf[1][0]) <= t:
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
		if t >= float(a[0]) and t <= float(b[0]):
			var span := maxf(float(b[0]) - float(a[0]), 0.0001)
			var f := (t - float(a[0])) / span
			_place((a[1] as Vector3).lerp(b[1], f), lerp_angle(float(a[2]), float(b[2]), f))
			return

func _place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	rotation.y = yaw
