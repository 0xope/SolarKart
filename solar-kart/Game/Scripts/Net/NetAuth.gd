class_name NetAuth
extends RefCounted

## Race server: checks a player's wallet sign-in so ranked results go to the right wallet.
## The token is the website's session (web/lib/tokens.js):
##   "v1." + base64url(JSON {t: "session", sub: <wallet>, iat, exp}) + "." + base64url(HMAC-SHA256)
## signed with SESSION_SECRET. Set the same SESSION_SECRET on the race server (Render).
## Returns the wallet address, or "" (guest / bad / expired token / secret not set).

static var _secret := ""
static var _secret_read := false

static func secret() -> String:
	if not _secret_read:
		_secret_read = true
		_secret = OS.get_environment("SESSION_SECRET")
	return _secret

static func wallet_from_token(token: String, now_s := -1) -> String:
	return String(check(token, now_s)["wallet"])

## {wallet, why}: why = "ok", "no_token" (guest / test build), "server_off" (SESSION_SECRET not set
## here), "bad" (signed with another secret: the website and this server do not match) or "expired".
static func check(token: String, now_s := -1) -> Dictionary:
	if token == "":
		return {"wallet": "", "why": "no_token"}
	if secret().length() < 32:
		return {"wallet": "", "why": "server_off"}
	var why := _why(token, now_s)
	return {"wallet": _wallet if why == "ok" else "", "why": why}

static var _wallet := ""

static func _why(token: String, now_s: int) -> String:
	var key := secret()
	_wallet = ""
	if token.length() > 2048:
		return "bad"
	var parts := token.split(".")
	if parts.size() != 3 or parts[0] != "v1":
		return "bad"
	var body := parts[0] + "." + parts[1]
	var want := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key.to_utf8_buffer(), body.to_utf8_buffer())
	var got := _b64url(parts[2])
	if got.size() != want.size():
		return "bad"
	var diff := 0
	for i in want.size():
		diff |= want[i] ^ got[i]
	if diff != 0:
		return "bad"
	var p: Variant = JSON.parse_string(_b64url(parts[1]).get_string_from_utf8())
	if not (p is Dictionary) or String(p.get("t", "")) != "session":
		return "bad"
	if now_s < 0:
		now_s = int(Time.get_unix_time_from_system())
	if float(p.get("exp", 0)) < now_s:
		return "expired"
	var w := String(p.get("sub", ""))
	if w.length() < 32 or w.length() > 44:
		return "bad"
	_wallet = w
	return "ok"

static func _b64url(s: String) -> PackedByteArray:
	var t := s.replace("-", "+").replace("_", "/")
	while t.length() % 4 != 0:
		t += "="
	return Marshalls.base64_to_raw(t)
