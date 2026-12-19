class_name PlayerData
extends RefCounted

## Everything the menu screens show about the player: currencies, wallet,
## owned/equipped cosmetics, leaderboard.
## Static (like GameSession) so no autoload is needed.
##
## In the Web build the real values come from the host page through WebBridge
## ("wallet_state", "shop_result", "leaderboard" ...). Outside the browser the
## same screens run on the sample values below so everything is testable.

const SAVE_PATH := "user://player.cfg"

## Cosmetic catalog. Every item is COSMETIC ONLY: no item changes speed,
## grip or nitro (online races also force the same handling for everyone).
## Keep ids + prices in sync with the host page catalog (Game/Data/shop_catalog.json
## is the copy the web team imports; the server must take the price from its own
## catalog, never from the client).
## art = texture name in res://Game/UI/Pixel/
const CATALOG := [
	# karts: real 3D models (cat "karts"). Starter karts are in KARTS below.
	{"id": "kart_street", "cat": "karts", "name": "STREET BLAZE", "rarity": "rare", "price": 900, "art": "kart_street",
		"desc": "Open-wheel street kart with side pods and a loud exhaust.",
		"credit": "\"Go Kart\" by Samuel Thomas (Sketchfab), CC BY 4.0"},
	{"id": "kart_toon", "cat": "karts", "name": "TOON TURBO", "rarity": "epic", "price": 1600, "art": "kart_toon",
		"desc": "Chunky cartoon kart with twin exhausts. Pure fun.",
		"credit": "\"Cartoonish Go-Kart\" by CaptCaviness (Sketchfab), CC BY 4.0"},
	{"id": "kart_apex", "cat": "karts", "name": "APEX GT", "rarity": "legendary", "price": 2400, "art": "kart_apex",
		"desc": "Race-spec tube frame on pro slicks.",
		"credit": "\"Kart\" by b3s (Sketchfab), CC BY 4.0"},
	# skins: liveries + paints, work on every kart
	{"id": "kart_racer_pro", "cat": "skins", "name": "RACER PRO", "rarity": "epic", "price": 1500, "art": "kart_racer_pro", "desc": "Racing red with clean white stripes."},
	{"id": "kart_neon_drift", "cat": "skins", "name": "NEON DRIFT", "rarity": "rare", "price": 1000, "art": "kart_neon_drift", "desc": "Gloss black with glowing cyan trim."},
	{"id": "kart_turbo_beast", "cat": "skins", "name": "TURBO BEAST", "rarity": "common", "price": 500, "art": "kart_turbo_beast", "desc": "Hazard yellow and black for the bold."},
	{"id": "kart_galaxy", "cat": "skins", "name": "GALAXY", "rarity": "legendary", "price": 2500, "art": "kart_galaxy", "desc": "Deep purple with glowing pink flames."},
	{"id": "kart_sunset", "cat": "skins", "name": "SUNSET", "rarity": "rare", "price": 1000, "art": "kart_sunset", "desc": "Golden-hour orange."},
	{"id": "kart_ocean", "cat": "skins", "name": "OCEAN BREEZE", "rarity": "common", "price": 500, "art": "kart_ocean", "desc": "Cool teal and white, island style."},
	{"id": "skin_flame", "cat": "skins", "name": "FLAME JOB", "rarity": "rare", "price": 400, "art": "kart_skin_flame", "desc": "Hot-rod red with glowing yellow trim."},
	{"id": "skin_chrome", "cat": "skins", "name": "CHROME", "rarity": "epic", "price": 800, "art": "kart_skin_chrome", "desc": "Mirror finish. Blinding in the sun."},
	{"id": "skin_jungle", "cat": "skins", "name": "JUNGLE", "rarity": "common", "price": 200, "art": "kart_skin_jungle", "desc": "Matte green and khaki."},
	{"id": "skin_gold", "cat": "skins", "name": "GOLD RUSH", "rarity": "legendary", "price": 1500, "art": "kart_skin_gold", "desc": "Solid gold paint for true champions."},
	{"id": "skin_midnight", "cat": "skins", "name": "MIDNIGHT", "rarity": "rare", "price": 400, "art": "kart_skin_midnight", "desc": "Deep navy with glowing violet trim."},
	{"id": "skin_candy", "cat": "skins", "name": "CANDY POP", "rarity": "common", "price": 200, "art": "kart_skin_candy", "desc": "Sweet pink gloss."},
	{"id": "skin_cyber", "cat": "skins", "name": "CYBER", "rarity": "epic", "price": 800, "art": "kart_skin_cyber", "desc": "Matte black with glowing cyan trim."},
	{"id": "skin_solar", "cat": "skins", "name": "SOLAR PEARL", "rarity": "legendary", "price": 1500, "art": "kart_skin_solar", "desc": "Pearl white with glowing gold trim. The Solar Kart signature."},
	{"id": "skin_magma", "cat": "skins", "name": "MAGMA", "rarity": "epic", "price": 800, "art": "kart_skin_magma", "desc": "Charcoal body with molten orange glow."},
	{"id": "skin_glacier", "cat": "skins", "name": "GLACIER", "rarity": "rare", "price": 400, "art": "kart_skin_glacier", "desc": "Icy blue metallic with white trim."},
	# trails
	{"id": "trail_rainbow", "cat": "trails", "name": "RAINBOW ROAD", "rarity": "legendary", "price": 1200, "art": "trail_rainbow", "desc": "Leave every colour behind you."},
	{"id": "trail_gold", "cat": "trails", "name": "GOLD DUST", "rarity": "legendary", "price": 1200, "art": "trail_gold", "desc": "A shower of golden sparks."},
	{"id": "trail_fire", "cat": "trails", "name": "BLAZE", "rarity": "epic", "price": 700, "art": "trail_fire", "desc": "A ribbon of fire off your back wheels."},
	{"id": "trail_neon", "cat": "trails", "name": "NEON WAVE", "rarity": "epic", "price": 700, "art": "trail_neon", "desc": "Synthwave pink and cyan."},
	{"id": "trail_plasma", "cat": "trails", "name": "PLASMA", "rarity": "epic", "price": 700, "art": "trail_plasma", "desc": "Violet and magenta energy."},
	{"id": "trail_ice", "cat": "trails", "name": "FROSTBITE", "rarity": "rare", "price": 450, "art": "trail_ice", "desc": "Icy streaks that sparkle."},
	{"id": "trail_solar", "cat": "trails", "name": "SOLAR FLARE", "rarity": "rare", "price": 450, "art": "trail_solar", "desc": "Pure sunshine on the asphalt."},
	{"id": "trail_cyber", "cat": "trails", "name": "CYBER STREAK", "rarity": "rare", "price": 450, "art": "trail_cyber", "desc": "Clean cyan light."},
	{"id": "trail_toxic", "cat": "trails", "name": "TOXIC", "rarity": "common", "price": 250, "art": "trail_toxic", "desc": "Glowing green goo."},
	# glows: neon underglow
	{"id": "glow_rainbow", "cat": "glows", "name": "RAINBOW GLOW", "rarity": "legendary", "price": 1200, "art": "glow_rainbow", "desc": "Underglow that cycles through every colour."},
	{"id": "glow_gold", "cat": "glows", "name": "GOLD GLOW", "rarity": "epic", "price": 700, "art": "glow_gold", "desc": "Warm gold light under your kart."},
	{"id": "glow_cyan", "cat": "glows", "name": "CYAN GLOW", "rarity": "rare", "price": 350, "art": "glow_cyan", "desc": "Cyan neon under your kart."},
	{"id": "glow_magenta", "cat": "glows", "name": "MAGENTA GLOW", "rarity": "rare", "price": 350, "art": "glow_magenta", "desc": "Hot pink neon under your kart."},
	{"id": "glow_violet", "cat": "glows", "name": "VIOLET GLOW", "rarity": "rare", "price": 350, "art": "glow_violet", "desc": "Purple neon under your kart."},
	{"id": "glow_lime", "cat": "glows", "name": "LIME GLOW", "rarity": "common", "price": 250, "art": "glow_lime", "desc": "Electric green under your kart."},
	# horns (sound recipes live in KartStyler.HORNS)
	{"id": "horn_classic", "cat": "horns", "name": "CLASSIC", "rarity": "common", "price": 0, "art": "horn_classic", "desc": "The trusty beep-beep."},
	{"id": "horn_duck", "cat": "horns", "name": "RUBBER DUCK", "rarity": "common", "price": 100, "art": "horn_duck", "desc": "Quack your way past rivals."},
	{"id": "horn_bell", "cat": "horns", "name": "BIKE BELL", "rarity": "common", "price": 100, "art": "horn_bell", "desc": "Ring ring! Polite but firm."},
	{"id": "horn_clown", "cat": "horns", "name": "CLOWN HONK", "rarity": "common", "price": 100, "art": "horn_clown", "desc": "Honk honk."},
	{"id": "horn_air", "cat": "horns", "name": "AIR HORN", "rarity": "rare", "price": 150, "art": "horn_air", "desc": "Loud enough to clear the grid."},
	{"id": "horn_trumpet", "cat": "horns", "name": "FANFARE", "rarity": "rare", "price": 150, "art": "horn_trumpet", "desc": "Announce your arrival."},
	{"id": "horn_train", "cat": "horns", "name": "TRAIN", "rarity": "rare", "price": 200, "art": "horn_train", "desc": "Three-tone train whistle."},
	{"id": "horn_laser", "cat": "horns", "name": "LASER", "rarity": "epic", "price": 300, "art": "horn_laser", "desc": "Pew pew. Sci-fi approved."},
	{"id": "horn_robot", "cat": "horns", "name": "ROBOT", "rarity": "epic", "price": 300, "art": "horn_robot", "desc": "Beep-boop from the future."},
	{"id": "horn_royal", "cat": "horns", "name": "ROYAL", "rarity": "legendary", "price": 600, "art": "horn_royal", "desc": "A horn fit for the leaderboard king."},
	# bundles (cheaper than buying the items one by one)
	{"id": "bundle_starter", "cat": "bundles", "name": "STARTER PACK", "rarity": "common", "price": 700, "art": "kart_turbo_beast", "desc": "Turbo Beast skin + Toxic trail + Rubber Duck horn.", "items": ["kart_turbo_beast", "trail_toxic", "horn_duck"]},
	{"id": "bundle_cyber", "cat": "bundles", "name": "CYBER KIT", "rarity": "epic", "price": 1250, "art": "kart_skin_cyber", "desc": "Cyber skin + Cyber Streak trail + Cyan Glow.", "items": ["skin_cyber", "trail_cyber", "glow_cyan"]},
	{"id": "bundle_toon", "cat": "bundles", "name": "TOON TOWN", "rarity": "epic", "price": 1650, "art": "kart_toon", "desc": "Toon Turbo kart + Magenta Glow + Clown Honk.", "items": ["kart_toon", "glow_magenta", "horn_clown"]},
	{"id": "bundle_neon", "cat": "bundles", "name": "NEON NIGHTS", "rarity": "epic", "price": 1800, "art": "kart_neon_drift", "desc": "Neon Drift skin + Neon Wave trail + Laser horn.", "items": ["kart_neon_drift", "trail_neon", "horn_laser"]},
	{"id": "bundle_legend", "cat": "bundles", "name": "SOLAR LEGEND", "rarity": "legendary", "price": 3800, "art": "kart_galaxy", "desc": "Galaxy skin + Rainbow Road + Royal horn.", "items": ["kart_galaxy", "trail_rainbow", "horn_royal"]},
	{"id": "bundle_apex", "cat": "bundles", "name": "APEX CHAMPION", "rarity": "legendary", "price": 4400, "art": "kart_apex", "desc": "Apex GT kart + Solar Pearl skin + Gold Dust trail + Gold Glow.", "items": ["kart_apex", "skin_solar", "trail_gold", "glow_gold"]},
]

