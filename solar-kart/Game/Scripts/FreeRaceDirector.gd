class_name FreeRaceDirector
extends Node

## Runs the Free Race extras inside a race scene (RaceManager adds it only in
## Free Race):
##   - GHOST: records your run and replays your best run on this track/laps as
##     a see-through kart (all modes except Coin Rush)
##   - MODES: Time Trial (no bots), Elimination (last place out every lap),
##     Coin Rush (2-minute coin hunt), or a normal Race
##   - LAP MEDALS + lap splits against your best
##   - CHALLENGES (tracked live: crashes, drift time, nitro use, coins)
## Results go to FreeRaceData only - never to coins / XP / stats / leaderboard.

const HUD_SKIN := preload("res://Game/UI/RaceHud/RaceHudSkin.gd")
const SAMPLE_DT := 0.05          # ghost: 20 samples per second

var mode := "race"
var track := ""

var _rm: Node
var _kart: Node3D
var _hud: Node
var _audio: Node

# ghost
var _rec := PackedFloat32Array()
var _rec_t := 0.0
var _ghost_data: Dictionary = {}
var _ghost: Node3D
var _ghost_i := 0
# laps
var _lap_start := 0.0
var _laps: Array = []
var _splits: Array = []
var _best_lap_before := 0.0
# challenge tracking
var _drift_time := 0.0
var _nitro_used := false
var _crash_base := 0
# elimination
var _elim_round := 0
# coin rush
var _rush_left := 0.0
# ui
var _strip: Label
var _strip_panel: PanelContainer
var _flags: Array = []
var _strip_mode: Label            # white: race mode
var _strip_tail: Label            # medal to chase / ghost
var _strip_sig := ""
var _danger := false
# live gap to the ghost
var _gap_label: Label
var _gap_smooth := 0.0
var _gap_valid := false
var _medal_best := 99           # best medal index already announced this race

func setup(rm: Node, kart: Node3D, free_mode: String) -> void:
	_rm = rm
	_kart = kart
	mode = free_mode
	track = str(rm.call("scene_file_path_for_stats"))
	FreeRaceData.ensure_loaded()
	_best_lap_before = float(FreeRaceData.best_lap.get(track, 0.0))
	GameSettings.ensure_loaded()
	if mode != "coin_rush" and GameSettings.ghost:       # Settings -> GHOST can turn it off
		_ghost_data = FreeRaceData.ghost(track, int(rm.get("total_laps")))
	rm.connect("race_started", _on_race_started)
	rm.connect("lap_completed", _on_lap)
	_build_strip()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _racing() -> bool:
	var st := int(_rm.get("state"))
	return st == 1 or st == 2      # RACING or RESPAWNING

# ------------------------------------------------------------------ race flow
func _on_race_started() -> void:
	_hud = get_tree().root.find_child("RaceHUDExtras", true, false)
	_audio = get_tree().root.find_child("ArcadeAudio", true, false)
	_rec = PackedFloat32Array()
	_rec_t = 0.0
	_lap_start = 0.0
	_laps.clear()
	_splits.clear()
	_drift_time = 0.0
	_nitro_used = false
	_crash_base = int(_kart.get("wall_hits")) if "wall_hits" in _kart else 0
	_elim_round = 0
	_danger = false
	_rush_left = FreeRaceData.COIN_RUSH_TIME
	_ghost_i = 0
	_gap_valid = false
	_medal_best = 99
	if mode == "coin_rush":
		for c in get_tree().get_nodes_in_group("collectible"):
			if "respawn_time" in c:
				c.set("respawn_time", 5.0)     # coins come back faster in a rush
	if not _ghost_data.is_empty() and _ghost == null:
		_make_ghost()
	_record_sample()

func _on_lap(lap: int, _total: int) -> void:
	if not _racing() or lap <= 1:
		return
	var now := float(_rm.get("race_time"))
	_close_lap(now)

