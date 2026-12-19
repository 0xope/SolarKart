class_name RaceManager
extends Node

const CheckpointScript = preload("res://Game/Scripts/Checkpoint.gd")

signal countdown_tick(count_text: String)
signal race_started
signal lap_completed(current_lap: int, total_laps: int)
signal race_finished(final_time: float)
signal coins_changed(count: int)
signal checkpoint_passed(index: int, total: int)
signal respawn_triggered
signal out_of_bounds_tick(remaining_seconds: float, is_active: bool)
# New for the Test Mode match (player vs bots):
signal placement_changed(place: int, total: int)
signal race_result(place: int, total: int, final_time: float)
signal wrong_way_changed(active: bool)

enum RaceState {
	COUNTDOWN,
	RACING,
	RESPAWNING,
	FINISHED
}

@export var total_laps := 3
@export var track_json_path := "res://Game/Assets/enviroment/Tracks/KartRing/KartRing.json"
@export var road_reference_path: NodePath = NodePath("../KartRing")
@export var fall_height_threshold := -4.0
@export var max_offroad_distance := 6.8
@export var out_of_bounds_time_limit := 2.0
@export var enable_bots := true
## Per-track AI difficulty (1.0 = Tropical Ring). Scales bot top speed + cornering.
@export var bot_skill := 1.0
@export var max_offroad_world := 20.0   # used with a TrackPath (world metres)

var state: RaceState = RaceState.COUNTDOWN
var current_lap := 1
var race_time := 0.0
var coins := 0
var player_place := 1
var total_racers := 1

var _kart: Node3D
var _camera: Node3D
var _audio: Node
var _road_surface: RoadSurface
var _road_reference: Node3D
var _track_data: TrackRaceData
var _track_path: Node   # TrackPath in the scene = single source of truth for the layout
var _next_checkpoint := 0
var _total_checkpoints := 8
var _last_valid_respawn_transform: Transform3D
var _start_grid_transform: Transform3D

var _countdown_timer := 3.5
var _last_countdown_display := ""
var _oob_timer := 2.0
var _is_out_of_bounds := false
var _oob_sound_timer := 0.0
var _checkpoints_container: Node3D
var _collectibles_container: Node3D

# --- Placement / bots ----------------------------------------------------
var _cl_pts: PackedVector3Array = PackedVector3Array()   # world-space centre-line
var _cl_cum: PackedFloat32Array = PackedFloat32Array()   # arc length at each segment start
var _cl_grid := SegGrid.new()                             # fast closest-segment lookup
var _cl_len := 0.0
var _racers: Array = []   # each: {node, is_player, name, laps, prev_s, progress, place}
var _rl_pts: PackedVector3Array = PackedVector3Array()   # world-space racing line (bots)
var _wrong_way_time := 0.0
var _wrong_way := false
var _finish_count := 0
var _player_s := 0.0
var _respawn_s := 0.0
var _pending_finish := false
var _ai_rating := 50.0
# Free Race (FreeRaceDirector): mode, eliminations, early finish
var _free: FreeRaceDirector
var _free_mode := ""
var _elim_count := 0
var _forced_finish := false
var _abandoned := false             # Free Race: quit/restart while behind was already counted as a loss
var _ai_band := Vector2(0.13, 0.13)
# Online race (OnlineRace): the countdown waits for the server's start time
var hold_start := false
# Online result: the server's official order replaces the local ranking once it arrives.
var server_state := ""               # "" racing, "verifying" (I finished), "official"
var server_review := false           # my run is under review (anti-cheat flags)
var server_eta_ms := 0               # when the official result is expected (local clock)
var _server_order: Array = []
var _my_net_id := -1
const BOT_NAMES := ["BLAZE", "SANDY", "TURBO", "NOVA", "RIPTIDE", "ZEST", "COMET"]

func _ready() -> void:
	_road_surface = RoadSurface.new()
	_road_surface.load_from_json(track_json_path, 8.0)
	call_deferred("_initialize_race")

