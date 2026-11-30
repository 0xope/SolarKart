class_name PlayerData
extends RefCounted

## Everything the menu screens show about the player: currencies, wallet,
## owned/equipped cosmetics, garage upgrades, leaderboard.
## Static (like GameSession) so no autoload is needed.
##
## In the Web build the real values come from the host page through WebBridge
## ("wallet_state", "shop_result", "leaderboard" ...). Outside the browser the
## same screens run on the sample values below so everything is testable.

const SAVE_PATH := "user://player.cfg"

## Cosmetic catalog. Keep ids in sync with web/lib/shopCatalog.ts.
## art = texture name in res://Game/UI/Pixel/
const CATALOG := [
	# karts (body styles)
	{"id": "kart_racer_pro", "cat": "karts", "name": "RACER PRO", "rarity": "epic", "price": 1500, "art": "kart_racer_pro", "desc": "Race-bred body kit with a twin-blade spoiler."},
	{"id": "kart_neon_drift", "cat": "karts", "name": "NEON DRIFT", "rarity": "rare", "price": 1000, "art": "kart_neon_drift", "desc": "Glows in the dark. Looks fast standing still."},
	{"id": "kart_turbo_beast", "cat": "karts", "name": "TURBO BEAST", "rarity": "common", "price": 500, "art": "kart_turbo_beast", "desc": "Hazard-yellow bruiser for the bold."},
	{"id": "kart_galaxy", "cat": "karts", "name": "GALAXY KART", "rarity": "legendary", "price": 2500, "art": "kart_galaxy", "desc": "Forged from stardust and purple flames."},
	{"id": "kart_sunset", "cat": "karts", "name": "SUNSET RACER", "rarity": "rare", "price": 1000, "art": "kart_sunset", "desc": "Painted in golden-hour orange."},
	{"id": "kart_ocean", "cat": "karts", "name": "OCEAN BREEZE", "rarity": "common", "price": 500, "art": "kart_ocean", "desc": "Cool teal and white, island style."},
	# skins (paint)
	{"id": "skin_flame", "cat": "skins", "name": "FLAME JOB", "rarity": "rare", "price": 400, "art": "kart_skin_flame", "desc": "Hot rod flames on any kart."},
	{"id": "skin_chrome", "cat": "skins", "name": "CHROME", "rarity": "epic", "price": 800, "art": "kart_skin_chrome", "desc": "Mirror finish. Blinding in the sun."},
	{"id": "skin_jungle", "cat": "skins", "name": "JUNGLE CAMO", "rarity": "common", "price": 200, "art": "kart_skin_jungle", "desc": "Blend into the palm trees."},
	{"id": "skin_gold", "cat": "skins", "name": "GOLD RUSH", "rarity": "legendary", "price": 1500, "art": "kart_skin_gold", "desc": "Solid gold paint for true champions."},
	{"id": "skin_midnight", "cat": "skins", "name": "MIDNIGHT", "rarity": "rare", "price": 400, "art": "kart_skin_midnight", "desc": "Deep navy with violet pinstripes."},
	{"id": "skin_candy", "cat": "skins", "name": "CANDY POP", "rarity": "common", "price": 200, "art": "kart_skin_candy", "desc": "Sweet pink gloss."},
	# trails
	{"id": "trail_rainbow", "cat": "trails", "name": "RAINBOW ROAD", "rarity": "legendary", "price": 1200, "art": "trail_rainbow", "desc": "Leave every colour behind you."},
	{"id": "trail_fire", "cat": "trails", "name": "BLAZE", "rarity": "epic", "price": 700, "art": "trail_fire", "desc": "A ribbon of fire off your back wheels."},
	{"id": "trail_ice", "cat": "trails", "name": "FROSTBITE", "rarity": "rare", "price": 450, "art": "trail_ice", "desc": "Icy streaks that sparkle."},
	{"id": "trail_solar", "cat": "trails", "name": "SOLAR FLARE", "rarity": "rare", "price": 450, "art": "trail_solar", "desc": "Pure sunshine on the asphalt."},
	{"id": "trail_neon", "cat": "trails", "name": "NEON WAVE", "rarity": "epic", "price": 700, "art": "trail_neon", "desc": "Synthwave pink and cyan."},
	{"id": "trail_toxic", "cat": "trails", "name": "TOXIC", "rarity": "common", "price": 250, "art": "trail_toxic", "desc": "Glowing green goo."},
	# horns
	{"id": "horn_classic", "cat": "horns", "name": "CLASSIC", "rarity": "common", "price": 0, "art": "horn_classic", "desc": "The trusty beep-beep.", "pitch": 520.0},
	{"id": "horn_air", "cat": "horns", "name": "AIR HORN", "rarity": "rare", "price": 150, "art": "horn_air", "desc": "Loud enough to clear the grid.", "pitch": 330.0},
	{"id": "horn_duck", "cat": "horns", "name": "RUBBER DUCK", "rarity": "common", "price": 100, "art": "horn_duck", "desc": "Quack your way past rivals.", "pitch": 880.0},
	{"id": "horn_trumpet", "cat": "horns", "name": "FANFARE", "rarity": "rare", "price": 150, "art": "horn_trumpet", "desc": "Announce your arrival.", "pitch": 660.0},
	{"id": "horn_laser", "cat": "horns", "name": "LASER", "rarity": "epic", "price": 300, "art": "horn_laser", "desc": "Pew pew. Sci-fi approved.", "pitch": 1200.0},
	{"id": "horn_royal", "cat": "horns", "name": "ROYAL", "rarity": "legendary", "price": 600, "art": "horn_royal", "desc": "A horn fit for the leaderboard king.", "pitch": 440.0},
	# bundles
	{"id": "bundle_starter", "cat": "bundles", "name": "STARTER PACK", "rarity": "common", "price": 700, "art": "kart_turbo_beast", "desc": "Turbo Beast + Toxic trail + Rubber Duck horn.", "items": ["kart_turbo_beast", "trail_toxic", "horn_duck"]},
	{"id": "bundle_neon", "cat": "bundles", "name": "NEON NIGHTS", "rarity": "epic", "price": 1800, "art": "kart_neon_drift", "desc": "Neon Drift + Neon Wave trail + Laser horn.", "items": ["kart_neon_drift", "trail_neon", "horn_laser"]},
	{"id": "bundle_legend", "cat": "bundles", "name": "SOLAR LEGEND", "rarity": "legendary", "price": 3800, "art": "kart_galaxy", "desc": "Galaxy Kart + Rainbow Road + Royal horn.", "items": ["kart_galaxy", "trail_rainbow", "horn_royal"]},
]

