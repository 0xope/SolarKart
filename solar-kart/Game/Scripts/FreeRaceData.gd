class_name FreeRaceData
extends RefCounted

## Free Race's OWN records - completely separate from the main game.
## Free Race never touches coins, XP, career stats, achievements or the
## leaderboard (PlayerData). It only keeps what is listed here:
##   best laps + medals, best race times, saved ghosts, Coin Rush scores and
##   completed challenges.  Saved to user://free_race.cfg.

const SAVE_PATH := "user://free_race.cfg"
## Save format version. Bump it when the saved data changes and add a step to
## _migrate(); old saves are then upgraded instead of thrown away.
const VERSION := 1
const MAX_GHOSTS := 16          # oldest ghosts are dropped past this (keeps the file small)

## Free Race modes (picked on Track Select).
const MODES := ["race", "time_trial", "elimination", "coin_rush"]
## "rules" are shown on the loading screen (max 3 short lines).
const MODE_INFO := {
	"race": {"name": "RACE", "tip": "CLASSIC RACE AGAINST THE AI", "icon": "ico_flag",
		"rules": ["Race the AI. The rivals learn how well you drive,", "so every win makes the next race tougher.", "No coins or XP - just for fun."]},
	"time_trial": {"name": "TIME TRIAL", "tip": "JUST YOU AND YOUR GHOST - CHASE THE MEDALS", "icon": "ico_flag",
		"rules": ["No rivals - it's you against the clock.", "Your best run replays as a see-through ghost,", "and the gap to it shows live. Chase the medals!"]},
	"elimination": {"name": "ELIMINATION", "tip": "LAST PLACE IS KNOCKED OUT EVERY LAP", "icon": "ico_bolt",
		"rules": ["The kart in last place is OUT at the end of every lap.", "Don't be last - if you are knocked out, your race ends.", "The final lap is a duel to the line."]},
	"coin_rush": {"name": "COIN RUSH", "tip": "2 MINUTES - GRAB AS MANY PICKUPS AS YOU CAN", "icon": "ico_star",
		"rules": ["2 minutes on the clock - grab as many coins as you can.", "Coins grow back fast, so keep driving the loop.", "Medals at 22 / 35 / 50 / 70 coins."]},
}

## Par lap per track (seconds): a clean flying lap at full speed, worked out from
## the track's centre line (corner radius -> speed, braking + acceleration).
const PAR := {
	"res://Game/Scenes/TropicalTrack.tscn": 44.0,
	"res://Game/Scenes/CanyonTrack.tscn": 56.2,
	"res://Game/Scenes/FrostTrack.tscn": 76.1,
	"res://Game/Scenes/DowntownTrack.tscn": 70.0,
	"res://Game/Scenes/VolcanoTrack.tscn": 82.4,
}
## [name, multiplier of par, colour] - best medal first.
const MEDALS := [
	["DEV", 1.0, Color(0.35, 1.0, 0.85)],
	["GOLD", 1.08, Color(1.0, 0.8, 0.15)],
	["SILVER", 1.2, Color(0.82, 0.87, 0.96)],
	["BRONZE", 1.35, Color(0.9, 0.55, 0.3)],
]
const COIN_RUSH_TIME := 120.0
## Coin Rush medal targets (coins): DEV, GOLD, SILVER, BRONZE.
const RUSH_MEDALS := [70, 50, 35, 22]

const CHALLENGES := [
	{"id": "win", "name": "WINNER", "desc": "Finish 1st in RACE mode"},
	{"id": "clean", "name": "CLEAN RACE", "desc": "Finish a race without crashing"},
	{"id": "coins", "name": "COIN HOARDER", "desc": "Grab 25 coins in one RACE"},
	{"id": "gold", "name": "GOLDEN LAP", "desc": "Set a GOLD medal lap or better"},
	{"id": "no_nitro", "name": "PURE SKILL", "desc": "Win a race without using nitro"},
	{"id": "elim", "name": "LAST ONE STANDING", "desc": "Win an ELIMINATION race"},
	{"id": "rush", "name": "COIN MAGNET", "desc": "Grab 50 coins in COIN RUSH"},
]

static var mode := "race"
static var best_lap := {}        # track -> seconds
static var best_race := {}       # "track|laps" -> seconds
static var ghosts := {}          # "track|laps" -> {"samples", "splits", "time"}
static var rush_best := {}       # track -> coins
static var done := {}            # track -> Array of challenge ids
## Summary of the race that just finished, for the results screen.
static var last_result := {}
static var _loaded := false
## How the save loaded: "new", "ok", "legacy" (old unversioned file), "restored" (backup used) or "reset".
static var load_status := "new"

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var res := SafeSave.read(SAVE_PATH, "free")
	load_status = str(res["status"])
	var ver := int(res["version"])
	if ver > VERSION:
		SafeSave.keep_copy(SAVE_PATH, ".newer")     # made by a newer game: keep it safe before we overwrite
	var d := _migrate(res["data"] as Dictionary, ver)
	mode = str(d.get("mode", "race"))
	if not (mode in MODES):
		mode = "race"
	best_lap = _clean_times(d.get("best_lap", {}))
	best_race = _clean_times(d.get("best_race", {}))
	rush_best = _clean_counts(d.get("rush_best", {}))
	done = _clean_done(d.get("done", {}))
	ghosts = _clean_ghosts(d.get("ghosts", {}))
	if load_status == "legacy":
		save()                                       # write it back with a version number

