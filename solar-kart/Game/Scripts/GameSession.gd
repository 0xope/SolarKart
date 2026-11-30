class_name GameSession
extends RefCounted

## Choices made in the menus, read by the race when it starts.
## Static so no autoload is needed. Best times last for this play session.

static var configured := false
static var mode := "free"            # "free" or "competitive"
static var track_scene := "res://Game/Scenes/TropicalTrack.tscn"
static var laps := 3
static var opponents := 3
static var online := false           # true while an online (server) race is running
static var online_autojoin := false  # NEXT MATCH: the online screen finds a new match right away
static var menu_start := ""          # screen MenuFlow opens on next load (e.g. "online" after a match)
static var best_times := {}          # scene path -> seconds

static func record_best(scene_path: String, seconds: float) -> void:
	if seconds <= 0.0:
		return
	if not best_times.has(scene_path) or seconds < float(best_times[scene_path]):
		best_times[scene_path] = seconds

static func best_for(scene_path: String) -> float:
	return float(best_times.get(scene_path, 0.0))
