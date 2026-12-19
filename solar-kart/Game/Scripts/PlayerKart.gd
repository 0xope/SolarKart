class_name PlayerKart
extends CharacterBody3D

@export var max_forward_speed := 36.0
@export var max_reverse_speed := 10.0
@export var acceleration := 13.0
@export var launch_boost_factor := 1.18
@export var launch_boost_threshold := 8.5
@export var brake_deceleration := 24.0
@export var coast_deceleration := 4.5
@export var reverse_acceleration := 12.0
@export var reverse_engage_speed := 0.5

@export var turn_rate := 2.6
@export var steering_full_speed := 14.0
@export var steering_min_factor := 0.42
@export var lateral_grip := 18.0
@export var max_lateral_slip := 3.5
@export var turn_drag := 0.35
@export var sharp_steer_threshold := 0.88

@export var suspension_spring_stiffness := 20.0
@export var suspension_damping := 8.5
@export var max_body_pitch := 0.09
@export var max_body_roll := 0.13

@export var collision_speed_loss := 0.35
@export var collision_reference_speed := 18.0

@export var off_road_speed_multiplier := 0.91   # top speed when fully off the road (was 0.48)
@export var off_road_drag := 0.63                # extra slowdown when fully off the road (was 5.0)
@export var road_edge_margin := 0.35
## Running wide at the very edge of the track is free: no slowdown for this many
## metres past the curb, then the off-road penalty builds up over off_road_full_depth.
@export var off_road_grace := 2.5
@export var off_road_full_depth := 8.0
## How fast the speed cap follows the surface (per second): the slowdown eases in
## over about a second instead of hitting at once.
@export var off_road_blend_rate := 0.15
## Above the (lower) off-road cap the kart slows at most this fast (m/s per s).
@export var off_road_ease := 1.5
@export var road_data_path := "res://Game/Assets/enviroment/Tracks/KartRing/KartRing.json"
@export var road_reference_path: NodePath
@export var road_width := 8.0
@export var ground_height := 0.0

@export_group("Feel")
@export var steer_response := 9.0     # how fast steering ramps in (higher = snappier)
@export var steer_return := 14.0      # how fast steering re-centres

@export_group("Drift (realistic)")
@export var drift_min_speed := 13.0
@export var slide_grip_throttle := 2.6   # rear grip while sliding on throttle (lower = longer slides)
@export var slide_grip_coast := 6.5      # lift off the gas -> tyres bite, car straightens
@export var handbrake_grip := 1.4        # rear grip with the handbrake held
@export var handbrake_decel := 9.0
@export var slide_turn_mult := 1.5       # steering authority while sideways
@export var throttle_oversteer := 1.1    # throttle swings the tail further out
@export var yaw_response := 6.0          # rotational inertia (lower = heavier car)
@export var slide_scrub := 2.5           # speed lost while sideways
@export var max_slip_angle := 1.05       # ~60 deg before the car resists spinning
@export var drift_tier_times := PackedFloat32Array([0.9, 1.9, 3.0])   # blue / orange / purple sparks
@export var drift_boost_times := PackedFloat32Array([0.5, 0.9, 1.4])  # mini-turbo length per tier
@export var drift_boost_mult := 1.18

@export_group("Coins")
@export var coin_speed_bonus := 0.012    # +1.2% top speed per coin
@export var max_coin_bonus := 10

var _raw_steer := 0.0
var _drifting := false
var _drift_dir := 0.0
var _drift_time := 0.0
var _drift_tier := 0
var _mt_time := 0.0
var _spark_timer := 0.0
var _body_yaw := 0.0
var _model_node: Node3D
var _mt_tier := 0
var _track_path: Node
var _track_path_checked := false
var _yaw_rate := 0.0
var _slide_exit := 0.0
var _brake_window := 0.0
var _coin_bonus := 0

@onready var nitro: NitroController = $NitroController

var _road_surface := RoadSurface.new()
var _road_reference: Node3D
var _spawn_transform: Transform3D
var _forward_speed := 0.0
var _lateral_speed := 0.0
var _steer_input := 0.0
var _throttle_input := 0.0
var _surface_speed_multiplier := 1.0
var _is_on_road := true
var _offroad_depth := 0.0             # 0 = on road / in the grace zone .. 1 = fully off
var _intended_velocity := Vector3.ZERO
var _controls_enabled := true
var _respawn_cooldown := 0.0

# Chassis Suspension simulation
var _body_pitch := 0.0
var _body_pitch_velocity := 0.0
var _body_roll := 0.0
var _body_roll_velocity := 0.0
var _suspension_time := 0.0
var _bounce_offset := 0.0

# Visual feedback nodes
var _wheel_fl: Node3D
var _wheel_fr: Node3D
var _spin_fl: Node3D
var _spin_fr: Node3D
var _spin_rl: Node3D
var _spin_rr: Node3D
var _body_node: Node3D
var _wheel_spin_angle := 0.0
var _tire_smoke_timer := 0.0

var audio_manager: Node

# Track hazards (HazardZone sets these while the kart is on a patch)
var hazard_speed_mult := 1.0
var hazard_grip_mult := 1.0
var _hazard_popup_cd := 0.0
## Crashes this session (walls, karts, obstacles) - Free Race "CLEAN RACE" challenge.
var wall_hits := 0
var _last_crash_ms := -10000
var _last_rumble_ms := -10000
var _scraping := 0.0

@export_group("Kart contact")
## Contact shape vs other karts (sum of both karts' half sizes, slightly
## bigger than the physics box so touching always registers).
@export var contact_half_width := 2.0
@export var contact_half_length := 4.7
## Share of the closing speed that is bounced away on a hit (0..1).
@export var bump_bounce := 0.55
## Spin kick on side hits (radians at full force).
@export var bump_spin := 0.12
var _bump_cd := {}               # bot id -> msec of last bump feedback
var _others: Array = []          # other karts (bots / online players), refreshed every 0.5 s
var _others_cd := 0.0

