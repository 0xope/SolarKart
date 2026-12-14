class_name NetProto
extends RefCounted

## Shared constants + helpers for the online race protocol (client AND server).
## Messages are small JSON text frames over a WebSocket. Each has a "t" (type):
##   client -> server: hello (+ room code / create / resume key), s (state), vote, ready,
##                     loaded, ping, bye
##   server -> client: welcome, lobby, start (load this track), loading (who is loaded),
##                     go (countdown starts NOW for everyone), snap, fin, away, back,
##                     resumed, left, result, busy
##
## Match start (v5): "start" only says which track to load. Each client loads it and
## sends "loaded". When everyone is loaded (or LOAD_TIMEOUT passes) the server sends
## "go" and every player sees the same 3-2-1 at the same moment.
## Connection trouble (v5): a player who goes silent or loses the connection during a
## match is "away", not removed. Their game reconnects with its resume key and carries
## on in the same race. Only after RESUME_WINDOW are they listed as LEFT.

const VERSION := 5
const MAX_PLAYERS := 6
const MIN_PLAYERS := 2
const DEFAULT_PORT := 9080
const DEFAULT_URL := "ws://127.0.0.1:9080"
## Your hosted test server, e.g. "wss://solar-kart-server.onrender.com". Empty = local only.
const PUBLIC_URL := "wss://solar-kart-server.onrender.com"
const TRACK_DATA_DIR := "res://Game/Data/Tracks/"
const TRACK_SCENES := [
	"res://Game/Scenes/TropicalTrack.tscn",
	"res://Game/Scenes/CanyonTrack.tscn",
	"res://Game/Scenes/DowntownTrack.tscn",
	"res://Game/Scenes/FrostTrack.tscn",
	"res://Game/Scenes/VolcanoTrack.tscn",
]
const TICK_HZ := 20.0              # state / snapshot rate
const START_DELAY := 10.0
# Anti-cheat (server): fastest legal kart is about 36 m/s x 1.42 nitro x 1.12 coins = 57 m/s
const MAX_SPEED := 62.0             # m/s along the track
const SPEED_SLACK := 15.0           # metres of tolerance per update (lag, respawn snap)
const SECTORS := 16                 # a lap only counts if every section was driven
const ROAD_MARGIN := 14.0           # metres beyond the road edge still treated as 'on track'
# Lobby vote: every player picks a track and a lap count; most votes wins.
const LAP_OPTIONS := [1, 3, 5]
const DEFAULT_LAPS := 3
# Leaving: a player the server hears nothing from for this long is dropped.
const IDLE_TIMEOUT := 25.0          # seconds (lobby / result screen)
const LOAD_TIMEOUT := 45.0          # longest wait for slow devices to load the track
const GO_DELAY := 4.0               # "go" -> controls on (3-2-1-GO on every screen)
const AWAY_AFTER := 6.0             # silent this long during a match = "away" (reconnecting)
const RESUME_WINDOW := 60.0         # an away player has this long to come back before LEFT
const SERVER_SILENT := 8.0          # client: nothing from the server this long in a race = reconnect
const MAX_ROOMS := 30               # cap per server process (6 players each = 180 players)
const ROOM_CODE_LEN := 4
const ROOM_CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # no 0/O, 1/I
const PING_EVERY := 5.0             # client keep-alive while waiting in the lobby
const FINISH_GRACE := 25.0         # after the first finisher, others get this long
const MAX_NAME := 12
const CLOSE_LEFT := 4001            # WebSocket close code: "I left on purpose" (arrives even if "bye" is lost)

## Leaderboard points for one match (the race server decides; the website only adds them up).
## Finishers: 20 for finishing + up to 80 more by place, scaled to the field size, so a
## win against 5 players (100) is worth more than a win against 1 (36). Still racing
## when the match ended: 5. Left or under review: 0.
static func points_for(place: int, players: int, fin: bool, left: bool, review: bool) -> int:
	if left or review:
		return 0
	if not fin:
		return 5
	var n := clampi(players, 1, MAX_PLAYERS)
	var beaten := clampi(n - place, 0, MAX_PLAYERS - 1)
	return 20 + int(round(80.0 * float(beaten) / float(MAX_PLAYERS - 1)))

static func encode(d: Dictionary) -> String:
	return JSON.stringify(d)

static func decode(text: String) -> Dictionary:
	var v: Variant = JSON.parse_string(text)
	if v is Dictionary:
		return v
	return {}

## Letters, digits, space, - and _ only. Upper case, max 12 chars.
static func clean_name(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges().to_upper():
		var c := String(ch)
		var code := c.unicode_at(0)
		var ok := (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or c == " " or c == "-" or c == "_"
		if ok:
			out += c
		if out.length() >= MAX_NAME:
			break
	out = out.strip_edges()
	return out if out != "" else "RACER"

## "res://Game/Scenes/CanyonTrack.tscn" -> "canyon"
static func track_key(path: String) -> String:
	return path.get_file().get_basename().to_lower().replace("track", "")

## "res://Game/Scenes/CanyonTrack.tscn" -> "CANYON CIRCUIT"
static func track_title(path: String) -> String:
	var k := track_key(path)
	return k.to_upper() + " CIRCUIT" if k != "" else "TRACK"

## "k7qp " -> "K7QP"
static func clean_code(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges().to_upper():
		if String(ch) in ROOM_CODE_CHARS:
			out += String(ch)
	return out.left(ROOM_CODE_LEN)
