extends MenuScreen

## Garage: UPGRADE your karts (speed / acceleration / nitro / handling, paid
## with coins or SGA) and dress them: every kart, skin, trail, glow and horn
## can be seen on the 3D turntable, owned or not. Things you don't own yet are
## a PREVIEW: they show on the kart (horns honk from it) but can't be saved
## until bought (the save button turns into BUY).

## MenuFlow listens to these to show the right kart on the turntable.
signal garage_focus(kart_id: String)
signal garage_preview(kart_id: String, paint_id: String, trail_id: String, glow_id: String)
signal garage_horn(horn_id: String)

const SLOT_ORDER := ["kart", "skin", "trail", "glow", "horn"]

var _cat := "upgrades"
var _karts: Array = []     # every kart (prev / next cycles all of them)
var _index := 0
var _pending := {}
var _shown_power := -1
var _return_to := ""       # "shop" when opened from a shop preview
var _save_text := ""
var _buying_upgrade := ""  # upgrade id waiting for the wallet

func _setup() -> void:
	add_category_tab(%Categories, "upgrades", "UPGRADE", "ico_gauge", "karts", 84.0)
	add_category_tab(%Categories, "glows", "GLOWS", "ico_glow", "horns", 84.0)
	for b in %Categories.get_children():
		(b as Button).pressed.connect(_select_cat.bind(String(b.name)))
	%PrevKart.pressed.connect(_cycle.bind(-1))
	%NextKart.pressed.connect(_cycle.bind(1))
	%SaveButton.pressed.connect(_save)
	_save_text = %SaveButton.text
	var title := get_node_or_null("Power/Col/Title") as Label
	if title != null:
		title.text = "KART POWER"
	WebBridge.on("shop_result", _on_upgrade_result)
	_reload()

func on_enter() -> void:
	super.on_enter()
	_reload()
	_cat = "upgrades"
	_return_to = ""
	if MenuScreen.preview_item != "":
		_apply_preview(MenuScreen.preview_item)
		MenuScreen.preview_item = ""
		_return_to = "shop"
	_refresh()
	PlayerData.mark_seen(_cat)
	if _cat == "horns":
		# came from the shop to hear a horn: honk once the camera has arrived
		get_tree().create_timer(0.7).timeout.connect(_honk_current)

## Puts an item (or every item of a bundle) on the kart as a preview.
func _apply_preview(id: String) -> void:
	var it := PlayerData.item(id)
	if it.is_empty():
		return
	var ids: Array = it.get("items", [id])
	var first_cat := ""
	for sub in ids:
		var cat := str(PlayerData.item(str(sub)).get("cat", ""))
		if PlayerData.SLOTS.has(cat):
			_pending[PlayerData.SLOTS[cat]] = str(sub)
			if first_cat == "":
				first_cat = cat
	if first_cat != "":
		_cat = first_cat
	_index = maxi(0, _karts.find(_kart()))

func on_back() -> bool:
	if _modal != null:
		close_modal()
		return true
	if _is_dirty():
		var body := UIKit.vbox(24)
		if _previewing():
			body.add_child(UIKit.body("You're previewing items you don't own yet. They come off when you leave.", 26))
			body.add_child(modal_buttons([
				["KEEP LOOKING", &"TabButton", close_modal],
				["LEAVE", &"GoldButton", _leave.bind(true)],
			]))
			open_modal("LEAVE PREVIEW?", body)
		else:
			body.add_child(UIKit.body("You changed your loadout. Save it before leaving?", 26))
			body.add_child(modal_buttons([
				["DISCARD", &"RedButton", _leave.bind(false)],
				["SAVE", &"GoldButton", _leave.bind(true)],
			]))
			open_modal("UNSAVED CHANGES", body)
		return true
	go_back()
	return true

## save_first: keep the owned part of the loadout (previews are always dropped).
func _leave(save_first: bool) -> void:
	close_modal(true)
	if save_first:
		_save_owned(false)
	_pending = PlayerData.equipped.duplicate()
	navigate.emit(_back_screen())

