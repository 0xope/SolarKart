extends "res://Game/Scripts/Menus/ShowroomScreen.gd"

## ITEM SHOP, as a 3D showroom: whatever you pick is shown on the real kart in the
## middle (karts swap, skins paint it, trails stream behind it, glows light under it,
## horns honk from it). Purchases go through WebBridge ("shop_purchase"): in the Web
## build the host page takes the real SGA payment with the player's wallet and
## confirms it server-side before anything unlocks. The page must charge its own
## catalog price, never the price sent from here. Nothing here changes how a kart drives.

const PURCHASE_TIMEOUT := 90.0   # seconds to wait for the wallet / server
## [side panel title, icon, singular word for the plate]
const CAT_INFO := {
	"karts": ["KARTS", "ico_kart", "KART"], "skins": ["SKINS", "ico_palette", "SKIN"],
	"trails": ["TRAILS", "ico_rainbow", "TRAIL"], "glows": ["GLOWS", "ico_glow", "GLOW"],
	"horns": ["HORNS", "ico_horn", "HORN"], "bundles": ["BUNDLES", "ico_gift", "BUNDLE"],
}
## What each kind of item does, for the side panel: [icon, text]
## Karts: what the side panel adds under the stats.
const KART_LINES := [["ico_arrow_up", "UPGRADE IT IN THE GARAGE"]]

var _cat := "karts"
var _sel := ""             # item on show
var _buying := ""
var _buy_started := 0.0
var _modal_body: VBoxContainer = null
var _return_to := ""   # "garage" when the garage sent us here to buy a previewed item

func _setup() -> void:
	for b in %Categories.get_children():
		(b as Button).pressed.connect(_select_cat.bind(String(b.name)))
	%BuySgaButton.pressed.connect(_buy_sga)
	%PrevItem.pressed.connect(_step.bind(-1))
	%NextItem.pressed.connect(_step.bind(1))
	%BuyButton.pressed.connect(_on_buy_button)
	WebBridge.on("shop_result", _on_shop_result)
	_setup_showroom()
	_refresh(false)

func on_enter() -> void:
	super.on_enter()
	_return_to = ""
	if MenuScreen.shop_focus != "":
		_cat = MenuScreen.shop_focus
		_sel = ""
		MenuScreen.shop_focus = ""
	if MenuScreen.shop_buy != "":
		var it := PlayerData.item(MenuScreen.shop_buy)
		MenuScreen.shop_buy = ""
		if not it.is_empty():
			_cat = str(it["cat"])
			_sel = str(it["id"])
			_return_to = "garage"
			_refresh(true)
			call_deferred("_open_confirm", it)
			return
	_refresh(true)

func go_back() -> void:
	var to := _return_to if _return_to != "" else back_target
	_return_to = ""
	navigate.emit(to)

func _process(_delta: float) -> void:
	if _buying != "" and Time.get_ticks_msec() * 0.001 - _buy_started > PURCHASE_TIMEOUT:
		_buying = ""
		close_modal()
		sfx("error")
		toast.emit("NO ANSWER FROM YOUR WALLET YET. IF IT PAID, THE ITEM APPEARS AFTER THE NEXT REFRESH")
		WebBridge.request("wallet_refresh")
		_refresh(false)

func _select_cat(cat: String) -> void:
	if cat == _cat:
		return
	sfx("click")
	_cat = cat
	_sel = ""
	_refresh(true)

## Arrows either side of the kart: previous / next item in this category.
func _step(dir: int) -> void:
	var ids := _ids()
	if ids.is_empty():
		return
	var i := wrapi(ids.find(_sel) + dir, 0, ids.size())
	_pick(str(ids[i]), true)

func _ids() -> Array:
	return PlayerData.items_in(_cat).map(func(x): return str(x["id"]))

