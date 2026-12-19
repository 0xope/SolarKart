class_name OnlineRace
extends Node

## Lives inside the track scene (added by RaceManager when GameSession.online).
## Puts you on your grid slot, shows the other players' karts, sends your state
## 20x a second, holds the countdown until the server's start time, and shows
## the server's final result. Also handles leaving: other players leaving
## (their kart vanishes + a notice) and us losing the connection.
##
## Start (protocol v5): once the track is built we tell the server "loaded" and wait
## on the grid ("WAITING FOR PLAYERS 2/4"). The server sends "go" when everyone is
## loaded, so all players get the same 3-2-1 together, slow devices included.
## Connection drops: NetClient reconnects by itself and rejoins this race; we show
## "RECONNECTING..." meanwhile. Only when that fails do we show CONNECTION LOST.

var _rm: RaceManager
var _kart: Node3D
var _net: NetClient
var _remotes := {}                 # player id -> RemoteKart
var _send_acc := 0.0
var _sim_t := 0.0                  # our simulation clock, sent with every state
var _layer: CanvasLayer
var _label: Label
var _stats: Label
var _snaps := 0
var _old_steps := 8
var _stat_t := 0.0
var _say_left := 0.0               # seconds until the notice clears (0 = stays)
var _alone := false
var _lost_panel: Control

func setup(rm: RaceManager, kart: Node3D) -> void:
	_rm = rm
	_kart = kart
	PadSlot.apply()                     # the kart just added horn: point them at this window's pad
	_apply_perf()
	_build_overlay()
	_net = NetClient.shared(get_tree())
	if not _net.is_open() or _net.my_slot < 0:
		_say("NOT CONNECTED TO A SERVER")
		_rm.release_start(4.2)             # let the player drive solo instead of hanging
		return
	_net.received.connect(_on_msg)
	_net.closed.connect(_on_closed)
	_net.reconnecting.connect(_on_reconnecting)
	_net.reconnected.connect(_on_reconnected)
	_rm.online_setup(_net.my_slot)
	for p in _net.players:
		_ensure_remote(int(p.get("id", -1)), String(p.get("name", "?")), int(p.get("slot", 0)), p.get("look", {}))
	if _net.go_at_ms > 0:
		_release()                      # we loaded late: the race already has its GO time
	else:
		_show_waiting()
	# Let the heavy first frames (shaders, track build) pass, then report "loaded".
	for i in 3:
		await get_tree().process_frame
	if is_instance_valid(_net):
		_net.send_loaded()

var _released := false

## Start our 3-2-1 so GO lands on the server's moment (or right away if we are late).
func _release() -> void:
	if _released:
		return
	_released = true
	var left := float(_net.go_at_ms - Time.get_ticks_msec()) / 1000.0
	_rm.release_start(maxf(left, 0.7))
	if left < 0.0:
		_say("YOU JOINED LATE  -  GO GO GO!", 4.0)
	else:
		_say("ONLINE RACE  |  %d PLAYERS" % (_remotes.size() + 1), 5.0)

func _show_waiting() -> void:
	if _released:
		return
	var total := maxi(_net.loading_total, _remotes.size() + 1)
	_say("WAITING FOR PLAYERS  %d/%d LOADED" % [mini(_net.loading_ready, total), total])

func _on_reconnecting() -> void:
	_say("CONNECTION LOST  -  RECONNECTING...")

func _on_reconnected() -> void:
	_say("RECONNECTED", 3.0)
	if _net.go_at_ms > 0:
		_release()
	else:
		_show_waiting()

func _exit_tree() -> void:
	Engine.max_physics_steps_per_frame = _old_steps
	GameSession.online = false
	if _net != null and is_instance_valid(_net):
		_net.leave()

func _physics_process(delta: float) -> void:
	_sim_t += delta
	if _net == null or _kart == null or not _net.is_open():
		return
	# Keep the leftover time (don't reset to 0), so we really send 20/s and not
	# 15/s: with 60 physics steps a second, a reset to 0 loses up to a step each time.
	var step := 1.0 / NetProto.TICK_HZ
	_send_acc += delta
	if _send_acc < step - 0.0005:
		return
	_send_acc = minf(_send_acc - step, step)
	var fwd := -_kart.global_transform.basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	var spd := float(_kart.call("forward_speed")) if _kart.has_method("forward_speed") else 0.0
	_net.send_state(_kart.global_position, yaw, spd, _sim_t, _rm.coins if _rm != null else -1)