@export_group("Surface")
## Whole-track grip (Frost Peak's packed snow is < 1.0). Ice patches stack on top.
@export var track_grip := 1.0
## Ice: how fast the travel direction swings back to the nose (per second).
@export var ice_recovery := 7.0
## Ice: steering takes this long to bite (lower = heavier, more slide).
@export var ice_yaw_response := 0.4
## Ice: share of engine / brake force that still reaches the road.
@export var ice_traction := 0.55

# Cosmetic loadout (set up from the Garage in _apply_loadout)
var _trail: Node3D        # CosmeticTrail.gd (light ribbons)
var _horn_id := ""
var _horn_ready_at := 0.0
var _horn: AudioStreamPlayer3D

func _ready() -> void:
	_spawn_transform = global_transform
	_road_surface.load_from_json(road_data_path, road_width)
	if road_reference_path != NodePath(""):
		_road_reference = get_node_or_null(road_reference_path) as Node3D
	if _road_reference == null and get_parent() != null:
		_road_reference = get_parent().get_node_or_null("KartRing") as Node3D

	if nitro == null:
		nitro = get_node_or_null("NitroController") as NitroController

	if nitro != null:
		if not nitro.activated.is_connected(_on_nitro_activated):
			nitro.activated.connect(_on_nitro_activated)
		if not nitro.deactivated.is_connected(_on_nitro_deactivated):
			nitro.deactivated.connect(_on_nitro_deactivated)

	_apply_loadout()
	_cache_visual_nodes()
	_build_fx_particles()
	_model_node = get_node_or_null("KartModel") as Node3D
	_ensure_drift_action()
	GameSettings.ensure_loaded()
	GameSettings.apply_scene(get_tree().root)
	PerfGuard.attach(get_tree().current_scene)   # quality AUTO: keeps the FPS up