static func save() -> void:
	while ghosts.size() > MAX_GHOSTS:
		ghosts.erase(ghosts.keys()[0])
	SafeSave.write(SAVE_PATH, "free", {
		"mode": mode, "best_lap": best_lap, "best_race": best_race,
		"ghosts": ghosts, "rush_best": rush_best, "done": done,
	}, VERSION)

## Wipes every Free Race record (Settings -> RESET FREE RACE DATA).
static func reset_all() -> void:
	mode = "race"
	best_lap = {}
	best_race = {}
	ghosts = {}
	rush_best = {}
	done = {}
	last_result = {}
	_loaded = true
	SafeSave.wipe(SAVE_PATH)
	save()

## Upgrade data saved by an older version. Add a step per version bump:
##   if from_version < 2: data["new_key"] = ...
static func _migrate(data: Dictionary, _from_version: int) -> Dictionary:
	return data

# Loaded data is never trusted: wrong types, junk values and impossible numbers are dropped.
static func _clean_times(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			var t: Variant = v[k]
			if k is String and (t is float or t is int) and float(t) > 1.0 and float(t) < 36000.0:
				out[k] = float(t)
	return out

static func _clean_counts(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			var n: Variant = v[k]
			if k is String and (n is int or n is float) and int(n) > 0 and int(n) < 100000:
				out[k] = int(n)
	return out

static func _clean_done(v: Variant) -> Dictionary:
	var out := {}
	var known: Array = []
	for c in CHALLENGES:
		known.append(c["id"])
	if v is Dictionary:
		for k in v:
			if k is String and v[k] is Array:
				var ids: Array = []
				for id in v[k]:
					if id is String and id in known and not (id in ids):
						ids.append(id)
				out[k] = ids
	return out

static func _clean_ghosts(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			var g: Variant = v[k]
			if not (k is String) or not (g is Dictionary):
				continue
			var s: Variant = g.get("samples", null)
			var t: Variant = g.get("time", 0.0)
			if s is PackedFloat32Array and s.size() >= 10 and s.size() % 5 == 0 and (t is float or t is int) and float(t) > 1.0:
				out[k] = {"samples": s, "splits": g["splits"] if g.get("splits") is Array else [], "time": float(t)}
	return out

static func set_mode(m: String) -> void:
	ensure_loaded()
	mode = m if m in MODES else "race"
	save()

static func mode_name(m: String = "") -> String:
	return str(MODE_INFO.get(m if m != "" else mode, MODE_INFO["race"])["name"])

# ------------------------------------------------------------------ medals
static func par(track: String) -> float:
	return float(PAR.get(track, 0.0))

## Target lap time for medal i (0 = DEV ... 3 = BRONZE).
static func medal_time(track: String, i: int) -> float:
	var p := par(track)
	return 0.0 if p <= 0.0 else snappedf(p * float(MEDALS[i][1]), 0.1)

## Best medal index for a lap time (-1 = none).
static func medal_for_lap(track: String, lap: float) -> int:
	if lap <= 0.0 or par(track) <= 0.0:
		return -1
	for i in MEDALS.size():
		if lap <= medal_time(track, i):
			return i
	return -1

static func medal_for_coins(coins: int) -> int:
	for i in RUSH_MEDALS.size():
		if coins >= int(RUSH_MEDALS[i]):
			return i
	return -1

static func best_medal(track: String) -> int:
	ensure_loaded()
	return medal_for_lap(track, float(best_lap.get(track, 0.0)))

# ------------------------------------------------------------------ challenges
static func is_done(track: String, id: String) -> bool:
	ensure_loaded()
	return id in (done.get(track, []) as Array)

static func done_count(track: String) -> int:
	ensure_loaded()
	var n := 0
	for c in CHALLENGES:                       # old saves may hold retired ids (e.g. "drift")
		if c["id"] in (done.get(track, []) as Array):
			n += 1
	return n

## Marks challenges complete; returns the names of the ones that are NEW.
static func complete(track: String, ids: Array) -> Array:
	ensure_loaded()
	var list: Array = done.get(track, [])
	var fresh: Array = []
	for c in CHALLENGES:
		if c["id"] in ids and not (c["id"] in list):
			list.append(c["id"])
			fresh.append(c["name"])
	done[track] = list
	return fresh

# ------------------------------------------------------------------ ghosts
static func ghost_key(track: String, laps: int) -> String:
	return "%s|%d" % [track, laps]

## {"samples": PackedFloat32Array [t, x, y, z, yaw]..., "splits": [...], "time": s} or {}.
static func ghost(track: String, laps: int) -> Dictionary:
	ensure_loaded()
	var g: Variant = ghosts.get(ghost_key(track, laps), {})
	return g if g is Dictionary else {}

static func fmt(t: float) -> String:
	if t <= 0.0 or t == INF:
		return "--:--.--"
	return "%d:%02d.%02d" % [int(t / 60.0), int(fmod(t, 60.0)), int(fmod(t, 1.0) * 100.0)]
