extends MenuScreen

## Wallet: connect / disconnect, SOL + SGA balances, earnings overview,
## claim pending SGA and recent activity. All wallet work happens in the host
## page (WebBridge -> web/bridge.js) - Godot only displays state and asks for actions.
##
## CONNECT WALLET opens a picker with 5 Solana wallets. The page tells us which
## ones it can see: DETECTED (extension / inside the wallet app), OPEN APP (phone
## browser: the site reopens inside the wallet app) or NOT INSTALLED (desktop).

## Picker order. Ids must match WALLETS in web/bridge.js.
const WALLETS := [
	["phantom", "PHANTOM"], ["solflare", "SOLFLARE"], ["backpack", "BACKPACK"],
	["okx", "OKX WALLET"], ["trust", "TRUST WALLET"],
]

var _waiting := false
var _rows := {}                 # wallet id -> {"row", "status", "icon"}
var _actions := {}              # wallet id -> "connect" | "open_app" | "install"
var _install := {}              # wallet id -> download page
var _note: Label = null         # picker message line (null when the picker is closed)

func _setup() -> void:
	%ConnectButton.pressed.connect(_connect)
	%DisconnectButton.pressed.connect(_disconnect)
	%RefreshButton.pressed.connect(func(): WebBridge.request("wallet_refresh"))
	%CopyButton.pressed.connect(_copy)
	%ClaimButton.pressed.connect(_claim)
	WebBridge.on("wallet_state", _on_state)
	WebBridge.on("claim_result", _on_claim)
	WebBridge.on("wallet_list", _on_list)
	WebBridge.on("wallet_progress", _on_progress)
	WebBridge.on("wallet_error", _on_error)
	_show_state(false)

func on_enter() -> void:
	super.on_enter()
	_show_state(false)
	WebBridge.request("wallet_refresh")

func _process(delta: float) -> void:
	# idle float on the wallet art + glow pulse on the claim button
	if %ConnectView.visible:
		%WalletArt.position.y = sin(Time.get_ticks_msec() * 0.003) * 6.0
	if %ConnectedView.visible and PlayerData.claimable() > 0 and not _waiting:
		var k := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
		%ClaimButton.modulate = Color(1, k + 0.15, k)
		%Gift.rotation = sin(Time.get_ticks_msec() * 0.008) * 0.06
	elif delta > 0.0:
		%ClaimButton.modulate = Color.WHITE

func _connect() -> void:
	if _waiting:
		return
	sfx("click")
	_open_picker()
	WebBridge.request("wallet_list")

# ------------------------------------------------------------------ wallet picker
func _open_picker() -> void:
	var body := UIKit.vbox(14)
	_note = UIKit.line("Pick your Solana wallet. Signing in is free: no transaction.", 22)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_note)
	var list := UIKit.vbox(10)
	_rows.clear()
	for w in WALLETS:
		list.add_child(_wallet_row(w[0], w[1]))
	body.add_child(list)
	body.add_child(modal_buttons([["CANCEL", &"TabButton", _close_picker]]))
	open_modal("CONNECT WALLET", body, 820)

