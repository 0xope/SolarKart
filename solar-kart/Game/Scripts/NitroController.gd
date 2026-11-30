class_name NitroController
extends Node

## AAA-style nitro: HOLD to boost. The bar drains smoothly while held, the
## boost ramps in/out (no hard speed snap), a quick tap still gives a short
## punch, and the bar slowly refills on its own (plus pickups / drifts).

signal activated
signal deactivated
signal charge_changed(current_charge: float, max_charge: float)

@export var max_charge := 100.0
@export var initial_charge := 100.0
@export var drain_rate := 34.0           # charge per second while boosting (~3 s full bar)
@export var min_to_start := 12.0         # need at least this much to fire
@export var regen_rate := 3.5            # passive refill per second
@export var regen_delay := 1.2           # wait after boosting before refill
@export var speed_multiplier := 1.42
@export var acceleration_multiplier := 2.0
@export var ramp_in := 0.18              # seconds to reach full boost
@export var ramp_out := 0.35             # seconds to fade out
@export var min_burst := 0.35            # a tap still boosts this long
@export var min_speed_to_activate := 1.0
@export var duration := 1.3              # legacy try_activate() burst length

var current_charge := 100.0
var _active := false
var _held := false
var _burst_left := 0.0
var _level := 0.0
var _regen_wait := 0.0
var _last_emitted := -1.0

func _ready() -> void:
	current_charge = initial_charge
	_emit_charge(true)

## Call every physics frame with the nitro button state.
func set_held(held: bool, current_speed: float) -> void:
	_held = held
	if held and not _active and current_charge >= min_to_start and absf(current_speed) >= min_speed_to_activate:
		_start()

## Legacy one-shot burst (kept for any script that still calls it).
func try_activate(current_speed: float = 0.0) -> bool:
	if _active or current_charge < min_to_start or absf(current_speed) < min_speed_to_activate:
		return false
	_start()
	_burst_left = duration
	return true

func _start() -> void:
	_active = true
	_burst_left = maxf(_burst_left, min_burst)
	activated.emit()

func update(delta: float) -> void:
	if _active:
		current_charge = maxf(0.0, current_charge - drain_rate * delta)
		_burst_left = maxf(0.0, _burst_left - delta)
		_regen_wait = regen_delay
		if current_charge <= 0.0 or (not _held and _burst_left <= 0.0):
			_active = false
			deactivated.emit()
	elif _regen_wait > 0.0:
		_regen_wait -= delta
	elif current_charge < max_charge:
		current_charge = minf(max_charge, current_charge + regen_rate * delta)
	var rate := (1.0 / ramp_in) if _active else (1.0 / ramp_out)
	_level = move_toward(_level, 1.0 if _active else 0.0, rate * delta)
	_emit_charge()

func _emit_charge(force: bool = false) -> void:
	if force or absf(current_charge - _last_emitted) >= 0.25:
		_last_emitted = current_charge
		charge_changed.emit(current_charge, max_charge)

func add_charge(amount: float) -> void:
	if amount <= 0.0:
		return
	current_charge = clampf(current_charge + amount, 0.0, max_charge)
	_emit_charge(true)

func is_active() -> bool:
	return _active

func is_ready() -> bool:
	return not _active and current_charge >= min_to_start

## 0..1 smoothed boost strength (drives speed, flames, camera, speed lines).
func boost_level() -> float:
	return _level

func speed_multiplier_value() -> float:
	return lerpf(1.0, speed_multiplier, _level)

func acceleration_multiplier_value() -> float:
	return lerpf(1.0, acceleration_multiplier, _level)

func charge_ratio() -> float:
	return 0.0 if max_charge <= 0.0 else clampf(current_charge / max_charge, 0.0, 1.0)

func reset() -> void:
	var was_active := _active
	_active = false
	_held = false
	_level = 0.0
	_burst_left = 0.0
	_regen_wait = 0.0
	current_charge = initial_charge
	if was_active:
		deactivated.emit()
	_emit_charge(true)
