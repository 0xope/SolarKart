class_name SgaArcade
extends RefCounted

## "SGA Arcade" look (from solanagames.app): bright cyan sky, deep purple
## titles, dark glass panels with a cyan hairline, orange = SGA money,
## pill buttons, Roboto. Static helpers so screens can build it in code.
## Design canvas: https://claude.ai/artifact/GQrkpTrsqjaZyHUYpGiAYu

const CYAN := Color("00ffff")
const SKY := Color("0ec3f2")
const NAVY := Color("0b3550")
const NIGHT := Color("090c13")
const PANEL := Color("0b0f18")
const PURPLE := Color("3a2b8c")
const PURPLE_DEEP := Color("241a5e")
const ORANGE := Color("ffa500")
const RED := Color("ff3b5c")
const INK := Color("eaf2f8")
const MUTED := Color("8b96a8")
const ON_CYAN := Color("062029")
const ON_ORANGE := Color("2a1a00")
const LINE := Color(0.0, 0.94, 1.0, 0.3)

const _FONT_DIR := "res://Game/Assets/fonts/roboto/"

static var _fonts := {}

## "medium" (body), "bold" (buttons, names), "display" (900 italic titles/numbers).
static func font(kind := "medium") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var file: String = {"medium": "Roboto-Medium.woff2", "bold": "Roboto-Bold.woff2", "display": "Roboto-BlackItalic.woff2"}.get(kind, "Roboto-Medium.woff2")
	var f: Font = null
	if ResourceLoader.exists(_FONT_DIR + file):
		f = load(_FONT_DIR + file)
	_fonts[kind] = f
	return f

static func label(text: String, size: int, color := INK, kind := "medium", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.add_theme_constant_override("outline_size", 0)
	var f := font(kind)
	if f != null:
		l.add_theme_font_override("font", f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func box(bg: Color, radius := 28, border := Color(0, 0, 0, 0), border_w := 0, pad := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s

## Dark glass panel with cyan hairline and soft glow.
static func glass(pad := 36, glow := CYAN, radius := 32) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(PANEL, radius, Color(glow, 0.35), 2, pad)
	s.shadow_color = Color(glow, 0.22)
	s.shadow_size = 28
	p.add_theme_stylebox_override("panel", s)
	return p

## kind: "primary" (cyan), "secondary" (outline), "gold" (orange), "soft_gold" (orange tint)
static func button(text: String, kind := "primary", size := 36, height := 112) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", size)
	var f := font("display" if kind == "primary" or kind == "gold" else "bold")
	if f != null:
		b.add_theme_font_override("font", f)
	var r := height / 2
	var normal: StyleBoxFlat
	var fg := INK
	match kind:
		"primary":
			normal = box(CYAN, r)
			normal.shadow_color = Color(CYAN, 0.45)
			normal.shadow_size = 22
			fg = ON_CYAN
		"gold":
			normal = box(ORANGE, r)
			normal.shadow_color = Color(ORANGE, 0.4)
			normal.shadow_size = 18
			fg = ON_ORANGE
		"soft_gold":
			normal = box(Color(ORANGE, 0.14), r)
			fg = ORANGE
		_:
			normal = box(Color(0, 0, 0, 0), r, Color(CYAN, 0.55), 3)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.12) if normal.bg_color.a > 0.5 else Color(CYAN, 0.1)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = normal.bg_color.darkened(0.12) if normal.bg_color.a > 0.5 else Color(CYAN, 0.18)
	var disabled := box(Color("1c2433"), r)
	var focus := box(Color(0, 0, 0, 0), r, INK, 4)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", MUTED)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	b.add_theme_constant_override("outline_size", 0)
	return b

## Full-screen sky: cyan at the top fading to night at the bottom.
static func sky_background() -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.55, 0.78])
	g.colors = PackedColorArray([CYAN, SKY, NAVY, NIGHT])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1)
	t.width = 8
	t.height = 256
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## White rounded "SGA" badge like the solanagames.app logo tile.
static func badge(px := 84) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(px, px)
	var s := box(Color.WHITE, int(px * 0.3))
	s.shadow_color = Color(PURPLE, 0.25)
	s.shadow_size = 10
	p.add_theme_stylebox_override("panel", s)
	p.add_child(label("SGA", int(px * 0.32), PURPLE, "display", HORIZONTAL_ALIGNMENT_CENTER))
	return p

## Round coloured dot with a letter (wallet / avatar marker).
static func dot(letter: String, color: Color, px := 64, fg := PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(px, px)
	p.add_theme_stylebox_override("panel", box(color, int(px * 0.3)))
	p.add_child(label(letter, int(px * 0.42), fg, "display", HORIZONTAL_ALIGNMENT_CENTER))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

static func vbox(sep := 16) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b

static func hbox(sep := 16) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b