func _initialize_race() -> void:
	# Merge the hundreds of identical scenery props into a few draw calls (same look).
	var t0 := Time.get_ticks_msec()
	var merged := SceneryBatcher.batch(get_parent())
	if merged > 0:
		print("[perf] scenery: merged %d props into batches in %d ms" % [merged, Time.get_ticks_msec() - t0])
	if GameSession.configured:
		total_laps = GameSession.laps   # chosen on the Track Select screen
	if GameSession.online:
		enable_bots = false             # online races are real players only
		for b in get_tree().get_nodes_in_group("bot_kart"):
			b.queue_free()
	if GameSession.mode != "competitive":
		FreeRaceData.ensure_loaded()
		_free_mode = FreeRaceData.mode if GameSession.configured else "race"
		if _free_mode == "coin_rush":
			total_laps = 99             # timed mode: the clock ends it, not laps
	if road_reference_path != NodePath(""):
		_road_reference = get_node_or_null(road_reference_path) as Node3D
	if _road_reference == null:
		_road_reference = get_tree().root.find_child("KartRing", true, false) as Node3D

	_track_path = get_tree().root.find_child("TrackPath", true, false)
	_kart = get_tree().root.find_child("PlayerKart", true, false) as Node3D
	_camera = get_tree().root.find_child("ThirdPersonCamera", true, false) as Node3D
	_audio = get_tree().root.find_child("ArcadeAudio", true, false)

	_track_data = TrackRaceData.new()
	_track_data.load_from_json(track_json_path, 8.0, _road_reference)

	if _kart != null:
		_start_grid_transform = _kart.global_transform
		# Player on grid slot 0 (pole, right-hand side) on every track, whatever the
		# track scene says. Online races move the player to the server's slot later.
		if _track_path != null and _track_path.has_method("grid_transform") and _kart.has_method("reset_to_transform"):
			_start_grid_transform = _grid_transform(0)
			_kart.reset_to_transform(_start_grid_transform)
			_snap_camera()
		_last_valid_respawn_transform = _start_grid_transform
		if _kart.has_method("set_controls_enabled"):
			_kart.set_controls_enabled(false)
		if _audio != null and "audio_manager" in _kart:
			_kart.audio_manager = _audio

	_setup_checkpoints()
	_build_centerline()
	_setup_racers()
	if _free_mode == "elimination":
		total_laps = maxi(2, total_racers - 1)   # one knock-out per lap, final lap is a duel
	if _free_mode != "" and _kart != null:
		_free = FreeRaceDirector.new()
		_free.name = "FreeRace"
		add_child(_free)
		_free.setup(self, _kart, _free_mode)
	_start_countdown()
	if GameSession.online:
		var online := OnlineRace.new()
		online.name = "OnlineRace"
		add_child(online)
		online.setup(self, _kart)

func _setup_checkpoints() -> void:
	if _track_path != null:
		return   # laps + respawn come from the track path, no gates needed
	if _track_data == null or _track_data.checkpoint_count() == 0:
		return

	_total_checkpoints = _track_data.checkpoint_count()
	_checkpoints_container = Node3D.new()
	_checkpoints_container.name = "CheckpointsContainer"
	get_parent().add_child(_checkpoints_container)

	for i in range(_total_checkpoints):
		var cp: Area3D = CheckpointScript.new()
		cp.name = "Checkpoint_%d" % i
		cp.set("checkpoint_index", i)
		_checkpoints_container.add_child(cp)

		var t: Transform3D = _track_data.checkpoint_transform(i)
		cp.global_transform = t

		var area_shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(18.0, 6.0, 6.0)
		area_shape.shape = box
		area_shape.position = Vector3(0, 3.0, 0)
		cp.add_child(area_shape)
		cp.passed.connect(_on_checkpoint_passed)

# --- Centre-line & racer registration ------------------------------------

func _build_centerline() -> void:
	_cl_pts = PackedVector3Array()
	_cl_cum = PackedFloat32Array()
	_cl_len = 0.0

	if _track_path != null and _track_path.has_method("points"):
		_cl_pts = _track_path.points()
		_rl_pts = PackedVector3Array()
		_finish_centerline()
		return
	if not FileAccess.file_exists(track_json_path):
		return
	var file := FileAccess.open(track_json_path, FileAccess.READ)
	if file == null:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return
	var line: Variant = json.data.get("centerLine", [])
	if not line is Array or line.size() < 2:
		return

	for point in line:
		if point is Dictionary:
			var local := Vector3(float(point.get("x", 0.0)), 0.0, float(point.get("z", 0.0)))
			var world := local
			if _road_reference != null:
				world = _road_reference.to_global(local)
			_cl_pts.append(world)

	var rline: Variant = json.data.get("racingLine", [])
	_rl_pts = PackedVector3Array()
	if rline is Array:
		for point in rline:
			if point is Dictionary:
				var lp := Vector3(float(point.get("x", 0.0)), 0.0, float(point.get("z", 0.0)))
				_rl_pts.append(_road_reference.to_global(lp) if _road_reference != null else lp)

	_finish_centerline()

func _finish_centerline() -> void:
	# Cumulative arc length per segment start (closed loop).
	_cl_cum = PackedFloat32Array()
	var n := _cl_pts.size()
	var total := 0.0
	for i in n:
		_cl_cum.append(total)
		var a := _cl_pts[i]
		var b := _cl_pts[(i + 1) % n]
		total += Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	_cl_len = total
	_cl_grid.build(_cl_pts)

