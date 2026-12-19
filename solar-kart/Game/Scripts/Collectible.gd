class_name Collectible
extends Node3D

## Coins / nitro cells that actually feel collectible:
## big readable visuals with a glowing halo, a generous pickup radius,
## magnet pull toward the player, a "+1" pop, and respawn after a few seconds.
## Only the PLAYER collects (bots used to steal coins into your counter).

enum CollectibleType {
	SOLAR_COIN,
	NITRO_CELL
}

@export var collectible_type: CollectibleType = CollectibleType.SOLAR_COIN
@export var nitro_restore_amount: float = 35.0
@export var visual_scale := 3.0
@export var hover_height := 1.7
@export var pickup_radius := 3.2
@export var magnet_radius := 9.0
@export var respawn_time := 8.0
@export var float_speed := 3.5
@export var float_height := 0.3
@export var rotate_speed := 3.0

var _collected := false
var _time := 0.0
var _visual: Node3D
var _halo: MeshInstance3D
var _collision_shape: CollisionShape3D
var _kart: Node3D
var _flying := false
var _fly_speed := 0.0
var _respawn_left := 0.0
var _find_cd := 0.0
var _sleep := 0.0                  # far away: seconds until the next distance check
var _rm: Node
# Shared by every coin / nitro cell: one texture, one material per type, one
# quad (instead of ~60 copies built one pixel at a time while the track loads).
static var _halo_tex: Texture2D
static var _halo_mats := {}
static var _halo_quad: QuadMesh
static var _last_text: Label3D     # the "+1" on screen now
const FAR_SQ := 130.0 * 130.0      # further than this from the kart: skip the bob/spin animation

func _ready() -> void:
	add_to_group("collectible")
	_time = randf() * TAU
	_visual = get_node_or_null("Visual") as Node3D
	if _visual != null:
		_visual.scale = Vector3.ONE * visual_scale
		_visual.position.y = hover_height
	var area := get_node_or_null("Area3D") as Area3D
	if area != null:
		area.collision_layer = 0          # nothing needs to find coins: one-way sensor (cheaper physics)
		area.monitorable = false
		area.body_entered.connect(_on_body_entered)
		_collision_shape = area.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if _collision_shape != null:
			var sphere := SphereShape3D.new()
			sphere.radius = pickup_radius
			_collision_shape.shape = sphere
			_collision_shape.position = Vector3(0, 1.2, 0)
	_merge_visual()
	_build_halo()
	_set_view_distance()

## Coins further than this are under a pixel or two (and in the fog), so the
## GPU skips them. Keeps ~150 extra draw calls off the screen on long straights.
## LOW (phones) draws them a bit less far: still ~5 s of warning at top speed.
const VIEW_DIST := 260.0
const VIEW_DIST_LOW := 170.0

func _set_view_distance() -> void:
	var dist := VIEW_DIST_LOW if GameSettings.level() == 0 else VIEW_DIST
	if _halo != null:
		_halo.visibility_range_end = dist + 40.0
	if _visual == null:
		return
	for n in _visual.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.visibility_range_end <= 0.0:
			g.visibility_range_end = dist
	if _visual is GeometryInstance3D and (_visual as GeometryInstance3D).visibility_range_end <= 0.0:
		(_visual as GeometryInstance3D).visibility_range_end = dist

## A coin is two meshes (disc + star) and a nitro cell three, each its own draw call.
## Pieces with the same material become one mesh, built once per pickup type and
## shared by every copy on the track (~40 fewer draw calls on a busy straight).
static var _merged := {}

func _merge_visual() -> void:
	if _visual == null:
		return
	var parts: Array = []
	for c in _visual.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).material_override == null:
			parts.append(c)
	if parts.size() < 2:
		return
	var key := scene_file_path if scene_file_path != "" else str(int(collectible_type))
	var am: ArrayMesh = _merged.get(key)
	if am == null:
		var tools := {}
		var order: Array = []
		for p in parts:
			var mi := p as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if not tools.has(mat):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					tools[mat] = st
					order.append(mat)
				(tools[mat] as SurfaceTool).append_from(mi.mesh, s, mi.transform)
		am = ArrayMesh.new()
		for mat in order:
			(tools[mat] as SurfaceTool).commit(am)
			am.surface_set_material(am.get_surface_count() - 1, mat)
		_merged[key] = am
	var out := MeshInstance3D.new()
	out.name = "Merged"
	out.mesh = am
	out.cast_shadow = (parts[0] as MeshInstance3D).cast_shadow
	_visual.add_child(out)
	for p in parts:
		_visual.remove_child(p)
		(p as Node).queue_free()

func _color() -> Color:
	return Color(1.0, 0.82, 0.15) if collectible_type == CollectibleType.SOLAR_COIN else Color(0.2, 0.85, 1.0)

func _build_halo() -> void:
	# Soft glowing disc behind the item so it reads from far away.
	if _halo_tex == null:
		var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				var d := Vector2(x - 7.5, y - 7.5).length() / 7.5
				img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) * 0.9))
		_halo_tex = ImageTexture.create_from_image(img)
		_halo_quad = QuadMesh.new()
		_halo_quad.size = Vector2(4.2, 4.2)
	var mat: StandardMaterial3D = _halo_mats.get(int(collectible_type))
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_texture = _halo_tex
		mat.albedo_color = _color()
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_halo_mats[int(collectible_type)] = mat
	_halo = MeshInstance3D.new()
	_halo.mesh = _halo_quad
	_halo.material_override = mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.position = Vector3(0, hover_height, 0)
	add_child(_halo)

