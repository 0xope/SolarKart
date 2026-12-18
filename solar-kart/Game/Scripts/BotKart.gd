class_name BotKart
extends CharacterBody3D

## Smarter AI opponent.
## - Drives the track's racing line (cuts apexes) instead of the centre.
## - Plans speed ahead: brakes BEFORE corners using a precomputed speed profile.
## - Overtakes: swings out to pass slower karts ahead.
## - Uses nitro on long straights, has a personality, recovers when stuck.
## Sits on collision layer 2 so it never trips the player's checkpoints.

@export var grid_slot := 1
@export var racer_name := ""
@export var max_speed := 34.0
@export var acceleration := 13.0
@export var brake_deceleration := 22.0
@export var turn_rate := 2.7
@export var corner_grip := 26.0          # lateral grip budget -> safe corner speed
@export var aggression := 0.6            # 0..1: overtaking + boost eagerness
@export var lookahead_min := 7.0
@export var lookahead_per_speed := 0.32
@export var max_lane := 4.0              # how far it swings off the line to pass
@export var ground_height := 0.0

var _path := PackedVector3Array()
var _nrm := PackedVector3Array()
var _vprof := PackedFloat32Array()
var _active := false
var _speed := 0.0
var hazard_speed_mult := 1.0     # set by HazardZone (sand / lava)
var hazard_grip_mult := 1.0      # set by HazardZone (ice)
var _idx := 0
var _ahead_idx := 0
var _catchup := 1.0
var _lane := 0.0
var _lane_target := 0.0
var _racers: Array = []
var _boost_time := 0.0
var _boost_cd := 4.0
var _boosts_left := 3
var _stuck_time := 0.0
var _reverse_time := 0.0
var _unstuck_count := 0
var _wobble_t := 0.0
var _noise := 0.2
var _body_yaw := 0.0
var _model: Node3D
var _rng := RandomNumberGenerator.new()
var _engine_audio: AudioStreamPlayer3D
var _audio_tried := false
# Adaptive AI (BotDirector): set through apply_skill()
var _base := {}
var _boosts_max := 3
var _mistake_rate := 0.0
var _mistake_t := 0.0
var _mistake_lane := 0.0
var _mistake_lane_target := 0.0
var _mistake_speed := 1.0
var _launch_delay := 0.0
var _launch_t := 0.0
# Kart contact with the player (PlayerKart._update_kart_contacts)
var _bump_vel := Vector3.ZERO

func _ready() -> void:
	add_to_group("bot_kart")
	add_to_group("racer")
	_rng.randomize()
	_wobble_t = _rng.randf() * TAU
	KartStyler.style_bot(self, _rng)   # may swap the model, so look it up after
	_model = get_node_or_null("KartModel") as Node3D

# ------------------------------------------------------------ public API

func set_path(points: PackedVector3Array) -> void:
	_path = points
	var n := _path.size()
	_nrm = PackedVector3Array()
	for i in n:
		var t := _path[(i + 1) % n] - _path[(i - 1 + n) % n]
		t.y = 0.0
		t = t.normalized() if t.length_squared() > 0.0001 else Vector3(1, 0, 0)
		_nrm.append(Vector3(-t.z, 0.0, t.x))   # right-hand side of travel
	_build_speed_profile()
	_idx = _nearest_index_full()

## Boost pad (HazardZone).
func apply_boost_pad() -> void:
	_boost_time = maxf(_boost_time, 0.8)

## Gives each bot its own driving style (called once by RaceManager).
func apply_personality(index: int) -> void:
	var profiles := [
		{"speed": 1.0, "grip": 1.0, "aggr": 0.75, "noise": 0.15},   # the rival
		{"speed": 0.97, "grip": 1.08, "aggr": 0.45, "noise": 0.25}, # smooth & tidy
		{"speed": 1.02, "grip": 0.92, "aggr": 0.95, "noise": 0.35}, # fast but wild
	]
	var p: Dictionary = profiles[index % profiles.size()]
	max_speed *= float(p["speed"])
	corner_grip *= float(p["grip"])
	aggression = float(p["aggr"])
	_noise = float(p["noise"])
	_build_speed_profile()