func _close_lap(now: float) -> void:
	var t := now - _lap_start
	_lap_start = now
	if t < 3.0:
		return
	_laps.append(t)
	_splits.append(now)
	if mode == "coin_rush":
		return
	var msg := "LAP  " + FreeRaceData.fmt(t)
	var prev_best := _best_so_far(true)
	var col := Color(0.6, 0.9, 1.0)
	if prev_best > 0.0 and prev_best < INF:
		var d := t - prev_best
		msg += "   %s%.2f" % ["+" if d >= 0.0 else "-", absf(d)]
		col = Color(0.4, 1.0, 0.5) if d < 0.0 else Color(1.0, 0.5, 0.4)
	var medal := FreeRaceData.medal_for_lap(track, t)
	if medal >= 0:
		msg += "   " + str(FreeRaceData.MEDALS[medal][0])
	_popup(msg, col)
	# sound: a new best lap gets the record sting, a better medal gets its jingle
	if _audio != null and _audio.has_method("play_record"):
		if prev_best > 0.0 and prev_best < INF and t < prev_best and _best_lap_before > 0.0 and t < _best_lap_before:
			_audio.call("play_record")
		elif medal >= 0 and medal < _medal_best:
			_audio.call("play_medal", medal)
	if medal >= 0:
		_medal_best = mini(_medal_best, medal)

## Best lap before this one (saved record + earlier laps of this race).
func _best_so_far(exclude_last: bool) -> float:
	var best := _best_lap_before if _best_lap_before > 0.0 else INF
	var n := _laps.size() - (1 if exclude_last else 0)
	for i in n:
		best = minf(best, float(_laps[i]))
	return best

func _physics_process(delta: float) -> void:
	if _rm == null or not _racing():
		return
	var now := float(_rm.get("race_time"))
	# ghost recording
	_rec_t += delta
	if _rec_t >= SAMPLE_DT:
		_rec_t = 0.0
		_record_sample()
	# challenge tracking
	if _kart.has_method("is_drifting") and bool(_kart.call("is_drifting")):
		_drift_time += delta
	var nitro: Variant = _kart.get("nitro")
	if nitro != null and is_instance_valid(nitro) and nitro.has_method("is_active") and nitro.is_active():
		_nitro_used = true
	match mode:
		"coin_rush":
			_rush_left = maxf(0.0, FreeRaceData.COIN_RUSH_TIME - now)
			if _rush_left <= 0.0:
				_rm.call("finish_now")
		"elimination":
			_check_elimination()

func _process(_delta: float) -> void:
	if _rm == null:
		return
	_update_ghost()
	_update_strip()
	_update_gap(_delta)

func _record_sample() -> void:
	var p := _kart.global_position
	_rec.append_array(PackedFloat32Array([float(_rm.get("race_time")), p.x, p.y, p.z, _kart.global_rotation.y]))

# ------------------------------------------------------------------ elimination
## End of lap k: once every other racer still in has finished lap k, the one
## left behind is knocked out. The final lap is a straight fight to the line.
func _check_elimination() -> void:
	var total_laps := int(_rm.get("total_laps"))
	if _elim_round >= total_laps - 1:
		return
	var alive: Array = []
	for r in _rm.call("racer_info"):
		if int(r.get("elim", 0)) == 0:
			alive.append(r)
	if alive.size() <= 1:
		return
	var need := _elim_round + 2         # laps counter after finishing lap (_elim_round + 1)
	var behind: Array = []
	for r in alive:
		if int(r["laps"]) < need:
			behind.append(r)
	# danger warning: the player is last among the karts still in
	var last_r: Dictionary = alive[0]
	for r in alive:
		if float(r["progress"]) < float(last_r["progress"]):
			last_r = r
	_danger = bool(last_r["is_player"])
	if behind.size() != 1:
		return
	_elim_round += 1
	var out: Dictionary = behind[0]
	_rm.call("eliminate", out["node"])
	out["elim_lap"] = _elim_round          # shown as "OUT LAP n" on the results screen
	if bool(out["is_player"]):
		_popup("YOU'RE ELIMINATED!", Color(1.0, 0.4, 0.35))
		Haptics.play("eliminated")
		if _audio != null and _audio.has_method("play_siren"):
			_audio.play_siren()
		_rm.call("finish_now")
	else:
		_popup("%s ELIMINATED!" % str(out.get("name", "RIVAL")), Color(1.0, 0.75, 0.2))
		Haptics.play("knockout")
		if _audio != null and _audio.has_method("play_siren"):
			_audio.play_siren()
		if alive.size() - 1 <= 1:
			_rm.call("finish_now")          # last one standing