## Free starter karts everyone owns. stats = speed, acceleration, handling,
## nitro (0-5, display only). Sand Hopper's handling differs in Free Race only.
## Bought karts (catalog "karts") all drive like Red Fury.
const KARTS := {
	"red_fury": {"name": "RED FURY", "rarity": "epic", "art": "kart_red_fury",
		"desc": "A classic all-rounder for every kind of track.", "stats": [3, 3, 3, 3]},
	"sand_hopper": {"name": "SAND HOPPER", "rarity": "rare", "art": "kart_sand_hopper",
		"desc": "Light and grippy. Corners like it's on rails.", "stats": [2, 4, 4, 2]},
}
const STAT_NAMES := ["SPEED", "ACCELERATION", "HANDLING", "NITRO"]
const STAT_ICONS := ["ico_gauge", "ico_bolt", "ico_wheel", "ico_nitro"]

## Kart upgrades (per kart, 5 levels each). They change how the kart drives in
## every race (PlayerKart._apply_upgrades). Array order = saved order:
## 0 speed, 1 acceleration, 2 nitro, 3 handling.
const UPGRADE_NAMES := ["SPEED", "ACCELERATION", "NITRO", "HANDLING"]
const UPGRADE_KEYS := ["speed", "accel", "nitro", "handling"]
const UPGRADE_ICONS := ["ico_gauge", "ico_bolt", "ico_nitro", "ico_wheel"]
const UPGRADE_EFFECT := ["TOP SPEED", "ACCELERATION", "NITRO TIME", "GRIP + STEERING"]
const UPGRADE_STEP := [0.02, 0.04, 0.06, 0.03]       # bonus per level (0.02 = +2%)
const UPGRADE_MAX := 5
const UPGRADE_COINS := [300, 600, 1000, 1500, 2200]  # coin price of level 1..5
const UPGRADE_SGA := [150, 300, 500, 750, 1100]      # SGA price of level 1..5 (host page must match)

