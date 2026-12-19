extends "res://Game/Scripts/Menus/ShowroomScreen.gd"

## MY GARAGE, as a 3D showroom: UPGRADE your karts (speed / acceleration / nitro /
## handling, paid with SGA) and dress them. Every kart, skin, trail, glow and horn
## shows on the 3D kart in the middle, owned or not. Things you don't own yet are a
## PREVIEW: they show on the kart (horns honk from it) but can't be saved until
## bought (the save button turns into BUY).

const SLOT_ORDER := ["kart", "skin", "trail", "glow", "horn"]
const UPGRADE_ROW := preload("res://Game/Scenes/Menus/UpgradeRow.tscn")
## Side panel heading per tab: [text, icon]
const INFO_HEAD := {
	"upgrades": ["UPGRADES", "ico_gauge"], "karts": ["KART STATS", "ico_kart"], "skins": ["SKINS", "ico_palette"],
	"trails": ["TRAILS", "ico_rainbow"], "glows": ["GLOWS", "ico_glow"], "horns": ["HORNS", "ico_horn"],
}

var _cat := "upgrades"
var _karts: Array = []     # every kart (prev / next cycles all of them)
var _index := 0
var _pending := {}
var _shown_power := -1
var _return_to := ""       # "shop" when opened from a shop preview
var _save_text := ""
var _buying_upgrade := ""  # upgrade id waiting for the wallet

func _setup() -> void:
	for b in %Categories.get_children():
		(b as Button).pressed.connect(_select_cat.bind(String(b.name)))
	%PrevKart.pressed.connect(_cycle.bind(-1))
	%NextKart.pressed.connect(_cycle.bind(1))
	%SaveButton.pressed.connect(_save)
	_save_text = %SaveButton.text
	WebBridge.on("shop_result", _on_upgrade_result)
	_setup_showroom()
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
	_refresh(true)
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
			body.add_child(modal_text("You're previewing items you don't own yet. They come off when you leave.", 26))
			body.add_child(modal_buttons([
				["KEEP LOOKING", &"TabButton", close_modal],
				["LEAVE", &"GoldButton", _leave.bind(true)],
			]))
			open_modal("LEAVE PREVIEW?", body)
		else:
			body.add_child(modal_text("You changed your loadout. Save it before leaving?", 26))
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

## Arrows either side of the kart: karts on the UPGRADE / KARTS tabs, else the
## items of the tab (tried on in the dock's order).
func _cycle(step: int) -> void:
	if _cat != "upgrades" and _cat != "karts":
		var ids: Array = []
		for c in %Cards.get_children():
			ids.append(str(c.get_meta("item_id", "")))
		if ids.is_empty():
			return
		var slot: String = PlayerData.SLOTS[_cat]
		var i := wrapi(ids.find(str(_pending.get(slot, ""))) + step, 0, ids.size())
		_equip(slot, str(ids[i]))
		return
	_index = wrapi(_index + step, 0, _karts.size())
	_pending["kart"] = _karts[_index]
	if _cat != "upgrades":
		_cat = "karts"
	sfx("click")
	_refresh(true)
	UIKit.punch(%StagePill)

func _select_cat(cat: String) -> void:
	if cat != _cat:
		sfx("click")
	_cat = cat
	_refresh(false)
	PlayerData.mark_seen(cat)

# ------------------------------------------------------------------ refresh
## burst: something new went on the kart (sparks, camera swing, plate pops in).
func _refresh(burst := false) -> void:
	refresh_header()
	for b in %Categories.get_children():
		(b as Button).theme_type_variation = &"GoldButton" if String(b.name) == _cat else &"TabButton"
		UIKit.set_badge(b as Control, PlayerData.unseen_items(String(b.name)), "NEW")
	var kart := _kart()
	stage_loadout(_pending)
	%PrevKart.visible = _karts.size() > 1
	%NextKart.visible = _karts.size() > 1
	_fill_plate(burst)
	_animate_power(PlayerData.kart_power(kart))
	set_stage(_stage_text(), NeonUI.ORANGE if _previewing() or not PlayerData.is_owned(kart) else Color(0, 0, 0, 0))
	_fill_side()
	_fill_dock()
	_update_save_button()

