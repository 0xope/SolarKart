extends Node3D

## Life around Tropical Ring: boats, gulls, the hot-air balloon and slow clouds.
## Waves, waterfalls, palms, wakes and wing beats are shaders and cost no script time.
## Purely visual: no physics, no collisions, and nothing here talks to the race.

const COLONIES := [                    # gulls that circle all race long: centre, radius, height, birds
	[Vector2(46, -58), 24.0, 17.0, 4],     # over the pier beside the start straight
	[Vector2(214, -104), 26.0, 34.0, 4],   # around the lighthouse
	[Vector2(96, 322), 30.0, 20.0, 5],     # over the lagoon village
]
const FLOCK := 9                       # the rest fly past in a loose V
const GULL_SPEED := 11.0
const FLOCK_SPEED := 15.0

var _boats: Array = []                 # [node, hull, centre, radii, speed, angle, fast, seed]
var _hills: Array = []
var _gulls: MultiMesh
var _circling := 0
var _clouds: Node3D
var _balloon: Node3D
var _balloon_home := Vector3.ZERO
var _t := 0.0

# the passing flock
var _flying := false
var _wait := 0.0
var _age := 0.0
var _pos := Vector3.ZERO
var _yaw := 0.0
var _turn := 0.0
var _life := 0.0

func _ready() -> void:
	# Everything here is moved in _process, so physics interpolation must stay out of it.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_t = randf() * 100.0
	_clouds = get_node_or_null("Clouds") as Node3D
	var movers := get_node_or_null("Movers")
	if movers == null:
		return
	_hills = movers.get_meta("hills", [])
	for n in movers.get_children():
		if n.has_meta("radii"):
			_boats.append([n, n.get_node("Hull"), n.get_meta("centre"), n.get_meta("radii"), n.get_meta("speed"),
				float(n.get_meta("start")) * TAU, n.get_meta("fast"), _boats.size() * 1.7])
	_balloon = movers.get_node_or_null("Balloon") as Node3D
	if _balloon != null:
		_balloon_home = _balloon.position
	var gulls := movers.get_node_or_null("Gulls") as MultiMeshInstance3D
	if gulls != null:
		_gulls = gulls.multimesh
	for c in COLONIES:
		_circling += int(c[3])
	_wait = 0.4                        # the first flock crosses during the countdown

func _process(delta: float) -> void:
	_t += delta
	for b in _boats:
		_sail(b, delta)
	if _gulls != null:
		_circle()
		_fly_past(delta)
	if _balloon != null:
		_balloon.position = _balloon_home + Vector3(sin(_t * 0.045) * 26.0, sin(_t * 0.21) * 2.6, cos(_t * 0.033) * 20.0)
		_balloon.rotation.y = _t * 0.06
	if _clouds != null:
		_clouds.rotation.y += delta * 0.0016

# ------------------------------------------------------------------ boats

## Constant speed round a closed loop. The boat points where it goes; only the hull
## rocks, so the wake stays flat on the water.
func _sail(b: Array, delta: float) -> void:
	var r: Vector2 = b[3]
	var speed: float = b[4]
	var a: float = b[5]
	a = fposmod(a + speed * delta / maxf(1.0, Vector2(-sin(a) * r.x, cos(a) * r.y).length()), TAU)
	b[5] = a
	var node: Node3D = b[0]
	var c: Vector2 = b[2]
	node.position.x = c.x + cos(a) * r.x
	node.position.z = c.y + sin(a) * r.y
	var dir := Vector2(-sin(a) * r.x, cos(a) * r.y) * signf(speed)
	node.rotation.y = atan2(-dir.x, -dir.y)
	var hull: Node3D = b[1]
	var t := _t + float(b[7])
	if b[6]:      # sports boat: bow up, skipping over the chop
		hull.position.y = 0.25 + absf(sin(t * 3.1)) * 0.28
		hull.rotation = Vector3(0.085 + sin(t * 3.1) * 0.03, 0.0, -0.10 * signf(speed) + sin(t * 1.7) * 0.03)
	else:         # sail boat: long swell, leaning away from the wind
		hull.position.y = sin(t * 1.05) * 0.16
		hull.rotation = Vector3(sin(t * 1.05 + 0.9) * 0.035, 0.0, 0.07 + sin(t * 0.7) * 0.045)