## Coins: earned by racing, spent on anything (items and upgrades).
## An item's coin price is its SGA price x COIN_RATE unless it sets "coin_price".
const COIN_RATE := 2
## Every item and upgrade that is not free costs exactly this many coins.
## Set to 0 to go back to the normal prices (SGA price x COIN_RATE, UPGRADE_COINS).
const FLAT_COIN_PRICE := 1
const FINISH_COINS := [50, 30, 20]   # bonus for 1st / 2nd / 3rd
const FINISH_COINS_OTHER := 10

## Garage / shop categories and the loadout slot each one fills.
const SLOTS := {"karts": "kart", "skins": "skin", "trails": "trail", "glows": "glow", "horns": "horn"}
const SAVE_VERSION := 2

static var _loaded := false

const DEFAULT_NAME := "RACER"
const NAME_MIN := 3
const NAME_MAX := 12   # = NetProto.MAX_NAME: the race server cuts longer names

static var player_name := DEFAULT_NAME
static var onboarded := false     # first-visit name + wallet flow done (OnboardingScreen)
static var coins := 0             # SGA held in the connected wallet (from the host page)

static var owned := {"horn_classic": true}
static var equipped := {"kart": "red_fury", "skin": "", "trail": "", "glow": "", "horn": "horn_classic"}
static var upgrades := {}         # kart id -> [speed, accel, nitro, handling] levels
static var race_coins := 0        # coins earned by racing (local wallet, spent in shop + garage)
static var last_coins := 0        # coins from the most recent race (finish screen)

# Wallet / earnings (filled by WebBridge "wallet_state")
static var wallet_connected := false
static var wallet_address := ""
static var wallet_name := ""       # e.g. "Phantom" (from the host page)
static var wallet_network := ""    # "devnet" / "mainnet"
static var sol_balance := 0.0
static var sol_usd := 0.0
static var rank_problem := ""      # why the last online match was not ranked ("" = it was, or none played)
static var session_token := ""     # wallet sign-in (from the web page): sent to the race server so we are ranked
static var last_rank_pts := -1     # leaderboard points from the last online match (-1 = not ranked)
static var sga_earned := 0
static var sga_claimed := 0
static var sga_pending := 0

## SGA is the only currency. Online matches earn it (placing bonus + pickups); it waits
## until the player presses CLAIM, then it lands in their wallet on-chain.
## The SERVER decides it: the race server reports each match to the website, which
## credits the winnings (web/lib/earnings.js). sga_pending = what the website says can be
## claimed. (true = old test mode: winnings kept on this device, which anyone could edit.)
const LOCAL_SGA_PRIZES := false
static var sga_unclaimed := 0

## What the CLAIM button can send right now.
static func claimable() -> int:
	return sga_unclaimed if LOCAL_SGA_PRIZES else sga_pending
static var activity: Array = []   # what the wallet screen lists: [{"text", "amount", "when", "ts"}]