## Builds the kart the player equipped in the Garage: chassis, paint, trail,
## underglow, horn + the garage upgrades. Skins / trails / glows / horns are
## cosmetic; shop karts drive like Red Fury. Sand Hopper is a free sidegrade in
## Free Race only (grippier, lower top speed).
func _apply_loadout() -> void:
	PlayerData.ensure_loaded()
	var lo := PlayerData.equipped
	var kart_id := str(lo.get("kart", "red_fury"))
	var model := KartStyler.swap_model(self, kart_id)
	if model != null:
		KartStyler.apply_paint(model, KartStyler.paint_for(lo))
	# Online races: same handling for everyone (looks stay, stats don't change).
	if KartStyler.chassis_for(kart_id) == "sand_hopper" and not GameSession.online:
		max_forward_speed *= 0.95
		acceleration *= 1.06
		turn_rate *= 1.12
		lateral_grip *= 1.06
	_apply_upgrades(kart_id)
	_trail = KartStyler.make_trail(str(lo.get("trail", "")))
	if _trail != null:
		_trail.position = Vector3(0, 0.3, KartStyler.rear_z(kart_id))
		_trail.set("emitting", false)
		add_child(_trail)
	var glow := KartStyler.make_glow(str(lo.get("glow", "")))
	if glow != null:
		add_child(glow)
	_horn = AudioStreamPlayer3D.new()
	_horn.name = "Horn"
	_horn_id = str(lo.get("horn", "horn_classic"))
	_horn.stream = KartStyler.horn_for(_horn_id)
	_horn.unit_size = 14.0
	_horn.bus = &"SFX"
	add_child(_horn)
	if not InputMap.has_action("horn"):
		InputMap.add_action("horn", 0.5)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_H
		InputMap.action_add_event("horn", key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_Y
		InputMap.action_add_event("horn", pad)

## Garage upgrades (all races, online included): +% per level from PlayerData.
func _apply_upgrades(kart_id: String) -> void:
	max_forward_speed *= 1.0 + PlayerData.upgrade_bonus(kart_id, 0)
	acceleration *= 1.0 + PlayerData.upgrade_bonus(kart_id, 1)
	var handling := PlayerData.upgrade_bonus(kart_id, 3)
	turn_rate *= 1.0 + handling
	lateral_grip *= 1.0 + handling
	if nitro != null:
		var n := PlayerData.upgrade_bonus(kart_id, 2)
		nitro.drain_rate *= maxf(0.4, 1.0 - n)   # boost lasts longer
		nitro.regen_rate *= 1.0 + n               # and refills faster

func _cache_visual_nodes() -> void:
	_wheel_fl = find_child("Wheel_FL", true, false) as Node3D
	_wheel_fr = find_child("Wheel_FR", true, false) as Node3D
	_spin_fl = find_child("Wheel_FL_Spin", true, false) as Node3D
	_spin_fr = find_child("Wheel_FR_Spin", true, false) as Node3D
	_spin_rl = find_child("Wheel_RL_Spin", true, false) as Node3D
	_spin_rr = find_child("Wheel_RR_Spin", true, false) as Node3D
	_body_node = find_child("Body", true, false) as Node3D

func _physics_process(delta: float) -> void:
	_hazard_popup_cd = maxf(0.0, _hazard_popup_cd - delta)
	if _trail != null:
		_trail.set("emitting", absf(_forward_speed) > 7.0)
	if _horn != null and _controls_enabled and Input.is_action_just_pressed("horn"):
		_horn.play()
		var now := Time.get_ticks_msec() * 0.001
		if now >= _horn_ready_at:      # neon sound rings, at most twice a second
			_horn_ready_at = now + 0.5
			KartStyler.horn_rings(self, _horn_id)
	if _respawn_cooldown > 0.0:
		_respawn_cooldown = maxf(0.0, _respawn_cooldown - delta)
		if _respawn_cooldown == 0.0:
			_controls_enabled = true

	if not _controls_enabled:
		Haptics.clear_layers()
		_apply_locked_controls(delta)
		if nitro != null:
			nitro.set_held(false, 0.0)
			nitro.update(delta)
		_update_suspension(delta, 0.0, 0.0)
		_animate_wheels(delta)
		_update_audio(0.0)
		return

	_update_road_surface()
	_read_inputs(delta)
	_update_drift(delta)
	_update_steering_rotation(delta)
	_update_speed(delta)
	_update_nitro(delta)
	_apply_velocity(delta)
	_move_kart(delta)
	_update_kart_contacts(delta)
	_update_suspension(delta, _throttle_input, _steer_input)
	_animate_wheels(delta)
	_update_tire_effects(delta)
	_update_audio(_throttle_input)
	_update_rumble(delta)

func _apply_locked_controls(delta: float) -> void:
	_forward_speed = move_toward(_forward_speed, 0.0, coast_deceleration * 3.0 * delta)
	_lateral_speed = move_toward(_lateral_speed, 0.0, lateral_grip * delta)
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	velocity = forward * _forward_speed + right * _lateral_speed

	if global_position.y > ground_height:
		velocity.y -= 25.0 * delta
		global_position.y = maxf(ground_height, global_position.y + velocity.y * delta)
	else:
		velocity.y = 0.0
		global_position.y = ground_height

	move_and_slide()

func _update_road_surface() -> void:
	if not _track_path_checked:
		_track_path_checked = true
		_track_path = get_tree().root.find_child("TrackPath", true, false)
	var info: Dictionary
	var edge := 0.0
	if _track_path != null and _track_path.has_method("road_info"):
		info = _track_path.road_info(global_position)      # asphalt + curbs count as road
	else:
		var query_position := global_position
		if _road_reference != null:
			query_position = _road_reference.to_local(global_position)
		info = _road_surface.road_info(query_position)
		edge = road_edge_margin
	# How far past the road edge (after the grace zone) we are, 0..1.
	var past := float(info["distance"]) - float(info["half_width"]) - edge - off_road_grace
	_offroad_depth = 0.0 if bool(info["on_road"]) else clampf(past / maxf(off_road_full_depth, 0.01), 0.0, 1.0)
	_is_on_road = _offroad_depth <= 0.0
	var target := lerpf(1.0, off_road_speed_multiplier, _offroad_depth)
	_surface_speed_multiplier = move_toward(_surface_speed_multiplier, target, off_road_blend_rate * get_physics_process_delta_time())

func _read_inputs(delta: float) -> void:
	_raw_steer = clampf(
		Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left"),
		-1.0,
		1.0
	)
	# Smooth steering ramp: feels analog even on keyboard.
	var rate := steer_return if absf(_raw_steer) < 0.01 else steer_response
	_steer_input = move_toward(_steer_input, _raw_steer, rate * delta)
	var accel := Input.get_action_strength("accelerate")
	var brk := Input.get_action_strength("brake")
	_throttle_input = accel - brk

func _update_steering_rotation(delta: float) -> void:
	if _drifting:
		# Sliding: the car rotates with inertia while its velocity keeps going
		# the way it was travelling -> real oversteer / countersteer feel.
		var throttle := clampf(_throttle_input, 0.0, 1.0)
		var tail := clampf(absf(_lateral_speed) / 6.0, 0.0, 1.0)
		var target := -_steer_input * turn_rate * slide_turn_mult
		target += signf(_lateral_speed) * throttle_oversteer * throttle * tail
		var slip_angle := atan2(absf(_lateral_speed), maxf(absf(_forward_speed), 0.1))
		if slip_angle > max_slip_angle:
			target -= signf(_lateral_speed) * (slip_angle - max_slip_angle) * 6.0   # resist spinning out
		_yaw_rate = move_toward(_yaw_rate, target, yaw_response * turn_rate * delta)
		_rotate_keep_velocity(_yaw_rate * delta)
		return
	if absf(_forward_speed) < 0.3:
		_yaw_rate = 0.0
		return
	var speed_ratio := clampf(absf(_forward_speed) / steering_full_speed, 0.0, 1.0)
	var speed_factor := lerpf(1.0, steering_min_factor, speed_ratio * 0.75)
	var ice := _ice_amount()
	if ice > 0.0 and absf(_forward_speed) > 4.0:
		# Ice: the nose turns with inertia, but the kart keeps travelling the way it
		# was going -> a real slide you have to catch with countersteer.
		var target := -_steer_input * turn_rate * speed_factor * lerpf(1.0, 0.85, ice)
		var resp := yaw_response * turn_rate * lerpf(1.0, ice_yaw_response, ice)
		_yaw_rate = move_toward(_yaw_rate, target, resp * delta)
		_rotate_keep_velocity(_yaw_rate * delta)
		return
	_yaw_rate = -_steer_input * turn_rate * speed_factor
	rotate_y(_yaw_rate * delta)

## 0 = normal road, 1 = sheet ice. Only ice patches count (not track_grip).
func _ice_amount() -> float:
	return clampf((1.0 - hazard_grip_mult) / 0.7, 0.0, 1.0)

## Rotate the car but keep its world velocity (that's what makes it slide).
func _rotate_keep_velocity(angle: float) -> void:
	var v := -global_transform.basis.z * _forward_speed + global_transform.basis.x * _lateral_speed
	rotate_y(angle)
	_forward_speed = v.dot(-global_transform.basis.z)
	_lateral_speed = v.dot(global_transform.basis.x)

func _update_speed(delta: float) -> void:
	var accelerating := Input.is_action_pressed("accelerate")
	# While sliding, brake + gas together is a power-slide, not a stop.
	var braking := Input.is_action_pressed("brake") and not (_drifting and accelerating)
	# On ice the tyres spin / lock: less drive and less stopping power.
	var traction := lerpf(1.0, ice_traction, _ice_amount())

	if braking:
		if _forward_speed > reverse_engage_speed:
			_forward_speed = move_toward(_forward_speed, 0.0, brake_deceleration * traction * delta)
		else:
			_forward_speed = move_toward(_forward_speed, -max_reverse_speed, reverse_acceleration * traction * delta)
	elif accelerating:
		var effective_max := _effective_max_speed()
		var current_speed_ratio := clampf(maxf(0.0, _forward_speed) / max_forward_speed, 0.0, 1.0)
		var torque_multiplier := 1.0
		if _forward_speed < launch_boost_threshold:
			torque_multiplier = lerpf(launch_boost_factor, 1.0, _forward_speed / launch_boost_threshold)
		var top_end_taper := clampf(1.0 - pow(current_speed_ratio, 2.5), 0.15, 1.0)
		var rate := acceleration * torque_multiplier * top_end_taper * _nitro_acceleration_multiplier() * traction
		if _forward_speed > effective_max:
			rate = minf(rate, off_road_ease)    # over the off-road cap: ease down, don't brake
		_forward_speed = move_toward(_forward_speed, effective_max, rate * delta)
	else:
		_forward_speed = move_toward(_forward_speed, 0.0, coast_deceleration * delta)
		_forward_speed *= (1.0 - 0.08 * delta)

	if _drifting:
		if Input.is_action_pressed("drift"):
			_forward_speed = move_toward(_forward_speed, 0.0, handbrake_decel * delta)
		var sideways := clampf(absf(_lateral_speed) / 8.0, 0.0, 1.0)
		_forward_speed = move_toward(_forward_speed, 0.0, slide_scrub * sideways * delta)
	if _offroad_depth > 0.0:
		_forward_speed = move_toward(_forward_speed, 0.0, off_road_drag * _offroad_depth * delta)
	if hazard_speed_mult < 1.0 and _forward_speed > max_forward_speed * hazard_speed_mult:
		# sand / lava bite: pull the kart down to the patch's speed cap
		_forward_speed = move_toward(_forward_speed, max_forward_speed * hazard_speed_mult, off_road_drag * 3.0 * delta)
	if not _drifting and absf(_steer_input) > sharp_steer_threshold and absf(_forward_speed) > steering_full_speed * 0.5:
		_forward_speed = move_toward(_forward_speed, 0.0, turn_drag * delta)

func _update_nitro(delta: float) -> void:
	if nitro == null:
		return
	# Hold-to-boost: the controller ramps power in/out and drains the bar.
	nitro.set_held(Input.is_action_pressed("nitro"), _forward_speed)
	nitro.update(delta)

func _apply_velocity(delta: float) -> void:
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x

	var target_slip := 0.0
	var grip := lateral_grip
	var slip_ratio := clampf(absf(_forward_speed) / max_forward_speed, 0.0, 1.0)
	if _drifting:
		# Rear tyres have lost traction: very low grip, sideways speed lingers.
		if Input.is_action_pressed("drift"):
			grip = handbrake_grip
		elif _throttle_input > 0.2:
			grip = slide_grip_throttle
		else:
			grip = slide_grip_coast
		var cap := absf(_forward_speed) * 1.4 + 2.0
		_lateral_speed = clampf(_lateral_speed, -cap, cap)
	elif absf(_steer_input) > 0.1 and absf(_forward_speed) > 10.0:
		target_slip = -_steer_input * max_lateral_slip * slip_ratio
	grip *= track_grip
	var ice := _ice_amount()
	if ice > 0.0 and not _drifting:
		# The travel direction swings back toward the nose (speed is mostly kept,
		# ice has little friction); only a little speed scrubs off while sideways.
		if _forward_speed > 4.0:
			var k := ice_recovery * lerpf(1.0, 0.5, ice) * track_grip
			var v_mag := Vector2(_forward_speed, _lateral_speed).length()
			var slip := clampf(atan2(_lateral_speed, _forward_speed), -max_slip_angle, max_slip_angle)
			slip *= exp(-k * delta)
			v_mag = move_toward(v_mag, 0.0, slide_scrub * 2.0 * absf(sin(slip)) * delta)
			_forward_speed = v_mag * cos(slip)
			_lateral_speed = v_mag * sin(slip)
		else:
			_lateral_speed = move_toward(_lateral_speed, 0.0, grip * hazard_grip_mult * delta)
	else:
		if hazard_grip_mult < 1.0:
			grip *= hazard_grip_mult
		_lateral_speed = move_toward(_lateral_speed, target_slip, grip * delta)

	if global_position.y < ground_height - 0.2:
		velocity.y -= 25.0 * delta
		global_position.y += velocity.y * delta
	else:
		velocity.y = 0.0
		global_position.y = ground_height

	velocity.x = forward.x * _forward_speed + right.x * _lateral_speed
	velocity.z = forward.z * _forward_speed + right.z * _lateral_speed
	_intended_velocity = velocity

func _move_kart(delta: float) -> void:
	move_and_slide()

	_scraping = maxf(0.0, _scraping - delta * 6.0)
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().y > 0.7:
			continue                      # the ground, not a hit
		var impact_speed := maxf(0.0, -_intended_velocity.dot(collision.get_normal()))
		var impact := clampf(impact_speed / collision_reference_speed, 0.0, 1.0)
		var loss := collision_speed_loss * impact
		# Rumble: a real hit thuds (scaled by how hard), sliding along a wall grinds.
		var other := collision.get_collider()
		if impact > 0.08 and Time.get_ticks_msec() - _last_rumble_ms > 140:
			_last_rumble_ms = Time.get_ticks_msec()
			_burst_hit(collision.get_position(), collision.get_normal(), impact)
			if other is Node and (other as Node).is_in_group("racer"):
				Haptics.bump(impact)
			else:
				Haptics.impact(impact)
		elif absf(_forward_speed) > 6.0:
			_scraping = 1.0
		if impact > 0.35 and Time.get_ticks_msec() - _last_crash_ms > 600:
			_last_crash_ms = Time.get_ticks_msec()
			wall_hits += 1
		_forward_speed *= (1.0 - loss)
		_lateral_speed *= (1.0 - loss * 0.5)

func _update_suspension(delta: float, throttle: float, steer: float) -> void:
	if _body_node == null:
		return

	# Target Pitch: Squat on launch/accel, Dive on heavy braking
	# In Body (child of 90-deg rotated model), pitch rotates around local Z axis
	var target_pitch := 0.0
	if throttle > 0.1:
		target_pitch = max_body_pitch * clampf(throttle, 0.0, 1.0)
		if is_nitro_active():
			target_pitch *= 1.45 # Extra punchy squat on boost!
	elif throttle < -0.1:
		target_pitch = -max_body_pitch * 1.15 * clampf(-throttle, 0.0, 1.0)

	# Harmonic Spring Pitch
	var pitch_force := (target_pitch - _body_pitch) * suspension_spring_stiffness
	_body_pitch_velocity += pitch_force * delta
	_body_pitch_velocity *= exp(-suspension_damping * delta)
	_body_pitch += _body_pitch_velocity * delta

	# Target Roll: Chassis rolls with cornering force
	# In Body, roll rotates around local X axis
	var speed_factor := clampf(absf(_forward_speed) / 18.0, 0.0, 1.0)
	var target_roll := -steer * max_body_roll * speed_factor

	# Harmonic Spring Roll
	var roll_force := (target_roll - _body_roll) * suspension_spring_stiffness
	_body_roll_velocity += roll_force * delta
	_body_roll_velocity *= exp(-suspension_damping * delta)
	_body_roll += _body_roll_velocity * delta

	# Road Micro-vibrations & Buggy Terrain Bounce
	_suspension_time += delta * (22.0 + absf(_forward_speed) * 0.5)
	var bounce_amplitude := 0.012 if _is_on_road else 0.038
	_bounce_offset = sin(_suspension_time) * bounce_amplitude * speed_factor

	# Apply to visual chassis node
	# X is roll (tilting left/right), Z is pitch (tilting front/back)
	_body_node.rotation.x = _body_roll
	_body_node.rotation.z = _body_pitch
	_body_node.position.y = _bounce_offset

func _animate_wheels(delta: float) -> void:
	var steer_target := -_steer_input * deg_to_rad(24.0)
	if _wheel_fl:
		_wheel_fl.rotation.y = lerpf(_wheel_fl.rotation.y, steer_target, 16.0 * delta)
	if _wheel_fr:
		_wheel_fr.rotation.y = lerpf(_wheel_fr.rotation.y, steer_target, 16.0 * delta)

	# Dynamic Wheel Camber on hard cornering
	var camber_tilt := -_steer_input * 0.04
	if _wheel_fl:
		_wheel_fl.rotation.x = camber_tilt
	if _wheel_fr:
		_wheel_fr.rotation.x = camber_tilt

	# Rolling wheel spin
	var spin_rate := (_forward_speed / 0.35) * delta
	_wheel_spin_angle += spin_rate
	for spin_node in [_spin_fl, _spin_fr, _spin_rl, _spin_rr]:
		if spin_node:
			spin_node.rotation.z = _wheel_spin_angle

func _update_tire_effects(delta: float) -> void:
	# Tire smoke / screech intensity during burnout or hard slip
	var slip_intensity := absf(_lateral_speed) / max_lateral_slip
	var burnout_intensity := 0.0
	if Input.is_action_pressed("accelerate") and absf(_forward_speed) < 6.0:
		burnout_intensity = 0.6

	var total_skid := maxf(slip_intensity, burnout_intensity)
	if audio_manager != null and audio_manager.has_method("set_tire_skid"):
		audio_manager.set_tire_skid(total_skid)

	# Visual tire dust/smoke puffs
	if _ice_amount() > 0.0 and absf(_lateral_speed) > 1.0:
		total_skid = maxf(total_skid, 0.6)   # ice spray + squeal while sliding
	var dusty := total_skid > 0.45 or not _is_on_road
	if _dust != null:
		if dusty:
			var col := Color(0.85, 0.82, 0.75, 0.45) if _is_on_road else Color(0.65, 0.50, 0.32, 0.6)
			if _ice_amount() > 0.0 or track_grip < 0.95:
				col = Color(0.92, 0.97, 1.0, 0.7)   # snow / ice spray
			_dust.color = col
		_dust.emitting = dusty

# Effect meshes shared by every puff / spark (they used to be rebuilt each time).
static var _fx_puff: BoxMesh           # blocky dust, like everything else on the track
static var _fx_box: BoxMesh

static func _fx_meshes() -> void:
	if _fx_puff == null:
		_fx_puff = BoxMesh.new()
		_fx_puff.size = Vector3(0.32, 0.32, 0.32)
		_fx_box = BoxMesh.new()
		_fx_box.size = Vector3(0.14, 0.14, 0.14)

## Tyre dust and drift sparks: two particle emitters per kart, built once.
## (They used to spawn up to ~75 nodes + materials a second while drifting,
## each its own draw call - heavy on phones and in the browser.) Same look:
## dust puffs grow x1.8 and fade in 0.25 s, sparks fly up/back and fade in 0.22 s.
var _dust: CPUParticles3D
var _sparks_fx: CPUParticles3D
var _hit_fx: CPUParticles3D
var _spark_scale_tier := -1

func _build_fx_particles() -> void:
	_fx_meshes()
	var low := GameSettings.level() == 0
	_dust = _fx_emitter(_fx_puff, 3 if low else 6, 0.25,
		PackedVector3Array([Vector3(-0.8, 0.15, -1.3), Vector3(0.8, 0.15, -1.3)]))
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 1.0 / 1.8))
	grow.add_point(Vector2(1.0, 1.0))
	_dust.scale_amount_min = 1.8
	_dust.scale_amount_max = 1.8
	_dust.scale_amount_curve = grow
	_sparks_fx = _fx_emitter(_fx_box, 6 if low else 12, 0.22,
		PackedVector3Array([Vector3(-0.8, 0.25, 1.5), Vector3(0.8, 0.25, 1.5)]))
	_hit_fx = _fx_emitter(_fx_box, 6 if low else 14, 0.38, PackedVector3Array([Vector3.ZERO]))
	_hit_fx.one_shot = true
	_hit_fx.explosiveness = 1.0
	_hit_fx.spread = 55.0
	_hit_fx.gravity = Vector3(0.0, -14.0, 0.0)
	_hit_fx.top_level = true
	_sparks_fx.direction = Vector3(0.0, 0.66, 0.75)
	_sparks_fx.spread = 35.0
	_sparks_fx.initial_velocity_min = 4.0
	_sparks_fx.initial_velocity_max = 5.5