func _ensure_remote(id: int, display_name: String, slot: int, look: Variant = {}) -> RemoteKart:
	if id == _net.my_id or id < 0:
		return null
	if _remotes.has(id):
		return _remotes[id]
	var rk := RemoteKart.new()
	rk.name = "Remote_%d" % id
	_rm.get_parent().add_child(rk)
	rk.setup(id, display_name, slot, NetProto.clean_look(look))
	_rm.register_remote(rk, display_name, slot)
	_remotes[id] = rk
	return rk

func _remove_remote(id: int) -> void:
	if not _remotes.has(id):
		return
	var rk: RemoteKart = _remotes[id]
	_remotes.erase(id)
	_rm.unregister_remote(rk)
	rk.queue_free()

func _on_msg(msg: Dictionary) -> void:
	match String(msg.get("t", "")):
		"snap":
			var rt := float(msg.get("rt", 0.0))
			_snaps += 1
			for row in msg.get("k", []):
				if not (row is Array) or (row as Array).size() < 5:
					continue
				var id := int(row[0])
				var rk: RemoteKart = _remotes.get(id)
				if rk == null:
					continue
				# Newer servers forward the sender's own clock (index 8): use it, so
				# the other kart is replayed exactly as it was driven.
				var t := float(row[8]) if (row as Array).size() > 8 else rt
				rk.push(t, Vector3(float(row[1]), float(row[2]), float(row[3])), float(row[4]))
		"loading":
			_show_waiting()
		"go":
			_release()
		"away":
			var rk: RemoteKart = _remotes.get(int(msg.get("id", -1)))
			if rk != null:
				rk.set_away(true)
			_say("%s IS RECONNECTING..." % String(msg.get("name", "A PLAYER")), 4.0)
		"back":
			var rk2: RemoteKart = _remotes.get(int(msg.get("id", -1)))
			if rk2 != null:
				rk2.set_away(false)
			_say("%s IS BACK" % String(msg.get("name", "A PLAYER")), 3.0)
		"left":
			_remove_remote(int(msg.get("id", -1)))
			_on_player_left(String(msg.get("name", "A PLAYER")), String(msg.get("why", "left")))
		"fin":
			_rm.on_server_fin(float(msg.get("grace", 0.0)))
			if int(msg.get("id", -1)) != _net.my_id:
				_say("%s FINISHED %s" % [String(msg.get("name", "?")), _ordinal(int(msg.get("place", 0)))], 4.0)
		"result":
			_rm.set_server_result(msg.get("order", []), _net.my_id)
			_alone = false
			_say("")

func _on_player_left(who: String, why: String) -> void:
	if _rm.server_state == "official":
		return
	var verb := "LOST CONNECTION" if why == "timed out" or why == "disconnected" else "LEFT THE RACE"
	if _remotes.is_empty() and not _alone and _rm.server_state == "":
		_alone = true
		_say("%s %s\nEVERYONE ELSE LEFT  •  FINISH THE RACE TO WIN" % [who, verb])
	else:
		_say("%s %s" % [who, verb], 4.0)

## We lost the server. If the official result is already in, nothing is lost.
func _on_closed(_reason: String) -> void:
	if _rm.server_state == "official":
		return
	_rm.on_connection_lost()
	_say("")
	_show_lost_panel()

func _show_lost_panel() -> void:
	if _lost_panel != null:
		return
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.theme = load("res://Game/UI/Arcade/ArcadeMenu.tres")
	_layer.add_child(dim)
	_lost_panel = dim
	var card := UIKit.panel()
	card.custom_minimum_size = Vector2(1000, 0)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(card)
	var col := UIKit.vbox(16)
	card.add_child(col)
	col.add_child(UIKit.label("CONNECTION LOST", 54, &"ArcDialogTitle", HORIZONTAL_ALIGNMENT_CENTER))
	for text in ["We lost the connection to the match server, so this race can't be counted.",
			"The other players' race goes on without you."]:
		var b := UIKit.line(text, 26, &"ArcSub")
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(b)
	var back := UIKit.button("BACK TO ONLINE MENU", &"GoldButton", "ico_back", 30)
	back.custom_minimum_size = Vector2(0, 84)
	back.pressed.connect(_back_to_menu)
	col.add_child(back)
	back.grab_focus.call_deferred()