## Wallet history kept on this device (saved): match winnings, claims, purchases.
## The page's server history (claims + purchases, follows the wallet to any device) is
## merged in by apply_wallet_state when it arrives.
const LOG_MAX := 40
const TRACK_NAMES := {"tropical": "TROPICAL RING", "canyon": "SUNSET CANYON", "frost": "FROST PEAK",
	"downtown": "DOWNTOWN DASH", "volcano": "VOLCANO RUSH"}
static var local_log: Array = []   # [{"kind": match|claim|buy|spend, "text", "amount", "ts", "wallet"}]
static var server_log: Array = []  # same shape, from the page (kinds claim / buy only)
static var server_claimed := -1    # SGA claimed, from the server (-1 = not known)
static var data_is_live := false  # true once real data arrived from the web page
static var server_owned := false  # true once the website's owned list arrived (it replaces the save)

# Career (local, saved in user://player.cfg)
static var stats := {"races": 0, "wins": 0, "podiums": 0, "coins": 0, "xp": 0, "streak": 0, "best_streak": 0, "best": {},
	"ranked_points": 0, "free_races": 0}
static var last_xp := 0           # XP from the most recent race (shown on the finish screen)
static var seen := {}             # cosmetics the player has looked at in the garage
static var seen_achievements := {}

const ACHIEVEMENTS := [
	{"id": "first_race", "name": "FIRST LAP", "desc": "Finish your first race", "icon": "ico_flag"},
	{"id": "first_win", "name": "WINNER", "desc": "Win a race", "icon": "ico_trophy"},
	{"id": "hat_trick", "name": "HAT-TRICK", "desc": "Win 3 races in a row", "icon": "ico_crown_gold"},
	{"id": "podium_pro", "name": "PODIUM PRO", "desc": "Finish top 3 ten times", "icon": "ico_medal"},
	{"id": "road_warrior", "name": "ROAD WARRIOR", "desc": "Finish 25 races", "icon": "ico_wheel"},
	{"id": "coin_hoarder", "name": "COIN HOARDER", "desc": "Grab 100 coins in races", "icon": "ico_coin"},
	{"id": "collector", "name": "COLLECTOR", "desc": "Own 5 cosmetics", "icon": "ico_bag"},
	{"id": "rising_star", "name": "RISING STAR", "desc": "Reach level 5", "icon": "ico_star"},
	{"id": "on_chain", "name": "ON-CHAIN", "desc": "Connect a Solana wallet", "icon": "ico_sol"},
]

## Editor / debug desktop builds only: a test balance and simulated purchases.
## Release builds outside the browser never fake money.
static func sandbox() -> bool:
	return OS.is_debug_build() and not OS.has_feature("web")

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if sandbox():
		coins = 1250        # test SGA in the editor only
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		_sanitize_loadout()
		return
	race_coins = 0      # old currency, no longer used
	sga_unclaimed = int(cfg.get_value("wallet", "sga_unclaimed", 0)) if LOCAL_SGA_PRIZES else 0
	# (saves from before the history existed: start "earned" at what is waiting to be claimed)
	sga_earned = int(cfg.get_value("wallet", "sga_earned", sga_unclaimed))
	sga_claimed = int(cfg.get_value("wallet", "sga_claimed", 0))
	local_log = cfg.get_value("wallet", "log", [])
	_rebuild_activity()
	player_name = str(cfg.get_value("profile", "name", player_name))
	if player_name == "PLAYER123":      # old placeholder default
		player_name = DEFAULT_NAME
	onboarded = bool(cfg.get_value("profile", "onboarded", false))
	owned = cfg.get_value("items", "owned", owned)
	equipped = cfg.get_value("items", "equipped", equipped)
	upgrades = cfg.get_value("garage", "upgrades", upgrades)
	var saved_stats: Dictionary = cfg.get_value("career", "stats", {})
	for k in saved_stats:
		stats[k] = saved_stats[k]
	seen = cfg.get_value("career", "seen", seen)
	seen_achievements = cfg.get_value("career", "seen_achievements", seen_achievements)
	if sandbox() and not data_is_live:
		coins = int(cfg.get_value("preview", "coins", coins))
	_migrate(int(cfg.get_value("meta", "version", 1)))
	_sanitize_loadout()

## v1 -> v2: the six "body kit" karts became skins (liveries) that work on
## every kart; new "glow" slot.
static func _migrate(from_version: int) -> void:
	if from_version >= SAVE_VERSION:
		return
	var kart := str(equipped.get("kart", "red_fury"))
	var it := item(kart)
	if not it.is_empty() and it["cat"] == "skins":
		equipped["kart"] = "red_fury"
		if str(equipped.get("skin", "")) == "":
			equipped["skin"] = kart
	save()

## Never wear something you don't own (or that no longer exists).
static func _sanitize_loadout() -> void:
	var defaults := {"kart": "red_fury", "skin": "", "trail": "", "glow": "", "horn": "horn_classic"}
	for slot: String in defaults:
		var id := str(equipped.get(slot, defaults[slot]))
		var ok: bool = id == "" or (slot == "kart" and KARTS.has(id))
		if not ok:
			var it := item(id)
			ok = not it.is_empty() and str(SLOTS.get(it["cat"], "")) == slot and is_owned(id)
		equipped[slot] = id if ok else defaults[slot]

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("profile", "onboarded", onboarded)
	cfg.set_value("items", "owned", owned)
	cfg.set_value("items", "equipped", equipped)
	cfg.set_value("garage", "upgrades", upgrades)
	cfg.set_value("wallet", "sga_unclaimed", sga_unclaimed)
	cfg.set_value("wallet", "sga_earned", sga_earned)
	cfg.set_value("wallet", "sga_claimed", sga_claimed)
	cfg.set_value("wallet", "log", local_log)
	cfg.set_value("career", "stats", stats)
	cfg.set_value("career", "seen", seen)
	cfg.set_value("career", "seen_achievements", seen_achievements)
	cfg.set_value("meta", "version", SAVE_VERSION)
	if sandbox() and not data_is_live:
		cfg.set_value("preview", "coins", coins)
	cfg.save(SAVE_PATH)

