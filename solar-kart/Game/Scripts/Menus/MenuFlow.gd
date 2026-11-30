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

func _ready() -> void:
	Engine.time_scale = 1.0
	GameSettings.ensure_loaded()
	PlayerData.ensure_loaded()
	GameSettings.apply_scene(self)
	# Competitive = online match screen (built in code, lives next to the other screens).
	var online := OnlineScreen.new()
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
	_wire_button_juice($UI/Root)
	get_tree().node_added.connect(_on_node_added)
	_make_turntable()
	_apply_backdrop_loadout()
	# Gamepad: A select, B back, D-pad / stick move, LB / RB tabs.
	_pad = PadNav.new()
	_pad.name = "PadNav"
	add_child(_pad)
	_pad.setup($UI/Root, _pad_scope, _pad_tabs_allowed)
	_pad.focus_moved.connect(_on_pad_focus)
	_toast.visible = false
	if GameSession.menu_start != "":
		call_deferred("show_screen", GameSession.menu_start)   # e.g. back to the online lobby after a match
		GameSession.menu_start = ""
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
	_busy = true
	var old: Control = _screens[_current]
	var new: Control = _screens[key]
	var dir := 1.0 if ORDER.find(key) > ORDER.find(_current) else -1.0
	if key == "title" or _current == "title":
		dir = -1.0 if key == "title" else 1.0
	_current = key
	if _camera.has_method("go_to_shot"):
		_camera.go_to_shot(key)
	_turntable.visible = key == "garage"
	if key != "garage":
		_apply_backdrop_loadout()
	if new.has_method("on_enter"):
		new.on_enter()
	var out := create_tween().set_parallel(true)
	out.tween_property(old, "modulate:a", 0.0, 0.18)
	out.tween_property(old, "position:x", -160.0 * dir, 0.18).set_ease(Tween.EASE_IN)
	await out.finished
	old.visible = false
	old.position.x = 0.0
	new.visible = true
	new.modulate.a = 0.0
	new.position.x = 160.0 * dir
	var inn := create_tween().set_parallel(true)
	inn.tween_property(new, "modulate:a", 1.0, 0.25)
	inn.tween_property(new, "position:x", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await inn.finished
	_busy = false

func show_toast(text: String) -> void:
	_toast_label.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast.pivot_offset = _toast.size * 0.5
	_toast.scale = Vector2(0.8, 0.8)
	var tw := create_tween()
	tw.tween_property(_toast, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.6)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.3)
	tw.tween_callback(_toast.hide)

func _start_race(scene_path: String) -> void:
	if _busy:
		return
	_busy = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.35)
	await tw.finished
	# The loading screen lives above everything and swaps the scene itself.
	LoadingScreen.start(get_tree(), scene_path)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or _busy:
		return
	get_viewport().set_input_as_handled()
	_on_click()   # back has a sound too
	var s: Control = _screens[_current]
	if s.has_method("on_back"):
		s.on_back()
	elif BACK.has(_current):
		show_screen(BACK[_current])
	elif _current != "title":
		show_screen("title")

# ------------------------------------------------------------------ gamepad
## What the pad can reach right now: the open modal, else the current screen.
func _pad_scope() -> Control:
	if _busy:
		return null
	var s: Control = _screens[_current]
	var m: Variant = s.get("_modal")
	if is_instance_valid(m) and m is Control:
		return m as Control
	return s

func _pad_tabs_allowed() -> bool:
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

func _on_garage_focus(model_name: String) -> void:
	var kart := $Backdrop.get_node_or_null(model_name) as Node3D
	if kart == null:
		return
	if _camera.has_method("set_focus"):
		_camera.set_focus(kart.global_position)
	_turntable.global_position = Vector3(kart.global_position.x, kart.global_position.y, kart.global_position.z)

## Garage: show the loadout being edited on the turntable kart.
func _on_garage_preview(model_name: String, paint_id: String, trail_id: String) -> void:
	for m in ["HeroKart", "RivalKart"]:
		var n := $Backdrop.get_node_or_null(m)
		if n != null:
			KartStyler.apply_paint(n, paint_id if m == model_name else "")
	_set_preview_trail(model_name, trail_id)

## Title & other screens: the backdrop karts wear what the player has equipped.
func _apply_backdrop_loadout() -> void:
	var lo := PlayerData.equipped
	var chassis := KartStyler.chassis_for(str(lo.get("kart", "red_fury")))
	var model_name := "RivalKart" if chassis == "sand_hopper" else "HeroKart"
	for m in ["HeroKart", "RivalKart"]:
		var n := $Backdrop.get_node_or_null(m)
		if n != null:
			KartStyler.apply_paint(n, KartStyler.paint_for(lo) if m == model_name else "")
	_set_preview_trail("", "")

func _set_preview_trail(model_name: String, trail_id: String) -> void:
	if _preview_trail != null:
		_preview_trail.queue_free()
		_preview_trail = null
	var kart: Node3D = null
	if model_name != "":
		kart = $Backdrop.get_node_or_null(model_name) as Node3D
	if kart == null:
		return
	_preview_trail = KartStyler.make_trail(trail_id)
	if _preview_trail == null:
		return
	_preview_trail.position = Vector3(0, 0.3, 2.1)
	_preview_trail.initial_velocity_min = 1.5
	_preview_trail.initial_velocity_max = 3.0
	kart.add_child(_preview_trail)
	_preview_trail.emitting = true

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
