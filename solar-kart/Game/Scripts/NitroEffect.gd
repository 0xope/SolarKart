class_name NitroEffect
extends Node3D

## Exhaust boost VFX for any kart (player or bot).
## Twin layered flames (hot core + outer fire) that grow with boost strength
## and flicker, sparks, a glow light on the ground and a shock-ring burst
## when the boost kicks in. Reads the parent kart's boost_level() / boost_color().

@export var nozzle_spacing := 0.55
@export var flame_length := 2.4
@export var flame_width := 1.0

var _kart: Node
var _flames: Array = []   # [{root, outer_mat, inner_mat, seed}]
var _sparks: CPUParticles3D
var _spark_mat: StandardMaterial3D
var _light: OmniLight3D
var _level := 0.0
var _t := 0.0
var _was_on := false

func _ready() -> void:
	_kart = get_parent()
	for c in get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false   # old placeholder flames
	for side in [-1.0, 1.0]:
		_flames.append(_make_flame(Vector3(float(side) * nozzle_spacing, 0.0, 0.0)))
	_make_sparks()
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.25)
	_light.omni_range = 5.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, 0.2, 0.8)
	_light.visible = false             # a light at 0 energy still costs a lighting pass: hide it instead
	add_child(_light)

func _fire_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _cone(radius: float, mat: Material) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = radius
	cone.height = 1.0
	cone.radial_segments = 8
	cone.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cone
	mi.material_override = mat
	mi.position = Vector3(0, 0.5, 0)   # base at nozzle, tip at +1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _make_flame(at: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.position = at
	root.rotation_degrees = Vector3(90, 0, 0)   # cone points backward (+Z)
	root.visible = false
	add_child(root)
	var outer_mat := _fire_mat(Color(1.0, 0.5, 0.12, 0.85))
	var inner_mat := _fire_mat(Color(0.6, 0.92, 1.0, 1.0))
	root.add_child(_cone(0.3, outer_mat))
	var inner := _cone(0.17, inner_mat)
	inner.scale = Vector3(1.0, 0.62, 1.0)
	inner.position = Vector3(0, 0.31, 0)
	root.add_child(inner)
	return {"root": root, "outer": outer_mat, "inner": inner_mat, "seed": randf() * 10.0}

func _make_sparks() -> void:
	_sparks = CPUParticles3D.new()
	_sparks.amount = 36
	_sparks.lifetime = 0.35
	_sparks.local_coords = false
	_sparks.emitting = false
	_sparks.direction = Vector3(0, 0.2, 1)
	_sparks.spread = 22.0
	_sparks.initial_velocity_min = 7.0
	_sparks.initial_velocity_max = 13.0
	_sparks.gravity = Vector3(0, -6, 0)
	_sparks.scale_amount_min = 0.6
	_sparks.scale_amount_max = 1.2
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.12, 0.12)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.vertex_color_use_as_albedo = true
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	box.material = _spark_mat
	_sparks.mesh = box
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	grad.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
	_sparks.color_ramp = grad
	_sparks.position = Vector3(0, 0, 0.2)
	add_child(_sparks)

func _process(delta: float) -> void:
	_t += delta
	var target := 0.0
	var col := Color(0.45, 0.85, 1.0)
	if _kart != null:
		if _kart.has_method("boost_level"):
			target = float(_kart.boost_level())
		elif _kart.has_method("is_nitro_active") and _kart.is_nitro_active():
			target = 1.0
		if _kart.has_method("boost_color"):
			col = _kart.boost_color()
	_level = move_toward(_level, target, delta * 6.0)
	var on := _level > 0.02
	if not on and not _was_on and target <= 0.0:
		return                         # idle (most of the race): nothing to animate

	for f in _flames:
		var root: Node3D = f["root"]
		root.visible = on
		if not on:
			continue
		var s: float = f["seed"]
		var flicker := 0.82 + 0.18 * sin(_t * 47.0 + s) + 0.12 * sin(_t * 83.0 + s * 2.0) + randf_range(-0.06, 0.06)
		var w := flame_width * (0.75 + 0.35 * _level) * (0.92 + 0.08 * sin(_t * 61.0 + s))
		root.scale = Vector3(w, flame_length * _level * flicker, w)
		(f["inner"] as StandardMaterial3D).albedo_color = col.lightened(0.35)
		var outer := Color(1.0, 0.5, 0.12, 0.85).lerp(col, 0.25)
		(f["outer"] as StandardMaterial3D).albedo_color = outer

	_sparks.emitting = _level > 0.5
	_light.visible = on
	if on:
		_light.light_energy = 2.5 * _level * (0.85 + 0.15 * sin(_t * 40.0))
		_light.light_color = Color(1.0, 0.6, 0.25).lerp(col, 0.4)

	if on and not _was_on:
		_spawn_shock_ring(col)
	_was_on = on

func _spawn_shock_ring(col: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.75
	torus.rings = 16
	torus.ring_segments = 6
	ring.mesh = torus
	var mat := _fire_mat(Color(col.r, col.g, col.b, 0.9))
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.rotation_degrees = Vector3(90, 0, 0)
	add_child(ring)
	ring.position = Vector3(0, 0.1, 0.6)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(3.2, 3.2, 3.2), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(ring.queue_free)
