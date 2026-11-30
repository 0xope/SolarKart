class_name BotDirector
extends RefCounted

## Adaptive AI for Free Race: the bots learn how good the player is.
##
## The player has a hidden skill rating (0-100), one overall and one per track.
## After every Free Race it moves up or down depending on the finishing place
## AND the margin (winning by 10 s counts more than winning by a nose).
## The rating then sets how the bots drive next time:
##   top speed / cornering / acceleration, mistakes, launch reactions,
##   nitro use, overtaking aggression and how much rubber-banding helps.
## Each bot in the field is spread around the rating (a rival above it,
## a backmarker below) so races stay close but never identical.
##
## Competitive races never use or change it (fixed, fair AI).
## Static + saved to user://ai_director.cfg, so no autoload is needed.

const SAVE_PATH := "user://ai_director.cfg"
const VERSION := 1                  # bump + add a step to _migrate() when the saved data changes
const START_RATING := 30.0

## [min rating, name, colour]
const TIERS := [
	[0.0, "ROOKIE", Color(0.55, 0.9, 0.55)],
	[20.0, "AMATEUR", Color(0.45, 0.85, 1.0)],
	[40.0, "PRO", Color(1.0, 0.8, 0.15)],
	[60.0, "ELITE", Color(1.0, 0.55, 0.2)],
	[80.0, "LEGEND", Color(0.85, 0.45, 1.0)],
]
## Manual difficulty picked on Track Select ("auto" = adaptive).
const MODES := ["auto", "easy", "normal", "hard", "insane"]
const FIXED := {"easy": 12.0, "normal": 45.0, "hard": 72.0, "insane": 95.0}
const COMPETITIVE_RATING := 55.0

static var rating := START_RATING
static var track_rating := {}       # scene path -> rating on that track
static var mode := "auto"
static var races := 0
static var free_streak := 0
## Result of the last rated race, for the results screen:
## {"before", "after", "tier_before", "tier_after", "delta"}
static var last_change := {}
static var _loaded := false

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var res := SafeSave.read(SAVE_PATH, "ai")
	var ver := int(res["version"])
	if ver > VERSION:
		SafeSave.keep_copy(SAVE_PATH, ".newer")
	var d: Dictionary = res["data"]
	# (add "if ver < 2: ..." steps here when the format changes)
	rating = clampf(_num(d.get("rating", START_RATING), START_RATING), 0.0, 100.0)
	track_rating = {}
	var tr: Variant = d.get("tracks", {})
	if tr is Dictionary:
		for k in tr:
			if k is String and (tr[k] is float or tr[k] is int):
				track_rating[k] = clampf(float(tr[k]), 0.0, 100.0)
	mode = str(d.get("mode", "auto"))
	if not (mode in MODES):
		mode = "auto"
	races = maxi(0, int(_num(d.get("races", 0), 0.0)))
	free_streak = maxi(0, int(_num(d.get("streak", 0), 0.0)))
	if str(res["status"]) == "legacy":
		save()                                       # add the version number to old saves