# ------------------------------------------------------------------ refresh
func _refresh(burst: bool) -> void:
	refresh_header()
	for b in %Categories.get_children():
		(b as Button).theme_type_variation = &"GoldButton" if String(b.name) == _cat else &"TabButton"
	var items := PlayerData.items_in(_cat)
	var info: Array = CAT_INFO.get(_cat, [_cat.to_upper(), "ico_bag", "ITEM"])
	%SideTitle.text = str(info[0])
	%SideIcon.texture = UIKit.tex(str(info[1]))
	var owned := 0
	for it in items:
		if PlayerData.is_owned(str(it["id"])):
			owned += 1
	%SideSub.text = "%d ITEMS  -  %d OWNED" % [items.size(), owned]
	var ids := _ids()
	if not ids.has(_sel):
		_sel = str(ids[0]) if not ids.is_empty() else ""
	_fill_dock(items)
	_show(PlayerData.item(_sel), burst)

func _fill_dock(items: Array) -> void:
	UIKit.clear(%Cards)
	(%CardScroll as ScrollContainer).scroll_horizontal = 0
	var picked: Control = null
	var n := 0
	for it in items:
		var c := _card(it)
		%Cards.add_child(c)
		UIKit.pop_in(c, n * 0.03)
		if str(it["id"]) == _sel:
			picked = c
		n += 1
	_update_dock_arrows()
	_reveal_card(picked)

func _card(it: Dictionary) -> Control:
	var id := str(it["id"])
	var owned := PlayerData.is_owned(id)
	var on := _is_equipped(id)
	var state: Array = []
	if on:
		state = ["EQUIPPED", UIKit.GREEN]
	elif owned:
		state = ["OWNED", UIKit.CYAN]
	var price := "FREE" if int(it["price"]) == 0 else UIKit.fmt(PlayerData.price_of(id)) + " SGA"
	var c := make_card(str(it["name"]), str(it["art"]), str(it["rarity"]), price, state, false, id == _sel,
		false, on, "NEW" if _is_new(it) else "")
	c.set_meta("item_id", id)
	c.pressed.connect(_on_card.bind(id))
	c.focused.connect(func(): _pick(id, false))
	return c

## Just bought, not looked at in the garage yet: NEW tag.
func _is_new(it: Dictionary) -> bool:
	return PlayerData.is_owned(str(it["id"])) and not PlayerData.seen.has(str(it["id"])) and int(it.get("price", 0)) > 0

func _is_equipped(id: String) -> bool:
	return PlayerData.is_owned(id) and PlayerData.equipped.values().has(id)

## Tap: show it on the kart. Tap it again: buy it (or equip it if owned).
func _on_card(id: String) -> void:
	if id == _sel:
		_on_buy_button()
		return
	_pick(id, true)

func _pick(id: String, with_sound: bool) -> void:
	if id == _sel:
		return
	_sel = id
	if with_sound:
		sfx("click")
	for c in %Cards.get_children():
		if str(c.get_meta("item_id", "")) == id:
			select_card(c)
	_show(PlayerData.item(id), true)

# ------------------------------------------------------------------ the item on show
func _show(it: Dictionary, burst: bool) -> void:
	%Side.visible = not it.is_empty()
	%BuyButton.visible = not it.is_empty()
	if it.is_empty():
		show_plate("", "common", "", "", "", false)
		return
	var id := str(it["id"])
	var cat := str(it["cat"])
	var owned := PlayerData.is_owned(id)
	var info: Array = CAT_INFO.get(cat, ["", "ico_bag", "ITEM"])
	# plate under the kart
	var chip := str(info[2])
	if it.has("items"):
		chip = "%d ITEMS  -  SAVE %d%%" % [it["items"].size(), _bundle_saving(it)]
	show_plate(str(it["name"]), str(it["rarity"]), str(it.get("desc", "")), str(info[1]), chip, burst)
	# on the kart
	_stage_item(it)
	set_accent(str(it["rarity"]), burst)
	if burst and cat == "horns":
		garage_horn.emit(id)
	# status pill
	if _is_equipped(id):
		set_stage("EQUIPPED ON YOUR KART", UIKit.GREEN)
	elif owned:
		set_stage("YOU OWN THIS  -  TAP EQUIP")
	elif cat == "horns":
		set_stage("LISTEN  -  TAP PLAY HORN")
	elif cat == "karts":
		set_stage("PREVIEW  -  NEW 3D KART")
	else:
		set_stage("PREVIEW  -  ON YOUR KART")
	_fill_side(it)
	# price + action
	if owned:
		%PriceIcon.texture = UIKit.tex("ico_check")
		%PriceValue.text = "OWNED"
		%PriceValue.add_theme_color_override("font_color", UIKit.GREEN)
	else:
		%PriceIcon.texture = UIKit.tex("ico_sga")
		%PriceValue.text = "FREE" if int(it["price"]) == 0 else UIKit.fmt(PlayerData.price_of(id)) + " SGA"
		%PriceValue.add_theme_color_override("font_color", UIKit.GOLD)
	var b := %BuyButton as Button
	b.text = ("OPEN GARAGE" if _is_equipped(id) else "EQUIP NOW") if owned else "BUY NOW"
	b.theme_type_variation = &"GreenButton" if owned else &"ArcStart"
	(b.get_node("LeftIcon") as TextureRect).texture = UIKit.tex("ico_check" if owned else "ico_bag")
	if burst:
		UIKit.punch(%PriceRow, 1.08)

