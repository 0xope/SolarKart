extends Node3D

## Cosmetic trail (shop item) behind a kart: glowing light ribbons that stream from
## the back wheels and follow every turn and drift, plus a signature particle per
## trail (gold dust, embers, ice crystals...). Built by KartStyler.make_trail().
##
## Sits at the back of the kart (KartStyler.rear_z). Set `emitting` while the kart
## is moving fast enough. In the garage / shop the kart stands still: set_preview()
## makes the trail stream out behind it as if it were driving.
##
## In the showroom (set_preview) the ribbons circle the turntable like comets, so the
## whole trail is always in view whichever way the camera looks.
##
## Cheap enough for phones: each ribbon is one small mesh rebuilt per frame
## (under 50 points), and the particle count halves on LOW graphics.

const SHADER := preload("res://Game/Shaders/TrailRibbon.gdshader")
const RAINBOW := [Color(1, 0.22, 0.22), Color(1, 0.62, 0.1), Color(1, 0.94, 0.2), Color(0.3, 1, 0.4),
	Color(0.15, 0.75, 1), Color(0.62, 0.35, 1)]
const MAX_POINTS := 64
const MIN_STEP := 0.35      # metres between ribbon points while racing
const WIDTH_SCALE := 1.55   # all ribbons: wider = bolder

## Every trail in the shop. Keys:
##   ribbons: x offsets of the ribbons (metres, kart's right = +)
##   colors:  colours along the ribbon (kart -> tail); "colors_each": one list per ribbon
##   flow:    colours scroll along the ribbon (rainbow)
##   width / life (seconds the ribbon lasts) / pattern (TrailRibbon.gdshader) / glow / core / wave
##   sparks:  [amount, [colours], gravity y, speed, size, life]
const RECIPES := {
	"trail_rainbow": {"ribbons": [-0.7, 0.7], "colors": RAINBOW, "flow": true, "width": 0.56, "life": 0.6,
		"pattern": 0, "glow": 1.2, "core": 0.8, "sparks": [40, RAINBOW, 0.6, 1.4, 0.13, 0.9]},
	"trail_gold": {"ribbons": [-0.7, 0.7], "colors": [Color(1, 0.97, 0.75), Color(1, 0.8, 0.25), Color(0.95, 0.55, 0.08)],
		"width": 0.5, "life": 0.6, "pattern": 2, "glow": 1.25, "core": 0.9,
		"sparks": [46, [Color(1, 0.95, 0.6), Color(1, 0.8, 0.25), Color(1, 1, 1)], -3.5, 1.2, 0.09, 1.1]},
	"trail_fire": {"ribbons": [-0.7, 0.7], "colors": [Color(1, 0.95, 0.55), Color(1, 0.55, 0.08), Color(0.95, 0.15, 0.04), Color(0.4, 0.05, 0.02)],
		"width": 0.62, "life": 0.5, "pattern": 1, "glow": 1.3, "core": 1.0, "speed": 1.2,
		"sparks": [32, [Color(1, 0.8, 0.2), Color(1, 0.45, 0.05), Color(1, 0.25, 0.05)], 2.2, 1.6, 0.1, 0.8]},
	"trail_neon": {"ribbons": [-0.7, 0.7], "colors_each": [[Color(1, 0.3, 0.85), Color(0.9, 0.2, 1)], [Color(0.25, 0.95, 1), Color(0.3, 0.5, 1)]],
		"width": 0.42, "life": 0.55, "pattern": 5, "glow": 1.2, "core": 0.75, "wave": 0.22,
		"sparks": [20, [Color(1, 0.3, 0.85), Color(0.25, 0.95, 1)], 0.0, 1.0, 0.1, 0.7]},
	"trail_plasma": {"ribbons": [-0.7, 0.7], "colors": [Color(0.95, 0.75, 1), Color(0.65, 0.35, 1), Color(1, 0.25, 0.8)],
		"width": 0.5, "life": 0.55, "pattern": 3, "glow": 1.2, "core": 0.8, "speed": 1.3,
		"sparks": [24, [Color(0.75, 0.5, 1), Color(1, 0.35, 0.85)], 0.0, 1.8, 0.09, 0.6]},
	"trail_ice": {"ribbons": [-0.7, 0.7], "colors": [Color(1, 1, 1), Color(0.65, 0.9, 1), Color(0.3, 0.65, 1)],
		"width": 0.44, "life": 0.55, "pattern": 2, "glow": 1.1, "core": 0.7,
		"sparks": [22, [Color(1, 1, 1), Color(0.7, 0.92, 1)], -0.6, 0.8, 0.11, 1.0]},
	"trail_solar": {"ribbons": [-0.7, 0.7], "colors": [Color(1, 1, 0.75), Color(1, 0.85, 0.2), Color(1, 0.55, 0.1)],
		"width": 0.46, "life": 0.5, "pattern": 0, "glow": 1.15, "core": 0.8,
		"sparks": [18, [Color(1, 0.95, 0.5), Color(1, 0.75, 0.2)], 0.4, 1.0, 0.08, 0.7]},
	"trail_cyber": {"ribbons": [-0.7, 0.7], "colors": [Color(0.85, 1, 1), Color(0.13, 0.9, 1), Color(0.1, 0.5, 1)],
		"width": 0.36, "life": 0.5, "pattern": 4, "glow": 1.15, "core": 0.8,
		"sparks": [16, [Color(0.13, 0.9, 1), Color(0.8, 1, 1)], 0.0, 0.8, 0.12, 0.6]},
	"trail_toxic": {"ribbons": [0.0], "colors": [Color(0.75, 1, 0.35), Color(0.35, 0.95, 0.2), Color(0.1, 0.55, 0.1)],
		"width": 0.6, "life": 0.45, "pattern": 0, "glow": 1.0, "core": 0.5,
		"sparks": [14, [Color(0.6, 1, 0.3), Color(0.3, 0.85, 0.15)], -7.0, 0.6, 0.11, 0.6]},
}

