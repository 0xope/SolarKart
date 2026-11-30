extends MenuScreen

## Cosmetic shop: karts, skins, trails, horns, bundles. Purchases go through
## WebBridge ("shop_purchase") so in the Web build the host page takes the real
## SGA payment and confirms it server-side before anything unlocks.

const PER_PAGE := 6

var _cat := "karts"
var _page := 0
var _buying := ""
var _modal_body: VBoxContainer = null

func _setup() -> void:
	for b in %Categories.get_children():
		(b as Button).pressed.connect(_select_cat.bind(String(b.name)))
	%BuySgaButton.pressed.connect(_buy_sga)
	%PrevPage.pressed.connect(_turn.bind(-1))
	%NextPage.pressed.connect(_turn.bind(1))
	WebBridge.on("shop_result", _on_shop_result)
	_refresh()

func on_enter() -> void:
	super.on_enter()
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
		(b as Button).add_theme_font_size_override("font_size", 26)
	var items := PlayerData.items_in(_cat)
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
		d.color = UIKit.GOLD if p == _page else Color(0.15, 0.3, 0.6)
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
	if it.has("pitch"):
		var play := UIKit.button("", &"", "ico_speaker", 22)
		play.custom_minimum_size = Vector2(56, 52)
		play.pressed.connect(play_horn.bind(float(it["pitch"])))
		top.add_child(play)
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
		col.add_child(UIKit.colored("3 ITEMS  •  SAVE %d%%" % _bundle_saving(it), 20, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	var bottom := UIKit.hbox(12)
	var price := UIKit.value_pill("ico_coin", "FREE" if int(it["price"]) == 0 else UIKit.fmt(int(it["price"])), 30)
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
			r.add_child(UIKit.icon("ico_check", 28))
			r.add_child(UIKit.label(PlayerData.item(sub).get("name", sub), 22))
			info.add_child(r)
	info.add_child(UIKit.colored("COSMETIC ONLY  •  NO STAT BOOST", 20, UIKit.CYAN))
	row.add_child(info)
	_modal_body.add_child(row)
	var price := int(it["price"])
	var price_row := UIKit.hbox(16, BoxContainer.ALIGNMENT_CENTER)
	price_row.add_child(UIKit.icon("ico_coin", 56))
	price_row.add_child(UIKit.colored(UIKit.fmt(price) + " SGA", 48, UIKit.GOLD))
	price_row.add_child(UIKit.spacer(30))
	price_row.add_child(UIKit.colored("YOU HAVE  " + UIKit.fmt(PlayerData.coins), 24, UIKit.DIM))
	_modal_body.add_child(price_row)
	if PlayerData.coins < price:
		_modal_body.add_child(UIKit.colored("NOT ENOUGH SGA", 28, UIKit.RED, HORIZONTAL_ALIGNMENT_CENTER))
		_modal_body.add_child(modal_buttons([
			["CANCEL", &"TabButton", close_modal],
			["GET SGA", &"GoldButton", _buy_sga],
		]))
	else:
		_modal_body.add_child(modal_buttons([
			["CANCEL", &"TabButton", close_modal],
			["BUY NOW", &"GoldButton", _purchase.bind(it)],
		]))
	open_modal("CONFIRM PURCHASE", _modal_body, 980)

func _purchase(it: Dictionary) -> void:
	if _buying != "":
		return
	_buying = it["id"]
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
	sfx("coin")
	var it := PlayerData.item(id)
	var body := UIKit.vbox(18, BoxContainer.ALIGNMENT_CENTER)
	var a := UIKit.art(it.get("art", "ico_star"), Vector2(520, 260))
	body.add_child(a)
	body.add_child(UIKit.label(str(it.get("name", "")), 48, &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(UIKit.colored("IS NOW YOURS - EQUIP IT IN THE GARAGE", 24, UIKit.CYAN, HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(modal_buttons([
		["KEEP SHOPPING", &"TabButton", close_modal],
		["TO GARAGE", &"GoldButton", _to_garage],
	]))
	open_modal("UNLOCKED!", body, 900)
	a.pivot_offset = Vector2(260, 130)
	a.scale = Vector2(0.3, 0.3)
	a.create_tween().tween_property(a, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_refresh()

func _to_garage() -> void:
	close_modal(true)
	navigate.emit("garage")

func _buy_sga() -> void:
	close_modal()
	if WebBridge.is_web():
		WebBridge.request("buy_sga")
	else:
		toast.emit("BUY SGA OPENS FROM THE WEB VERSION")