## Adaptive AI: sets this bot's level from a BotDirector profile. Always
## relative to the scene defaults, so it can be re-applied between races.
func apply_skill(p: Dictionary, track_skill := 1.0) -> void:
	if _base.is_empty():
		_base = {"max_speed": max_speed, "corner_grip": corner_grip, "acceleration": acceleration, "turn_rate": turn_rate}
	# Capped so even LEGEND bots on the hardest track stay beatable on the straights.
	max_speed = float(_base["max_speed"]) * minf(track_skill * float(p.get("speed", 1.0)), 1.2)
	corner_grip = float(_base["corner_grip"]) * minf(track_skill * float(p.get("grip", 1.0)), 1.3)
	acceleration = float(_base["acceleration"]) * track_skill * float(p.get("accel", 1.0))
	turn_rate = float(_base["turn_rate"]) * float(p.get("turn", 1.0))
	aggression = float(p.get("aggression", aggression))
	_noise = float(p.get("noise", _noise))
	_mistake_rate = float(p.get("mistakes", 0.0))
	_launch_delay = float(p.get("launch_delay", 0.0))
	_boosts_max = int(p.get("boosts", 3))
	_boosts_left = _boosts_max
	_build_speed_profile()

## The player hit us: take the speed change, get shoved sideways for a moment.
func apply_bump(dv: Vector3) -> void:
	var fwd := -global_transform.basis.z
	_speed = maxf(0.0, _speed + dv.dot(fwd))
	var side := dv - fwd * dv.dot(fwd)
	side.y = 0.0
	_bump_vel += side

## Positional separation from the player (keeps karts from overlapping).
func nudge(offset: Vector3) -> void:
	global_position += Vector3(offset.x, 0.0, offset.z)

func set_racers(nodes: Array) -> void:
	_racers = nodes

func place_at(t: Transform3D) -> void:
	global_transform = t
	global_position.y = ground_height
	_speed = 0.0
	velocity = Vector3.ZERO
	_bump_vel = Vector3.ZERO
	_lane = 0.0
	_boost_time = 0.0
	_boost_cd = 4.0
	_boosts_left = _boosts_max
	_mistake_t = 0.0
	_mistake_lane = 0.0
	_mistake_lane_target = 0.0
	_mistake_speed = 1.0
	_stuck_time = 0.0
	_reverse_time = 0.0
	_unstuck_count = 0
	if _path.size() > 0:
		_idx = _nearest_index_full()
	reset_physics_interpolation()

func set_active(active: bool) -> void:
	if active and not _active:
		_launch_t = _launch_delay * _rng.randf_range(0.6, 1.2)   # reaction at the lights
	_active = active
	if not active:
		_speed = 0.0

func set_catchup(value: float) -> void:
	_catchup = clampf(value, 0.85, 1.18)

func forward_speed() -> float:
	return _speed

func is_nitro_active() -> bool:
	return _boost_time > 0.0

func boost_level() -> float:
	return clampf(_boost_time * 4.0, 0.0, 1.0)

func boost_color() -> Color:
	return Color(0.45, 0.85, 1.0)

# ------------------------------------------------------------- driving

