extends MenuScreen

## Shared by the ITEM SHOP and MY GARAGE: the 3D kart fills the middle of the screen
## (MenuFlow's turntable), cards to pick from sit in the dock at the bottom.
## This holds what both screens do the same way: drag to spin, dock scrolling,
## the name-plate reveal and the rarity colour on the stage.

## MenuFlow listens to these to dress the kart on the turntable.
signal garage_focus(kart_id: String)
signal garage_preview(kart_id: String, paint_id: String, trail_id: String, glow_id: String)
signal garage_horn(horn_id: String)
## Drag on the stage: px moved this frame, down = still dragging.
signal showroom_spin(px: float, down: bool)
## Rarity colour for the beam / ring / sparks; burst = sparks + camera swing + kart bounce.
signal showroom_accent(color: Color, burst: bool)

const CARD := preload("res://Game/Scenes/Menus/ShowroomCard.tscn")
const FIT := preload("res://Game/UI/Arcade/ArcadeFitLabel.gd")
const CARD_STEP := 218.0          # card width + gap: one dock arrow press scrolls 3 cards

static var _spun := false         # the "drag to spin" hint goes once the player has spun the kart
var _dragging := false
var _plate_tw: Tween
var _dock_tw: Tween

func _setup_showroom() -> void:
	%DragZone.gui_input.connect(_on_drag)
	%DockPrev.pressed.connect(_scroll_dock.bind(-1))
	%DockNext.pressed.connect(_scroll_dock.bind(1))
	%SpinHint.visible = not _spun

func on_enter() -> void:
	super.on_enter()
	%SpinHint.visible = not _spun

# ------------------------------------------------------------------ drag to spin
func _on_drag(e: InputEvent) -> void:
	if (e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) or e is InputEventScreenTouch:
		_dragging = e.pressed
		if not _dragging:
			showroom_spin.emit(0.0, false)
		accept_event()
	elif _dragging and (e is InputEventMouseMotion or e is InputEventScreenDrag):
		var rel: Vector2 = e.relative
		showroom_spin.emit(rel.x, true)
		if not _spun and absf(rel.x) > 2.0:
			_spun = true
			create_tween().tween_property(%SpinHint, "modulate:a", 0.0, 0.4)
		accept_event()

# ------------------------------------------------------------------ dock
func _scroll_dock(dir: int) -> void:
	var sc := %CardScroll as ScrollContainer
	var to := clampf(sc.scroll_horizontal + dir * CARD_STEP * 3.0, 0.0, maxf(0.0, (%Cards as Control).size.x - sc.size.x))
	if _dock_tw != null and _dock_tw.is_valid():
		_dock_tw.kill()
	_dock_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_dock_tw.tween_property(sc, "scroll_horizontal", int(to), 0.3)
	sfx("tick")

## Dock arrows only when the cards don't all fit.
func _update_dock_arrows() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var more: bool = (%Cards as Control).size.x > (%CardScroll as Control).size.x + 4.0
	%DockPrev.visible = more
	%DockNext.visible = more

## Scrolls the dock so the picked card is in view (after the layout has run).
func _reveal_card(c: Control) -> void:
	if c == null:
		return
	await get_tree().process_frame
	if is_instance_valid(c) and c.is_inside_tree():
		(%CardScroll as ScrollContainer).ensure_control_visible(c)

func make_card(title: String, art: String, rarity: String, price: String, state: Array, dim: bool,
		selected: bool, locked := false, checked := false, badge := "") -> Control:
	var c := CARD.instantiate()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.ready.connect(func():
		c.show_item(title, UIKit.tex(art), rarity, price, str(state[0]) if state.size() > 0 else "",
			state[1] if state.size() > 1 else Color.WHITE, dim, locked, checked, badge)
		c.set_selected(selected))
	return c

func select_card(c: Control) -> void:
	for x in %Cards.get_children():
		if x.has_method("set_selected"):
			x.set_selected(x == c)
	_reveal_card(c)

