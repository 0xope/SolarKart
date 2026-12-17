class_name PadNav
extends Node

## Gamepad (and keyboard arrow) navigation for any UI tree.
##
## Add one as a child of a menu / overlay and call setup(). It:
##   - maps the pad: A = select, B = back, D-pad / left stick = move,
##     LB / RB = switch tabs, START = pause (see ensure_actions)
##   - smooth movement: the stick has its own dead zone with hysteresis (no
##     double jumps), and holding the stick / D-pad auto-repeats like a console
##   - only lets controls inside the current "scope" take focus (the visible
##     screen, or the open modal) so focus never wanders behind a popup
##   - works inside SubViewports too (e.g. the pixel-art results screen)
##   - puts focus on a sensible default when a screen / modal opens, and
##     remembers the last focused control per screen
##   - ignores A for a moment after a screen opens, so a button you were
##     still mashing (e.g. nitro) can't press something by accident
##   - draws a gliding pixel focus frame + console-style button hints
##   - hides all of that again as soon as the mouse or a finger is used
##
## Anything that should be selectable but isn't a Button / Slider (e.g. a
## clickable panel) opts in with  control.set_meta("pad_focus", true)  and
## handles "ui_accept" in its gui_input.

signal focus_moved(control: Control)
## B pressed while this scope is open and nothing else used it (optional).
signal back_pressed

const TAB_LIKE := [&"GoldButton", &"TabButton", &"", &"ArcThumb", &"ArcThumbOn", &"ArcVote", &"ArcVoteOn"]
## The picked one in such a row.
const TAB_ON := [&"GoldButton", &"ArcThumbOn", &"ArcVoteOn"]
const STICK_ON := 0.6           # stick must pass this to move...
const STICK_OFF := 0.35         # ...and come back under this before it can move again
const REPEAT_DELAY := 0.38      # hold this long before auto-repeat starts
const REPEAT_RATE := 0.085      # then move every this many seconds
const ACCEPT_GRACE := 0.45      # A is ignored this long after a scope opens

## Names that win the default focus when a scope opens (first match).
var default_names: PackedStringArray = ["PlayButton", "StartButton", "FreeButton", "FindButton", "ResumeButton", "AgainButton", "CancelExit"]
## Race scenes: drop focus while no scope is open, so A (= nitro) can't
## "click" a HUD button that kept focus after a mouse click.
var release_when_idle := false
## Extra hint shown in the hint bar for this scope, e.g. "[Y] RACE AGAIN".
var extra_hint := ""
## What B does in the current scope (hint bar text).
var back_hint := "BACK"
## True while the player is using a pad / arrow keys.
var pad_mode := false

var _root: Node
var _scope_cb: Callable
var _tabs_cb: Callable
var _scope: Control
var _scope_id := 0
var _scope_age := 0.0
var _last_focus := {}
var _scan_t := 0.0
var _tabs: Array = []
var _layer: CanvasLayer
var _ring: FocusRing
var _hints: HBoxContainer
var _audio: Node
var _last_us := 0
# held-direction auto repeat
var _stick := Vector2i.ZERO
var _hold := Vector2i.ZERO
var _hold_t := 0.0
var _rep_t := 0.0

## root: subtree whose controls are managed.  scope_cb: () -> Control or null.
## tabs_cb (optional): () -> bool, whether LB/RB may switch tabs right now.
func setup(root: Node, scope_cb: Callable, tabs_cb := Callable()) -> void:
	_root = root
	_scope_cb = scope_cb
	_tabs_cb = tabs_cb

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_actions()
	_last_us = Time.get_ticks_usec()
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_ring = FocusRing.new()
	_layer.add_child(_ring)
	_hints = HBoxContainer.new()
	_hints.add_theme_constant_override("separation", 26)
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hints.offset_right = -30
	_hints.offset_bottom = -20
	_hints.visible = false
	_layer.add_child(_hints)