# ------------------------------------------------------------------ profile
## First web visit (and when run from the editor, for testing): ask for a name,
## offer the wallet. Desktop / Android exports skip it.
static func needs_onboarding() -> bool:
	ensure_loaded()
	return not onboarded and (WebBridge.is_web() or OS.has_feature("editor"))

## "" when the name is OK, else a short reason to show the player.
static func name_error(n: String) -> String:
	if n.length() < NAME_MIN:
		return "At least %d characters." % NAME_MIN
	if n.length() > NAME_MAX:
		return "%d characters max." % NAME_MAX
	var re := RegEx.create_from_string("^[A-Za-z0-9_]+$")
	if re.search(n) == null:
		return "Only letters, numbers and _ please."
	return ""

static func has_custom_name() -> bool:
	return player_name != DEFAULT_NAME and name_error(player_name) == ""

static func set_player_name(n: String) -> void:
	player_name = n
	save()
	# Lets the host page store it with the account (and check it is unique, later).
	WebBridge.request("profile_update", {"name": n})

# ------------------------------------------------------------------ catalog
static func item(id: String) -> Dictionary:
	for it in CATALOG:
		if it["id"] == id:
			return it
	return {}

static func items_in(cat: String) -> Array:
	var out: Array = []
	for it in CATALOG:
		if it["cat"] == cat:
			out.append(it)
	return out

static func is_owned(id: String) -> bool:
	if id == "" or KARTS.has(id):
		return true
	var it := item(id)
	if it.has("items"):
		for sub in it["items"]:
			if not owned.has(sub):
				return false
		return true
	return owned.has(id) or (it.get("price", 1) == 0)

static func grant(id: String) -> void:
	if is_upgrade_id(id):
		apply_upgrade_id(id)
		return
	var it := item(id)
	if it.has("items"):
		for sub in it["items"]:
			owned[sub] = true
	owned[id] = true
	save()

## Every kart in the game: starters first, then the shop karts (owned or not).
static func all_karts() -> Array:
	var out: Array = KARTS.keys()
	for it in items_in("karts"):
		out.append(it["id"])
	return out

## Karts the player can drive right now.
static func garage_karts() -> Array:
	var out: Array = []
	for id in all_karts():
		if is_owned(id):
			out.append(id)
	return out

## name / rarity / art / desc / stats (+ price, credit for shop karts).
static func kart_info(id: String) -> Dictionary:
	if KARTS.has(id):
		var k: Dictionary = KARTS[id].duplicate()
		k["id"] = id
		k["price"] = 0
		return k
	var it := item(id)
	if it.is_empty() or it["cat"] != "karts":
		return kart_info("red_fury")
	var out := it.duplicate()
	out["stats"] = KARTS["red_fury"]["stats"]
	return out

## Picture for a loadout: skin sprites are drawn on the Red Fury body, so they
## only stand in for Red Fury; every other kart shows its own sprite.
static func loadout_art(lo: Dictionary) -> String:
	var kart := str(lo.get("kart", "red_fury"))
	var skin := item(str(lo.get("skin", "")))
	if kart == "red_fury" and not skin.is_empty():
		return str(skin["art"])
	return str(kart_info(kart)["art"])

## How much of the catalog the player owns (bundles not counted).
static func collection() -> Vector2i:
	var have := 0
	var total := KARTS.size()
	have += KARTS.size()
	for it in CATALOG:
		if it["cat"] == "bundles":
			continue
		total += 1
		if is_owned(it["id"]):
			have += 1
	return Vector2i(have, total)

# ------------------------------------------------------------------ prices + coins
## Every paid item / upgrade costs this many SGA while testing (0 = catalog prices).
## Must match SHOP_PRICE on the server (web/api/shop.js), which charges its own price.
const FLAT_SGA_PRICE := 1

## SGA price (wallet) of an item or an upgrade level.
static func price_of(id: String) -> int:
	var p := _catalog_sga_price(id)
	return FLAT_SGA_PRICE if FLAT_SGA_PRICE > 0 and p > 0 else p

static func _catalog_sga_price(id: String) -> int:
	if is_upgrade_id(id):
		var u := parse_upgrade(id)
		return int(UPGRADE_SGA[int(u["level"]) - 1]) if not u.is_empty() else 0
	return int(item(id).get("price", 0))

## Old name: coins are gone, everything is priced in SGA now.
static func coin_price(id: String) -> int:
	return price_of(id)

static func _normal_coin_price(id: String) -> int:
	if is_upgrade_id(id):
		var u := parse_upgrade(id)
		return int(UPGRADE_COINS[int(u["level"]) - 1]) if not u.is_empty() else 0
	var it := item(id)
	if it.is_empty():
		return 0
	return int(it.get("coin_price", int(it.get("price", 0)) * COIN_RATE))

## SGA you can spend right now: in the wallet + unclaimed match winnings.
static func spendable_sga() -> int:
	return coins + sga_unclaimed

## Pay with unclaimed SGA (no wallet, no transaction). Returns "" on success, else the reason.
## Unclaimed SGA is used first; when there isn't enough, the shop asks the wallet to pay.
static func buy_with_unclaimed(id: String) -> String:
	ensure_loaded()
	if is_upgrade_id(id):
		var u := parse_upgrade(id)
		if u.is_empty():
			return "UNKNOWN UPGRADE"
		if not is_owned(str(u["kart"])):
			return "BUY THE KART FIRST"
		if int(upgrade_levels(str(u["kart"]))[int(u["stat"])]) != int(u["level"]) - 1:
			return "ALREADY UPGRADED"
	elif item(id).is_empty():
		return "UNKNOWN ITEM"
	elif is_owned(id):
		return "ALREADY OWNED"
	var cost := price_of(id)
	if sga_unclaimed < cost:
		return "NOT ENOUGH UNCLAIMED SGA"
	sga_unclaimed -= cost
	grant(id)
	log_activity("spend", "BOUGHT " + item_title(id), -cost)
	save()
	return ""

