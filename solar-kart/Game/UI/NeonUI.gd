class_name NeonUI
extends RefCounted

## Neon Circuit design tokens for every Solar Kart screen (menus, HUD, results).
## One place to retune colours, fonts and panel shapes.
##   CYAN    = actions and *your* racer
##   MAGENTA = competition: rivals, laps, rank
##   GOLD    = money only (SGA, coins, rewards)
## Static helpers, no autoload needed.

const BG := Color("05070F")
const PANEL := Color(0.043, 0.071, 0.141, 0.9)     # #0B1224 @ 90%
const PANEL_SOLID := Color("0B1224")
const PANEL_HI := Color("13203D")
const LINE := Color("1C2640")
const CYAN := Color("22E5FF")
const MAGENTA := Color("FF3DCB")
const VIOLET := Color("9B6BFF")
const GOLD := Color("FFC93C")
const GREEN := Color("3DFFA8")
const RED := Color("FF4D6D")
const ORANGE := Color("FF9F5A")
const TEXT := Color("E8F4FF")
const MUTED := Color("8A9BC0")
const INK := Color("05070F")

## Rival colours (minimap dots, standings chips). Never cyan: that is you.
const RIVALS := [Color("FF3DCB"), Color("9B6BFF"), Color("FF9F5A"), Color("3DFFA8")]
## Accent ramp: cyan, pink, purple.
const TIERS := [Color("22E5FF"), Color("FF3DCB"), Color("9B6BFF")]

const TITLE_FONT_PATH := "res://Game/Assets/fonts/Montserrat-Italic-VF.ttf"
const BODY_FONT_PATH := "res://Game/Assets/fonts/Montserrat-VF.ttf"
const WGHT := 2003265652   # OpenType tag 'wght'

static var _title_font: Font
static var _body_font: Font

## Heavy italic: titles, numbers, buttons.
static func title_font() -> Font:
	if _title_font == null:
		_title_font = _make_font(TITLE_FONT_PATH, 800)
	return _title_font

## Semi-bold upright: body copy, small labels.
static func body_font() -> Font:
	if _body_font == null:
		_body_font = _make_font(BODY_FONT_PATH, 600)
	return _body_font

static func _make_font(path: String, weight: int) -> Font:
	if not ResourceLoader.exists(path):
		return ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = load(path)
	fv.variation_opentype = {WGHT: weight}
	return fv

## Dark glass panel with a thin neon edge. skew > 0 gives the slanted "kart" look.
static func style(border: Color = CYAN, bg: Color = PANEL, border_w := 2, skew := 0.0, glow := 0.0, radius := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.corner_detail = 4
	s.skew = Vector2(skew, 0)
	s.anti_aliasing = true
	if glow > 0.0:
		s.shadow_color = Color(border.r, border.g, border.b, glow)
		s.shadow_size = 14
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

## LabelSettings for HUD / overlay text drawn over the 3D world.
static func label_settings(size: int, color: Color, outline := 3, body := false) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = body_font() if body else title_font()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = outline
	ls.outline_color = INK
	ls.shadow_size = 0
	ls.shadow_offset = Vector2(0, 3)
	ls.shadow_color = Color(0, 0, 0.03, 0.55)
	return ls