func _setup_racers() -> void:
	_racers.clear()

	if _kart != null:
		_racers.append({
			"node": _kart,
			"is_player": true,
			"laps": 0,
			"prev_s": _project_s(_kart.global_position),
			"progress": 0.0,
			"place": 1,
		})

	if enable_bots:
		var bots := get_tree().get_nodes_in_group("bot_kart")
		bots.sort_custom(func(a, b): return int(a.get("grid_slot")) < int(b.get("grid_slot")))
		var want := _wanted_bots()
		while bots.size() > want:
			var extra: Node = bots.pop_back()
			extra.queue_free()
		for bot in bots:
			if bot.has_method("set_path"):
				bot.set_path(_rl_pts if _rl_pts.size() >= 3 else _cl_pts)
			var slot: int = int(bot.get("grid_slot")) if "grid_slot" in bot else 1
			if _track_data != null and bot.has_method("place_at"):
				bot.place_at(_grid_transform(slot))
			if bot.has_method("set_active"):
				bot.set_active(false)
			_racers.append({
				"node": bot,
				"is_player": false,
				"laps": 0,
				"prev_s": _project_s(bot.global_position),
				"progress": 0.0,
				"place": 1,
			})

	# Names, personalities, and awareness of each other (for overtaking).
	var nodes: Array = []
	for r in _racers:
		nodes.append(r["node"])
	var bi := 0
	for r in _racers:
		if r["is_player"]:
			r["name"] = "YOU"
			continue
		var bot: Node = r["node"]
		var nm := String(bot.get("racer_name")) if "racer_name" in bot else ""
		if nm == "":
			nm = BOT_NAMES[bi % BOT_NAMES.size()]
			if "racer_name" in bot:
				bot.set("racer_name", nm)
		r["name"] = nm
		r["bot_index"] = bi
		if bot.has_method("set_racers"):
			bot.set_racers(nodes)
		bi += 1

	_apply_bot_skill()
	for r in _racers:
		_reset_finish_fields(r)
	total_racers = _racers.size()

## How many bots this race gets (Track Select + Free Race mode).
func _wanted_bots() -> int:
	var n := maxi(GameSession.opponents, 0) if GameSession.configured else 99
	match _free_mode:
		"time_trial", "coin_rush":
			return 0
		"elimination":
			return 3 if n < 2 else n
	return n

## Free Race: bots match the player's skill (BotDirector). Competitive: fixed.
## Re-applied on every restart, so a rematch already uses the new level.
func _apply_bot_skill() -> void:
	var competitive := GameSession.mode == "competitive"
	_ai_rating = BotDirector.effective(scene_file_path_for_stats(), competitive)
	_ai_band = BotDirector.catchup_band(_ai_rating)
	if competitive:
		_ai_band = Vector2(0.03, 0.03)   # ranked races stay (almost) unassisted
	for r in _racers:
		if r["is_player"] or r["node"] == null:
			continue
		var bot: Node = r["node"]
		if bot.has_method("apply_skill"):
			bot.apply_skill(BotDirector.bot_profile(_ai_rating, int(r.get("bot_index", 0))), bot_skill)
		elif bot.has_method("apply_personality"):
			bot.apply_personality(int(r.get("bot_index", 0)))

## Seconds the player finished ahead of the best bot (negative = behind the winner).
func _player_margin() -> float:
	var me := 0.0
	var best_bot := INF
	for r in _racers:
		var t := _racer_time(r)
		if r["is_player"]:
			me = t
		elif t > 0.0:
			best_bot = minf(best_bot, t)
	if me <= 0.0 or best_bot == INF:
		return 0.0
	return best_bot - me

func _set_bots_active(active: bool) -> void:
	for r in _racers:
		if not r["is_player"] and r["node"] != null and r["node"].has_method("set_active"):
			r["node"].set_active(active)

func _project_s(world_pos: Vector3) -> float:
	var n := _cl_pts.size()
	if n < 2:
		return 0.0
	if _cl_grid.size() != n or _cl_cum.size() != n:
		_finish_centerline()
	var h := _cl_grid.nearest(world_pos)
	var i := int(h.x)
	var a := _cl_pts[i]
	var b := _cl_pts[(i + 1) % n]
	return _cl_cum[i] + h.y * Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))