## Name plate under the kart: the kart (upgrades / karts), else the item on show.
func _fill_plate(burst: bool) -> void:
	var power := "POWER %d" % PlayerData.kart_power(_kart())
	if _cat == "upgrades" or _cat == "karts":
		var info := PlayerData.kart_info(_kart())
		show_plate(str(info["name"]), str(info["rarity"]), str(info["desc"]), "ico_bolt", power, burst)
		set_accent(str(info["rarity"]), burst)
		return
	var it := PlayerData.item(str(_pending.get(PlayerData.SLOTS[_cat], "")))
	if it.is_empty():
		var none := "FACTORY PAINT" if _cat == "skins" else "NO " + str(INFO_HEAD[_cat][0]).trim_suffix("S")
		show_plate(none, "common", "Pick one below to try it on the kart.", "ico_bolt", power, burst)
		set_accent("common", burst)
	else:
		show_plate(str(it["name"]), str(it["rarity"]), str(it.get("desc", "")), "ico_bolt", power, burst)
		set_accent(str(it["rarity"]), burst)

## The pill above the kart: what you're looking at, in a few words.
func _stage_text() -> String:
	var kart := _kart()
	if not PlayerData.is_owned(kart):
		return "PREVIEW  -  BUY THIS KART FOR %s SGA" % UIKit.fmt(_sga_price(kart))
	if _previewing():
		return "TRYING ON  -  BUY TO KEEP IT"
	if _is_dirty():
		return "CHANGED  -  SAVE TO RACE WITH IT"
	return "READY TO RACE"

func _update_save_button() -> void:
	var b := %SaveButton as Button
	var missing := _unowned()
	var icon := b.get_node("LeftIcon") as TextureRect
	if missing.is_empty():
		b.text = _save_text
		b.modulate = Color(1, 1, 1) if _is_dirty() else Color(0.8, 0.8, 0.85)
		icon.texture = UIKit.tex("ico_check")
	else:
		var total := 0
		for id in missing:
			total += PlayerData.coin_price(str(id))
		b.text = ("BUY  " if missing.size() == 1 else "BUY %d  •  " % missing.size()) + UIKit.fmt(total) + " SGA"
		b.modulate = Color(1, 1, 1)
		icon.texture = UIKit.tex("ico_bag")

# ------------------------------------------------------------------ side panel
func _fill_side() -> void:
	UIKit.clear(%SideCol)
	var head: Array = INFO_HEAD.get(_cat, ["KART STATS", "ico_gauge"])
	%SideTitle.text = str(head[0])
	%SideIcon.texture = UIKit.tex(str(head[1]))
	var kart := _kart()
	# the 4 upgrade rows need the whole panel: no note line under them
	var full := _cat == "upgrades"
	%SideNote.visible = not full
	var side := %Side as Control
	(%SideCol as Control).offset_bottom = side.offset_bottom - side.offset_top - (16.0 if full else 96.0)
	if _cat == "upgrades":
		%SideSub.text = "UPGRADES WORK IN EVERY RACE"
		_fill_upgrades(kart)
	elif _cat == "karts":
		var have := 0
		for k in _karts:
			if PlayerData.is_owned(str(k)):
				have += 1
		%SideSub.text = "%d OF %d KARTS OWNED" % [have, _karts.size()]
		_fill_stats(kart)
		_set_note(kart, "UPGRADES WORK IN EVERY RACE")
	else:
		var items := PlayerData.items_in(_cat)
		var have := 0
		for it in items:
			if PlayerData.is_owned(str(it["id"])):
				have += 1
		%SideSub.text = "%d OF %d OWNED" % [have, items.size()]
		_fill_cosmetic()

func _fill_stats(kart: String) -> void:
	stat_rows(kart, %SideCol)
	var info := PlayerData.kart_info(kart)
	if info.has("credit"):
		%SideCol.add_child(fit_label("MODEL: " + str(info["credit"]).to_upper(), 18, &"ArcCaption"))

func _fill_upgrades(kart: String) -> void:
	if not PlayerData.is_owned(kart):
		var col := UIKit.vbox(14, BoxContainer.ALIGNMENT_CENTER)
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var lock := UIKit.icon("ico_lock_big", 84)
		lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(lock)
		var t := fit_label("BUY THIS KART TO UPGRADE IT", 26, &"ArcName")
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(t)
		var b := UIKit.button("BUY  " + UIKit.fmt(PlayerData.price_of(kart)) + " SGA", &"GoldButton", "ico_sga", 28)
		b.custom_minimum_size = Vector2(0, 76)
		b.pressed.connect(_buy.bind(kart))
		col.add_child(b)
		%SideCol.add_child(col)
		return
	var lv := PlayerData.upgrade_levels(kart)
	for i in 4:
		var r := _upgrade_row(kart, i, int(lv[i]))
		%SideCol.add_child(r)
		UIKit.pop_in(r, i * 0.04)

