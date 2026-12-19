extends Camera3D

## Glides between a "shot" per menu screen over the live 3D track backdrop.
## Shots are editable in the Inspector.

@export var title_pos := Vector3(36, 3.0, 3.0)
@export var title_look := Vector3(18, 1.4, -1.0)
## Main menu: looking up the Tropical Ring start straight, gantry in the middle.
@export var ring_pos := Vector3(-33, 4.2, 0)
@export var ring_look := Vector3(0, 3.6, 0)
@export var mode_pos := Vector3(24, 7.0, 20.0)
@export var mode_look := Vector3(12, 1.0, 0.0)
@export var track_center := Vector3(80, 0, 200)
@export var track_radius := 360.0
@export var track_height := 230.0
@export var glide_speed := 2.2

@export_group("Showroom (garage + shop)")
## Distance from the kart while orbiting in the garage and the shop.
@export var garage_radius := 6.4
@export var garage_height := 2.2
## Look this far below the kart: bigger = the kart sits higher on screen
## (above the name plate and the card dock).
@export var garage_look_drop := 1.0
@export var garage_orbit_speed := 0.16
## Slides the view so the kart sits between the tab rail and the side panel.
## Metres, camera-sideways / up.
@export var garage_h_offset := 0.55
@export var garage_v_offset := 0.0
## Drag to spin: radians per pixel dragged, and how fast a flick slows down.
@export var garage_drag_speed := 0.0065
@export var garage_spin_friction := 3.2

var _shot := "title"
var _t := 0.0
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _focus := Vector3(18, 0, -1)
var _spin := 0.0         # extra orbit angle from dragging / reveal whooshes
var _spin_vel := 0.0     # radians per second, slows down by garage_spin_friction
var _dragging := false

const SHOWROOM := ["garage", "shop"]

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	make_current()
	var s := _target(_shot)
	_pos = s[0]
	_look = s[1]
	_apply()

func _offset_target() -> Vector2:
	return Vector2(garage_h_offset, garage_v_offset) if _shot in SHOWROOM else Vector2.ZERO

func go_to_shot(shot: String) -> void:
	_shot = shot

## Jump to the current shot without gliding (used when the world behind it changes).
func snap() -> void:
	var s := _target(_shot)
	_pos = s[0]
	_look = s[1]
	var o := _offset_target()
	h_offset = o.x
	v_offset = o.y
	_apply()

## Garage / shop: which kart to orbit.
func set_focus(p: Vector3) -> void:
	_focus = p

## Showroom drag: px = pixels moved this frame (screen space). down = finger still on.
func drag_spin(px: float, down: bool) -> void:
	_dragging = down
	if down:
		var step := px * garage_drag_speed
		_spin += step
		var dt := maxf(get_process_delta_time(), 0.001)
		_spin_vel = lerpf(_spin_vel, step / dt, 0.5)

## Showroom reveal: a quick extra swing round the kart.
func spin_impulse(rad_per_sec: float) -> void:
	_spin_vel += rad_per_sec

func _process(delta: float) -> void:
	_t += delta
	if not _dragging:
		_spin += _spin_vel * delta
		_spin_vel *= exp(-garage_spin_friction * delta)
	var s := _target(_shot)
	# Orbiting in the showroom: follow the circle tightly once there (a slow glide
	# would cut across the circle while the player spins the kart).
	var glide := glide_speed
	if _shot in SHOWROOM and _pos.distance_to(s[0]) < 2.5:
		glide = 12.0
	_pos = _pos.lerp(s[0], 1.0 - exp(-glide * delta))
	_look = _look.lerp(s[1], 1.0 - exp(-(glide_speed + 0.6) * delta))
	var o := _offset_target()
	var k := 1.0 - exp(-glide_speed * delta)
	h_offset = lerpf(h_offset, o.x, k)
	v_offset = lerpf(v_offset, o.y, k)
	_apply()

func _apply() -> void:
	global_position = _pos
	if _pos.distance_squared_to(_look) > 0.01:
		look_at(_look, Vector3.UP)

func _target(shot: String) -> Array:
	match shot:
		"title":
			return [ring_pos + Vector3(sin(_t * 0.25) * 0.5, sin(_t * 0.4) * 0.12, cos(_t * 0.2) * 0.45), ring_look]
		"mode", "howto", "settings":
			return [mode_pos + Vector3(sin(_t * 0.2) * 2.0, 0.0, 0.0), mode_look]
		"track", "leaderboard":
			var a := _t * 0.08
			return [track_center + Vector3(cos(a) * track_radius, track_height, sin(a) * track_radius), track_center]
		"garage", "shop":
			var g := _t * garage_orbit_speed + 0.6 + _spin
			return [_focus + Vector3(cos(g) * garage_radius, garage_height, sin(g) * garage_radius),
				_focus + Vector3(0, 0.5 - garage_look_drop, 0)]
	# wallet: gentle hand-held sway in front of the hero kart
	return [title_pos + Vector3(sin(_t * 0.3) * 1.5, sin(_t * 0.5) * 0.3, cos(_t * 0.25) * 2.0), title_look]
