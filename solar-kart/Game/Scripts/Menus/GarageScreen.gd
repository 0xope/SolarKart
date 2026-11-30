extends MenuScreen

## Garage: pick a kart (shown in 3D on the backdrop turntable), equip owned
## skins / trails / horns, and buy stat upgrades.

## MenuFlow listens to this to point the camera + turntable at the right model.
signal garage_focus(model_name: String)
## Live 3D preview of the loadout being edited (paint + trail on the turntable kart).
signal garage_preview(model_name: String, paint_id: String, trail_id: String)

const SLOT := {"skins": "skin", "trails": "trail", "horns": "horn"}

var _cat := "karts"
var _karts: Array = []
var _index := 0
var _pending := {}
var _shown_power := 0

func _setup() -> void:
	for b in %Categories.get_children():
		(b as Button).pressed.connect(_select_cat.bind(String(b.name)))
	%PrevKart.pressed.connect(_cycle.bind(-1))
	%NextKart.pressed.connect(_cycle.bind(1))
	%SaveButton.pressed.connect(_save)
	_reload()

func on_enter() -> void:
	super.on_enter()
	_reload()
	_cat = "karts"
	_refresh()
	PlayerData.mark_seen("karts")

func on_back() -> bool:
	if _modal != null:
		close_modal()
		return true
	if _is_dirty():
		var body := UIKit.vbox(24)
		body.add_child(UIKit.body("You changed your loadout. Save it before leaving?", 26))
		body.add_child(modal_buttons([
			["DISCARD", &"RedButton", _leave.bind(false)],
			["SAVE", &"GoldButton", _leave.bind(true)],
		]))
		open_modal("UNSAVED CHANGES", body)
		return true
	go_back()
	return true

func _leave(save_first: bool) -> void:
	close_modal(true)
	if save_first:
		_save()
	else:
		_pending = PlayerData.equipped.duplicate()
	navigate.emit(back_target)

func go_back() -> void:
	if _is_dirty():
		on_back()
	else:
		navigate.emit(back_target)

func _reload() -> void:
	_karts = PlayerData.garage_karts()
	_pending = PlayerData.equipped.duplicate()
	_index = maxi(0, _karts.find(_pending.get("kart", "red_fury")))
	_shown_power = PlayerData.kart_power(_kart())

func _kart() -> String:
	return _karts[_index] if _index < _karts.size() else "red_fury"

func _is_dirty() -> bool:
	return _pending != PlayerData.equipped

func _cycle(step: int) -> void:
	_index = wrapi(_index + step, 0, _karts.size())
	_pending["kart"] = _kart()
	_cat = "karts"
	sfx("click")
	_refresh()
	UIKit.punch(%StagePill)

func _select_cat(cat: String) -> void:
	_cat = cat
	_refresh()
	PlayerData.mark_seen(cat)

# ------------------------------------------------------------------ refresh
func _refresh() -> void:
	for b in %Categories.get_children():
		(b as Button).theme_type_variation = &"GoldButton" if String(b.name) == _cat else &"TabButton"
		(b as Button).add_theme_font_size_override("font_size", 26)
		UIKit.set_badge(b as Control, PlayerData.unseen_items(String(b.name)), "NEW")
	var kart := _kart()
	var info := PlayerData.kart_info(kart)
	garage_focus.emit(str(info["model"]))
	garage_preview.emit(str(info["model"]), KartStyler.paint_for(_pending), str(_pending.get("trail", "")))
	%StageLabel.text = "%s  •  %d / %d" % [info["name"], _index + 1, _karts.size()]
	%PrevKart.visible = _karts.size() > 1
	%NextKart.visible = _karts.size() > 1
	_fill_info()
	_fill_strip()
	_animate_power(PlayerData.kart_power(kart))
	%SaveButton.modulate = Color(1, 1, 1) if _is_dirty() else Color(0.8, 0.8, 0.85)