## Driveable karts that have a real 3D model in the menu backdrop.
## stats = speed, acceleration, handling, nitro (0-5, display only).
const KARTS := {
	"red_fury": {"name": "RED FURY", "rarity": "epic", "art": "kart_red_fury", "model": "HeroKart",
		"desc": "A classic all-rounder for every kind of track.", "stats": [3, 3, 3, 3]},
	"sand_hopper": {"name": "SAND HOPPER", "rarity": "rare", "art": "kart_sand_hopper", "model": "RivalKart",
		"desc": "Light and grippy. Corners like it's on rails.", "stats": [2, 4, 4, 2]},
}

const UPGRADE_NAMES := ["SPEED", "ACCELERATION", "NITRO", "HANDLING"]
const UPGRADE_ICONS := ["ico_gauge", "ico_bolt", "ico_nitro", "ico_wheel"]
const UPGRADE_MAX := 5

static var _loaded := false

static var player_name := "PLAYER123"
static var coins := 1250          # SGA held in the connected wallet (spendable)
static var gems := 50

static var owned := {"horn_classic": true}
static var equipped := {"kart": "red_fury", "skin": "", "trail": "", "horn": "horn_classic"}
static var upgrades := {}         # kart id -> [speed, accel, nitro, handling]

# Wallet / earnings (filled by WebBridge "wallet_state")
static var wallet_connected := false
static var wallet_address := ""
static var sol_balance := 0.0
static var sol_usd := 0.0
static var sga_earned := 0
static var sga_claimed := 0
static var sga_pending := 0
static var activity: Array = []   # [{"text", "amount", "when"}]
static var data_is_live := false  # true once real data arrived from the web page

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

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("profile", "name", player_name))
	owned = cfg.get_value("items", "owned", owned)
	equipped = cfg.get_value("items", "equipped", equipped)
	upgrades = cfg.get_value("garage", "upgrades", upgrades)
	var saved_stats: Dictionary = cfg.get_value("career", "stats", {})
	for k in saved_stats:
		stats[k] = saved_stats[k]
	seen = cfg.get_value("career", "seen", seen)
	seen_achievements = cfg.get_value("career", "seen_achievements", seen_achievements)
	if not data_is_live:
		coins = int(cfg.get_value("preview", "coins", coins))

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("items", "owned", owned)
	cfg.set_value("items", "equipped", equipped)
	cfg.set_value("garage", "upgrades", upgrades)
	cfg.set_value("career", "stats", stats)
	cfg.set_value("career", "seen", seen)
	cfg.set_value("career", "seen_achievements", seen_achievements)
	if not data_is_live:
		cfg.set_value("preview", "coins", coins)
	cfg.save(SAVE_PATH)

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
	if KARTS.has(id):
		return true
	var it := item(id)
	if it.has("items"):
		for sub in it["items"]:
			if not owned.has(sub):
				return false
		return true
	return owned.has(id) or (it.get("price", 1) == 0)