func _update_placements(delta: float = 0.0) -> void:
	if _cl_pts.size() < 2 or _racers.is_empty():
		return

	for r in _racers:
		var node: Node3D = r["node"]
		if node == null:
			continue
		var s := _project_s(node.global_position)
		var ds := s - float(r["prev_s"])
		# Crossing the start/finish seam forward: s jumps from high to low.
		if ds < -_cl_len * 0.5:
			r["laps"] = int(r["laps"]) + 1
		elif ds > _cl_len * 0.5:
			r["laps"] = int(r["laps"]) - 1
		r["prev_s"] = s
		r["progress"] = float(r["laps"]) * _cl_len + s
		if r["is_player"] and delta > 0.0 and not r.get("finished", false):
			_track_wrong_way(node, ds, delta)
		if not r["is_player"] and not r.get("finished", false) and int(r.get("elim", 0)) == 0 and int(r["laps"]) > total_laps:
			_mark_finished(r)
		if r["is_player"]:
			_player_s = s
			if state == RaceState.RACING and not r.get("finished", false):
				if int(r["laps"]) > total_laps:
					_pending_finish = true
				elif maxi(1, int(r["laps"])) > current_lap:
					current_lap = maxi(1, int(r["laps"]))
					lap_completed.emit(current_lap, total_laps)
					if total_laps < 99:
						Haptics.play("final_lap" if current_lap == total_laps else "lap")

	if _pending_finish:
		_pending_finish = false
		_finish_race()   # re-runs placements with the player marked finished
		return

	# Rank by progress (highest first).
	var ordered := _racers.duplicate()
	ordered.sort_custom(_rank_before)

	var new_player_place := player_place
	var player_progress := 0.0
	for i in ordered.size():
		ordered[i]["place"] = i + 1
		if ordered[i]["is_player"]:
			new_player_place = i + 1
			player_progress = float(ordered[i]["progress"])

	# Light rubber-banding to keep the match close for the demo.
	for r in _racers:
		if not r["is_player"] and r["node"] != null and r["node"].has_method("set_catchup"):
			var diff := player_progress - float(r["progress"])
			var norm := clampf(diff / maxf(1.0, _cl_len), -1.0, 1.0)
			# Adaptive band: rookies get bots that wait, legends get bots that chase.
			r["node"].set_catchup(1.0 + (_ai_band.y if norm > 0.0 else _ai_band.x) * norm)

	if new_player_place != player_place:
		player_place = new_player_place
		placement_changed.emit(player_place, total_racers)

func _start_countdown() -> void:
	state = RaceState.COUNTDOWN
	current_lap = 1
	race_time = 0.0
	_next_checkpoint = 0
	_countdown_timer = 3.6
	_go_wall_ms = 0
	hold_start = GameSession.online      # online: OnlineRace releases it at the server's GO time
	_last_countdown_display = ""
	_oob_timer = out_of_bounds_time_limit
	_is_out_of_bounds = false

	if _kart != null and _kart.has_method("set_controls_enabled"):
		_kart.set_controls_enabled(false)
	_set_bots_active(false)

	_pending_finish = false
	_forced_finish = false
	if _kart != null:
		_player_s = _project_s(_kart.global_position)
		_respawn_s = _player_s
	_wrong_way_time = 0.0
	if _wrong_way:
		_wrong_way = false
		wrong_way_changed.emit(false)
	_update_placements(0.0)

	lap_completed.emit(current_lap, total_laps)
	coins_changed.emit(coins)
	placement_changed.emit(player_place, total_racers)

func _process(delta: float) -> void:
	match state:
		RaceState.COUNTDOWN:
			_process_countdown(delta)
		RaceState.FINISHED:
			if not GameSession.online and (Input.is_action_just_pressed("reset_kart") or Input.is_key_pressed(KEY_R) or Input.is_key_pressed(KEY_ENTER)):
				restart_race()

func _physics_process(delta: float) -> void:
	if state == RaceState.RACING:
		_process_racing(delta)
		_update_placements(delta)
	elif state == RaceState.FINISHED:
		race_time += delta   # keep the clock running for bots still finishing
		_update_placements(delta)

func _process_countdown(delta: float) -> void:
	if hold_start:
		return
	if _go_wall_ms > 0:
		_countdown_timer = float(_go_wall_ms - Time.get_ticks_msec()) / 1000.0 - 0.6
	else:
		_countdown_timer -= delta
	var display_text := ""
	if _countdown_timer > 2.0:
		display_text = "3"
	elif _countdown_timer > 1.0:
		display_text = "2"
	elif _countdown_timer > 0.0:
		display_text = "1"
	else:
		display_text = "GO!"

	if display_text != _last_countdown_display:
		_last_countdown_display = display_text
		countdown_tick.emit(display_text)
		if _audio != null:
			if display_text == "GO!":
				_audio.play_countdown_go()
				Haptics.play("go")
			else:
				_audio.play_countdown_beep()
				Haptics.play("countdown")

	if _countdown_timer <= -0.6:
		state = RaceState.RACING
		if _kart != null and _kart.has_method("set_controls_enabled"):
			_kart.set_controls_enabled(true)
		_set_bots_active(true)
		race_started.emit()