# ------------------------------------------------------------------ finish
## Called by RaceManager when the player's race ends. Saves Free Race records only.
## forced = the race was ended early (eliminated, last one standing, Coin Rush timer),
## so the last lap is incomplete and no ghost / race record is saved.
func on_finish(place: int, total: int, race_time: float, coins: int, forced: bool) -> Dictionary:
	var eliminated := false
	for r in _rm.call("racer_info"):
		if r["is_player"] and int(r.get("elim", 0)) > 0:
			eliminated = true
	if not forced:
		_close_lap(race_time)
	var finished_clean := not forced and mode != "coin_rush"
	var res := {"mode": mode, "track": track, "place": place, "total": total, "coins": coins, "eliminated": eliminated,
		"best_lap": 0.0, "medal": -1, "new_best_lap": false, "new_record": false, "new_challenges": []}
	# best lap + medal
	var race_best := INF
	for t in _laps:
		race_best = minf(race_best, float(t))
	if race_best < INF and mode != "coin_rush":
		res["best_lap"] = race_best
		res["medal"] = FreeRaceData.medal_for_lap(track, race_best)
		if _best_lap_before <= 0.0 or race_best < _best_lap_before:
			FreeRaceData.best_lap[track] = race_best
			res["new_best_lap"] = true
	# full-race record + ghost
	if finished_clean and _rec.size() > 0:
		var key := FreeRaceData.ghost_key(track, int(_rm.get("total_laps")))
		var prev := float(FreeRaceData.best_race.get(key, 0.0))
		if prev <= 0.0 or race_time < prev:
			FreeRaceData.best_race[key] = race_time
			_record_sample()
			FreeRaceData.ghosts[key] = {"samples": _rec, "splits": _splits.duplicate(), "time": race_time}
			res["new_record"] = true
	# coin rush
	if mode == "coin_rush":
		res["medal"] = FreeRaceData.medal_for_coins(coins)
		if coins > int(FreeRaceData.rush_best.get(track, 0)):
			FreeRaceData.rush_best[track] = coins
			res["new_record"] = true
	# challenges
	var crashes := (int(_kart.get("wall_hits")) if "wall_hits" in _kart else 0) - _crash_base
	var ids: Array = []
	if mode == "race" and place == 1:
		ids.append("win")
		if not _nitro_used:
			ids.append("no_nitro")
	if finished_clean and crashes == 0:
		ids.append("clean")
	if _drift_time >= 20.0:
		ids.append("drift")
	if int(res["medal"]) >= 0 and int(res["medal"]) <= 1 and mode != "coin_rush":
		ids.append("gold")
	if mode == "elimination" and place == 1 and not eliminated:
		ids.append("elim")
	if mode == "coin_rush" and coins >= 50:
		ids.append("rush")
	res["new_challenges"] = FreeRaceData.complete(track, ids)
	res["challenges_done"] = FreeRaceData.done_count(track)
	res["laps"] = _laps.duplicate()               # lap-by-lap list for the Time Trial results
	if _gap_label != null:
		_gap_label.visible = false
	FreeRaceData.last_result = res
	FreeRaceData.save()
	if _ghost != null:
		_ghost.visible = false
	_strip_panel.visible = false
	for f in _flags:
		(f as CanvasItem).visible = false
	return res

# ------------------------------------------------------------------ ghost
func _make_ghost() -> void:
	var model := _kart.get_node_or_null("KartModel") as Node3D
	if model == null:
		return
	_ghost = Node3D.new()
	_ghost.name = "Ghost"
	var copy := model.duplicate() as Node3D
	_ghost.add_child(copy)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.45, 0.9, 1.0, 0.33)
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	_tint(copy, mat)
	_kart.get_parent().add_child(_ghost)
	_ghost.visible = false

func _tint(n: Node, mat: Material) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_override = mat
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_tint(c, mat)