func go_back() -> void:
	if _is_dirty():
		on_back()
	else:
		navigate.emit(_back_screen())

func _back_screen() -> String:
	var to := _return_to if _return_to != "" else back_target
	_return_to = ""
	return to

func _reload() -> void:
	_karts = PlayerData.all_karts()
	_pending = PlayerData.equipped.duplicate()
	_index = maxi(0, _karts.find(_kart()))

func _kart() -> String:
	return str(_pending.get("kart", "red_fury"))

func _is_dirty() -> bool:
	return _pending != PlayerData.equipped

## Items in the loadout being edited that the player doesn't own yet.
func _unowned() -> Array:
	var out: Array = []
	for slot in SLOT_ORDER:
		var id := str(_pending.get(slot, ""))
		if id != "" and not PlayerData.is_owned(id):
			out.append(id)
	return out

func _previewing() -> bool:
	return not _unowned().is_empty()

func _cycle(step: int) -> void:
	_index = wrapi(_index + step, 0, _karts.size())
	_pending["kart"] = _karts[_index]
	if _cat != "upgrades":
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
	refresh_header()
	for b in %Categories.get_children():
		(b as Button).theme_type_variation = &"GoldButton" if String(b.name) == _cat else &"TabButton"
		(b as Button).add_theme_font_size_override("font_size", 22)
		UIKit.set_badge(b as Control, PlayerData.unseen_items(String(b.name)), "NEW")
	var kart := _kart()
	var info := PlayerData.kart_info(kart)
	garage_focus.emit(kart)
	garage_preview.emit(kart, KartStyler.paint_for(_pending), str(_pending.get("trail", "")), str(_pending.get("glow", "")))
	var lock := "" if PlayerData.is_owned(kart) else "  •  LOCKED"
	%StageLabel.text = "%s  •  %d / %d%s" % [info["name"], _index + 1, _karts.size(), lock]
	%PrevKart.visible = _karts.size() > 1
	%NextKart.visible = _karts.size() > 1
	_fill_info()
	_fill_strip()
	_animate_power(PlayerData.kart_power(kart))
	_update_save_button()

func _update_save_button() -> void:
	var b := %SaveButton as Button
	var missing := _unowned()
	if missing.is_empty():
		b.text = _save_text
		b.modulate = Color(1, 1, 1) if _is_dirty() else Color(0.8, 0.8, 0.85)
	else:
		var total := 0
		for id in missing:
			total += PlayerData.coin_price(str(id))
		b.text = ("BUY  " if missing.size() == 1 else "BUY %d  •  " % missing.size()) + UIKit.fmt(total)
		b.modulate = Color(1, 1, 1)