var trail_id := ""
var emitting := false:
	set(v):
		if v == emitting:
			return
		emitting = v
		if _sparks != null:
			_sparks.emitting = v

var _r: Dictionary = {}
var _ribbons: Array = []      # [{mesh, x, pts: [[pos, time]], cols, phase}]
var _sparks: CPUParticles3D
var _mat: ShaderMaterial
var _fade := 0.0
var _clock := 0.0
var _preview := 0.0           # > 0: showroom mode, the ribbons circle the turntable (radians per second)
const ORBIT_RADIUS := 2.85    # showroom: metres from the kart centre (just outside the turntable)
var _last_add := 0.0

static func has_recipe(id: String) -> bool:
	return RECIPES.has(id)

## Builds the ribbons and the particles. Returns false for an unknown trail.
func setup(id: String, low_quality := false) -> bool:
	if not RECIPES.has(id):
		return false
	trail_id = id
	_r = RECIPES[id]
	name = "CosmeticTrail"
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("pattern", int(_r.get("pattern", 0)))
	_mat.set_shader_parameter("intensity", float(_r.get("glow", 1.0)))
	_mat.set_shader_parameter("speed", float(_r.get("speed", 1.0)))
	_mat.set_shader_parameter("core", float(_r.get("core", 0.7)))
	var xs: Array = _r["ribbons"]
	for i in xs.size():
		var mi := MeshInstance3D.new()
		mi.name = "Ribbon%d" % i
		mi.top_level = true
		mi.mesh = ImmediateMesh.new()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var cols: Array = _r["colors_each"][i] if _r.has("colors_each") else _r["colors"]
		_ribbons.append({"mi": mi, "mesh": mi.mesh, "x": float(xs[i]), "pts": [], "cols": cols, "phase": i * PI})
	_sparks = _make_sparks(_r["sparks"], low_quality)
	add_child(_sparks)
	return true

## Garage / shop turntable: the ribbons circle the standing kart (spin in rad/s).
func set_preview(spin: float) -> void:
	_preview = spin
	if _sparks != null:
		_sparks.top_level = true
		_sparks.emission_box_extents = Vector3(0.25, 0.15, 0.25)
	emitting = true

func _ready() -> void:
	for rb in _ribbons:
		(rb["mi"] as Node3D).global_transform = Transform3D.IDENTITY