func _process_racing(delta: float) -> void:
	race_time += delta

	if _kart == null:
		return

	# Out of bounds check 1: Deep fall off track (instant void respawn)
	if _kart.global_position.y < fall_height_threshold:
		trigger_respawn()
		return

	# Out of bounds check 2: 2-second countdown when leaving track bounds
	var is_oob: bool
	if _track_path != null and _track_path.has_method("road_info"):
		var winfo: Dictionary = _track_path.road_info(_kart.global_position)
		is_oob = float(winfo.get("distance", 0.0)) > max_offroad_world or _kart.global_position.y < -1.0
	else:
		var query_pos := _kart.global_position
		if _road_reference != null:
			query_pos = _road_reference.to_local(query_pos)
		var info := _road_surface.road_info(query_pos)
		is_oob = float(info.get("distance", 0.0)) > max_offroad_distance or _kart.global_position.y < -1.0

	if is_oob:
		if not _is_out_of_bounds:
			_is_out_of_bounds = true
			_oob_timer = out_of_bounds_time_limit
			_oob_sound_timer = 0.0

		_oob_timer = maxf(0.0, _oob_timer - delta)
		out_of_bounds_tick.emit(_oob_timer, true)

		_oob_sound_timer -= delta
		if _oob_sound_timer <= 0.0:
			_oob_sound_timer = 0.45
			if _audio != null and _audio.has_method("play_oob_warning"):
				_audio.play_oob_warning()

		if _oob_timer <= 0.0:
			_is_out_of_bounds = false
			out_of_bounds_tick.emit(0.0, false)
			trigger_respawn()
			return
	else:
		_respawn_s = _player_s
		if _is_out_of_bounds:
			_is_out_of_bounds = false
			_oob_timer = out_of_bounds_time_limit
			out_of_bounds_tick.emit(0.0, false)

func _on_checkpoint_passed(index: int, cp_transform: Transform3D) -> void:
	# Laps are counted by distance along the track, exactly at the flag line
	# (see _update_placements). Checkpoints are only a respawn fallback now.
	if state != RaceState.RACING:
		return
	_last_valid_respawn_transform = cp_transform
	checkpoint_passed.emit(index, _total_checkpoints)

func _finish_race() -> void:
	state = RaceState.FINISHED
	_is_out_of_bounds = false
	out_of_bounds_tick.emit(0.0, false)
	if _kart != null and _kart.has_method("set_controls_enabled"):
		_kart.set_controls_enabled(false)
	# Bots keep racing to the line so the results screen shows real times.
	for r in _racers:
		if r["is_player"] and not r.get("finished", false):
			_mark_finished(r)
	_update_placements()
	Haptics.clear_layers()
	Haptics.play("finish")
	if GameSession.online and server_state == "":
		server_state = "verifying"
	race_finished.emit(race_time)
	if GameSession.mode == "competitive":
		# Career stats / XP / leaderboard points (local; SGA rewards stay server-side).
		PlayerData.record_race(player_place, total_racers, race_time, coins, scene_file_path_for_stats(), true)
		PlayerData.award_match_sga(player_place, coins, GameSession.online)   # SGA: online matches only
		BotDirector.last_change = {}
	else:
		# Free Race never touches XP, career stats, achievements or the
		# leaderboard (only its own records in FreeRaceData). It earns no SGA:
		# SGA only comes from online matches.
		PlayerData.last_xp = 0
		PlayerData.award_match_sga(player_place, coins, false)
		BotDirector.last_change = {}
		if _free_mode == "race" or _free_mode == "elimination":
			BotDirector.record(scene_file_path_for_stats(), player_place, total_racers, _player_margin(), total_laps)
		if _free != null:
			_free.on_finish(player_place, total_racers, race_time, coins, _forced_finish)
	race_result.emit(player_place, total_racers, race_time)

## Free Race: leaving a race you are losing (menu, restart, closing the game)
## counts as a loss for the adaptive AI. Called by the pause menu. Safe to call
## any time: it only does something once per race, in Race / Elimination, after
## the first 10 seconds, and never while leading.
func abandon() -> void:
	if _abandoned or GameSession.mode == "competitive":
		return
	if _free_mode != "race" and _free_mode != "elimination":
		return
	if state != RaceState.RACING and state != RaceState.RESPAWNING:
		return
	if race_time < 10.0 or player_place <= 1:
		return
	_abandoned = true
	BotDirector.record_quit(scene_file_path_for_stats(), player_place, total_racers)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		abandon()                      # closing the window mid-race counts too

## Free Race: end the player's race now (Coin Rush timer, knocked out, last one standing).
func finish_now() -> void:
	if state != RaceState.RACING and state != RaceState.RESPAWNING:
		return
	_forced_finish = true
	_finish_race()

