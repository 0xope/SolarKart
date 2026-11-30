class_name NetProto
extends RefCounted

## Shared constants + helpers for the online race protocol (client AND server).
## Messages are small JSON text frames over a WebSocket. Each has a "t" (type):
##   client -> server: hello, s (state), bye
##   server -> client: welcome, lobby, start, snap, left, result, busy

const VERSION := 2
const MAX_PLAYERS := 6
const MIN_PLAYERS := 2
const DEFAULT_PORT := 9080
const DEFAULT_URL := "ws://127.0.0.1:9080"
## Your hosted test server, e.g. "wss://solar-kart-server.onrender.com". Empty = local only.
const PUBLIC_URL := ""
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
const ROAD_MARGIN := 14.0           # metres beyond the road edge still treated as 'on track'          # seconds from "start" message to controls-on
const FINISH_GRACE := 25.0         # after the first finisher, others get this long
const MAX_NAME := 12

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
