extends MenuScreen

## Cosmetic shop: karts, skins, trails, glows, horns, bundles. Purchases go
## through WebBridge ("shop_purchase"): in the Web build the host page takes the
## real SGA payment with the player's wallet and confirms it server-side before
## anything unlocks. The page must charge its own catalog price, never the
## price sent from here. Nothing in the shop changes how a kart drives.

const PER_PAGE := 6
const PURCHASE_TIMEOUT := 90.0   # seconds to wait for the wallet / server

var _cat := "karts"
var _page := 0
var _buying := ""
var _buy_started := 0.0
var _modal_body: VBoxContainer = null
var _return_to := ""   # "garage" when the garage sent us here to buy a previewed item

func _setup() -> void:
	add_category_tab(%Categories, "glows", "GLOWS", "ico_glow", "horns", 90.0)
	for b in %Categories.get_children():
		(b as Button).pressed.connect(_select_cat.bind(String(b.name)))
	%BuySgaButton.pressed.connect(_buy_sga)
	%PrevPage.pressed.connect(_turn.bind(-1))
	%NextPage.pressed.connect(_turn.bind(1))
	WebBridge.on("shop_result", _on_shop_result)
	_refresh()

func on_enter() -> void:
	super.on_enter()
	_return_to = ""
	if MenuScreen.shop_focus != "":
		_cat = MenuScreen.shop_focus
		_page = 0
		MenuScreen.shop_focus = ""
	if MenuScreen.shop_buy != "":
		var it := PlayerData.item(MenuScreen.shop_buy)
		MenuScreen.shop_buy = ""
		if not it.is_empty():
			_cat = str(it["cat"])
			_page = maxi(0, PlayerData.items_in(_cat).find(it)) / PER_PAGE
			_return_to = "garage"
			_refresh()
			call_deferred("_open_confirm", it)
			return
	_refresh()

func go_back() -> void:
	var to := _return_to if _return_to != "" else back_target
	_return_to = ""
	navigate.emit(to)

## See an item on the 3D kart in the garage before buying it.
func _preview(it: Dictionary) -> void:
	close_modal(true)
	MenuScreen.preview_item = str(it["id"])
	navigate.emit("garage")

## Everything can be previewed on the 3D kart (horns: the kart honks).
static func _has_3d_preview(_it: Dictionary) -> bool:
	return true

func _process(_delta: float) -> void:
	if _buying != "" and Time.get_ticks_msec() * 0.001 - _buy_started > PURCHASE_TIMEOUT:
		_buying = ""
		close_modal()
		sfx("error")
		toast.emit("NO ANSWER FROM YOUR WALLET YET. IF IT PAID, THE ITEM APPEARS AFTER THE NEXT REFRESH")
		WebBridge.request("wallet_refresh")
		_refresh()

func _select_cat(cat: String) -> void:
	_cat = cat
	_page = 0
	_refresh()

func _turn(step: int) -> void:
	var pages := _page_count()
	_page = wrapi(_page + step, 0, pages)
	_refresh()

func _page_count() -> int:
	return maxi(1, ceili(PlayerData.items_in(_cat).size() / float(PER_PAGE)))

func _refresh() -> void:
	refresh_header()
	for b in %Categories.get_children():
		(b as Button).theme_type_variation = &"GoldButton" if String(b.name) == _cat else &"TabButton"
		(b as Button).add_theme_font_size_override("font_size", 24)
	var items := PlayerData.items_in(_cat)
	_page = clampi(_page, 0, _page_count() - 1)
	UIKit.clear(%Grid)
	var start := _page * PER_PAGE
	for i in range(start, mini(start + PER_PAGE, items.size())):
		var c := _card(items[i])
		%Grid.add_child(c)
		UIKit.pop_in(c, (i - start) * 0.05)
	var pages := _page_count()
	%Pager.visible = pages > 1
	UIKit.clear(%Dots)
	for p in pages:
		var d := ColorRect.new()
		d.custom_minimum_size = Vector2(22, 22)
		d.color = UIKit.CYAN if p == _page else NeonUI.LINE
		%Dots.add_child(d)

