extends Node3D

## The five start lights. They listen to the RaceManager's existing countdown
## signals (3, 2, 1, GO!) and only change colour: no timers of their own decide
## anything about the race.

const DARK := Color(0.10, 0.12, 0.20)
const RED := Color(1.0, 0.16, 0.12)
const GREEN := Color(0.25, 1.0, 0.38)
## How many lamps are lit on each count, from the outside in.
const PATTERN := {"3": [1, 5], "2": [1, 2, 4, 5], "1": [1, 2, 3, 4, 5]}

## Lamp colour before and after the countdown.
@export var idle := Color(0.30, 0.85, 1.0)
## Colour of the lamps that are lit during 3, 2, 1.
@export var lit := RED
## Colour of all five lamps on GO!
@export var go := GREEN
## How strongly the idle lamps breathe (0 = steady).
@export_range(0.0, 1.0) var pulse := 0.0

var _lamps: Array = []
var _fade: Tween
var _idling := true
var _t := 0.0

func _ready() -> void:
	for i in 5:
		var lamp := get_node_or_null("Lamp%d" % (i + 1)) as MeshInstance3D
		if lamp == null:
			continue
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp.material_override = mat
		_lamps.append(mat)
	_set_all(idle)
	set_process(pulse > 0.0)
	var rm := get_tree().root.find_child("RaceManager", true, false)
	if rm != null and rm.has_signal("countdown_tick"):
		rm.connect("countdown_tick", _on_count)
		rm.connect("race_started", _on_started)

## Idle lamps breathe one after the other, like a slow wave.
func _process(delta: float) -> void:
	_t += delta
	if not _idling:
		return
	for i in _lamps.size():
		var k := 1.0 - pulse * (0.5 + 0.5 * sin(_t * 2.4 - i * 0.7))
		(_lamps[i] as StandardMaterial3D).albedo_color = Color(idle.r * k, idle.g * k, idle.b * k)

func _on_count(text: String) -> void:
	_idling = false
	if _fade != null:
		_fade.kill()                  # race restarted while the lamps were fading back
	if text == "GO!":
		_set_all(go)
		return
	var on: Array = PATTERN.get(text, [])
	for i in _lamps.size():
		(_lamps[i] as StandardMaterial3D).albedo_color = lit if (i + 1) in on else DARK

func _on_started() -> void:
	_fade = create_tween().set_parallel(true)
	for m in _lamps:
		_fade.tween_property(m, "albedo_color", idle, 0.5).set_delay(4.0)
	_fade.chain().tween_callback(func(): _idling = true)

func _set_all(c: Color) -> void:
	for m in _lamps:
		(m as StandardMaterial3D).albedo_color = c
