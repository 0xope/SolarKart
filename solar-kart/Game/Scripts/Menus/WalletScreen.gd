extends MenuScreen

## Wallet: connect / disconnect, SOL + SGA balances, earnings overview,
## claim pending SGA and recent activity. All wallet work happens in the host
## page (WebBridge) - Godot only displays state and asks for actions.

var _waiting := false

func _setup() -> void:
	%ConnectButton.pressed.connect(_connect)
	%DisconnectButton.pressed.connect(_disconnect)
	%RefreshButton.pressed.connect(func(): WebBridge.request("wallet_refresh"))
	%CopyButton.pressed.connect(_copy)
	%ClaimButton.pressed.connect(_claim)
	WebBridge.on("wallet_state", _on_state)
	WebBridge.on("claim_result", _on_claim)
	_show_state(false)

func on_enter() -> void:
	super.on_enter()
	_show_state(false)
	WebBridge.request("wallet_refresh")

func _process(delta: float) -> void:
	# idle float on the wallet art + glow pulse on the claim button
	if %ConnectView.visible:
		%WalletArt.position.y = sin(Time.get_ticks_msec() * 0.003) * 6.0
	if %ConnectedView.visible and PlayerData.sga_pending > 0 and not _waiting:
		var k := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
		%ClaimButton.modulate = Color(1, k + 0.15, k)
		%Gift.rotation = sin(Time.get_ticks_msec() * 0.008) * 0.06
	elif delta > 0.0:
		%ClaimButton.modulate = Color.WHITE

func _connect() -> void:
	if _waiting:
		return
	_waiting = true
	%ConnectButton.text = "OPENING WALLET..." if WebBridge.is_web() else "CONNECTING..."
	%ConnectButton.disabled = true
	WebBridge.request("wallet_connect")

func _disconnect() -> void:
	var body := UIKit.vbox(24)
	body.add_child(UIKit.body("Disconnect %s? Your earnings stay safe on your account." % PlayerData.short_address(), 26))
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
	if PlayerData.sga_pending <= 0:
		toast.emit("NOTHING TO CLAIM YET - FINISH TOP 3 IN AN ONLINE MATCH!")
		return
	_waiting = true
	%ClaimButton.text = "SIGN..." if WebBridge.is_web() else "..."
	%ClaimButton.disabled = true
	WebBridge.request("claim_rewards")

func _on_state(_d: Dictionary) -> void:
	var was_connected: bool = %ConnectedView.visible
	_waiting = false
	%ConnectButton.text = "CONNECT WALLET"
	%ConnectButton.disabled = false
	_show_state(not was_connected and PlayerData.wallet_connected)
	if not was_connected and PlayerData.wallet_connected:
		sfx("coin")
		toast.emit("WALLET CONNECTED")

func _on_claim(d: Dictionary) -> void:
	_waiting = false
	%ClaimButton.text = "CLAIM"
	%ClaimButton.disabled = false
	if bool(d.get("ok", false)):
		sfx("coin")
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
	%SgaValue.text = UIKit.fmt(PlayerData.coins)
	%AddressLabel.text = PlayerData.short_address()
	%EarnedValue.text = UIKit.fmt(PlayerData.sga_earned)
	%ClaimedValue.text = UIKit.fmt(PlayerData.sga_claimed)
	%PendingValue.text = UIKit.fmt(PlayerData.sga_pending)
	%PendingValue.add_theme_color_override("font_color", UIKit.GOLD if PlayerData.sga_pending > 0 else UIKit.WHITE)
	if PlayerData.sga_pending > 0:
		%ClaimText.text = "%s SGA in prizes is ready to send to your wallet." % UIKit.fmt(PlayerData.sga_pending)
	else:
		%ClaimText.text = "All caught up! Finish top 3 in an online match to win SGA prizes."
	%ClaimButton.disabled = PlayerData.sga_pending <= 0 or _waiting
	UIKit.clear(%ActivityRows)
	if PlayerData.activity.is_empty():
		%ActivityRows.add_child(UIKit.colored("NO ACTIVITY YET", 24, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	for i in PlayerData.activity.size():
		var a: Dictionary = PlayerData.activity[i]
		var p := UIKit.panel(&"Row")
		var r := UIKit.hbox(14)
		var amt := int(a.get("amount", 0))
		r.add_child(UIKit.icon("ico_coin" if amt >= 0 else "ico_flag", 36))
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