func _update_ghost() -> void:
	if _ghost == null:
		return
	var s: PackedFloat32Array = _ghost_data.get("samples", PackedFloat32Array())
	var n := s.size() / 5
	if n < 2 or not _racing():
		_ghost.visible = false
		return
	var t := float(_rm.get("race_time"))
	if _ghost_i >= n - 1 or s[_ghost_i * 5] > t:
		_ghost_i = 0
	while _ghost_i < n - 2 and s[(_ghost_i + 1) * 5] <= t:
		_ghost_i += 1
	var a := _ghost_i * 5
	var b := a + 5
	if t > s[(n - 1) * 5]:
		_ghost.visible = false            # ghost already finished
		return
	var span := maxf(0.0001, s[b] - s[a])
	var k := clampf((t - s[a]) / span, 0.0, 1.0)
	_ghost.global_position = Vector3(lerpf(s[a + 1], s[b + 1], k), lerpf(s[a + 2], s[b + 2], k), lerpf(s[a + 3], s[b + 3], k))
	_ghost.global_rotation = Vector3(0.0, lerp_angle(s[a + 4], s[b + 4], k), 0.0)
	# fade out when you're right on top of it so it never blocks the view
	_ghost.visible = _ghost.global_position.distance_to(_kart.global_position) > 2.5

