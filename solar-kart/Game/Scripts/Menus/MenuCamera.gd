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

@export_group("Garage turntable")
## Distance from the kart while orbiting in the garage.
@export var garage_radius := 6.5
@export var garage_height := 2.6
## Look this far below the kart so it sits above the bottom upgrade cards.
@export var garage_look_drop := 1.1
@export var garage_orbit_speed := 0.22

var _shot := "title"
var _t := 0.0
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _focus := Vector3(18, 0, -1)

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	make_current()
	var s := _target(_shot)
	_pos = s[0]
	_look = s[1]
	_apply()

func go_to_shot(shot: String) -> void:
	_shot = shot

## Jump to the current shot without gliding (used when the world behind it changes).
func snap() -> void:
	var s := _target(_shot)
	_pos = s[0]
	_look = s[1]
	_apply()

## Garage: which kart to orbit.
func set_focus(p: Vector3) -> void:
	_focus = p

func _process(delta: float) -> void:
	_t += delta
	var s := _target(_shot)
	_pos = _pos.lerp(s[0], 1.0 - exp(-glide_speed * delta))
	_look = _look.lerp(s[1], 1.0 - exp(-(glide_speed + 0.6) * delta))
	_apply()

func _apply() -> void:
	global_position = _pos
	if _pos.distance_squared_to(_look) > 0.01:
		look_at(_look, Vector3.UP)

func _target(shot: String) -> Array:
	match shot:
		"title":
			return [ring_pos + Vector3(sin(_t * 0.25) * 0.5, sin(_t * 0.4) * 0.12, cos(_t * 0.2) * 0.45), ring_look]
		"mode", "shop", "howto", "settings":
			return [mode_pos + Vector3(sin(_t * 0.2) * 2.0, 0.0, 0.0), mode_look]
		"track", "leaderboard":
			var a := _t * 0.08
			return [track_center + Vector3(cos(a) * track_radius, track_height, sin(a) * track_radius), track_center]
		"garage":
			var g := _t * garage_orbit_speed + 0.6
			return [_focus + Vector3(cos(g) * garage_radius, garage_height, sin(g) * garage_radius),
				_focus + Vector3(0, 0.5 - garage_look_drop, 0)]
	# wallet: gentle hand-held sway in front of the hero kart
	return [title_pos + Vector3(sin(_t * 0.3) * 1.5, sin(_t * 0.5) * 0.3, cos(_t * 0.25) * 2.0), title_look]