func _process(delta: float) -> void:
	if _collected:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			reset_collectible()
		return
	if _visual == null:
		return
	_time += delta
	if _kart == null:
		_find_cd -= delta                 # searching the whole tree is slow: once a second at most
		if _find_cd <= 0.0:
			_find_cd = 1.0
			_kart = get_tree().root.find_child("PlayerKart", true, false) as Node3D
	if not _flying and _kart != null:
		if _sleep > 0.0:
			_sleep -= delta               # still asleep: no distance check this frame
			return
		var d2 := _kart.global_position.distance_squared_to(global_position)
		if d2 > FAR_SQ:
			# Far away: nobody can see it bob. A kart can't close the gap faster than
			# ~70 m/s, so check again only when it could possibly be near.
			_sleep = clampf((sqrt(d2) - sqrt(FAR_SQ)) / 70.0, 0.05, 1.5)
			return

	if not _flying:
		_visual.position.y = hover_height + sin(_time * float_speed) * float_height
		_visual.rotate_y(rotate_speed * delta)
		if _halo != null:
			_halo.scale = Vector3.ONE * (0.9 + 0.12 * sin(_time * 5.0))
		if _kart != null and _kart.global_position.distance_to(global_position) < magnet_radius:
			_flying = true
			_fly_speed = 10.0
	else:
		# Magnet: fly into the kart, accelerating.
		if _kart == null:
			return
		var target := _kart.global_position + Vector3.UP * 1.0
		_fly_speed += 90.0 * delta
		var to := target - _visual.global_position
		var step := _fly_speed * delta
		if to.length() <= step + 0.8:
			_collect(_kart)
			return
		_visual.global_position += to.normalized() * step
		_visual.rotate_y(rotate_speed * 3.0 * delta)
		if _halo != null:
			_halo.visible = false

func _on_body_entered(body: Node) -> void:
	if _collected or body.is_in_group("bot_kart"):
		return
	if not body.has_method("forward_speed"):
		return
	_collect(body)

func _collect(body: Node) -> void:
	if _collected or body == null or body.is_in_group("bot_kart"):
		return
	_collected = true
	_flying = false
	_respawn_left = respawn_time
	if _visual != null:
		_visual.visible = false
	if _halo != null:
		_halo.visible = false
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", true)

	var audio: Node = body.get("audio_manager") if "audio_manager" in body else null
	var pos := (body as Node3D).global_position + Vector3.UP * 1.5 if body is Node3D else global_position
	if collectible_type == CollectibleType.SOLAR_COIN:
		if _rm == null or not is_instance_valid(_rm):
			_rm = get_tree().root.find_child("RaceManager", true, false)   # once, not per coin
		var rm := _rm
		if rm != null and rm.has_method("add_coin"):
			rm.add_coin()
		if body.has_method("on_coin_collected"):
			body.on_coin_collected()
		if audio != null and audio.has_method("play_coin"):
			audio.play_coin()
		_spawn_pickup_burst(body, pos, _color())
		_spawn_text(body, pos, "+1", _color())
	else:
		var nitro_ctrl: Node = body.get("nitro") if "nitro" in body else null
		if nitro_ctrl != null and nitro_ctrl.has_method("add_charge"):
			nitro_ctrl.add_charge(nitro_restore_amount)
		if audio != null and audio.has_method("play_nitro_cell"):
			audio.play_nitro_cell()
		_spawn_pickup_burst(body, pos, _color())
		_spawn_text(body, pos, "+NITRO", _color())

func reset_collectible() -> void:
	_sleep = 0.0
	_collected = false
	_flying = false
	_fly_speed = 0.0
	if _visual != null:
		_visual.visible = true
		_visual.position = Vector3(0, hover_height, 0)
		_visual.scale = Vector3.ONE * 0.01
		create_tween().tween_property(_visual, "scale", Vector3.ONE * visual_scale, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _halo != null:
		_halo.visible = true
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", false)

## Keeps a pickup effect with the kart. Left in the world it would stand still while
## the camera, right behind the kart, drove straight through it and filled the screen.
static func _ride(t: float, node: Node3D, body: Node, offset: Vector3, rise: float) -> void:
	if not is_instance_valid(node) or not is_instance_valid(body) or not body is Node3D:
		return
	node.global_position = (body as Node3D).get_global_transform_interpolated().origin + offset + Vector3.UP * rise * t

func _spawn_pickup_burst(body: Node, pos: Vector3, color: Color) -> void:
	var burst := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.6
	sphere.height = 1.2
	sphere.radial_segments = 8
	sphere.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	burst.mesh = sphere
	burst.material_override = mat
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_tree().current_scene.add_child(burst)
	burst.global_position = pos
	var tween := burst.create_tween()
	tween.tween_property(burst, "scale", Vector3(3.0, 3.0, 3.0), 0.25)
	tween.parallel().tween_method(_ride.bind(burst, body, Vector3.UP * 1.5, 0.0), 0.0, 1.0, 0.25)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.25)
	tween.tween_callback(burst.queue_free)

func _spawn_text(body: Node, pos: Vector3, text: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.outline_size = 18
	label.modulate = color
	label.outline_modulate = Color(0.02, 0.03, 0.1)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.012
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if is_instance_valid(_last_text):
		_last_text.queue_free()           # coins in a row: never stack two texts
	_last_text = label
	get_tree().current_scene.add_child(label)
	label.global_position = pos
	var tw := label.create_tween()
	tw.tween_method(_ride.bind(label, body, Vector3.UP * 1.5, 2.2), 0.0, 1.0, 0.6).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.6).set_delay(0.25)
	tw.tween_callback(label.queue_free)