static func grant(id: String) -> void:
	var it := item(id)
	if it.has("items"):
		for sub in it["items"]:
			owned[sub] = true
	owned[id] = true
	save()

## Karts the player can pick in the garage: real models first, then owned body kits.
static func garage_karts() -> Array:
	var out: Array = KARTS.keys()
	for it in items_in("karts"):
		if is_owned(it["id"]):
			out.append(it["id"])
	return out

static func kart_info(id: String) -> Dictionary:
	if KARTS.has(id):
		return KARTS[id]
	var it := item(id)
	if it.is_empty():
		return KARTS["red_fury"]
	return {"name": it["name"], "rarity": it["rarity"], "art": it["art"], "model": "HeroKart",
		"desc": it["desc"], "stats": [3, 3, 3, 3], "body_kit": true}

# ------------------------------------------------------------------ garage
static func upgrade_levels(kart_id: String) -> Array:
	if not upgrades.has(kart_id):
		upgrades[kart_id] = [0, 0, 0, 0]
	return upgrades[kart_id]

static func upgrade_cost(lv: int) -> int:
	return 150 * (lv + 1)

static func kart_power(kart_id: String) -> int:
	var base: Array = kart_info(kart_id)["stats"]
	var lv := upgrade_levels(kart_id)
	var p := 0
	for i in 4:
		p += int(base[i]) * 55 + int(lv[i]) * 24
	return p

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
	return 42680 + ranked_points()   # sample baseline until the web leaderboard is live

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
		if (cat == "" or it["cat"] == cat) and owned.has(it["id"]) and not seen.has(it["id"]):
			n += 1
	return n

static func mark_seen(cat: String) -> void:
	for it in items_in(cat):
		if owned.has(it["id"]):
			seen[it["id"]] = true
	save()

# ------------------------------------------------------------------ leaderboard
static func rank_for_points(points: int, weekly := false) -> String:
	var p := points * (10 if weekly else 1)
	if p >= 90000: return "legend"
	if p >= 78000: return "champion"
	if p >= 72000: return "elite"
	if p >= 60000: return "veteran"
	return "racer"

const _SAMPLE_NAMES := ["SolarRacer", "KartMaster", "SpeedySage", "RacingPro", "KartKing", "TrackLegend",
	"TurboMax", "NitroFan", "DriftQueen", "PalmRider", "CoconutKid", "LavaLap", "WaveRunner", "ApexAce",
	"SunChaser", "BoostBaron", "TikiTurbo", "ReefRacer", "GearGhost", "SandStorm", "RocketRay", "IslandIvy",
	"CurbCrusher"]

## Sample boards used until the web page sends a real "leaderboard" message.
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
	sol_balance = float(s.get("sol", 0.0))
	sol_usd = float(s.get("sol_usd", 0.0))
	coins = int(s.get("sga", coins))
	sga_earned = int(s.get("earned", 0))
	sga_claimed = int(s.get("claimed", 0))
	sga_pending = int(s.get("pending", 0))
	activity = s.get("activity", [])
	if s.has("owned"):
		for id in s["owned"]:
			owned[str(id)] = true

static func short_address() -> String:
	if wallet_address.length() <= 10:
		return wallet_address
	return wallet_address.substr(0, 4) + "..." + wallet_address.substr(wallet_address.length() - 4)