## Sent with every visible hit, for map effects (Ice Peak's snow burst). Nothing listens on other maps.
signal wall_hit(at: Vector3, normal: Vector3, impact: float)

## Wall / kart hit: one short burst of block chips at the contact point. Visual only.
func _burst_hit(at: Vector3, normal: Vector3, impact: float) -> void:
	wall_hit.emit(at, normal, impact)
	if _hit_fx == null:
		return
	_hit_fx.global_position = at + Vector3.UP * 0.45
	_hit_fx.direction = (normal + Vector3.UP * 0.7).normalized()
	_hit_fx.initial_velocity_min = 3.0 + 4.0 * impact
	_hit_fx.initial_velocity_max = 6.0 + 7.0 * impact
	_hit_fx.color = Color(1.0, 0.86, 0.42)
	_hit_fx.restart()

func _fx_emitter(mesh: PrimitiveMesh, amount: int, life: float, points: PackedVector3Array) -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var m := mesh.duplicate() as PrimitiveMesh
	m.material = mat
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var p := CPUParticles3D.new()
	p.mesh = m
	p.amount = amount
	p.lifetime = life
	p.local_coords = false             # puffs stay where they were made, like before
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = points
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.0
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func _update_audio(throttle: float) -> void:
	if audio_manager == null or not audio_manager.has_method("set_engine_state"):
		return
	var speed_ratio := clampf(absf(_forward_speed) / max_forward_speed, 0.0, 1.3)
	audio_manager.set_engine_state(speed_ratio, maxf(0.0, throttle))
	if audio_manager.has_method("set_boost_level"):
		audio_manager.set_boost_level(boost_level())