## SGA for an online match: pickups grabbed + a placing bonus. Waits for CLAIM.
## Free races earn nothing (call with online = false).
static func award_match_sga(place: int, grabbed: int, online: bool) -> int:
	ensure_loaded()
	last_coins = 0
	if not online:
		return 0
	var bonus := int(FINISH_COINS[place - 1]) if place >= 1 and place <= FINISH_COINS.size() else FINISH_COINS_OTHER
	var gain := maxi(0, grabbed) + bonus
	if LOCAL_SGA_PRIZES:
		sga_unclaimed += gain
	else:
		sga_pending += gain      # shown at once; the website's own number replaces it on the next refresh
	sga_earned += gain
	last_coins = gain
	var where := str(TRACK_NAMES.get(NetProto.track_key(GameSession.track_scene), ""))
	log_activity("match", "%s PLACE%s" % [ordinal(place), (" - " + where) if where != "" else ""], gain)
	save()
	return gain

# ------------------------------------------------------------------ upgrades
static func upgrade_levels(kart_id: String) -> Array:
	if not upgrades.has(kart_id) or (upgrades[kart_id] as Array).size() != 4:
		upgrades[kart_id] = [0, 0, 0, 0]
	return upgrades[kart_id]

## Total bonus of one upgrade (0.06 = +6%).
static func upgrade_bonus(kart_id: String, stat: int) -> float:
	return float(upgrade_levels(kart_id)[stat]) * float(UPGRADE_STEP[stat])

## "upg_<kart>_<stat>_<level>", e.g. upg_red_fury_speed_3 (also the id the host page sells).
static func upgrade_id(kart_id: String, stat: int, level: int) -> String:
	return "upg_%s_%s_%d" % [kart_id, UPGRADE_KEYS[stat], level]

static func is_upgrade_id(id: String) -> bool:
	return id.begins_with("upg_")

## {kart, stat, level} or {} if the id is not valid.
static func parse_upgrade(id: String) -> Dictionary:
	var parts := id.trim_prefix("upg_").split("_")
	if parts.size() < 3:
		return {}
	var level := int(parts[parts.size() - 1])
	var stat := UPGRADE_KEYS.find(parts[parts.size() - 2])
	var kart := "_".join(parts.slice(0, parts.size() - 2))
	if stat < 0 or level < 1 or level > UPGRADE_MAX or kart_info(kart)["id"] != kart:
		return {}
	return {"kart": kart, "stat": stat, "level": level}

static func apply_upgrade_id(id: String) -> void:
	var u := parse_upgrade(id)
	if u.is_empty():
		return
	var lv := upgrade_levels(str(u["kart"]))
	lv[int(u["stat"])] = maxi(int(lv[int(u["stat"])]), int(u["level"]))
	save()

## Single number for the garage: base stats + upgrades.
static func kart_power(kart_id: String) -> int:
	var base: Array = kart_info(kart_id)["stats"]   # speed, accel, handling, nitro
	var lv := upgrade_levels(kart_id)              # speed, accel, nitro, handling
	return (int(base[0]) + int(base[1]) + int(base[2]) + int(base[3])) * 55 \
		+ (int(lv[0]) + int(lv[1]) + int(lv[2]) + int(lv[3])) * 24

## Bundle: [owned items, total items].
static func bundle_progress(id: String) -> Vector2i:
	var it := item(id)
	var subs: Array = it.get("items", [])
	var n := 0
	for sub in subs:
		if owned.has(sub):
			n += 1
	return Vector2i(n, subs.size())

# ------------------------------------------------------------------ career
## Called by RaceManager when the player crosses the line. Returns XP earned.
## ranked = Competitive. Free Races give XP / levels / stats but NO leaderboard points.
static func record_race(place: int, total: int, time: float, coins_grabbed: int, track: String, ranked := false) -> int:
	ensure_loaded()
	var gain := 100 + maxi(0, total - place) * 40 + (150 if place == 1 else 0) + coins_grabbed * 5
	stats["races"] = int(stats["races"]) + 1
	if ranked:
		stats["ranked_points"] = int(stats.get("ranked_points", 0)) + gain
	else:
		stats["free_races"] = int(stats.get("free_races", 0)) + 1
	stats["coins"] = int(stats["coins"]) + coins_grabbed
	stats["xp"] = int(stats["xp"]) + gain
	if place == 1:
		stats["wins"] = int(stats["wins"]) + 1
		stats["streak"] = int(stats["streak"]) + 1
		stats["best_streak"] = maxi(int(stats["best_streak"]), int(stats["streak"]))
	else:
		stats["streak"] = 0
	if place <= 3:
		stats["podiums"] = int(stats["podiums"]) + 1
	var best: Dictionary = stats["best"]
	if time > 0.0 and (not best.has(track) or time < float(best[track])):
		best[track] = time
	stats["best"] = best
	last_xp = gain
	save()
	return gain

static func xp() -> int:
	return int(stats["xp"])

## Level n needs 250 * n * (n - 1) total XP (0, 500, 1500, 3000, ...).
static func level() -> int:
	var l := 1
	while xp() >= 250 * (l + 1) * l:
		l += 1
	return l