# ------------------------------------------------------------------ input map
## Adds the pad bindings the UI needs (safe to call many times).
static func ensure_actions() -> void:
	_bind_button("ui_accept", JOY_BUTTON_A)
	_bind_button("ui_cancel", JOY_BUTTON_B)
	_bind_button("ui_up", JOY_BUTTON_DPAD_UP)
	_bind_button("ui_down", JOY_BUTTON_DPAD_DOWN)
	_bind_button("ui_left", JOY_BUTTON_DPAD_LEFT)
	_bind_button("ui_right", JOY_BUTTON_DPAD_RIGHT)
	# The stick is read by PadNav itself (dead zone + hysteresis + repeat);
	# Godot's own stick bindings fire twice when the stick wobbles at the edge.
	for a in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)
	_bind_button("ui_tab_prev", JOY_BUTTON_LEFT_SHOULDER)
	_bind_button("ui_tab_next", JOY_BUTTON_RIGHT_SHOULDER)
	_bind_key("ui_tab_prev", KEY_Q)
	_bind_key("ui_tab_next", KEY_E)
	_bind_button("pause_menu", JOY_BUTTON_START)
	_bind_button("ui_alt", JOY_BUTTON_Y)

static func _action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.5)

static func _bind_button(action: String, button: JoyButton) -> void:
	_action(action)
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == button:
			return
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

static func _bind_key(action: String, key: Key) -> void:
	_action(action)
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and (e as InputEventKey).physical_keycode == key:
			return
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)

# ------------------------------------------------------------------ helpers
## The viewport the scope's controls live in (may be a SubViewport).
func _vp() -> Viewport:
	if _scope != null and is_instance_valid(_scope) and _scope.is_inside_tree():
		return _scope.get_viewport()
	return get_viewport()

func _focus_owner() -> Control:
	return _vp().gui_get_focus_owner()

func _sfx(kind: String) -> void:
	if _audio == null or not is_instance_valid(_audio):
		_audio = get_tree().root.find_child("ArcadeAudio", true, false)
	if _audio == null:
		return
	if kind == "move" and _audio.has_method("play_ui_hover"):
		_audio.play_ui_hover()
	elif kind == "click" and _audio.has_method("play_ui_click"):
		_audio.play_ui_click()

## Sends a UI action as if the button had been pressed (used for stick + repeat).
func _send(action: String) -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)

func _dir_action(d: Vector2i) -> String:
	if d.y < 0:
		return "ui_up"
	if d.y > 0:
		return "ui_down"
	return "ui_left" if d.x < 0 else "ui_right"

