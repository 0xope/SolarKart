class_name PerfGuard
extends Node

## Quality = AUTO: watches the frame rate during a race and moves
## GameSettings.auto_level between LOW / MED / HIGH so the game stays smooth.
## Drops a level after ~4 s below 52 FPS (target: 50-60 on every device). Raises a
## level after ~16 s above 57 FPS, but never again after it had to drop (no flickering
## back and forth). Still slow on LOW -> GameSettings.saver (smaller world picture).
##
## F3 (or starting the game with -- --perf) shows a performance overlay:
## CPU / physics / GPU time per frame, draw calls, render scale, renderer, GPU.
## Whichever time is biggest is what makes the game slow.

const CHECK := 2.0                 # seconds per FPS sample
const LOW_FPS := 52.0
const HIGH_FPS := 57.0

var _t := 0.0
var _frames := 0
var _low := 0
var _high := 0
var _cool := 6.0                   # ignore the first seconds (loading, first shader compiles)
var _dropped := false
var _overlay: Label
var _ov_t := 0.0

## Adds one guard to the running scene (safe to call more than once).
static func attach(scene: Node) -> void:
	if scene == null or scene.get_node_or_null("PerfGuard") != null:
		return
	var g := PerfGuard.new()
	g.name = "PerfGuard"
	g.process_mode = Node.PROCESS_MODE_ALWAYS
	scene.add_child.call_deferred(g)

func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if "--perf" in OS.get_cmdline_user_args():
		_toggle_overlay()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F3:
		_toggle_overlay()

func _toggle_overlay() -> void:
	if _overlay != null:
		_overlay.get_parent().queue_free()
		_overlay = null
		return
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_overlay = Label.new()
	_overlay.position = Vector2(24, 200)
	_overlay.add_theme_font_size_override("font_size", 20)
	_overlay.add_theme_color_override("font_color", Color("7dff7a"))
	_overlay.add_theme_color_override("font_outline_color", Color.BLACK)
	_overlay.add_theme_constant_override("outline_size", 6)
	layer.add_child(_overlay)

func _update_overlay(delta: float) -> void:
	_ov_t += delta
	if _overlay == null or _ov_t < 0.5:
		return
	_ov_t = 0.0
	var rid := get_viewport().get_viewport_rid()
	var cpu_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var rcpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	# With the pixel filter on, the world is drawn in PixelView's small picture: add it.
	for v in get_tree().root.find_children("World", "SubViewport", true, false):
		var vr: RID = (v as SubViewport).get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vr, true)
		rcpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(vr)
		gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(vr)
	var worst := maxf(maxf(cpu_ms + phys_ms, rcpu_ms), gpu_ms)
	var verdict := "GPU (graphics card)" if worst == gpu_ms else ("RENDER CPU" if worst == rcpu_ms else "PROCESS (scripts + drawing)")
	_overlay.text = "\n".join([
		"FPS %d   (F3 to hide)" % Engine.get_frames_per_second(),
		"PROCESS (scripts + draw) %.1f ms   PHYSICS %.1f ms" % [cpu_ms, phys_ms],
		"RENDER CPU %.1f ms   GPU %.1f ms" % [rcpu_ms, gpu_ms],
		"SLOWEST: " + verdict,
		"DRAW CALLS %d   OBJECTS %d   TRIANGLES %dk" % [
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)],
		"NODES %d   PHYSICS STEPS/FRAME MAX %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Engine.max_physics_steps_per_frame],
		"QUALITY %s%s   3D SCALE %.2f   PIXEL VIEW %s   SCREEN %dx%d" % [["LOW", "MED", "HIGH"][GameSettings.level()],
			" (AUTO)" if GameSettings.quality == GameSettings.AUTO else "", get_tree().root.scaling_3d_scale,
			"ON" if get_tree().root.disable_3d else "OFF", get_tree().root.size.x, get_tree().root.size.y],
		"%s  |  %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()],
		gpu_info(),
	])

static var _gpu_info := ""

## The real graphics card behind the browser (Godot only sees "WebKit WebGL").
## SwiftShader / llvmpipe / Basic Render = the browser draws with the CPU: graphics
## acceleration is off or blocked, and the game can never run smoothly like that.
static func gpu_info() -> String:
	if _gpu_info != "":
		return _gpu_info
	if not OS.has_feature("web"):
		_gpu_info = "GPU %s  |  CPU CORES %d" % [RenderingServer.get_video_adapter_name(), OS.get_processor_count()]
		return _gpu_info
	var js := """(() => { try {
		const gl = document.createElement('canvas').getContext('webgl2') || document.createElement('canvas').getContext('webgl');
		const ext = gl && gl.getExtension('WEBGL_debug_renderer_info');
		const r = ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : (gl ? gl.getParameter(gl.RENDERER) : 'NO WEBGL');
		return String(r) + '|' + (navigator.hardwareConcurrency || 0) + '|' + (document.hidden ? 'HIDDEN' : 'VISIBLE');
	} catch (e) { return 'UNKNOWN|0|'; } })()"""
	var parts := str(JavaScriptBridge.eval(js, true)).split("|")
	var gpu := parts[0] if parts.size() > 0 else "UNKNOWN"
	var cores := parts[1] if parts.size() > 1 else "?"
	var low := gpu.to_lower()
	var soft := "swiftshader" in low or "llvmpipe" in low or "basic render" in low or "software" in low
	_gpu_info = ("!! SOFTWARE RENDERING: turn on graphics acceleration in the browser  |  " if soft else "") \
		+ "GPU %s  |  CPU CORES %s" % [gpu.left(70), cores]
	return _gpu_info

func _process(delta: float) -> void:
	_update_overlay(delta)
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
	elif _low >= 2 and lvl == 0 and not GameSettings.saver:
		_dropped = true
		GameSettings.saver = true
		_set_level(0)
		print("[perf] AUTO quality -> LOW + saver (world drawn at 3/4 size)")
	elif _high >= 8 and not _dropped and lvl < (2 if GameSettings.is_desktop() else 1):
		_set_level(lvl + 1)

func _set_level(l: int) -> void:
	GameSettings.auto_level = l
	_low = 0
	_high = 0
	_cool = 4.0
	GameSettings.apply_scene(get_tree().root)
	print("[perf] AUTO quality -> %s" % ["LOW", "MED", "HIGH"][l])
