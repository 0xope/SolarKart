class_name GameSettings
extends RefCounted

## Player settings, saved to user://settings.cfg and applied right away.
## Static so the race scripts can read them without an autoload.

const SAVE_PATH := "user://settings.cfg"
const PixelView := preload("res://Game/Scripts/PixelView.gd")
const QUALITY_SCALE := [0.6, 0.8, 1.0]   # LOW / MED / HIGH 3D render scale (no pixel filter)
const AUTO := 3                           # quality = AUTO: PerfGuard picks LOW / MED / HIGH from the FPS
# The pixel filter shrinks the picture to a 640x360 grid, so drawing the 3D
# scene at full screen resolution first is wasted work. With the filter on we
# render 3D at (360 x oversample) lines instead - same look, a fraction of the cost.
const PIXEL_H := 360.0
const PIXEL_OVERSAMPLE := [1.0, 1.35, 1.8]   # LOW / MED / HIGH
const SHADOW_DIST := [60.0, 90.0, 160.0]
const PARTICLES := [0.35, 0.6, 1.0]
## Small things (wheels, lamps, little props under 2.5 m) stop being drawn past this distance
## (metres) on LOW / MEDIUM. At the game's pixel resolution they are a dot or two there, but
## each one still costs a draw call, which is what makes browsers slow. 0 = no limit.
const SMALL_CULL := [38.0, 60.0, 0.0]
const SMALL_SIZE := 2.5
## Track scenery view distance per level (trees, cacti, trackside props, cars...).
## The world is drawn 360 pixels high, so far props are a pixel or two: LOW / MED
## stop drawing them sooner (fewer draw calls and triangles on phones).
const SCENERY_RANGE := [0.55, 0.8, 1.0]

static var _loaded := false

static var master_volume := 0.8     # 0..1
static var mute_all := false        # Settings > MUTE ALL: every sound and music off (volume kept)
static var menu_sounds := true
static var music_volume := 0.8      # 0..1, on top of the mix level below
static var sfx_volume := 1.0        # 0..1: effects, engine, menu sounds, ambience
## Mixer base levels (dB), same as default_bus_layout.tres. Volume settings go on top.
const BUS_BASE := {"Music": -6.0, "SFX": 0.0, "Engine": -3.0, "UI": -3.0, "Ambience": -3.0}
static var pixel_filter := true
static var quality := AUTO          # 0 low, 1 med, 2 high, 3 auto
static var auto_level := -1         # level AUTO is using right now (PerfGuard moves it)
## AUTO only: still too slow on LOW -> "saver": the world is drawn at 3/4 size
## (270 pixel rows instead of 360, same pixel-art look, chunkier) and scenery stops
## a little sooner. Set by PerfGuard, never by hand.
static var saver := false
const SAVER_SCALE := 0.75
const SAVER_RANGE := 0.4
static var _scene_pixelated := false
static var _resize_hooked := false
static var fullscreen := true
static var vsync := true
static var camera_shake := true
static var vibration := true       # = rumble > 0 (kept for older code)
static var rumble := 2              # controller rumble: 0 off, 1 low, 2 medium, 3 high
static var touch_controls := 0      # 0 auto, 1 always on, 2 off
static var ghost := true            # Free Race: show your best-run ghost + live gap
static var auto_gas := true         # touch: the kart accelerates by itself (brake to slow down)
static var tilt_steer := false      # touch: steer by turning the phone (TiltInput)
static var tilt_sens := 1.0         # tilt: 0.5 (turn further) .. 1.5 (twitchy)
static var touch_scale := 1.0       # touch buttons size: 0.7 .. 1.3
static var touch_opacity := 1.0     # touch buttons: 0.3 (see-through) .. 1.0

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
		mute_all = bool(cfg.get_value("audio", "mute_all", mute_all))
		menu_sounds = bool(cfg.get_value("audio", "menu_sounds", menu_sounds))
		music_volume = float(cfg.get_value("audio", "music_volume", music_volume))
		sfx_volume = float(cfg.get_value("audio", "sfx_volume", sfx_volume))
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
		auto_gas = bool(cfg.get_value("gameplay", "auto_gas", auto_gas))
		tilt_steer = bool(cfg.get_value("gameplay", "tilt_steer", tilt_steer))
		tilt_sens = clampf(float(cfg.get_value("gameplay", "tilt_sens", tilt_sens)), 0.5, 1.5)
		touch_scale = clampf(float(cfg.get_value("gameplay", "touch_scale", touch_scale)), 0.7, 1.3)
		touch_opacity = clampf(float(cfg.get_value("gameplay", "touch_opacity", touch_opacity)), 0.3, 1.0)
	apply_global()

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "mute_all", mute_all)
	cfg.set_value("audio", "menu_sounds", menu_sounds)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("graphics", "pixel_filter", pixel_filter)
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "fullscreen", fullscreen)
	cfg.set_value("graphics", "vsync", vsync)
	cfg.set_value("gameplay", "camera_shake", camera_shake)
	cfg.set_value("gameplay", "vibration", vibration)
	cfg.set_value("gameplay", "rumble", rumble)
	cfg.set_value("gameplay", "touch_controls", touch_controls)
	cfg.set_value("gameplay", "ghost", ghost)
	cfg.set_value("gameplay", "auto_gas", auto_gas)
	cfg.set_value("gameplay", "tilt_steer", tilt_steer)
	cfg.set_value("gameplay", "tilt_sens", tilt_sens)
	cfg.set_value("gameplay", "touch_scale", touch_scale)
	cfg.set_value("gameplay", "touch_opacity", touch_opacity)
	cfg.save(SAVE_PATH)

