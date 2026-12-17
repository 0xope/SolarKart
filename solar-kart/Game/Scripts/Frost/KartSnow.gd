extends MultiMeshInstance3D

## Snow thrown up by the karts: from the rear wheels on the snowy edges of the track
## and off the road, and a burst when you hit a barrier. One small pool of blocks is
## shared by every kart, so it is a single draw call however many are racing.
## It only looks at the karts (position, speed) and at PlayerKart's own `wall_hit`
## signal; it never changes anything about the race.

const Settings := preload("res://Game/Scripts/Menus/GameSettings.gd")
const POOL := [36, 70, 110]                 # blocks in the air at most: low, medium, high
const RATE := [0.35, 0.65, 1.0]
const EDGE := 8.6                           # metres from the centre line: a wheel is on the snow
const ROAD := 11.8                          # beyond this the kart is off the road
const SEE := 85.0                           # further than this from the camera: skip

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()           # seconds left
var _size := PackedFloat32Array()
var _buf := PackedFloat32Array()
var _next := 0
var _count := 110
var _level := 2
var _alive := 0
var _karts: Array = []                      # [node, owed blocks, distance to the centre line]
var _track: Node
var _look := 0.0
var _turn := 0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.97, 1.0)
	mat.emission_enabled = true              # snow stays bright on its shaded side
	mat.emission = Color(0.42, 0.50, 0.62)
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	box.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = box
	multimesh.instance_count = POOL[2]
	custom_aabb = AABB(Vector3(-2000, -10, -2000), Vector3(4000, 60, 4000))
	_pos.resize(POOL[2])
	_vel.resize(POOL[2])
	_life.resize(POOL[2])
	_size.resize(POOL[2])
	_buf.resize(POOL[2] * 12)
	multimesh.buffer = _buf
	visible = false
	_track = get_tree().root.find_child("TrackPath", true, false)

func _find_karts() -> void:
	_level = Settings.level()
	_count = POOL[_level]
	var seen := {}
	for k in _karts:
		if is_instance_valid(k[0]):
			seen[k[0]] = k
	_karts.clear()
	var racers := get_tree().get_nodes_in_group("racer")
	var me := get_tree().root.find_child("PlayerKart", true, false)     # the player is not in that group
	if me != null and not me in racers:
		racers.append(me)
	for n in _track.owner.get_children() if _track != null and _track.owner != null else []:
		if n.has_method("net_velocity"):                                # other players online
			racers.append(n)
	for n in racers:
		if not n is Node3D or not (n.has_method("forward_speed") or n.has_method("net_velocity")):
			continue
		_karts.append(seen.get(n, [n, 0.0, 0.0]))
		if n.has_signal("wall_hit") and not n.is_connected("wall_hit", _on_wall_hit):
			n.connect("wall_hit", _on_wall_hit)

func _process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = 1.0
		_find_karts()
	var cam := get_viewport().get_camera_3d()
	if cam == null or _track == null:
		return
	_turn += 1
	for i in _karts.size():
		var e: Array = _karts[i]
		if not is_instance_valid(e[0]):              # knocked out, or left the online race
			continue
		var kart: Node3D = e[0]
		if not kart.is_visible_in_tree():
			continue
		var at := kart.global_position
		if at.distance_squared_to(cam.global_position) > SEE * SEE:
			continue
		if (_turn + i) % 4 == 0:                   # the track lookup is the only real work: share it out
			e[2] = float(_track.road_info(at)["distance"])
		var speed := absf(float(kart.call("forward_speed"))) if kart.has_method("forward_speed") else (kart.call("net_velocity") as Vector3).length()
		if speed < 5.0 or float(e[2]) < EDGE:
			e[1] = 0.0
			continue
		var deep := float(e[2]) > ROAD
		e[1] = float(e[1]) + delta * speed * (1.7 if deep else 0.95) * float(RATE[_level])
		var back := kart.global_basis.z.normalized()
		var side := kart.global_basis.x.normalized()
		while float(e[1]) >= 1.0:
			e[1] = float(e[1]) - 1.0
			var wheel := 0.85 if _next % 2 == 0 else -0.85
			_throw(at + back * 1.25 + side * wheel + Vector3.UP * 0.15,
				back * speed * randf_range(-0.55, -0.25) + side * (signf(wheel) * randf_range(0.2, 1.8)) + Vector3.UP * randf_range(1.6, 3.6) * (1.25 if deep else 1.0),
				randf_range(0.16, 0.36) * (1.2 if deep else 1.0), randf_range(0.35, 0.65))
	if _alive > 0 or visible:
		_move(delta)

func _throw(at: Vector3, velocity: Vector3, size: float, life: float) -> void:
	_pos[_next] = at
	_vel[_next] = velocity
	_size[_next] = size
	_life[_next] = life
	_next = (_next + 1) % _count
	_alive = maxi(_alive, 1)

func _on_wall_hit(at: Vector3, normal: Vector3, impact: float) -> void:
	var n := int(lerpf(8.0, 24.0, impact) * float(RATE[_level]))
	var side := normal.cross(Vector3.UP).normalized()
	for k in maxi(n, 4):
		_throw(at + Vector3.UP * randf_range(0.3, 1.0) + side * randf_range(-0.8, 0.8),
			normal * randf_range(1.5, 5.0) * (0.6 + impact) + side * randf_range(-3.5, 3.5) + Vector3.UP * randf_range(2.0, 5.5), randf_range(0.18, 0.46), randf_range(0.4, 0.8))

func _move(delta: float) -> void:
	_alive = 0
	for i in POOL[2]:
		var o := i * 12
		var s := 0.0
		if _life[i] > 0.0:
			_life[i] -= delta
			var v := _vel[i]
			v.y -= 12.0 * delta
			_vel[i] = v
			_pos[i] += v * delta
			if _pos[i].y < 0.05:
				_life[i] = 0.0
			s = _size[i] * clampf(_life[i] * 5.0, 0.0, 1.0)
			_alive += 1
		_buf[o] = s
		_buf[o + 5] = s
		_buf[o + 10] = s
		_buf[o + 3] = _pos[i].x
		_buf[o + 7] = _pos[i].y
		_buf[o + 11] = _pos[i].z
	multimesh.buffer = _buf
	visible = _alive > 0
