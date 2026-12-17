class_name UIKit
extends RefCounted

## Small builders so screens can create repeated rows/cards in code with the
## arcade look (Game/UI/Arcade/ArcadeMenu.tres). Static, no autoload needed.

const PIX := "res://Game/UI/Pixel/"
const ICONS := "res://Game/UI/Arcade/icons/"
const FitLabel := preload("res://Game/UI/Arcade/ArcadeFitLabel.gd")
## Pixel icon name -> new icon in ICONS. Anything not listed still uses the pixel picture.
const NEW_ICONS := {
	"ico_trophy": "trophy_big", "ico_bag": "bag", "ico_book": "book", "ico_wallet": "wallet", "ico_gear": "gear_cyan",
	"ico_sga": "coin", "ico_coin": "coin", "ico_flag": "flag_small", "ico_check": "check", "ico_bars": "bars",
	"ico_back": "arrow_back", "ico_star": "star_on", "ico_star_off": "star_off", "ico_friends": "friends",
	"ico_gamepad": "gamepad", "ico_clock": "stopwatch", "ico_medal": "medal_gold", "ico_helmet": "avatar",
	"ico_plus": "create", "ico_next": "arrow_next", "ico_crown": "crown", "ico_crown_gold": "crown_gold",
	"ico_crown_silver": "crown_silver", "ico_crown_bronze": "crown_bronze", "ico_eye": "eye", "ico_speaker": "speaker",
	"ico_gauge": "gauge", "ico_wheel": "wheel", "ico_glow": "glow", "ico_drift": "drift", "ico_rainbow": "trail",
	"ico_palette": "palette", "ico_bolt": "bolt", "ico_nitro": "bolt", "ico_kart": "kart", "ico_horn": "horn",
	"ico_globe": "globe", "ico_cone": "cone", "ico_vibrate": "vibrate", "ico_phone": "phone", "ico_monitor": "monitor",
	"ico_music": "music", "ico_lock": "lock", "ico_lock_big": "lock", "ico_leftright": "leftright",
	"ico_arrow_up": "arrow_up", "ico_arrow_down": "arrow_down", "ico_info": "info", "ico_chart": "chart",
	"ico_calendar": "calendar", "ico_gift": "gift", "ico_reset": "reset", "ico_copy": "copy", "ico_sol": "sol",
	"rank_racer": "rank_racer", "rank_veteran": "rank_veteran", "rank_elite": "rank_elite",
	"rank_champion": "rank_champion", "rank_legend": "rank_legend",
}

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
	var path := (ICONS + str(NEW_ICONS[name]) if NEW_ICONS.has(name) else PIX + name) + ".png"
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

## Small text that always stays on one line: it shrinks when the space is too narrow.
static func line(text: String, size := 22, variation: StringName = &"BodyLabel") -> Label:
	var l := Label.new()
	l.set_script(FitLabel)
	l.set("max_size", size)
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", size)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if NEW_ICONS.has(name) else CanvasItem.TEXTURE_FILTER_NEAREST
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
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.expand_icon = true
		if text == "":
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", int(size * 1.4))
	# Keep generated controls reachable with keyboard and controller navigation.
	b.focus_mode = Control.FOCUS_ALL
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
