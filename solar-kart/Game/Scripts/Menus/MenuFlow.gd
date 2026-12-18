extends Node

## Runs the menu: switches between screens with a slide + fade, moves the
## backdrop camera (incl. the garage turntable shot), plays UI sounds, shows
## toasts and fades out into the race.

## Screen order decides the slide direction (later = slides in from the right).
const ORDER := ["title", "mode", "online", "track", "profile", "leaderboard", "garage", "shop", "wallet", "howto", "settings"]
## Where Esc / Android back goes for screens without their own on_back().
const BACK := {"mode": "title", "track": "mode", "online": "mode"}

## Turntable under the kart in the garage (world units).
@export var turntable_radius := 2.4

@onready var _screens := {
	"title": $UI/Root/Title,
	"mode": $UI/Root/Mode,
	"track": $UI/Root/Track,
	"leaderboard": $UI/Root/Leaderboard,
	"garage": $UI/Root/Garage,
	"shop": $UI/Root/Shop,
	"wallet": $UI/Root/Wallet,
	"howto": $UI/Root/HowToPlay,
	"settings": $UI/Root/Settings,
	"profile": $UI/Root/Profile,
}
@onready var _camera: Node = $Backdrop/MenuCamera
@onready var _audio: Node = $ArcadeAudio
@onready var _toast: Control = %Toast
@onready var _toast_label: Label = %ToastLabel
@onready var _fade: ColorRect = %Fade

var _current := "title"
var _busy := false
var _turntable: Node3D
var _ring_mat: StandardMaterial3D
var _preview_trail: CPUParticles3D
var _pad: PadNav
var _overlay: Control = null   # OnboardingScreen or WalletGate, above every screen

func _ready() -> void:
	Engine.time_scale = 1.0
	GameSettings.ensure_loaded()
	PlayerData.ensure_loaded()
	GameSettings.apply_scene(self)
	# Competitive = online match screen (lives next to the other screens).
	var online := preload("res://Game/Scenes/Menus/OnlineScreen.tscn").instantiate() as Control
	online.name = "Online"
	$UI/Root.add_child(online)
	$UI/Root.move_child(online, _screens["mode"].get_index() + 1)
	_screens["online"] = online
	for key in _screens:
		var s: Control = _screens[key]
		s.visible = key == "title"
		if s.has_signal("navigate"):
			s.navigate.connect(show_screen)
		if s.has_signal("toast"):
			s.toast.connect(show_toast)
		if s.has_signal("start_race"):
			s.start_race.connect(_start_race)
		if s.has_signal("garage_focus"):
			s.garage_focus.connect(_on_garage_focus)
		if s.has_signal("garage_preview"):
			s.garage_preview.connect(_on_garage_preview)
		if s.has_signal("garage_horn"):
			s.garage_horn.connect(_on_garage_horn)
	_wire_button_juice($UI/Root)
	get_tree().node_added.connect(_on_node_added)
	_make_turntable()
	_apply_backdrop_loadout()
	_show_world(true)
	_screens["title"].connect("exit_requested", _open_exit_dialog)
	# Gamepad: A select, B back, D-pad / stick move, LB / RB tabs.
	_pad = PadNav.new()
	_pad.name = "PadNav"
	add_child(_pad)
	_pad.setup($UI/Root, _pad_scope, _pad_tabs_allowed)
	_pad.focus_moved.connect(_on_pad_focus)
	_pad.set_hints_left(true)
	_toast.visible = false
	if GameSession.menu_start != "":
		call_deferred("show_screen", GameSession.menu_start)   # e.g. back to the online lobby after a match
		GameSession.menu_start = ""
	if PlayerData.needs_onboarding():
		_open_overlay(OnboardingScreen.new())
	_fade.color.a = 1.0
	create_tween().tween_property(_fade, "color:a", 0.0, 0.6)

func _process(_delta: float) -> void:
	if _turntable != null and _turntable.visible:
		var t := Time.get_ticks_msec() * 0.001
		_turntable.rotation.y = t * 0.6
		_ring_mat.emission_energy_multiplier = 2.0 + sin(t * 3.0) * 0.8

