class_name PadSlot
extends RefCounted

## Which controller THIS game window listens to. Lets two players on one PC
## (two game windows) each drive with their own pad.
##   ANY      = every pad (normal single-player)
##   0, 1, .. = only that pad
##   KEYBOARD = no pads at all
## Set it in the online lobby (click a window, press a button on its pad),
## or start the game with  -- --pad=1  /  --pad=2  /  --pad=key  /  --pad=any

const ANY := -1
const KEYBOARD := -2
const _NO_PAD := 99                # a device id no pad uses: pad bindings stop matching

static var device := ANY
static var _args_read := false

static func read_args() -> void:
	if _args_read:
		return
	_args_read = true
	for a in OS.get_cmdline_user_args():
		var s := String(a).to_lower()
		if not s.begins_with("--pad="):
			continue
		var v := s.substr(6)
		if v == "key" or v == "keyboard":
			device = KEYBOARD
		elif v == "any":
			device = ANY
		elif v.is_valid_int():
			device = clampi(int(v) - 1, 0, 15)

static func set_device(d: int) -> void:
	device = d
	apply()

## Does this window listen to pad number `d`?
static func accepts(d: int) -> bool:
	return device == ANY or device == d

## Pads this window may read / rumble.
static func pads() -> Array:
	var all := Input.get_connected_joypads()
	if device == ANY:
		return all
	if device == KEYBOARD:
		return []
	return [device] if device in all else []

## Point every pad binding in the InputMap at the chosen pad. Safe to call
## many times; call again after code adds new actions (the kart adds drift/horn).
static func apply() -> void:
	read_args()
	var target := device
	if device == ANY:
		target = -1
	elif device == KEYBOARD:
		target = _NO_PAD
	for action in InputMap.get_actions():
		for e in InputMap.action_get_events(action):
			if not (e is InputEventJoypadButton or e is InputEventJoypadMotion):
				continue
			if e.device == target:
				continue
			InputMap.action_erase_event(action, e)
			var c: InputEvent = e.duplicate()
			c.device = target
			InputMap.action_add_event(action, c)

## Text for menus, e.g. "PAD 2 (Xbox Controller)".
static func label() -> String:
	match device:
		ANY:
			return "ANY PAD"
		KEYBOARD:
			return "KEYBOARD ONLY"
	var nm := Input.get_joy_name(device) if device in Input.get_connected_joypads() else "not connected"
	return "PAD %d  (%s)" % [device + 1, nm]