# ------------------------------------------------------------------ HUD strip
func _build_strip() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_strip_panel = PanelContainer.new()
	_strip_panel.add_theme_stylebox_override("panel", HUD_SKIN.box("hud_panel", 30, Vector4(34, 11, 34, 11)))
	_strip_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_strip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_strip_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_strip_panel.position.y = 36
	for i in 2:                               # checkered flags behind both ends
		var flag := HUD_SKIN.picture("hud_flag", Vector2.ZERO, Vector2(84, 72))
		flag.flip_h = i == 0
		layer.add_child(flag)
		_flags.append(flag)
	layer.add_child(_strip_panel)
	get_viewport().size_changed.connect(_place_strip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_panel.add_child(row)
	_strip_mode = _strip_label(row)
	_strip = _strip_label(row)
	_strip_tail = _strip_label(row)
	# live gap to the ghost: big "+0.42" under the strip (red = behind, green = ahead)
	_gap_label = Label.new()
	var gs := LabelSettings.new()
	gs.font_size = 52
	gs.outline_size = 10
	gs.outline_color = Color(0.01, 0.02, 0.08)
	_gap_label.label_settings = gs
	_gap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gap_label.custom_minimum_size = Vector2(360, 0)
	_gap_label.visible = false
	layer.add_child(_gap_label)

func _strip_label(row: Control) -> Label:
	var l := Label.new()
	l.label_settings = NeonUI.label_settings(27, Color.WHITE, 6)
	l.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	return l

func _update_strip() -> void:
	if _strip_panel == null:
		return
	var st := int(_rm.get("state"))
	_strip_panel.visible = st != 3
	for f in _flags:
		(f as CanvasItem).visible = _strip_panel.visible
	if not _strip_panel.visible:
		return
	var txt := ""
	var tail := ""
	var col := NeonUI.CYAN
	var tail_col := Color.WHITE
	match mode:
		"coin_rush":
			var left := _rush_left if st != 0 else FreeRaceData.COIN_RUSH_TIME
			txt = "%d:%02d    %d COINS" % [int(left / 60.0), int(fmod(left, 60.0)), int(_rm.get("coins"))]
			if left <= 10.0 and st != 0:
				col = Color(1.0, 0.45, 0.35)
		"elimination":
			var alive := 0
			for r in _rm.call("racer_info"):
				if int(r.get("elim", 0)) == 0:
					alive += 1
			txt = "%d LEFT" % alive
			if _danger and st == 1:
				tail = "LAST PLACE - DANGER!"
				tail_col = Color(1.0, 0.45, 0.35)
				col = Color(1.0, 0.45, 0.35)
		_:
			var best := float(FreeRaceData.best_lap.get(track, 0.0))
			txt = "BEST LAP " + FreeRaceData.fmt(best)
			var target := _next_medal_target(best)
			if target >= 0:
				tail = "%s %s" % [FreeRaceData.MEDALS[target][0], FreeRaceData.fmt(FreeRaceData.medal_time(track, target))]
				tail_col = FreeRaceData.MEDALS[target][2]
			if not _ghost_data.is_empty():
				tail += ("    " if tail != "" else "") + "GHOST"
			elif not GameSettings.ghost and mode != "coin_rush":
				tail += ("    " if tail != "" else "") + "GHOST OFF"
	# only touch the labels when something changed: text layout is not free
	var sig := txt + "|" + tail + "|" + str(col) + str(tail_col)
	if sig == _strip_sig:
		return
	_strip_sig = sig
	_strip_mode.text = FreeRaceData.mode_name(mode)
	_strip.text = txt
	_strip.label_settings.font_color = col
	_strip_tail.text = tail
	_strip_tail.visible = tail != ""
	_strip_tail.label_settings.font_color = tail_col
	_place_strip.call_deferred()

func _place_strip() -> void:
	_strip_panel.reset_size()
	_strip_panel.position.x = (get_viewport().get_visible_rect().size.x - _strip_panel.size.x) * 0.5
	if _flags.size() == 2:
		_flags[0].position = _strip_panel.position + Vector2(-64, -6)
		_flags[1].position = _strip_panel.position + Vector2(_strip_panel.size.x - 20, -6)

## The next medal to chase (-1 when DEV is already done).
func _next_medal_target(best: float) -> int:
	var have := FreeRaceData.medal_for_lap(track, best)
	if have == 0:
		return -1
	return FreeRaceData.MEDALS.size() - 1 if have < 0 else have - 1

func _popup(text: String, col: Color) -> void:
	if _hud != null and _hud.has_method("_show_popup"):
		_hud.call("_show_popup", text, col)

# ------------------------------------------------------------------ live ghost gap
## Seconds you are ahead (-) or behind (+) your best run, measured at your CURRENT
## spot on the track: find where the ghost was at this point and compare times.
func _update_gap(delta: float) -> void:
	if _gap_label == null:
		return
	var s: PackedFloat32Array = _ghost_data.get("samples", PackedFloat32Array())
	var n := s.size() / 5
	var show := n >= 2 and _racing() and int(_rm.get("state")) == 1 and float(_rm.get("race_time")) < float(s[(n - 1) * 5])
	if not show:
		_gap_label.visible = false
		_gap_valid = false
		return
	var now := float(_rm.get("race_time"))
	var gt := _ghost_time_at(s, n, _kart.global_position)
	if gt < 0.0:
		_gap_label.visible = false                 # nowhere near the ghost's line (respawned, off track)
		_gap_valid = false
		return
	var gap := now - gt
	_gap_smooth = gap if not _gap_valid else lerpf(_gap_smooth, gap, clampf(delta * 8.0, 0.0, 1.0))
	_gap_valid = true
	_gap_label.visible = true
	_gap_label.position = Vector2((get_viewport().get_visible_rect().size.x - _gap_label.size.x) * 0.5, 176.0)
	var behind := _gap_smooth > 0.0
	_gap_label.text = "%s%.2f" % ["+" if behind else "-", absf(_gap_smooth)]
	_gap_label.label_settings.font_color = Color(1.0, 0.42, 0.35) if behind else Color(0.4, 1.0, 0.55)

## Time the ghost passed the spot nearest to `p` (-1 if the ghost never came close).
## Searches only a few seconds around "now" so a track that crosses itself can't confuse it.
func _ghost_time_at(s: PackedFloat32Array, n: int, p: Vector3) -> float:
	var lo := maxi(0, _ghost_i - 140)
	var hi := mini(n - 1, _ghost_i + 140)
	var best_i := -1
	var best_d := INF
	for i in range(lo, hi + 1):
		var dx := s[i * 5 + 1] - p.x
		var dz := s[i * 5 + 3] - p.z
		var d := dx * dx + dz * dz
		if d < best_d:
			best_d = d
			best_i = i
	if best_i < 0 or best_d > 900.0:               # 30 m
		return -1.0
	# refine between the two neighbouring samples
	var t := s[best_i * 5]
	for j in [best_i - 1, best_i + 1]:
		if j < 0 or j >= n:
			continue
		var a := Vector2(s[best_i * 5 + 1], s[best_i * 5 + 3])
		var b := Vector2(s[j * 5 + 1], s[j * 5 + 3])
		var ab := b - a
		var len2 := ab.length_squared()
		if len2 < 0.0001:
			continue
		var k := (Vector2(p.x, p.z) - a).dot(ab) / len2
		if k > 0.0 and k <= 1.0:
			t = lerpf(s[best_i * 5], s[j * 5], k)
			break
	return t