## Free Race Elimination: knock a racer out (bots vanish, the player's race ends).
func eliminate(node: Node) -> void:
	for r in _racers:
		if r["node"] != node or int(r.get("elim", 0)) > 0:
			continue
		_elim_count += 1
		r["elim"] = _elim_count
		r["elim_lap"] = maxi(1, int(r.get("laps", 1)) - 1)     # lap they were knocked out on
		if not r["is_player"] and node != null:
			if node.has_method("set_active"):
				node.set_active(false)
			var body := node as CollisionObject3D
			if body != null:
				node.set_meta("elim_layer", body.collision_layer)
				body.collision_layer = 0
			(node as Node3D).visible = false
	_update_placements()

# --- Online race hooks (OnlineRace) --------------------------------------------

## Put the player on the grid slot the server assigned.
func online_setup(slot: int) -> void:
	if _kart == null:
		return
	_start_grid_transform = _grid_transform(slot)
	_last_valid_respawn_transform = _start_grid_transform
	if _kart.has_method("reset_to_transform"):
		_kart.reset_to_transform(_start_grid_transform)
		_snap_camera()
	_player_s = _project_s(_kart.global_position)
	_respawn_s = _player_s
	for r in _racers:
		if r["is_player"]:
			r["prev_s"] = _player_s
			r["start_progress"] = _player_s

## Start the countdown so controls switch on in `seconds_until_go` seconds.
func release_start(seconds_until_go: float) -> void:
	_countdown_timer = maxf(seconds_until_go - 0.6, 0.0)   # racing begins 0.6 s after "GO!"
	# Online: follow the real clock, not game time. A slow device's game clock runs
	# behind (the engine caps catch-up steps), which made its 3-2-1 finish late.
	_go_wall_ms = Time.get_ticks_msec() + int(maxf(seconds_until_go, 0.0) * 1000.0) if GameSession.online else 0
	hold_start = false

var _go_wall_ms := 0

## Another player's kart (a RemoteKart): ranked like any racer, but never driven here.
func register_remote(node: Node3D, display_name: String, slot: int) -> void:
	node.global_transform = _grid_transform(slot)
	var r := {
		"node": node,
		"is_player": false,
		"remote": true,
		"laps": 0,
		"prev_s": _project_s(node.global_position),
		"progress": 0.0,
		"place": 1,
		"name": display_name,
	}
	_reset_finish_fields(r)
	_racers.append(r)
	total_racers = _racers.size()
	placement_changed.emit(player_place, total_racers)

func unregister_remote(node: Node3D) -> void:
	for i in range(_racers.size() - 1, -1, -1):
		if _racers[i]["node"] == node:
			_racers.remove_at(i)
	total_racers = _racers.size()
	_update_placements()
	placement_changed.emit(player_place, total_racers)

## The server says someone finished (first one starts the "result in N s" clock).
func on_server_fin(grace: float) -> void:
	if server_eta_ms == 0 and grace > 0.0:
		server_eta_ms = Time.get_ticks_msec() + int(grace * 1000.0)

## The server's official result: [{id, name, place, fin, time, left, review}].
func set_server_result(order: Array, my_id: int) -> void:
	_server_order = order
	_my_net_id = my_id
	server_state = "official"
	PlayerData.last_rank_pts = -1
	PlayerData.rank_problem = ""
	for row in order:
		if row is Dictionary and int(row.get("id", -1)) == my_id:
			player_place = int(row.get("place", player_place))
			server_review = bool(row.get("review", false))
			if bool(row.get("ranked", false)):
				PlayerData.last_rank_pts = int(row.get("pts", 0))
				var net := NetClient.shared(get_tree())
				if net != null and not net.board_on:
					PlayerData.rank_problem = "RANKED, BUT THE SERVER IS NOT SAVING RESULTS"
			else:
				PlayerData.rank_problem = not_ranked_reason()
	total_racers = maxi(order.size(), 1)
	placement_changed.emit(player_place, total_racers)

## Our connection to the server dropped before the official result arrived.
func on_connection_lost() -> void:
	if server_state != "official":
		server_state = "lost"