# ------------------------------------------------------------------ device switching
func _input(event: InputEvent) -> void:
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and not PadSlot.accepts(event.device):
		return                                    # another window's pad
	var to_pad := false
	if event is InputEventJoypadButton and event.pressed:
		to_pad = true
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > STICK_ON:
		to_pad = true
	elif event is InputEventKey and event.pressed and (event as InputEventKey).keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_TAB]:
		to_pad = true
	elif (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 3.0) \
			or event is InputEventScreenTouch or (event is InputEventMouseButton and event.pressed):
		pad_mode = false
		return
	if not to_pad:
		return
	var was_pad := pad_mode
	pad_mode = true          # remember the device even while no UI is open (e.g. racing)
	if _scope == null:
		return
	# Grace period: a button still being mashed when the screen opened does nothing.
	if event.is_action_pressed("ui_accept") and _scope_age < ACCEPT_GRACE:
		get_viewport().set_input_as_handled()
		return
	if not was_pad or not _focus_in_scope():
		_refresh()
		# First press only "wakes up" the cursor if nothing in the scope had focus.
		if not _focus_in_scope():
			_focus_default()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_tab_prev"):
		_cycle_tab(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_tab_next"):
		_cycle_tab(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		var f := _focus_owner()
		if f != null:
			_press_fx(f)
	elif event.is_action_pressed("ui_cancel") and back_pressed.get_connections().size() > 0:
		back_pressed.emit()
		get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ per frame
func _process(_delta: float) -> void:
	# Real time: menus keep the same feel during slow-motion / pause.
	var now := Time.get_ticks_usec()
	var delta := minf(float(now - _last_us) / 1000000.0, 0.1)
	_last_us = now
	var s: Control = null
	if _scope_cb.is_valid():
		s = _scope_cb.call() as Control
	if s != null and (not is_instance_valid(s) or not s.is_visible_in_tree()):
		s = null
	var sid := s.get_instance_id() if s != null else 0
	if sid != _scope_id:
		_scope_id = sid
		_scan_t = 0.0
		_scope_age = 0.0
		_ring.snap = true
	_scope = s
	_scope_age += delta
	if _scope == null:
		_ring.visible = false
		_hints.visible = false
		if release_when_idle:
			var held := get_viewport().gui_get_focus_owner()
			if held != null and _root != null and _root.is_ancestor_of(held):
				held.release_focus()
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.25
		_refresh()
	_update_stick(delta)
	if not pad_mode:
		_ring.visible = false
		_hints.visible = false
		return
	if not _focus_in_scope():
		_focus_default()
	var f := _focus_owner()
	if f != null and _focus_in_scope():
		_last_focus[_scope.get_instance_id()] = f
		_ring.follow(_screen_rect(f), delta)
	else:
		_ring.visible = false
	_update_hints()

## Left stick (any pad) with hysteresis + hold-to-repeat for stick and D-pad.
func _update_stick(delta: float) -> void:
	var v := Vector2.ZERO
	for d in PadSlot.pads():
		var a := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
		if a.length() > v.length():
			v = a
	var dir := Vector2i.ZERO
	var on := STICK_OFF if _stick != Vector2i.ZERO else STICK_ON
	if v.length() > on:
		if absf(v.x) > absf(v.y):
			dir = Vector2i(1 if v.x > 0.0 else -1, 0)
		else:
			dir = Vector2i(0, 1 if v.y > 0.0 else -1)
	var stick_moved := dir != _stick and dir != Vector2i.ZERO
	_stick = dir
	# D-pad held? (keyboard arrows already repeat by themselves)
	var pad := Vector2i.ZERO
	for d in PadSlot.pads():
		if Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_UP):
			pad = Vector2i(0, -1)
		elif Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_DOWN):
			pad = Vector2i(0, 1)
		elif Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_LEFT):
			pad = Vector2i(-1, 0)
		elif Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_RIGHT):
			pad = Vector2i(1, 0)
	var held := _stick if _stick != Vector2i.ZERO else pad
	if stick_moved and pad_mode:
		if _focus_in_scope():
			_send(_dir_action(_stick))      # first stick flick = one step
		else:
			_focus_default()
	if held != _hold:
		_hold = held
		_hold_t = 0.0
		_rep_t = 0.0
		return
	if _hold == Vector2i.ZERO or not pad_mode:
		return
	_hold_t += delta
	if _hold_t < REPEAT_DELAY:
		return
	_rep_t -= delta
	if _rep_t <= 0.0:
		_rep_t = REPEAT_RATE
		if _hold != Vector2i.ZERO and not (_focus_owner() is Slider):
			_send(_dir_action(_hold))

func _focus_in_scope() -> bool:
	if _scope == null:
		return false
	var f := _focus_owner()
	return f != null and _scope.is_ancestor_of(f) and f.is_visible_in_tree() \
		and f.focus_mode != Control.FOCUS_NONE

## Control rect in screen (main viewport) pixels, through any SubViewports.
static func _screen_rect(c: Control) -> Rect2:
	var r := c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
	var vp := c.get_viewport()
	while vp is SubViewport and vp.get_parent() is SubViewportContainer:
		var box := vp.get_parent() as SubViewportContainer
		var k := float(box.stretch_shrink) if box.stretch else 1.0
		r = Rect2(r.position * k, r.size * k)
		r = box.get_global_transform_with_canvas() * r
		vp = box.get_viewport()
	return r

# ------------------------------------------------------------------ scope scan
func _is_candidate(n: Node) -> bool:
	return n is BaseButton or n is Slider or (n is Control and n.has_meta("pad_focus"))