## [xp into this level, xp needed for this level]
static func level_progress() -> Vector2i:
	var l := level()
	var start := 250 * l * (l - 1)
	var next := 250 * (l + 1) * l
	return Vector2i(xp() - start, next - start)

## Leaderboard points: Competitive races only (Free Race never counts).
static func career_points() -> int:
	return ranked_points()

static func ranked_points() -> int:
	return int(stats.get("ranked_points", 0))

static func achievement_unlocked(id: String) -> bool:
	match id:
		"first_race": return int(stats["races"]) >= 1
		"first_win": return int(stats["wins"]) >= 1
		"hat_trick": return int(stats["best_streak"]) >= 3
		"podium_pro": return int(stats["podiums"]) >= 10
		"road_warrior": return int(stats["races"]) >= 25
		"coin_hoarder": return int(stats["coins"]) >= 100
		"collector": return owned_cosmetics() >= 5
		"rising_star": return level() >= 5
		"on_chain": return wallet_connected
	return false

static func achievements_unlocked() -> int:
	var n := 0
	for a in ACHIEVEMENTS:
		if achievement_unlocked(a["id"]):
			n += 1
	return n

static func unseen_achievements() -> int:
	var n := 0
	for a in ACHIEVEMENTS:
		if achievement_unlocked(a["id"]) and not seen_achievements.has(a["id"]):
			n += 1
	return n

static func mark_achievements_seen() -> void:
	for a in ACHIEVEMENTS:
		if achievement_unlocked(a["id"]):
			seen_achievements[a["id"]] = true
	save()

static func owned_cosmetics() -> int:
	var n := 0
	for it in CATALOG:
		if it["cat"] != "bundles" and int(it["price"]) > 0 and owned.has(it["id"]):
			n += 1
	return n

## Owned cosmetics the player hasn't looked at in the garage yet ("NEW" badges).
static func unseen_items(cat := "") -> int:
	var n := 0
	for it in CATALOG:
		if it["cat"] == "bundles" or int(it["price"]) == 0:
			continue
		if (cat == "" or it["cat"] == cat) and is_owned(it["id"]) and not seen.has(it["id"]):
			n += 1
	return n

static func mark_seen(cat: String) -> void:
	for it in items_in(cat):
		if is_owned(it["id"]):
			seen[it["id"]] = true
	save()

# ------------------------------------------------------------------ leaderboard
## Rank badge from leaderboard points (a match gives 5-100). Weekly boards use lower bars.
static func rank_for_points(points: int, weekly := false) -> String:
	var bars := [2500, 1200, 600, 200] if weekly else [10000, 5000, 2500, 800]
	if points >= bars[0]: return "legend"
	if points >= bars[1]: return "champion"
	if points >= bars[2]: return "elite"
	if points >= bars[3]: return "veteran"
	return "racer"

const _SAMPLE_NAMES := ["SolarRacer", "KartMaster", "SpeedySage", "RacingPro", "KartKing", "TrackLegend",
	"TurboMax", "NitroFan", "DriftQueen", "PalmRider", "CoconutKid", "LavaLap", "WaveRunner", "ApexAce",
	"SunChaser", "BoostBaron", "TikiTurbo", "ReefRacer", "GearGhost", "SandStorm", "RocketRay", "IslandIvy",
	"CurbCrusher"]

## Made-up boards for editor / debug testing only (see sandbox()).
static func sample_board(board: String) -> Dictionary:
	var rows: Array = []
	var pts := [98750, 87420, 82110, 76900, 73250, 70120, 67880, 65730, 63010, 61420, 59870, 57300,
		55920, 54110, 52640, 50980, 49210, 47900, 46550, 45120, 44300, 43570, 43020]
	match board:
		"weekly":
			var order := [3, 0, 8, 1, 12, 5, 2, 14, 6, 9, 4, 17, 10, 7, 20, 11]
			var wpts := [9880, 9420, 8975, 8610, 8120, 7790, 7480, 7010, 6650, 6320, 5980, 5410, 5120, 4870, 4460, 4120]
			for i in order.size():
				rows.append({"name": _SAMPLE_NAMES[order[i]], "points": wpts[i]})
			return _with_me(board, rows, 3940 + ranked_points() / 4)
		"friends":
			for i in [1, 4, 9, 15]:
				rows.append({"name": _SAMPLE_NAMES[i], "points": pts[i]})
			return _with_me(board, rows, career_points(), true)
	for i in _SAMPLE_NAMES.size():
		rows.append({"name": _SAMPLE_NAMES[i], "points": pts[i]})
	return _with_me("global", rows, career_points())

## Slots the player into a sorted sample board by points.
static func _with_me(board: String, rows: Array, points: int, always_list := false) -> Dictionary:
	var pos := 1
	for r in rows:
		if int(r["points"]) > points:
			pos += 1
	if always_list or pos <= rows.size():
		rows.insert(pos - 1, {"name": player_name, "points": points, "me": true})
	return {"board": board, "rows": rows, "me": {"position": pos, "name": player_name, "points": points}}

## Seconds until the weekly board resets (Mondays 00:00 UTC, matches the payout cron).
static func seconds_to_reset() -> int:
	var now := int(Time.get_unix_time_from_system())
	var d := Time.get_datetime_dict_from_unix_time(now)
	var weekday: int = d["weekday"]  # 0 = Sunday
	var days_ahead := (8 - weekday) % 7
	var midnight := now - (int(d["hour"]) * 3600 + int(d["minute"]) * 60 + int(d["second"]))
	var target := midnight + days_ahead * 86400
	if target <= now:
		target += 7 * 86400
	return target - now