func apply_obstacle_impact(speed_loss_ratio: float, knockback_impulse: Vector3) -> void:
	wall_hits += 1
	Haptics.obstacle(0.35 + speed_loss_ratio * 1.6)
	_forward_speed *= clampf(1.0 - speed_loss_ratio, 0.0, 1.0)
	_lateral_speed *= 0.5
	velocity += knockback_impulse
	_body_pitch_velocity += 1.5 * speed_loss_ratio
	if audio_manager != null and audio_manager.has_method("play_impact"):
		audio_manager.play_impact(speed_loss_ratio > 0.3)

func respawn_at(target_transform: Transform3D) -> void:
	Haptics.clear_layers()
	Haptics.play("respawn")
	_controls_enabled = false
	_respawn_cooldown = 0.45
	global_transform.basis = target_transform.basis
	var spawn_pos := target_transform.origin
	spawn_pos.y = ground_height + 0.65 # Hover drop for suspension landing bounce
	global_position = spawn_pos
	velocity = Vector3.ZERO
	_forward_speed = 0.0
	_lateral_speed = 0.0
	_intended_velocity = Vector3.ZERO
	_body_pitch = 0.0
	_body_pitch_velocity = 0.0
	_body_roll = 0.0
	_body_roll_velocity = 0.0
	if nitro != null and nitro.is_active():
		nitro.reset()
	reset_physics_interpolation()
	_cancel_drift()

	_spawn_respawn_vfx(target_transform.origin)