func _back_to_menu() -> void:
	GameSession.menu_start = "online"
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://Game/Scenes/Menus/MenuFlow.tscn")

# --- little on-screen text (full UI comes in phase 2) -----------------------------

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	_label = Label.new()
	_label.position = Vector2(24, 150)
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_color", Color("ffe9a8"))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 8)
	_layer.add_child(_label)
	_stats = Label.new()
	_stats.position = Vector2(24, 112)
	_stats.add_theme_font_size_override("font_size", 20)
	_stats.add_theme_color_override("font_outline_color", Color.BLACK)
	_stats.add_theme_constant_override("outline_size", 6)
	_layer.add_child(_stats)

# --- performance --------------------------------------------------------------

## Physics catch-up in online races. It used to be capped at 2 steps a frame (to stop
## several test windows on one PC "spiralling"), but at 2 any device under 30 FPS ran
## the whole race in slow motion: physics is 60 steps a second, so 25 FPS x 2 = 50,
## i.e. the kart, timer and sync all ran at 83% speed and stuttered. That was the
## "lags only in multiplayer" problem. Now 4 (full speed down to 15 FPS, like Free Race
## on phones). Test windows started with --lowgfx keep the old cap of 2.
const ONLINE_PHYSICS_STEPS := 4

func _apply_perf() -> void:
	_old_steps = Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = maxi(_old_steps, ONLINE_PHYSICS_STEPS)
	if "--lowgfx" in OS.get_cmdline_user_args():
		Engine.max_physics_steps_per_frame = 2
	if not ("--lowgfx" in OS.get_cmdline_user_args()):
		return
	var vp := get_viewport()
	vp.scaling_3d_scale = 0.6
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	var root := get_tree().current_scene
	if root == null:
		return
	for n in root.find_children("*", "Light3D", true, false):
		(n as Light3D).shadow_enabled = false
	for n in root.find_children("*", "WorldEnvironment", true, false):
		var env := (n as WorldEnvironment).environment
		if env != null:
			env.glow_enabled = false
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.volumetric_fog_enabled = false
	for n in root.find_children("*", "GPUParticles3D", true, false):
		(n as GPUParticles3D).amount = maxi(1, (n as GPUParticles3D).amount / 3)

## FPS + server updates per second, so a slow window is easy to spot.
func _process(delta: float) -> void:
	if _say_left > 0.0:
		_say_left -= delta
		if _say_left <= 0.0:
			_say("EVERYONE ELSE LEFT  •  FINISH THE RACE TO WIN" if _alone and _rm.server_state == "" else "")
	if _stats == null:
		return
	_stat_t += delta
	if _stat_t < 1.0:
		return
	var ups := float(_snaps) / _stat_t
	_snaps = 0
	_stat_t = 0.0
	var fps := Engine.get_frames_per_second()
	var ping := ("PING %d ms  |  " % _net.rtt_ms) if _net != null and _net.rtt_ms >= 0 else ""
	var buf_ms := 0
	for rk in _remotes.values():
		buf_ms = maxi(buf_ms, (rk as RemoteKart).buffer_ms())
	var buf := ("BUFFER %d ms  |  " % buf_ms) if buf_ms > 0 else ""
	_stats.text = "FPS %d  |  SERVER %d/s  |  %s%s%s" % [fps, roundi(ups), ping, buf, PadSlot.label()]
	_stats.add_theme_color_override("font_color", Color("7dff7a") if fps >= 50 and ups >= 15 else Color("ff6b6b"))

## Notice under the stats line. `secs` > 0 clears it after that long.
func _say(text: String, secs := 0.0) -> void:
	_say_left = secs
	if _label != null:
		_label.text = text

func _ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dTH" % n
	match n % 10:
		1: return "%dST" % n
		2: return "%dND" % n
		3: return "%dRD" % n
	return "%dTH" % n