func _upgrade_row(kart: String, i: int, level: int) -> Control:
	var c := UPGRADE_ROW.instantiate()
	var step := int(round(float(PlayerData.UPGRADE_STEP[i]) * 100.0))
	var effect := "+%d%%" % (level * step)
	var price := ""
	if level < PlayerData.UPGRADE_MAX:
		effect += "  >  +%d%%" % ((level + 1) * step)
		var id := PlayerData.upgrade_id(kart, i, level + 1)
		price = UIKit.fmt(PlayerData.price_of(id)) + " SGA"
		c.buy.connect(_upgrade_with_sga.bind(id))
	c.ready.connect(func(): c.show_upgrade(UIKit.tex(PlayerData.UPGRADE_ICONS[i]), PlayerData.UPGRADE_NAMES[i],
		level, PlayerData.UPGRADE_MAX, effect, price))
	return c

## Skins / trails / glows / horns: picture of what's on, where it stands, horn button.
func _fill_cosmetic() -> void:
	var slot: String = PlayerData.SLOTS[_cat]
	var id := str(_pending.get(slot, ""))
	var it := PlayerData.item(id)
	var well := UIKit.panel(&"Row")
	var art := "ico_star_off"
	if not it.is_empty():
		art = str(it["art"])
	elif _cat == "skins":
		art = str(PlayerData.kart_info(_kart())["art"])
	well.add_child(UIKit.art(art, Vector2(0, 108)))
	%SideCol.add_child(well)
	if it.is_empty():
		%SideCol.add_child(side_line("ico_info", "THE KART'S OWN PAINT" if _cat == "skins" else "NOTHING ON THIS SLOT"))
	elif PlayerData.is_owned(id):
		var on := str(PlayerData.equipped.get(slot, "")) == id
		%SideCol.add_child(side_line("ico_check", "EQUIPPED" if on else "OWNED  -  SAVE TO USE IT", UIKit.GREEN if on else UIKit.CYAN))
	else:
		%SideCol.add_child(side_line("ico_eye", "TRYING IT ON  -  NOT OWNED YET", NeonUI.ORANGE))
	var feats: Array = KartStyler.features(id)
	for i in mini(feats.size(), 1 if _cat == "horns" else 3):
		%SideCol.add_child(side_line("ico_star", str(feats[i]), Color(0, 0, 0, 0), 21))
	if _cat == "horns" and id != "":
		var play := UIKit.button("PLAY HORN", &"GoldButton", "ico_speaker", 26)
		play.custom_minimum_size = Vector2(0, 62)
		play.pressed.connect(_honk.bind(id))
		%SideCol.add_child(play)
	_set_note(id, "COSMETIC ONLY  •  NO STAT BOOST")

## Bottom line of the side panel: PREVIEW + price for things not owned yet.
func _set_note(id: String, owned_text: String) -> void:
	if id != "" and not PlayerData.is_owned(id):
		%SideNote.text = "PREVIEW  •  %s SGA" % UIKit.fmt(_sga_price(id))
		%SideNote.add_theme_color_override("font_color", NeonUI.ORANGE)
	else:
		%SideNote.text = owned_text
		%SideNote.remove_theme_color_override("font_color")

func _sga_price(id: String) -> int:
	return PlayerData.price_of(id)

# ------------------------------------------------------------------ dock
func _fill_dock() -> void:
	UIKit.clear(%Cards)
	(%CardScroll as ScrollContainer).scroll_horizontal = 0
	var cards: Array = []
	if _cat == "upgrades" or _cat == "karts":
		for id in _karts:
			cards.append(_kart_card(str(id)))
	else:
		var slot: String = PlayerData.SLOTS[_cat]
		if _cat != "horns":
			cards.append(_item_card({}, slot))
		# owned first, then what's still in the shop
		var have: Array = []
		var shop: Array = []
		for it in PlayerData.items_in(_cat):
			(have if PlayerData.is_owned(it["id"]) else shop).append(it)
		for it in have + shop:
			cards.append(_item_card(it, slot))
	var picked: Control = null
	for i in cards.size():
		var c: Control = cards[i]
		%Cards.add_child(c)
		UIKit.pop_in(c, i * 0.03)
		if bool(c.get_meta("on", false)):
			picked = c
	_update_dock_arrows()
	_reveal_card(picked)