func _spawn_respawn_vfx(ground_pos: Vector3) -> void:
	# 1. Holographic Quantum Landing Ring on track surface
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.3
	torus.outer_radius = 1.7
	torus.rings = 20
	torus.ring_segments = 8

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.1, 0.9, 1.0, 0.85)

	ring.mesh = torus
	ring.material_override = mat
	ring.rotation_degrees = Vector3(90, 0, 0)
	get_parent().add_child(ring)
	ring.global_position = Vector3(ground_pos.x, ground_height + 0.04, ground_pos.z)

	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3(2.2, 2.2, 2.2), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tween.tween_callback(ring.queue_free)

	# 2. Cyan Energy Spark Dispersal
	for i in range(12):
		var angle := randf() * TAU
		var offset := Vector3(cos(angle) * 1.0, 0.1, sin(angle) * 1.0)
		_fx_meshes()
		var spark := MeshInstance3D.new()
		var box := _fx_box
		spark.scale = Vector3.ONE * 0.57          # 0.08 m
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		spark_mat.albedo_color = Color(0.3, 0.95, 1.0, 0.9)
		spark.mesh = box
		spark.material_override = spark_mat
		get_parent().add_child(spark)
		spark.global_position = ground_pos + offset

		var s_tween := spark.create_tween()
		var target_pos := spark.global_position + Vector3(cos(angle) * 1.8, randf_range(0.4, 1.1), sin(angle) * 1.8)
		s_tween.tween_property(spark, "global_position", target_pos, 0.4)
		s_tween.parallel().tween_property(spark_mat, "albedo_color:a", 0.0, 0.4)
		s_tween.tween_callback(spark.queue_free)

func reset_to_transform(t: Transform3D) -> void:
	_coin_bonus = 0
	global_transform = t
	global_position.y = ground_height
	velocity = Vector3.ZERO
	_forward_speed = 0.0
	_lateral_speed = 0.0
	_intended_velocity = Vector3.ZERO
	_body_pitch = 0.0
	_body_pitch_velocity = 0.0
	_body_roll = 0.0
	_body_roll_velocity = 0.0
	if nitro != null:
		nitro.reset()
	reset_physics_interpolation()
	_cancel_drift()

func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if not enabled:
		_cancel_drift()
	if not enabled:
		_forward_speed = 0.0
		_lateral_speed = 0.0
		velocity = Vector3.ZERO

func _effective_max_speed() -> float:
	var n_mult := nitro.speed_multiplier_value() if nitro != null else 1.0
	if _mt_time > 0.0:
		n_mult = maxf(n_mult, drift_boost_mult)
	var coin_mult := 1.0 + coin_speed_bonus * float(_coin_bonus)
	return max_forward_speed * _surface_speed_multiplier * n_mult * coin_mult * hazard_speed_mult

func _nitro_acceleration_multiplier() -> float:
	var m := nitro.acceleration_multiplier_value() if nitro != null else 1.0
	if _mt_time > 0.0:
		m = maxf(m, 1.8)
	return m

func _on_nitro_activated() -> void:
	Haptics.play("boost")
	_body_pitch_velocity -= 1.8 # Dramatic backward kick on boost
	_shake_camera(0.35)
	if audio_manager != null and audio_manager.has_method("play_nitro"):
		audio_manager.play_nitro()

func _on_nitro_deactivated() -> void:
	if audio_manager != null and audio_manager.has_method("stop_nitro"):
		audio_manager.stop_nitro()

func is_on_road() -> bool:
	return _is_on_road

func forward_speed() -> float:
	return _forward_speed

