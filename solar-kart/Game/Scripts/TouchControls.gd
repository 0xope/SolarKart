extends CanvasLayer

const TiltInput := preload("res://Game/Scripts/TiltInput.gd")

## On-screen controls for phones / tablets. Every layout is an editable node group in
## TouchControls.tscn (move the buttons there):
##   Steer        left / right arrows (hidden while TILT STEERING works)
##   LeftTilt     TILT STEERING on: the left thumb only brakes
##   RightAuto    AUTO GAS on (default): the kart accelerates by itself; drift (big), nitro, brake
##   RightManual  AUTO GAS off: hold GAS (big), brake, nitro, drift
## Each button has an invisible hit shape bigger than its picture (hit_big / hit_small /
## hit_steer in the scene), so a slightly missed thumb still counts.
## On touch devices the bottom HUD widgets are lifted so thumbs don't cover them.
## Size / see-through / tilt sensitivity come from GameSettings (pause menu > CONTROLS);
## apply_settings() re-applies everything live.

@export var hud_lift := 330.0
@export var place_lift := 515.0       # the big "4TH" sits above the right-hand buttons
@export var tilt_full_deg := 26.0     # phone turned this far = full steering lock
@export var tilt_dead_deg := 3.0      # small wobbles near level do nothing
@export var place_lift_per_scale := 40.0   # bigger buttons push the "4TH" up this much more (per +100%)

const LEFT_GROUPS := ["Steer", "LeftTilt"]
const RIGHT_GROUPS := ["RightAuto", "RightManual"]

var _auto_gas := false
var _tilt := false
var _gas_held := false                # we are holding "accelerate" for AUTO GAS
var _tilt_steer := 0.0                # -1..1 we are applying (0 = none)
var _tilt_seen := false               # the sensor has answered at least once
var _scale := 1.0                     # button size actually used (GameSettings.touch_scale, capped)
var _hud_base := {}                   # HUD widget -> [offset_top, offset_bottom] before lifting

func _ready() -> void:
	GameSettings.ensure_loaded()
	process_mode = Node.PROCESS_MODE_ALWAYS     # so pausing can let go of the held actions
	# The settings decide (AUTO = touchscreen found, or ON). The buttons' own "touchscreen
	# only" mode would hide them again on some phones' browsers and with ON on a laptop,
	# so they simply show whenever this layer does.
	for b in find_children("*", "TouchScreenButton", true, false):
		(b as TouchScreenButton).visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
		(b as TouchScreenButton).shape_centered = true
		(b as TouchScreenButton).shape_visible = false
	for c in get_children():
		c.process_mode = Node.PROCESS_MODE_PAUSABLE     # buttons sleep while paused, like before
	get_viewport().size_changed.connect(_apply_size)
	apply_settings()

## Applies every touch setting now: on/off, AUTO GAS, steering, size, see-through.
## The pause menu calls this while the player changes them (live preview).
func apply_settings() -> void:
	var was_visible := visible
	visible = GameSettings.show_touch_controls()
	if not visible:
		_release_all()
		set_process(false)
		_set_hud_lift(0.0, 0.0)
		return
	set_process(true)
	_auto_gas = GameSettings.auto_gas
	_tilt = GameSettings.tilt_steer and TiltInput.supported()
	if _tilt:
		TiltInput.start()
	elif _tilt_steer != 0.0:
		_apply_tilt(0.0)
	_show_layout()
	_apply_size()
	if not was_visible or _hud_base.is_empty():
		call_deferred("_make_room")

## Button size (scaled from each screen corner, so they stay under the thumbs) and
## see-through. The size is capped so the left and right groups never meet.
func _apply_size() -> void:
	var vw := get_viewport().get_visible_rect().size.x
	_scale = minf(GameSettings.touch_scale, maxf(0.6, (vw - 140.0) / 1240.0))
	for n in LEFT_GROUPS + RIGHT_GROUPS:
		var c := get_node_or_null(n) as Control
		if c == null:
			continue
		var sz := Vector2(c.offset_right - c.offset_left, c.offset_bottom - c.offset_top)
		c.pivot_offset = Vector2(0.0 if n in LEFT_GROUPS else sz.x, sz.y)
		c.scale = Vector2.ONE * _scale
		c.modulate.a = GameSettings.touch_opacity
	if not _hud_base.is_empty():
		_make_room()

func _show_layout() -> void:
	var tilt_live := _tilt and _tilt_seen
	_set_visible("Steer", not tilt_live)
	_set_visible("LeftTilt", tilt_live)
	_set_visible("RightAuto", _auto_gas)
	_set_visible("RightManual", not _auto_gas)
	for path in ["RightAuto/Brake", "RightManual/Brake"]:
		_set_visible(path, not tilt_live)        # tilt: the brake moves to the left thumb

func _set_visible(path: String, on: bool) -> void:
	var n := get_node_or_null(path) as CanvasItem
	if n != null:
		n.visible = on

func _process(_delta: float) -> void:
	var paused := get_tree().paused
	# AUTO GAS: hold the accelerator for the player, except while braking (or paused).
	var want_gas := _auto_gas and not paused and not Input.is_action_pressed("brake")
	if want_gas != _gas_held:
		_gas_held = want_gas
		if want_gas:
			Input.action_press("accelerate")
		else:
			Input.action_release("accelerate")
	# TILT STEERING: turn the phone like a steering wheel.
	if _tilt:
		var reading: Variant = TiltInput.angle_deg()
		if reading != null and not _tilt_seen:
			_tilt_seen = true
			_show_layout()          # sensor works: swap the arrows for the left brake
		var steer := 0.0
		if reading != null and not paused:
			var a: float = reading
			var full := tilt_full_deg / clampf(GameSettings.tilt_sens, 0.5, 1.5)   # more sensitive = less turning
			steer = clampf((absf(a) - tilt_dead_deg) / maxf(1.0, full - tilt_dead_deg), 0.0, 1.0) * signf(a)
		_apply_tilt(steer)

func _apply_tilt(steer: float) -> void:
	if is_equal_approx(steer, _tilt_steer):
		return
	_tilt_steer = steer
	if steer > 0.0:
		Input.action_release("steer_left")
		Input.action_press("steer_right", steer)
	elif steer < 0.0:
		Input.action_release("steer_right")
		Input.action_press("steer_left", -steer)
	else:
		Input.action_release("steer_left")
		Input.action_release("steer_right")

func _exit_tree() -> void:
	_release_all()      # never leave the kart (or the next scene) with a stuck pedal or wheel

func _release_all() -> void:
	if _gas_held:
		_gas_held = false
		Input.action_release("accelerate")
	if _tilt_steer != 0.0:
		_apply_tilt(0.0)

## Lifts the speed gauge and the "4TH" badge above the buttons (more for bigger buttons).
func _make_room() -> void:
	if not visible:
		return
	_set_hud_lift(hud_lift * _scale, place_lift + (_scale - 1.0) * place_lift_per_scale)

func _set_hud_lift(gauge_lift: float, place_up: float) -> void:
	var hud := get_tree().root.find_child("RaceHUDExtras", true, false)
	if hud == null:
		return
	for key in ["_gauge", "_place_box"]:
		var c: Variant = hud.get(key)
		if not (c is Control):
			continue
		var ctl := c as Control
		if not _hud_base.has(key):
			_hud_base[key] = [ctl.offset_top, ctl.offset_bottom]
		var lift := place_up if key == "_place_box" else gauge_lift
		ctl.offset_top = float(_hud_base[key][0]) - lift
		ctl.offset_bottom = float(_hud_base[key][1]) - lift
