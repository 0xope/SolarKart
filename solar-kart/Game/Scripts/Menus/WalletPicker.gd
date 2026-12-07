class_name WalletPicker
extends VBoxContainer

## The 5-wallet list used by onboarding and the competitive wallet gate.
## Same rows and flow as the Wallet screen's picker: the page (web/bridge.js)
## says per wallet DETECTED / OPEN APP / NOT INSTALLED, picking one sends
## wallet_connect {wallet}. The owner listens for wallet_state itself.

## Ids must match WALLETS in web/bridge.js.
const WALLETS := [
	["phantom", "PHANTOM"], ["solflare", "SOLFLARE"], ["backpack", "BACKPACK"],
	["okx", "OKX WALLET"], ["trust", "TRUST WALLET"],
]

var _rows := {}          # id -> {"row", "status", "icon"}
var _actions := {}       # id -> "connect" | "open_app" | "install"
var _install := {}       # id -> download page
var _note: Label
var _waiting := false

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_note = UIKit.body("Pick your Solana wallet. Signing in is free: no transaction.", 22)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_note)
	for w in WALLETS:
		add_child(_wallet_row(w[0], w[1]))
	WebBridge.on("wallet_list", _on_list)
	WebBridge.on("wallet_progress", _on_progress)
	WebBridge.on("wallet_error", _on_error)
	WebBridge.on("wallet_state", _on_state)
	WebBridge.request("wallet_list")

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

func _title(id: String) -> String:
	for w in WALLETS:
		if w[0] == id:
			return w[1]
	return "WALLET"

func _pick(id: String) -> void:
	if _waiting:
		return
	var action := String(_actions.get(id, "connect"))
	if action == "install":
		_set_note("%s IS NOT INSTALLED. INSTALL IT, THEN COME BACK." % _title(id), UIKit.GOLD)
		var url := String(_install.get(id, ""))
		if url != "":
			OS.shell_open(url)
		return
	_waiting = true
	_set_note(("OPENING %s APP..." if action == "open_app" else "CONNECTING TO %s...") % _title(id), UIKit.CYAN)
	for k in _rows:
		(_rows[k]["row"] as Control).modulate = Color.WHITE if k == id else Color(1, 1, 1, 0.35)
	WebBridge.request("wallet_connect", {"wallet": id})
	# The wallet popup may be closed without an answer: unlock the list again.
	get_tree().create_timer(30.0).timeout.connect(_unlock)

func _unlock() -> void:
	if not is_inside_tree():
		return
	_waiting = false
	for k in _rows:
		(_rows[k]["row"] as Control).modulate = Color.WHITE

func _set_note(text: String, color: Color) -> void:
	if is_instance_valid(_note):
		_note.text = text
		_note.add_theme_color_override("font_color", color)

func _on_list(d: Dictionary) -> void:
	if not is_inside_tree():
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
	if is_inside_tree():
		_set_note(str(d.get("text", "")), UIKit.CYAN)

func _on_error(d: Dictionary) -> void:
	if not is_inside_tree():
		return
	_unlock()
	_set_note(str(d.get("error", "COULD NOT CONNECT")), UIKit.RED)

func _on_state(_d: Dictionary) -> void:
	if is_inside_tree() and not PlayerData.wallet_connected:
		_unlock()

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