# ------------------------------------------------------------------ gulls

func _circle() -> void:
	var i := 0
	for c in COLONIES:
		var centre: Vector2 = c[0]
		for k in int(c[3]):
			var h := float(i) * 2.399                                     # golden angle: never in step
			var r := float(c[1]) * (0.72 + 0.14 * float(k % 4)) + sin(_t * 0.23 + h) * 3.0
			var dirn := 1.0 if k % 3 else -1.0
			var a := h + dirn * _t * GULL_SPEED / float(c[1])
			var y := float(c[2]) + float(k % 3) * 3.0 + sin(_t * 0.31 + h) * 2.4
			var yaw := atan2(sin(a) * dirn, -cos(a) * dirn)
			_put(i, Vector3(centre.x + cos(a) * r, y, centre.y + sin(a) * r), yaw, -0.42 * dirn, h, 1.0)
			i += 1

## One flock at a time: picks a line across the view, flies a gentle curve, leaves, rests.
func _fly_past(delta: float) -> void:
	if not _flying:
		_wait -= delta
		if _wait <= 0.0:
			_launch()
		return
	_age += delta
	_yaw += _turn * delta
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	_pos += fwd * FLOCK_SPEED * delta
	_pos.y = lerpf(_pos.y, _cruise_height(_pos + fwd * 35.0), 1.0 - exp(-0.9 * delta))
	var show := clampf(_age * 1.5, 0.0, 1.0) * clampf((_life - _age) * 1.5, 0.0, 1.0)
	var right := fwd.cross(Vector3.UP)
	for k in FLOCK:
		var rank := float((k + 1) / 2)
		var side := 1.0 if k % 2 else -1.0
		var h := float(k) * 1.9
		var p := _pos + right * (side * rank * 4.6 + sin(_t * 0.6 + h) * 0.9) - fwd * (rank * 4.0 + sin(_t * 0.45 + h * 2.0) * 1.1)
		p.y += sin(_t * 0.8 + h) * 0.8 - rank * 0.25
		_put(_circling + k, p, _yaw, _turn * 2.2, h, show)
	if _age >= _life:
		_flying = false
		_wait = randf_range(3.0, 8.0)

func _launch() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var side := ahead.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	var mid := cam.global_position + ahead * randf_range(75.0, 115.0)
	var dir := (side + ahead * randf_range(0.25, 0.8)).normalized()      # away from the player, so it stays in view
	_yaw = atan2(-dir.x, -dir.z)
	_turn = randf_range(-0.05, 0.05)
	_pos = mid - dir * 62.0
	_pos.y = _cruise_height(_pos)
	_age = 0.0
	_life = randf_range(15.0, 20.0)
	_flying = true

func _cruise_height(p: Vector3) -> float:
	var y := 27.0
	for h: Vector4 in _hills:
		var d := Vector2(p.x - h.x, p.z - h.y).length() / h.z
		y = maxf(y, lerpf(h.w + 24.0, 27.0, smoothstep(0.75, 1.5, d)))
	return y

## Writes one bird: heading, bank, and an even wing beat with glides in between.
func _put(i: int, at: Vector3, yaw: float, bank: float, h: float, show: float) -> void:
	var flap := smoothstep(-0.35, 0.25, sin(_t * 0.55 + h * 1.3))
	at.y += sin(_t * 9.5 + h) * -0.12 * flap                             # body lifts on the down-stroke
	var size := (1.15 + 0.12 * sin(h * 5.0)) * maxf(show, 0.001)
	var basis := Basis.from_euler(Vector3(0.0, yaw, bank)).scaled(Vector3.ONE * size)
	_gulls.set_instance_transform(i, Transform3D(basis, at))
	_gulls.set_instance_custom_data(i, Color(fposmod(_t * 9.5 + h, TAU), flap, 0.0, 0.0))