static func _num(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and not is_nan(float(v)) else fallback

static func save() -> void:
	SafeSave.write(SAVE_PATH, "ai", {
		"rating": rating, "tracks": track_rating, "mode": mode, "races": races, "streak": free_streak,
	}, VERSION)

## Back to a fresh start (Settings -> RESET FREE RACE DATA).
static func reset_all() -> void:
	rating = START_RATING
	track_rating = {}
	mode = "auto"
	races = 0
	free_streak = 0
	last_change = {}
	_loaded = true
	SafeSave.wipe(SAVE_PATH)
	save()

static func set_mode(m: String) -> void:
	ensure_loaded()
	mode = m if m in MODES else "auto"
	save()

## Rating the bots use on this track right now.
static func effective(track: String, competitive := false) -> float:
	ensure_loaded()
	if competitive:
		return COMPETITIVE_RATING
	if FIXED.has(mode):
		return float(FIXED[mode])
	if track_rating.has(track):
		return clampf(0.55 * rating + 0.45 * float(track_rating[track]), 0.0, 100.0)
	# First time on this track: a little easier while the player learns it.
	return clampf(rating - 8.0, 0.0, 100.0)

static func tier(r: float) -> Dictionary:
	var out: Dictionary = {"name": TIERS[0][1], "color": TIERS[0][2], "index": 0}
	for i in TIERS.size():
		if r >= float(TIERS[i][0]):
			out = {"name": TIERS[i][1], "color": TIERS[i][2], "index": i}
	return out

## 0..1 progress through the current tier (for a bar).
static func tier_progress(r: float) -> float:
	var i := int(tier(r)["index"])
	var lo := float(TIERS[i][0])
	var hi := float(TIERS[i + 1][0]) if i + 1 < TIERS.size() else 100.0
	return clampf((r - lo) / maxf(1.0, hi - lo), 0.0, 1.0)

## Driving setup for one bot. index = 0 is the rival, then the rest of the field.
static func bot_profile(r: float, index: int) -> Dictionary:
	const SPREAD := [7.0, 0.0, -9.0, -4.0, 3.0]
	const STYLE := [
		{"speed": 1.0, "grip": 1.0, "aggr": 1.0, "noise": 0.8},     # the rival: complete driver
		{"speed": 0.98, "grip": 1.06, "aggr": 0.7, "noise": 1.0},   # smooth & tidy
		{"speed": 1.02, "grip": 0.94, "aggr": 1.25, "noise": 1.4},  # fast but wild
	]
	var st: Dictionary = STYLE[index % STYLE.size()]
	var k := clampf((r + float(SPREAD[index % SPREAD.size()])) / 100.0, 0.0, 1.0)
	return {
		"speed": (0.89 + 0.22 * k) * float(st["speed"]),     # 0.89 .. 1.11 of the track's AI
		"grip": (0.88 + 0.22 * k) * float(st["grip"]),
		"accel": 0.88 + 0.24 * k,
		"turn": 0.92 + 0.14 * k,
		"aggression": clampf((0.25 + 0.7 * k) * float(st["aggr"]), 0.1, 1.0),
		"noise": lerpf(0.65, 0.1, k) * float(st["noise"]),   # line wobble
		"mistakes": lerpf(0.09, 0.0, k),                     # chance per second to run wide / lift
		"launch_delay": lerpf(0.55, 0.0, k),                 # reaction at the green light
		"boosts": int(round(lerpf(1.0, 4.0, k))),
		"skill": k,
	}

## Rubber-banding strength: x = how much bots ease off when the player is
## behind, y = how hard they push when the player is ahead.
static func catchup_band(r: float) -> Vector2:
	var k := clampf(r / 100.0, 0.0, 1.0)
	return Vector2(lerpf(0.2, 0.05, k), lerpf(0.06, 0.16, k))

## Player left a Free Race (menu / restart / closed the game) while NOT in the lead:
## counts as a loss, a bit harsher the further back they were. Leading = no change.
static func record_quit(track: String, place: int, total: int) -> Dictionary:
	ensure_loaded()
	if total < 2 or place <= 1:
		return {}
	var before := effective(track)
	var depth := float(place - 1) / float(total - 1)       # 0 = 2nd .. 1 = last
	var delta := -(4.0 + 4.0 * depth)
	free_streak = 0
	races += 1
	if mode == "auto":
		rating = clampf(rating + delta, 0.0, 100.0)
		var tr := float(track_rating.get(track, before))
		track_rating[track] = clampf(tr + delta * 1.3, 0.0, 100.0)
	save()
	var after := effective(track)
	last_change = {
		"before": before, "after": after, "delta": after - before,
		"tier_before": tier(before)["name"], "tier_after": tier(after)["name"],
		"color": tier(after)["color"], "auto": mode == "auto",
	}
	return last_change

## Called once when the player finishes a Free Race.
## margin_s: seconds ahead of the best bot (negative = behind the winner).
static func record(track: String, place: int, total: int, margin_s: float, laps: int) -> Dictionary:
	ensure_loaded()
	if total < 2:
		last_change = {}
		return last_change
	var before := effective(track)
	var place_score := float(total - place) / float(total - 1)
	var gap_score := clampf(0.5 + margin_s / 16.0, 0.0, 1.0)
	var score := 0.6 * place_score + 0.4 * gap_score
	# Up a bit slower than down: a losing streak eases off fast, wins build up.
	var delta := (score - 0.5) * 2.0 * (7.0 if score >= 0.5 else 9.0)
	if place == 1:
		free_streak += 1
		if margin_s > 6.0:
			delta += 3.0                       # dominated the field
		if free_streak >= 3:
			delta += 2.0                       # on a roll
	else:
		free_streak = 0
	delta *= clampf(float(laps) / 3.0, 0.5, 1.25)   # short races count a bit less
	races += 1
	if mode == "auto":
		rating = clampf(rating + delta, 0.0, 100.0)
		var tr := float(track_rating.get(track, before))
		track_rating[track] = clampf(tr + delta * 1.3, 0.0, 100.0)
	save()
	var after := effective(track)
	last_change = {
		"before": before, "after": after, "delta": after - before,
		"tier_before": tier(before)["name"], "tier_after": tier(after)["name"],
		"color": tier(after)["color"], "auto": mode == "auto",
	}
	return last_change