func _fill_info() -> void:
	UIKit.clear(%RarityHolder)
	UIKit.clear(%Stats)
	if _cat == "karts":
		var kart := _kart()
		var info := PlayerData.kart_info(kart)
		%ItemName.text = info["name"]
		%RarityHolder.add_child(UIKit.rarity_pill(info["rarity"], 22))
		%ItemDesc.text = info["desc"]
		var body_kit := bool(info.get("body_kit", false))
		%PreviewArt.visible = body_kit
		%PreviewArt.texture = UIKit.tex(info["art"])
		%CosmeticNote.visible = body_kit
		%CosmeticNote.text = "BODY KIT PREVIEW  •  NO STAT BOOST"
		var base: Array = info["stats"]
		var lv := PlayerData.upgrade_levels(kart)
		var order := [0, 1, 3, 2]  # speed, accel, handling, nitro (display order)
		for i in order:
			var r := UIKit.hbox(12)
			r.add_child(UIKit.icon(PlayerData.UPGRADE_ICONS[i], 40))
			var l := UIKit.label(PlayerData.UPGRADE_NAMES[i], 22)
			l.custom_minimum_size = Vector2(190, 0)
			r.add_child(l)
			r.add_child(UIKit.segments(int(base[i]), 5, Vector2(30, 18)))
			if int(lv[i]) > 0:
				r.add_child(UIKit.colored("+%d" % lv[i], 22, UIKit.CYAN))
			%Stats.add_child(r)
		%Stats.visible = true
	else:
		var id: String = _pending.get(SLOT[_cat], "")
		var it := PlayerData.item(id)
		%Stats.visible = false
		%PreviewArt.visible = true
		%CosmeticNote.visible = true
		%CosmeticNote.text = "COSMETIC ONLY  •  NO STAT BOOST"
		if it.is_empty():
			%ItemName.text = "STOCK"
			%RarityHolder.add_child(UIKit.rarity_pill("common", 22))
			%ItemDesc.text = "Factory finish. Pick one below or grab more in the shop."
			%PreviewArt.texture = UIKit.tex(PlayerData.kart_info(_kart())["art"] if _cat == "skins" else "ico_star_off")
		else:
			%ItemName.text = it["name"]
			%RarityHolder.add_child(UIKit.rarity_pill(it["rarity"], 22))
			%ItemDesc.text = it["desc"]
			%PreviewArt.texture = UIKit.tex(it["art"])

func _fill_strip() -> void:
	UIKit.clear(%Strip)
	%StripScroll.scroll_horizontal = 0
	var n := 0
	if _cat == "karts":
		var lv := PlayerData.upgrade_levels(_kart())
		for i in 4:
			var c := _upgrade_card(i, int(lv[i]))
			%Strip.add_child(c)
			UIKit.pop_in(c, n * 0.05)
			n += 1
		return
	var slot: String = SLOT[_cat]
	if _cat != "horns":
		var stock := _item_card({}, slot)
		%Strip.add_child(stock)
		UIKit.pop_in(stock, 0.0)
		n += 1
	for it in PlayerData.items_in(_cat):
		var c := _item_card(it, slot)
		%Strip.add_child(c)
		UIKit.pop_in(c, n * 0.05)
		n += 1

