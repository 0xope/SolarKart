extends Node

## The pixel-art look, done the cheap way.
## Before: the world was drawn at up to 1.8x the pixel grid, the whole screen was
## copied, and the filter read 5 pixels for every screen pixel (2 million+ at 1080p).
## That was about a third of every frame on weak graphics cards.
## Now: the world is drawn straight into a small picture (GRID_H lines), the filter
## runs on that small picture, and the result is stretched to the screen with sharp
## pixels. Same look, a fraction of the work.
##
## GameSettings turns this on for every scene with a PixelPost/PixelRect while the
## pixel filter setting is on. The game's own camera keeps doing everything (shake,
## FOV, finish orbit): this node copies it into the small picture every frame.

const SHADER := preload("res://Game/Shaders/PixelateSmall.gdshader")
const GRID_H := 360            # pixel rows on screen (the old filter's grid was 640 x 360)

var source: CanvasItem         # the old full-screen filter rect: its look settings are copied
var _world: SubViewport        # the 3D world at grid size
var _post: SubViewport         # the filter at grid size
var _cam: Camera3D
var _filter: ShaderMaterial

func _ready() -> void:
	_world = SubViewport.new()
	_world.name = "World"
	_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_world.msaa_3d = Viewport.MSAA_DISABLED
	_world.gui_disable_input = true
	_world.audio_listener_enable_3d = false
	add_child(_world)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_world.add_child(_cam)
	_cam.current = true

	_post = SubViewport.new()
	_post.name = "Filter"
	_post.disable_3d = true
	_post.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_post.gui_disable_input = true
	add_child(_post)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_filter = ShaderMaterial.new()
	_filter.shader = SHADER
	var old := source.material as ShaderMaterial if source != null else null
	if old != null:
		for p in ["color_levels", "saturation", "contrast", "dither_strength", "outline_threshold", "outline_strength"]:
			var v: Variant = old.get_shader_parameter(p)
			if v != null:
				_filter.set_shader_parameter(p, v)
	_filter.set_shader_parameter("src", _world.get_texture())
	rect.material = _filter
	_post.add_child(rect)

	var layer := CanvasLayer.new()
	layer.layer = -2               # under the HUD and the speed lines
	add_child(layer)
	var show := TextureRect.new()
	show.set_anchors_preset(Control.PRESET_FULL_RECT)
	show.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	show.stretch_mode = TextureRect.STRETCH_SCALE
	show.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	show.mouse_filter = Control.MOUSE_FILTER_IGNORE
	show.texture = _post.get_texture()
	layer.add_child(show)

	get_tree().root.disable_3d = true          # the screen itself no longer draws the world
	get_tree().root.size_changed.connect(_resize)
	RenderingServer.frame_pre_draw.connect(_sync)
	_resize()
	_sync()

func _exit_tree() -> void:
	get_tree().root.disable_3d = false         # menus and scenes without the filter draw 3D again
	if RenderingServer.frame_pre_draw.is_connected(_sync):
		RenderingServer.frame_pre_draw.disconnect(_sync)

## Square pixels on any screen shape: always GRID_H rows, columns follow the aspect.
## AUTO quality "saver" (still too slow on LOW): 3/4 of the rows, same look, chunkier.
func _resize() -> void:
	if _world == null or _post == null:      # not set up yet (_ready sizes it)
		return
	var rows := roundi(GRID_H * GameSettings.SAVER_SCALE) if GameSettings.saving() else GRID_H
	var s := get_tree().root.get_visible_rect().size
	var w := clampi(roundi(rows * s.x / maxf(s.y, 1.0)), 240, 1600)
	_world.size = Vector2i(w, rows)
	_post.size = Vector2i(w, rows)

## Copy the game's camera (after all scripts moved it, just before drawing).
func _sync() -> void:
	var src := get_tree().root.get_camera_3d()
	if src == null or not is_instance_valid(src):
		return
	_cam.global_transform = src.get_global_transform_interpolated()
	_cam.projection = src.projection
	_cam.fov = src.fov
	_cam.size = src.size
	_cam.near = src.near
	_cam.far = src.far
	_cam.h_offset = src.h_offset
	_cam.v_offset = src.v_offset
	_cam.keep_aspect = src.keep_aspect
	_cam.cull_mask = src.cull_mask
	_cam.environment = src.environment
	_cam.attributes = src.attributes
