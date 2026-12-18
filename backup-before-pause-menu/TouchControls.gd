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

@export var hud_lift := 330.0
@export var place_lift := 515.0       # the big "4TH" sits above the right-hand buttons
@export var tilt_full_deg := 26.0     # phone turned this far = full steering lock
@export var tilt_dead_deg := 3.0      # small wobbles near level do nothing

var _auto_gas := false
var _tilt := false
var _gas_held := false                # we are holding "accelerate" for AUTO GAS
var _tilt_steer := 0.0                # -1..1 we are applying (0 = none)
var _tilt_seen := false               # the sensor has answered at least once

func _ready() -> void:
	GameSettings.ensure_loaded()
	visible = GameSettings.show_touch_controls()
	process_mode = Node.PROCESS_MODE_ALWAYS     # so pausing can let go of the held actions
	if not visible:
		set_process(false)
		return
	# The settings already decided (AUTO = touchscreen found, or ON). The buttons' own
	# "touchscreen only" mode would hide them again on some phones' browsers and with ON
	# on a laptop, so they simply show whenever this layer does.
	for b in find_children("*", "TouchScreenButton", true, false):
		(b as TouchScreenButton).visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
		(b as TouchScreenButton).shape_centered = true
		(b as TouchScreenButton).shape_visible = false
	for c in get_children():
		c.process_mode = Node.PROCESS_MODE_PAUSABLE     # buttons sleep while paused, like before
	apply_settings()
	call_deferred("_make_room")

## Shows the layout for the current AUTO GAS / TILT STEERING settings.
func apply_settings() -> void:
	_auto_gas = GameSettings.auto_gas
	_tilt = GameSettings.tilt_steer and TiltInput.supported()
	if _tilt:
		TiltInput.start()
	_show_layout()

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
			steer = clampf((absf(a) - tilt_dead_deg) / maxf(1.0, tilt_full_deg - tilt_dead_deg), 0.0, 1.0) * signf(a)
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
	# never leave the kart (or the next scene) with a stuck pedal or wheel
	if _gas_held:
		Input.action_release("accelerate")
	if _tilt_steer != 0.0:
		_apply_tilt(0.0)

func _make_room() -> void:
	var hud := get_tree().root.find_child("RaceHUDExtras", true, false)
	if hud == null:
		return
	for key in ["_gauge", "_place_box"]:
		var c: Variant = hud.get(key)
		if c is Control:
			var lift := place_lift if key == "_place_box" else hud_lift
			(c as Control).offset_top -= lift
			(c as Control).offset_bottom -= lift