## Why the server did not rank us, in a few words (the server tells us when we join).
## "Connect a wallet" only when there really is no wallet: online needs one anyway.
static func not_ranked_reason() -> String:
	var net := NetClient.shared(Engine.get_main_loop() as SceneTree)
	if net.room_code != "":
		return "PRIVATE ROOM, NOT RANKED"
	match net.auth:
		"server_off":
			return "NOT RANKED: RANKING IS OFF ON THE SERVER"
		"bad":
			return "NOT RANKED: SERVER COULD NOT CHECK YOUR WALLET"
		"expired":
			return "NOT RANKED: SIGN IN WITH YOUR WALLET AGAIN"
		"no_token":
			if not OS.has_feature("web"):
				return "NOT RANKED: ONLY THE WEB GAME IS RANKED"
			if PlayerData.wallet_connected:
				return "NOT RANKED: RECONNECT YOUR WALLET"
			return "CONNECT A WALLET TO BE RANKED"
	if PlayerData.wallet_connected:
		return "NOT RANKED: WALLET NOT CHECKED BY THE SERVER"
	return "CONNECT A WALLET TO BE RANKED"

## Text for the finish screen while online.
func online_status_text() -> String:
	if server_state == "lost":
		return "CONNECTION LOST  -  THIS RACE IS NOT COUNTED"
	if server_state == "official":
		if server_review:
			return "OFFICIAL RESULT  -  YOUR RACE IS UNDER REVIEW"
		if PlayerData.last_rank_pts >= 0 and PlayerData.rank_problem == "":
			return "OFFICIAL RESULT  -  +%d LEADERBOARD PTS" % PlayerData.last_rank_pts
		return "OFFICIAL RESULT  -  " + (PlayerData.rank_problem if PlayerData.rank_problem != "" else not_ranked_reason())
	var left := float(server_eta_ms - Time.get_ticks_msec()) / 1000.0
	if server_eta_ms > 0 and left > 0.0:
		return "VERIFYING...  OFFICIAL RESULT IN %d s" % ceili(left)
	return "VERIFYING RESULT..."

func _server_standings() -> Array:
	var out: Array = []
	for row in _server_order:
		if not (row is Dictionary):
			continue
		var me := int(row.get("id", -1)) == _my_net_id
		var fin := bool(row.get("fin", false))
		out.append({
			"id": int(row.get("id", 0)),
			"name": String(row.get("name", "?")),
			"place": int(row.get("place", 0)),
			"is_player": me,
			"lap": total_laps,
			"pos": _kart.global_position if me and _kart != null else Vector3.ZERO,
			"finished": fin,
			"time": maxf(float(row.get("time", 0.0)), 0.0) if fin else 0.0,
			"elim": 0,
			"elim_lap": 0,
			"left": bool(row.get("left", false)),
			"dnf": not fin,
			"review": bool(row.get("review", false)),
		})
	return out

## Read-only view of the racers for FreeRaceDirector.
func racer_info() -> Array:
	return _racers

func scene_file_path_for_stats() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if scene != null else ""

func trigger_respawn() -> void:
	if state != RaceState.RACING:
		return

	state = RaceState.RESPAWNING
	_is_out_of_bounds = false
	_oob_timer = out_of_bounds_time_limit
	out_of_bounds_tick.emit(0.0, false)
	respawn_triggered.emit()

	if _audio != null and _audio.has_method("play_teleport_whoosh"):
		_audio.play_teleport_whoosh()

	if _kart != null and _kart.has_method("respawn_at"):
		_kart.respawn_at(_respawn_transform())

	get_tree().create_timer(0.45).timeout.connect(func():
		if state == RaceState.RESPAWNING:
			state = RaceState.RACING
			if _audio != null and _audio.has_method("play_teleport_drop"):
				_audio.play_teleport_drop()
			if _kart != null and _kart.has_method("set_controls_enabled"):
				_kart.set_controls_enabled(true)
	)

func restart_race() -> void:
	if GameSession.online:
		return                           # no rematch inside a live online match
	if _kart != null and _kart.has_method("reset_to_transform"):
		_kart.reset_to_transform(_start_grid_transform)

	coins = 0
	coins_changed.emit(coins)

	var collectibles := get_tree().get_nodes_in_group("collectible")
	for c in collectibles:
		if c.has_method("reset_collectible"):
			c.reset_collectible()

	_last_valid_respawn_transform = _start_grid_transform

	# Reset bots back onto the grid and rebuild every racer's progress tracker.
	player_place = 1
	for r in _racers:
		r["laps"] = 0
		if not r["is_player"] and r["node"] != null:
			var bn: Node = r["node"]
			if bn.has_meta("elim_layer"):      # bring knocked-out bots back
				(bn as CollisionObject3D).collision_layer = int(bn.get_meta("elim_layer"))
				bn.remove_meta("elim_layer")
				(bn as Node3D).visible = true
			var slot: int = int(r["node"].get("grid_slot")) if "grid_slot" in r["node"] else 1
			if _track_data != null and r["node"].has_method("place_at"):
				r["node"].place_at(_grid_transform(slot))
			if r["node"].has_method("set_active"):
				r["node"].set_active(false)
		if r["node"] != null:
			r["prev_s"] = _project_s(r["node"].global_position)
		r["progress"] = 0.0
		_reset_finish_fields(r)
	_finish_count = 0
	_elim_count = 0
	_abandoned = false
	_apply_bot_skill()

	_start_countdown()

