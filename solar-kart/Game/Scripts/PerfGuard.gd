class_name PerfGuard
extends Node

## Quality = AUTO: watches the frame rate during a race and moves
## GameSettings.auto_level between LOW / MED / HIGH so the game stays smooth.
## Drops a level after ~4 s below 45 FPS. Raises a level after ~16 s above
## 57 FPS, but never again after it had to drop (no flickering back and forth).

const CHECK := 2.0                 # seconds per FPS sample
const LOW_FPS := 45.0
const HIGH_FPS := 57.0

var _t := 0.0
var _frames := 0
var _low := 0
var _high := 0
var _cool := 6.0                   # ignore the first seconds (loading, first shader compiles)
var _dropped := false

## Adds one guard to the running scene (safe to call more than once).
static func attach(scene: Node) -> void:
	if scene == null or scene.get_node_or_null("PerfGuard") != null:
		return
	var g := PerfGuard.new()
	g.name = "PerfGuard"
	g.process_mode = Node.PROCESS_MODE_ALWAYS
	scene.add_child.call_deferred(g)

func _process(delta: float) -> void:
	if GameSettings.quality != GameSettings.AUTO:
		return
	if _cool > 0.0:
		_cool -= delta
		return
	_t += delta
	_frames += 1
	if _t < CHECK:
		return
	var fps := float(_frames) / _t
	_t = 0.0
	_frames = 0
	if fps < LOW_FPS:
		_low += 1
		_high = 0
	elif fps > HIGH_FPS:
		_high += 1
		_low = 0
	else:
		_low = 0
		_high = 0
	var lvl := GameSettings.level()
	if _low >= 2 and lvl > 0:
		_dropped = true
		_set_level(lvl - 1)
	elif _high >= 8 and not _dropped and lvl < (2 if GameSettings.is_desktop() else 1):
		_set_level(lvl + 1)

func _set_level(l: int) -> void:
	GameSettings.auto_level = l
	_low = 0
	_high = 0
	_cool = 4.0
	GameSettings.apply_scene(get_tree().root)
	print("[perf] AUTO quality -> %s" % ["LOW", "MED", "HIGH"][l])