## Only controls inside the scope may take focus; everything else is locked out.
func _refresh() -> void:
	if _root == null or _scope == null:
		return
	var stack: Array[Node] = [_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not _is_candidate(n):
			if n is ScrollContainer and _scope.is_ancestor_of(n):
				(n as ScrollContainer).follow_focus = true
			continue
		var c := n as Control
		var ok := _scope.is_ancestor_of(c) and c.is_visible_in_tree() \
			and not (c is BaseButton and (c as BaseButton).disabled)
		c.focus_mode = Control.FOCUS_ALL if ok else Control.FOCUS_NONE
		if not c.has_meta("pad_ready"):
			c.set_meta("pad_ready", true)
			c.add_theme_stylebox_override("focus", StyleBoxEmpty.new())   # the frame replaces it
			c.focus_entered.connect(_on_focus_entered.bind(c))
	_tabs = _find_tabs()

func _on_focus_entered(c: Control) -> void:
	if not pad_mode:
		return
	_sfx("move")
	Haptics.play("ui_move")
	focus_moved.emit(c)

## Little squash on the pressed control (the ring pulses too).
func _press_fx(c: Control) -> void:
	_ring.flash()
	Haptics.play("ui_press")
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(c, "scale", Vector2(0.94, 0.94), 0.05)
	tw.tween_property(c, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _candidates() -> Array[Control]:
	var out: Array[Control] = []
	var stack: Array[Node] = [_scope]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n != _scope and _is_candidate(n) and (n as Control).focus_mode != Control.FOCUS_NONE \
				and (n as Control).is_visible_in_tree():
			out.append(n as Control)
	return out

func _focus_default() -> void:
	if _scope == null:
		return
	var saved: Variant = _last_focus.get(_scope.get_instance_id())
	if is_instance_valid(saved):
		var sc := saved as Control
		if _scope.is_ancestor_of(sc) and sc.is_visible_in_tree() and sc.focus_mode != Control.FOCUS_NONE:
			sc.grab_focus()
			return
	var cands := _candidates()
	if cands.is_empty():
		return
	for want in default_names:
		for c in cands:
			if String(c.name) == want:
				c.grab_focus()
				return
	# otherwise: reading order (top-left first), skipping Back / Close buttons
	cands.sort_custom(_reading_order)
	for c in cands:
		var nm := String(c.name).to_lower()
		if not nm.begins_with("back") and not (c is Button and (c as Button).text.strip_edges().to_upper() == "CLOSE"):
			c.grab_focus()
			return
	cands[0].grab_focus()

static func _reading_order(a: Control, b: Control) -> bool:
	var ra := a.get_global_rect()
	var rb := b.get_global_rect()
	if absf(ra.position.y - rb.position.y) > 30.0:
		return ra.position.y < rb.position.y
	return ra.position.x < rb.position.x

# ------------------------------------------------------------------ LB / RB tabs
## A tab row = 3+ sibling buttons where exactly one is the gold (active) one.
func _find_tabs() -> Array:
	if _tabs_cb.is_valid() and not bool(_tabs_cb.call()):
		return []
	var best: Array = []
	var best_y := INF
	var stack: Array[Node] = [_scope]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.has_meta("pad_no_tabs"):     # e.g. a settings selector, not screen tabs
			for c in n.get_children():
				stack.append(c)
			continue
		var btns: Array = []
		var gold := 0
		var tab_like := true
		for c in n.get_children():
			stack.append(c)
			if c is Button and (c as Button).visible:
				btns.append(c)
				var v := (c as Button).theme_type_variation
				if v in TAB_ON:
					gold += 1
				elif not v in TAB_LIKE:
					tab_like = false
		if btns.size() >= 3 and gold == 1 and tab_like and n is CanvasItem and (n as CanvasItem).is_visible_in_tree():
			var y := (btns[0] as Control).get_global_rect().position.y
			if y < best_y:
				best_y = y
				best = btns
	return best

func _cycle_tab(dir: int) -> void:
	if _tabs.size() < 3:
		return
	var cur := 0
	for i in _tabs.size():
		if (_tabs[i] as Button).theme_type_variation in TAB_ON:
			cur = i
	var f := _focus_owner()
	var nxt := _tabs[wrapi(cur + dir, 0, _tabs.size())] as Button
	nxt.pressed.emit()
	if f == null or f in _tabs:
		nxt.grab_focus()
	_tabs = _find_tabs()

# ------------------------------------------------------------------ hint bar
## Bottom-left instead of bottom-right (the main menu has EXIT GAME on the right).
func set_hints_left(on: bool) -> void:
	_hints.set_anchors_preset(Control.PRESET_BOTTOM_LEFT if on else Control.PRESET_BOTTOM_RIGHT)
	_hints.grow_horizontal = Control.GROW_DIRECTION_END if on else Control.GROW_DIRECTION_BEGIN
	_hints.offset_left = 44.0 if on else -30.0
	_hints.offset_right = 44.0 if on else -30.0
	_hints.offset_top = -44.0 if on else -20.0
	_hints.offset_bottom = -44.0 if on else -20.0

func _update_hints() -> void:
	var want: Array = [["A", "SELECT"], ["B", back_hint]]
	if _tabs.size() >= 3:
		want.append(["LB", "RB"])
	if extra_hint != "":
		want.append(["Y", extra_hint])
	var key := str(want)
	if _hints.get_meta("key", "") != key:
		_hints.set_meta("key", key)
		for c in _hints.get_children():
			c.queue_free()
		for h in want:
			if h[0] == "LB":
				_hints.add_child(_hint_item(["LB", "RB"], "TABS"))
			else:
				_hints.add_child(_hint_item([h[0]], str(h[1])))
	_hints.visible = true

func _hint_item(glyphs: Array, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for g in glyphs:
		var gl := PadGlyph.new()
		gl.glyph = str(g)
		row.add_child(gl)
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 22
	ls.outline_size = 8
	ls.outline_color = Color(0.02, 0.03, 0.1)
	l.label_settings = ls
	l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	return row


## Console-style button glyph: coloured circle (A/B/X/Y) or pill (LB/RB).
class PadGlyph:
	extends Control

	var glyph := "A"

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(52 if glyph.length() > 1 else 36, 36)

	func _draw() -> void:
		var col: Color = {"A": Color(0.35, 0.85, 0.35), "B": Color(0.95, 0.35, 0.3), "X": Color(0.3, 0.6, 1.0),
			"Y": Color(1.0, 0.8, 0.2)}.get(glyph, Color(0.55, 0.6, 0.75))
		var r := Rect2(Vector2.ZERO, size)
		if glyph.length() > 1:
			draw_rect(r.grow(2.0), Color(0.02, 0.03, 0.1))
			draw_rect(r, col)
		else:
			var c := size * 0.5
			draw_circle(c, size.y * 0.5 + 2.0, Color(0.02, 0.03, 0.1))
			draw_circle(c, size.y * 0.5, col)
		var f := get_theme_default_font()
		var fs := 18 if glyph.length() > 1 else 22
		var w := f.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2((size.x - w) * 0.5, size.y * 0.5 + fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.02, 0.03, 0.1))


## Gliding pixel-style focus frame drawn above the UI.
class FocusRing:
	extends Control

	var snap := true
	var _rect := Rect2()
	var _t := 0.0
	var _flash := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func flash() -> void:
		_flash = 1.0

	func follow(target: Rect2, delta: float) -> void:
		var r := target.grow(8.0)
		if snap or not visible:
			_rect = r
			snap = false
		else:
			# critically-damped glide: quick, no overshoot, frame-rate independent
			var k := 1.0 - exp(-26.0 * delta)
			_rect = Rect2(_rect.position.lerp(r.position, k), _rect.size.lerp(r.size, k))
		_t += delta
		_flash = maxf(0.0, _flash - delta * 4.0)
		position = Vector2.ZERO
		size = get_viewport_rect().size
		visible = true
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.65 + 0.35 * sin(_t * 6.0)
		var r := _rect.grow(-2.0 * _flash)
		var gold := Color(1.0, 0.8 + 0.2 * _flash, 0.15 + 0.85 * _flash, 0.6 + 0.4 * maxf(pulse, _flash))
		# soft outer glow + chunky gold frame
		draw_rect(r.grow(5.0), Color(1.0, 0.85, 0.3, 0.16 * pulse + 0.3 * _flash), false, 5.0)
		draw_rect(r, gold, false, 5.0)
		# white pixel corner brackets that breathe outwards
		var arm := minf(26.0, minf(r.size.x, r.size.y) * 0.35)
		var w := Color(1, 1, 1, 0.95)
		var t := 6.0
		var out := 2.0 * pulse
		for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
			var sx := 1.0 if corner.x == r.position.x else -1.0
			var sy := 1.0 if corner.y == r.position.y else -1.0
			var o: Vector2 = corner + Vector2(-(t * 0.5 + out) * sx, -(t * 0.5 + out) * sy)
			draw_rect(Rect2(o.x if sx > 0 else o.x - arm, o.y if sy > 0 else o.y - t, arm, t), w)
			draw_rect(Rect2(o.x if sx > 0 else o.x - t, o.y if sy > 0 else o.y - arm, t, arm), w)
