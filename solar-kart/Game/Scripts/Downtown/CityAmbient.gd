extends Node3D

## Movement in Solar City that shaders cannot do: trains, the airship and the clouds.
## Adverts, neon, traffic lights, windows, flags, trees and the fountain all run in
## their shaders and cost no script time.
## Purely visual: no physics, no collisions, and nothing here talks to the race.

const CLOUD_TURN := [0.0022, 0.0034]       # radians per second, far and near
const TRAIN_SPEED := 21.0                  # metres per second
const CAR_GAP := 17.6                      # metres between carriage centres
const CARS := 5                            # carriages per train
const PATH_STEP := 4.0                     # metres between rail points

var _clouds: Array = []
var _cars: MultiMesh
var _rail := PackedVector3Array()
var _ship: Node3D
var _home := Vector3.ZERO
var _size := 1.0
var _at: Array[float] = []                 # how far along the line each train's nose is
var _t := 0.0

func _ready() -> void:
	# Everything here is moved in _process, so physics interpolation must stay out of it.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var clouds := get_node_or_null("Clouds")
	if clouds != null:
		_clouds = clouds.get_children()
	_ship = get_node_or_null("Movers/Airship") as Node3D
	if _ship != null:
		_home = _ship.position
		_size = _ship.scale.x
	var t := get_node_or_null("Movers/Trains") as MultiMeshInstance3D
	if t != null:
		_cars = t.multimesh
		_rail = t.get_meta("rail", PackedVector3Array())
		# the first train is already passing the grid when the race loads
		_at = [float(t.get_meta("start", 400.0)), _length() * 0.55]

func _length() -> float:
	return maxf(1.0, (_rail.size() - 1) * PATH_STEP)

func _process(delta: float) -> void:
	_t += delta
	for i in _clouds.size():
		(_clouds[i] as Node3D).rotation.y += delta * float(CLOUD_TURN[i % CLOUD_TURN.size()])
	if _ship != null:                        # a slow circle over the boulevard, side on to the grid
		var a := _t * 0.05 - 0.45
		_ship.position = _home + Vector3(-cos(a) * 70.0, sin(_t * 0.31) * 1.6, sin(a) * 70.0)
		_ship.basis = Basis.from_euler(Vector3(0.06 + sin(_t * 0.21) * 0.02, atan2(-cos(a), sin(a)), sin(_t * 0.27) * 0.02)).scaled(Vector3.ONE * _size)
	if _cars != null and _rail.size() > 2:
		for k in _at.size():
			_at[k] = fposmod(_at[k] + delta * TRAIN_SPEED, _length())
			for c in CARS:
				_cars.set_instance_transform(k * CARS + c, _on_rail(_at[k] - c * CAR_GAP, k))

## A carriage sits on two points of the rail, so it bends through curves correctly.
func _on_rail(s: float, train: int) -> Transform3D:
	if s < 10.0 or s > _length() - 10.0:     # both ends of the line are hidden far out of town
		return Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	var d := s if train == 0 else _length() - s
	var a := _point(d - 6.0)
	var b := _point(d + 6.0)
	var dir := (b - a).normalized() * (1.0 if train == 0 else -1.0)
	var basis := Basis.looking_at(dir, Vector3.UP)
	return Transform3D(basis, (a + b) * 0.5 - basis.x * 2.3)

func _point(d: float) -> Vector3:
	var s := d / PATH_STEP
	var k := clampi(int(s), 0, _rail.size() - 2)
	return _rail[k].lerp(_rail[k + 1], s - k)
