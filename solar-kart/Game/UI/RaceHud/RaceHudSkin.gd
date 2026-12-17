extends RefCounted

## Pixel-art skin shared by the race HUD (RaceHUDExtras) and the Free Race strip.
## Pictures live next to this file. Static helpers, loaded with preload().

const DIR := "res://Game/UI/RaceHud/"

static func tex(name: String) -> Texture2D:
	return load(DIR + name + ".png")

## 9-slice panel. `edge` = corner size in pixels, `pad` = left, top, right, bottom.
static func box(name: String, edge: int, pad := Vector4(16, 10, 16, 10), tint := Color.WHITE) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = tex(name)
	s.set_texture_margin_all(edge)
	if name.begins_with("hud_row"):
		s.texture_margin_top = 12
		s.texture_margin_bottom = 12
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	s.modulate_color = tint
	return s

## Crisp picture. Size zero = natural size (for containers).
static func picture(name: String, at: Vector2, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(name)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size != Vector2.ZERO:
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.position = at
		t.size = size
	return t
