extends "res://Game/Scripts/Environment/MapAmbient.gd"

## Volcano Rush: clouds and floating islands drift here. Lava, smoke, the crater's
## ember fountain, torches, cloth and the embers in the air run in their shaders.

const CLOUD_TURN := [0.0018, 0.0030]       # radians per second, far and near

var _clouds: Array = []
var _islands: Array = []                   # [node, home]
var _extras: Array = []                    # small vents: first thing to go on LOW
var _t := 0.0

func _setup() -> void:
	var c := get_node_or_null("Clouds")
	if c != null:
		_clouds = c.get_children()
	var i := get_node_or_null("SkyIslands")
	if i != null:
		for n in i.get_children():
			_islands.append([n, (n as Node3D).position])
	var v := get_node_or_null("Smoke/Vents")
	if v != null:
		_extras.append(v)

func _animate(delta: float) -> void:
	_t += delta
	for i in _clouds.size():
		(_clouds[i] as Node3D).rotation.y += delta * float(CLOUD_TURN[i % CLOUD_TURN.size()])
	for i in _islands.size():
		(_islands[i][0] as Node3D).position = (_islands[i][1] as Vector3) + Vector3.UP * sin(_t * 0.35 + i * 1.9) * 2.4

func _apply_level() -> void:
	for n in _extras:
		(n as Node3D).visible = effects_enabled and level > 0
	var main := get_node_or_null("Smoke/Crater") as Node3D
	if main != null:
		main.visible = effects_enabled