func is_nitro_active() -> bool:
	return (nitro != null and nitro.is_active()) or _mt_time > 0.0

# ------------------------------------------------------------------ drift

func _ensure_drift_action() -> void:
	if InputMap.has_action("drift"):
		return
	InputMap.add_action("drift", 0.5)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SHIFT
	InputMap.action_add_event("drift", key)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_RIGHT_SHOULDER
	InputMap.action_add_event("drift", pad)

func _update_drift(delta: float) -> void:
	_mt_time = maxf(0.0, _mt_time - delta)
	var handbrake := Input.is_action_pressed("drift")
	var accel := Input.is_action_pressed("accelerate")
	var brake := Input.is_action_pressed("brake")
	if Input.is_action_just_pressed("brake") and _forward_speed > drift_min_speed:
		_brake_window = 0.45
	_brake_window = maxf(0.0, _brake_window - delta)
	var steering := absf(_raw_steer) > 0.35
	if not _drifting:
		if _forward_speed > drift_min_speed and steering and _is_on_road:
			if handbrake:
				_start_slide(1.25)   # handbrake: tail snaps out
			elif accel and (brake or (_brake_window > 0.0 and Input.is_action_just_pressed("accelerate"))):
				_start_slide(0.9)    # brake-tap / brake+gas: weight-shift slide
		return

	var lat := absf(_lateral_speed)
	if lat > 0.3:
		_drift_dir = signf(_lateral_speed)
	if handbrake or lat > 1.2:
		_slide_exit = 0.0
	else:
		_slide_exit += delta
	if _slide_exit > 0.2 or absf(_forward_speed) < drift_min_speed * 0.5:
		_end_drift()
		return
	# Reward: longer and wider slides charge the mini-turbo faster.
	_drift_time += delta * clampf(lat / 6.0, 0.3, 1.5)
	var tier := 0
	for i in drift_tier_times.size():
		if _drift_time >= drift_tier_times[i]:
			tier = i + 1
	if tier != _drift_tier and tier > _drift_tier:
		Haptics.play("drift_tier", 0.8 + 0.25 * float(tier))
	if tier != _drift_tier:
		_drift_tier = tier
		if audio_manager != null and audio_manager.has_method("play_ui_click"):
			audio_manager.play_ui_click()
	_update_drift_sparks(lat > 2.0)

func _start_slide(kick: float) -> void:
	_drifting = true
	_drift_time = 0.0
	_drift_tier = 0
	_slide_exit = 0.0
	_drift_dir = -signf(_raw_steer)
	_yaw_rate = -signf(_raw_steer) * turn_rate * kick
	_body_pitch_velocity += 0.5

func _end_drift() -> void:
	_update_drift_sparks(false)
	if _drift_tier > 0:
		Haptics.pulse(0.35 + 0.15 * float(_drift_tier), 0.2 + 0.15 * float(_drift_tier), 0.25 + 0.1 * float(_drift_tier), 0.04)
		var idx := mini(_drift_tier, drift_boost_times.size()) - 1
		_mt_time = drift_boost_times[idx]
		_mt_tier = _drift_tier
		if nitro != null:
			nitro.add_charge(6.0 * float(_drift_tier))   # drifting refills nitro
		_shake_camera(0.15 + 0.08 * float(_drift_tier))
		_forward_speed += 2.0 * float(_drift_tier)
		_body_pitch_velocity -= 1.4
		if audio_manager != null and audio_manager.has_method("play_nitro"):
			audio_manager.play_nitro()
	_drifting = false
	_drift_tier = 0
	_drift_time = 0.0

func _cancel_drift() -> void:
	_update_drift_sparks(false)
	_drifting = false
	_drift_tier = 0
	_drift_time = 0.0
	_mt_time = 0.0
	_yaw_rate = 0.0
	_slide_exit = 0.0
	_body_yaw = 0.0
	if _model_node != null:
		_model_node.rotation.y = 0.0

func _drift_color() -> Color:
	match _drift_tier:
		1: return Color(0.3, 0.75, 1.0)
		2: return Color(1.0, 0.6, 0.15)
		3: return Color(0.85, 0.4, 1.0)
	return Color(1.0, 1.0, 0.9)

func _update_drift_sparks(on: bool) -> void:
	if _sparks_fx == null:
		return
	if on:
		_sparks_fx.color = _drift_color()
		if _spark_scale_tier != _drift_tier:
			_spark_scale_tier = _drift_tier
			var sc := 1.0 + 0.35 * float(_drift_tier)
			_sparks_fx.scale_amount_min = sc
			_sparks_fx.scale_amount_max = sc
	_sparks_fx.emitting = on

## HUD helpers
func is_drifting() -> bool:
	return _drifting

func drift_tier() -> int:
	return _drift_tier

func mini_turbo_active() -> bool:
	return _mt_time > 0.0

## Boost strength 0..1 for flames / HUD / camera (nitro or mini-turbo).
func boost_level() -> float:
	var n := nitro.boost_level() if nitro != null else 0.0
	return maxf(n, 1.0 if _mt_time > 0.0 else 0.0)

## Flame tint: cyan for nitro, spark colour for a mini-turbo.
func boost_color() -> Color:
	if nitro != null and nitro.boost_level() > 0.05:
		return Color(0.45, 0.85, 1.0)
	match _mt_tier:
		2: return Color(1.0, 0.6, 0.15)
		3: return Color(0.85, 0.4, 1.0)
	return Color(0.3, 0.75, 1.0)

func _shake_camera(amount: float) -> void:
	GameSettings.vibrate(amount)
	if not GameSettings.camera_shake:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.has_method("apply_shake"):
		cam.apply_shake(amount)

## Boost pad (HazardZone): short mini-turbo burst, same feel as a drift boost.
func apply_boost_pad(seconds := 0.9) -> void:
	Haptics.play("boost_pad")
	_mt_time = maxf(_mt_time, seconds)
	_forward_speed = maxf(_forward_speed, max_forward_speed * 0.9)
	_shake_camera(0.25)
	if audio_manager != null and audio_manager.has_method("play_nitro"):
		audio_manager.play_nitro()