static func reset_defaults() -> void:
	master_volume = 0.8
	mute_all = false
	menu_sounds = true
	music_volume = 0.8
	sfx_volume = 1.0
	pixel_filter = true
	quality = AUTO
	fullscreen = true
	vsync = true
	camera_shake = true
	vibration = true
	rumble = 2
	touch_controls = 0
	ghost = true
	auto_gas = true
	tilt_steer = false
	reset_touch_layout()
	apply_global()
	save()

## Level a bus should sit at right now: mix level + the player's volume setting.
static func bus_db(bus_name: String) -> float:
	var v := 1.0
	if bus_name == "Music":
		v = music_volume
	elif bus_name == "SFX":
		v = sfx_volume
	return float(BUS_BASE.get(bus_name, 0.0)) + linear_to_db(maxf(v, 0.0001))

## A phone or tablet: the native app, or the web game in a phone's browser.
static func is_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")

## Physics catch-up per frame. A phone at 15-20 FPS needs 4 steps to keep the game
## at full speed (60 physics steps a second); 3 is enough on computers.
const PHYSICS_STEPS_PHONE := 4

static func is_desktop() -> bool:
	return not OS.has_feature("web") and not OS.has_feature("mobile")

## Engine-wide settings (volume, window, render scale).
static func apply_global() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(bus, mute_all or master_volume <= 0.001)
	if is_phone() or OS.has_feature("web"):
		# Browsers and phones often run under 30 FPS: let physics catch up so the game
		# never plays in slow motion (3 steps only covers 20 FPS and up).
		Engine.max_physics_steps_per_frame = maxi(Engine.max_physics_steps_per_frame, PHYSICS_STEPS_PHONE)
	for b in BUS_BASE:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, bus_db(b))
			AudioServer.set_bus_mute(i, (b == "Music" and music_volume <= 0.001) or (b == "SFX" and sfx_volume <= 0.001))
	if is_desktop():
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	apply_scale()

## LOW / MED / HIGH actually in use (AUTO starts at MED in the browser / on phones).
static func level() -> int:
	if quality != AUTO:
		return clampi(quality, 0, 2)
	if auto_level < 0:
		auto_level = 2 if is_desktop() else (0 if is_phone() else 1)   # phones start at LOW
	return auto_level

## 3D render scale for the current level, screen size and pixel filter.
static func render_scale() -> float:
	var q := level()
	var tree := Engine.get_main_loop() as SceneTree
	var k := SAVER_SCALE if saving() else 1.0
	if pixel_filter and _scene_pixelated and tree != null:
		var h := float(tree.root.size.y)
		if h > 1.0:
			return clampf(PIXEL_H * PIXEL_OVERSAMPLE[q] * k / h, 0.2, 1.0)
	return QUALITY_SCALE[q] * k

static func saving() -> bool:
	return saver and quality == AUTO and level() == 0

static func apply_scale() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	tree.root.scaling_3d_scale = render_scale()
	if not _resize_hooked:                       # browser window resized -> recompute
		_resize_hooked = true
		tree.root.size_changed.connect(func(): apply_scale())

## Per-scene settings: pixel filter on/off + quality (shadows, glow, particles).
static func apply_scene(root: Node) -> void:
	if root == null:
		return
	_scene_pixelated = false
	_apply_pixel(root)
	_apply_quality(root)
	apply_scale()
	for v in root.find_children("PixelView", "", true, false):   # world picture size follows the saver step
		if v.has_method("_resize") and v.is_inside_tree():
			v.call("_resize")

static func _set_pixel_view(rect: CanvasItem, on: bool) -> void:
	var host := rect.get_parent()
	var view := host.get_node_or_null("PixelView")
	if on and view == null:
		view = PixelView.new()
		view.name = "PixelView"
		view.set("source", rect)
		host.add_child(view)
	elif not on and view != null:
		host.remove_child(view)
		view.queue_free()