func add_coin() -> void:
	coins += 1
	coins_changed.emit(coins)

func _track_wrong_way(node: Node3D, ds: float, delta: float) -> void:
	var step := ds
	if step < -_cl_len * 0.5:
		step += _cl_len
	elif step > _cl_len * 0.5:
		step -= _cl_len
	var spd := absf(float(node.call("forward_speed"))) if node.has_method("forward_speed") else 0.0
	if step < -0.02 and spd > 4.0:
		_wrong_way_time += delta
	else:
		_wrong_way_time = maxf(0.0, _wrong_way_time - delta * 2.0)
	var ww := _wrong_way_time > 0.9
	if ww != _wrong_way:
		_wrong_way = ww
		wrong_way_changed.emit(ww)

## For the HUD: racers sorted by position.
func get_standings() -> Array:
	if not _server_order.is_empty():
		return _server_standings()
	var out: Array = []
	for i in _racers.size():
		var r: Dictionary = _racers[i]
		var node: Node3D = r["node"]
		var lap := current_lap if r["is_player"] else clampi(int(r["laps"]), 1, total_laps)
		out.append({
			"id": i,
			"name": String(r.get("name", "?")),
			"place": int(r["place"]),
			"is_player": bool(r["is_player"]),
			"lap": mini(lap, total_laps),
			"pos": node.global_position if node != null else Vector3.ZERO,
			"finished": bool(r.get("finished", false)),
			"time": _racer_time(r),
			"elim": int(r.get("elim", 0)),
			"elim_lap": int(r.get("elim_lap", 0)),
		})
	out.sort_custom(func(a, b): return int(a["place"]) < int(b["place"]))
	return out

func get_track_points() -> PackedVector3Array:
	return _cl_pts

func _reset_finish_fields(r: Dictionary) -> void:
	r["elim"] = 0
	r["finished"] = false
	r["finish_time"] = 0.0
	r["order"] = 0
	r["start_progress"] = float(r.get("prev_s", 0.0))

func _mark_finished(r: Dictionary) -> void:
	_finish_count += 1
	r["finished"] = true
	r["order"] = _finish_count
	r["finish_time"] = race_time

## Finished racers rank by finishing order; everyone else by distance covered.
func _rank_before(a: Dictionary, b: Dictionary) -> bool:
	# Elimination: knocked-out racers rank last, the later you went out the better.
	var ea := int(a.get("elim", 0))
	var eb := int(b.get("elim", 0))
	if (ea > 0) != (eb > 0):
		return ea == 0
	if ea > 0:
		return ea > eb
	var fa := bool(a.get("finished", false))
	var fb := bool(b.get("finished", false))
	if fa != fb:
		return fa
	if fa:
		return int(a["order"]) < int(b["order"])
	return float(a["progress"]) > float(b["progress"])

## Real finish time, or a projected time from average pace if still racing.
func _racer_time(r: Dictionary) -> float:
	if r.get("finished", false):
		return float(r["finish_time"])
	var start := float(r.get("start_progress", 0.0))
	var done := float(r["progress"]) - start
	var total := float(total_laps + 1) * _cl_len - start
	if done < 1.0 or race_time <= 0.0:
		return 0.0
	return race_time * total / done

## Respawn on the centre of the road where the player last was on track,
## facing the racing direction.
func _respawn_transform() -> Transform3D:
	var n := _cl_pts.size()
	if n < 2:
		return _last_valid_respawn_transform
	var target := fposmod(_respawn_s, _cl_len)
	var idx := 0
	for i in n:
		if _cl_cum[i] <= target:
			idx = i
		else:
			break
	var a := _cl_pts[idx]
	var b := _cl_pts[(idx + 1) % n]
	var seg := b - a
	seg.y = 0.0
	var f := 0.0 if seg.length() < 0.001 else clampf((target - _cl_cum[idx]) / seg.length(), 0.0, 1.0)
	var pos := a + seg * f
	return Transform3D(Basis(Vector3.UP, atan2(-seg.x, -seg.z)), Vector3(pos.x, 0.0, pos.z))

## Camera jumps straight behind the kart after the kart was moved (no swoop across the grid).
func _snap_camera() -> void:
	if _camera != null and _camera.has_method("_snap_to_target"):
		_camera.call_deferred("_snap_to_target")

func _grid_transform(slot: int) -> Transform3D:
	if _track_path != null and _track_path.has_method("grid_transform"):
		return _track_path.grid_transform(slot)
	return _track_data.grid_transform(slot)
