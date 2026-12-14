class_name WebBridge
extends RefCounted

## Talks to the Next.js page that hosts the Web export (wallet, shop payments,
## claims, leaderboard). Godot never signs or sends anything itself - it only
## asks the page, and the page does the wallet work (see README security notes).
##
## Godot -> page:  window.parent.postMessage({source: "solar-kart", type, data}, "*")
##   wallet_list | wallet_connect {wallet} | wallet_disconnect | wallet_refresh | claim_rewards
##   shop_purchase {item_id, price} | buy_sga | leaderboard_request {board}
##
## Page -> Godot:  iframe.contentWindow.postMessage(JSON.stringify(
##                   {source: "solar-kart-web", type, data}), "*")
##   wallet_list {wallets: [{id, name, action: connect|open_app|install, icon, install}], mobile}
##   wallet_progress {stage, text}        (connecting / signing / verifying / opening_app)
##   wallet_error {code, error, wallet?, url?}
##   wallet_state {connected, address, wallet, wallet_name, network, sol, sol_usd, sga,
##                 earned, claimed, pending, activity, owned}
## The page is web/bridge.js in the repo.
##   shop_result {item_id, ok, error?}
##   claim_result {ok, amount, error?}
##   leaderboard {board, rows: [{name, points}], me: {position, name, points}}
##
## Outside the browser, debug builds answer every request with a local
## simulation so the menus can be tested in the editor. Release builds outside
## the browser never fake a wallet, a balance or a purchase.

const NO_WALLET_HERE := "OPEN SOLAR KART IN YOUR BROWSER OR TELEGRAM TO USE YOUR WALLET"

static var _handlers := {}          # type -> Array[Callable]
static var _rx: _Receiver = null

class _Receiver:
	var js_cb = null   # JavaScriptObject (untyped so non-web builds never touch the class)
	func on_message(args: Array) -> void:
		if args.is_empty():
			return
		var ev = args[0]
		var raw: Variant = ev.data
		if typeof(raw) != TYPE_STRING:
			return
		var msg: Variant = JSON.parse_string(raw)
		if typeof(msg) != TYPE_DICTIONARY or msg.get("source", "") != "solar-kart-web":
			return
		WebBridge._dispatch(str(msg.get("type", "")), msg.get("data", {}))

static func is_web() -> bool:
	return OS.has_feature("web")

## Subscribe to a message type. Handlers on freed objects are dropped automatically.
static func on(type: String, cb: Callable) -> void:
	_start_listening()
	if not _handlers.has(type):
		_handlers[type] = []
	for existing in _handlers[type]:
		if existing == cb:
			return
	_handlers[type].append(cb)

static func request(type: String, data := {}) -> void:
	if is_web():
		var msg := {"source": "solar-kart", "type": type, "data": data}
		JavaScriptBridge.eval("window.parent.postMessage(%s, '*');" % JSON.stringify(msg), true)
	else:
		_simulate(type, data)

static func _start_listening() -> void:
	if _rx != null or not is_web():
		return
	_rx = _Receiver.new()
	_rx.js_cb = JavaScriptBridge.create_callback(_rx.on_message)
	var win = JavaScriptBridge.get_interface("window")
	win.addEventListener("message", _rx.js_cb)
	request("wallet_refresh")

static func _dispatch(type: String, data: Variant) -> void:
	var d: Dictionary = data if typeof(data) == TYPE_DICTIONARY else {}
	match type:
		"wallet_state":
			PlayerData.apply_wallet_state(d)
		"shop_result":
			if d.get("ok", false):
				PlayerData.grant(str(d.get("item_id", "")))
	if not _handlers.has(type):
		return
	var alive: Array = []
	for cb in _handlers[type]:
		if (cb as Callable).is_valid():
			alive.append(cb)
			(cb as Callable).call(d)
	_handlers[type] = alive

# ------------------------------------------------------------------ editor / desktop simulation
static func _later(seconds: float, type: String, data: Dictionary) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		_dispatch(type, data)
		return
	tree.create_timer(seconds).timeout.connect(func(): _dispatch(type, data))

static func _sim_state() -> Dictionary:
	return {
		"connected": PlayerData.wallet_connected, "address": PlayerData.wallet_address,
		"wallet_name": "Phantom (editor test)" if PlayerData.wallet_connected else "", "network": "devnet",
		"sol": PlayerData.sol_balance, "sol_usd": PlayerData.sol_usd, "sga": PlayerData.coins,
		"earned": PlayerData.sga_earned, "claimed": PlayerData.sga_claimed, "pending": PlayerData.sga_pending,
		"activity": PlayerData.activity,
	}