static func _apply_pixel(n: Node) -> void:
	if n is CanvasItem:
		var mat := (n as CanvasItem).material
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null \
				and (mat as ShaderMaterial).shader.resource_path.ends_with("Pixelate.gdshader"):
			# The filter now runs on a small picture of the world (PixelView.gd), not on a
			# copy of the whole screen, so it is cheap enough to keep on every level.
			(n as CanvasItem).visible = false
			_set_pixel_view(n as CanvasItem, pixel_filter)
			_scene_pixelated = pixel_filter
	for c in n.get_children():
		_apply_pixel(c)

## Cheaper shadows / effects on lower levels. Original values are kept in
## node meta, so this can run again whenever the level changes.
static func _apply_quality(root: Node) -> void:
	var q := level()
	var web := OS.has_feature("web")
	for n in root.find_children("*", "DirectionalLight3D", true, false):
		var l := n as DirectionalLight3D
		if not l.has_meta("q_shadow"):
			l.set_meta("q_shadow", l.shadow_enabled)
			l.set_meta("q_dist", l.directional_shadow_max_distance)
		# Browser: the sun's shadow means drawing most of the scene a second time, which
		# WebGL pays for dearly. HIGH only there; MEDIUM and up elsewhere.
		l.shadow_enabled = bool(l.get_meta("q_shadow")) and q >= (2 if web else 1)
		l.directional_shadow_max_distance = minf(float(l.get_meta("q_dist")), SHADOW_DIST[q])
		# 4 shadow splits = the scene is drawn 4 extra times. 1 split is plenty here.
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q >= 2 and not web \
			else DirectionalLight3D.SHADOW_ORTHOGONAL
	for n in root.find_children("*", "OmniLight3D", true, false) + root.find_children("*", "SpotLight3D", true, false):
		var l := n as Light3D
		if not l.has_meta("q_shadow"):
			l.set_meta("q_shadow", l.shadow_enabled)
		l.shadow_enabled = bool(l.get_meta("q_shadow")) and q >= 2 and not web
	for n in root.find_children("*", "WorldEnvironment", true, false):
		var env := (n as WorldEnvironment).environment
		if env == null:
			continue
		if not n.has_meta("q_glow"):
			n.set_meta("q_glow", env.glow_enabled)
		env.glow_enabled = bool(n.get_meta("q_glow")) and q >= 2
		if q < 2 or web:
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.ssr_enabled = false
			env.volumetric_fog_enabled = false
	for n in root.find_children("*", "GPUParticles3D", true, false):
		var p := n as GPUParticles3D
		if not p.has_meta("q_amount"):
			p.set_meta("q_amount", p.amount)
		p.amount = maxi(1, int(float(int(p.get_meta("q_amount"))) * PARTICLES[q]))
	for n in root.find_children("*", "CPUParticles3D", true, false):
		var p := n as CPUParticles3D
		if not p.has_meta("q_amount"):
			p.set_meta("q_amount", p.amount)
		p.amount = maxi(1, int(float(int(p.get_meta("q_amount"))) * PARTICLES[q]))
	_apply_small_cull(root, q)
	_apply_scenery_range(root, q)

## Distance limit for small meshes (see SMALL_CULL). Objects that already have their own
## visibility range are left alone; the original range is kept so a level change undoes it.
static func _apply_small_cull(root: Node, q: int) -> void:
	var cut: float = SMALL_CULL[q]
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.has_meta("q_vr"):
			g.set_meta("q_vr", g.visibility_range_end)
		if float(g.get_meta("q_vr")) > 0.0 or not (g is MeshInstance3D):   # (name tags, particles: untouched)
			continue
		var s := g.get_aabb().size * g.global_transform.basis.get_scale().abs()
		var d := maxf(s.x, maxf(s.y, s.z))
		if cut <= 0.0 or d <= 0.0 or d >= SMALL_SIZE or _is_player_part(g):
			g.visibility_range_end = 0.0
			continue
		g.visibility_range_end = cut * clampf(d, 0.6, 1.6)      # bigger things stay a bit longer

static func _apply_scenery_range(root: Node, q: int) -> void:
	var f: float = SAVER_RANGE if saving() else SCENERY_RANGE[q]
	for s in root.find_children("Scenery", "Node3D", true, false):
		for n in s.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if not g.has_meta("q_far"):
				g.set_meta("q_far", g.visibility_range_end)
			var far := float(g.get_meta("q_far"))
			if far > 0.0:
				g.visibility_range_end = far * f

static func _is_player_part(n: Node) -> bool:
	var p := n
	while p != null:
		if p.name == &"PlayerKart":
			return true
		p = p.get_parent()
	return false

## Button size / see-through / tilt sensitivity back to normal (pause menu RESET BUTTONS).
static func reset_touch_layout() -> void:
	tilt_sens = 1.0
	touch_scale = 1.0
	touch_opacity = 1.0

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