func _fill_info() -> void:
	UIKit.clear(%RarityHolder)
	UIKit.clear(%Stats)
	if _cat == "upgrades" or _cat == "karts":
		var kart := _kart()
		var info := PlayerData.kart_info(kart)
		%ItemName.text = info["name"]
		%RarityHolder.add_child(UIKit.rarity_pill(info["rarity"], 22))
		%ItemDesc.text = info["desc"]
		%PreviewArt.visible = false
		# base stats (STAT order) + upgrade levels (UPGRADE order)
		var base: Array = info["stats"]
		var lv := PlayerData.upgrade_levels(kart)
		var rows := [[0, 0], [1, 1], [2, 3], [3, 2]]   # [stat index, upgrade index]
		for pair in rows:
			var si := int(pair[0])
			var ui := int(pair[1])
			var r := UIKit.hbox(12)
			r.add_child(UIKit.icon(PlayerData.STAT_ICONS[si], 40))
			var l := UIKit.label(PlayerData.STAT_NAMES[si], 22)
			l.custom_minimum_size = Vector2(190, 0)
			r.add_child(l)
			r.add_child(UIKit.segments(int(base[si]), 5, Vector2(30, 18)))
			if int(lv[ui]) > 0:
				r.add_child(UIKit.colored("+%d%%" % int(round(PlayerData.upgrade_bonus(kart, ui) * 100.0)), 20, UIKit.CYAN))
			%Stats.add_child(r)
		if info.has("credit"):
			%Stats.add_child(UIKit.colored("MODEL: " + str(info["credit"]).to_upper(), 16, UIKit.DIM))
		%Stats.visible = true
		_set_note(kart, "UPGRADES WORK IN EVERY RACE")
	else:
		var slot: String = PlayerData.SLOTS[_cat]
		var id := str(_pending.get(slot, ""))
		var it := PlayerData.item(id)
		%Stats.visible = false
		%PreviewArt.visible = true
		if it.is_empty():
			%ItemName.text = "NONE" if _cat != "skins" else "FACTORY PAINT"
			%RarityHolder.add_child(UIKit.rarity_pill("common", 22))
			%ItemDesc.text = "Pick one below to try it on the kart."
			%PreviewArt.texture = UIKit.tex(PlayerData.kart_info(_kart())["art"] if _cat == "skins" else "ico_star_off")
		else:
			%ItemName.text = it["name"]
			%RarityHolder.add_child(UIKit.rarity_pill(it["rarity"], 22))
			%ItemDesc.text = it["desc"]
			%PreviewArt.texture = UIKit.tex(it["art"])
		if _cat == "horns" and id != "":
			var play := UIKit.button("PLAY HORN", &"GoldButton", "ico_speaker", 26)
			play.custom_minimum_size = Vector2(0, 70)
			play.pressed.connect(_honk.bind(id))
			%Stats.add_child(play)
			%Stats.visible = true
		_set_note(id, "COSMETIC ONLY  •  NO STAT BOOST")

## Bottom line of the info card: PREVIEW + price for things not owned yet.
func _set_note(id: String, owned_text: String) -> void:
	%CosmeticNote.visible = true
	if id != "" and not PlayerData.is_owned(id):
		var cp := PlayerData.coin_price(id)
		%CosmeticNote.text = "PREVIEW  •  %s %s OR %s SGA" % [UIKit.fmt(cp), "COIN" if cp == 1 else "COINS", UIKit.fmt(_sga_price(id))]
		%CosmeticNote.add_theme_color_override("font_color", NeonUI.ORANGE)
	else:
		%CosmeticNote.text = owned_text
		%CosmeticNote.remove_theme_color_override("font_color")

func _sga_price(id: String) -> int:
	return PlayerData.price_of(id)

func _fill_strip() -> void:
	UIKit.clear(%Strip)
	%StripScroll.scroll_horizontal = 0
	var n := 0
	if _cat == "upgrades":
		var kart := _kart()
		if not PlayerData.is_owned(kart):
			var c := _locked_kart_card(kart)
			%Strip.add_child(c)
			UIKit.pop_in(c, 0.0)
			return
		var lv := PlayerData.upgrade_levels(kart)
		for i in 4:
			var c := _upgrade_card(kart, i, int(lv[i]))
			%Strip.add_child(c)
			UIKit.pop_in(c, i * 0.05)
		return
	if _cat == "karts":
		for id in PlayerData.all_karts():
			var c := _kart_card(str(id))
			%Strip.add_child(c)
			UIKit.pop_in(c, n * 0.05)
			n += 1
		return
	var slot: String = PlayerData.SLOTS[_cat]
	if _cat != "horns":
		var none := _item_card({}, slot)
		%Strip.add_child(none)
		UIKit.pop_in(none, 0.0)
		n += 1
	# owned first, then what's still in the shop
	var have: Array = []
	var shop: Array = []
	for it in PlayerData.items_in(_cat):
		(have if PlayerData.is_owned(it["id"]) else shop).append(it)
	for it in have + shop:
		var c := _item_card(it, slot)
		%Strip.add_child(c)
		UIKit.pop_in(c, n * 0.05)
		n += 1