## Called by coin pickups: each coin raises top speed a little (Mario Kart style).
func on_coin_collected() -> void:
	Haptics.play("coin")
	_coin_bonus = mini(_coin_bonus + 1, max_coin_bonus)

## Kart-to-kart contact. The player and bots are on different physics layers
## (so the AI can't get stuck on you), so bumping is handled here: overlap
## test in the kart's own frame, push apart, trade speed, spin on side hits,
## plus rumble / phone buzz / camera shake / sound scaled by the hit.
func _update_kart_contacts(delta: float) -> void:
	var rub := 0.0
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var my_vel := fwd * _forward_speed + right * _lateral_speed
	# Other karts: looked up a few times a second, not every physics step.
	_others_cd -= delta
	if _others_cd <= 0.0:
		_others_cd = 0.5
		_others = get_tree().get_nodes_in_group("bot_kart")
		_others.append_array(get_tree().get_nodes_in_group("remote_kart"))   # online players
	for bot in _others:
		if not is_instance_valid(bot):
			continue
		var b := bot as Node3D
		if b == null or not b.visible:
			continue                                   # knocked out (Elimination)
		var d := b.global_position - global_position
		d.y = 0.0
		var dist := d.length()
		if dist < 0.01 or dist > contact_half_length + 0.5:
			continue
		var lx := d.dot(right) / contact_half_width
		var lz := d.dot(fwd) / contact_half_length
		var k := sqrt(lx * lx + lz * lz)
		if k >= 1.0:
			continue
		var n := d / dist                              # from me towards the bot
		# 1) push apart (split between both karts)
		var pen := dist / maxf(k, 0.05) - dist
		global_position -= n * pen * 0.5
		if b.has_method("nudge"):
			b.call("nudge", n * pen * 0.5)
		# 2) bounce: trade the closing speed
		var other_vel := Vector3.ZERO
		if b is CharacterBody3D:
			other_vel = (b as CharacterBody3D).velocity
		elif b.has_method("net_velocity"):
			other_vel = b.call("net_velocity")
		other_vel.y = 0.0
		var closing := (my_vel - other_vel).dot(n)
		if closing <= 0.5:
			rub = maxf(rub, clampf(absf(_forward_speed) / max_forward_speed, 0.0, 1.0))
			continue
		var dv := n * closing * bump_bounce
		_forward_speed -= dv.dot(fwd)
		_lateral_speed -= dv.dot(right)
		if b.has_method("apply_bump"):
			b.call("apply_bump", dv)
		# 3) side hits twist the kart a little
		var side := absf(lx) / maxf(k, 0.05)
		var force := clampf(closing / 14.0, 0.0, 1.0)
		rotate_y(-signf(lx) * bump_spin * force * side)
		# 4) feedback (once per hit, not every frame while touching)
		var id := b.get_instance_id()
		var now := Time.get_ticks_msec()
		if now - int(_bump_cd.get(id, -10000)) > 220:
			_bump_cd[id] = now
			Haptics.bump(force)
			_shake_camera(0.08 + 0.3 * force)
			_body_roll_velocity += signf(lx) * 1.6 * force
			if audio_manager != null and audio_manager.has_method("play_impact"):
				audio_manager.play_impact(force > 0.6)
			if force > 0.5:
				wall_hits += 1                           # a big hit spoils a CLEAN RACE
	# side-by-side rubbing: a continuous grind instead of machine-gun pulses
	Haptics.layer("rub", 0.3 * rub, 0.12 * rub)

## Continuous rumble under everything: road surface, hazards, drifting,
## nitro and wall scraping. Refreshed every frame, fades out by itself.
func _update_rumble(_delta: float) -> void:
	var spd := clampf(absf(_forward_speed) / max_forward_speed, 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001
	# surface texture
	var sw := 0.0
	var ss := 0.0
	if not _is_on_road:
		sw = 0.22 * spd + 0.06 * spd * sin(t * 37.0)     # gravel / grass chatter
		ss = 0.1 * spd
	if hazard_speed_mult < 1.0:
		if hazard_speed_mult < 0.5:                     # lava: heavy grinding pulse
			sw = maxf(sw, 0.25)
			ss = maxf(ss, 0.25 + 0.15 * (0.5 + 0.5 * sin(t * 9.0)))
		else:                                           # sand: soft drag
			sw = maxf(sw, 0.28 * spd + 0.05)
			ss = maxf(ss, 0.12 * spd)
	if _ice_amount() > 0.0:
		# Ice goes quiet - the sudden smoothness is the cue - with a light hiss when sliding.
		sw = 0.04 + 0.12 * clampf(absf(_lateral_speed) / 6.0, 0.0, 1.0)
		ss = 0.0
	Haptics.layer("surface", sw, ss)
	# drifting: tyre judder that grows with the spark tier
	if _drifting:
		var lat := clampf(absf(_lateral_speed) / 8.0, 0.0, 1.0)
		Haptics.layer("drift", (0.1 + 0.06 * float(_drift_tier)) * lat + 0.03 * sin(t * 50.0), 0.04 * float(_drift_tier))
	else:
		Haptics.layer("drift", 0.0, 0.0)
	# nitro / mini-turbo: high engine buzz
	var boost := boost_level()
	Haptics.layer("boost", 0.16 * boost, 0.05 * boost)
	# grinding along a wall
	Haptics.layer("scrape", 0.32 * _scraping * spd, 0.12 * _scraping * spd)

## HazardZone calls this when the kart drives onto a patch (feedback only).
func on_hazard_enter(kind: int) -> void:
	if _hazard_popup_cd > 0.0:
		return
	_hazard_popup_cd = 4.0
	var hud := get_tree().root.find_child("RaceHUDExtras", true, false)
	var text := ""
	var c := Color.WHITE
	match kind:
		0:
			text = "SAND!"; c = Color(1.0, 0.75, 0.35)
		1:
			text = "ICE!  STEER GENTLY"; c = Color(0.6, 0.9, 1.0)
			_shake_camera(0.1)
		3:
			text = "LAVA!"; c = Color(1.0, 0.4, 0.15)
	if text != "" and hud != null and hud.has_method("_show_popup"):
		hud.call("_show_popup", text, c)