## state shown on a card's bottom line: [text, colour] or [] for "show the price".
func _tile_state(on: bool, owned: bool, on_text: String) -> Array:
	if on and owned:
		return [on_text, UIKit.GREEN]
	if on:
		return ["TRYING", NeonUI.ORANGE]
	if owned:
		return ["OWNED", UIKit.CYAN]
	return []

func _make_tile(title: String, art: String, rarity: String, id: String, state: Array, dim: bool, on: bool, pressed: Callable) -> Control:
	var price := "FREE" if id == "" or PlayerData.price_of(id) == 0 else UIKit.fmt(PlayerData.price_of(id)) + " SGA"
	var is_new := id != "" and not PlayerData.seen.has(id) and PlayerData.is_owned(id) and PlayerData.price_of(id) > 0
	var owned := id == "" or PlayerData.is_owned(id)
	var c := make_card(title, art, rarity, price, state, dim, on, not owned, on and owned, "NEW" if is_new else "")
	c.set_meta("on", on)
	c.set_meta("item_id", id)
	c.pressed.connect(pressed)
	return c

func _kart_card(id: String) -> Control:
	var info := PlayerData.kart_info(id)
	var owned := PlayerData.is_owned(id)
	var on := _kart() == id
	return _make_tile(str(info["name"]), str(info["art"]), str(info["rarity"]), id,
		_tile_state(on, owned, "DRIVING"), not owned and not on, on, _pick_kart.bind(id))

## Tap: equip an owned item, or try on one you don't own (the SAVE button becomes BUY).
func _item_card(it: Dictionary, slot: String) -> Control:
	var id: String = it.get("id", "")
	var owned := it.is_empty() or PlayerData.is_owned(id)
	var on := str(_pending.get(slot, "")) == id
	var art: String = it.get("art", PlayerData.kart_info(_kart())["art"] if slot == "skin" else "ico_star_off")
	var title: String = it.get("name", "FACTORY" if slot == "skin" else "NONE")
	return _make_tile(title, art, str(it.get("rarity", "common")), id,
		_tile_state(on, owned, "EQUIPPED") if not (it.is_empty() and not on) else ["", Color.WHITE],
		not owned and not on, on, _equip.bind(slot, id))

## Kart power on the name plate counts up / down when it changes (upgrade, other kart).
func _animate_power(target: int) -> void:
	var from := _shown_power
	_shown_power = target
	if from < 0 or from == target:
		%ChipText.text = "POWER %d" % target
		return
	create_tween().tween_method(func(v: float): %ChipText.text = "POWER %d" % int(v), float(from), float(target), 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	UIKit.punch(%PlateChip, 1.15)

# ------------------------------------------------------------------ actions
func _pick_kart(id: String) -> void:
	if id == _kart():
		return
	_pending["kart"] = id
	_index = maxi(0, _karts.find(id))
	sfx("click")
	_refresh(true)
	UIKit.punch(%StagePill)

## Equip an owned item, or try on one you don't own (preview).
func _equip(slot: String, id: String) -> void:
	if str(_pending.get(slot, "")) == id and slot != "horn":
		return
	_pending[slot] = id
	if slot == "horn":
		_honk(id)
	else:
		sfx("click")
	_refresh(true)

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

func _upgrade_with_sga(id: String) -> void:
	if _buying_upgrade != "":
		toast.emit("FINISH THE PAYMENT IN YOUR WALLET FIRST")
		return
	# Unclaimed match winnings first: instant, no wallet.
	if PlayerData.sga_unclaimed >= PlayerData.price_of(id):
		var err := PlayerData.buy_with_unclaimed(id)
		if err != "":
			sfx("error")
			toast.emit(err)
			return
		_upgrade_done(id)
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
	showroom_accent.emit(UIKit.GOLD, true)     # gold burst + kart bounce: you can see the upgrade land
	UIKit.punch(%PlateChip, 1.25)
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
	body.add_child(modal_text("Buy the ones you want. The rest come off when you leave.", 24))
	for id in missing:
		var it := PlayerData.item(str(id))
		var row := UIKit.panel(&"Row")
		var h := UIKit.hbox(14)
		h.add_child(UIKit.art(str(it.get("art", "ico_star")), Vector2(120, 64)))
		var nm := UIKit.label(str(it.get("name", id)), 26)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		h.add_child(UIKit.value_pill("ico_sga", UIKit.fmt(PlayerData.price_of(str(id))) + " SGA", 24))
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