func _upgrade_card(i: int, level: int) -> PanelContainer:
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(322, 0)
	var col := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	var head := UIKit.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	head.add_child(UIKit.icon(PlayerData.UPGRADE_ICONS[i], 40))
	head.add_child(UIKit.label(PlayerData.UPGRADE_NAMES[i], 26))
	col.add_child(head)
	col.add_child(UIKit.label("LV. %d / %d" % [level, PlayerData.UPGRADE_MAX], 28, &"", HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.colored("+%d%% %s" % [level * 6, PlayerData.UPGRADE_NAMES[i]], 20, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	var seg := UIKit.segments(level, PlayerData.UPGRADE_MAX, Vector2(48, 18))
	seg.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(seg)
	var b: Button
	if level >= PlayerData.UPGRADE_MAX:
		b = UIKit.button("MAXED", &"GoldButton", "ico_star", 30)
		b.disabled = true
	else:
		var cost := PlayerData.upgrade_cost(level)
		b = UIKit.button(UIKit.fmt(cost) + "  UPGRADE", &"GoldButton", "ico_coin", 28)
		b.pressed.connect(_buy_upgrade.bind(i, p))
	b.custom_minimum_size = Vector2(0, 76)
	col.add_child(b)
	p.add_child(col)
	return p

func _item_card(it: Dictionary, slot: String) -> PanelContainer:
	var id: String = it.get("id", "")
	var owned := it.is_empty() or PlayerData.is_owned(id)
	var on := str(_pending.get(slot, "")) == id
	var p := UIKit.panel(&"RowGold" if on else &"Row")
	p.custom_minimum_size = Vector2(262, 0)
	var col := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	var art_name: String = it.get("art", PlayerData.kart_info(_kart())["art"] if slot == "skin" else "ico_star_off")
	var a := UIKit.art(art_name, Vector2(220, 110))
	if not owned:
		a.modulate = Color(0.45, 0.45, 0.6)
	col.add_child(a)
	col.add_child(UIKit.label(it.get("name", "STOCK"), 24, &"", HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.rarity_pill(it.get("rarity", "common"), 18))
	if owned and id != "" and not PlayerData.seen.has(id):
		UIKit.set_badge(a, 1, "NEW")
	var b: Button
	if on:
		b = UIKit.button("EQUIPPED", &"GreenButton", "ico_check", 24)
	elif owned:
		b = UIKit.button("EQUIP", &"", "", 26)
		b.pressed.connect(_equip.bind(slot, id, it))
	else:
		b = UIKit.button("GET  " + UIKit.fmt(int(it.get("price", 0))), &"TabButton", "ico_lock", 22)
		b.pressed.connect(func(): navigate.emit("shop"))
	b.custom_minimum_size = Vector2(0, 64)
	col.add_child(b)
	p.add_child(col)
	return p

# ------------------------------------------------------------------ actions
func _equip(slot: String, id: String, it: Dictionary) -> void:
	_pending[slot] = id
	if slot == "horn" and it.has("pitch"):
		play_horn(float(it["pitch"]))
	else:
		sfx("click")
	_refresh()

func _buy_upgrade(i: int, card: Control) -> void:
	var kart := _kart()
	var lv := PlayerData.upgrade_levels(kart)
	var cost := PlayerData.upgrade_cost(int(lv[i]))
	if PlayerData.coins < cost:
		sfx("error")
		toast.emit("NOT ENOUGH SGA - FINISH TOP 3 IN ONLINE MATCHES TO WIN MORE")
		return
	PlayerData.coins -= cost
	lv[i] = int(lv[i]) + 1
	PlayerData.save()
	sfx("nitro")
	UIKit.punch(card, 1.06)
	refresh_header()
	_refresh()
	toast.emit("%s UPGRADED TO LV. %d" % [PlayerData.UPGRADE_NAMES[i], lv[i]])

func _save() -> void:
	if not _is_dirty():
		toast.emit("LOADOUT ALREADY EQUIPPED")
		return
	PlayerData.equipped = _pending.duplicate()
	PlayerData.save()
	sfx("coin")
	UIKit.punch(%SaveButton)
	toast.emit("LOADOUT SAVED")
	_refresh()

func _animate_power(target: int) -> void:
	var from := _shown_power
	_shown_power = target
	if from == target:
		%PowerValue.text = str(target)
		return
	create_tween().tween_method(func(v: float): %PowerValue.text = str(int(v)), float(from), float(target), 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	UIKit.punch(%PowerValue, 1.15)