func _wallet_row(id: String, title: String) -> Control:
	var p := UIKit.panel(&"Row")
	p.custom_minimum_size = Vector2(0, 84)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.set_meta("pad_focus", true)       # PadNav: rows can be picked with a gamepad
	var r := UIKit.hbox(16)
	# Bundled logo (Game/UI/Pixel/wallet_<id>.png); generic wallet icon if it is missing.
	var ic := UIKit.icon("wallet_" + id if UIKit.tex("wallet_" + id) != null else "ico_wallet", 52)
	r.add_child(ic)
	var nm := UIKit.label(title, 30)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(nm)
	var st := UIKit.colored("...", 22, UIKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	st.custom_minimum_size = Vector2(220, 0)
	r.add_child(st)
	p.add_child(r)
	p.gui_input.connect(_on_row_input.bind(id))
	_rows[id] = {"row": p, "status": st, "icon": ic}
	return p

func _on_row_input(e: InputEvent, id: String) -> void:
	if e.is_action_pressed("ui_accept") and not e.is_echo():
		get_viewport().set_input_as_handled()
		_pick(id)
	elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and not (e as InputEventMouseButton).pressed:
		_pick(id)

func _pick(id: String) -> void:
	if _waiting:
		return
	var action := String(_actions.get(id, "connect"))
	if action == "install":
		sfx("error")
		_set_note("%s IS NOT INSTALLED. INSTALL IT, THEN COME BACK." % _title(id), UIKit.GOLD)
		var url := String(_install.get(id, ""))
		if url != "":
			OS.shell_open(url)
		return
	sfx("click")
	_waiting = true
	_set_note(("OPENING %s APP..." if action == "open_app" else "CONNECTING TO %s...") % _title(id), UIKit.CYAN)
	for k in _rows:
		(_rows[k]["row"] as Control).modulate = Color.WHITE if k == id else Color(1, 1, 1, 0.35)
	WebBridge.request("wallet_connect", {"wallet": id})

func _title(id: String) -> String:
	for w in WALLETS:
		if w[0] == id:
			return w[1]
	return "WALLET"

func _picker_open() -> bool:
	return _note != null and is_instance_valid(_note) and _note.is_inside_tree()

func _set_note(text: String, color: Color) -> void:
	if _picker_open():
		_note.text = text
		_note.add_theme_color_override("font_color", color)

func _close_picker() -> void:
	_waiting = false
	_note = null
	close_modal()

func _on_list(d: Dictionary) -> void:
	if not _picker_open():
		return
	if d.has("error"):
		_set_note(str(d["error"]), UIKit.GOLD)
	for w in d.get("wallets", []):
		if not (w is Dictionary) or not _rows.has(str(w.get("id", ""))):
			continue
		var id := str(w["id"])
		var action := str(w.get("action", "install"))
		_actions[id] = action
		_install[id] = str(w.get("install", ""))
		var st := _rows[id]["status"] as Label
		match action:
			"connect":
				st.text = "DETECTED"
				st.add_theme_color_override("font_color", UIKit.GREEN)
			"open_app":
				st.text = "OPEN APP  >"
				st.add_theme_color_override("font_color", UIKit.CYAN)
			_:
				st.text = "NOT INSTALLED"
				st.add_theme_color_override("font_color", UIKit.DIM)
		# The page's icon only fills in when we have no bundled logo for this wallet.
		var tex: Texture2D = null if UIKit.tex("wallet_" + id) != null else _icon_from_data_uri(str(w.get("icon", "")))
		if tex != null:
			(_rows[id]["icon"] as TextureRect).texture = tex

func _on_progress(d: Dictionary) -> void:
	_set_note(str(d.get("text", "")), UIKit.CYAN)

func _on_error(d: Dictionary) -> void:
	_waiting = false
	sfx("error")
	var msg := str(d.get("error", "COULD NOT CONNECT"))
	if _picker_open():
		_set_note(msg, UIKit.RED)
		for k in _rows:
			(_rows[k]["row"] as Control).modulate = Color.WHITE
	else:
		toast.emit(msg)

## Wallet icons arrive as data: URIs from the page (SVG / PNG / WEBP / JPEG).
static func _icon_from_data_uri(uri: String) -> Texture2D:
	var comma := uri.find(",")
	if not uri.begins_with("data:image/") or comma < 0 or not uri.substr(0, comma).ends_with(";base64"):
		return null
	var raw := Marshalls.base64_to_raw(uri.substr(comma + 1))
	if raw.is_empty():
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if uri.begins_with("data:image/svg"):
		err = img.load_svg_from_buffer(raw, 2.0)
	elif uri.begins_with("data:image/png"):
		err = img.load_png_from_buffer(raw)
	elif uri.begins_with("data:image/webp"):
		err = img.load_webp_from_buffer(raw)
	elif uri.begins_with("data:image/jpeg") or uri.begins_with("data:image/jpg"):
		err = img.load_jpg_from_buffer(raw)
	if err != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)

func _disconnect() -> void:
	var body := UIKit.vbox(24)
	body.add_child(modal_text("Disconnect %s? Your earnings stay safe on your account." % PlayerData.short_address(), 26))
	body.add_child(modal_buttons([
		["CANCEL", &"TabButton", close_modal],
		["DISCONNECT", &"RedButton", _do_disconnect],
	]))
	open_modal("DISCONNECT", body)

func _do_disconnect() -> void:
	close_modal()
	WebBridge.request("wallet_disconnect")

func _copy() -> void:
	DisplayServer.clipboard_set(PlayerData.wallet_address)
	UIKit.punch(%CopyButton, 1.2)
	toast.emit("ADDRESS COPIED")

func _claim() -> void:
	if _waiting:
		return
	if PlayerData.claimable() <= 0:
		toast.emit("NOTHING TO CLAIM YET")
		return
	_waiting = true
	%ClaimButton.text = "SENDING..."
	%ClaimButton.disabled = true
	WebBridge.request("claim_rewards", {"coins": PlayerData.claimable()})

