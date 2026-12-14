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
	var key := secret()
	if key.length() < 32 or token.length() > 2048:
		return ""
	var parts := token.split(".")
	if parts.size() != 3 or parts[0] != "v1":
		return ""
	var body := parts[0] + "." + parts[1]
	var want := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key.to_utf8_buffer(), body.to_utf8_buffer())
	var got := _b64url(parts[2])
	if got.size() != want.size():
		return ""
	var diff := 0
	for i in want.size():
		diff |= want[i] ^ got[i]
	if diff != 0:
		return ""
	var p: Variant = JSON.parse_string(_b64url(parts[1]).get_string_from_utf8())
	if not (p is Dictionary) or String(p.get("t", "")) != "session":
		return ""
	if now_s < 0:
		now_s = int(Time.get_unix_time_from_system())
	if float(p.get("exp", 0)) < now_s:
		return ""
	var w := String(p.get("sub", ""))
	return w if w.length() >= 32 and w.length() <= 44 else ""

static func _b64url(s: String) -> PackedByteArray:
	var t := s.replace("-", "+").replace("_", "/")
	while t.length() % 4 != 0:
		t += "="
	return Marshalls.base64_to_raw(t)