static func _simulate(type: String, data: Dictionary) -> void:
	if not PlayerData.sandbox():
		_no_wallet(type, data)
		return
	match type:
		"wallet_list":
			var ws: Array = []
			for w in [["phantom", "Phantom"], ["solflare", "Solflare"], ["backpack", "Backpack"], ["okx", "OKX Wallet"], ["trust", "Trust Wallet"]]:
				ws.append({"id": w[0], "name": w[1], "action": "connect", "icon": "", "install": ""})
			_later(0.1, "wallet_list", {"wallets": ws, "mobile": false})
		"wallet_connect":
			_later(0.2, "wallet_progress", {"stage": "connecting", "text": "APPROVE THE CONNECTION (EDITOR TEST)"})
			PlayerData.wallet_connected = true
			PlayerData.wallet_address = "7F3kQm2vXbN8rTz4WcLpYh6Ds1Ae9a2Q"
			PlayerData.sol_balance = 0.43
			PlayerData.sol_usd = 72.50
			PlayerData.sga_earned = 12500
			PlayerData.sga_claimed = 10250
			PlayerData.sga_pending = 250
			PlayerData.activity = [
				{"text": "1ST PLACE - TROPICAL RING", "amount": 25, "when": "2H AGO"},
				{"text": "MATCH ENTRY FEE", "amount": -3, "when": "2H AGO"},
				{"text": "WEEKLY PRIZE (TREASURY)", "amount": 180, "when": "MON"},
				{"text": "CLAIMED TO WALLET", "amount": 1200, "when": "SUN"},
				{"text": "2ND PLACE - TROPICAL RING", "amount": 15, "when": "SAT"},
			]
			_later(0.9, "wallet_state", _sim_state())
		"wallet_disconnect":
			PlayerData.wallet_connected = false
			PlayerData.wallet_address = ""
			_later(0.2, "wallet_state", _sim_state())
		"wallet_refresh":
			_later(0.1, "wallet_state", _sim_state())
		"claim_rewards":
			if PlayerData.LOCAL_SGA_PRIZES:      # editor / desktop: pretend the claim worked
				var swap := mini(int(data.get("coins", 0)), PlayerData.sga_unclaimed)
				if swap <= 0:
					_later(0.4, "claim_result", {"ok": false, "error": "NOTHING TO CLAIM"})
				else:
					PlayerData.coins += swap
					_later(1.0, "claim_result", {"ok": true, "amount": swap, "coins": swap})
					_later(1.0, "wallet_state", _sim_state())
				return
			var amount := PlayerData.sga_pending
			if amount <= 0:
				_later(0.4, "claim_result", {"ok": false, "error": "NOTHING TO CLAIM"})
				return
			PlayerData.sga_pending = 0
			PlayerData.sga_claimed += amount
			PlayerData.coins += amount
			PlayerData.activity.push_front({"text": "CLAIMED TO WALLET", "amount": amount, "when": "NOW"})
			_later(1.0, "claim_result", {"ok": true, "amount": amount})
			_later(1.0, "wallet_state", _sim_state())
		"shop_purchase":
			var price := PlayerData.price_of(str(data.get("item_id", "")))   # catalog price, not the client's
			if PlayerData.coins < price:
				_later(0.4, "shop_result", {"item_id": data.get("item_id", ""), "ok": false, "error": "NOT ENOUGH SGA"})
				return
			PlayerData.coins -= price
			PlayerData.save()
			_later(0.7, "shop_result", {"item_id": data.get("item_id", ""), "ok": true})
		"leaderboard_request":
			_later(0.15, "leaderboard", PlayerData.sample_board(str(data.get("board", "global"))))

## Release build without a browser: nothing to sign with, so say so.
static func _no_wallet(type: String, data: Dictionary) -> void:
	match type:
		"wallet_list":
			_later(0.1, "wallet_list", {"wallets": [], "mobile": false, "error": NO_WALLET_HERE})
		"wallet_connect", "wallet_disconnect", "wallet_refresh":
			_later(0.1, "wallet_state", {"connected": false, "sga": 0})
		"claim_rewards":
			_later(0.2, "claim_result", {"ok": false, "error": NO_WALLET_HERE})
		"shop_purchase":
			_later(0.2, "shop_result", {"item_id": data.get("item_id", ""), "ok": false, "error": NO_WALLET_HERE})
		"leaderboard_request":
			_later(0.15, "leaderboard", {"board": str(data.get("board", "global")), "rows": [], "me": {}})