func _on_state(_d: Dictionary) -> void:
	var was_connected: bool = %ConnectedView.visible
	_waiting = false
	%ConnectButton.text = "CONNECT WALLET"
	%ConnectButton.disabled = false
	_show_state(not was_connected and PlayerData.wallet_connected)
	if PlayerData.wallet_connected and _picker_open():
		_close_picker()
	if not was_connected and PlayerData.wallet_connected:
		sfx("coin")
		toast.emit("%s CONNECTED" % (PlayerData.wallet_name.to_upper() if PlayerData.wallet_name != "" else "WALLET"))

func _on_claim(d: Dictionary) -> void:
	_waiting = false
	%ClaimButton.text = "CLAIM"
	%ClaimButton.disabled = false
	if bool(d.get("ok", false)):
		sfx("coin")
		if PlayerData.LOCAL_SGA_PRIZES:
			PlayerData.sga_unclaimed = maxi(0, PlayerData.sga_unclaimed - int(d.get("coins", d.get("amount", 0))))
		PlayerData.record_claim(int(d.get("amount", 0)))     # total + RECENT ACTIVITY (saves)
		toast.emit("%s SGA SENT TO YOUR WALLET" % UIKit.fmt(int(d.get("amount", 0))))
		UIKit.punch(%SgaValue, 1.25)
	else:
		sfx("error")
		toast.emit(str(d.get("error", "CLAIM FAILED")).to_upper())
	_show_state(false)

func _show_state(animate: bool) -> void:
	refresh_header()
	var on := PlayerData.wallet_connected
	%ConnectView.visible = not on
	%ConnectedView.visible = on
	if not on:
		return
	%SolValue.text = "%.2f SOL" % PlayerData.sol_balance
	%UsdValue.text = "≈ $%.2f USD" % PlayerData.sol_usd
	%UsdValue.visible = PlayerData.sol_usd > 0.0
	if PlayerData.wallet_network != "" and PlayerData.wallet_network != "mainnet":
		%UsdValue.text = PlayerData.wallet_network.to_upper() + " (TEST NETWORK)"
		%UsdValue.visible = true
	%SgaValue.text = UIKit.fmt(PlayerData.coins)
	%AddressLabel.text = PlayerData.short_address()
	PlayerData._rebuild_activity()          # fresh "2H AGO" times
	%EarnedValue.text = UIKit.fmt(PlayerData.sga_earned)
	%ClaimedValue.text = UIKit.fmt(PlayerData.claimed_total())
	var pending := PlayerData.claimable()
	%PendingValue.text = UIKit.fmt(pending)
	%PendingValue.add_theme_color_override("font_color", UIKit.GOLD if pending > 0 else UIKit.WHITE)
	if pending > 0:
		%ClaimText.text = "%s SGA from online matches is ready to send to your wallet." % UIKit.fmt(pending)
	else:
		%ClaimText.text = "Nothing to claim. Play online matches to earn SGA."
	%ClaimButton.disabled = pending <= 0 or _waiting
	UIKit.clear(%ActivityRows)
	if PlayerData.activity.is_empty():
		var none := UIKit.colored("NO ACTIVITY YET  -  YOUR CLAIMS AND REWARDS SHOW UP HERE", 24, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		none.size_flags_vertical = Control.SIZE_EXPAND_FILL      # centred in the empty panel
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		%ActivityRows.add_child(none)
	for i in PlayerData.activity.size():
		var a: Dictionary = PlayerData.activity[i]
		var p := UIKit.panel(&"Row")
		var r := UIKit.hbox(14)
		var amt := int(a.get("amount", 0))
		r.add_child(UIKit.icon("ico_sga" if amt >= 0 else "ico_flag", 36))
		var t := UIKit.label(str(a.get("text", "")), 24)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(t)
		r.add_child(UIKit.colored(str(a.get("when", "")), 20, UIKit.DIM))
		var v := UIKit.colored(("+" if amt >= 0 else "") + UIKit.fmt(amt) + " SGA", 26, UIKit.GREEN if amt >= 0 else UIKit.RED, HORIZONTAL_ALIGNMENT_RIGHT)
		v.custom_minimum_size = Vector2(200, 0)
		r.add_child(v)
		p.add_child(r)
		%ActivityRows.add_child(p)
		if animate:
			UIKit.pop_in(p, i * 0.05)
	if animate:
		for n in [%ConnectedView.get_node("Balance"), %ConnectedView.get_node("Earnings"), %ConnectedView.get_node("Claim")]:
			UIKit.pop_in(n, 0.0)
