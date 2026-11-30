class_name GameSettings
extends RefCounted

## Player settings, saved to user://settings.cfg and applied right away.
## Static so the race scripts can read them without an autoload.

const SAVE_PATH := "user://settings.cfg"
const QUALITY_SCALE := [0.6, 0.8, 1.0]   # LOW / MED / HIGH 3D render scale

static var _loaded := false

static var master_volume := 0.8     # 0..1
static var menu_sounds := true
static var pixel_filter := true
static var quality := 2             # 0 low, 1 med, 2 high
static var fullscreen := true
static var vsync := true
static var camera_shake := true
static var vibration := true       # = rumble > 0 (kept for older code)
static var rumble := 2              # controller rumble: 0 off, 1 low, 2 medium, 3 high
static var touch_controls := 0      # 0 auto, 1 always on, 2 off
static var ghost := true            # Free Race: show your best-run ghost + live gap

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
		menu_sounds = bool(cfg.get_value("audio", "menu_sounds", menu_sounds))
		pixel_filter = bool(cfg.get_value("graphics", "pixel_filter", pixel_filter))
		quality = int(cfg.get_value("graphics", "quality", quality))
		fullscreen = bool(cfg.get_value("graphics", "fullscreen", fullscreen))
		vsync = bool(cfg.get_value("graphics", "vsync", vsync))
		camera_shake = bool(cfg.get_value("gameplay", "camera_shake", camera_shake))
		vibration = bool(cfg.get_value("gameplay", "vibration", vibration))
		rumble = int(cfg.get_value("gameplay", "rumble", 2 if vibration else 0))
		vibration = rumble > 0
		touch_controls = int(cfg.get_value("gameplay", "touch_controls", touch_controls))
		ghost = bool(cfg.get_value("gameplay", "ghost", ghost))
	apply_global()

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "menu_sounds", menu_sounds)
	cfg.set_value("graphics", "pixel_filter", pixel_filter)
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "fullscreen", fullscreen)
	cfg.set_value("graphics", "vsync", vsync)
	cfg.set_value("gameplay", "camera_shake", camera_shake)
	cfg.set_value("gameplay", "vibration", vibration)
	cfg.set_value("gameplay", "rumble", rumble)
	cfg.set_value("gameplay", "touch_controls", touch_controls)
	cfg.set_value("gameplay", "ghost", ghost)
	cfg.save(SAVE_PATH)

static func reset_defaults() -> void:
	master_volume = 0.8
	menu_sounds = true
	pixel_filter = true
	quality = 2
	fullscreen = true
	vsync = true
	camera_shake = true
	vibration = true
	rumble = 2
	touch_controls = 0
	ghost = true
	apply_global()
	save()

static func is_desktop() -> bool:
	return not OS.has_feature("web") and not OS.has_feature("mobile")

## Engine-wide settings (volume, window, render scale).
static func apply_global() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(bus, master_volume <= 0.001)
	if is_desktop():
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.root.scaling_3d_scale = QUALITY_SCALE[clampi(quality, 0, 2)]

## Per-scene settings: shows/hides every full-screen Pixelate post-process rect.
static func apply_scene(root: Node) -> void:
	if root == null:
		return
	_apply_pixel(root)

static func _apply_pixel(n: Node) -> void:
	if n is CanvasItem:
		var mat := (n as CanvasItem).material
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null \
				and (mat as ShaderMaterial).shader.resource_path.ends_with("Pixelate.gdshader"):
			(n as CanvasItem).visible = pixel_filter
	for c in n.get_children():
		_apply_pixel(c)

static func show_touch_controls() -> bool:
	match touch_controls:
		1: return true
		2: return false
	return DisplayServer.is_touchscreen_available()

## Controller rumble multiplier for Haptics (0 = off).
static func rumble_scale() -> float:
	return float([0.0, 0.45, 0.75, 1.0][clampi(rumble, 0, 3)])

static func vibrate(amount: float) -> void:
	if vibration and (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")):
		Input.vibrate_handheld(int(clampf(amount, 0.0, 1.0) * 120.0) + 20)