func _card(it: Dictionary) -> PanelContainer:
	var id: String = it["id"]
	var owned := PlayerData.is_owned(id)
	var p := UIKit.panel(&"RowGold" if owned else &"")
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(6)
	var top := UIKit.hbox(10)
	var nm := UIKit.label(it["name"], 30)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	top.add_child(nm)
	if it["cat"] == "horns":
		var play := UIKit.button("", &"", "ico_speaker", 22)
		play.custom_minimum_size = Vector2(56, 52)
		play.tooltip_text = "Listen"
		play.pressed.connect(play_horn.bind(id))
		top.add_child(play)
	elif _has_3d_preview(it):
		var look := UIKit.button("", &"", "ico_eye", 22)
		look.custom_minimum_size = Vector2(56, 52)
		look.tooltip_text = "Preview in 3D"
		look.pressed.connect(_preview.bind(it))
		top.add_child(look)
	top.add_child(UIKit.rarity_pill(it["rarity"], 18))
	col.add_child(top)
	var art_btn := Button.new()
	art_btn.flat = true
	art_btn.focus_mode = Control.FOCUS_NONE
	art_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_btn.custom_minimum_size = Vector2(0, 120)
	var a := UIKit.art(it["art"], Vector2(0, 0))
	a.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_btn.add_child(a)
	art_btn.pressed.connect(_open_confirm.bind(it))
	col.add_child(art_btn)
	if it.has("items"):
		var bp := PlayerData.bundle_progress(id)
		var line := "%d ITEMS  •  SAVE %d%%" % [bp.y, _bundle_saving(it)]
		if bp.x > 0 and bp.x < bp.y:
			line = "YOU OWN %d / %d" % [bp.x, bp.y]
		col.add_child(UIKit.colored(line, 20, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	elif it["cat"] == "karts":
		col.add_child(UIKit.colored("NEW 3D KART  •  SAME STATS ONLINE", 18, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	var bottom := UIKit.hbox(12)
	if int(it["price"]) > 0 and not owned:
		col.add_child(UIKit.colored("OR  %s SGA" % UIKit.fmt(int(it["price"])), 18, UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	var price := UIKit.value_pill("ico_coin", "FREE" if int(it["price"]) == 0 else UIKit.fmt(PlayerData.coin_price(id)), 30)
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(price)
	var b: Button
	if owned:
		b = UIKit.button("OWNED", &"GreenButton", "ico_check", 26)
		b.pressed.connect(func(): navigate.emit("garage"))
		b.tooltip_text = "Equip it in the Garage"
	else:
		b = UIKit.button("BUY  >>", &"GoldButton", "", 32)
		b.pressed.connect(_open_confirm.bind(it))
	b.custom_minimum_size = Vector2(200, 70)
	bottom.add_child(b)
	col.add_child(bottom)
	p.add_child(col)
	return p

func _bundle_saving(it: Dictionary) -> int:
	var total := 0
	for sub in it["items"]:
		total += int(PlayerData.item(sub).get("price", 0))
	if total <= 0:
		return 0
	return int(round(100.0 * (1.0 - float(it["price"]) / total)))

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
	info.add_child(UIKit.label(it["name"], 44, &"TitleLabel"))
	var rp := UIKit.rarity_pill(it["rarity"], 20)
	rp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	info.add_child(rp)
	info.add_child(UIKit.body(it["desc"], 22))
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
	var price := int(it["price"])
	var cprice := PlayerData.coin_price(str(it["id"]))
	var price_row := UIKit.hbox(14, BoxContainer.ALIGNMENT_CENTER)
	price_row.add_child(UIKit.icon("ico_coin", 52))
	price_row.add_child(UIKit.colored(UIKit.fmt(cprice) + (" COIN" if cprice == 1 else " COINS"), 44, UIKit.GOLD))
	price_row.add_child(UIKit.colored("OR", 24, UIKit.DIM))
	price_row.add_child(UIKit.icon("ico_sga", 44))
	price_row.add_child(UIKit.colored(UIKit.fmt(price) + " SGA", 36, UIKit.GOLD))
	_modal_body.add_child(price_row)
	var have := "YOU HAVE  %s COINS" % UIKit.fmt(PlayerData.race_coins)
	if PlayerData.wallet_connected or PlayerData.sandbox():
		have += "  •  %s SGA" % UIKit.fmt(PlayerData.coins)
	_modal_body.add_child(UIKit.colored(have, 22, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	_modal_body.add_child(modal_buttons(_with_preview(it, [
		["CANCEL", &"TabButton", close_modal],
		["BUY • COINS", &"GoldButton", _purchase_coins.bind(it)],
		["BUY • SGA", &"TabButton", _purchase_sga.bind(it)],
	])))
	open_modal("CONFIRM PURCHASE", _modal_body, 1300)

## Adds a "PREVIEW" button next to CANCEL for items that have a 3D look
## (not when the garage already sent us here from a preview).
func _with_preview(it: Dictionary, defs: Array) -> Array:
	if _has_3d_preview(it) and _return_to != "garage":
		defs.insert(1, ["PREVIEW", &"TabButton", _preview.bind(it)])
	if it["cat"] == "horns":
		defs.insert(1, ["LISTEN", &"TabButton", play_horn.bind(str(it["id"]))])
	return defs

## Pay with coins earned by racing: instant, no wallet needed.
func _purchase_coins(it: Dictionary) -> void:
	var err := PlayerData.buy_with_coins(str(it["id"]))
	if err != "":
		sfx("error")
		toast.emit(err)
		return
	refresh_header()
	_show_unlocked(str(it["id"]))

## Pay with SGA from the wallet (host page verifies the payment).
func _purchase_sga(it: Dictionary) -> void:
	if WebBridge.is_web() and not PlayerData.wallet_connected:
		toast.emit("CONNECT YOUR WALLET TO PAY WITH SGA")
		_to_wallet()
		return
	if not WebBridge.is_web() and not PlayerData.sandbox():
		toast.emit(WebBridge.NO_WALLET_HERE)
		return
	if PlayerData.coins < int(it["price"]):
		sfx("error")
		toast.emit("NOT ENOUGH SGA - PAY WITH COINS OR GET MORE SGA")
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
	var spin := UIKit.icon("ico_coin", 52)
	status.add_child(spin)
	status.add_child(UIKit.label("CONFIRM IN YOUR WALLET..." if WebBridge.is_web() else "PROCESSING...", 30, &"GoldLabel"))
	_modal_body.add_child(status)
	spin.pivot_offset = Vector2(26, 26)
	var tw := spin.create_tween().set_loops()
	tw.tween_property(spin, "scale:x", -1.0, 0.25)
	tw.tween_property(spin, "scale:x", 1.0, 0.25)
	# price is informational only: the host page charges its own catalog price
	WebBridge.request("shop_purchase", {"item_id": it["id"], "price": int(it["price"])})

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
		_refresh()
		return
	_show_unlocked(id)

func _show_unlocked(id: String) -> void:
	sfx("coin")
	var it := PlayerData.item(id)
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
	_refresh()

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
