class_name UIKit
extends RefCounted

## Small builders for the pixel UI so screens can create repeated rows/cards
## in code while matching the SolarKartTheme look. Static, no autoload needed.

const PIX := "res://Game/UI/Pixel/"

# Neon Circuit palette (see Game/UI/NeonUI.gd). GOLD is kept for money only.
const GOLD := NeonUI.GOLD
const CYAN := NeonUI.CYAN
const MAGENTA := NeonUI.MAGENTA
const WHITE := NeonUI.TEXT
const DIM := NeonUI.MUTED
const GREEN := NeonUI.GREEN
const RED := NeonUI.RED

const RARITY := {
	"common": {"text": "COMMON", "panel": &"CardGrey", "color": Color("C9D6EE")},
	"rare": {"text": "RARE", "panel": &"CardBlue", "color": NeonUI.CYAN},
	"epic": {"text": "EPIC", "panel": &"CardPurple", "color": NeonUI.VIOLET},
	"legendary": {"text": "LEGENDARY", "panel": &"CardOrange", "color": NeonUI.GOLD},
}

const RANKS := {
	"legend": {"text": "LEGEND", "color": NeonUI.GOLD},
	"champion": {"text": "CHAMPION", "color": NeonUI.MAGENTA},
	"elite": {"text": "ELITE", "color": NeonUI.VIOLET},
	"veteran": {"text": "VETERAN", "color": NeonUI.CYAN},
	"racer": {"text": "RACER", "color": NeonUI.GREEN},
}

static func tex(name: String) -> Texture2D:
	var path := PIX + name + ".png"
	if ResourceLoader.exists(path):
		return load(path)
	return null

static func label(text: String, size := 28, variation: StringName = &"", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

static func body(text: String, size := 22, wrap := true) -> Label:
	var l := label(text, size, &"BodyLabel")
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func colored(text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := label(text, size, &"", align)
	l.add_theme_color_override("font_color", color)
	return l

static func icon(name: String, px := 48) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

static func art(name: String, min_size: Vector2) -> TextureRect:
	var t := icon(name, 0)
	t.custom_minimum_size = min_size
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return t

static func panel(variation: StringName = &"") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	return p

static func hbox(sep := 12, align := BoxContainer.ALIGNMENT_BEGIN) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.alignment = align
	return b

static func vbox(sep := 10, align := BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.alignment = align
	return b

static func button(text: String, variation: StringName = &"", icon_name := "", size := 28) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.add_theme_font_size_override("font_size", size)
	if icon_name != "":
		b.icon = tex(icon_name)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", int(size * 1.4))
	b.focus_mode = Control.FOCUS_NONE
	return b

static func spacer(w := 0, h := 0, expand := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

## A pill with an icon + value, e.g. coin price tags.
static func value_pill(icon_name: String, text: String, size := 28, color := WHITE) -> PanelContainer:
	var p := panel(&"Pill")
	var row := hbox(10)
	row.add_child(icon(icon_name, int(size * 1.5)))
	row.add_child(colored(text, size, color))
	p.add_child(row)
	return p

static func rarity_pill(rarity: String, size := 20) -> PanelContainer:
	var r: Dictionary = RARITY.get(rarity, RARITY["common"])
	var p := panel(StringName(String(r["panel"]) + "Pill"))
	var l := colored(r["text"], size, NeonUI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p

## Slanted neon segment bar (stats, upgrade levels).
static func segments(filled: int, total: int, seg := Vector2(34, 16), on := CYAN) -> HBoxContainer:
	var row := hbox(5)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in total:
		var p := Panel.new()
		p.custom_minimum_size = seg
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s := StyleBoxFlat.new()
		s.bg_color = on if i < filled else NeonUI.LINE
		s.skew = Vector2(0.35, 0)
		s.set_corner_radius_all(2)
		if i < filled:
			s.shadow_color = Color(on.r, on.g, on.b, 0.35)
			s.shadow_size = 6
		p.add_theme_stylebox_override("panel", s)
		row.add_child(p)
	return row

static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

## Staggered slide + fade in for list items.
static func pop_in(node: CanvasItem, delay := 0.0) -> void:
	node.modulate.a = 0.0
	var tw := node.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(node, "modulate:a", 1.0, 0.18)
	if node is Control:
		var c := node as Control
		# Containers own position, so animate scale (container-safe) instead of sliding.
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2(0.96, 0.96)
		tw.parallel().tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func punch(node: Control, amount := 1.08) -> void:
	node.pivot_offset = node.size * 0.5
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector2(amount, amount), 0.08)
	tw.tween_property(node, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Red notification badge in a control's top-right corner. count <= 0 hides it.
static func set_badge(target: Control, count: int, text := "") -> void:
	var b := target.get_node_or_null("NotifyBadge") as PanelContainer
	if count <= 0:
		if b != null:
			b.queue_free()
		return
	var txt := text if text != "" else (str(count) if count < 10 else "9+")
	if b == null:
		b = panel(&"CardRedPill")
		b.name = "NotifyBadge"
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(label(txt, 20, &"", HORIZONTAL_ALIGNMENT_CENTER))
		target.add_child(b)
		b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		b.offset_left = -46
		b.offset_top = -16
		b.offset_right = 10
		b.offset_bottom = 24
		b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		var tw := b.create_tween().set_loops()
		tw.tween_property(b, "modulate", Color(1.3, 1.3, 1.3), 0.5)
		tw.tween_property(b, "modulate", Color.WHITE, 0.5)
	else:
		(b.get_child(0) as Label).text = txt

## Animated number change (e.g. currency counters).
static func count_to(l: Label, from: int, to: int, dur := 0.6) -> void:
	if from == to:
		l.text = fmt(to)
		return
	l.create_tween().tween_method(func(v: float): l.text = fmt(int(v)), float(from), float(to), dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