# ------------------------------------------------------------------ wallet
static func apply_wallet_state(s: Dictionary) -> void:
	data_is_live = true
	wallet_connected = bool(s.get("connected", false))
	wallet_address = str(s.get("address", ""))
	wallet_name = str(s.get("wallet_name", ""))
	wallet_network = str(s.get("network", ""))
	sol_balance = float(s.get("sol", 0.0))
	sol_usd = float(s.get("sol_usd", 0.0))
	coins = int(s.get("sga", coins))
	session_token = str(s.get("session", ""))
	# Earnings / history: only what the page actually sends. (It used to send zeros and an
	# empty list, which wiped this device's own record - the "nothing shows" bug.)
	if s.has("pending"):
		sga_pending = int(s["pending"])
	var h: Variant = s.get("history", null)
	if h is Dictionary:
		server_claimed = int((h as Dictionary).get("claimed", -1))
		server_log = []
		for e in (h as Dictionary).get("activity", []):
			if e is Dictionary:
				var k := str(e.get("kind", ""))
				var txt := str(e.get("text", ""))
				if k == "buy":                  # the server stores the item id
					txt = "BOUGHT " + item_title(txt)
				server_log.append({"kind": k, "text": txt,
					"amount": int(e.get("amount", 0)), "ts": int(e.get("ts", 0)), "sig": str(e.get("sig", ""))})
	elif not wallet_connected:
		server_log = []
		server_claimed = -1
	_rebuild_activity()
	if s.has("owned") and s["owned"] is Array:
		apply_server_owned(s["owned"])

## The website's list of what this wallet paid for (shop items, bundles, upgrade ids) is the
## truth: it REPLACES this device's record, so editing the save file gains nothing.
## Free items (price 0) and the starter karts stay owned as always.
static func apply_server_owned(ids: Array) -> void:
	var o := {"horn_classic": true}
	var up := {}
	for raw in ids:
		var id := str(raw)
		if is_upgrade_id(id):
			var u := parse_upgrade(id)
			if u.is_empty():
				continue
			var k := str(u["kart"])
			if not up.has(k):
				up[k] = [0, 0, 0, 0]
			up[k][int(u["stat"])] = maxi(int(up[k][int(u["stat"])]), int(u["level"]))
			continue
		var it := item(id)
		if it.is_empty():
			continue
		o[id] = true
		for sub in it.get("items", []):
			o[str(sub)] = true
	var changed := o != owned or up != upgrades
	owned = o
	upgrades = up
	server_owned = true
	_sanitize_loadout()
	if changed:
		save()

## Adds a line to this device's wallet history (newest first) and keeps the totals.
static func log_activity(kind: String, text: String, amount: int) -> void:
	local_log.push_front({"kind": kind, "text": text, "amount": amount,
		"ts": int(Time.get_unix_time_from_system()), "wallet": wallet_address})
	if local_log.size() > LOG_MAX:
		local_log.resize(LOG_MAX)
	_rebuild_activity()

## A claim went through: count it and log it.
static func record_claim(amount: int) -> void:
	sga_claimed += amount
	log_activity("claim", "CLAIMED TO WALLET", amount)
	save()

## A shop item / upgrade paid from the wallet went through.
static func record_wallet_purchase(id: String, price: int) -> void:
	log_activity("buy", "BOUGHT " + item_title(id), -price)
	save()

## Total claimed: the server's number when it has one (it follows the wallet), else ours.
static func claimed_total() -> int:
	return maxi(sga_claimed, server_claimed)

## What the wallet screen lists. Claims and purchases come from the server once it has
## sent its history (so they aren't listed twice); match winnings and purchases paid with
## unclaimed SGA only live on this device.
static func _rebuild_activity() -> void:
	var rows: Array = []
	var have_server := server_claimed >= 0
	for e in local_log:
		var k := str(e.get("kind", ""))
		if have_server and (k == "claim" or k == "buy"):
			continue
		rows.append(e)
	if have_server:
		rows.append_array(server_log)
	rows.sort_custom(func(a, b): return int(a.get("ts", 0)) > int(b.get("ts", 0)))
	activity = []
	for e in rows.slice(0, 20):
		activity.append({"text": str(e.get("text", "")), "amount": int(e.get("amount", 0)),
			"when": time_ago(int(e.get("ts", 0))), "ts": int(e.get("ts", 0))})

static func time_ago(ts: int) -> String:
	if ts <= 0:
		return ""
	var s := int(Time.get_unix_time_from_system()) - ts
	if s < 60:
		return "NOW"
	if s < 3600:
		return "%dM AGO" % (s / 60)
	if s < 86400:
		return "%dH AGO" % (s / 3600)
	if s < 86400 * 7:
		return "%dD AGO" % (s / 86400)
	var d := Time.get_datetime_dict_from_unix_time(ts)
	return "%02d/%02d" % [int(d["day"]), int(d["month"])]

static func ordinal(n: int) -> String:
	var suf := "TH"
	if n % 100 < 11 or n % 100 > 13:
		suf = ["TH", "ST", "ND", "RD", "TH", "TH", "TH", "TH", "TH", "TH"][n % 10]
	return "%d%s" % [n, suf]

static func item_title(id: String) -> String:
	if is_upgrade_id(id):
		var u := parse_upgrade(id)
		if not u.is_empty():
			return "%s UPGRADE LV%d" % [["SPEED", "ACCEL", "NITRO", "HANDLING"][clampi(int(u["stat"]), 0, 3)], int(u["level"])]
	var it := item(id)
	return str(it.get("name", id)).to_upper() if not it.is_empty() else id.to_upper()

static func short_address() -> String:
	if wallet_address.length() <= 10:
		return wallet_address
	return wallet_address.substr(0, 4) + "..." + wallet_address.substr(wallet_address.length() - 4)