## Puts the item (or every item of a bundle) on the player's own loadout, on the turntable.
func _stage_item(it: Dictionary) -> void:
	var lo := PlayerData.equipped.duplicate()
	for sub in it.get("items", [it["id"]]):
		var cat := str(PlayerData.item(str(sub)).get("cat", ""))
		if PlayerData.SLOTS.has(cat):
			lo[PlayerData.SLOTS[cat]] = str(sub)
	stage_loadout(lo)

func _fill_side(it: Dictionary) -> void:
	UIKit.clear(%SideCol)
	var cat := str(it["cat"])
	if it.has("items"):
		%SideCol.add_child(fit_label("IN THIS BUNDLE", 20, &"ArcCaption"))
		for sub in it["items"]:
			var sub_it := PlayerData.item(str(sub))
			var row := UIKit.hbox(12)
			var chip := UIKit.panel(&"RowGold" if PlayerData.is_owned(str(sub)) else &"Row")
			chip.add_child(UIKit.art(str(sub_it.get("art", "ico_star")), Vector2(64, 34)))
			row.add_child(chip)
			row.add_child(fit_label(str(sub_it.get("name", sub)), 22, &"ArcName"))
			if PlayerData.is_owned(str(sub)):
				row.add_child(UIKit.icon("ico_check", 30))
			%SideCol.add_child(row)
		var bp := PlayerData.bundle_progress(str(it["id"]))
		if bp.x > 0 and bp.x < bp.y:
			%SideCol.add_child(side_line("ico_info", "YOU OWN %d OF %d  -  SAME PRICE" % [bp.x, bp.y], NeonUI.ORANGE, 20))
		return
	if cat == "karts":
		%SideCol.add_child(fit_label("KART STATS", 20, &"ArcCaption"))
		stat_rows(str(it["id"]), %SideCol)
		for line in KART_LINES:
			%SideCol.add_child(side_line(str(line[0]), str(line[1])))
		return
	var well := UIKit.panel(&"Row")
	well.add_child(UIKit.art(str(it["art"]), Vector2(0, 112)))
	%SideCol.add_child(well)
	# what makes this one special (rarer = more), then the honest line
	var feats: Array = KartStyler.features(str(it["id"]))
	var room := 2 if cat == "horns" else 3
	for i in mini(feats.size(), room):
		%SideCol.add_child(side_line("ico_star", str(feats[i]), Color(0, 0, 0, 0), 21))
	if feats.size() < room:
		%SideCol.add_child(side_line("ico_info", "COSMETIC ONLY - NO STAT BOOST", UIKit.DIM, 20))
	if cat == "horns":
		var play := UIKit.button("PLAY HORN", &"GoldButton", "ico_speaker", 26)
		play.custom_minimum_size = Vector2(0, 64)
		play.pressed.connect(func(): garage_horn.emit(str(it["id"])))
		%SideCol.add_child(play)

