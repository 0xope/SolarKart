class_name OnlineRace
extends Node

## Lives inside the track scene (added by RaceManager when GameSession.online).
## Puts you on your grid slot, shows the other players' karts, sends your state
## 20x a second, holds the countdown until the server's start time, and shows
## the server's final result.

var _rm: RaceManager
var _kart: Node3D
var _net: NetClient
var _remotes := {}                 # player id -> RemoteKart
var _send_acc := 0.0
var _layer: CanvasLayer
var _label: Label
var _stats: Label
var _snaps := 0
var _old_steps := 8
var _stat_t := 0.0

func setup(rm: RaceManager, kart: Node3D) -> void:
	_rm = rm
	_kart = kart
	PadSlot.apply()                     # the kart just added drift/horn: point them at this window's pad
	RemoteKart.reset_clock()
	_apply_perf()
	_build_overlay()
	_net = NetClient.shared(get_tree())
	if not _net.is_open() or _net.my_slot < 0:
		_say("NOT CONNECTED TO A SERVER")
		_rm.release_start(4.2)             # let the player drive solo instead of hanging
		return
	_net.received.connect(_on_msg)
	_net.closed.connect(_on_closed)
	_rm.online_setup(_net.my_slot)
	for p in _net.players:
		_ensure_remote(int(p.get("id", -1)), String(p.get("name", "?")), int(p.get("slot", 0)))
	# Same GO moment for everyone: the server fixed it at "start" + START_DELAY.
	var left := float(_net.go_at_ms - Time.get_ticks_msec()) / 1000.0
	_rm.release_start(maxf(left, 0.7))
	_say("ONLINE RACE  |  %d PLAYERS" % (_remotes.size() + 1))

func _exit_tree() -> void:
	Engine.max_physics_steps_per_frame = _old_steps
	GameSession.online = false
	if _net != null and is_instance_valid(_net):
		_net.leave()

func _physics_process(delta: float) -> void:
	if _net == null or _kart == null or not _net.is_open():
		return
	_send_acc += delta
	if _send_acc < 1.0 / NetProto.TICK_HZ:
		return
	_send_acc = 0.0
	var fwd := -_kart.global_transform.basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	var spd := float(_kart.call("forward_speed")) if _kart.has_method("forward_speed") else 0.0
	_net.send_state(_kart.global_position, yaw, spd)

func _ensure_remote(id: int, display_name: String, slot: int) -> RemoteKart:
	if id == _net.my_id or id < 0:
		return null
	if _remotes.has(id):
		return _remotes[id]
	var rk := RemoteKart.new()
	rk.name = "Remote_%d" % id
	_rm.get_parent().add_child(rk)
	rk.setup(id, display_name, slot)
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
			RemoteKart.on_server_time(rt)
			_snaps += 1
			for row in msg.get("k", []):
				if not (row is Array) or (row as Array).size() < 5:
					continue
				var id := int(row[0])
				var rk: RemoteKart = _remotes.get(id)
				if rk == null:
					continue
				rk.push(rt, Vector3(float(row[1]), float(row[2]), float(row[3])), float(row[4]))
		"left":
			_remove_remote(int(msg.get("id", -1)))
		"fin":
			_rm.on_server_fin(float(msg.get("grace", 0.0)))
			if int(msg.get("id", -1)) != _net.my_id:
				_say("%s FINISHED %s" % [String(msg.get("name", "?")), _ordinal(int(msg.get("place", 0)))])
		"result":
			_rm.set_server_result(msg.get("order", []), _net.my_id)
			_say("")

func _on_closed(reason: String) -> void:
	_say(reason.to_upper())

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

## Online races must never "spiral": a slow frame makes Godot run extra physics
## steps to catch up, which makes the next frame slower still (that is how a
## window drops to 2 FPS). Cap the catch-up. With --lowgfx (test windows), also
## render 3D at a lower resolution and drop shadows / glow / AA.
func _apply_perf() -> void:
	_old_steps = Engine.max_physics_steps_per_frame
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
	if _stats == null:
		return
	_stat_t += delta
	if _stat_t < 1.0:
		return
	var ups := float(_snaps) / _stat_t
	_snaps = 0
	_stat_t = 0.0
	var fps := Engine.get_frames_per_second()
	_stats.text = "FPS %d  |  SERVER %d/s  |  %s" % [fps, roundi(ups), PadSlot.label()]
	_stats.add_theme_color_override("font_color", Color("7dff7a") if fps >= 50 and ups >= 15 else Color("ff6b6b"))

func _say(text: String) -> void:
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
