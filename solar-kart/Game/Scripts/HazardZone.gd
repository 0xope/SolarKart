class_name HazardZone
extends Area3D

## A patch of special road surface placed by the track scenes.
##   SAND  - drags you down while you're on it (Sunset Canyon)
##   ICE   - tyres lose grip, big slides (Frost Peak)
##   BOOST - one-shot speed burst when you drive over it (Downtown Dash)
##   LAVA  - heavy slowdown + rumble (Volcano Rush)
## Works on the player (PlayerKart) and the AI (BotKart) through the
## hazard_speed_mult / hazard_grip_mult / apply_boost_pad hooks on each.

enum Kind { SAND, ICE, BOOST, LAVA }

@export var kind: Kind = Kind.SAND
## SAND/LAVA: top-speed multiplier while inside. ICE: grip multiplier.
@export var strength := 0.6

var _mat: StandardMaterial3D
var _base_energy := 0.0
var _t := 0.0

func _ready() -> void:
	collision_mask = 1 | 2          # player karts + bots
	monitorable = false
	body_entered.connect(_on_enter)
	body_exited.connect(_on_exit)
	var vis := get_node_or_null("Visual") as MeshInstance3D
	if vis != null and vis.material_override is StandardMaterial3D:
		_mat = vis.material_override
		_base_energy = _mat.emission_energy_multiplier
	_t = randf() * TAU
	set_process(_mat != null and _mat.emission_enabled)

func _process(delta: float) -> void:
	# lava breathes, boost pads pulse, ice glints
	_t += delta * (2.0 if kind == Kind.LAVA else 1.4 if kind == Kind.ICE else 5.0)
	_mat.emission_energy_multiplier = _base_energy * (0.75 + 0.25 * sin(_t))

func _on_enter(body: Node) -> void:
	if body.has_method("on_hazard_enter"):
		body.call("on_hazard_enter", int(kind))
	match kind:
		Kind.BOOST:
			if body.has_method("apply_boost_pad"):
				body.call("apply_boost_pad")
		Kind.ICE:
			_push(body, "hazard_grip_mult", strength)
		_:
			_push(body, "hazard_speed_mult", strength)
			if kind == Kind.LAVA and body.has_method("_shake_camera"):
				body.call("_shake_camera", 0.3)

func _on_exit(body: Node) -> void:
	match kind:
		Kind.BOOST:
			pass
		Kind.ICE:
			_pop(body, "hazard_grip_mult")
		_:
			_pop(body, "hazard_speed_mult")

## Overlapping patches stack safely: a per-body counter decides when to restore 1.0.
func _push(body: Node, prop: String, value: float) -> void:
	if not prop in body:
		return
	var key := "hz_" + prop
	body.set_meta(key, int(body.get_meta(key, 0)) + 1)
	body.set(prop, minf(float(body.get(prop)), value))

func _pop(body: Node, prop: String) -> void:
	if not prop in body:
		return
	var key := "hz_" + prop
	var n := int(body.get_meta(key, 1)) - 1
	body.set_meta(key, maxi(n, 0))
	if n <= 0:
		body.set(prop, 1.0)