func _physics_process(delta: float) -> void:
	if _path.size() < 3:
		return
	if not _audio_tried:
		_audio_tried = true
		_setup_engine_audio()
	if _engine_audio != null:
		_engine_audio.pitch_scale = lerpf(0.65, 1.9, clampf(absf(_speed) / max_speed, 0.0, 1.3))
	if not _active:
		_speed = move_toward(_speed, 0.0, brake_deceleration * delta)
		_move()
		return

	if _launch_t > 0.0:
		_launch_t -= delta
		_move()
		return

	_update_index()
	_update_lane(delta)
	_update_boost(delta)
	_update_mistake(delta)
	_wobble_t += delta

	var target := _point_ahead(lookahead_min + absf(_speed) * lookahead_per_speed)
	target += _nrm[_ahead_idx] * (_lane + _mistake_lane + sin(_wobble_t * 0.9) * 0.8 * _noise)
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.0001:
		return
	var dir := to_target.normalized()
	var fwd := -global_transform.basis.z
	var yaw_error := atan2(fwd.z * dir.x - fwd.x * dir.z, clampf(fwd.dot(dir), -1.0, 1.0))

	# Stuck recovery: back up and re-aim, or snap back to the line.
	if _reverse_time > 0.0:
		_reverse_time -= delta
		_speed = move_toward(_speed, -7.0, brake_deceleration * delta)
		rotate_y(-clampf(yaw_error, -1.0, 1.0) * turn_rate * 0.6 * delta)
		_move()
		return

	# Ice: bots steer more lazily and the body swings a bit (they slide too).
	var ice := clampf((1.0 - hazard_grip_mult) / 0.7, 0.0, 1.0)
	var steer_cap := turn_rate * lerpf(1.0, 0.8, ice) * delta
	rotate_y(clampf(yaw_error, -steer_cap, steer_cap))

	# Speed planning: target the slowest speed coming up (brake early).
	var v_target := _vprof[_index_ahead(maxf(4.0, _speed * 0.4))] * _catchup
	v_target *= 1.0 + 0.035 * sin(_wobble_t * 0.6) * _noise
	v_target *= 1.0 - 0.4 * clampf(absf(yaw_error) - 0.35, 0.0, 1.0)  # safety if badly aimed
	v_target *= hazard_speed_mult * lerpf(0.78, 1.0, hazard_grip_mult) * _mistake_speed
	if _boost_time > 0.0:
		v_target = maxf(v_target, max_speed * 1.28 * _catchup)
	var rate := acceleration * (1.75 if _boost_time > 0.0 else 1.0) if v_target > _speed else brake_deceleration
	_speed = move_toward(_speed, v_target, rate * delta)

	_move()
	_check_stuck(delta)

	# Visual: kart body leans into the slide a touch.
	var slide := sin(_wobble_t * 3.1) * 0.22 * ice
	_body_yaw = lerpf(_body_yaw, clampf(-yaw_error * (0.6 + 0.9 * ice), -0.45, 0.45) + slide, 8.0 * delta)
	if _model != null:
		_model.rotation.y = _body_yaw

func _move() -> void:
	var v := (-global_transform.basis.z) * _speed
	velocity = Vector3(v.x + _bump_vel.x, 0.0, v.z + _bump_vel.z)
	_bump_vel = _bump_vel.move_toward(Vector3.ZERO, 18.0 * get_physics_process_delta_time())
	move_and_slide()
	global_position.y = ground_height
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var impact := clampf(maxf(0.0, -v.dot(c.get_normal())) / 18.0, 0.0, 1.0)
		_speed *= 1.0 - 0.3 * impact

func _check_stuck(delta: float) -> void:
	var real := get_real_velocity()
	real.y = 0.0
	var moving := real.length()
	if moving > 10.0:
		_unstuck_count = 0
	if _speed > 6.0 and moving < 2.5:
		_stuck_time += delta
	else:
		_stuck_time = maxf(0.0, _stuck_time - delta)
	if _stuck_time > 1.0:
		_stuck_time = 0.0
		_unstuck_count += 1
		if _unstuck_count >= 3:
			_snap_to_line()
		else:
			_reverse_time = 0.8

func _snap_to_line() -> void:
	_unstuck_count = 0
	var n := _path.size()
	var p := _path[_idx]
	var t := _path[(_idx + 1) % n] - p
	t.y = 0.0
	global_transform = Transform3D(Basis(Vector3.UP, atan2(-t.x, -t.z)), Vector3(p.x, ground_height, p.z))
	_speed = 0.0
	reset_physics_interpolation()

func _update_lane(delta: float) -> void:
	_lane_target = 0.0
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var closest := INF
	for other in _racers:
		if other == self or other == null or not is_instance_valid(other):
			continue
		var o: Node3D = other
		var rel := o.global_position - global_position
		rel.y = 0.0
		var ahead := rel.dot(fwd)
		var side := rel.dot(right)
		if ahead > 0.0 and ahead < 10.0 + 10.0 * aggression and absf(side) < 3.4 and ahead < closest:
			var o_speed := float(o.call("forward_speed")) if o.has_method("forward_speed") else 0.0
			if o_speed < _speed + 1.5:
				closest = ahead
				var go := -signf(side) if absf(side) > 0.4 else (1.0 if _lane <= 0.0 else -1.0)
				_lane_target = go * max_lane
	_lane = move_toward(_lane, _lane_target, 5.0 * delta)

## Human-like slips for lower-level bots: run a little wide or lift off.
func _update_mistake(delta: float) -> void:
	if _mistake_t > 0.0:
		_mistake_t -= delta
		if _mistake_t <= 0.0:
			_mistake_lane_target = 0.0
			_mistake_speed = 1.0
	elif _mistake_rate > 0.0 and _speed > 14.0 and _rng.randf() < _mistake_rate * delta:
		_mistake_t = _rng.randf_range(0.6, 1.3)
		if _rng.randf() < 0.55:
			_mistake_lane_target = (1.0 if _rng.randf() < 0.5 else -1.0) * 3.0   # runs wide
		else:
			_mistake_speed = 0.8                                               # lifts / brakes early
	_mistake_lane = move_toward(_mistake_lane, _mistake_lane_target, 4.0 * delta)

