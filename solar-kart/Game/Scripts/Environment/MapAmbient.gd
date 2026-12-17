extends Node3D

## Base for a map's living scenery (Ice Peak, Volcano Rush). It owns three things
## every map needs, so the map scripts only describe what is special about them:
##  - wind: a gentle breeze with a soft gust now and then
##  - quality: follows LOW / MED / HIGH from the game settings (also AUTO)
##  - pace: scripted movement runs less often on lower quality
## Purely visual: no physics, no collisions, and nothing here talks to the race.

const Settings := preload("res://Game/Scripts/Menus/GameSettings.gd")

@export_group("Wind")
@export var wind_direction := Vector2(1.0, 0.35)      ## x, z
@export var wind_strength := 1.1                      ## metres per second, always there
@export var gust_strength := 5.5                      ## metres per second on top, at the peak of a gust
@export var gust_every := Vector2(9.0, 18.0)          ## seconds of calm between gusts (from, to)
@export var gust_length := Vector2(3.5, 6.0)          ## seconds one gust lasts (from, to)

@export_group("Quality (low, medium, high)")
@export var air_density := PackedFloat32Array([0.30, 0.62, 1.0])   ## share of the snow / embers shown
@export var frames_between_updates := PackedInt32Array([3, 2, 1])
## Turn the non-essential effects off completely (snow or embers, smoke, drift).
@export var effects_enabled := true

@export_group("Materials")
@export var air: ShaderMaterial                       ## AirBits material
@export var sway: Array[ShaderMaterial] = []          ## materials with a `wind` value (trees, cloth)
@export var sway_calm := 0.7
@export var sway_gust := 1.9

var gust := 0.0                                       # 0 calm .. 1 full gust
var level := -1
var _drift := Vector2.ZERO
var _wait := 4.0
var _age := 0.0
var _span := 0.0
var _frame := 0
var _owed := 0.0
var _check := 0.0

func _ready() -> void:
	# Everything here is moved in _process, so physics interpolation must stay out of it.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_setup()
	_refresh_level()

func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:                          # AUTO quality can move during a race
		_check = 1.0
		_refresh_level()
	_owed += delta
	_frame += 1
	if _frame % frames_between_updates[level] != 0:
		return
	var step := minf(_owed, 0.1)
	_owed = 0.0
	_blow(step)
	_animate(step)

func _blow(delta: float) -> void:
	if _span <= 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_span = randf_range(gust_length.x, gust_length.y)
			_age = 0.0
	else:
		_age += delta
		if _age >= _span:
			_span = 0.0
			_wait = randf_range(gust_every.x, gust_every.y)
	gust = pow(sin(PI * clampf(_age / _span, 0.0, 1.0)), 2.0) if _span > 0.0 else 0.0   # no sudden jumps
	_drift += wind_direction.normalized() * (wind_strength + gust_strength * gust) * delta
	if air != null:
		air.set_shader_parameter("drift", _drift)
		air.set_shader_parameter("gust", gust)
	for m in sway:
		m.set_shader_parameter("wind", lerpf(sway_calm, sway_gust, gust))

func _refresh_level() -> void:
	var now := Settings.level()
	if now == level:
		return
	level = now
	if air != null:
		air.set_shader_parameter("density", air_density[level] if effects_enabled else 0.0)
	_apply_level()

## For the maps to fill in.
func _setup() -> void:
	pass

func _animate(_delta: float) -> void:
	pass

func _apply_level() -> void:
	pass