func _make_sparks(s: Array, low: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Sparks"
	p.amount = maxi(6, int(s[0]) / (2 if low else 1))
	p.lifetime = float(s[5])
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.8, 0.12, 0.2)
	p.direction = Vector3(0, 0.45, 1)
	p.spread = 30.0
	p.initial_velocity_min = float(s[3]) * 0.6
	p.initial_velocity_max = float(s[3]) * 1.2
	p.gravity = Vector3(0, float(s[2]), 0)
	p.angular_velocity_min = -240.0
	p.angular_velocity_max = 240.0
	p.scale_amount_min = float(s[4]) * 0.6
	p.scale_amount_max = float(s[4]) * 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.6))
	shrink.add_point(Vector2(0.15, 1.0))
	shrink.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = shrink
	var cols: Array = s[1]
	var pick := Gradient.new()
	pick.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offs := PackedFloat32Array()
	var pc := PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / cols.size())
		pc.append(cols[i])
	pick.offsets = offs
	pick.colors = pc
	p.color_initial_ramp = pick
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	box.material = m
	p.mesh = box
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func _process(dt: float) -> void:
	_clock += dt
	_fade = move_toward(_fade, 1.0 if emitting else 0.0, dt * (5.0 if emitting else 2.0))
	var life: float = float(_r.get("life", 0.5)) * (2.4 if _preview > 0.0 else 1.0)
	var xf := global_transform
	var right := xf.basis.x.normalized()
	var cam := get_viewport().get_camera_3d()
	# showroom: heads ride round the turntable (centre = the kart, at our height)
	var centre := Vector3.ZERO
	var ang := _clock * _preview
	if _preview > 0.0:
		var par := get_parent() as Node3D
		centre = (par.global_position if par != null else xf.origin)
		centre.y = xf.origin.y + 0.2
		right = Vector3(cos(ang), 0, sin(ang))      # wobble outwards from the circle
	var add := false
	if emitting and _fade > 0.0:
		var since := _clock - _last_add
		if _preview > 0.0:
			add = since >= 1.0 / 40.0
		elif not _ribbons.is_empty():
			var pts: Array = _ribbons[0]["pts"]
			var head0 := xf * Vector3(float(_ribbons[0]["x"]), 0, 0)
			add = pts.is_empty() or (pts.back()[0] as Vector3).distance_to(head0) > MIN_STEP or since > 0.06
	if add:
		_last_add = _clock
	for rb in _ribbons:
		var pts: Array = rb["pts"]
		var head: Vector3
		if _preview > 0.0:
			var rad := ORBIT_RADIUS + float(rb["x"]) * 0.3
			head = centre + Vector3(cos(ang), 0, sin(ang)) * rad
		else:
			head = xf * Vector3(float(rb["x"]), 0, 0)
		if add:
			pts.append([head, _clock])
			if pts.size() > MAX_POINTS:
				pts.pop_front()
		while not pts.is_empty() and _clock - float(pts[0][1]) > life:
			pts.pop_front()
		_build(rb, head, life, right, cam)
	if _preview > 0.0 and _sparks != null:
		_sparks.global_position = centre + Vector3(cos(ang), 0, sin(ang)) * ORBIT_RADIUS
		_sparks.direction = Vector3(sin(ang), 0.4, -cos(ang))   # flung backwards off the comet

func _build(rb: Dictionary, head: Vector3, life: float, right: Vector3, cam: Camera3D) -> void:
	var mesh: ImmediateMesh = rb["mesh"]
	mesh.clear_surfaces()
	var pts: Array = rb["pts"]
	if pts.size() < 2 or _fade <= 0.001:
		return
	var n := pts.size() + 1
	var pos := PackedVector3Array()
	var ages := PackedFloat32Array()
	pos.resize(n)
	ages.resize(n)
	pos[0] = head
	ages[0] = 0.0
	for i in pts.size():
		var p: Array = pts[pts.size() - 1 - i]
		pos[i + 1] = p[0]
		ages[i + 1] = clampf((_clock - float(p[1])) / life, 0.0, 1.0)
	var wave := float(_r.get("wave", 0.0))
	if wave > 0.0:
		for i in n:
			pos[i] += right * sin(ages[i] * 14.0 - _clock * 9.0 + float(rb["phase"])) * wave * smoothstep(0.0, 0.25, ages[i])
	var cam_pos := cam.global_position if cam != null else head + Vector3(0, 6, 6)
	var width := float(_r.get("width", 0.5)) * WIDTH_SCALE * _fade
	var cols: Array = rb["cols"]
	var flow := bool(_r.get("flow", false))
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var a := ages[i]
		var d: Vector3 = (pos[mini(i + 1, n - 1)] - pos[maxi(i - 1, 0)])
		if d.length_squared() < 0.0001:
			d = -right.cross(Vector3.UP)
		var side := d.cross(cam_pos - pos[i]).normalized()
		if side.length_squared() < 0.5:
			side = right
		var w := width * pow(1.0 - a, 0.7) * (0.55 + 0.45 * smoothstep(0.0, 0.12, a))
		var c := _color_at(cols, fmod(a * 1.3 + _clock * 0.7, 1.0) if flow else a, flow)
		c.a = pow(1.0 - a, 0.75) * _fade
		mesh.surface_set_color(c)
		mesh.surface_set_uv(Vector2(a, 0.0))
		mesh.surface_add_vertex(pos[i] - side * w * 0.5)
		mesh.surface_set_color(c)
		mesh.surface_set_uv(Vector2(a, 1.0))
		mesh.surface_add_vertex(pos[i] + side * w * 0.5)
	mesh.surface_end()

static func _color_at(cols: Array, t: float, loop: bool) -> Color:
	if cols.size() == 1:
		return cols[0]
	var k := cols.size() if loop else cols.size() - 1
	var f := clampf(t, 0.0, 0.9999) * k
	var i := int(f)
	return (cols[i % cols.size()] as Color).lerp(cols[(i + 1) % cols.size()], f - i)