# ------------------------------------------------------------------ upgrade cards
func _upgrade_card(kart: String, i: int, level: int) -> PanelContainer:
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(322, 0)
	var col := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	var head := UIKit.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	head.add_child(UIKit.icon(PlayerData.UPGRADE_ICONS[i], 34))
	head.add_child(UIKit.label(PlayerData.UPGRADE_NAMES[i], 24))
	col.add_child(head)
	col.add_child(UIKit.label("LV. %d / %d" % [level, PlayerData.UPGRADE_MAX], 24, &"", HORIZONTAL_ALIGNMENT_CENTER))
	var step := int(round(float(PlayerData.UPGRADE_STEP[i]) * 100.0))
	var now_txt := "+%d%% %s" % [level * step, PlayerData.UPGRADE_EFFECT[i]]
	if level < PlayerData.UPGRADE_MAX:
		now_txt += "  >  +%d%%" % ((level + 1) * step)
	col.add_child(UIKit.colored(now_txt, 18, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	var seg := UIKit.segments(level, PlayerData.UPGRADE_MAX, Vector2(46, 14))
	seg.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(seg)
	if level >= PlayerData.UPGRADE_MAX:
		var maxed := UIKit.button("MAXED", &"GreenButton", "ico_star", 28)
		maxed.custom_minimum_size = Vector2(0, 60)
		col.add_child(maxed)
	else:
		var id := PlayerData.upgrade_id(kart, i, level + 1)
		var coins := UIKit.button(UIKit.fmt(PlayerData.coin_price(id)) + "  UPGRADE", &"GoldButton", "ico_coin", 24)
		coins.custom_minimum_size = Vector2(0, 60)
		coins.pressed.connect(_upgrade_with_coins.bind(id, p))
		col.add_child(coins)
		var sga := UIKit.button("OR  " + UIKit.fmt(PlayerData.price_of(id)) + " SGA", &"TabButton", "ico_sga", 18)
		sga.custom_minimum_size = Vector2(0, 42)
		sga.pressed.connect(_upgrade_with_sga.bind(id))
		col.add_child(sga)
	p.add_child(col)
	return p

func _locked_kart_card(kart: String) -> PanelContainer:
	var p := UIKit.panel(&"Row")
	p.custom_minimum_size = Vector2(560, 0)
	var col := UIKit.vbox(10, BoxContainer.ALIGNMENT_CENTER)
	col.add_child(UIKit.icon("ico_lock_big", 64))
	col.add_child(UIKit.label("BUY THIS KART TO UPGRADE IT", 26, &"", HORIZONTAL_ALIGNMENT_CENTER))
	var b := UIKit.button("BUY  " + UIKit.fmt(PlayerData.coin_price(kart)) + " COINS", &"GoldButton", "ico_coin", 26)
	b.custom_minimum_size = Vector2(0, 70)
	b.pressed.connect(_buy.bind(kart))
	col.add_child(b)
	p.add_child(col)
	return p

# ------------------------------------------------------------------ item cards
func _kart_card(id: String) -> PanelContainer:
	var info := PlayerData.kart_info(id)
	var owned := PlayerData.is_owned(id)
	var on := _kart() == id
	var p := UIKit.panel(&"RowGold" if on else &"Row")
	p.custom_minimum_size = Vector2(300, 0)
	var col := UIKit.vbox(6, BoxContainer.ALIGNMENT_CENTER)
	var a := UIKit.art(info["art"], Vector2(260, 130))
	if not owned and not on:
		a.modulate = Color(0.55, 0.55, 0.7)
	col.add_child(a)
	col.add_child(UIKit.label(info["name"], 24, &"", HORIZONTAL_ALIGNMENT_CENTER))
	var pill := UIKit.rarity_pill(info["rarity"], 18)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(pill)
	if owned and not PlayerData.KARTS.has(id) and not PlayerData.seen.has(id):
		UIKit.set_badge(a, 1, "NEW")
	var b: Button
	if on and owned:
		b = UIKit.button("DRIVING", &"GreenButton", "ico_check", 24)
	elif on and not PlayerData.item(id).is_empty():
		b = UIKit.button("BUY IN SHOP", &"GoldButton", "ico_bag", 22)   # shop karts
		b.pressed.connect(_buy.bind(id))
	elif on:
		b = UIKit.button("PREVIEWING", &"TabButton", "ico_eye", 22)
	elif owned:
		b = UIKit.button("DRIVE", &"", "", 26)
		b.pressed.connect(_pick_kart.bind(id))
	else:
		b = UIKit.button("PREVIEW  " + UIKit.fmt(PlayerData.coin_price(id)), &"TabButton", "ico_eye", 20)
		b.pressed.connect(_pick_kart.bind(id))
	b.custom_minimum_size = Vector2(0, 64)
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
	if not owned and not on:
		a.modulate = Color(0.55, 0.55, 0.7)
	col.add_child(a)
	var none_name := "FACTORY" if slot == "skin" else "NONE"
	col.add_child(UIKit.label(it.get("name", none_name), 24, &"", HORIZONTAL_ALIGNMENT_CENTER))
	var pill := UIKit.rarity_pill(it.get("rarity", "common"), 18)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(pill)
	if owned and id != "" and int(it.get("price", 0)) > 0 and not PlayerData.seen.has(id):
		UIKit.set_badge(a, 1, "NEW")
	var row := UIKit.hbox(8)
	var b: Button
	if on and owned:
		b = UIKit.button("EQUIPPED", &"GreenButton", "ico_check", 22)
	elif on:
		# Trying it on: one tap takes you to the Shop's buy window for this item.
		b = UIKit.button("BUY IN SHOP", &"GoldButton", "ico_bag", 20)
		b.pressed.connect(_buy.bind(id))
	elif owned:
		b = UIKit.button("EQUIP", &"", "", 24)
		b.pressed.connect(_equip.bind(slot, id))
	else:
		b = UIKit.button("TRY  " + UIKit.fmt(PlayerData.coin_price(id)), &"TabButton", "ico_eye", 20)
		b.pressed.connect(_equip.bind(slot, id))
	b.custom_minimum_size = Vector2(0, 64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	if slot == "horn" and id != "":
		var play := UIKit.button("", &"", "ico_speaker", 22)
		play.custom_minimum_size = Vector2(64, 64)
		play.tooltip_text = "Hear it from the kart"
		play.pressed.connect(_honk.bind(id))
		row.add_child(play)
	col.add_child(row)
	p.add_child(col)
	return p

func _animate_power(target: int) -> void:
	var from := _shown_power
	_shown_power = target
	if from < 0 or from == target:
		%PowerValue.text = str(target)
		return
	create_tween().tween_method(func(v: float): %PowerValue.text = str(int(v)), float(from), float(target), 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	UIKit.punch(%PowerValue, 1.15)

# ------------------------------------------------------------------ actions
func _pick_kart(id: String) -> void:
	_pending["kart"] = id
	_index = maxi(0, _karts.find(id))
	sfx("click")
	_refresh()
	UIKit.punch(%StagePill)

## Equip an owned item, or try on one you don't own (preview).
func _equip(slot: String, id: String) -> void:
	_pending[slot] = id
	if slot == "horn":
		_honk(id)
	else:
		sfx("click")
	_refresh()

## Horn preview: the 3D kart honks (MenuFlow adds sound rings).
func _honk(id: String) -> void:
	if garage_horn.get_connections().is_empty():
		play_horn(id)
	else:
		garage_horn.emit(id)

func _honk_current() -> void:
	var id := str(_pending.get("horn", ""))
	if id != "" and visible:
		_honk(id)

func _upgrade_with_coins(id: String, card: Control) -> void:
	var err := PlayerData.buy_with_coins(id)
	if err != "":
		sfx("error")
		toast.emit(err)
		return
	_upgrade_done(id)
	UIKit.punch(card, 1.06)

func _upgrade_with_sga(id: String) -> void:
	if _buying_upgrade != "":
		toast.emit("FINISH THE PAYMENT IN YOUR WALLET FIRST")
		return
	if WebBridge.is_web() and not PlayerData.wallet_connected:
		toast.emit("CONNECT YOUR WALLET TO PAY WITH SGA")
		navigate.emit("wallet")
		return
	if not WebBridge.is_web() and not PlayerData.sandbox():
		toast.emit(WebBridge.NO_WALLET_HERE)
		return
	if PlayerData.coins < PlayerData.price_of(id):
		sfx("error")
		toast.emit("NOT ENOUGH SGA")
		return
	_buying_upgrade = id
	toast.emit("CONFIRM IN YOUR WALLET..." if WebBridge.is_web() else "PROCESSING...")
	WebBridge.request("shop_purchase", {"item_id": id, "price": PlayerData.price_of(id)})

func _on_upgrade_result(d: Dictionary) -> void:
	var id := str(d.get("item_id", ""))
	if id == "" or id != _buying_upgrade:
		return
	_buying_upgrade = ""
	if not bool(d.get("ok", false)):
		sfx("error")
		toast.emit(str(d.get("error", "PAYMENT FAILED")).to_upper())
		return
	_upgrade_done(id)   # WebBridge already applied the level

func _upgrade_done(id: String) -> void:
	var u := PlayerData.parse_upgrade(id)
	sfx("nitro")
	refresh_header()
	_refresh()
	if not u.is_empty():
		toast.emit("%s UPGRADED TO LV. %d" % [PlayerData.UPGRADE_NAMES[int(u["stat"])], int(u["level"])])

func _save() -> void:
	if _previewing():
		_buy_previews()
		return
	if not _is_dirty():
		toast.emit("LOADOUT ALREADY EQUIPPED")
		return
	_save_owned(true)

## Saves the loadout, leaving out anything not owned (those slots keep what was equipped).
func _save_owned(feedback: bool) -> void:
	var out := _pending.duplicate()
	for slot in SLOT_ORDER:
		var id := str(out.get(slot, ""))
		if id != "" and not PlayerData.is_owned(id):
			out[slot] = PlayerData.equipped.get(slot, "")
	if out == PlayerData.equipped:
		return
	PlayerData.equipped = out
	PlayerData.save()
	if feedback:
		sfx("coin")
		UIKit.punch(%SaveButton)
		toast.emit("LOADOUT SAVED")
		_refresh()

## BUY: one previewed item goes straight to the buy window; several get a list.
func _buy_previews() -> void:
	var missing := _unowned()
	if missing.size() == 1:
		_buy(str(missing[0]))
		return
	var body := UIKit.vbox(14)
	body.add_child(UIKit.body("Buy the ones you want. The rest come off when you leave.", 24))
	for id in missing:
		var it := PlayerData.item(str(id))
		var row := UIKit.panel(&"Row")
		var h := UIKit.hbox(14)
		h.add_child(UIKit.art(str(it.get("art", "ico_star")), Vector2(120, 64)))
		var nm := UIKit.label(str(it.get("name", id)), 26)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		h.add_child(UIKit.value_pill("ico_coin", UIKit.fmt(PlayerData.coin_price(str(id))), 24))
		var b := UIKit.button("BUY", &"GoldButton", "", 26)
		b.pressed.connect(_buy.bind(str(id)))
		h.add_child(b)
		row.add_child(h)
		body.add_child(row)
	body.add_child(modal_buttons([["KEEP LOOKING", &"TabButton", close_modal]]))
	open_modal("BUY PREVIEWED ITEMS", body, 900)

## Opens the shop's buy window for one item (owned changes are saved first).
func _buy(id: String) -> void:
	close_modal(true)
	_save_owned(false)
	MenuScreen.shop_buy = id
	navigate.emit("shop")
