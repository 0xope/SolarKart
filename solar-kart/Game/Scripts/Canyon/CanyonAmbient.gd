extends Node3D

## Movement in Sunset Canyon: windmills, clouds, tumbleweeds, hawks, dust devils.
## Cloth, dry plants and blowing dust sway in shaders and cost no script time.
## Purely visual: no physics, no collisions, and nothing here talks to the race.

const CLOUD_TURN := [0.0011, 0.0019, 0.0030]        # radians per second, low to high
const HAWKS := [[Vector2(165, -150), 46.0, 78.0], [Vector2(212, 128), 52.0, 72.0], [Vector2(-96, 112), 40.0, 58.0]]   # centre, radius, height
const WEED_SPEED := 7.5

var _wheels: Array = []
var _clouds: Array = []
var _hawks: MultiMesh
var _weeds: MultiMesh
var _lanes: Array = []
var _rolls: Array = []                 # per tumbleweed: [lane, metres, wait, size, seed]
var _devils: Array = []                # [node, home, clock]
var _t := 0.0

func _ready() -> void:
	# Everything here is moved in _process, so physics interpolation must stay out of it.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_t = randf() * 100.0
	var clouds := get_node_or_null("Clouds")
	if clouds != null:
		_clouds = clouds.get_children()
	var movers := get_node_or_null("Movers")
	if movers == null:
		return
	_lanes = movers.get_meta("lanes", [])
	for n in movers.get_children():
		if n.has_meta("spin"):
			_wheels.append([n, (n as Node3D).basis, n.get_meta("spin"), randf() * TAU])
		elif n.has_meta("home"):
			_devils.append([n, n.get_meta("home"), -randf_range(2.0, 14.0)])
	var h := movers.get_node_or_null("Hawks") as MultiMeshInstance3D
	_hawks = h.multimesh if h != null else null
	var w := movers.get_node_or_null("Tumbleweeds") as MultiMeshInstance3D
	_weeds = w.multimesh if w != null else null
	if _weeds != null and not _lanes.is_empty():
		for i in _weeds.instance_count:
			_rolls.append([randi() % _lanes.size(), randf() * 60.0, 0.0, randf_range(0.8, 1.25), randf() * TAU])

func _process(delta: float) -> void:
	_t += delta
	for w in _wheels:                  # gusts: every mill breathes at its own pace
		w[3] = float(w[3]) + delta * float(w[2]) * (0.85 + 0.3 * sin(_t * 0.4 + float(w[2]) * 9.0))
		(w[0] as Node3D).basis = (w[1] as Basis) * Basis(Vector3.BACK, w[3])
	for i in _clouds.size():
		(_clouds[i] as Node3D).rotation.y += delta * float(CLOUD_TURN[i % CLOUD_TURN.size()])
	for i in _rolls.size():
		_roll(i, delta)
	if _hawks != null:
		_soar()
	for d in _devils:
		_whirl(d, delta)

## Tumbleweed: hops and spins down its lane, rests out of sight, picks another lane.
func _roll(i: int, delta: float) -> void:
	var r: Array = _rolls[i]
	if float(r[2]) > 0.0:
		r[2] = float(r[2]) - delta
		return
	var lane: PackedVector3Array = _lanes[r[0]]
	var speed := WEED_SPEED * (0.75 + 0.35 * sin(_t * 0.9 + float(r[4])))
	r[1] = float(r[1]) + speed * delta
	var s := float(r[1]) / 10.0         # lane points are 10 m apart
	var k := int(s)
	if k >= lane.size() - 1:
		r[0] = randi() % _lanes.size()
		r[1] = 0.0
		r[2] = randf_range(1.0, 9.0)
		_weeds.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -40, 0)))
		return
	var a := lane[k]
	var b := lane[k + 1]
	var dir := (b - a).normalized()
	var size := float(r[3]) * clampf(minf(float(r[1]), (lane.size() - 1) * 10.0 - float(r[1])) * 0.4, 0.001, 1.0)
	var hop := absf(sin(float(r[1]) * 0.55 + float(r[4])))
	var basis := Basis(dir.cross(Vector3.UP).normalized(), -float(r[1]) / 0.95).scaled(Vector3.ONE * size)
	_weeds.set_instance_transform(i, Transform3D(basis, a.lerp(b, s - k) + Vector3.UP * (0.85 * size + hop * 0.8)))

## Hawks ride the warm air over the mesas: long glides, hardly a wing beat.
func _soar() -> void:
	for i in _hawks.instance_count:
		var c: Array = HAWKS[i % HAWKS.size()]
		var h := float(i) * 2.399
		var r := float(c[1]) * (0.75 + 0.2 * float(i % 3))
		var a := h + _t * 9.0 / r
		var at := Vector3(c[0].x + cos(a) * r, float(c[2]) + float(i % 3) * 5.0 + sin(_t * 0.22 + h) * 3.0, c[0].y + sin(a) * r)
		var flap := smoothstep(0.72, 0.95, sin(_t * 0.5 + h * 1.3))
		_hawks.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(0.0, atan2(sin(a), -cos(a)), -0.34)).scaled(Vector3.ONE * 1.9), at))
		_hawks.set_instance_custom_data(i, Color(fposmod(_t * 7.0 + h, TAU), flap, 0.0, 0.0))

## Dust devil: grows, wanders, collapses, and stays away for a while.
func _whirl(d: Array, delta: float) -> void:
	var node: Node3D = d[0]
	d[2] = float(d[2]) + delta
	var age := float(d[2])
	if age < 0.0:
		return
	if age > 16.0:
		node.visible = false
		d[2] = -randf_range(8.0, 22.0)
		return
	node.visible = true
	var grow := smoothstep(0.0, 3.0, age) * (1.0 - smoothstep(12.5, 16.0, age))
	node.scale = Vector3(0.5 + 0.5 * grow, maxf(grow, 0.01), 0.5 + 0.5 * grow)
	node.position = (d[1] as Vector3) + Vector3(sin(age * 0.31) * 16.0, 0.0, cos(age * 0.23) * 12.0)
	node.rotation.y = -age * 3.2