func _bundle_saving(it: Dictionary) -> int:
	var total := 0
	for sub in it["items"]:
		total += int(PlayerData.item(sub).get("price", 0))
	if total <= 0:
		return 0
	return int(round(100.0 * (1.0 - float(it["price"]) / total)))

func _on_buy_button() -> void:
	if _sel == "":
		return
	if _is_equipped(_sel):
		navigate.emit("garage")
	elif PlayerData.is_owned(_sel):
		_equip_now(_sel)
	else:
		_open_confirm(PlayerData.item(_sel))

# ------------------------------------------------------------------ purchase flow
func _open_confirm(it: Dictionary) -> void:
	if PlayerData.is_owned(it["id"]):
		toast.emit("ALREADY OWNED - EQUIP IT IN THE GARAGE")
		return
	if _buying != "":
		toast.emit("FINISH THE PURCHASE IN YOUR WALLET FIRST")
		return
	sfx("click")
	_modal_body = UIKit.vbox(20)
	var row := UIKit.hbox(28)
	var art_panel := UIKit.panel(&"Well")
	art_panel.add_child(UIKit.art(it["art"], Vector2(380, 210)))
	row.add_child(art_panel)
	var info := UIKit.vbox(8, BoxContainer.ALIGNMENT_CENTER)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UIKit.label(it["name"], 48, &"ArcTrackName"))
	var rp := UIKit.rarity_pill(it["rarity"], 20)
	rp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	info.add_child(rp)
	info.add_child(UIKit.line(it["desc"], 22))
	if it.has("items"):
		for sub in it["items"]:
			var r := UIKit.hbox(8)
			r.add_child(UIKit.icon("ico_check" if PlayerData.owned.has(sub) else "ico_plus", 28))
			r.add_child(UIKit.label(PlayerData.item(sub).get("name", sub), 22))
			info.add_child(r)
		var bp := PlayerData.bundle_progress(it["id"])
		if bp.x > 0:
			info.add_child(UIKit.colored("YOU ALREADY OWN %d OF THESE. THE PRICE STAYS THE SAME." % bp.x, 18, NeonUI.ORANGE))
	info.add_child(UIKit.colored("COSMETIC ONLY  •  NO STAT BOOST", 20, UIKit.CYAN))
	if it.has("credit"):
		info.add_child(UIKit.colored("MODEL: " + str(it["credit"]).to_upper(), 16, UIKit.DIM))
	row.add_child(info)
	_modal_body.add_child(row)
	var price := PlayerData.price_of(str(it["id"]))
	var price_row := UIKit.hbox(14, BoxContainer.ALIGNMENT_CENTER)
	price_row.add_child(UIKit.icon("ico_sga", 52))
	price_row.add_child(UIKit.colored(UIKit.fmt(price) + " SGA", 44, UIKit.GOLD))
	_modal_body.add_child(price_row)
	var have := "YOU HAVE  %s SGA" % UIKit.fmt(PlayerData.spendable_sga())
	if PlayerData.sga_unclaimed > 0:
		have += "  (%s UNCLAIMED, USED FIRST)" % UIKit.fmt(PlayerData.sga_unclaimed)
	_modal_body.add_child(UIKit.colored(have, 22, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var defs := [
		["CANCEL", &"TabButton", close_modal],
		["BUY  •  %s SGA" % UIKit.fmt(price), &"GoldButton", _purchase_sga.bind(it)],
	]
	if it["cat"] == "horns":
		defs.insert(1, ["LISTEN", &"TabButton", func(): garage_horn.emit(str(it["id"]))])
	_modal_body.add_child(modal_buttons(defs))
	open_modal("CONFIRM PURCHASE", _modal_body, 1300)

## Pay with SGA from the wallet (host page verifies the payment).
func _purchase_sga(it: Dictionary) -> void:
	# Unclaimed match winnings first: instant, no wallet.
	if PlayerData.sga_unclaimed >= PlayerData.price_of(str(it["id"])):
		var err := PlayerData.buy_with_unclaimed(str(it["id"]))
		if err != "":
			sfx("error")
			toast.emit(err)
			return
		refresh_header()
		_show_unlocked(str(it["id"]))
		return
	if WebBridge.is_web() and not PlayerData.wallet_connected:
		toast.emit("CONNECT YOUR WALLET TO PAY WITH SGA")
		_to_wallet()
		return
	if not WebBridge.is_web() and not PlayerData.sandbox():
		toast.emit(WebBridge.NO_WALLET_HERE)
		return
	if PlayerData.coins < PlayerData.price_of(str(it["id"])):
		sfx("error")
		toast.emit("NOT ENOUGH SGA - WIN ONLINE MATCHES AND CLAIM")
		return
	_purchase(it)

func _purchase(it: Dictionary) -> void:
	if _buying != "":
		return
	_buying = it["id"]
	_buy_started = Time.get_ticks_msec() * 0.001
	# swap the buttons for a status line while the payment runs
	var buttons := _modal_body.get_child(_modal_body.get_child_count() - 1)
	buttons.queue_free()
	var status := UIKit.hbox(16, BoxContainer.ALIGNMENT_CENTER)
	var spin := UIKit.icon("ico_sga", 52)
	status.add_child(spin)
	status.add_child(UIKit.label("CONFIRM IN YOUR WALLET..." if WebBridge.is_web() else "PROCESSING...", 30, &"GoldLabel"))
	_modal_body.add_child(status)
	spin.pivot_offset = Vector2(26, 26)
	var tw := spin.create_tween().set_loops()
	tw.tween_property(spin, "scale:x", -1.0, 0.25)
	tw.tween_property(spin, "scale:x", 1.0, 0.25)
	# price is informational only: the host page charges its own catalog price
	WebBridge.request("shop_purchase", {"item_id": it["id"], "price": PlayerData.price_of(str(it["id"]))})

func _on_shop_result(d: Dictionary) -> void:
	var id := str(d.get("item_id", ""))
	if id != _buying:
		return
	_buying = ""
	refresh_header()
	if not bool(d.get("ok", false)):
		close_modal()
		sfx("error")
		toast.emit(str(d.get("error", "PURCHASE FAILED")).to_upper())
		_refresh(false)
		return
	_show_unlocked(id)

func _show_unlocked(id: String) -> void:
	sfx("coin")
	var it := PlayerData.item(id)
	_sel = id
	_refresh(false)
	showroom_accent.emit(UIKit.GOLD, true)      # gold burst on the kart behind the window
	var body := UIKit.vbox(18, BoxContainer.ALIGNMENT_CENTER)
	var a := UIKit.art(it.get("art", "ico_star"), Vector2(520, 260))
	body.add_child(a)
	body.add_child(UIKit.label(str(it.get("name", "")), 48, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(UIKit.colored("IS NOW YOURS", 24, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(modal_buttons([
		["KEEP SHOPPING", &"TabButton", close_modal],
		["EQUIP NOW", &"GoldButton", _equip_now.bind(id)],
	]))
	open_modal("UNLOCKED!", body, 900)
	a.pivot_offset = Vector2(260, 130)
	a.scale = Vector2(0.3, 0.3)
	a.create_tween().tween_property(a, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

## Puts the new item (or every item of a bundle) on the kart and opens the garage.
func _equip_now(id: String) -> void:
	var it := PlayerData.item(id)
	var ids: Array = it.get("items", [id])
	for sub in ids:
		var cat := str(PlayerData.item(str(sub)).get("cat", ""))
		if PlayerData.SLOTS.has(cat) and PlayerData.is_owned(str(sub)):
			PlayerData.equipped[PlayerData.SLOTS[cat]] = str(sub)
	PlayerData.save()
	close_modal(true)
	toast.emit("EQUIPPED")
	navigate.emit("garage")

func _to_wallet() -> void:
	close_modal(true)
	navigate.emit("wallet")

func _buy_sga() -> void:
	close_modal()
	if WebBridge.is_web():
		WebBridge.request("buy_sga")
	else:
		toast.emit(WebBridge.NO_WALLET_HERE)