# ------------------------------------------------------------------ plate + stage colour
## Name plate under the kart. chip_icon "" hides the chip.
func show_plate(title: String, rarity: String, desc: String, chip_icon := "", chip_text := "", animate := true) -> void:
	%PlateName.text = title
	UIKit.clear(%RarityHolder)
	var pill := UIKit.rarity_pill(rarity, 24)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%RarityHolder.add_child(pill)
	%PlateChip.visible = chip_icon != ""
	if chip_icon != "":
		%ChipIcon.texture = UIKit.tex(chip_icon)
		%ChipText.text = chip_text
	%PlateDesc.text = desc
	if not animate:
		return
	var plate := %Plate as Control
	plate.pivot_offset = plate.size * 0.5
	if _plate_tw != null and _plate_tw.is_valid():
		_plate_tw.kill()
	plate.modulate.a = 0.0
	plate.scale = Vector2(0.94, 0.94)
	_plate_tw = create_tween().set_parallel(true)
	_plate_tw.tween_property(plate, "modulate:a", 1.0, 0.25)
	_plate_tw.tween_property(plate, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func rarity_color(rarity: String) -> Color:
	var r: Dictionary = UIKit.RARITY.get(rarity, UIKit.RARITY["common"])
	return r["color"]

## Rarity colour on the side panel's edge and on the 3D stage.
func set_accent(rarity: String, burst: bool) -> void:
	var c := rarity_color(rarity)
	create_tween().tween_property(%Accent, "color", c, 0.3)
	showroom_accent.emit(c, burst)

func set_stage(text: String, color := Color(0, 0, 0, 0)) -> void:
	%StageLabel.text = text
	if color.a > 0.0:
		%StageLabel.add_theme_color_override("font_color", color)
	else:
		%StageLabel.remove_theme_color_override("font_color")

## Dresses the turntable kart with a loadout (kart, skin, trail, glow).
func stage_loadout(lo: Dictionary) -> void:
	var kart := str(lo.get("kart", "red_fury"))
	garage_focus.emit(kart)
	garage_preview.emit(kart, KartStyler.paint_for(lo), str(lo.get("trail", "")), str(lo.get("glow", "")))

## Side panel helper: one "icon + text" line.
func side_line(icon: String, text: String, color := Color(0, 0, 0, 0), size := 22) -> HBoxContainer:
	var r := UIKit.hbox(12)
	r.add_child(UIKit.icon(icon, 34))
	var l := fit_label(text, size, &"ArcCaption")
	if color.a > 0.0:
		l.add_theme_color_override("font_color", color)
	r.add_child(l)
	return r

## Kart stats: base stats as bars, plus what its upgrades add.
func stat_rows(kart: String, parent: Node) -> void:
	var info := PlayerData.kart_info(kart)
	var base: Array = info["stats"]
	var rows := [[0, 0], [1, 1], [2, 3], [3, 2]]   # [stat index, upgrade index]
	for pair in rows:
		var si := int(pair[0])
		var ui := int(pair[1])
		var r := UIKit.hbox(10)
		r.add_child(UIKit.icon(PlayerData.STAT_ICONS[si], 34))
		var l := fit_label(PlayerData.STAT_NAMES[si], 22, &"ArcName")
		l.custom_minimum_size = Vector2(146, 0)
		l.size_flags_horizontal = Control.SIZE_FILL
		r.add_child(l)
		r.add_child(UIKit.segments(int(base[si]), 5, Vector2(24, 16)))
		var bonus := int(round(PlayerData.upgrade_bonus(kart, ui) * 100.0))
		if bonus > 0:
			r.add_child(UIKit.colored("+%d%%" % bonus, 20, UIKit.CYAN))
		parent.add_child(r)

## One-line label that shrinks to fit (never wraps), for rows built in code.
func fit_label(text: String, size: int, variation: StringName = &"") -> Label:
	var l := Label.new()
	l.set_script(FIT)
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", size)
	l.set("max_size", size)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