func show_screen(key: String) -> void:
	if _busy or key == _current or not _screens.has(key):
		return
	# Competitive (entry fee + SGA prizes) always needs a wallet: ask first.
	if key == "online" and not PlayerData.wallet_connected:
		_open_wallet_gate()
		return
	_busy = true
	if GameSettings.menu_sounds and _audio != null and _audio.has_method("play_ui_whoosh"):
		_audio.play_ui_whoosh()       # soft swish as the screens slide
	var old: Control = _screens[_current]
	var new: Control = _screens[key]
	var dir := 1.0 if ORDER.find(key) > ORDER.find(_current) else -1.0
	if key == "title" or _current == "title":
		dir = -1.0 if key == "title" else 1.0
	# The main menu has its own 3D world: dip to black while the worlds swap.
	var swap_world := (key == "title") != (_current == "title")
	_current = key
	if not swap_world and _camera.has_method("go_to_shot"):
		_camera.go_to_shot(key)
	_turntable.visible = key == "garage"
	if key != "garage":
		_apply_backdrop_loadout()
	if new.has_method("on_enter"):
		new.on_enter()
	var out := create_tween().set_parallel(true)
	out.tween_property(old, "modulate:a", 0.0, 0.18)
	out.tween_property(old, "position:x", -160.0 * dir, 0.18).set_ease(Tween.EASE_IN)
	if swap_world:
		out.tween_property(_fade, "color:a", 1.0, 0.18)
	await out.finished
	if swap_world:
		_camera.go_to_shot(key)
		_camera.snap()
		_show_world(key == "title")
	old.visible = false
	old.position.x = 0.0
	new.visible = true
	new.modulate.a = 0.0
	new.position.x = 160.0 * dir
	var inn := create_tween().set_parallel(true)
	inn.tween_property(new, "modulate:a", 1.0, 0.25)
	inn.tween_property(new, "position:x", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if swap_world:
		inn.tween_property(_fade, "color:a", 0.0, 0.28)
	await inn.finished
	_busy = false

## Short message under the title banner: one line, an icon that fits the message,
## text shrinks (never wraps) so the panel stays inside the screen.
var _toast_tw: Tween
var _toast_y := NAN

func show_toast(text: String, icon := "") -> void:
	if icon == "":
		var up := text.to_upper()
		icon = "robot" if (up.begins_with("AI") or up.contains(" AI") or up.begins_with("AUTO")) else ("lock" if up.contains("SOON") or up.contains("LOCKED") else ("check" if up.contains("SAVED") or up.contains("WELCOME") else "info"))
	(%ToastIcon as TextureRect).texture = load("res://Game/UI/Arcade/icons/%s.png" % icon)
	_toast_label.text = text.to_upper()
	if GameSettings.menu_sounds and _audio != null and _audio.has_method("play_ui_toast"):
		_audio.play_ui_toast()
	var font := _toast_label.get_theme_font("font")
	var room := get_viewport().get_visible_rect().size.x - 2.0 * 44.0 - 160.0     # screen margins, icon, padding
	var fs := 30
	while fs > 16 and font.get_string_size(_toast_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	_toast_label.add_theme_font_size_override("font_size", fs)
	# Still too long at the smallest size: keep one line, end it with "…" (never wraps,
	# never leaves the screen).
	var too_long := font.get_string_size(_toast_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room
	_toast_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if too_long else TextServer.OVERRUN_NO_TRIMMING
	_toast_label.clip_text = too_long
	_toast_label.custom_minimum_size.x = room if too_long else 0.0
	if _toast_tw != null and _toast_tw.is_valid():
		_toast_tw.kill()
	if is_nan(_toast_y):
		_toast_y = _toast.position.y
	_toast.visible = true
	_toast.modulate.a = 0.0
	_center_toast()
	await get_tree().process_frame
	_center_toast()            # (after the label has its final size)
	_toast.pivot_offset = _toast.size * 0.5
	var y0 := _toast_y
	_toast.position.y = y0 - 24.0
	var tw := create_tween()
	_toast_tw = tw
	tw.set_parallel(true)
	tw.tween_property(_toast, "modulate:a", 1.0, 0.16)
	tw.tween_property(_toast, "position:y", y0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(2.0 if text.length() < 40 else 2.8)
	tw.chain().tween_property(_toast, "modulate:a", 0.0, 0.3)
	tw.chain().tween_callback(func():
		_toast.hide()
		_toast.position.y = y0)

## The toast is anchored to the screen centre; reset_size() alone grows it to the RIGHT
## only (long messages ended up off-centre). Size it to its content, then centre it.
func _center_toast() -> void:
	_toast.reset_size()
	var w := _toast.get_combined_minimum_size().x
	_toast.offset_left = -w * 0.5
	_toast.offset_right = w * 0.5

func _start_race(scene_path: String) -> void:
	if _busy:
		return
	_busy = true
	if _audio != null and _audio.has_method("fade_out_all"):
		_audio.fade_out_all(0.45)     # menu music fades with the picture
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.35)
	await tw.finished
	# The loading screen lives above everything and swaps the scene itself.
	LoadingScreen.start(get_tree(), scene_path)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or _busy:
		return
	get_viewport().set_input_as_handled()
	if GameSettings.menu_sounds and _audio != null and _audio.has_method("play_ui_back"):
		_audio.play_ui_back()   # back has its own, lower sound
	else:
		_on_click()
	if is_instance_valid(_overlay):
		_overlay.call("on_back")
		return
	var s: Control = _screens[_current]
	if s.has_method("on_back"):
		s.on_back()
	elif BACK.has(_current):
		show_screen(BACK[_current])
	elif _current != "title":
		show_screen("title")

# ------------------------------------------------------------------ onboarding / wallet gate
## Full-screen layer over the menu, under the toast and the fade.
func _open_overlay(o: Control) -> void:
	if is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = o
	$UI/Root.add_child(o)
	$UI/Root.move_child(o, _toast.get_index())
	if o.has_signal("finished"):
		o.connect("finished", _on_onboarding_finished)

func _on_onboarding_finished() -> void:
	_overlay = null
	var title: Control = _screens["title"]
	if title.has_method("on_enter"):
		title.on_enter()   # shows the new name + wallet state
	show_toast("WELCOME, %s!" % PlayerData.player_name.to_upper())

func _open_wallet_gate() -> void:
	var g := WalletGate.new()
	g.continue_competitive.connect(_on_gate_continue)
	g.play_free.connect(_on_gate_free)
	g.closed.connect(_on_gate_closed)
	_open_overlay(g)

func _on_gate_continue() -> void:
	_overlay = null
	GameSession.mode = "competitive"
	show_screen("online")

func _on_gate_free() -> void:
	_overlay = null
	GameSession.mode = "free"
	show_screen("track")

func _on_gate_closed() -> void:
	_overlay = null

# ------------------------------------------------------------------ leaving the game
func _open_exit_dialog() -> void:
	var d: Control = preload("res://Game/Scenes/Menus/ExitDialog.tscn").instantiate()
	d.connect("confirmed", _leave_game)
	d.connect("closed", func() -> void: _overlay = null)
	_open_overlay(d)

func _leave_game() -> void:
	if WebBridge.is_web():
		WebBridge.request("exit_game")      # page leaves the game (web/bridge.js)
		if is_instance_valid(_overlay):     # stay usable if the page keeps the game open
			_overlay.queue_free()
		_overlay = null
	else:
		get_tree().quit()

# ------------------------------------------------------------------ world behind the menus
## true = Tropical Ring start line (main menu), false = the menu track with the karts.
func _show_world(ring: bool) -> void:
	$Backdrop.show_ring(ring)
	if _pad != null:
		_pad.set_hints_left(ring)
	for n in [$Backdrop.get_node_or_null("HeroKart"), $Backdrop.get_node_or_null("RivalKart"), _show_kart]:
		if n != null:
			n.visible = not ring
	if not ring and _show_kart != null:      # only one of these two is on show at a time
		var custom := _current_stand == _show_kart
		_show_kart.visible = custom
		$Backdrop.get_node("HeroKart").visible = not custom

# ------------------------------------------------------------------ gamepad
## What the pad can reach right now: the open modal, else the current screen.
func _pad_scope() -> Control:
	if _busy:
		return null
	if is_instance_valid(_overlay):
		return _overlay
	var s: Control = _screens[_current]
	var m: Variant = s.get("_modal")
	if is_instance_valid(m) and m is Control:
		return m as Control
	return s

func _pad_tabs_allowed() -> bool:
	if is_instance_valid(_overlay):
		return false
	var s: Control = _screens[_current]
	return not is_instance_valid(s.get("_modal"))

## Pad focus: little pop on the newly selected control (PadNav plays the tick).
func _on_pad_focus(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := create_tween()
	tw.tween_property(c, "scale", Vector2(1.05, 1.05), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.14)

# ------------------------------------------------------------------ garage turntable
func _make_turntable() -> void:
	_turntable = Node3D.new()
	_turntable.name = "GarageTurntable"
	_turntable.visible = false
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = turntable_radius
	cyl.bottom_radius = turntable_radius
	cyl.height = 0.08
	cyl.radial_segments = 48
	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.06, 0.12, 0.3)
	disc_mat.metallic = 0.4
	disc_mat.roughness = 0.35
	cyl.material = disc_mat
	disc.mesh = cyl
	disc.position.y = 0.03
	_turntable.add_child(disc)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = turntable_radius - 0.12
	torus.outer_radius = turntable_radius + 0.08
	torus.rings = 48
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(0.3, 0.85, 1.0)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.2, 0.75, 1.0)
	_ring_mat.emission_energy_multiplier = 2.0
	torus.material = _ring_mat
	ring.mesh = torus
	ring.position.y = 0.08
	_turntable.add_child(ring)
	for i in 6:
		var light := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.28, 0.06, 0.12)
		box.material = _ring_mat
		light.mesh = box
		var a := TAU * i / 6.0
		light.position = Vector3(cos(a) * (turntable_radius - 0.45), 0.09, sin(a) * (turntable_radius - 0.45))
		light.rotation.y = -a
		_turntable.add_child(light)
	$Backdrop.add_child(_turntable)

## Garage / backdrop: which 3D kart is on show. Starter karts are the backdrop
## models (HeroKart = Red Fury, RivalKart = Sand Hopper); every other kart is
## built on a "ShowKart" stand that takes the hero kart's spot.
var _show_kart: Node3D
var _preview_glow: Node3D
var _current_stand: Node3D

## The node that holds the kart (paint target = its KartModel or itself).
func _stand_for(kart_id: String) -> Node3D:
	var cid := KartStyler.chassis_for(kart_id)
	var hero := $Backdrop.get_node_or_null("HeroKart") as Node3D
	var rival := $Backdrop.get_node_or_null("RivalKart") as Node3D
	var custom := cid != "red_fury" and cid != "sand_hopper"
	if custom and hero != null:
		if _show_kart == null:
			_show_kart = Node3D.new()
			_show_kart.name = "ShowKart"
			$Backdrop.add_child(_show_kart)
		_show_kart.transform = hero.transform
		KartStyler.swap_model(_show_kart, cid)
	if _show_kart != null:
		_show_kart.visible = custom
	if hero != null:
		hero.visible = not custom
	if custom and _show_kart != null:
		_current_stand = _show_kart
	else:
		_current_stand = rival if cid == "sand_hopper" and rival != null else hero
	return _current_stand

static func _paint_target(stand: Node3D) -> Node3D:
	var m := stand.get_node_or_null("KartModel") as Node3D
	return m if m != null else stand

func _on_garage_focus(kart_id: String) -> void:
	var kart := _stand_for(kart_id)
	if kart == null:
		return
	if _camera.has_method("set_focus"):
		_camera.set_focus(kart.global_position)
	_turntable.global_position = kart.global_position

## Garage: show the loadout being edited on the turntable kart.
func _on_garage_preview(kart_id: String, paint_id: String, trail_id: String, glow_id := "") -> void:
	var stand := _stand_for(kart_id)
	_repaint_backdrop(stand, paint_id)
	_set_preview_trail(stand, kart_id, trail_id)
	_set_preview_glow(stand, glow_id)

## Title & other screens: the backdrop shows the kart the player has equipped.
func _apply_backdrop_loadout() -> void:
	var lo := PlayerData.equipped
	var kart_id := str(lo.get("kart", "red_fury"))
	var stand := _stand_for(kart_id)
	_repaint_backdrop(stand, KartStyler.paint_for(lo))
	_set_preview_trail(null, kart_id, "")
	_set_preview_glow(stand, str(lo.get("glow", "")))

## Paint the kart on show; the other backdrop karts keep their factory look.
func _repaint_backdrop(stand: Node3D, paint_id: String) -> void:
	for m in ["HeroKart", "RivalKart"]:
		var n := $Backdrop.get_node_or_null(m) as Node3D
		if n != null and n != stand:
			KartStyler.apply_paint(n, "")
	if stand != null:
		KartStyler.apply_paint(_paint_target(stand), paint_id)

func _set_preview_trail(stand: Node3D, kart_id: String, trail_id: String) -> void:
	if _preview_trail != null:
		_preview_trail.queue_free()
		_preview_trail = null
	if stand == null:
		return
	_preview_trail = KartStyler.make_trail(trail_id)
	if _preview_trail == null:
		return
	_preview_trail.position = Vector3(0, 0.3, KartStyler.rear_z(kart_id))
	_preview_trail.initial_velocity_min = 1.5
	_preview_trail.initial_velocity_max = 3.0
	stand.add_child(_preview_trail)
	_preview_trail.emitting = true

## Garage horn preview: the kart on the turntable honks (3D sound) and sends
## out neon sound rings, with a little squash so it feels like the kart did it.
func _on_garage_horn(horn_id: String) -> void:
	var stand := _current_stand
	if stand == null or not is_instance_valid(stand):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = KartStyler.horn_for(horn_id)
	p.unit_size = 24.0
	p.bus = &"SFX"
	p.position = Vector3(0, 0.8, -1.6)
	stand.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	for i in 3:
		_horn_ring(stand, i * 0.14)
	var body := _paint_target(stand)
	var tw := body.create_tween()
	tw.tween_property(body, "scale", Vector3(1.04, 0.94, 1.04), 0.07)
	tw.tween_property(body, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _horn_ring(stand: Node3D, delay: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(NeonUI.CYAN, 0.9)
	torus.material = m
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.7, 0)
	ring.scale = Vector3.ONE * 0.8
	ring.visible = false
	stand.add_child(ring)
	var tw := ring.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(ring.show)
	tw.tween_property(ring, "scale", Vector3.ONE * 3.4, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.75)
	tw.tween_callback(ring.queue_free)

func _set_preview_glow(stand: Node3D, glow_id: String) -> void:
	if _preview_glow != null:
		_preview_glow.queue_free()
		_preview_glow = null
	if stand == null:
		return
	_preview_glow = KartStyler.make_glow(glow_id)
	if _preview_glow != null:
		stand.add_child(_preview_glow)

# ------------------------------------------------------------------ button juice
## Hover pop + click sounds for every button in the menu, including ones the
## screens create later (rows, cards, modals).
func _wire_button_juice(node: Node) -> void:
	for child in node.get_children():
		if child is BaseButton:
			_juice(child as BaseButton)
		_wire_button_juice(child)

func _on_node_added(n: Node) -> void:
	if n is BaseButton and $UI/Root.is_ancestor_of(n):
		_juice(n as BaseButton)

func _juice(b: BaseButton) -> void:
	if b.has_meta("juiced"):
		return
	b.set_meta("juiced", true)
	b.mouse_entered.connect(_on_hover.bind(b))
	b.mouse_exited.connect(_on_unhover.bind(b))
	b.pressed.connect(_on_click)
	b.button_down.connect(_on_press_down.bind(b))
	b.button_up.connect(_on_press_up.bind(b))

func _on_hover(b: Control) -> void:
	if (b as BaseButton).disabled:
		return
	if GameSettings.menu_sounds and _audio != null and _audio.has_method("play_ui_hover"):
		_audio.play_ui_hover()
	b.pivot_offset = b.size * 0.5
	create_tween().tween_property(b, "scale", Vector2(1.04, 1.04), 0.1)

func _on_unhover(b: Control) -> void:
	if is_instance_valid(b):
		create_tween().tween_property(b, "scale", Vector2.ONE, 0.1)

## Tactile press: buttons squash while held and spring back on release.
func _on_press_down(b: Control) -> void:
	if (b as BaseButton).disabled:
		return
	b.pivot_offset = b.size * 0.5
	create_tween().tween_property(b, "scale", Vector2(0.95, 0.95), 0.05)

func _on_press_up(b: Control) -> void:
	if is_instance_valid(b):
		create_tween().tween_property(b, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_click() -> void:
	if GameSettings.menu_sounds and _audio != null and _audio.has_method("play_ui_click"):
		_audio.play_ui_click()