func _update_boost(delta: float) -> void:
	_boost_time = maxf(0.0, _boost_time - delta)
	_boost_cd = maxf(0.0, _boost_cd - delta)
	if _boost_time > 0.0 or _boost_cd > 0.0 or _boosts_left <= 0:
		return
	# Only boost when the next ~70 m are flat-out.
	var n := _path.size()
	var d := 0.0
	var i := _idx
	while d < 70.0:
		var j := (i + 1) % n
		if _vprof[j] < max_speed * 0.92:
			return
		d += _path[i].distance_to(_path[j])
		i = j
	if _rng.randf() < 0.02 + 0.05 * aggression:
		_boost_time = 1.3
		_boost_cd = 7.0
		_boosts_left -= 1

# ------------------------------------------------------- path helpers

func _build_speed_profile() -> void:
	var n := _path.size()
	if n < 3:
		return
	_vprof.resize(n)
	for i in n:
		_vprof[i] = minf(max_speed, sqrt(corner_grip * _radius_at(i)))
	# Backward passes: make sure the bot can always brake in time.
	for pass_i in 2:
		for k in n:
			var i := n - 1 - k
			var j := (i + 1) % n
			var seg := _path[i].distance_to(_path[j])
			var lim := sqrt(_vprof[j] * _vprof[j] + 2.0 * brake_deceleration * 0.8 * seg)
			if _vprof[i] > lim:
				_vprof[i] = lim

func _radius_at(i: int) -> float:
	var n := _path.size()
	var a := _path[(i - 3 + n) % n]
	var b := _path[i]
	var c := _path[(i + 3) % n]
	var ab := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var bc := Vector2(b.x, b.z).distance_to(Vector2(c.x, c.z))
	var ca := Vector2(c.x, c.z).distance_to(Vector2(a.x, a.z))
	var cr := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x))
	return 100000.0 if cr < 1e-6 else ab * bc * ca / (2.0 * cr)

func _nearest_index_full() -> int:
	var best := 0
	var best_d := INF
	for i in _path.size():
		var d := global_position.distance_squared_to(_path[i])
		if d < best_d:
			best_d = d
			best = i
	return best

func _update_index() -> void:
	var n := _path.size()
	var best := _idx
	var best_d := global_position.distance_squared_to(_path[_idx])
	for k in range(1, 26):
		var i := (_idx + k) % n
		var d := global_position.distance_squared_to(_path[i])
		if d < best_d:
			best_d = d
			best = i
	_idx = best

func _index_ahead(dist: float) -> int:
	var n := _path.size()
	var i := _idx
	var d := 0.0
	while d < dist:
		var j := (i + 1) % n
		d += _path[i].distance_to(_path[j])
		i = j
		if i == _idx:
			break
	return i

func _point_ahead(dist: float) -> Vector3:
	var n := _path.size()
	var remaining := dist
	var i := _idx
	var cur := _path[i]
	while remaining > 0.0:
		var j := (i + 1) % n
		var seg := _path[j] - cur
		var seg_len := seg.length()
		if seg_len >= remaining:
			_ahead_idx = j
			return cur + seg / maxf(seg_len, 0.0001) * remaining
		remaining -= seg_len
		cur = _path[j]
		i = j
		if i == _idx:
			break
	_ahead_idx = i
	return cur


func _setup_engine_audio() -> void:
	var aa := get_tree().root.find_child("ArcadeAudio", true, false)
	if aa == null or not aa.has_method("get_bot_engine_stream"):
		return
	var stream: AudioStream = aa.get_bot_engine_stream()
	if stream == null:
		return
	_engine_audio = AudioStreamPlayer3D.new()
	_engine_audio.stream = stream
	_engine_audio.unit_size = 9.0
	_engine_audio.max_distance = 110.0
	_engine_audio.volume_db = -3.0
	_engine_audio.bus = &"Engine"
	_engine_audio.panning_strength = 1.3     # rivals passing left / right read clearly
	add_child(_engine_audio)
	_engine_audio.play()
